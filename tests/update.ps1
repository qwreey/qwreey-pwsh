# Runs update.ps1 between two clones made in a temp folder: one stands for the
# remote and gets new commits, the other is updated from it with the answers
# given to its questions. Says for each case what was asked, what was said and
# whether the clone moved; DIFFERS marks what is not as it should be. The
# real folder, remote and terminal profiles are not touched.
#
# -Keep leaves the clones there with one commit waiting, and says how to try
# the questions by hand.
param(
	[string]$Root = (Split-Path $PSScriptRoot -Parent),
	[string]$Work = (Join-Path $env:TEMP 'qwreey-pwsh-update'),
	[switch]$Keep
)
$ErrorActionPreference = 'Continue'
"PS $($PSVersionTable.PSVersion)"

$marker = Join-Path $Work 'qwreey-pwsh-update'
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

# A submodule is not cloned from a folder unless git is told that it may be
$env:GIT_CONFIG_COUNT = '1'
$env:GIT_CONFIG_KEY_0 = 'protocol.file.allow'
$env:GIT_CONFIG_VALUE_0 = 'always'

# Runs git and drops what it says.
function Invoke-Quiet { & git @args 2>&1 | Out-Null }

# Adds a line to a file of a clone and commits it.
function Add-Commit([string]$Where, [string]$File, [string]$Text, [string]$Message) {
	Add-Content -LiteralPath (Join-Path $Where $File) -Value $Text
	Invoke-Quiet -C $Where add -A
	Invoke-Quiet -C $Where -c user.name=test -c user.email=test@example.invalid commit -m $Message
}

# The commit a clone is on.
function Get-Head([string]$Where) { return (& git -C $Where rev-parse --short HEAD) }

# Make the remote, with the update.ps1 and profile.ps1 of this folder as they
# are now, and the clone that is updated from it
$remote = Join-Path $Work 'remote'
$clone = Join-Path $Work 'clone'
Invoke-Quiet clone --bare (Join-Path $Root 'quietline-pwsh') (Join-Path $Work 'quietline-pwsh.git')
Invoke-Quiet clone $Root $remote
Copy-Item (Join-Path $Root 'update.ps1') $remote -Force
Copy-Item (Join-Path $Root 'profile.ps1') $remote -Force
Invoke-Quiet -C $remote add -A
Invoke-Quiet -C $remote -c user.name=test -c user.email=test@example.invalid commit --allow-empty -m 'base'
Invoke-Quiet clone $remote $clone

$options = @{
	FragmentRoot   = Join-Path $Work 'fragments'
	VSCodeSettings = Join-Path $Work 'no-code\settings.json'
	BackupDir      = Join-Path $Work 'backup'
}

# What git says of the files of a clone that are not as committed.
function Get-Changes([string]$Where) { return ((& git -C $Where status --porcelain) -join ';') }

# Runs update.ps1 of the clone with the answers given, in order, and says
# what came of it. Moves is whether the clone should be on another commit
# afterwards, Says a text that has to be in what was said or thrown. The
# answer '<none>' is no answer at all, as when the input has ended. Meanwhile
# is run when the second question is asked, before it is answered.
function Test-Update([string]$Label, [string[]]$Answers, [bool]$Moves, [string]$Says, [switch]$Yes, [scriptblock]$Meanwhile) {
	$queue = New-Object System.Collections.Queue
	foreach ($answer in $Answers) { $queue.Enqueue($answer) }
	$asked = New-Object System.Collections.Generic.List[string]
	$ask = {
		param($question)
		$asked.Add($question)
		if ($queue.Count -eq 0) { throw 'asked more than was expected' }
		if ($Meanwhile -and $question -like 'Apply*') { & $Meanwhile }
		$answer = $queue.Dequeue()
		if ($answer -ne '<none>') { $answer }
	}.GetNewClosure()

	$before = Get-Head $clone
	$changes = Get-Changes $clone
	$said = @()
	try { $said = @(& (Join-Path $clone 'update.ps1') -Ask $ask -ProfileOptions $options -Yes:$Yes 2>&1 | ForEach-Object { "$_" }) }
	catch { $said = @("THROWN: $($_.Exception.Message)") }
	$after = Get-Head $clone

	"--- $Label"
	"    asked : $($asked -join ' | ')"
	"    said  : $(($said | Where-Object { $_ -match 'New commits|Nothing|Updated|THROWN' }) -join ' / ')"
	"    diff  : $(@($said | Where-Object { $_ -match '^diff --git' }).Count) files"
	"    moved : $($before -ne $after), on the remote's commit: $($after -eq (Get-Head $remote))"
	if (($before -ne $after) -ne $Moves) { '    DIFFERS: moved' }
	if (-not $Moves -and (Get-Changes $clone) -ne $changes) { '    DIFFERS: the files are not as they were' }
	if (-not ($said -join "`n").Contains($Says)) { "    DIFFERS: does not say '$Says'" }
	if ($queue.Count -gt 0) { "    DIFFERS: $($queue.Count) answers were not asked for" }
}

Add-Commit $remote 'README.md' 'one more line' 'new 1'
Add-Commit $remote 'NEW.txt' 'a new file' 'new 2'
Test-Update 'two new commits; no diff, not applied' @('n', 'n') $false 'Nothing was changed.'
Test-Update 'again; the diff, and Enter alone at the second question' @('', '') $false 'Nothing was changed.'
Test-Update 'again; no answer to either question' @('<none>', '<none>') $false 'Nothing was changed.'
Test-Update 'again; no diff, applied with what the y key types in Korean' @('n', [string][char]0x315B) $true 'Updated.'
"    the prompt came with it: $(Test-Path -LiteralPath (Join-Path $clone 'quietline-pwsh\quietline.psm1'))"
Test-Update 'nothing new' @() $false 'Nothing new.'

Add-Commit $remote 'NEW.txt' 'a second line' 'new 3'
Add-Content -LiteralPath (Join-Path $clone 'NEW.txt') -Value 'a local edit'
Test-Update 'a local edit to a file the update touches' @('n', 'y') $false 'Nothing was changed.'
Invoke-Quiet -C $clone checkout -- NEW.txt

# The remote gets one more commit while the second question waits
$listed = Get-Head $remote
Test-Update 'a commit that arrives after the list; applied' @('n', 'y') $true 'Updated.' -Meanwhile { Add-Commit $remote 'NEW.txt' 'a late line' 'new, late' }
"    on the commit that was listed, not the late one: $((Get-Head $clone) -eq $listed -and (Get-Head $remote) -ne $listed)"
Test-Update 'the late commit, next time' @('n', 'y') $true 'Updated.'

Add-Commit $remote 'NEW.txt' 'one more line' 'new 5'
Add-Content -LiteralPath (Join-Path $clone 'README.md') -Value 'a local edit elsewhere'
Test-Update 'a local edit to another file; -Yes' @() $true 'Updated.' -Yes
"    the local edit is still there: $((Get-Content -LiteralPath (Join-Path $clone 'README.md') -Tail 1) -eq 'a local edit elsewhere')"
Invoke-Quiet -C $clone checkout -- README.md

if ($Keep) {
	Add-Commit $remote 'NEW.txt' 'a line to try the questions on' 'new, waiting'
	''
	"Kept in $Work, with one commit waiting. To try the questions by hand:"
	"  & '$clone\update.ps1' -ProfileOptions @{ FragmentRoot = '$($options.FragmentRoot)'; VSCodeSettings = '$($options.VSCodeSettings)' }"
	return
}

Add-Commit $remote 'NEW.txt' 'a third line' 'new 4'
Add-Commit $clone 'LOCAL.txt' 'a file of its own' 'a commit of its own'
Test-Update 'commits on both sides' @() $false 'by hand'

Invoke-Quiet -C $clone checkout --detach
Test-Update 'no branch of a remote is followed' @() $false 'follows no branch'

Remove-Item -LiteralPath $Work -Recurse -Force
