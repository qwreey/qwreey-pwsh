---
description: qwreey-pwsh 의 PowerShell 코드가 지킬 것 (ASCII, 5.1 호환, 코드 모양)
paths: ["**/*.ps1", "**/*.psm1", "**/*.cmd"]
---
- **ASCII만.** Windows PowerShell 5.1이 BOM 없는 파일을 시스템 코드 페이지로 읽습니다. 특수 문자는 `[char]0x2581`처럼 코드 포인트로, 주석은 영어로 씁니다.
- **PowerShell 5.1에서 돌아가야 함.** 삼항 연산자, `??`, `&&`, `` `e ``를 쓰지 않습니다.
- **코드 모양은 qwreey-conventions의 `readable-code`, `comments` 규칙대로.** 그 규칙의 경로 목록에 `.ps1`이 없어 자동으로 실리지 않습니다: 함수 바로 위에 무엇을 돌려주는지 한 줄, 긴 함수는 단계 사이에 빈 줄과 짧은 영어 라벨, 본문 안의 이유는 한 줄, 한 글자 변수와 구분선 주석 금지.
- **값을 로직에 박지 않음.** 색, 기호, 문턱값, 순서는 기본값이 있는 설정으로 둡니다.
- **시험은 PowerShell 도구로 띄움.** Bash 도구(Git Bash)에서 `powershell`을 띄우면 PATH 앞에 Git의 `usr\bin`이 이미 들어 있어서 명령 충돌 결과가 실제와 달라집니다.
