# qwreey-pwsh

Windows용 PowerShell 환경을 폴더 하나로 제공합니다. 프롬프트(`quietline-pwsh`), fish식 줄 편집, 자동완성을 담고 있고, 아무것도 설치하지 않습니다. 사용법은 [README.md](README.md)에 있습니다.

이 파일은 색인입니다. 필요한 문서만 골라 읽으세요.

## 어떤 문서를 읽을지

| 하려는 일 | 읽을 문서 |
|---|---|
| 기능이나 의존성을 추가하려 한다 | [docs/needs.md](docs/needs.md): 지켜야 할 조건 |
| 다른 셸이나 도구로 바꾸자는 생각이 든다 | [docs/decisions.md](docs/decisions.md): 이미 검토하고 버린 대안과 이유 |
| 지금 뭐가 되고 뭐가 안 되는지 알고 싶다 | [docs/status.md](docs/status.md): 만든 것, 확인된 것, 측정값 |
| 다음에 뭘 할지 고른다 | [docs/todo.md](docs/todo.md): 우선순위별 할 일 |
| 프롬프트, git 정보, 완성 코드, 완성 목록, 유닉스 명령을 고친다 | [docs/internals.md](docs/internals.md): 동작 원리와 실제로 겪은 함정 |
| 고친 것을 확인한다 | [docs/testing.md](docs/testing.md): 시험 스크립트 사용법 |

## 항상 지킬 것

- **`.ps1`, `.psm1`은 ASCII만.** Windows PowerShell 5.1이 BOM 없는 파일을 시스템 코드 페이지로 읽습니다. 특수 문자는 `[char]0x2581`처럼 코드 포인트로, 주석은 영어로 씁니다.
- **PowerShell 5.1에서 돌아가야 함.** 삼항 연산자, `??`, `&&`, `` `e ``를 쓰지 않습니다.
- **폴더 밖에 아무것도 두지 않음.** 모듈 설치, 사용자 프로필 수정, 실행 파일 다운로드를 하지 않습니다. 기록과 캐시는 `data/`에 둡니다.
- **도구는 감지만 함.** mise, carapace, git, eza가 있으면 연결하고 없으면 조용히 건너뜁니다. carapace는 PowerShell 7에서만 연결합니다.
- **시험은 PowerShell 도구로 띄움.** Bash 도구(Git Bash)에서 `powershell`을 띄우면 PATH 앞에 Git의 `usr\bin`이 이미 들어 있어서 명령 충돌 결과가 실제와 달라집니다.
- **`quietline-pwsh/`는 별도 저장소.** `qwreey/quietline-pwsh`가 서브모듈로 들어와 있습니다. 이 폴더 밖의 것을 참조하지 않습니다. 그 안을 고쳤으면 그 저장소에서 먼저 커밋하고, 이 저장소에서는 서브모듈이 가리키는 커밋을 올립니다. 저장소를 합치거나 나누는 일은 사용자에게 묻습니다.
- **프롬프트에 보이는 것을 더할 때는 조각 파일로.** `quietline-pwsh/prompts/`에 파일을 만들고 `conf.default.ps1`에 놓습니다. 색, 기호, 문턱값은 조각의 `Defaults`에 옵션으로 둡니다. 구조는 quietline-fish를 따릅니다.
- **작업 폴더의 이름(투입된 프로젝트 이름)을 어디에도 적지 않음.** 예시 경로는 `~/Des/project`처럼 중립적인 것으로 씁니다.
- **코드 모양은 qwreey-conventions의 `readable-code`, `comments` 규칙대로.** 규칙의 경로 목록에 `.ps1`이 없어 자동으로 실리지 않으니 직접 지킵니다: 함수 바로 위에 무엇을 돌려주는지 한 줄, 긴 함수는 단계 사이에 빈 줄과 짧은 영어 라벨, 본문 안의 이유는 한 줄, 한 글자 변수와 구분선 주석 금지.
- **README와 `docs/`는 qwreey-voice의 어조로.** 큰 머리말은 읽는 사람이 궁금해할 질문, 문장은 해요체, 처음 나오는 용어는 그 자리에서 풉니다.

## 고친 뒤

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\new-testrepo.ps1
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\headless.ps1
```

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File tests\headless.ps1
```

5.1과 7 양쪽에서 돌립니다. 완성 경로가 서로 다릅니다(5.1은 내장 git 완성, 7은 carapace). 프롬프트나 PSReadLine 동작을 건드렸으면 [docs/testing.md](docs/testing.md)의 interactive 시나리오까지 돌립니다. 끝나면 [docs/status.md](docs/status.md)와 [docs/todo.md](docs/todo.md)를 갱신합니다.

## 구성

```
profile.ps1                 진입점
shell.cmd                   단독 창 런처
lib/readline.ps1            줄 편집 (PSReadLine 설정)
lib/pager.psm1              Tab 완성 목록 (설명 표시, 스크롤)
lib/unix.ps1                유닉스 명령 연결 (Git의 도구, ls/ll/la, grep 색, cat/rm, \명령, Use-QwreeyUnix)
lib/completion.ps1          완성 연결 (mise, carapace)
lib/git-completion.psm1     git 완성 (carapace를 쓰지 않을 때: 없거나 5.1)
quietline-pwsh/             프롬프트. 별도 저장소(서브모듈), quietline-fish와 같은 구조
  quietline.psm1            프롬프트 함수, 직전 명령의 상태, 다시 그리기
  conf.default.ps1          기본 색과 조각 배치
  libprompt.ps1             조각 목록과 조각이 불리는 시점
  librender.ps1             조각이 글자를 올려놓는 버퍼
  git-info.ps1              저장소를 보는 조각들이 같이 쓰는 것
  prompts/                  조각마다 파일 하나
tests/                      시험 스크립트
docs/                       이 프로젝트의 기록
data/                       히스토리와 캐시 (git 추적 안 함)
local.ps1                   개인 설정 (git 추적 안 함)
```
