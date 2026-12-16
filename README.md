# TokenTrot
추론 포함 오늘 출력량과 최근 10초 평균을 표시하는 macOS 메뉴 막대 앱입니다.

## 빌드 및 실행
```bash
bash build.sh
open TokenTrot.app
```

## 점검 및 주의
- `TokenTrot.app/Contents/MacOS/TokenTrot --check` 순서: agy CLI 직접 실행, Antigravity, Codex, Orca agy
- 로컬 DB와 로그 갱신 지연 및 형식 변경 시 일부 집계가 누락될 수 있습니다.
