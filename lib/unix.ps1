# Unix tools, for hands that type grep before the head catches up.
#
# This file is dot-sourced into the global scope. Like the rest it installs
# nothing: what is on the machine is found and connected for this session.
#
# Git for Windows carries some 240 tools - grep, sed, awk, head, tail, less,
# wc, xargs, which - in usr\bin, a folder its installer leaves off PATH. It
# goes on the END of PATH: where Windows has a program of the same name (find,
# tar, ssh, curl), the one of Windows stays the one that runs. Then three
# kinds of names are pointed at the tools:
#
#   ls, ll, la           eza where it is installed, the ls of the folder otherwise
#   Names                names PowerShell has as aliases of its own commands
#   Args                 tools that are given arguments of ours before what is typed
#
# All of it is undone and done again by Use-QwreeyUnix, so local.ps1 can
# change the tables below - or pick another folder, or none - and call it.

$QwreeyPwsh.Unix = @{
	Names = @('cat', 'cp', 'mv', 'rm', 'diff', 'sort')
	Args  = @{
		grep = @('--color=auto')
		diff = @('--color=auto')
	}

	Dir   = $null    # the folder in use
	Added = $false   # whether it is on PATH because we put it there
	Tools = @{}      # name -> what Invoke-QwreeyUnix runs for it: @{ Exe; Args; Lister }
	Saved = @{}      # name -> the alias that was there before: @{ Definition; Options }, $null for none
}

# The program that lists a folder, and what ls, ll and la give it. Read on
# every call, so local.ps1 can change it without calling Use-QwreeyUnix:
#
#     $QwreeyPwsh.Lister.Args = @('--group-directories-first')     # no icons
#
# eza draws an icon before each name, which takes a Nerd Font: the terminal
# setup this goes with installs one.
$QwreeyPwsh.Lister = $null

# The folder Unix tools are run from, $null when the machine has none.
# Where grep is already on PATH the choice has been made: two sets of msys
# tools in one session do not get along. Otherwise it is usr\bin of Git,
# found from git.exe, which is in cmd\, bin\ or mingw64\bin\ of the folder
# Git lives in - or is a stand-in for it, and then git itself is asked.
$QwreeyPwsh.Unix.Find = {
	$grep = & $QwreeyPwsh.FindExe 'grep'
	if ($grep) { return (Split-Path $grep) }

	$git = & $QwreeyPwsh.FindExe 'git'
	if (-not $git) { return $null }

	# Asking git starts a process: only when walking up from git.exe found nothing
	$found = & $QwreeyPwsh.Unix.FindAbove $git
	if (-not $found) { $found = & $QwreeyPwsh.Unix.FindAbove ([string](& $git --exec-path 2>$null)).Replace('/', '\') }
	return $found
}

# The usr\bin with grep in it beside one of the four folders above a path.
$QwreeyPwsh.Unix.FindAbove = {
	param([string]$Path)
	$dir = $Path
	for ($step = 0; $step -lt 4 -and $dir; $step++) {
		$dir = Split-Path $dir
		if ($dir -and [IO.File]::Exists((Join-Path $dir 'usr\bin\grep.exe'))) { return (Join-Path $dir 'usr\bin') }
	}
	return $null
}

# Runs the tool a name stands for, found by the name this was called as.
#
# A tool colors its output, and ls lays it out in columns, only when it sees
# the terminal - and PowerShell lets a program see the terminal only when it
# is called plainly, last on its line. So that is how it is called when
# nothing is piped in. The price is that its exit code does not reach $?,
# which the prompt goes by: after a failure a pipeline that does nothing but
# fail with the same code is run, the one way a function has to pass it on.
#
# With something piped in, a plain call would get it only when the last line
# is in ("tail -f log | grep x" would say nothing, ever). The tool is run as
# a pipeline of its own instead, fed line by line, which cuts it off from the
# terminal - so where its output ends on the screen an argument that says
# "=auto" is given as "=always". Whether it does is asked of the engine's own
# bookkeeping, which has no public face: when that fails, no color.
function global:Invoke-QwreeyUnix {
	begin {
		$tool = $QwreeyPwsh.Unix.Tools[$MyInvocation.InvocationName]
		if (-not $tool) { throw "Invoke-QwreeyUnix: called as '$($MyInvocation.InvocationName)', which is not one of its names" }
		$exe = $tool.Exe
		$fixed = @($tool.Args)
		$words = $args

		# ls, ll, la: neither PowerShell nor (reliably) the program expands
		# "lib\*.ps1". It is done here, for every word that is not a flag and
		# has a wildcard in it. The names go on with forward slashes; ls puts
		# quotes around a backslash.
		if ($tool.Lister) {
			$lister = $QwreeyPwsh.Lister
			$exe = $lister.Exe
			$fixed = @($lister.Args) + @($lister[$tool.Lister])
			# An array even of one word: a lone string would be handed on letter by letter.
			$words = @(foreach ($word in $args) {
				$found = $null
				if ($word -is [string] -and -not $word.StartsWith('-') -and $word.IndexOfAny([char[]]'*?') -ge 0) {
					$found = @(Resolve-Path -Path $word -Relative -ErrorAction SilentlyContinue | ForEach-Object { ($_ -replace '^\.[\\/]', '').Replace('\', '/') })
				}
				if ($found) { $found } else { $word }
			})
		}

		$steps = $null
		if ($MyInvocation.ExpectingInput) {
			# On the screen: last on the line, and what follows is the Out-Default every line typed ends in
			$onScreen = $false
			if ($MyInvocation.PipelinePosition -eq $MyInvocation.PipelineLength -and -not [Console]::IsOutputRedirected) {
				try {
					$flags = [Reflection.BindingFlags]'NonPublic,Public,Instance'
					$context = $ExecutionContext.GetType().GetField('_context', $flags).GetValue($ExecutionContext)
					$processor = $context.GetType().GetProperty('CurrentCommandProcessor', $flags).GetValue($context)
					$runtime = $processor.GetType().GetProperty('CommandRuntime', $flags).GetValue($processor)
					$pipe = $runtime.GetType().GetProperty('OutputPipe', $flags).GetValue($runtime)
					$next = $pipe.GetType().GetProperty('DownstreamCmdlet', $flags).GetValue($pipe)
					$onScreen = $next.GetType().GetProperty('Command', $flags).GetValue($next).GetType().Name -eq 'OutDefaultCommand'
				} catch { }
			}
			if ($onScreen) { $fixed = @($fixed | ForEach-Object { $_ -replace '=auto$', '=always' }) }

			$steps = { & $exe @fixed @words }.GetSteppablePipeline()
			$steps.Begin($true)
		}
	}
	process {
		if ($steps) { $steps.Process($_) }
	}
	end {
		if ($steps) {
			$steps.End()
			return
		}

		$global:LASTEXITCODE = 0
		& $exe @fixed @words

		$code = $LASTEXITCODE
		if ($code) {
			$failure = { & $env:ComSpec /d /c exit $code }.GetSteppablePipeline()
			$failure.Begin($false)
			$failure.End()
			$global:LASTEXITCODE = $code
		}
	}
}

# A name is pointed at something by an alias, so that it can be pointed
# back: an alias of PowerShell's own cannot be taken away from inside a
# function, only changed.
function global:Use-QwreeyUnix {
	<# .SYNOPSIS Connects the Unix tools of a folder - of Git when none is given - or with -Off none at all. #>
	param([string]$Path, [switch]$Off)
	$unix = $QwreeyPwsh.Unix

	# Take back what the last call connected
	foreach ($name in @($unix.Saved.Keys)) {
		$was = $unix.Saved[$name]
		if ($was) {
			Set-Alias -Name $name -Value $was.Definition -Option $was.Options -Scope Global -Force
		} else {
			Remove-Item -LiteralPath "alias:$name" -Force -ErrorAction SilentlyContinue
		}
	}
	if ($unix.Added) {
		$env:PATH = (($env:PATH -split ';') | Where-Object { $_ -and $_ -ne $unix.Dir }) -join ';'
	}
	$unix.Saved = @{}
	$unix.Tools = @{}
	$unix.Dir = $null
	$unix.Added = $false
	$QwreeyPwsh.Lister = $null
	if ($Off) { return }

	# The folder, on the end of PATH
	if (-not $Path) { $Path = & $unix.Find }
	if ($Path -and -not [IO.Directory]::Exists($Path)) {
		Write-Warning "Use-QwreeyUnix: no folder $Path"
		$Path = $null
	}
	if ($Path) {
		$unix.Dir = $Path.TrimEnd('\')
		if (($env:PATH -split ';' | ForEach-Object { $_.TrimEnd('\') }) -notcontains $unix.Dir) {
			$env:PATH = $env:PATH.TrimEnd(';') + ';' + $unix.Dir
			$unix.Added = $true
		}
	}

	# ls, ll and la: left alone where there is nothing to run them with
	$eza = & $QwreeyPwsh.FindExe 'eza'
	if ($eza) {
		$QwreeyPwsh.Lister = @{ Exe = $eza; Args = @('--group-directories-first', '--icons=auto'); ls = @(); ll = @('-l'); la = @('-al') }
	} elseif ($unix.Dir -and [IO.File]::Exists((Join-Path $unix.Dir 'ls.exe'))) {
		$QwreeyPwsh.Lister = @{ Exe = (Join-Path $unix.Dir 'ls.exe'); Args = @('--color=auto', '--group-directories-first'); ls = @(); ll = @('-l'); la = @('-al') }
	}
	$targets = @{}
	if ($QwreeyPwsh.Lister) {
		foreach ($name in 'ls', 'll', 'la') {
			$unix.Tools[$name] = @{ Lister = $name }
			$targets[$name] = 'Invoke-QwreeyUnix'
		}
	}

	# A name with arguments of ours goes through the function, a bare one
	# straight to the program
	if ($unix.Dir) {
		foreach ($name in @($unix.Names) + @($unix.Args.Keys)) {
			$exe = Join-Path $unix.Dir "$name.exe"
			if (-not [IO.File]::Exists($exe)) { continue }
			$targets[$name] = $exe
			if ($unix.Args[$name]) {
				$unix.Tools[$name] = @{ Exe = $exe; Args = $unix.Args[$name] }
				$targets[$name] = 'Invoke-QwreeyUnix'
			}
		}
	}

	# Point the names, remembering what each was
	foreach ($name in $targets.Keys) {
		$was = Get-Alias -Name $name -Scope Global -ErrorAction SilentlyContinue
		$options = 'None'
		$unix.Saved[$name] = $null
		if ($was) {
			$unix.Saved[$name] = @{ Definition = $was.Definition; Options = $was.Options }
			$options = $was.Options
		}
		Set-Alias -Name $name -Value $targets[$name] -Option $options -Scope Global -Force
	}
}

Use-QwreeyUnix

# \name runs the program called name, past any alias or function in front of
# it - as a backslash does in bash and fish. "\ls" is the ls of Git even when
# ls is eza, and "\sort" is the sort of Windows, not the one of Git.
#
# PowerShell reads "\ls" as a path and fails to find it; the handler for
# commands not found then hands it the program. Whoever had that handler
# before (mise does, to install a missing tool) is still asked about the rest.
$qwreeyPrevious = $ExecutionContext.InvokeCommand.CommandNotFoundAction
$ExecutionContext.InvokeCommand.CommandNotFoundAction = {
	param($name, $lookup)
	if ($name.Length -gt 1 -and $name[0] -eq '\' -and $name.IndexOfAny([char[]]'\/', 1) -lt 0) {
		$program = $ExecutionContext.InvokeCommand.GetCommand($name.Substring(1), 'Application')
		if ($program) {
			$lookup.Command = $program
			$lookup.StopSearch = $true
			return
		}
	}
	if ($qwreeyPrevious) { $qwreeyPrevious.Invoke($name, $lookup) }
}.GetNewClosure()

Remove-Variable qwreeyPrevious -ErrorAction SilentlyContinue
