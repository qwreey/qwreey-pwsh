# 현황

무엇이 만들어졌고, 어디까지 확인됐는지 적어요. 기준일은 2026-12-18이에요. 앞으로 할 일은 [todo.md](todo.md)에 있어요.


## 뭘 만들었어요?

| 파일 | 내용 |
|---|---|
| `profile.ps1` | 진입점. 인코딩, 줄 편집, 프롬프트, mise, 유닉스 명령, 완성, `local.ps1` 순으로 불러와요 |
| `shell.cmd` | 단독 창 런처. PowerShell 7이 있으면 그것을, 없으면 내장 PowerShell을 띄워요 |
| `terminal-profile.ps1` | Windows Terminal과 VS Code의 터미널 목록에 `qpwsh`라는 프로필을 올리고 빼요. 직접 돌릴 때만 폴더 밖에 써요 |
| `update.ps1` | 새 버전을 받고(`git pull --recurse-submodules`), 올려 둔 터미널 프로필을 새 버전에 맞게 다시 써요. 올린 적 없는 프로필은 올리지 않아요 |
| `lib/readline.ps1` | PSReadLine 설정: 키 연결, 히스토리 검색, 예측, 색 |
| `lib/pager.psm1` | Tab 완성 목록. 후보 옆에 설명을 놓고, 길면 스크롤하고, 종류별로 색을 입혀요. PSReadLine 메뉴를 대체해요 |
| `lib/unix.ps1` | 유닉스 명령 연결: Git의 `usr\bin`을 PATH 끝에 추가, `ls`/`ll`/`la`(eza 또는 그 폴더의 `ls`), `grep`/`diff`에 색, `cat`/`cp`/`mv`/`rm`/`diff`/`sort`를 유닉스 것으로, `\명령`으로 원래 실행 파일 부르기. `Use-QwreeyUnix`로 폴더를 바꾸거나 끔 |
| `lib/completion.ps1` | git, mise, carapace 완성 연결과 초기화 스크립트 캐시 |
| `lib/git-completion.psm1` | 내장 git 완성: 명령과 설명, 옵션과 설명, 브랜치/태그/리모트, 별칭 풀기 |
| `quietline-pwsh/` | 프롬프트. quietline-fish 이식. 별도 저장소이고 서브모듈로 들어와요. 원본과 같이 조각마다 파일 하나(`prompts/`), 버퍼(`librender.ps1`), 조각 목록(`libprompt.ps1`), 기본 배치(`conf.default.ps1`)로 나뉘어 있어요 |
| `tests/` | 시험 스크립트. 쓰는 법은 [testing.md](testing.md)에 있어요 |
| `README.md` | 사용자용 안내 |


## quietline-pwsh는 어디까지 옮겼어요?

quietline-fish의 기본 설정(`conf.d/00-qtm_conf_default.fish`)을 기준으로 옮겼어요.

| 요소 | 상태 |
|---|---|
| 3단 구성(윗줄, 내용 줄, 입력 줄)과 색 | 옮김 |
| 결과 줄: `err!`, 종료 코드 의미, 소요 시간 | 옮김. 종료 코드 의미는 Windows NTSTATUS 값을 추가 |
| ssh 표시, 사용자, 호스트 | 옮김 |
| 경로: 홈은 `~`, 중간 폴더 3글자, git 루트 밑줄 | 옮김 |
| git: 브랜치와 `+ ! ? ↓ ↑ * #` | 옮김. diverged는 원본에서도 빈 기호라 생략 |
| 관리자일 때 `#` | 옮김 (원본의 root 판정에 대응) |
| 좁은 창에서 사용자/호스트 생략 | 추가 (원본에는 TODO로만 있음). 조각을 `-Collapsible`로 넣으면 돼요 |
| 구조: 조각마다 파일, 설정에서 배치와 옵션 | 옮김. 처음에는 파일 하나에 전부 넣었다가 원본 구조대로 다시 나눴어요 (2026-12-18) |
| 조각의 옵션 | 원본의 옵션을 옮김. 없는 것: `exitcode`의 `status-joiner`(PowerShell에는 파이프 단계별 종료 코드가 없음), `git`의 `diverged` |
| 문법 오류 시 `$` 빨간색 | 추가 (PSReadLine 기능) |
| node 버전 | 옮김. `node --version`은 node의 위치마다 한 번만 물어요 |
| venv, motd | 옮기지 않음. 원본의 venv 조각은 node 조각의 사본인 채로 미완성이에요 |


## 뭐가 확인됐어요?

두 환경에서 확인했어요. 공통: Windows 11, Git 2.56.1, mise 2026.11.14.

- **5.1**: Windows PowerShell 5.1.26100, PSReadLine 2.0.0 (Windows 기본 내장)
- **7**: PowerShell 7.7.1, PSReadLine 2.4.5, carapace 1.8.6

방법 칸의 headless는 키 입력 없이 프롬프트 함수와 완성 함수를 직접 불러 보는 시험이에요.

| 항목 | 방법 | 5.1 | 7 |
|---|---|---|---|
| 프롬프트 출력 (저장소 안팎, 한글 폴더, 레지스트리, 드라이브 루트, 홈) | headless | 정상 | 정상 |
| git 표시 `[main +1 !1 ?1 *1]` | headless, 실제 터미널 | 정상 | 정상 |
| 결과 줄: `err! 1`, `err! (Command not found)`, `2s taken` | 실제 터미널 | 정상 | 정상 |
| 빈 Enter에서 결과 줄이 반복되지 않음 | 실제 터미널 | 정상 | 정상 |
| Tab 목록: `git add --`에서 옵션마다 설명이 옆에 붙음 | 실제 터미널 | 정상 (42개, git의 `-h`에서 가져온 설명) | 정상 (26개, carapace 설명) |
| Tab 목록: 16줄을 넘으면 스크롤되고 `rows 7 to 22 of 47`처럼 표시됨. 고른 줄 아래로 두 줄이 더 보임 | 실제 터미널 | 정상 (74줄) | 정상 (47줄) |
| Tab 목록: 열이 여럿이면 Tab이 오른쪽으로 가다 줄 끝에서 아랫줄로 감. 여든 번을 눌러도 목록이 위로 되돌아가지 않고, ↓는 같은 열에서 내려감 (Windows 폴더의 108개, 4열 27줄로 시험) | 실제 터미널 (화면을 그림으로 찍어 확인) | 정상 | 정상 |
| Tab 목록의 격자 계산: 두 방향 모두에서 Tab, 방향키 넷, PageUp/PageDown이 가는 곳. 스크롤 여유가 목록의 끝에서만 없어짐 | headless | 정상 | 정상 |
| Tab 목록: ↓로 고른 후보가 입력 줄에 들어감, `Esc`로 되돌림, 글자를 치면 다시 거름, `Enter`는 확정만 함 | 실제 터미널 | 정상 | 정상 |
| Tab 목록: 설명이 잘린 후보를 고르면 목록 아래에 설명 전체가 나옴 (폭을 70칸으로 줄여 시험) | 실제 터미널 | 정상 | 정상 |
| Tab 목록: 설명이 잘리지 않은 후보를 골라도 목록 아래에 설명이 나옴. 설명이 없는 경로 목록에는 그 줄이 없음 | 실제 터미널 | 정상 | 정상 (경로 목록은 7에서만 봄) |
| carapace가 80자에서 자른 설명을 잘리지 않은 것으로 바꿔 받음 (`git add --`, 최대 168자) | headless | 해당 없음 | 정상 |
| Tab 목록: 화면 맨 아래에서 열어도 프롬프트와 결과 줄(`err! 1`)이 한 번만 온전히 남음 | 실제 터미널 | 정상 | 정상 |
| Tab 목록: 열어 둔 채 창을 좁히고, 다시 넓히고, 낮춰도 그때마다 새 크기에 맞춰 다시 그려지고 옛 목록이 남지 않음. 프롬프트의 줄이 접힐 만큼 좁혀도, 입력이 두 줄로 접혀도 같음 | 실제 터미널 (Windows Terminal 1.25, 화면을 그림으로 찍어 확인) | 정상 | 정상 (입력이 접히는 경우는 7에서만 봄) |
| Tab 목록: 경로 완성에서 폴더와 파일이 설명 없이 여러 열로 뜨고 고른 것이 경로로 들어감 | 실제 터미널 | 정상 (`pager-across`로 봄) | 정상 (색 구분은 눈으로 확인 필요) |
| 빈 `-`, `--` 뒤 Tab (5.1 엔진이 완성기를 부르지 않는 경우) | headless, 실제 터미널 | 정상 (git, mise) | 해당 없음 |
| 늦게 도착한 git 정보로 제자리 다시 그리기 | 실제 터미널 | 정상 | 정상 |
| 회색 제안, `→`로 전체 수락, `Ctrl+→`로 한 단어 수락 | 실제 터미널 | 기능 없음 | 정상 |
| 내장 git 완성 | headless | 정상 | carapace가 대신함 |
| carapace 완성 (git 옵션 설명, `git add`의 변경 파일 목록) | headless, 실제 터미널 | 연결 안 함 | 정상 |
| mise 완성 | headless | 정상 | 정상 |
| carapace 스펙(사용자가 만든 완성)을 넣으면 캐시를 지우지 않아도 다음 셸에서 완성이 뜨고, 빼면 사라짐 | 실제 스펙 폴더에 지어낸 명령의 스펙을 넣고 빼며 `TabExpansion2`로 확인 | 연결 안 함 | 정상 |
| `winget list \| grep -i clip`, `git log \| head`, 한글이 든 줄 | headless, 실제 터미널 | 정상 | 정상 |
| 프롬프트를 여러 번 거친 뒤에도 `grep`이 남아 있음 (mise가 프롬프트마다 PATH를 다시 씀) | 실제 터미널 | 정상 | 정상 |
| `ls`가 여러 열로 나옴 (함수 안에서도 터미널로 인식), `ll lib\*.ps1` | 실제 터미널 | 정상 (Git의 `ls`) | 정상 (Git의 `ls`) |
| `\ls -d docs`, `\grep`에 파이프 입력, 없는 `\nosuch`는 평소 오류 | headless, 실제 터미널 | 정상 | 정상 |
| `find`, `ssh`가 Windows 것으로 남음 | headless | 정상 | 정상 |
| 전역 변수 누출 | headless | `$QwreeyPwsh` 하나 | 같음 (carapace가 넣는 것은 별도) |
| 터미널 목록에 올리기: 지어낸 `settings.json` 열한 가지에 넣기, 다시 넣기, 빼기. 다른 멤버가 있던 다섯 가지(한 줄, 주석과 끝 쉼표와 CRLF와 BOM, 탭과 다른 프로필, 줄 끝 주석, `{}`)는 빼면 넣기 전과 바이트까지 같음. JSON이 아닌 글과 UTF-8이 아닌 파일은 오류를 내고 그대로 둠 | `tests\terminal-profile.ps1` | 정상 | 정상 |
| 올려 둔 프로필만 새로 쓰기(`-Refresh`): 올린 적 없으면 조각 파일도 설정도 그대로, 옛 버전이 쓴 항목은 새로 써지고 시작 폴더가 들어감, `-StartIn`으로 고른 폴더는 남음, 고치기 전의 조각 파일과 설정이 백업 폴더에 남음, 읽지 못하는 `settings.json`은 알리고 그대로 둠, 한 번 더 돌려도 그대로 | `tests\terminal-profile.ps1` | 정상 | 정상 |
| 새 버전 받기: 임시 저장소 두 개로, 옛 `terminal-profile.ps1`을 가진 쪽에서 `update.ps1`을 돌리면 새 스크립트를 받아 옛 조각 파일에 시작 폴더를 넣음. 고쳐 둔 파일이 새 버전과 겹치면 오류로 멈추고 조각 파일은 그대로 | 손으로 한 번(2026-12-21), 시험 스크립트 없음 | 정상 | 정상 |
| `qpwsh` 프로필이 홈 폴더에서 열림. 시작 폴더를 적기 전에는 Windows Terminal을 띄운 폴더에서 열렸음 | 실제 Windows Terminal에서 조각을 고치기 전후로 창을 열어 프롬프트의 폴더를 봄 | 시험 안 함 | 정상 |
| Windows Terminal 1.25가 조각 파일을 읽어 `qpwsh`를 자기 프로필 목록에 올림 | 실제 Windows Terminal의 `settings.json`에 항목이 생기는 것으로 확인 | 정상 | 상태 보기만 |


## 확인되지 않은 건 뭐예요?

| 항목 | 이유 |
|---|---|
| 색과 선의 실제 모양 | 터미널 내용을 글자로만 읽었어요. 사람이 봐야 해요. 완성 목록의 색(폴더 파랑, 설명 황토색, 선택 항목 회색 배경)도 마찬가지예요 |
| 완성 목록: 여러 줄 입력, 한글 파일 이름 | 시험하지 않았어요 |
| 완성 목록: `←` `↑` `PageUp` `PageDown`, 후보를 열을 따라 놓는 예전 방향(`FillAcross`를 끔) | 가는 곳의 계산만 headless로 봤어요. 창에서 눌러 보지는 않았어요 |
| 완성 목록을 연 채 창 크기 바꾸기: Windows Terminal이 아닌 창(예전 콘솔 창, VS Code의 터미널) | 시험하지 않았어요. Windows Terminal에서만 봤어요 |
| `grep`과 `diff`의 색 | 색을 켜는 조건(프로그램이 터미널을 보거나, `--color=always`를 받음)이 맞는 것까지만 확인했어요. 실제 색은 글자로 읽을 수 없었어요 |
| MSYS2, scoop으로 깐 Git | 이 PC에 없어요. `grep`이 PATH에 먼저 있는 경우와 `git`이 대신 불러 주는 파일인 경우를 흉내 내서 확인했어요 |
| node 조각 | 가짜 `node.cmd`와 `package.json`으로 확인했어요. 실제 node로는 안 봤어요 |
| VS Code에 올린 프로필 | 이 PC에 VS Code가 없어요. 지어낸 `settings.json`으로만 시험했고, 실제 VS Code가 그 항목으로 셸을 여는지는 못 봤어요 |
| Windows Terminal에서 `qpwsh`를 골라 연 모습 | 프로필이 Windows Terminal의 목록에 올라간 것과, 그 명령줄이 셸을 띄우는 것까지만 봤어요. 메뉴에서 골라 여는 것과 뺀 뒤 메뉴에서 사라지는 것은 사람이 봐야 해요 |
| `shell.cmd` | 실행하지 않았어요 |
| Windows Terminal, 구형 conhost에서의 표시 | 시험한 곳은 Claude 앱의 터미널 패널뿐이에요 |
| PowerShell 7에서 mise의 디렉터리 변경 훅 | 프롬프트는 정상이지만 `cd` 직후 도구 전환을 따로 확인하지 않았어요 |
| carapace 버전이 바뀔 때 캐시 갱신 | 한 버전으로만 시험했어요 |
| 다른 PC | 시험한 PC는 한 대예요. GitHub에서 새로 받아 돌려 보는 것까지는 이 PC에서 했어요 |


## 얼마나 걸려요?

캐시가 만들어진 뒤 세 번씩 잰 값이에요.

| | 5.1 | 7 (carapace 포함) |
|---|---|---|
| 프로필 전체 로드 | 약 520ms | 약 520ms |
| 프롬프트 1회, 저장소 안 | 약 27ms | 약 34ms |

- 로드 시간은 프롬프트를 조각 파일로 나눈 뒤의 값이에요. 나누기 전에는 390ms, 410ms였어요. 늘어난 약 100ms는 파일 16개를 하나씩 읽는 비용이에요(파일당 4~6ms). 유닉스 명령 연결은 약 10ms예요.
- 프롬프트 시간은 git을 기다리지 않게 한 뒤의 값이에요. 기다리던 때(`TimeoutMs` 150)에는 72ms, 80ms였어요. 조각 파일로 나눈 것은 이 시간에 영향이 없었어요.
- 남은 비용에는 git을 시작하는 것과 mise 훅(예전에 약 25ms로 잼)이 들어 있어요.
- 캐시가 없는 첫 실행은 더 걸려요(7에서 740ms, 2초를 본 적도 있음).
- carapace는 Tab 한 번에 약 200ms가 들어요. 실행 파일이 108MB라 띄우는 데 시간이 걸려요. 잘린 설명이 있으면 한 번 더 불러서 약 80ms가 추가돼요.
- 5.1에서 하루 뒤 캐시 없이 처음 띄웠을 때 3.6초가 걸린 적이 한 번 있어요. 원인은 확인하지 못했어요.


## 알려진 한계는 뭐예요?

- **완성 목록은 열려 있는 동안 키를 직접 읽어요.** 목록이 열린 상태에서는 PSReadLine의 다른 단축키(`Ctrl+R` 등)가 동작하지 않고 목록만 닫혀요. 자세한 것은 [internals.md](internals.md#완성-목록)에 있어요.
- **완성 목록을 연 채 창 크기를 바꾸면 프롬프트부터 다시 그려요.** 두 경우에 옛 프롬프트의 맨 윗줄이 한 줄 남아요: 입력이 창 폭을 정확히 채웠을 때, 그리고 프롬프트보다 좁아진 창을 한 번 더 좁혔을 때예요. 뒤의 것은 다시 넓히면 없어져요. 자세한 것은 [internals.md](internals.md#완성-목록)에 있어요.
- **carapace는 PowerShell 7에서만 연결해요.** carapace가 출력하는 스크립트가 5.1과 맞지 않아요. 5.1에서는 설치되어 있어도 내장 git 완성을 써요.
- **carapace 없이는 git과 mise 외의 명령에 설명이 없어요.** git 옵션 설명은 `git <명령> -h`의 사용법 출력에서 읽어요. 긴 옵션만 나오고 `--no-` 쪽은 "opposite of --x"로 표시해요.
- **PowerShell 5.1에서는** 회색 제안이 없고, `&&`를 쓸 수 없고, 디렉터리를 옮긴 직후가 아니라 다음 프롬프트에서 mise가 반영돼요.
- **유닉스 도구는 PATH 끝에 있어요.** `find`, `tar`, `ssh`, `curl`은 Windows 것이 실행돼요.
- **`cat`, `cp`, `mv`, `rm`, `diff`, `sort`는 유닉스 것이에요.** `rm -Recurse`, `Get-Process | sort CPU` 같은 PowerShell식 사용이 안 돼요. 원래 이름(`Remove-Item`, `Sort-Object`)으로 부르거나 `Use-QwreeyUnix -Off`로 꺼요.
- **PowerShell 5.1은 파이프 입력을 끝에 한꺼번에 넘겨요.** `tail -f log | grep x`가 아무것도 안 내요. 프로그램을 직접 불러도 같아서 5.1 자체의 동작이에요.
- **`grep`의 색 판정은 PowerShell 내부를 읽어요.** 파이프 입력이 있을 때만 그래요. 앞으로의 버전에서 내부가 바뀌면 색만 빠져요.
- **프롬프트의 `Get-QuietlineConfig`가 예전과 달라요.** `ShowHost`, `ShortLength`, `GitTimeoutMs` 같은 키가 없어지고 조각의 옵션이 됐어요.
- **`--recurse-submodules` 없이 받으면 프롬프트가 없어요.** 셸은 열리고, 경고와 함께 고치는 명령(`git submodule update --init`)이 나와요.
- **git 숫자가 최대 0.3초 늦게 바뀌어요.** 프롬프트를 먼저 그리고 git의 답은 나중에 받아요.
- **역슬래시와 와일드카드를 같이 쓰면 Git의 도구가 못 읽어요.** `grep foo lib\*.ps1`은 `lib*.ps1`로 읽혀 실패해요. `lib/*.ps1`은 돼요. `ls`/`ll`/`la`만 직접 풀어서 넘겨요.
- **파이프 중간의 실패는 코드 없이 `err!`만 나와요.** `git log | head`에서 git이 실패하면 마지막 명령의 종료 코드가 0이라 숫자가 비어 보여요.
- **Windows Terminal의 프로필은 올릴 때 깔려 있던 PowerShell로 열려요.** 명령줄에 프로그램을 하나만 적을 수 있어서예요. PowerShell 7을 나중에 깔면 `terminal-profile.ps1`을 다시 돌려야 해요. `-Show`가 그 상태를 알려 줘요. `update.ps1`로 새 버전을 받을 때도 같이 고쳐져요.
- **새 버전을 받으면 손으로 고친 프로필이 기본 내용으로 돌아가요.** `update.ps1`은 지금 쓸 내용과 다른 항목을 모두 새로 써요. `-StartIn`으로 고른 폴더만 남기고, 고치기 전의 것은 `data/`에 복사해 둬요.
- **VS Code에서 뺄 때 원래 모양으로 안 돌아오는 경우가 있어요.** 비어 있던 객체는 `{}`로 닫히고, 비어 있던 프로필 목록은 같이 지워져요. 파일이 없었다면 `{}`만 든 파일이 남아요.
- **VS Code는 기본 위치의 `settings.json`만 찾아요.** `%APPDATA%\Code\User`예요. Insiders, VSCodium, VS Code 안의 다른 프로필은 `-VSCodeSettings`로 경로를 줘야 해요. 그쪽 실물로는 시험하지 않았어요.
- **기본 프로필로 골라 둔 것은 빼도 그대로예요.** VS Code의 `terminal.integrated.defaultProfile.windows`가 `qpwsh`인 채로 남아요.
- **터미널에서 빼도 Windows Terminal의 `settings.json`에 항목 하나가 남아요.** Windows Terminal이 스스로 적어 둔 `"source": "qpwsh"` 항목이에요.
- **ZIP으로 받으면 실행이 막혀요.** `RemoteSigned` 정책이 "인터넷에서 받음" 표시가 붙은 스크립트를 거부해요.
- **PowerShell 오류와 종료 코드 구분은 추정이에요.** `$Error`에 새 기록이 생겼는지로 판단해요.
- **carapace는 전역에 흔적을 남겨요.** `get-env`, `set-env`, `unset-env` 함수와 `$_carapace_completer` 변수를 정의하고 PATH 앞에 자기 폴더를 넣어요. 세션 안에서만 유효해요.
