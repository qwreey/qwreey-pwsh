# Runs terminal-profile.ps1 against settings files made up in a temp folder
# and says for each whether adding, adding again and removing did what they
# should, then the same for -Refresh. The real Windows Terminal and VS Code
# are not touched.
param(
	[string]$Root = (Split-Path $PSScriptRoot -Parent),
	[string]$Work = (Join-Path $env:TEMP 'qwreey-pwsh-terminal-profile')
)
$ErrorActionPreference = 'Stop'
$script = Join-Path $Root 'terminal-profile.ps1'
"PS $($PSVersionTable.PSVersion)"

$marker = Join-Path $Work 'qwreey-pwsh-terminal-profile'
if (Test-Path -LiteralPath $Work) {
	# Only a folder this script made is ever removed.
	if (-not (Test-Path -LiteralPath $marker)) {
		Write-Error "$Work exists and was not made by this script; not touching it."
		exit 1
	}
	Remove-Item -LiteralPath $Work -Recurse -Force
}
[void](New-Item -ItemType Directory -Force $Work)
Set-Content $marker 'fixture'

$utf8 = New-Object Text.UTF8Encoding $false
$korean = [string][char]0xD55C + [char]0xAE00
$other = '"Git Bash": { "path": "C:\\Program Files\\Git\\bin\\bash.exe" }'

# Settings files as people have them. Text is what the file holds ($null for
# no file), Mark whether it begins with a byte order mark, Back whether
# removing is expected to give the file back byte for byte.
$cases = @(
	@{ Name = 'no file'; Text = $null; Back = $false }
	@{ Name = 'empty object'; Text = "{}`n"; Back = $true }
	@{ Name = 'empty object over two lines: closed up when the profile is taken out'; Text = "{`n}`n"; Back = $false }
	@{
		Name = 'an empty profile list: goes with the profile'
		Text = "{`n    `"terminal.integrated.profiles.windows`": {}`n}`n"; Back = $false
	}
	@{
		Name = 'comments after the last member, without and with a comma'
		Back = $true
		Text = @(
			'{'
			'    "terminal.integrated.profiles.windows": {'
			'        ' + $other + ' /* kept */ // here'
			'    },'
			'    "editor.fontSize": 14, // the last one'
			'}'
			''
		) -join "`n"
	}
	@{ Name = 'one line'; Text = '{"editor.fontSize": 14}'; Back = $true }
	@{
		Name = 'spaces, CRLF, byte order mark, comments, comma after the last'
		Mark = $true; Back = $true
		Text = @(
			"// settings of $korean"
			'{'
			'    /* fonts */'
			'    "editor.fontSize": 14, // not { a brace'
			'    "files.exclude": { "**/.git": true, "a}b": false },'
			'    "window.title": "// not a comment, \"quoted\" { [",'
			'}'
			''
		) -join "`r`n"
	}
	@{
		Name = 'tabs, a profile list with another profile in it'
		Back = $true
		Text = @(
			'{'
			"`t" + '"terminal.integrated.profiles.windows": {'
			"`t`t" + $other
			"`t" + '},'
			"`t" + '"terminal.integrated.defaultProfile.windows": "Git Bash"'
			'}'
			''
		) -join "`n"
	}
	@{
		Name = 'the profile is there already, written by hand and out of date'
		Back = $false
		Text = @(
			'{'
			'  "terminal.integrated.profiles.windows": {'
			'    "qpwsh": { "path": "powershell.exe" },'
			'    ' + $other
			'  }'
			'}'
			''
		) -join "`n"
	}
	@{ Name = 'not JSON'; Text = "hello`n"; Fails = $true }
	@{ Name = 'not UTF-8'; Bytes = [byte[]](0x7B, 0x7D, 0x20, 0x2F, 0x2F, 0x20, 0xE9, 0x0A); Fails = $true }
)

# 'ok' when the two are equal, 'DIFFERS' when not.
function Compare-Bytes([byte[]]$One, [byte[]]$Other) {
	if ([Convert]::ToBase64String($One) -ceq [Convert]::ToBase64String($Other)) { return 'ok' }
	return 'DIFFERS'
}

# The file as bytes, none for a file that is not there.
function Read-Bytes([string]$Path) {
	if (Test-Path -LiteralPath $Path) { return ,[IO.File]::ReadAllBytes($Path) }
	return ,[byte[]]@()
}

$number = 0
foreach ($case in $cases) {
	$number++
	"--- $($case.Name)"
	$caseDir = Join-Path $Work "case$number"
	$settings = Join-Path $caseDir 'Code\User\settings.json'
	[void](New-Item -ItemType Directory -Force (Split-Path $settings))
	if ($null -ne $case.Text) {
		[IO.File]::WriteAllText($settings, $case.Text, (New-Object Text.UTF8Encoding ([bool]$case.Mark)))
	}
	if ($case.Bytes) { [IO.File]::WriteAllBytes($settings, $case.Bytes) }
	$run = @{
		FragmentRoot = Join-Path $caseDir 'Fragments'
		VSCodeSettings = $settings
		BackupDir = Join-Path $caseDir 'backup'
	}
	$fragment = Join-Path $run.FragmentRoot 'qpwsh\qpwsh.json'
	$before = Read-Bytes $settings

	if ($case.Fails) {
		try { & $script @run | ForEach-Object { "    $_" }; '    DIFFERS: no error' }
		catch { "    error, as it should: $($_.Exception.Message)" }
		"    file untouched: $(Compare-Bytes $before (Read-Bytes $settings))"
		continue
	}

	& $script @run -Show | ForEach-Object { "    before: $_" }
	& $script @run | ForEach-Object { "    add   : $_" }
	$added = Read-Bytes $settings
	$text = $utf8.GetString($added).TrimStart([char]0xFEFF)

	if ($case.Mark) { "    byte order mark kept: $(Compare-Bytes $before[0..2] $added[0..2])" }

	# ConvertFrom-Json of Windows PowerShell 5.1 cannot read comments
	try {
		$entry = ($text | ConvertFrom-Json).'terminal.integrated.profiles.windows'.qpwsh
		"    reads as JSON: path $($entry.path -join ' | '), last argument $($entry.args[-1])"
	} catch {
		if ($PSVersionTable.PSVersion.Major -ge 6) { "    reads as JSON: DIFFERS: $($_.Exception.Message)" }
		else { '    reads as JSON: not tried, this PowerShell cannot read comments' }
	}
	"    backups: $(@(Get-ChildItem $run.BackupDir -ErrorAction SilentlyContinue).Count)"

	& $script @run | Out-Null
	"    add again changes nothing: $(Compare-Bytes $added (Read-Bytes $settings))"
	$written = ([IO.File]::ReadAllText($fragment) | ConvertFrom-Json).profiles[0]
	"    fragment: $($written.commandline)"
	"    fragment starts in: $($written.startingDirectory)"

	& $script @run -Remove | ForEach-Object { "    remove: $_" }
	if ($case.Back) { "    file is back as it was: $(Compare-Bytes $before (Read-Bytes $settings))" }
	else { "    file after: $($utf8.GetString((Read-Bytes $settings)) -replace '\r?\n', ' / ')" }
	"    fragment folder gone: $(-not (Test-Path (Split-Path $fragment)))"
	"    nothing left beside the file: $(@(Get-ChildItem (Split-Path $settings)).Count -eq 1)"
}

"--- the whole file after adding, two of the cases"
foreach ($number in 5, 7) {
	$caseDir = Join-Path $Work "case$number"
	$settings = Join-Path $caseDir 'Code\User\settings.json'
	& $script -FragmentRoot (Join-Path $caseDir 'Fragments') -VSCodeSettings $settings -BackupDir (Join-Path $caseDir 'backup') | Out-Null
	"  $($cases[$number - 1].Name)"
	$utf8.GetString([IO.File]::ReadAllBytes($settings)).TrimStart([char]0xFEFF) -split "\r?\n" | ForEach-Object { "  |$_|" }
}

"--- VS Code not installed"
& $script -VSCodeSettings (Join-Path $Work 'nowhere\Code\User\settings.json') -FragmentRoot (Join-Path $Work 'nowhere\Fragments') -Show |
	ForEach-Object { "    $_" }

# The folders of one refresh case, the settings file holding $Text.
function New-RefreshCase([string]$Label, [string]$Text) {
	$caseDir = Join-Path $Work $Label
	$settings = Join-Path $caseDir 'Code\User\settings.json'
	[void](New-Item -ItemType Directory -Force (Split-Path $settings))
	[IO.File]::WriteAllText($settings, $Text, $utf8)
	return @{
		FragmentRoot = Join-Path $caseDir 'Fragments'
		VSCodeSettings = $settings
		BackupDir = Join-Path $caseDir 'backup'
	}
}

# The folder the fragment of a case names, '(none)' when it names none.
function Get-StartIn($Run) {
	$fragment = Join-Path $Run.FragmentRoot 'qpwsh\qpwsh.json'
	$named = ([IO.File]::ReadAllText($fragment) | ConvertFrom-Json).profiles[0].startingDirectory
	if ($named) { return $named }
	return '(none)'
}

"--- refresh: nothing was put on a list, so nothing is added"
$run = New-RefreshCase 'refresh-off' "{}`n"
$before = Read-Bytes $run.VSCodeSettings
& $script @run -Refresh | ForEach-Object { "    $_" }
"    no fragment written: $(-not (Test-Path $run.FragmentRoot))"
"    settings untouched: $(Compare-Bytes $before (Read-Bytes $run.VSCodeSettings))"

"--- refresh: entries as an older version wrote them are written anew"
$stale = "{`n  `"terminal.integrated.profiles.windows`": {`n    `"qpwsh`": { `"path`": `"powershell.exe`" }`n  }`n}`n"
$run = New-RefreshCase 'refresh-stale' $stale
[void](New-Item -ItemType Directory -Force (Join-Path $run.FragmentRoot 'qpwsh'))
& $script -FragmentRoot $run.FragmentRoot -VSCodeSettings (Join-Path $Work 'nowhere\Code\User\settings.json') -StartIn '' | Out-Null
"    fragment starts in, before: $(Get-StartIn $run)"
& $script @run -Show | ForEach-Object { "    before : $_" }
& $script @run -Refresh | ForEach-Object { "    refresh: $_" }
"    fragment starts in, after: $(Get-StartIn $run)"
"    the entries as they were are kept: $(@(Get-ChildItem $run.BackupDir).Name -replace '-\d{8}-\d{6}', '' -join ', ')"
$refreshed = Read-Bytes $run.VSCodeSettings
& $script @run -Refresh | Out-Null
"    refresh again changes nothing: $(Compare-Bytes $refreshed (Read-Bytes $run.VSCodeSettings))"

"--- refresh: a folder chosen with -StartIn is kept"
$run = New-RefreshCase 'refresh-kept' "{}`n"
& $script @run -StartIn 'D:\work' -Shells 'powershell.exe' | Out-Null
& $script @run -Refresh | ForEach-Object { "    refresh: $_" }
"    fragment starts in, after: $(Get-StartIn $run)"

"--- refresh: a settings file that cannot be read is left alone"
$run = New-RefreshCase 'refresh-unread' "hello`n"
$before = Read-Bytes $run.VSCodeSettings
try { & $script @run -Refresh | ForEach-Object { "    $_" } } catch { "    DIFFERS: $($_.Exception.Message)" }
"    settings untouched: $(Compare-Bytes $before (Read-Bytes $run.VSCodeSettings))"

"--- refresh with remove"
try { & $script @run -Refresh -Remove | Out-Null; '    DIFFERS: no error' }
catch { "    error, as it should: $($_.Exception.Message)" }
