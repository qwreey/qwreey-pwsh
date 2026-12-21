# Loads the profile without a terminal and prints what the prompt and the
# completers produce, with the color codes stripped. Covers everything that
# does not need keys to be pressed; interactive.ps1 covers the rest.
param([string]$Root = (Split-Path $PSScriptRoot -Parent), [string]$Repo = (Join-Path $env:TEMP 'qwreey-pwsh-testrepo'))
$ErrorActionPreference = 'Continue'
$watch = [Diagnostics.Stopwatch]::StartNew()
. (Join-Path $Root 'profile.ps1')
"load: $($watch.ElapsedMilliseconds) ms  (PS $($PSVersionTable.PSVersion), PSReadLine $((Get-Module PSReadLine).Version))"

# Without a line editor nothing draws the prompt again when git answers, so
# the prompt waits for git here, except where the default is what is looked at.
$gitPrompt = Get-QuietlinePrompt git
"git is waited for: $($gitPrompt.Options.TimeoutMs) by default"
$gitPrompt.Options.TimeoutMs = 2000

# Prints a rendered prompt line by line between bars, color codes removed.
function Show([string]$Rendered) {
	$esc = [string][char]27
	$plain = [regex]::Replace($Rendered, "$esc\[[0-9;]*[A-Za-z]", '')
	$plain -split "`n" | ForEach-Object { "  |$_|" }
}

"--- prompt in $PWD"
Show (prompt)

"--- prompt in repo $Repo"
Set-Location $Repo
$watch.Restart(); $rendered = prompt; "render: $($watch.ElapsedMilliseconds) ms"
Show $rendered
$watch.Restart(); $rendered = prompt; "render again: $($watch.ElapsedMilliseconds) ms"
1..5 | ForEach-Object { $watch.Restart(); $null = prompt; $watch.ElapsedMilliseconds } | Measure-Object -Average | ForEach-Object { "avg of 5: $([Math]::Round($_.Average)) ms" }
$gitPrompt.Options.TimeoutMs = 0
1..5 | ForEach-Object { $watch.Restart(); $null = prompt; $watch.ElapsedMilliseconds } | Measure-Object -Average | ForEach-Object { "avg of 5, git not waited for: $([Math]::Round($_.Average)) ms" }
$gitPrompt.Options.TimeoutMs = 2000

"--- prompt in subdir with Korean name"
$sub = Join-Path $Repo ([string][char]0xD55C + [char]0xAE00 + ' dir\deep\leaf')
[void](New-Item -ItemType Directory -Force $sub)
Set-Location $sub
Show (prompt)

"--- prompt in registry / drive root / home"
Set-Location HKCU:\Software; Show (prompt)
Set-Location C:\; Show (prompt)
Set-Location $HOME; Show (prompt)

"--- raw escapes of one prompt (first 400 chars)"
Set-Location $Repo
(prompt).Replace([string][char]27, '\e').Substring(0, 400)

"--- git answers after the prompt is drawn"
# What the line editor does between keys: ask the prompt if it has something new.
$idle = { & $gitPrompt.Definition.OnIdle $gitPrompt.Options }
$gitLine = { (Show (prompt)) -match '\[main' }
$gitPrompt.Options.TimeoutMs = 0
$null = prompt; Start-Sleep -Milliseconds 1000; $null = & $idle
Set-Content (Join-Path $Repo 'late.txt') x
"  drawn at once, old counts:"; & $gitLine
Start-Sleep -Milliseconds 1000
"  something new to draw: $(& $idle)"
"  drawn again, new counts:"; & $gitLine
Start-Sleep -Milliseconds 1000
"  something new to draw when nothing changed: $(& $idle)"
Remove-Item (Join-Path $Repo 'late.txt')
$null = prompt; Start-Sleep -Milliseconds 1000; $null = & $idle
$gitPrompt.Options.TimeoutMs = 2000

"--- completion: 'git ' (main commands)"
# Prints how many candidates a line completes to, and the first six of them.
function Complete([string]$line) {
	$completion = TabExpansion2 -inputScript $line -cursorColumn $line.Length
	"[$line] -> $($completion.CompletionMatches.Count) matches"
	$completion.CompletionMatches | Select-Object -First 6 | ForEach-Object { "    $($_.CompletionText)  ||  $($_.ListItemText)  ||  $($_.ToolTip)" }
}
Complete 'git '
Complete 'git sw'
Complete 'git commit --am'
Complete 'git switch '
Complete 'git push '
Complete 'git push origin '
Complete 'git stash '
Complete 'git add '
Complete 'mise u'
"--- commands that exist and that do not"
$highlight = Get-Module highlight
$lookedUp = @{ Asked = 0 }
$handlerBefore = $ExecutionContext.InvokeCommand.CommandNotFoundAction
$ExecutionContext.InvokeCommand.CommandNotFoundAction = { $lookedUp.Asked++ }.GetNewClosure()
$handlerCounting = $ExecutionContext.InvokeCommand.CommandNotFoundAction
foreach ($name in 'git', 'nosuchcmd-here', 'Get-ChildItem', 'Get-NetAdapter', 'ls', '\git', '\nosuchcmd-here', '.\nosuch.ps1', 'get-*') {
	$found = & $highlight { param($name) Test-QhCommand $name } $name
	"    {0,-18} {1}" -f $name, $(if ($found) { 'found' } else { 'missing' })
}
"    the handler for commands not found was asked: $($lookedUp.Asked) times"
"    the handler is back: $([object]::ReferenceEquals($ExecutionContext.InvokeCommand.CommandNotFoundAction, $handlerCounting))"
"    a module imported to look: $([bool](Get-Module NetAdapter))"
"    auto loading preference left behind: $([bool](Get-Variable PSModuleAutoLoadingPreference -Scope Global -ErrorAction Ignore))"
$ExecutionContext.InvokeCommand.CommandNotFoundAction = $handlerBefore
$typed = 'git status | grpe x; & $tool run; if ($ok) { Get-Item . }'
"    commands of '$typed': $((& $highlight { param($line) Get-QhCommandNames $line } $typed) -join ', ')"
$watch.Restart()
1..20 | ForEach-Object { & $highlight { [void](Test-QhReading); Update-QhLine } }
"    a look at a line that has not changed: $([Math]::Round($watch.Elapsed.TotalMilliseconds / 20, 2)) ms"

"--- event subscribers"
Get-EventSubscriber | ForEach-Object { "$($_.SourceIdentifier) #$($_.SubscriptionId)" }
"--- unix tools"
# Prints what each of these names runs.
function Show-Names {
	foreach ($name in 'grep', 'find', 'ssh', 'ls', 'll', 'la', 'cat', 'rm', 'sort', 'diff') {
		$found = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
		$what = '(nothing)'
		if ($found) {
			$what = $found.CommandType.ToString()
			if ($found.CommandType -eq 'Application') { $what = $found.Source }
			elseif ($found.CommandType -eq 'Alias') { $what = "Alias -> $($found.Definition)" }
		}
		"    {0,-5} {1}" -f $name, $what
	}
}
Show-Names
"    folder: $($QwreeyPwsh.Unix.Dir)  (on PATH by us: $($QwreeyPwsh.Unix.Added))"
if ($QwreeyPwsh.Lister) { "    lister: $($QwreeyPwsh.Lister.Exe) $($QwreeyPwsh.Lister.Args -join ' ')" }
Push-Location $Root
"    pipe into grep : " + (('abc', 'xyz' | grep abc 2>&1) -join ' | ')
'x' | grep nomatch; "    grep, no match : `$? is $?, exit code $LASTEXITCODE"
"    cat a file     : " + ((cat .gitattributes | Select-Object -Last 1) -replace '\s+$', '')
"    sort -r        : " + (('a', 'c', 'b' | sort -r) -join ' ')
"    ls lib\*.ps1   : " + ((ls lib\*.ps1 2>&1) -join ' | ')
"    ls -d lib      : " + ((ls -d lib 2>&1) -join ' | ')
ls nosuch-file 2>$null; "    ls, no file    : `$? is $?, exit code $LASTEXITCODE"
"    \ls -d lib     : " + ((\ls -d lib 2>&1) -join ' | ')
try { \nosuch; "    \nosuch        : ran?" } catch { "    \nosuch        : not found, as it should be" }
"    grep --co<Tab> : $((TabExpansion2 -inputScript 'grep --co' -cursorColumn 9).CompletionMatches.Count) matches"
"    ls --a<Tab>    : $((TabExpansion2 -inputScript 'ls --a' -cursorColumn 6).CompletionMatches.Count) matches"
"    cat --n<Tab>   : $((TabExpansion2 -inputScript 'cat --n' -cursorColumn 7).CompletionMatches.Count) matches"
Pop-Location

"--- unix tools: a name of our own, and what is piped in reaches it at once"
# tee writes what it is given to a file as it comes; the file is read while
# the pipeline is still feeding it.
$teeFile = Join-Path $env:TEMP 'qwreey-pwsh-tee.txt'
Remove-Item $teeFile -ErrorAction SilentlyContinue
$QwreeyPwsh.Unix.Args.tee = @('--append')
Use-QwreeyUnix
"    tee is         : $((Get-Command tee).Definition)"
$seenEarly = ''
& { 'one'; Start-Sleep -Milliseconds 700; $script:seenEarly = [string](Get-Content $teeFile -ErrorAction SilentlyContinue); 'two' } | tee $teeFile | Out-Null
"    before the end : [$seenEarly]   at the end: [$((Get-Content $teeFile) -join ' ')]"
$QwreeyPwsh.Unix.Args.Remove('tee')
Use-QwreeyUnix
"    tee is again   : $((Get-Command tee).Definition)"
Remove-Item $teeFile -ErrorAction SilentlyContinue
Remove-Variable teeFile, seenEarly

"--- unix tools off, then on again"
Use-QwreeyUnix -Off
Show-Names
"    grep on PATH   : $([bool](Get-Command grep -CommandType Application -ErrorAction SilentlyContinue))"
Use-QwreeyUnix
"    back on        : cat is $((Get-Command cat).Definition), folder $($QwreeyPwsh.Unix.Dir)"

"--- prompts on the line"
"    " + ((Get-QuietlinePrompt | ForEach-Object { $_.Name }) -join ' ')

"--- copies"
# The pager keeps its own copy of the prompt's width function, marked @copy-of.
$original = & (Get-Module quietline) { (Get-Command Get-QtmWidth).ScriptBlock.Ast.Body.Extent.Text }
$copy = & (Get-Module pager) { (Get-Command Get-QpWidth).ScriptBlock.Ast.Body.Extent.Text }
if ($original -and $original.Replace("`r", '') -eq $copy.Replace("`r", '')) {
	"    Get-QpWidth is the same as Get-QtmWidth"
} else {
	"    Get-QpWidth in lib\pager.psm1 differs from Get-QtmWidth in quietline-pwsh\librender.ps1:"
	"    edit the one in librender.ps1 and copy its body over."
}

"--- leaked globals"
Get-Variable -Scope Global | Where-Object { $_.Name -match 'qwreey|readLine|colors|^esc$|^source$' } | ForEach-Object { $_.Name }
