# A small git completer, asked of git itself: commands with their one-line
# descriptions, the options of a command, branches / tags / remotes.
#
# It is the fallback for a machine without carapace. carapace knows far more
# (every option described, hundreds of other commands) and takes over when it
# is installed - see completion.ps1.

$script:Commands = $null
$script:Options  = @{}

# Every command "git help -a" lists, with its description and whether it is
# one of the main porcelain commands. Aliases are added from the config.
function Get-GitCommands {
	if ($script:Commands) { return $script:Commands }

	# Commands, section by section
	$list = New-Object System.Collections.Generic.List[object]
	$main = $false
	$external = $false
	foreach ($line in (git help -a 2>$null)) {
		if ($line -match '^\S') {
			$main = $line -match '^Main Porcelain'
			$external = $line -match '^External'
			continue
		}
		if ($line -match '^\s{3}(\S+)\s{2,}(\S.*)$') {
			$list.Add(@{ Text = $Matches[1]; Desc = $Matches[2].Trim(); Main = $main; External = $external })
		}
	}

	# Aliases
	foreach ($line in (git config --get-regexp '^alias\.' 2>$null)) {
		if ($line -match '^alias\.(\S+)\s+(.*)$') {
			$list.Add(@{ Text = $Matches[1]; Desc = 'alias: ' + $Matches[2]; Main = $true; Alias = $Matches[2] })
		}
	}

	$script:Commands = $list
	return $list
}

# The command of git's own behind a word: the word itself, or what an alias
# stands for. Nothing for an alias that runs a shell command and for programs
# that are not git's - those are never run just to ask them for their options.
function Resolve-GitCommand([string]$Word) {
	$found = $null
	foreach ($entry in (Get-GitCommands)) {
		if ($entry.Text -ceq $Word) { $found = $entry }   # an alias comes last and wins
	}
	if (-not $found -or $found.External) { return $null }
	if (-not $found.Alias) { return $Word }
	$target = ($found.Alias.Trim() -split '\s+')[0]
	if (-not $target -or $target.StartsWith('!')) { return $null }
	foreach ($entry in (Get-GitCommands)) {
		if ($entry.Text -ceq $target -and -not $entry.Alias -and -not $entry.External) { return $target }
	}
	return $null
}

# The long options of a command, each with its description.
#
# The names come from the hook git keeps for its own bash completion, the
# descriptions from the usage text of "git <command> -h":
#
#     -n, --[no-]dry-run    dry run
#     -N, --[no-]intent-to-add
#                           record only the fact that the path will be added later
#
# A description stands either after the option or, when the option is too
# long for its column, on the line below. Between the name and the
# description there may be the option's argument: "<n>", "[=<when>]", "(+|-)x".
function Get-GitOptions([string]$Command) {
	if ($script:Options.ContainsKey($Command)) { return $script:Options[$Command] }

	# Descriptions, from the usage text
	$described = @{}
	$pending = $null
	foreach ($line in (git $Command -h 2>&1)) {
		$line = [string]$line
		if ($line -match '^\s{4}(?:-\S, )?--(\[no-\])?([A-Za-z0-9][A-Za-z0-9-]*)(.*)$') {
			$pending = $null
			$name = $Matches[2]
			$negatable = [bool]$Matches[1]
			$rest = $Matches[3]
			# The argument is taken off first: one pattern for both backtracks into it
			$desc = ($rest -replace '^\s?[<\[(=]\S*', '').Trim()
			if ($desc) {
				$described["--$name"] = $desc
				if ($negatable) { $described["--no-$name"] = "opposite of --$name" }
			} else {
				$pending = @{ Name = $name; Negatable = $negatable }
			}
		} elseif ($pending -and $line -match '^\s{8,}(\S.*)$') {
			$described["--$($pending.Name)"] = $Matches[1]
			if ($pending.Negatable) { $described["--no-$($pending.Name)"] = "opposite of --$($pending.Name)" }
			$pending = $null
		} else {
			$pending = $null
		}
	}

	# Names, from the completion helper
	$found = New-Object System.Collections.Generic.List[object]
	$seen = @{}
	$raw = (git $Command --git-completion-helper 2>$null) -join ' '
	foreach ($name in ($raw -split '\s+')) {
		if ($name -notlike '--?*' -or $seen.ContainsKey($name)) { continue }
		$seen[$name] = $true
		$found.Add(@{ Text = $name; Desc = [string]$described[$name.TrimEnd('=')] })
	}

	# A command without the helper: the usage text alone
	if ($found.Count -eq 0) {
		foreach ($name in ($described.Keys | Sort-Object)) { $found.Add(@{ Text = $name; Desc = $described[$name] }) }
	}

	$script:Options[$Command] = $found
	return $found
}

# Branches and tags, newest commit first, each with its commit subject.
function Get-GitRefs {
	$tab = [char]9
	foreach ($line in (git for-each-ref "--format=%(refname:short)$tab%(subject)" --sort=-committerdate refs/heads refs/remotes refs/tags 2>$null)) {
		$parts = $line -split $tab, 2
		if ($parts[0] -and $parts[0] -notlike '*/HEAD') {
			$desc = ''
			if ($parts.Count -gt 1) { $desc = $parts[1] }
			@{ Text = $parts[0]; Desc = $desc }
		}
	}
}

# A candidate carries its name as the text to list and its description as
# the tooltip: the pager (lib/pager.psm1) sets the two side by side.
function New-GitResults($Items, [string]$Prefix, [string]$Type) {
	$matching = @($Items | Where-Object { $_.Text -like "$Prefix*" } | Select-Object -First 300)
	foreach ($item in $matching) {
		$tip = $item.Text
		if ($item.Desc) { $tip = $item.Desc }
		New-Object System.Management.Automation.CompletionResult $item.Text, $item.Text, $Type, $tip
	}
}

# Candidates without descriptions, from plain names.
function ConvertTo-GitItems([string[]]$Names) {
	foreach ($name in $Names) { @{ Text = $name; Desc = '' } }
}

$script:RefCommands = @('switch', 'checkout', 'merge', 'rebase', 'branch', 'log', 'diff', 'reset', 'show', 'cherry-pick', 'revert', 'tag')
$script:RemoteCommands = @('push', 'pull', 'fetch')
$script:SubCommands = @{
	stash    = @('push', 'pop', 'apply', 'list', 'show', 'drop', 'clear', 'branch')
	remote   = @('add', 'remove', 'rename', 'set-url', 'get-url', 'show', 'prune', 'update')
	worktree = @('add', 'list', 'remove', 'move', 'prune', 'lock', 'unlock')
	bisect   = @('start', 'good', 'bad', 'skip', 'reset', 'log', 'run')
}

$script:Completer = {
	param($wordToComplete, $commandAst, $cursorPosition)

	# The words already typed, without "git" and without the one being completed.
	$words = New-Object System.Collections.Generic.List[string]
	$elements = @($commandAst.CommandElements)
	for ($i = 1; $i -lt $elements.Count; $i++) {
		if ($elements[$i].Extent.EndOffset -ge $cursorPosition) { break }
		$words.Add($elements[$i].Extent.Text)
	}

	# The command is the first word that is neither an option nor the value of -C / -c.
	$command = $null
	$positionals = 0
	for ($i = 0; $i -lt $words.Count; $i++) {
		$word = $words[$i]
		if (-not $command) {
			if ($word -ceq '-C' -or $word -ceq '-c') { $i++; continue }
			if (-not $word.StartsWith('-')) { $command = $word }
		} elseif (-not $word.StartsWith('-')) {
			$positionals++
		}
	}
	if ($command) {
		# "git co" completes as the "git checkout" it stands for.
		$command = Resolve-GitCommand $command
		if (-not $command) { return }
	}

	if (-not $command) {
		if ($wordToComplete.StartsWith('-')) {
			return New-GitResults (ConvertTo-GitItems @('--version', '--help', '--no-pager', '--git-dir=', '--work-tree=', '-C', '-c')) $wordToComplete 'ParameterName'
		}
		$commands = Get-GitCommands
		# With nothing typed, the commands one actually uses; the plumbing
		# shows up once a letter narrows it down.
		if (-not $wordToComplete) { $commands = $commands | Where-Object { $_.Main } }
		return New-GitResults $commands $wordToComplete 'Command'
	}

	if ($wordToComplete.StartsWith('-')) {
		return New-GitResults (Get-GitOptions $command) $wordToComplete 'ParameterName'
	}
	if ($script:SubCommands.ContainsKey($command) -and $positionals -eq 0) {
		return New-GitResults (ConvertTo-GitItems $script:SubCommands[$command]) $wordToComplete 'ParameterValue'
	}
	if ($script:RemoteCommands -contains $command -and $positionals -eq 0) {
		return New-GitResults (ConvertTo-GitItems @(git remote 2>$null)) $wordToComplete 'ParameterValue'
	}
	if ($script:RefCommands -contains $command -or $script:RemoteCommands -contains $command) {
		return New-GitResults @(Get-GitRefs) $wordToComplete 'ParameterValue'
	}
	# Nothing of git's to offer: an empty answer lets PowerShell fall back to file names.
	return
}

Register-ArgumentCompleter -Native -CommandName git -ScriptBlock $script:Completer
