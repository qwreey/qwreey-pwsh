# Commands that do not exist in the error color, after the manner of fish.
#
#   $ npmmmmm install        red: there is no npmmmmm
#   $ npm install            the color of a command again
#
# PSReadLine colors a word as a command by where it stands in the line, not by
# whether there is such a command, and it has nothing that runs per key. So
# the line is looked at a few times a second while the line editor waits for
# a key, and for as long as a command of the line is missing, the color
# PSReadLine gives to commands is swapped for ColorMissing. PSReadLine has one
# color for all commands: in "ls | grpe x" both turn red.
#
# What wakes this is a timer. PSReadLine's own idle event comes only while the
# line is empty; any other event that is waiting is handled by PSReadLine
# every 300 ms whatever is typed, and the timer makes one.
#
# What exists is what is there now: an alias, a function, a cmdlet - also one
# of a module that is not loaded yet - a program on PATH, a script by its
# path. Looking must not do what running would: no module is imported for it,
# and the handler for commands not found (mise installs tools from there) is
# not called - so a tool mise would install on the way is red until it has.
# What the line itself brings about is not seen either: in "cd lib; .\x.ps1"
# the script is looked for from here.

$script:ESC      = [string][char]27
$script:ReadLine = $null   # PSReadLine's entry points; it may load after this module does

$script:Config = @{
	Enabled      = $true      # $false leaves the colors to PSReadLine
	CheckMs      = 150        # how long after a look the timer asks for the next one
	ColorMissing = 'FF5F5F'   # commands, while one of the line is missing; RRGGBB
}

$script:State = @{
	Line         = $null    # the line that was looked at last
	Missing      = $false   # whether commands are in ColorMissing now
	Normal       = $null    # the color they had before
	Known        = @{}      # name -> whether there is such a command, for the line being typed
	Ended        = $null    # the text of a line that was ended and whose command has not run yet
	EndedHistory = 0        # the newest history id at that moment
}

# True once PSReadLine is there to be asked for the line.
function Test-QhReadLine {
	if ($script:ReadLine) { return $true }
	$script:ReadLine = 'Microsoft.PowerShell.PSConsoleReadLine' -as [type]
	return [bool]$script:ReadLine
}

# The names of the commands in a line, those that are written out in it.
function Get-QhCommandNames([string]$Line) {
	$tokens = $null
	$errors = $null
	$ast = [System.Management.Automation.Language.Parser]::ParseInput($Line, [ref]$tokens, [ref]$errors)
	$commands = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)
	foreach ($command in $commands) {
		# "& $program" has no name to look for
		$name = $command.GetCommandName()
		if ($name) { $name }
	}
}

# True when a command of that name would run. Nothing is run or loaded to
# find out, and a failure to look counts as found.
function Find-QhCommand([string]$Name) {
	$invoke = $ExecutionContext.InvokeCommand
	$handler = $invoke.CommandNotFoundAction
	$autoLoad = Get-Variable -Name PSModuleAutoLoadingPreference -Scope Global -ErrorAction Ignore

	# The handler is of the session, not of this module: put back below
	$invoke.CommandNotFoundAction = $null
	try {
		# What is there already. A lookup by name would import the module of a cmdlet; the preference stops that
		$global:PSModuleAutoLoadingPreference = 'None'
		try {
			# "\ls" is ls the program, past the alias (lib/unix.ps1)
			if ($Name.Length -gt 1 -and $Name[0] -eq '\' -and $Name.IndexOfAny([char[]]'\/', 1) -lt 0) {
				if (Get-Command -Name $Name.Substring(1) -CommandType Application -ErrorAction Ignore) { return $true }
			}
			if (Get-Command -Name $Name -ErrorAction Ignore) { return $true }
		} finally {
			if ($autoLoad) { $global:PSModuleAutoLoadingPreference = $autoLoad.Value }
			else { Remove-Variable -Name PSModuleAutoLoadingPreference -Scope Global -ErrorAction Ignore }
		}

		# Of a module not loaded yet: a pattern is matched against what modules say they export, and imports none.
		# "Module\Get-Thing" is looked for as Get-Thing
		$leaf = $Name
		$cut = $Name.LastIndexOf('\')
		if ($cut -gt 0 -and $Name[0] -ne '.' -and $Name.IndexOfAny([char[]]':/') -lt 0) { $leaf = $Name.Substring($cut + 1) }
		if (-not $leaf) { return $false }
		$pattern = $leaf.Substring(0, $leaf.Length - 1) + '[' + $leaf[$leaf.Length - 1] + ']'
		return [bool](Get-Command -Name $pattern -CommandType Cmdlet, Function, Alias -ErrorAction Ignore)
	} catch {
		return $true
	} finally {
		$invoke.CommandNotFoundAction = $handler
	}
}

# The same, remembered for the line being typed.
function Test-QhCommand([string]$Name) {
	$known = $script:State.Known
	if ($known.ContainsKey($Name)) { return $known[$Name] }

	# A name with wildcards in it would be read as a pattern
	$found = $true
	if (-not [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($Name)) {
		$found = Find-QhCommand $Name
	}
	$known[$Name] = $found
	return $found
}

# The sequence that sets the text color to an RRGGBB color.
function Get-QhColor([string]$Hex) {
	$red = [Convert]::ToInt32($Hex.Substring(0, 2), 16)
	$green = [Convert]::ToInt32($Hex.Substring(2, 2), 16)
	$blue = [Convert]::ToInt32($Hex.Substring(4, 2), 16)
	return "$ESC[38;2;$red;$green;${blue}m"
}

# Gives commands the missing color or their own back, and has the line
# drawn again when asked to.
function Set-QhMissing([bool]$Missing, [bool]$Redraw) {
	if ($Missing -eq $script:State.Missing) { return }

	$options = Get-PSReadLineOption
	if ($Missing) {
		$script:State.Normal = $options.CommandColor
		$options.CommandColor = Get-QhColor $script:Config.ColorMissing
	} else {
		$options.CommandColor = $script:State.Normal
	}
	$script:State.Missing = $Missing

	if ($Redraw) {
		# PSReadLine draws after an edit: one that changes nothing, taken back
		$script:ReadLine::Insert('')
		$script:ReadLine::Undo()
	}
}

# True while PSReadLine is reading a line: the function the host calls for
# one is among the callers. A command that is running has it not.
function Test-QhReading {
	foreach ($frame in Get-PSCallStack) {
		if ($frame.Command -eq 'PSConsoleHostReadLine') { return $true }
	}
	return $false
}

# The id of the newest entry of the session's history, 0 when there is none.
function Get-QhHistoryId {
	$newest = Get-History -Count 1
	if ($newest) { return $newest.Id }
	return 0
}

# Looks at the line as it is now.
function Update-QhLine {
	if (-not $script:Config.Enabled -and -not $script:State.Missing) { return }
	if (-not (Test-QhReadLine)) { return }

	# An error here would be shown nowhere, and come again a moment later
	try {
		$line = $null
		$cursor = $null
		$script:ReadLine::GetBufferState([ref]$line, [ref]$cursor)

		# Turned off while red: given back at once, not at the next change of the line
		if (-not $script:Config.Enabled) {
			Set-QhMissing $false $true
			$script:State.Line = $line
			return
		}

		# A line that was ended is still in the buffer until the next one is read,
		# and a tick may come in between: drawing then would land on what the
		# command prints. Once the command is in the history, or the buffer holds
		# something else, a new line is being read.
		if ($null -ne $script:State.Ended) {
			if ($line -ceq $script:State.Ended -and (Get-QhHistoryId) -eq $script:State.EndedHistory) { return }
			$script:State.Ended = $null
		}

		if ($line -ceq $script:State.Line) { return }
		$script:State.Line = $line

		$missing = $false
		if ($script:Config.Enabled) {
			foreach ($name in Get-QhCommandNames $line) {
				if (-not (Test-QhCommand $name)) {
					$missing = $true
					break
				}
			}
		}
		Set-QhMissing $missing $true
	} catch { }
}

function Invoke-QwreeyLineEnd {
	<# .SYNOPSIS Runs the PSReadLine function of a key that may end the line (AcceptLine, CopyOrCancelLine, RevertLine), and gives commands their color back when it did. #>
	param([Parameter(Mandatory)][string]$Function, $Key, $Argument)
	if (-not (Test-QhReadLine)) { return }

	$before = $null
	$after = $null
	$cursor = $null
	$selectionStart = 0
	$selectionLength = 0
	$script:ReadLine::GetBufferState([ref]$before, [ref]$cursor)
	$script:ReadLine::GetSelectionState([ref]$selectionStart, [ref]$selectionLength)
	$script:ReadLine::$Function.Invoke($Key, $Argument)
	$script:ReadLine::GetBufferState([ref]$after, [ref]$cursor)

	# Still the same line: Enter went to a next row of it, or Ctrl+C copied what was selected
	if ($after.Length -gt $before.Length -or $selectionLength -gt 0) { return }

	# The line on screen keeps its red; the next one starts without it
	try { Set-QhMissing $false $false } catch { }
	$script:State.Line = $null
	$script:State.Known.Clear()
	$script:State.Ended = $after
	$script:State.EndedHistory = Get-QhHistoryId
}

function Get-QwreeyHighlightConfig {
	<# .SYNOPSIS The table of settings of the missing-command color: (Get-QwreeyHighlightConfig).Enabled = $false. #>
	return $script:Config
}

# What the timer asks for: a look when a line is being read, and the next tick.
function Invoke-QhTick {
	try {
		if (Test-QhReading) { Update-QhLine }
	} catch { }
	# One tick at a time, so none pile up behind a command that runs long
	$script:Timer.Interval = [Math]::Max(50, $script:Config.CheckMs)
	$script:Timer.Start()
}

$script:Timer = New-Object System.Timers.Timer
$script:Timer.AutoReset = $false
$script:Timer.Interval = [Math]::Max(50, $script:Config.CheckMs)

# An event action runs in a scope of its own, so it comes back in through the module.
$script:ModuleName = $ExecutionContext.SessionState.Module.Name
$script:TickAction = [scriptblock]::Create("`$module = Get-Module '$script:ModuleName'; if (`$module) { & `$module { Invoke-QhTick } }")
# A support event: its job would show in Get-Job as one that runs for ever,
# and "Get-Job | Wait-Job" would wait for it.
$script:TickSource = 'Qwreey.Highlight.Tick'
Register-ObjectEvent -InputObject $script:Timer -EventName Elapsed -SourceIdentifier $script:TickSource -Action $script:TickAction -SupportEvent
$script:Timer.Start()

$ExecutionContext.SessionState.Module.OnRemove = {
	$script:Timer.Stop()
	Unregister-Event -SourceIdentifier $script:TickSource -Force -ErrorAction SilentlyContinue
	$script:Timer.Dispose()
}

Export-ModuleMember -Function Invoke-QwreeyLineEnd, Get-QwreeyHighlightConfig
