# 시험 방법

시험 스크립트는 `tests/`에 있어요. 전부 인자 없이 실행할 수 있고, 저장소 위치는 스크립트 위치에서 알아내요. 무엇이 확인됐는지는 [status.md](status.md)에 있어요.


## 시험용 저장소는 어떻게 만들어요?

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\new-testrepo.ps1
```

`%TEMP%\qwreey-pwsh-testrepo`에 스테이징된 파일 1, 수정된 파일 1, 추적 안 되는 파일 1, 스태시 1, 브랜치 2, 태그 1인 저장소를 만들어요. 이 안에서 프롬프트는 `[main +1 !1 ?1 *1]`이어야 해요.

다시 실행하면 지우고 새로 만들어요. 자기가 만든 폴더만 지워요. 아래 `repaint` 시나리오가 파일을 남기므로 그 뒤에는 다시 만들어야 해요.


## headless: 키 입력이 필요 없는 것은 어떻게 시험해요?

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\headless.ps1
```

프로필을 불러온 뒤 프롬프트 함수와 완성 함수를 직접 호출해 결과를 출력해요. 색 코드는 떼고 보여 줘요.

- 로드 시간과 프롬프트 렌더 시간
- 저장소 안팎, 한글 폴더, 레지스트리, 드라이브 루트, 홈에서의 프롬프트
- `git `, `git sw`, `git commit --am`, `git switch `, `git push `, `git stash `, `git add `, `mise u`의 완성 결과
- 등록된 이벤트와 전역에 남은 변수

출력 끝의 `--- copies`는 완성 목록의 폭 계산 함수가 프롬프트 것과 같은지 봐요. 다르다고 나오면 프롬프트 쪽(`quietline.psm1`의 `Get-QtmWidth`) 본문을 `lib/pager.psm1`의 `Get-QpWidth`에 복사해요.

PowerShell 7로 볼 때는 `powershell`을 `pwsh`로 바꿔요. 두 쪽 모두에서 돌려야 해요. 5.1은 내장 git 완성을, 7은 carapace를 타므로 결과가 달라요.


## terminal-profile: 터미널에 올리는 스크립트는 어떻게 시험해요?

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\terminal-profile.ps1
```

`%TEMP%\qwreey-pwsh-terminal-profile`에 `settings.json`을 여러 모양으로 지어내고, `terminal-profile.ps1`이 거기에 넣고 빼게 해요. 실제 Windows Terminal과 VS Code는 건드리지 않아요.

- 넣기 전 상태, 넣은 뒤 상태, 한 번 더 넣어도 파일이 그대로인지
- 넣은 파일이 JSON으로 읽히는지. 주석이 있는 파일은 PowerShell 7에서만 읽어 봐요
- 뺀 뒤 파일이 넣기 전과 바이트까지 같은지. 그렇게 돌아오지 않는 사례(파일 없음, 두 줄로 적힌 빈 객체, 빈 프로필 목록, 손으로 넣은 옛 항목)는 뺀 뒤의 내용을 찍어요
- JSON이 아닌 파일과 UTF-8이 아닌 파일에서 오류를 내고 파일을 그대로 두는지
- 설정 파일 옆에 임시 파일이 남지 않는지
- `-Refresh`: 올린 적 없으면 아무것도 쓰지 않는지, 옛 버전이 쓴 항목을 새로 쓰고 고치기 전의 것을 백업 폴더에 두는지, `-StartIn`으로 고른 폴더가 남는지, 읽지 못하는 설정 파일을 그대로 두는지

틀린 곳에는 `DIFFERS`가 찍혀요. 5.1과 7 양쪽에서 돌려요.

`update.ps1`은 `tests\update.ps1`로 봐요. 임시 폴더에 이 저장소를 두 번 복제해(원격 노릇을 하는 쪽, 받는 쪽) 원격 쪽에 커밋을 얹고, 받는 쪽의 `update.ps1`에 질문의 답을 차례로 넘겨요. 경우마다 무엇을 물었는지, 무엇을 말했는지, 받는 쪽이 옮겨졌는지를 찍고, 기대와 다르면 `DIFFERS`가 찍혀요. 이 폴더의 `update.ps1`과 `profile.ps1`은 커밋하지 않은 지금 상태로 들어가요. 5.1과 7 양쪽에서 돌려요.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\update.ps1
```

질문을 직접 눌러 보려면 `-Keep`을 붙여요. 받을 커밋이 하나 남은 채로 임시 저장소를 남기고, 그쪽 `update.ps1`을 부르는 명령을 알려 줘요. 그 명령에는 `-ProfileOptions @{ FragmentRoot = <임시 폴더>; VSCodeSettings = <없는 경로> }`가 붙어 있어요. **이 옵션 없이 임시 저장소의 `update.ps1`이나 `qpwsh-update`를 돌리면 안 돼요.** 실제 터미널 목록의 `qpwsh` 프로필이 임시 저장소를 가리키도록 다시 쓰여요.

실제 Windows Terminal에 올렸을 때는 Windows Terminal의 `settings.json`에 `"source": "qpwsh"` 항목이 생겼는지로 확인해요. Windows Terminal은 설정을 다시 읽을 때 조각 파일도 다시 읽어요.


## interactive: 실제로 키를 눌러야 하는 것은 어떻게 시험해요?

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -NoExit -File tests\interactive.ps1 -Scenario basic
```

PSReadLine의 동작(Tab 메뉴, 다시 그리기, 결과 줄)은 함수 호출로는 시험할 수 없어요. 이 스크립트는 프로필을 불러온 뒤 별도 스레드에서 콘솔 입력 버퍼에 키 이벤트를 써넣어, 사람이 치는 것처럼 진행해요. 끝나면 화면을 보고 판단해요.

| 시나리오 | 치는 것 | 볼 것 |
|---|---|---|
| `basic` | 저장소로 이동, 실패하는 git 명령, 없는 명령, 빈 Enter, 2초 대기, `git sw` Tab, 공백 Tab | git 표시, `err! 1`, `err! (Command not found)`, 빈 Enter 뒤 결과 줄 없음, `2s taken`, `git switch`로 완성되고 브랜치 메뉴가 뜸 |
| `menu` | `git ` Tab, ↓ | 명령 목록이 설명과 함께 뜨고 첫 항목이 입력 줄에 들어감 |
| `menu-prefix` | `git s` Tab, ↓ | `s`로 시작하는 명령만 뜸 |
| `pager` | `git add --` Tab, ↓ 세 번 | 옵션마다 설명이 옆에 붙고, 세 번째 옵션이 입력 줄에 들어감. 그 옵션의 설명이 `rows …` 줄 아래에도 나옴 |
| `pager-scroll` | `git commit --` Tab, ↓ 스무 번 | 목록이 밀려 올라가고 맨 아래가 `rows 7 to 22 of N`. 고른 줄 아래로 두 줄이 더 보임 |
| `pager-escape` | `git add --` Tab, ↓ 두 번, Esc, `d`, Tab | Esc 뒤 `git add --`로 돌아오고 목록이 지워짐. 이어서 `--dry-run`으로 완성됨 |
| `pager-type` | `git ` Tab, `s`, `t`, Tab 두 번, Enter | 글자를 칠 때마다 목록이 줄어듦. Enter 뒤 두 번째 후보가 입력 줄에 남고 실행되지는 않음 (5.1은 `git status`, carapace는 `git stash`) |
| `pager-bottom` | 60줄 출력, 실패하는 명령, `git add --` Tab, ↓ 두 번 | 화면 맨 아래에서 목록이 열려도 `err! 1`과 프롬프트가 한 번만, 온전히 남음 |
| `pager-resize` | `git ` Tab, ↓, 창 폭을 지금의 55%로, ↓, 폭을 지금의 170%로, ↓, 높이를 지금의 60%로, ↓, Esc | 크기가 바뀔 때마다 목록이 새 크기에 맞게 다시 그려짐. 좁을 때는 설명이 `…`으로 잘리고, 접힌 줄이나 옛 목록이 남지 않음. 프롬프트가 한 번만 보임. Esc 뒤에 `git `만 남음 |
| `pager-detail` | 목록 폭을 70칸으로 줄이고 `git add --` Tab, ↓ 다섯 번 | 설명들이 `…`으로 잘리고, 다섯 번째 후보의 설명 전체가 `rows …` 줄 아래에 나옴 |
| `unix` | `ls`, `ll lib\*.ps1`, `git log \| head -2`, `\ls -d docs`, `winget list \| grep -i clip` | `ls`가 여러 열로, `ll`이 세 파일을 따옴표 없이, 커밋 한 줄, `docs`, Clipchamp 한 줄. 프롬프트를 여러 번 거친 뒤에도 `grep`이 동작함 |
| `unix-names` | `sh`를 도구 함수에 연결해 그냥, 파이프 입력과 함께, 다음 명령으로 넘기며, 변수에 담으며 실행. 이어서 `grep` 성공과 실패, `ls nosuchfile`, `la`, `Use-QwreeyUnix -Off`, `ls lib` | 차례로 `SEES-A-TERMINAL`, `IS TOLD: --color=always`, `--color=auto`, `--color=auto`. 실패한 `grep`과 `ls`에 `err! 1`, `err! 2`. `la`가 eza의 목록으로, 끈 뒤의 `ls`가 PowerShell의 표로 나옴 |
| `pager-path` | `Get-Item <이 폴더>\` Tab, Tab 두 번 | 폴더와 파일이 여러 열로 뜨고(설명 없음) 두 번째 것이 경로로 입력 줄에 들어감 |
| `pager-across` | `Get-Item <Windows 폴더>\` Tab, Tab 세 번, 잠깐 쉬고 Tab 일흔일곱 번, ↓ 두 번 | 여러 열이고 창에 다 안 들어가는 목록. 세 번째 Tab은 첫 줄의 셋째 열에 있음. 여든 번 뒤에는 목록이 아래로만 밀려 있고, ↓ 두 번은 같은 열에서 두 줄 내려감. 고른 줄 아래로 두 줄이 더 보임 |
| `pager-error` | `git add --` Tab, Esc, `Get-QwreeyPagerError` | 목록이 안 뜰 때 쓰는 진단. 삼킨 오류가 출력됨. 비어 있으면 완성 결과가 없었던 것 |
| `predict` | `git status --short` 실행 후 `git st` + →, `git st` + Ctrl+→, `git st` | PowerShell 7 전용. 첫 번째는 `git status --short`가, 두 번째는 `git status`가 실행되고, 세 번째는 제안이 붙은 채 화면에 남음 |
| `repaint` | 파일을 두 번 생성, 이어서 `if (` | 파일을 만들 때마다 `?` 숫자가 하나씩 늘어남(프롬프트가 뜬 뒤 0.3초 안에 바뀜). 늘지 않거나 한 박자 늦으면 다시 그리기가 깨진 것. `if (` 뒤에 `$`가 오류 색으로 바뀌어도 줄이 온전함 |
| `repaint-pager` | 파일을 만들고 곧바로 `git add --` Tab, ↓ 두 번, Esc | git의 답이 목록이 열린 사이에 옴. Esc 뒤에 목록이 지워지고, 프롬프트의 `?` 숫자가 늘어 있고, `git add --`가 그대로 남음 |

주의할 점이 있어요.

- 진짜 콘솔 창이 필요해요. 출력을 파이프로 받으면 동작하지 않아요.
- 다른 창을 보고 있어도 돼요. 포커스가 아니라 콘솔 입력 버퍼에 직접 써요.
- 키 이벤트를 만드는 데 C# 코드를 컴파일하므로 시작이 1~2초 느려요.
- `pager-resize`는 창 크기를 실제로 바꿔요. 확인할 때는 `wt -w new --size 110,32 pwsh -NoProfile -ExecutionPolicy Bypass -NoExit -File <이 폴더>\tests\interactive.ps1 -Scenario pager-resize`로 새 Windows Terminal 창을 띄워 돌렸어요. 최대화된 창에서는 돌려 보지 않았어요.
- carapace는 완성한 단어 뒤에 공백을 직접 붙여요. `basic`의 마지막 단계에서 공백이 두 칸이 되는 것은 정상이에요.

### 시나리오 추가

`interactive.ps1` 아래쪽 `switch`에 추가해요. 문자열은 그대로 입력되고, 특수 키는 `{ENTER}`, `{TAB}`, `{ESC}`, `{UP}`, `{DOWN}`, `{RIGHT}`, `{CTRL+RIGHT}`, 대기는 `{WAIT:밀리초}`예요. `{WIDTH:퍼센트}`와 `{HEIGHT:퍼센트}`는 창의 폭과 높이를 지금의 몇 퍼센트로 바꿔요.


## ASCII 검사

Git Bash에서 실행해요. 아무것도 출력되지 않아야 해요.

```sh
LC_ALL=C grep -n -P '[^\x00-\x7F]' *.ps1 lib/* quietline-pwsh/* tests/* shell.cmd
```


## 유휴 이벤트를 고칠 때는요?

이벤트 동작 안에서 난 오류는 화면에 나오지 않아요. 동작 블록에 임시로 파일 기록을 넣고 `repaint` 시나리오를 돌린 뒤 파일을 봐요.

```powershell
Add-Content $env:TEMP\qtm-idle.log "idle pending=$([bool]$script:GitPending)"
```

정상일 때는 300ms마다 한 줄씩 쌓이고, 다시 그릴 때만 `pending=True`가 나와요. 파일이 아예 안 생기면 동작 블록이 실행되지 않은 거예요.


## Claude 앱 안에서 시험할 때는요?

Claude 데스크톱 앱의 도구(Bash, PowerShell)로 실행한 프로세스는 `%APPDATA%`와 `%LOCALAPPDATA%`에 쓴 내용이 앱 전용 사본으로 들어가요. 그 프로세스에서는 보이지만 실제 시스템에는 없어요.

실제로 겪은 일이에요. 도구로 `mise use -g carapace`를 실행했더니 설정 파일(`~/.config/mise/config.toml`)에는 기록됐지만 실행 파일은 앱 전용 사본에만 설치됐어요. 터미널에서 띄운 PowerShell 7에서는 `carapace is not a mise bin` 오류가 났어요.

- **도구 설치는 터미널 패널에서 해요.** 터미널 패널은 이 격리 밖이에요.
- **잘못 들어간 사본은 도구 쪽에서 지워요.** 그 뒤 터미널에서 `mise install`을 다시 실행해요.
- winget 설치(PowerShell 7)는 시스템 전체에 등록되므로 영향이 없어요.
- 저장소 폴더와 `%TEMP%`의 시험용 저장소는 격리 대상이 아니에요.


## 아직 없는 건 뭐예요?

- 자동으로 합격과 불합격을 판정하는 단계가 없어요. 출력을 사람이 읽어요.
- 색이 맞는지는 확인하지 않아요.
- 완성 목록에서 여러 줄 입력, 한글 파일 이름을 다루는 시나리오가 없어요.
