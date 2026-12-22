# 없는 명령을 빨간색으로: 만들었다가 뺀 기능

fish는 없는 명령을 치는 동안 빨갛게 보여 줘요. 같은 것을 PowerShell에서 만들어 동작까지 확인했지만(2026-12-21), 드는 것에 비해 얻는 것이 작아서 뺐어요(2026-12-22, 사용자가 정함).

이 문서는 다시 만들고 싶어질 때 읽는 기록이에요. 같은 폴더의 [highlight.psm1](highlight.psm1)이 뺄 때의 모듈 원본이고, 나머지 조각은 맨 아래에 있어요.


## 뭘 하던 기능이에요?

```
$ npmmmmm install        빨강: npmmmmm이라는 명령이 없음
$ npm install            다시 명령의 색
```

입력 줄을 읽어 명령 이름을 뽑고, 그중 없는 것이 있으면 PSReadLine(줄 편집기)의 명령 색(`CommandColor`)을 빨간색으로 바꿨어요. 없는 것이 사라지면 원래 색으로 돌려놨어요.


## 왜 뺐어요?

- **타이머가 내내 돌아요.** 셸이 떠 있는 동안 0.15~0.3초마다 깨어나요. `Start-Sleep`만 도는 15초 동안의 CPU 시간이 PowerShell 7에서 0.3~0.7초, 5.1에서 0.02~0.09초 늘었어요. 두 번씩 잰 값이고 잡음이 커요.
- **가장 많이 쓰는 키를 거쳐 가요.** `Enter`, `Ctrl+C`, `Esc`를 이 모듈에 연결해야 했어요. 만드는 동안 실제로 한 번 깨졌어요: 없는 명령을 치고 바로 Enter를 누르면 오류 메시지가 입력 줄 옆에 붙어 나왔어요.
- **PSReadLine의 속사정에 기대요.** 이벤트가 처리되는 시점, 줄이 끝난 뒤에도 버퍼에 글이 남는 것 같은 동작이에요. 2.0.0과 2.4.5에서만 봤어요.
- **안 돌려 본 곳이 많아요.** 한글 입력, 붙여넣기, VS Code 터미널, 구형 콘솔 창, `Ctrl+R`(히스토리 검색) 중의 Enter, 여러 줄 입력이에요. 팀에 나가는 셸이라 PC마다 다르게 터질 수 있는 자리예요.
- **얻는 것이 작아요.** 멈춘 뒤 0.3초쯤 지나야 빨개지고, 한 줄의 명령이 같이 빨개져서 어느 것이 틀렸는지는 알려 주지 못해요. Enter를 치면 어차피 오류가 나오고, PowerShell 7은 비슷한 명령까지 알려 줘요.

기본으로 끄고 켠 사람만 쓰게 하는 것도 생각했어요. 그러려면 타이머와 키 연결을 켤 때만 거는 코드가 더 필요하고, 쓰는 사람이 적은 코드를 계속 고쳐야 해서 빼는 쪽으로 정했어요.


## 왜 PSReadLine만으로는 안 돼요?

- **색은 낱말의 자리로 정해져요.** 명령 자리에 있으면 명령의 색이고, 그런 명령이 있는지는 보지 않아요.
- **낱말 하나의 색을 바꾸는 길이 없어요.** 색 설정은 종류(명령, 인자, 문자열)마다 하나예요.
- **키마다 불리는 자리가 없어요.** 키 하나하나에 처리기를 걸 수는 있지만 글자 키 전체에 걸어야 해요. 해 보지 않았어요.
- **`$`가 빨개지는 것은 문법 오류일 때뿐이에요.** `PromptText` 기능이고, 조건을 더하는 길은 찾지 못했어요.


## 어떻게 만들었어요?

### 깨어나는 방법

- **PSReadLine의 유휴 이벤트는 줄이 비어 있을 때만 와요.** 프롬프트의 git 조각이 쓰는 `PowerShell.OnIdle`을 그대로 썼더니, 글자를 하나라도 친 뒤에는 한 번도 불리지 않았어요(2.4.5에서 기록을 남겨 확인).
- **다른 이벤트는 줄에 글자가 있어도 처리돼요.** 그래서 한 번 울리고 멈추는 타이머(`System.Timers.Timer`)를 `Register-ObjectEvent`로 연결하고, 불릴 때마다 다시 걸었어요. 한 번씩만 거는 것은 오래 도는 명령 뒤에 이벤트가 쌓이지 않게 하려는 거예요.
- **처리되는 때는 PSReadLine이 정해요.** 키를 기다리다 0.3초가 지나야 쌓인 이벤트를 돌려요. 기록에서 잰 간격은 약 310ms였어요. 그래서 쉬지 않고 치는 동안에는 확인이 없어요.
- **타이머의 작업은 숨겨야 해요.** `Register-ObjectEvent -Action`은 작업(job)을 하나 만들고, 그 작업은 `Get-Job`에 끝나지 않는 `Running`으로 보여요. 그러면 `Get-Job | Wait-Job`이 돌아오지 않아요(검토에서 재현). `-SupportEvent`로 등록하면 `Get-Job`과 `Get-EventSubscriber`에 나오지 않고, PSReadLine이 키를 기다리는 동안에도 그대로 불려요.
- **줄을 읽는 중인지는 호출 스택으로 알아요.** 타이머는 명령이 도는 동안에도 울려요. `Get-PSCallStack`에 `PSConsoleHostReadLine`(호스트가 줄을 읽으려고 부르는 함수)이 있을 때만 줄을 봤어요.

### 명령이 있는지 찾기

- **찾는 일이 "없는 명령" 처리기를 불러요.** `Get-Command <없는 이름>`도, `$ExecutionContext.InvokeCommand.GetCommand`도 `CommandNotFoundAction`을 불러요. mise가 없는 도구를 설치하려고 거는 처리기라서, 오타를 칠 때마다 불리면 안 돼요. 찾는 동안 처리기를 비워 뒀다가 돌려놨어요.
- **이름으로 찾으면 모듈을 불러와요.** `Get-Command Get-NetAdapter`는 그 모듈을 불러오느라 0.5초 넘게 걸렸어요. `$PSModuleAutoLoadingPreference = 'None'`이면 불러오지 않는데, 전역 변수로 둬야 통해요. 모듈 안의 지역 변수로는 통하지 않았어요.
- **그 설정을 켠 채로는 안 불러온 모듈의 명령이 안 보여요.** 그래서 두 번 찾았어요. 먼저 설정을 켜고 이름 그대로(별칭, 함수, 불러온 cmdlet, PATH의 프로그램, 경로로 적은 스크립트). 없으면 설정을 돌려놓고 마지막 글자를 `[r]`처럼 감싼 패턴으로 한 번 더. 패턴으로 찾으면 모듈이 내보낸다고 적어 둔 이름과 비교할 뿐 불러오지는 않아요. 패턴 검색은 PATH의 프로그램을 찾지 못해서 첫 단계를 대신하지는 못해요.
- **`모듈\명령` 꼴은 뒤쪽 이름으로 한 번 더 찾았어요.** 안 불러온 모듈의 명령을 모듈 이름까지 붙여 적으면 두 단계 모두에서 안 잡혀서예요.
- **지금 있는 것만 보여요.** `cd lib; .\x.ps1`의 스크립트는 지금 폴더에서 찾고, `function f {}; f`의 `f`는 아직 없어서 빨개요. mise가 실행하는 순간에 깔아 주는 도구도 깔리기 전에는 빨개요.
- **와일드카드가 든 이름은 있다고 쳤어요.** `Get-Command`가 패턴으로 읽어서예요. `& $변수`처럼 이름이 글자로 적히지 않은 것은 보지 않았어요.
- **없는 이름 하나를 찾는 데 50~100ms가 걸렸어요.** 결과는 줄 하나 동안만 기억했어요. 줄이 끝나면 잊어서, 방금 깐 도구나 방금 옮긴 폴더가 다음 줄에 반영돼요.

### 다시 그리기와 줄의 끝

- **색을 바꾼 뒤에는 PSReadLine이 다시 그리게 해야 해요.** `Insert('')` 뒤에 `Undo()`를 불렀어요. 아무것도 바꾸지 않는 편집을 넣었다 빼는 거예요. `InvokePrompt`는 프롬프트 함수까지 다시 불러서 쓰지 않았어요.
- **줄이 끝난 뒤에 온 확인이 화면을 망쳤어요.** Enter로 줄이 넘어간 뒤, `PSConsoleHostReadLine`이 아직 스택에 있는 사이에 타이머가 처리되어 입력 줄을 다시 그렸어요. 버퍼에는 다음 줄을 읽기 시작할 때까지 끝난 줄의 글이 남아 있어요.
- **그래서 끝난 줄을 적어 뒀어요.** 줄이 끝날 때 그 글과 그때의 히스토리 번호(`Get-History -Count 1`)를 적었어요. 버퍼가 그 글과 같고 번호도 그대로면 명령이 아직 돌기 전이라 아무것도 하지 않아요. 명령이 돌고 나면 번호가 올라가서, 같은 글을 `↑`로 바로 다시 불러와도 새 줄로 봐요.
- **줄을 끝내는 키는 모듈을 거쳐야 했어요.** `Enter`, `Ctrl+C`, `Esc`가 원래 하던 일(`AcceptLine`, `CopyOrCancelLine`, `RevertLine`)을 한 뒤 색을 돌려놓게 했어요. 안 그러면 쉬지 않고 치는 동안에는 확인이 없어서, 다음 줄의 멀쩡한 명령이 빨갛게 시작해요.
- **명령의 색은 하나예요.** 그래서 `git status | grpe x`에서 `git`도 같이 빨개져요.


## 뭘 확인했고 뭘 못 봤어요?

PowerShell 5.1(PSReadLine 2.0.0)과 7(2.4.5), Windows Terminal 1.25에서 창을 띄워 화면을 찍어 봤어요.

- **봤어요**: `npmmmmm`이 멈춘 뒤 빨개지고 인자를 이어 쳐도 유지됨. `git status`는 그대로. `Esc`, `Ctrl+C`, Enter 바로 뒤에 명령의 색이 원래 값으로 돌아와 있음. 없는 명령을 치고 바로 Enter를 눌러도 오류가 다음 줄에 나옴.
- **봤어요**: 찾는 동안 "없는 명령" 처리기를 한 번도 부르지 않고, 모듈을 불러오지 않고, 전역 변수를 남기지 않음. 타이머가 `Get-Job`에 나오지 않음.
- **7에서만 봤어요**: 빨개진 줄에서 `Ctrl+Z` 두 번과 `Ctrl+Y` 두 번이 글자를 하나씩 빼고 되돌림.
- **못 봤어요**: 한글 입력, 붙여넣기, VS Code 터미널, 구형 콘솔 창, `Ctrl+R` 중의 Enter, 숫자 인자, vi와 emacs 편집 모드, 여러 줄 입력, 선택한 글을 `Ctrl+C`로 복사하는 것, 되돌리기로 색이 바뀌는 순간의 다시 하기.
- **코드에서 읽기만 했어요**: `Ctrl+C`로 버린 줄과 같은 글을 히스토리에서 다시 불러오면, 고치기 전까지 확인을 건너뛰어요.


## 다시 만든다면 뭘 다르게 해 볼까요?

해 보지 않은 생각들이에요.

- **타이머를 줄을 읽는 동안에만 돌리기.** 명령이 도는 동안의 비용이 없어져요. 줄 읽기가 시작되는 때를 알릴 것이 필요해요(프롬프트 함수가 후보예요).
- **없는 낱말만 덧그리기.** 그 낱말의 화면 자리에 직접 빨간 글자를 쓰는 방법이에요. PSReadLine이 줄을 다시 그릴 때마다 지워져서 깜빡일 것으로 보여요.
- **PSReadLine이 기능을 넣을 때까지 기다리기.** 낱말별 색이나 키마다 불리는 자리가 생기면 타이머와 키 연결이 필요 없어져요.


## 원본은 어디 있어요?

모듈은 [highlight.psm1](highlight.psm1)이에요. `lib/`에 두고 아래 조각들을 넣으면 뺄 때의 상태가 돼요.

`profile.ps1`에서 `lib\pager.psm1`을 불러오는 줄 다음에 넣었던 줄이에요.

```powershell
Import-Module (Join-Path $PSScriptRoot 'lib\highlight.psm1') -DisableNameChecking
```

`lib/readline.ps1`에서 `Ctrl+d` 연결 앞에 넣었던 것이에요.

```powershell
# A command that does not exist is red while it is typed (lib/highlight.psm1).
# The keys that end a line go through it, so that the next line does not
# start out red.
if (Get-Command Invoke-QwreeyLineEnd -ErrorAction SilentlyContinue) {
	Set-PSReadLineKeyHandler -Key Enter -BriefDescription AcceptLine -Description 'Accept the line' -ScriptBlock { param($key, $arg) Invoke-QwreeyLineEnd AcceptLine $key $arg }
	Set-PSReadLineKeyHandler -Chord Ctrl+c -BriefDescription CopyOrCancelLine -Description 'Copy the selection, or cancel the line' -ScriptBlock { param($key, $arg) Invoke-QwreeyLineEnd CopyOrCancelLine $key $arg }
	Set-PSReadLineKeyHandler -Key Escape -BriefDescription RevertLine -Description 'Take back all that was typed' -ScriptBlock { param($key, $arg) Invoke-QwreeyLineEnd RevertLine $key $arg }
}
```

끄는 설정은 `local.ps1`에 이렇게 적었어요.

```powershell
(Get-QwreeyHighlightConfig).Enabled = $false
```

`tests/headless.ps1`에서 `--- event subscribers` 앞에 넣었던 검사예요.

```powershell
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
```

`tests/interactive.ps1`의 `KeyFeeder.Step`에 넣었던 키예요.

```csharp
case "{CTRL+C}": Key(0x43, (char)3, 0x08); return;
case "{F9}":    Key(0x78, '\0', 0); return;
case "{CTRL+Z}": Key(0x5A, (char)26, 0x08); return;
case "{CTRL+Y}": Key(0x59, (char)25, 0x08); return;
```

같은 파일의 시나리오예요. `F9`는 그 순간의 명령 색을 입력 줄에 적어요. 줄을 끝내는 키 바로 뒤에, 다음 확인이 오기 전에 눌러서 그 키가 색을 돌려놓았는지 봐요. `135;175;255`가 명령의 색이고 `255;95;95`가 빨강이에요.

```powershell
'missing' {
	"Set-PSReadLineKeyHandler -Key F9 -ScriptBlock { [Microsoft.PowerShell.PSConsoleReadLine]::Insert((Get-PSReadLineOption).CommandColor.Substring(1)) }", '{ENTER}', '{WAIT:800}',
	'npmmmmm', '{WAIT:1500}', ' install', '{WAIT:1500}', '{F9}', '{WAIT:1500}', '{ESC}', '{F9}', '{WAIT:1200}', '{ESC}',
	'git status', '{WAIT:1500}', '{ESC}',
	'git status | grpe x', '{WAIT:1500}', '{CTRL+C}', '{F9}', '{WAIT:1200}', '{ESC}',
	'nosuchcmd', '{WAIT:1500}', '{ENTER}', '{F9}', '{WAIT:1500}'
}
```
