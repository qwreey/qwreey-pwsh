# Puts this shell on the profile lists of Windows Terminal and VS Code, and
# takes it off again. The one script here that writes outside the folder -
# and only when it is run; profile.ps1 never does. update.ps1 runs it with
# -Refresh, which changes only what was put on a list before.
#
# why not ConvertFrom-Json: Windows PowerShell 5.1 rejects the comments VS Code
# allows in settings.json, and writing back through ConvertTo-Json would drop
# the user's comments and layout. The file is edited as text instead.
#
#   .\terminal-profile.ps1            # add to each of the two that is installed
#   .\terminal-profile.ps1 -Show      # say where it is now, change nothing
#   .\terminal-profile.ps1 -Remove    # take it off both
#   .\terminal-profile.ps1 -Refresh   # rewrite the entries that are on a list, add none
#
#   Windows Terminal   gets a file of its own, Fragments\<Name>\<Name>.json. Its
#                      settings.json is not touched.
#   VS Code            gets one entry in "terminal.integrated.profiles.windows"
#                      of the user's settings.json. The rest of the file stays
#                      as it is, and the file as it was is copied to data\ first.
#
# Neither is made the default profile: that stays the choice of whoever runs
# this. Windows Terminal takes one program, so its entry names the first of
# Shells that is installed now: run this again after installing PowerShell 7.
# VS Code takes the list and picks at every start.
#
# Windows Terminal starts a profile that names no folder wherever the terminal
# itself was started, which from the Start menu is System32: its entry names
# StartIn. VS Code starts a terminal in the folder that is open, and is left to.
#
# -Refresh is for after an update of this folder: an entry that is not as this
# version would write it is written anew, so what was changed in it by hand or
# with -Shells and -Arguments goes; only the folder it names is kept. The entry
# as it was is copied to data\ first. A settings.json that cannot be read is
# left alone. Only the default Name and VSCodeSettings are looked at, unless
# they are given.
param(
	[switch]$Show,
	[switch]$Remove,
	[switch]$Refresh,
	[string]$Name = 'qpwsh',
	[string[]]$Shells = @('pwsh.exe', 'powershell.exe'),
	[string[]]$Arguments = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-NoExit', '-File'),
	[string]$StartIn = '%USERPROFILE%',   # the folder Windows Terminal opens the profile in; '' to name none
	[string]$FragmentRoot = (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\Fragments'),
	[string[]]$VSCodeSettings = @((Join-Path $env:APPDATA 'Code\User\settings.json')),
	[string]$BackupDir = (Join-Path $PSScriptRoot 'data')
)

$ErrorActionPreference = 'Stop'

$profilePath = Join-Path $PSScriptRoot 'profile.ps1'
$profilesKey = 'terminal.integrated.profiles.windows'
$fragmentPath = Join-Path (Join-Path $FragmentRoot $Name) ($Name + '.json')
# A fragment folder named on the command line is taken as an installed terminal
$terminalInstalled = $PSBoundParameters.ContainsKey('FragmentRoot') -or
	[bool](Get-Command wt.exe -CommandType Application -ErrorAction SilentlyContinue)
if ($Refresh -and $Remove) { throw 'Refresh and Remove do not go together.' }

# A refresh keeps the folder the entry names now, unless one is asked for
if ($Refresh -and -not $PSBoundParameters.ContainsKey('StartIn') -and [IO.File]::Exists($fragmentPath)) {
	try {
		$keptStartIn = ([IO.File]::ReadAllText($fragmentPath) | ConvertFrom-Json).profiles[0].startingDirectory
		if ($keptStartIn) { $StartIn = $keptStartIn }
	} catch {
		# An entry that cannot be read is written anew with the default
		$keptStartIn = $null
	}
}

# $Path with the home folder written as $HomeText where it lies under it, so
# the entry reads the same on every machine that keeps the folder in one place.
function Get-PortablePath([string]$Path, [string]$HomeText) {
	$homeDir = $env:USERPROFILE.TrimEnd('\') + '\'
	if ($Path.StartsWith($homeDir, [StringComparison]::OrdinalIgnoreCase)) {
		return $HomeText + '\' + $Path.Substring($homeDir.Length)
	}
	return $Path
}

# $Value as a JSON string, quotes included.
function ConvertTo-JsonText([string]$Value) {
	return '"' + $Value.Replace('\', '\\').Replace('"', '\"') + '"'
}

# The text of a file and whether it begins with a byte order mark; no text
# for a file that is not there. Bytes that are not UTF-8 are an error: read
# leniently they would come back changed when the file is written.
function Read-TextFile([string]$Path) {
	if (-not [IO.File]::Exists($Path)) { return @{ Text = ''; Mark = $false } }
	$bytes = [IO.File]::ReadAllBytes($Path)
	$mark = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
	$skip = 0
	if ($mark) { $skip = 3 }
	$strict = New-Object Text.UTF8Encoding $false, $true
	try { $text = $strict.GetString($bytes, $skip, $bytes.Length - $skip) }
	catch { throw "${Path}: not UTF-8 text. Nothing was changed." }
	return @{ Text = $text; Mark = $mark }
}

# The index of the first character at or after $Index that is neither white
# space nor inside a comment.
function Skip-JsoncSpace([string]$Text, [int]$Index) {
	while ($Index -lt $Text.Length) {
		$char = $Text[$Index]
		if ([char]::IsWhiteSpace($char)) { $Index++; continue }
		if ($char -ne '/' -or $Index + 1 -ge $Text.Length) { break }

		$next = $Text[$Index + 1]
		if ($next -eq '/') { $end = $Text.IndexOf("`n", $Index) + 1 }
		elseif ($next -eq '*') { $end = $Text.IndexOf('*/', $Index + 2) + 2 }
		else { break }
		# IndexOf gave -1: the comment runs to the end of the text
		if ($end -lt $Index + 2) { return $Text.Length }
		$Index = $end
	}
	return $Index
}

# The index of the quote that closes the string opening at $Index.
function Find-JsoncStringEnd([string]$Text, [int]$Index) {
	for ($at = $Index + 1; $at -lt $Text.Length; $at++) {
		if ($Text[$at] -eq '\') { $at++; continue }
		if ($Text[$at] -eq '"') { return $at }
	}
	throw 'a string is not closed'
}

# The object that opens at $Start: where it closes, and for each member its
# Key, where the key and the value start, where the value ends, and where the
# comma after it is (-1 for none). Comments and a comma after the last member,
# both of which VS Code allows, are stepped over.
function Get-JsoncObject([string]$Text, [int]$Start) {
	if ($Start -ge $Text.Length -or $Text[$Start] -ne '{') { throw 'expected an object' }
	$members = New-Object System.Collections.ArrayList
	$member = $null
	$expect = 'key'
	$depth = 1
	$index = $Start + 1

	while ($true) {
		$index = Skip-JsoncSpace $Text $index
		if ($index -ge $Text.Length) { throw 'an object is not closed' }
		$char = $Text[$index]

		if ($char -eq '"') {
			$end = Find-JsoncStringEnd $Text $index
			if ($depth -eq 1 -and $expect -eq 'key') {
				$member = @{
					Key = $Text.Substring($index + 1, $end - $index - 1)
					KeyStart = $index; ValueStart = -1; ValueEnd = -1; Comma = -1
				}
				$expect = 'colon'
			} elseif ($depth -eq 1 -and $expect -eq 'value') {
				$member.ValueStart = $index
				$member.ValueEnd = $end + 1
				$expect = 'comma'
			}
			$index = $end + 1
			continue
		}

		if ($char -eq '{' -or $char -eq '[') {
			if ($depth -eq 1 -and $expect -eq 'value') {
				$member.ValueStart = $index
				$expect = 'close'
			}
			$depth++
			$index++
			continue
		}

		if ($char -eq '}' -or $char -eq ']') {
			$depth--
			if ($depth -eq 1 -and $expect -eq 'close') {
				$member.ValueEnd = $index + 1
				$expect = 'comma'
			}
			if ($depth -eq 0) {
				if ($member) { [void]$members.Add($member) }
				return @{ Close = $index; Members = $members }
			}
			$index++
			continue
		}

		if ($depth -eq 1 -and $expect -eq 'colon' -and $char -eq ':') {
			$expect = 'value'
		} elseif ($depth -eq 1 -and $expect -eq 'comma' -and $char -eq ',') {
			$member.Comma = $index
			[void]$members.Add($member)
			$member = $null
			$expect = 'key'
		} elseif ($depth -eq 1 -and $expect -eq 'value') {
			# a number, true, false or null: it runs to the next separator
			$end = $index
			while ($end -lt $Text.Length -and ',}]/'.IndexOf($Text[$end]) -lt 0 -and
				-not [char]::IsWhiteSpace($Text[$end])) { $end++ }
			$member.ValueStart = $index
			$member.ValueEnd = $end
			$expect = 'comma'
			$index = $end
			continue
		}
		$index++
	}
}

# The member of an object that has $Key, $null when it has none.
function Get-JsoncMember($Object, [string]$Key) {
	foreach ($member in $Object.Members) {
		if ($member.Key -ceq $Key) { return $member }
	}
	return $null
}

# The white space the line holding $Index begins with.
function Get-LineIndent([string]$Text, [int]$Index) {
	$lineStart = 0
	if ($Index -gt 0) { $lineStart = $Text.LastIndexOf([char]10, $Index - 1) + 1 }
	$end = $lineStart
	while ($end -lt $Text.Length -and ($Text[$end] -eq ' ' -or $Text[$end] -eq "`t")) { $end++ }
	return $Text.Substring($lineStart, $end - $lineStart)
}

# One step of indentation as the text writes it: the white space before the
# first key that has a line of its own, four spaces (what VS Code writes)
# when there is none.
function Get-IndentUnit([string]$Text) {
	$match = [regex]::Match($Text, '(?m)^([ \t]+)"')
	if ($match.Success) { return $match.Groups[1].Value }
	return '    '
}

# Where a new line can start after $Index: past the comments that follow on
# the same line, so they stay with what they were written beside. $Index
# itself when something else follows there, or a comment runs over the line.
function Get-LineTail([string]$Text, [int]$Index) {
	$at = $Index
	while ($at -lt $Text.Length) {
		$char = $Text[$at]
		if ($char -eq ' ' -or $char -eq "`t") { $at++; continue }
		if ($char -eq "`r" -or $char -eq "`n") { return $at }
		if ($char -ne '/' -or $at + 1 -ge $Text.Length) { return $Index }

		if ($Text[$at + 1] -eq '/') {
			$end = $Text.IndexOf("`n", $at)
			if ($end -lt 0) { return $Text.Length }
			if ($Text[$end - 1] -eq "`r") { $end-- }
			return $end
		}
		if ($Text[$at + 1] -ne '*') { return $Index }
		$end = $Text.IndexOf('*/', $at + 2)
		if ($end -lt 0 -or $Text.IndexOf("`n", $at, $end - $at) -ge 0) { return $Index }
		$at = $end + 2
	}
	return $Index
}

# $Text with the member $Key of the object opening at $Start holding $Lines,
# each line after the first indented like the member: in place of the value
# the member has, or as a new member after the last one.
function Set-JsoncMember([string]$Text, [int]$Start, [string]$Key, [string[]]$Lines, [string]$Unit, [string]$Newline) {
	$object = Get-JsoncObject $Text $Start
	$outer = Get-LineIndent $Text $Start

	$member = Get-JsoncMember $object $Key
	if ($member) {
		$value = $Lines -join ($Newline + (Get-LineIndent $Text $member.KeyStart))
		return $Text.Substring(0, $member.ValueStart) + $value + $Text.Substring($member.ValueEnd)
	}

	# An object with no member is opened up: one line for the member, the closing brace on its own
	if ($object.Members.Count -eq 0) {
		$indent = $outer + $Unit
		$inside = $Text.Substring($Start + 1, $object.Close - $Start - 1)
		if (-not $inside.Trim()) { $inside = $Newline + $outer }
		$line = $Newline + $indent + (ConvertTo-JsonText $Key) + ': ' + ($Lines -join ($Newline + $indent))
		return $Text.Substring(0, $Start + 1) + $line + $inside + $Text.Substring($object.Close)
	}

	# Indented like the first member where that one has a line of its own
	$first = $object.Members[0]
	$last = $object.Members[$object.Members.Count - 1]
	$indent = $outer + $Unit
	if ($Text.LastIndexOf([char]10, $first.KeyStart) -gt $Start) { $indent = Get-LineIndent $Text $first.KeyStart }
	$line = $Newline + $indent + (ConvertTo-JsonText $Key) + ': ' + ($Lines -join ($Newline + $indent))

	# A comma after the last member is kept as the style of the file
	if ($last.Comma -ge 0) { return $Text.Insert((Get-LineTail $Text ($last.Comma + 1)), $line + ',') }
	return $Text.Insert((Get-LineTail $Text $last.ValueEnd), $line).Insert($last.ValueEnd, ',')
}

# $Text without the member $Key of the object opening at $Start, and without
# the line and the comma that were there for it alone: what Set-JsoncMember
# added, taken out again.
function Remove-JsoncMember([string]$Text, [int]$Start, [string]$Key) {
	$object = Get-JsoncObject $Text $Start
	$member = Get-JsoncMember $object $Key
	if (-not $member) { return $Text }
	$position = $object.Members.IndexOf($member)

	# From the line break before the member, when only white space lies between
	$from = $member.KeyStart
	$lineBreak = $Text.LastIndexOf([char]10, $from)
	if ($lineBreak -gt $Start -and -not $Text.Substring($lineBreak, $from - $lineBreak).Trim()) {
		$from = $lineBreak
		if ($Text[$from - 1] -eq "`r") { $from-- }
	}
	$to = $member.ValueEnd
	if ($member.Comma -ge 0) { $to = $member.Comma + 1 }
	$Text = $Text.Remove($from, $to - $from)

	# The last member took no comma of its own: the one before it gives up its separator
	if ($member.Comma -lt 0 -and $position -gt 0) {
		$Text = $Text.Remove($object.Members[$position - 1].Comma, 1)
	}

	# An object left with nothing but white space is closed up again
	if ($object.Members.Count -eq 1) {
		$close = (Get-JsoncObject $Text $Start).Close
		if (-not $Text.Substring($Start + 1, $close - $Start - 1).Trim()) {
			$Text = $Text.Remove($Start + 1, $close - $Start - 1)
		}
	}
	return $Text
}

# What the fragment file of Windows Terminal should hold.
function Get-FragmentText {
	$shell = $Shells[$Shells.Count - 1]
	foreach ($candidate in $Shells) {
		if (Get-Command $candidate -CommandType Application -ErrorAction SilentlyContinue) {
			$shell = $candidate
			break
		}
	}
	$quotedPath = '"' + (Get-PortablePath $profilePath '%USERPROFILE%') + '"'
	$commandLine = (@($shell) + $Arguments + $quotedPath) -join ' '

	$members = @(
		'"name": ' + (ConvertTo-JsonText $Name)
		'"commandline": ' + (ConvertTo-JsonText $commandLine)
	)
	if ($StartIn) { $members += '"startingDirectory": ' + (ConvertTo-JsonText $StartIn) }

	$lines = @(
		'{'
		"`t" + '"profiles": ['
		"`t`t" + '{'
		"`t`t`t" + ($members -join (",`n`t`t`t"))
		"`t`t" + '}'
		"`t" + ']'
		'}'
	)
	return ($lines -join "`n") + "`n"
}

# The lines of the value VS Code gets for the profile, the inner ones one
# $Unit in.
function Get-EntryLines([string]$Unit) {
	$shellList = ($Shells | ForEach-Object { ConvertTo-JsonText $_ }) -join ', '
	$argumentList = (@($Arguments) + (Get-PortablePath $profilePath '${env:USERPROFILE}') |
		ForEach-Object { ConvertTo-JsonText $_ }) -join ', '
	return @(
		'{'
		$Unit + '"path": [' + $shellList + '],'
		$Unit + '"args": [' + $argumentList + ']'
		'}'
	)
}

# The text of a settings.json with the profile put in, or taken out.
function Edit-Settings([string]$Text, [bool]$Removing) {
	$newline = "`n"
	if ($Text.Contains("`r`n")) { $newline = "`r`n" }
	$unit = Get-IndentUnit $Text
	if (-not $Text.Trim()) {
		if ($Removing) { return $Text }
		$Text = '{}' + $newline
	}
	$start = Skip-JsoncSpace $Text 0
	$profiles = Get-JsoncMember (Get-JsoncObject $Text $start) $profilesKey

	if ($Removing) {
		if (-not $profiles) { return $Text }
		$without = Remove-JsoncMember $Text $profiles.ValueStart $Name
		if ($without -ceq $Text) { return $Text }

		# The list goes too when the profile was all it held
		if ($without[$profiles.ValueStart + 1] -eq '}') { $without = Remove-JsoncMember $without $start $profilesKey }
		return $without
	}

	if (-not $profiles) {
		$Text = Set-JsoncMember $Text $start $profilesKey @('{}') $unit $newline
		$profiles = Get-JsoncMember (Get-JsoncObject $Text $start) $profilesKey
	}
	return Set-JsoncMember $Text $profiles.ValueStart $Name (Get-EntryLines $unit) $unit $newline
}

# Where the profile is on Windows Terminal: 'absent' when that is not
# installed, 'off', 'stale' for an entry this script would write differently
# now, or 'on'.
function Get-TerminalState {
	if ([IO.File]::Exists($fragmentPath)) {
		if ([IO.File]::ReadAllText($fragmentPath) -ceq (Get-FragmentText)) { return 'on' }
		return 'stale'
	}
	if ($terminalInstalled) { return 'off' }
	return 'absent'
}

# The same for the text of a settings.json: 'off', 'stale' or 'on'. How the
# entry is laid out does not count: white space is left out of the comparison.
function Get-TextState([string]$Text) {
	if (-not $Text.Trim()) { return 'off' }
	$profiles = Get-JsoncMember (Get-JsoncObject $Text (Skip-JsoncSpace $Text 0)) $profilesKey
	if (-not $profiles) { return 'off' }
	$entry = Get-JsoncMember (Get-JsoncObject $Text $profiles.ValueStart) $Name
	if (-not $entry) { return 'off' }

	$have = $Text.Substring($entry.ValueStart, $entry.ValueEnd - $entry.ValueStart) -replace '\s', ''
	$want = ((Get-EntryLines '') -join '') -replace '\s', ''
	if ($have -ceq $want) { return 'on' }
	return 'stale'
}

# The same for one settings.json of VS Code, 'absent' when its folder is not
# there.
function Get-SettingsState([string]$Path) {
	if (-not [IO.Directory]::Exists((Split-Path $Path))) { return 'absent' }
	$text = (Read-TextFile $Path).Text
	try { return Get-TextState $text }
	catch { throw "${Path}: $($_.Exception.Message). Nothing was changed." }
}

# Brings Windows Terminal to the state asked for.
function Update-Terminal([string]$State) {
	if ($Remove) {
		if ($State -ne 'on' -and $State -ne 'stale') { return }
		[IO.File]::Delete($fragmentPath)
		$folder = Split-Path $fragmentPath
		if (-not [IO.Directory]::GetFileSystemEntries($folder).Count) { [IO.Directory]::Delete($folder) }
		return
	}
	if ($State -ne 'off' -and $State -ne 'stale') { return }
	if ($Refresh -and $State -ne 'stale') { return }
	if ($State -eq 'stale') {
		# Kept, as the entry may hold what somebody put in by hand
		[void][IO.Directory]::CreateDirectory($BackupDir)
		$backupName = 'terminal-fragment-{0:yyyyMMdd-HHmmss}.json' -f (Get-Date)
		[IO.File]::Copy($fragmentPath, (Join-Path $BackupDir $backupName), $true)
	}
	[void][IO.Directory]::CreateDirectory((Split-Path $fragmentPath))
	[IO.File]::WriteAllText($fragmentPath, (Get-FragmentText), (New-Object Text.UTF8Encoding $false))
}

# Brings one settings.json to the state asked for, after copying the file as
# it was to the backup folder.
function Update-Settings([string]$Path, [string]$State) {
	$wanted = 'on'
	if ($Remove) { $wanted = 'off' }
	if ($State -eq 'absent' -or $State -eq $wanted) { return }
	if ($Refresh -and $State -ne 'stale') { return }

	$file = Read-TextFile $Path
	try {
		$edited = Edit-Settings $file.Text ([bool]$Remove)
		# Read back before anything is written: the edit has to scan, and to hold what was asked for
		if ((Get-TextState $edited) -ne $wanted) { throw 'the edit did not come out as it should' }
	} catch { throw "${Path}: $($_.Exception.Message). Nothing was changed." }
	if ($edited -ceq $file.Text) { return }

	# Written beside the file and swapped in, so a write cut short leaves the old file whole
	$draft = $Path + '.' + $Name + '.tmp'
	[IO.File]::WriteAllText($draft, $edited, (New-Object Text.UTF8Encoding $file.Mark))
	if (-not [IO.File]::Exists($Path)) {
		[IO.File]::Move($draft, $Path)
		return
	}
	[void][IO.Directory]::CreateDirectory($BackupDir)
	$editor = Split-Path (Split-Path (Split-Path $Path)) -Leaf
	$backupName = '{0}-settings-{1:yyyyMMdd-HHmmss}.json' -f $editor, (Get-Date)
	[IO.File]::Copy($Path, (Join-Path $BackupDir $backupName), $true)
	[IO.File]::Replace($draft, $Path, [NullString]::Value)
}

# One line of the report: what, its state in words, and the file it is in.
function Format-State([string]$What, [string]$State, [string]$Path) {
	$words = @{
		absent = 'not installed, skipped'
		off    = 'off'
		on     = 'on'
		stale  = 'on, but not as this script would write it now: run it again'
		unread = 'could not be read, left as it is'
	}
	$line = '{0,-17}: {1}' -f $What, $words[$State]
	if ($State -eq 'on' -or $State -eq 'stale') { $line += "  ($Path)" }
	return $line
}

$targets = @(@{ What = 'Windows Terminal'; Path = $fragmentPath; Settings = $false })
foreach ($path in $VSCodeSettings) { $targets += @{ What = 'VS Code'; Path = $path; Settings = $true } }

# Change, then report by reading everything back
$failed = @()
foreach ($target in $targets) {
	if (-not $target.Settings) { $state = Get-TerminalState }
	elseif (-not $Refresh) { $state = Get-SettingsState $target.Path }
	else {
		# A refresh comes with an update: a file nobody asked to change does not stop it
		try { $state = Get-SettingsState $target.Path } catch { $state = 'unread' }
	}
	if (-not $Show -and $state -ne 'unread') {
		if ($target.Settings) {
			Update-Settings $target.Path $state
			$state = Get-SettingsState $target.Path
		} else {
			Update-Terminal $state
			$state = Get-TerminalState
		}
		$reached = $state -eq 'absent' -or ($Remove -and $state -eq 'off') -or (-not $Remove -and $state -eq 'on') -or
			($Refresh -and $state -eq 'off')
		if (-not $reached) { $failed += $target.What }
	}
	Format-State $target.What $state $target.Path
}
if ($failed.Count) { throw "Not changed: $($failed -join ', ')" }
