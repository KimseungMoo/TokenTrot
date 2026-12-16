# TokenTrot 로컬 다중 진단, 자동 진단 알림 및 아이콘 번들링 개선

## 변경 요약
- **아이콘·번들 ID 정비 (`build.sh`, `Meter.swift`, `Advisor.swift`, `Insights.swift`, `README.md`)**: `actool` 기반 `Assets.car` 및 표준 `Info.plist` 생성, `dev.sunmoo.TokenTrot` 번들 ID 전환, 기존 `local.sunmoo.TokenTrot` 설정 및 키체인 API 키 자동 이전(새 항목 저장 성공 시에만 구 항목 삭제).
- **앱 내 다중 원인 로컬 진단 (`Advisor.swift`, `Insights.swift`)**: 기본 분석(`provider == 0`)을 외부 연결 없이 동작하는 로컬 다중 진단으로 전환. 캐시율 저하, 긴 세션 누적, 상위 1건 편중, 짧은 요청+큰 문맥, 도구 반복, 입력/출력 비중, 최근 7일 기준 평균 대비 배수를 함께 집계해 3줄 요약·원인 불릿·대상 작업 상세 바로 보기 제공.
- **외부 CLI 분석 차별화 및 진행 상태 (`Advisor.swift`, `Insights.swift`)**: 외부 CLI 프롬프트를 요청 문구·작업 습관 심층 분석에 집중하도록 개편하고, 실행 중 단계·경과 시간·즉시 취소 버튼과 알림 권한 거부 시 인라인 `알림 설정 열기` 버튼 추가.
- **자동 로컬 진단 (`Alerts.swift`, `Insights.swift`)**: 급증 알림 시 오늘 상위 작업 자동 로컬 진단·1줄 제안 첨부 및 이력 카드 자동 반영, 6/12/24시간 정기 로컬 진단 옵션 추가(3시간 요약과 독립된 진단 기준 시각 유지, 결과 생성 시에만 완료 기록).

## 핵심 판단 및 기각 대안
- **온디바이스 소형 LLM 대신 결정적 로컬 규칙 엔진 채택**: macOS 시스템 3B 온디바이스 모델은 잘린 한국어 요청 제목을 억지 조합하거나 캐시율을 오해석하는 왜곡이 발생해 기각하고, 정확한 수치·패턴 진단은 로컬 규칙이 담당하고 프롬프트 문맥 해석은 선택형 외부 CLI로 역할을 분리함.
- **기존 `local.sunmoo.TokenTrot` 유지 대신 번들 ID 전환**: macOS `usernoted`의 TCC 보호 캐시에 아이콘 없는 초기 등록 상태가 남아 있어 새 번들 ID(`dev.sunmoo.TokenTrot`)로 클린 등록하되 기존 설정·키체인 자동 이전으로 호환성 확보.

## 검증 근거
- `HistoryTests.swift` 전체 통과(다중 신호 진단, 요청 제목 수치 오파싱 방지, 3시간 요약 후 24시간 진단 기준 유지, 날짜 변경 리셋, 구조화 `localDiagnose`).
- `build.sh` 빌드 및 `--check`, `plutil -lint`, `codesign --verify --deep --strict`, `/Applications/TokenTrot.app` 재설치 및 실행 확인.
- 독립 diff 교차 리뷰 3회 실행 및 지적 사항(요청 제목 오파싱, 설정/키체인 마이그레이션 안전성, 정기 진단 기준 시각 보존 및 실패 시 미기록) 전원 반영 후 재검증.
