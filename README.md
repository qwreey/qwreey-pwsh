# qwreey-pwsh

## 이게 뭐예요?

Windows에서 쓸 만한 PowerShell 환경을 폴더 하나에 담은 거예요.

이 폴더의 `profile.ps1`로 PowerShell을 띄우면 설정된 셸이 열려요. 그냥 띄운 PowerShell은 원래 그대로예요. 아무것도 설치하지 않아서, 폴더를 지우면 남는 것이 없어요.

```
→ err! 1
▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁
▍ user @ host : ~/Des/project/src [main +1 !2 ?1 ↑1]
▍$ 
```

열면 이런 것들이 달라져요.

- **프롬프트**: 지금 위치, git 상태, 직전 명령의 실패 여부가 보여요. [quietline-fish](https://github.com/qwreey/quietline-fish)를 옮긴 [quietline-pwsh](https://github.com/qwreey/quietline-pwsh)예요.
- **자동완성**: `Tab`을 누르면 후보마다 설명이 옆에 붙은 목록이 열려요.
- **회색 제안**: 예전에 쳤던 명령이 입력 중에 흐리게 떠요. `→`로 받아요.
- **유닉스 명령**: `grep`, `sed`, `head`, `ls -la`, `rm -rf` 같은 명령이 그대로 돼요.
- **mise**: 도구 버전 관리자인 mise를 자동으로 연결해요(`mise activate`).


## 어떻게 받아요?

```powershell
git clone --recurse-submodules https://github.com/qwreey/qwreey-pwsh "$HOME\.config\qwreey-pwsh"
```

위치는 어디든 괜찮아요. 다른 곳에 받았다면 아래에 나오는 경로도 그 위치로 바꿔 주세요.

`--recurse-submodules`는 프롬프트를 같이 받는 옵션이에요. 프롬프트는 별도 저장소라서, 빼먹으면 프롬프트 없이 열리고 고치는 명령이 한 줄 나와요. 그 명령은 이거예요.

```powershell
git -C "$HOME\.config\qwreey-pwsh" submodule update --init
```

나중에 새 버전을 받을 때는 셸 안에서 이렇게 해요.

```powershell
qpwsh-update
```

새 커밋을 먼저 받아 와서 목록으로 보여 주고, 두 번 물어요.

```
New commits: 2
  1a2b3c4 pager: ...
  5d6e7f8 README: ...

  README.md      | 4 +++-
  lib/pager.psm1 | 9 +++++++--
  2 files changed, 10 insertions(+), 3 deletions(-)

Show the diff? [Y/n]:
Apply the update? [y/N]:
```

- **`Show the diff?`**: Enter만 누르면 바뀐 내용을 보여 줘요. 길면 `q`로 닫아요.
- **`Apply the update?`**: `y`를 눌러야 적용돼요. Enter만 누르면 아무것도 바꾸지 않아요. 한글 자판인 채로 눌러도(`ㅛ`) 알아들어요.
- **적용되는 것은 목록에 보인 그 커밋이에요.** 묻는 사이에 원격에 더 올라온 것은 다음번에 받아요.
- **이 폴더를 고쳐 두었으면**: 업데이트가 건드리는 파일을 고쳐 두었거나 직접 커밋한 것이 있으면 멈추고 아무것도 바꾸지 않아요. 그때는 `git pull`로 직접 합쳐요.

적용하면 프롬프트까지 새 버전이 되고, 터미널 목록에 올려 둔 `qpwsh` 프로필이 있으면 새 버전에 맞게 다시 써요. 끝나면 셸을 새로 열어요.

셸 밖에서는 스크립트를 직접 불러요. 같은 일을 해요. 묻지 않고 받으려면 끝에 `-Yes`를 붙여요.

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$HOME\.config\qwreey-pwsh\update.ps1"
```

- **올린 적이 없으면**: 프로필은 건드리지 않아요.
- **프로필을 손으로 고쳐 뒀으면**: 고친 것은 사라지고 새 버전의 내용이 돼요. `-StartIn`으로 고른 폴더만 남아요. 고치기 전의 항목은 이 폴더의 `data/`에 복사해 둬요.

`update.ps1`이 없는 예전 버전이라면 아래 명령으로 먼저 한 번 받아요. 그러면 `update.ps1`이 생기고, 그다음에 바로 위 명령을 한 번 돌리면 프로필까지 맞춰져요. `qpwsh-update`는 받은 뒤에 새로 연 셸부터 있어요.

```powershell
git -C "$HOME\.config\qwreey-pwsh" pull --recurse-submodules
```

ZIP으로 받는 것은 피해 주세요. Windows가 "인터넷에서 받은 파일" 표시를 붙여서 실행이 막혀요.


## 뭘 더 깔면 좋아요?

없어도 열리지만, 있으면 그만큼 더 편해져요. 있는지는 셸을 열 때마다 알아서 확인하니까, 나중에 깔아도 셸만 새로 열면 돼요.

**PowerShell 7**: Windows에 들어 있는 PowerShell 5.1의 새 버전이에요. 회색 제안과 `&&`가 생기고, 폴더를 옮기면 mise가 바로 반영돼요.

```powershell
winget install --id Microsoft.PowerShell --source winget
```

**carapace**: 수백 개 명령의 자동완성을 모아 둔 도구예요. 없으면 git과 mise에만 설명이 붙고, 있으면 나머지 명령에도 붙어요. PowerShell 7에서만 연결돼요.

```powershell
mise use -g carapace
```

**eza**: 색과 아이콘이 붙는 `ls`예요. 없으면 `ls`, `ll`, `la`가 Git에 들어 있는 `ls`로 동작하고, 있으면 eza로 동작해요.

```powershell
mise use -g eza
```

eza의 아이콘은 Nerd Font(아이콘 글자가 들어 있는 글꼴)로 그려요. 터미널 글꼴을 Nerd Font로 맞춰 두었다고 보고 기본으로 켜 두었어요. 아이콘 자리에 네모가 보이면 글꼴이 아직 안 맞은 거예요.


## 어떻게 열어요?

세 가지 중 편한 쪽을 고르면 돼요.

**터미널의 프로필로**: Windows Terminal과 VS Code의 터미널 목록에 `qpwsh`라는 이름으로 올려요. 둘 중 깔려 있는 곳에만 올리고, 기본 프로필은 바꾸지 않아요.

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$HOME\.config\qwreey-pwsh\terminal-profile.ps1"
```

- **Windows Terminal**: 탭 줄의 `∨` 메뉴에 `qpwsh`가 생겨요. 안 보이면 Windows Terminal을 닫았다 열어요. 프로필은 올릴 때 깔려 있던 PowerShell로, 홈 폴더에서 열려요. PowerShell 7을 나중에 깔았다면 이 명령을 한 번 더 실행해요. 다른 폴더에서 열고 싶으면 `-StartIn <폴더>`를 붙여요. 고른 폴더는 새 버전을 받을 때도 그대로 남아요.
- **VS Code**: 터미널 패널의 `+` 옆 `∨` 메뉴에 생겨요. `settings.json`에 항목 하나를 넣고 나머지는 그대로 둬요. 고치기 전의 파일은 이 폴더의 `data/`에 복사해 둬요. Insiders처럼 설정 파일이 다른 곳에 있으면 끝에 `-VSCodeSettings <settings.json 경로>`를 붙여요.
- **기본으로 쓰려면**: Windows Terminal은 설정의 "시작"에서 기본 프로필로 고르고, VS Code는 명령 팔레트의 `Terminal: Select Default Profile`에서 골라요.
- **상태 보기와 빼기**: 같은 명령 끝에 `-Show`를 붙이면 지금 상태만 보여 주고, `-Remove`를 붙이면 양쪽에서 빼요.

**창 하나로**: `shell.cmd`를 더블클릭해요.

**직접**: 아무 터미널에서나 이렇게 실행해요.

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -NoExit -File "$HOME\.config\qwreey-pwsh\profile.ps1"
```

`-ExecutionPolicy`는 그 창에만 적용돼요. 시스템 설정은 바뀌지 않아요.


## grep 같은 명령도 돼요?

돼요. Git for Windows 안에 유닉스 도구가 240개쯤 들어 있어서(`grep`, `sed`, `awk`, `head`, `tail`, `less`, `wc`, `xargs`, `which` 등), 그 폴더를 이 셸에서만 PATH 맨 끝에 붙여요.

```powershell
winget list | grep -i clip
```

PowerShell이 다른 뜻으로 쓰던 이름 몇 개는 유닉스 쪽으로 돌려 놨어요.

| 명령 | 동작 |
|---|---|
| `ls`, `ll`, `la` | 폴더를 먼저 보여 줘요. `ll`은 자세히(`-l`), `la`는 숨긴 파일까지(`-al`) |
| `grep`, `diff` | 화면에 찍을 때 색이 나와요(`--color=auto`). 다른 명령으로 넘기거나 변수에 담을 때는 색이 섞이지 않아요 |
| `cat`, `cp`, `mv`, `rm`, `diff`, `sort` | PowerShell 명령 대신 유닉스 도구가 실행돼요. `rm -rf`가 돼요 |
| `\ls`, `\sort`처럼 앞에 `\` | 별칭이나 함수를 건너뛰고 그 이름의 실행 파일을 바로 실행해요. bash, fish와 같아요 |

몇 가지는 알아 두면 좋아요.

- **위 여섯 이름에는 PowerShell식 인자가 안 통해요**: `rm -Recurse`, `Get-Process | sort CPU` 같은 것이요. PowerShell 쪽은 원래 이름(`Remove-Item`, `Sort-Object`, `Get-Content`, `Copy-Item`, `Move-Item`, `Compare-Object`)으로 불러요.
- **Windows에 같은 이름이 있으면 Windows 것이 실행돼요**: `find`, `tar`, `ssh`, `curl`이 그래요. Git 쪽을 쓰려면 `C:\Program Files\Git\usr\bin\find.exe`처럼 경로로 부르거나, 아래처럼 이름 목록에 넣어요.
- **역슬래시와 `*`를 같이 쓰면 못 읽어요**: `grep foo lib\*.ps1`은 실패하고 `grep foo lib/*.ps1`은 돼요. `ls`, `ll`, `la`는 어느 쪽이든 돼요.
- **PowerShell 5.1은 파이프로 넘긴 내용을 끝에 한꺼번에 줘요**: `tail -f log | grep x`처럼 끝나지 않는 명령을 이으면 아무것도 안 나와요. PowerShell 7에서는 한 줄씩 바로 넘어가요.

### 다른 도구를 쓰거나, 끄려면요?

`local.ps1`(아래 "내 입맛대로 바꾸려면요?"에 나오는 개인 설정 파일)에 적어요.

```powershell
# Git 것 대신 MSYS2의 도구를 쓰기
Use-QwreeyUnix 'C:\msys64\usr\bin'

# 유닉스 명령을 전부 끄기. ls, cat, rm이 PowerShell 것으로 돌아가요
Use-QwreeyUnix -Off

# 이름을 더하거나 빼기. 고친 뒤 Use-QwreeyUnix를 한 번 불러야 반영돼요
$QwreeyPwsh.Unix.Names = @('cat', 'cp', 'mv', 'rm', 'diff', 'sort', 'find')
$QwreeyPwsh.Unix.Args.grep = @('--color=auto', '--line-number')
Use-QwreeyUnix
```

- **`grep`이 이미 PATH에 있으면 그쪽을 써요**: MSYS2나 다른 도구 모음을 직접 PATH에 넣어 둔 경우예요. 이때는 Git의 폴더를 붙이지 않아요. 두 벌이 섞이면 서로 부를 때 충돌하기 때문이에요.
- **Git을 어디에 어떻게 깔았든 찾아요**: PATH의 `git`에서 출발해 찾고, 못 찾으면 git에게 설치 위치를 물어요.


## Tab을 누르면 어떻게 돼요?

후보가 하나면 바로 입력돼요. 여럿이면 공통된 부분까지 입력하고 목록을 열어요.

```
▍$ git add --
--dry-run          (dry run)
--verbose          (be verbose)
--interactive      (interactive picking)
--patch            (select hunks interactively)
rows 1 to 16 of 42
```

- **설명**: 후보마다 옆에 붙어요. 고른 후보의 설명은 목록 맨 아래에도 늘 전체가 나와요. 칸에 안 들어가 잘린 설명도 거기서 다 읽을 수 있어요.
- **스크롤**: 창에 다 안 들어가면 스크롤되고, 지금 몇 번째 줄인지 아래에 나와요. 고른 줄 아래위로 두 줄을 남기고 밀려서, 고른 줄이 가장자리에 닿으면 거기가 목록의 끝이에요.
- **순서**: 열이 여럿이면 후보가 왼쪽에서 오른쪽으로, 그다음 아랫줄로 이어져요. `Tab`으로 넘기는 동안 목록이 위로 되돌아가지 않아요.
- **색**: 폴더, 명령, 옵션을 색으로 구분해요.

목록이 열려 있을 때는 이렇게 움직여요.

| 키 | 동작 |
|---|---|
| `Tab` / `Shift+Tab` | 다음 / 이전 후보. 고른 후보가 바로 입력 줄에 들어가요 |
| 방향키 | `→` `←`는 다음 / 이전 후보(줄 끝에서 다음 줄로 넘어가요). `↓` `↑`는 같은 열의 아래 / 위 |
| `PageUp` / `PageDown` | 한 화면씩 |
| `Enter` | 고른 후보로 확정해요. 실행은 `Enter`를 한 번 더 눌러요 |
| `Esc` | 고르기 전으로 되돌리고 닫아요 |
| 글자, `Backspace` | 입력 줄에 반영하고 목록을 다시 걸러요 |

목록 밖에서 쓰는 키예요.

| 키 | 동작 |
|---|---|
| `→` / `End` | 회색 제안을 전부 받아요 |
| `Ctrl+→` | 회색 제안에서 다음 단어만 받아요 |
| `↑` / `↓` | 지금 입력한 글자로 시작하는 히스토리만 찾아요 |
| `Ctrl+D` | 빈 줄에서 셸을 닫아요 |
| `Ctrl+W` | 앞 단어를 지워요 |
| `Ctrl+Space` | PowerShell의 원래 완성 메뉴 |


## 프롬프트는 어떻게 읽어요?

| 표시 | 뜻 |
|---|---|
| `→ err! 1` | 직전 명령이 종료 코드 1로 실패했어요 |
| `→ 12s taken` | 직전 명령이 10초 넘게 걸렸어요 |
| `~/Des/project` | 지금 위치. 중간 폴더는 3글자로 줄이고, git 저장소의 맨 위 폴더에는 밑줄이 그어져요 |
| `njs=22.1.0` | Node.js 버전. `package.json`이 있는 프로젝트 안에서만 나와요 |
| `[main +1 !2 ?1]` | 브랜치, 스테이징한 파일 1개, 수정한 파일 2개, git이 모르는 파일 1개 |
| `↓2` `↑1` `*1` `#1` | 뒤처진 커밋, 앞선 커밋, 스태시, 충돌 |
| `$` / `#` | 일반 권한 / 관리자 권한. 입력에 문법 오류가 있는 동안은 빨간색이에요 |

창이 좁으면 사용자 이름과 컴퓨터 이름부터 생략해요.


## 내 입맛대로 바꾸려면요?

폴더에 `local.ps1`을 만들면 맨 마지막에 불러와요. git이 추적하지 않는 파일이라 개인 설정을 두기 좋아요.

```powershell
Set-Alias g git

# 완성 목록: 한 번에 보이는 줄 수, 폴더 색
$pager = Get-QwreeyPagerConfig
$pager.MaxRows = 10
$pager.FillAcross = $false    # 후보를 fish처럼 위에서 아래로, 그다음 오른쪽 열로
$pager.ScrollMargin = 0       # 고른 줄이 가장자리에 닿은 뒤에 스크롤
$pager.ColorDirectory = '698EFF'

# ls: eza 아이콘 끄기
$QwreeyPwsh.Lister.Args = @('--group-directories-first')
```

- **완성 목록 설정 전체**: `lib/pager.psm1` 맨 위에 있어요.

### 프롬프트를 바꾸려면요?

프롬프트는 조각(사용자 이름, 위치, git 같은 것 하나하나)을 순서대로 늘어놓은 거예요. 조각마다 `quietline-pwsh/prompts/` 안에 파일이 하나씩 있고, 기본 배치는 `quietline-pwsh/conf.default.ps1`에 있어요.

```powershell
# 조각 하나의 옵션 바꾸기
(Get-QuietlinePrompt pwd).Options.ShortLength = 1
(Get-QuietlinePrompt git).Options.Staged = 'S'
(Get-QuietlinePrompt pwd).Options.DirnameColor = Get-QuietlineColor '#87AFFF' -Bold

# 조각 빼기: 컴퓨터 이름과 그 앞의 " @ "
Remove-QuietlinePrompt hostname, at

# 처음부터 내 배치로
Clear-QuietlinePrompt
Add-QuietlinePrompt prefix
Add-QuietlinePrompt pwd @{ ShortLength = 1 }
Add-QuietlinePrompt git
```

- **조각의 옵션 전체**: 그 조각 파일 맨 위 `Defaults`에 기본값과 함께 있어요.
- **지금 놓인 조각 이름**: `Get-QuietlinePrompt | ForEach-Object { $_.Name }`으로 봐요.
- **쓰지 않는 조각은 읽지 않아요**: 조각 파일은 배치에 처음 넣을 때 읽어요.
- **내 조각 만들기**: 같은 모양의 파일을 아무 폴더에나 두고 `(Get-QuietlineConfig).PromptPath += '그 폴더'`를 한 뒤 파일 이름으로 `Add-QuietlinePrompt` 해요.


## 안에 뭐가 들어 있어요?

```
profile.ps1                 진입점
shell.cmd                   창 하나로 여는 런처
terminal-profile.ps1        Windows Terminal과 VS Code의 터미널 목록에 올리기, 빼기
update.ps1                  새 버전 받기 (셸 안에서는 qpwsh-update. 올려 둔 터미널 프로필도 새로 씀)
lib/readline.ps1            줄 편집 (PSReadLine 설정)
lib/pager.psm1              Tab 완성 목록
lib/unix.ps1                유닉스 명령 연결 (Git의 도구, ls/ll/la, grep 색, cat/rm, \명령)
lib/completion.ps1          완성 연결 (mise, carapace)
lib/git-completion.psm1     git 완성 (carapace를 쓰지 않을 때)
quietline-pwsh/             프롬프트. 별도 저장소예요 (서브모듈)
  quietline.psm1            프롬프트 함수, 직전 명령의 상태, 다시 그리기
  conf.default.ps1          기본 색과 조각 배치
  libprompt.ps1             조각 목록과, 조각이 불리는 시점
  librender.ps1             조각이 글자를 올려놓는 버퍼
  git-info.ps1              저장소를 보는 조각들이 같이 쓰는 것
  prompts/                  조각마다 파일 하나
tests/                      시험 스크립트
docs/                       설계 배경, 현황, 할 일 (CLAUDE.md가 색인)
data/                       히스토리와 캐시 (git 추적 안 함)
local.ps1                   개인 설정 (git 추적 안 함)
```

스크립트를 고친다면 ASCII로만 써 주세요. Windows에 들어 있는 PowerShell 5.1은 BOM(파일 맨 앞의 인코딩 표시) 없는 스크립트를 시스템 코드 페이지로 읽어서, 한글이나 특수 문자가 섞이면 깨져요.


## 지우려면요?

터미널에 프로필을 올렸다면 먼저 빼고, 그다음 폴더를 지우면 끝이에요.

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$HOME\.config\qwreey-pwsh\terminal-profile.ps1" -Remove
```

두 가지는 빼도 남아요.

- **Windows Terminal의 기록**: 한 번 본 프로필을 자기 `settings.json`에 `"source": "qpwsh"`인 항목으로 적어 둬요. 거슬리면 그 항목을 직접 지워요.
- **기본 프로필 설정**: `qpwsh`를 기본으로 골라 뒀다면 다른 프로필로 다시 골라요.


## 라이선스는요?

MIT예요. 전문은 [LICENSE](LICENSE)에 있어요.
