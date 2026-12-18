# Completions for the commands PowerShell knows nothing about.
#
# This file is dot-sourced into the global scope: the scripts mise and
# carapace print define their completers there.

# The script a tool prints to set itself up, or '' when the tool fails.
#
# It is kept in data/cache so the tool is not started on every launch. A copy
# is good as long as the executable it came from has the same path, size and
# date - and $With, whatever else the answer depends on, reads the same.
function Get-QwreeyInitScript([string]$Name, [string]$Exe, [string[]]$Arguments, [string]$With = '') {
	$cacheDir = Join-Path $QwreeyPwsh.Data 'cache'
	$file = Join-Path $cacheDir "$Name.ps1"

	# Take the cached copy if it is of this executable
	$stamp = ''
	try {
		$item = Get-Item -LiteralPath $Exe -ErrorAction Stop
		$stamp = "# $Exe $($item.Length) $($item.LastWriteTimeUtc.Ticks)"
		if ($With) { $stamp += " $With" }
		if ([IO.File]::Exists($file)) {
			$lines = [IO.File]::ReadAllLines($file)
			if ($lines.Count -gt 1 -and $lines[0] -eq $stamp) {
				return ($lines[1..($lines.Count - 1)] -join "`n")
			}
		}
	} catch { }

	# Ask the tool
	$text = (& $Exe @Arguments 2>$null | Out-String)
	if ($LASTEXITCODE -ne 0 -or -not $text.Trim()) { return '' }

	# Keep the answer for next time
	if ($stamp) {
		try {
			[void][IO.Directory]::CreateDirectory($cacheDir)
			[IO.File]::WriteAllText($file, $stamp + "`n" + $text, (New-Object Text.UTF8Encoding $false))
		} catch { }
	}

	return $text
}

# carapace is only taken on PowerShell 7. Its script does not work on Windows
# PowerShell 5.1: the escape character is spelled the PowerShell 7 way,
# ConvertFrom-Json there hands a JSON array over as one object, and the empty
# argument that stands for "nothing typed yet" is dropped on the way to the
# program. Patching the first two was tried; the third is not ours to fix.
$qwreeyCarapace = $null
if ($PSVersionTable.PSVersion.Major -ge 7) { $qwreeyCarapace = Find-QwreeyExe 'carapace' }

# git: asked of git itself, where carapace is not in use.
if (-not $qwreeyCarapace -and (Find-QwreeyExe 'git')) {
	Import-Module (Join-Path $QwreeyPwsh.Root 'lib\git-completion.psm1') -DisableNameChecking
}

# mise completes itself.
$qwreeyTool = Find-QwreeyExe 'mise'
if ($qwreeyTool) {
	$qwreeyInit = Get-QwreeyInitScript 'mise-completion' $qwreeyTool @('completion', 'pwsh')
	if ($qwreeyInit) { Invoke-Expression $qwreeyInit }
}

# carapace, if it is installed (mise use -g carapace): descriptions for every
# option of git and of several hundred other commands.
if ($qwreeyCarapace) {
	# carapace's candidates, in the form the pager lays out.
	#
	# carapace hands each candidate over as one colored string, "name (description)".
	# The wrapper takes it apart again: name to list, description as tooltip.
	#
	# It replaces the color of the name. carapace picks from the terminal's 16
	# colors, and its blue, magenta and dimmed yellow are close to unreadable
	# on a dark background.
	#
	# It gets the descriptions whole. For PowerShell carapace cuts every one at
	# 80 characters; where it has cut one, the same question is asked once more
	# in its "export" format, which does not. The words are put together the
	# way carapace's own script does it.
	$_qwreey_carapace_completer = {
		param($wordToComplete, $commandAst, $cursorPosition)

		$escape = [string][char]27
		$ansi = "$escape\[[0-9;]*m"
		$palette = @{
			30 = '138;138;138'; 31 = '255;107;107'; 32 = '135;215;135'; 33 = '215;175;95'
			34 = '105;142;255'; 35 = '199;146;234'; 36 = '95;215;215';  37 = '208;208;208'
			90 = '138;138;138'; 91 = '255;135;135'; 92 = '168;230;161'; 93 = '255;215;135'
			94 = '135;175;255'; 95 = '215;175;255'; 96 = '135;229;229'; 97 = '255;255;255'
		}
		$results = @(& $_carapace_completer $wordToComplete $commandAst $cursorPosition)

		# Look for a description that was cut
		$whole = $null
		$cut = $false
		foreach ($result in $results) {
			if ($result -is [System.Management.Automation.CompletionResult] -and $result.ListItemText -match '\.\.\.\)') { $cut = $true; break }
		}

		# Ask again for the descriptions whole
		if ($cut -and $QwreeyPwsh.Carapace) {
			try {
				$words = @()
				foreach ($element in $commandAst.CommandElements) {
					if ($element.Extent.StartOffset -gt $cursorPosition) { break }
					$word = $element.Extent.Text
					if ($element.Extent.EndOffset -gt $cursorPosition) {
						$word = $word.Substring(0, $word.Length - ($element.Extent.EndOffset - $cursorPosition))
					}
					$word = $word.Trim("'")
					if (-not $word) { $word = '""' }
					$words += $word
				}
				if (-not $wordToComplete) { $words += '' }
				$exported = & $QwreeyPwsh.Carapace ($words[0] -replace '\.exe$', '') export @words 2>$null | ConvertFrom-Json
				$whole = @{}
				foreach ($value in $exported.values) {
					if ($value.description) { $whole[[string]$value.display] = [string]$value.description }
				}
			} catch { $whole = $null }
		}

		# Take each candidate apart
		foreach ($result in $results) {
			if ($result -isnot [System.Management.Automation.CompletionResult]) { $result; continue }

			$listed = $result.ListItemText
			$plain = [regex]::Replace($listed, $ansi, '')
			$name = $plain
			$tip = $plain
			if ($plain -match '^(.+?) \((.*)\)$') {
				$name = $Matches[1]
				if ($Matches[2]) { $tip = $Matches[2] }
			}
			if ($whole -and $whole.ContainsKey($name)) { $tip = $whole[$name] }

			$color = ''
			$lead = [regex]::Match($listed, "^(?:$ansi)+").Value
			if ($lead -match '[\[;]38;[25];') {
				$color = $lead   # already a 256-color or true color: its own choice
			} else {
				foreach ($code in [regex]::Matches($lead, '[0-9]+')) {
					$rgb = $palette[[int]$code.Value]
					if ($rgb) { $color = "$escape[38;2;${rgb}m" }
				}
			}

			$type = $result.ResultType
			if ($name.StartsWith('-')) { $type = 'ParameterName' }
			New-Object System.Management.Automation.CompletionResult $result.CompletionText, ($color + $name), $type, $tip
		}
	}

	# carapace's script names every command it completes at the time it is
	# made, and among them are the user's own: one for each .yaml right in the
	# specs folder, called what the file is called. A kept copy knows nothing
	# of a spec added since, so the file names are part of what it is good for.
	$qwreeySpecDir = $env:XDG_CONFIG_HOME
	if (-not $qwreeySpecDir) { $qwreeySpecDir = $env:APPDATA }
	$qwreeySpecDir = Join-Path $qwreeySpecDir 'carapace\specs'
	$qwreeySpecs = ''
	if ([IO.Directory]::Exists($qwreeySpecDir)) {
		$qwreeySpecs = @(foreach ($qwreeySpecFile in [IO.Directory]::GetFiles($qwreeySpecDir, '*.yaml')) {
			[IO.Path]::GetFileName($qwreeySpecFile)
		}) -join ','
	}

	$QwreeyPwsh.Carapace = $qwreeyCarapace
	$qwreeyInit = Get-QwreeyInitScript 'carapace' $qwreeyCarapace @('_carapace', 'powershell') $qwreeySpecs
	if ($qwreeyInit) {
		# carapace's completer is registered through the wrapper above. If
		# carapace ever words these lines differently, nothing is replaced
		# and its script runs as it is.
		$qwreeyInit = $qwreeyInit.Replace('-ScriptBlock $_carapace_completer', '-ScriptBlock $_qwreey_carapace_completer')
		Invoke-Expression $qwreeyInit
	}
}

Remove-Variable qwreeyTool, qwreeyInit, qwreeyCarapace, _qwreey_carapace_completer -ErrorAction SilentlyContinue
Remove-Variable qwreeySpecDir, qwreeySpecs, qwreeySpecFile -ErrorAction SilentlyContinue
Remove-Item function:Get-QwreeyInitScript -ErrorAction SilentlyContinue
