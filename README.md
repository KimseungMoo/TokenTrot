# TokenTrot

[English](#tokentrot) | [한국어 가이드](#한국어-가이드)

A lightweight macOS menu bar app that displays today's AI token usage and recent tokens-per-second rate alongside an animated running horse icon, with local usage history, automatic local usage alerts, and optional AI-assisted analysis in source builds. Built natively with Swift, SwiftUI, Charts, Cocoa, SQLite3, CryptoKit, Security, ServiceManagement, and UserNotifications with no external packages.

> Note: The in-app menu and settings labels are currently in Korean.

## Requirements

- macOS (macOS 13 or later for `SMAppService` login items, SwiftUI `Charts`, and grouped SwiftUI settings)
- Homebrew (for installing the prebuilt universal `v0.1.0` app without a source build)
- Xcode Command Line Tools (`swiftc`, `codesign`): required to build from source (`xcode-select --install`)

## Install and Run

> Note: **Usage History, Automatic Usage Alerts, and AI Analysis are currently available in source builds only** (no public release yet). The existing Homebrew cask (`v0.1.0`) includes only the menu bar meter and settings.

### Build from Source (Required for Usage History, Alerts & AI Analysis)

Requires Xcode Command Line Tools (`xcode-select --install`).

Downloads and extracts `TokenTrot-main` into the current directory without requiring Git:

```bash
curl -fL https://github.com/KimseungMoo/TokenTrot/archive/refs/heads/main.tar.gz | tar -xz
cd TokenTrot-main
bash build.sh
open TokenTrot.app
```

Alternative with `git clone`:

```bash
git clone https://github.com/KimseungMoo/TokenTrot.git
cd TokenTrot
bash build.sh
open TokenTrot.app
```

What `build.sh` does:
- Copies `AppIcon.icns` into `TokenTrot.app/Contents/Resources/` and generates `TokenTrot.app/Contents/Info.plist` (`CFBundleIdentifier`: `local.sunmoo.TokenTrot`, `CFBundleIconFile`: `AppIcon.icns`, `LSUIElement`: `true` so it runs without a Dock icon)
- Compiles `Meter.swift`, `Settings.swift`, `History.swift`, `Insights.swift`, `Advisor.swift`, and `Alerts.swift` with `swiftc -O`
- Ad-hoc signs `TokenTrot.app` with `codesign --force -s -`
- Runs `TokenTrot.app/Contents/MacOS/TokenTrot --check` to print today's token counts in order: `[agy CLI, Antigravity, Codex, Orca agy]`

Optional CLI flags:
- `TokenTrot.app/Contents/MacOS/TokenTrot --check`: Print today's counts for the four sources and exit.
- `TokenTrot.app/Contents/MacOS/TokenTrot --history`: Launch the app and open the Usage History & AI Analysis window immediately.
- `TokenTrot.app/Contents/MacOS/TokenTrot --settings`: Launch the app and open the Settings window immediately.

> On first launch (unless `--settings` is passed), TokenTrot opens the Usage History & AI connection setup screen once. You can skip AI connection and still view local history.

### Homebrew (`v0.1.0`, Menu Bar Meter & Settings Only)

Installs the prebuilt universal `v0.1.0` app without needing a source build (does not include Usage History, Automatic Alerts, or AI Analysis). Running `brew trust KimseungMoo/tap` is a one-time setup for this tap:

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

> Note: The prebuilt app is ad-hoc signed and not notarized. On first launch, macOS Gatekeeper may block it; if so, allow it in **System Settings > Privacy & Security** and open it again.

## Menu and Settings

Click the horse icon in the menu bar to view:
- Today's total for the selected metric (`오늘 출력/입력/전체 · N 토큰`)
- Per-source breakdown (`Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex`, or `끔` when disabled)
- Recent rolling average (`최근 N초 평균 · X.X 토큰/초`) and metric note (`로컬 기록 기준`)
- `사용 이력 및 AI 분석…` (`⌘H`): Open the Usage History & AI Analysis window (source build only)
- `설정…` (`⌘,`): Open the Settings window (`TokenTrot 설정`)
- `TokenTrot 종료` (`⌘Q`): Quit the app

Hovering over the menu bar item shows a tooltip with today's total and recent average.

Available options in Settings (`설정…`):
- **집계 대상 (Sources)**: Toggle `Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, and `Codex` individually (all enabled by default).
- **토큰 기준 (Metric)**:
  - `출력` (default): Output tokens (includes reasoning tokens)
  - `입력`: Input tokens (includes cache read tokens)
  - `전체`: Input + output tokens
- **갱신 주기 (Refresh interval)**: `1초`, `2초` (default), or `5초`.
- **평균 구간 (Average window)**: `10초` (default), `30초`, or `60초`.
- **표시 형식 (Menu bar format)**: `자동 전환` (shows `t/s` while active, today's total when idle; default), `오늘 누계`, `초당 토큰`, `누계와 속도`, or `말만 표시`.
- **말 애니메이션 (Horse animation)**: `끄기`, `느리게` (0.5x), `보통` (1.0x, default), or `빠르게` (2.0x).
- **로그인 시 TokenTrot 실행 (Launch at login)**: Registers or unregisters the app via `SMAppService.mainApp`.

Settings are saved locally in `UserDefaults` under `local.sunmoo.TokenTrot`.

## Usage History and AI Analysis (Source Build Only)

Open via `사용 이력 및 AI 분석…` (`⌘H`) or `--history` to inspect past usage by period (`오늘`, `7일`, `30일`, `전체`), metric sorting (`새 입력` uncached input by default, `전체`, `출력`), daily bar chart, grouping (`작업`, `프로젝트`, `모델`, `유형 추정`, `세션`, `서비스`), and search. In `작업` view, click `상세` on any row to open `작업 상세` with timestamp, project, hashed session ID, uncached/cached/output counts, and tool calls.

- **Local storage and background refresh**: After initial setup, while TokenTrot is running with automatic alerts enabled, it incrementally refreshes `~/Library/Application Support/TokenTrot/history.sqlite` (directory permissions `0700`) in the background every 15 minutes, as well as when you open the history window or click `새로고침`. Background checks require notification permission and cache only numeric usage, timestamps, source indices and hashed file identifiers. Opening or refreshing the history window stores timestamp, source, hashed 8-character session ID, project name, model, input/output/cached tokens, tool names/counts, and a first-line request excerpt (up to 120 characters with best-effort regex redaction to `[비공개]`; sensitive text may still remain).
- **Incomplete log coverage**: Only existing local logs for enabled sources are indexed. Deleted, rotated, or unreadable upstream files are not recovered (skipped files are reported as an error count). Project names come from Codex `cwd` (`agy`/Antigravity/Orca entries default to `미분류`), and task categories or repeat/cache signals are heuristic review candidates rather than exact measurements.
- **Deletion and reimport**: Clicking `이력 삭제` wipes `history.sqlite` (`PRAGMA secure_delete=ON; DELETE FROM history; DROP TABLE IF EXISTS pulse; VACUUM`), clears in-memory AI analysis results, and resets the automatic alert schedule and delivered notifications without touching original source logs. Remaining local logs on disk are reimported on the next automatic check (if enabled), when clicking `새로고침`, or when reopening the history window.
- **Automatic local usage alerts (`자동 알림`)**:
  - Open the `자동 알림` popover in the history window to configure background alerts (active after initial setup while TokenTrot is running).
  - **Defaults and toggles**: `사용량 요약` (digest) defaults to every `3시간마다` (`끔`, `1`/`3`/`6`/`12`/`24` hours; notifies only when today's `새 입력 + 출력` increased since the previous alert) and `사용량 급증 시 알림` (spike alert) defaults to **on**. Setting `사용량 요약` to `끔` and turning off `사용량 급증 시 알림` stops both automatic alerts and 15-minute background history checks.
  - **Spike threshold and attribution**: Compares today's cumulative `새 입력` (uncached input) and `출력` (output) up to the current time of day against prior days in the last 7 days (requires at least 3 days with recorded usage up to that time). Sends at most one spike alert per day when usage is at least **2x** the median and exceeds it by at least **50,000** uncached input tokens or **5,000** output tokens. Because history records are grouped by each task's timestamp, time-of-day totals and comparisons are estimated by task time.
  - **Permissions and privacy**: Requests macOS notification permission when enabled (`알림 설정 열기` opens System Settings > Notifications if denied). Automatic alerts run locally with **no AI calls** and show **numeric counts/ratios only** (no task text, prompts, or project names). Clicking a notification opens the history window. You can also run an immediate check with `지금 점검`. If a background check encounters unreadable log files, it marks the summary as partial and skips spike detection for that check.
- **Optional AI connection**: Connecting an AI provider is optional (`연결 안 함` / `연결 건너뛰기` works for local history). Supported options:
  - Existing local CLI login: `Codex CLI` (`codex`), `Claude Code` (`claude`), or `Antigravity CLI` (`agy`).
  - API key via macOS Keychain: `OpenAI API 키 · Codex CLI` requires local `codex`, stores the key in macOS Keychain (`local.sunmoo.TokenTrot` / `openai`), incurs API charges, and can be cleared via `저장한 키 삭제`.
  - CLI binaries are searched in `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, and `/bin`. Model name can be left blank to use the CLI default.
- **Manual editable preview, results, and notifications**:
  - AI analysis never runs automatically. Clicking `상위 작업 N건 분석` (up to 10 items, excluding prior `TokenTrot 분석.` requests) or a row's `분석` button opens an editable preview (`TextEditor`) so you can review and remove sensitive details before clicking `분석 요청 보내기`.
  - Sending a request transmits the edited text to the selected external service via its local CLI, consuming quota or API billing.
  - Completed results appear as a short summary card (headline and one recommended action) with `상세 보기` for full evidence, limits, and CLI-reported usage. In-flight runs continue if you close the history window, and the latest result stays in memory only until the app exits or you dismiss it (`결과 닫기`).
  - Before sending, you can optionally toggle `완료 알림에 권장 행동 한 줄 표시` to receive a one-line macOS notification when a manual AI run finishes. This is separate from automatic local usage alerts: it applies only to manual AI runs, may contain task information, and resets to off when the app restarts.
  - TokenTrot runs the CLI in an isolated `0700` temp directory with restricted environment variables, read-only/no-tool/ephemeral flags where supported, and a 120-second timeout. Antigravity plan mode can use tools to read additional files. The underlying CLI may append its own instructions or save conversation logs depending on its version and configuration.

## Launch at Login

- Enable or disable `로그인 시 TokenTrot 실행` in Settings (`설정…`).
- If macOS marks the login item as requiring approval, click `시스템 설정에서 로그인 항목 허용` in Settings to open System Settings > General > Login Items.
- Because `SMAppService` registers the current `TokenTrot.app` bundle path, turn off Launch at Login before moving or deleting `TokenTrot.app`.

## Quit and Uninstall

- **Quit**: Click the menu bar item and select `TokenTrot 종료` (`⌘Q`), or run:
  ```bash
  pkill -x TokenTrot
  ```
- **Uninstall**:
  1. Turn off `로그인 시 TokenTrot 실행` in Settings if enabled.
  2. Quit TokenTrot.
  3. If installed via Homebrew:
     ```bash
     brew uninstall --cask KimseungMoo/tap/token-trot
     ```
     If built from source, delete `TokenTrot.app` (or the extracted `TokenTrot-main` / cloned `TokenTrot` directory).
  4. Optionally remove saved preferences, local history cache, and Keychain API key:
     - Click `저장한 키 삭제` in the AI connection screen before quitting if you saved an OpenAI API key.
     - Remove preferences and cached history:
       ```bash
       defaults delete local.sunmoo.TokenTrot
       rm -rf "$HOME/Library/Application Support/TokenTrot"
       ```

## Privacy and Aggregation Limitations

- **Source logs stay read-only**: TokenTrot never modifies upstream session files. SQLite databases are opened read-only, and Codex `.jsonl` logs are read sequentially from local disk.
- **Local storage vs. network behavior**:
  - The **menu bar meter** is completely local, makes no network requests, and does not store conversation contents.
  - **Usage history and automatic alerts** (source build) run completely locally with no network requests or AI calls. While the app runs with automatic alerts enabled, background checks refresh `~/Library/Application Support/TokenTrot/history.sqlite` every 15 minutes (numeric usage only, without request excerpts or tool names). Automatic alert banners contain only numeric totals or ratios and never include task text.
  - **AI analysis** (source build) never runs automatically and makes network requests **only** when you configure a provider and manually click `분석 요청 보내기` after reviewing the editable preview. Results stay in memory only until the app exits or are dismissed. Its optional manual completion notification is separate from automatic usage alerts, may display task information, and resets to off on restart. An optional OpenAI API key is stored in macOS Keychain rather than `UserDefaults` or SQLite.
- **Local paths read**:
  - `~/.gemini/antigravity-cli/conversations/*.db` (`agy CLI · 직접 실행`)
  - `~/.gemini/antigravity/conversations/*.db` (`Antigravity`)
  - `~/.codex/sessions/**/*.jsonl` (`Codex`)
  - `~/Library/Application Support/orca/agy-sessions/*/conversations/*.db` (`Orca · agy`)
- **Day boundary and deduplication**: "Today" starts at local midnight (`Calendar.current.startOfDay`). Only files modified since today's start (including SQLite `-wal` files) are scanned. Across SQLite sources, duplicate database filenames are counted only once in scan order (`agy CLI`, `Antigravity`, `Orca · agy`).
- **Aggregation limits**:
  - Counts depend on when each tool flushes its local SQLite DB/WAL or `.jsonl` log, so live numbers and `t/s` speed may lag or arrive in bursts.
  - Changes in upstream database schemas, protobuf field IDs, or Codex `token_count` JSON format can cause partial or missing counts.

---

## 한국어 가이드

오늘 AI 토큰 사용량과 최근 초당 토큰 속도를 달리는 말 아이콘과 함께 macOS 메뉴 막대에 표시하는 초경량 네이티브 앱입니다. 소스 빌드에서는 로컬 사용 이력, 자동 로컬 사용량 알림, 선택적 AI 분석 기능도 함께 제공합니다. 외부 패키지 없이 Swift, SwiftUI, Charts, Cocoa, SQLite3, CryptoKit, Security, ServiceManagement, UserNotifications 프레임워크만으로 빌드됩니다.

### 요구 사항

- macOS (로그인 항목 `SMAppService`, SwiftUI `Charts`, 그룹형 설정 화면 사용을 위해 macOS 13 이상 필요)
- Homebrew (소스 빌드 없이 사전 빌드된 유니버설 `v0.1.0` 앱 설치용)
- Xcode Command Line Tools (`swiftc`, `codesign`): 소스에서 직접 빌드할 때 필요 (`xcode-select --install`)

### 설치 및 실행

> 안내: **사용 이력, 자동 사용량 알림, AI 분석 기능은 현재 소스 빌드에서만 사용할 수 있습니다**(공개 릴리스 미포함). 기존 Homebrew cask(`v0.1.0`)에는 메뉴 막대 미터와 설정 기능만 포함되어 있습니다.

#### 소스에서 빌드 (사용 이력·자동 알림·AI 분석 포함)

Xcode Command Line Tools(`xcode-select --install`)가 필요합니다.

Git 없이 현재 폴더에 `TokenTrot-main`을 내려받아 압축을 풀고 바로 빌드합니다.

```bash
curl -fL https://github.com/KimseungMoo/TokenTrot/archive/refs/heads/main.tar.gz | tar -xz
cd TokenTrot-main
bash build.sh
open TokenTrot.app
```

`git clone`을 사용하는 경우:

```bash
git clone https://github.com/KimseungMoo/TokenTrot.git
cd TokenTrot
bash build.sh
open TokenTrot.app
```

`build.sh` 동작 내용:
- `AppIcon.icns`를 `TokenTrot.app/Contents/Resources/`에 복사하고 `TokenTrot.app/Contents/Info.plist` 생성 (`CFBundleIdentifier`: `local.sunmoo.TokenTrot`, `CFBundleIconFile`: `AppIcon.icns`, `LSUIElement`: `true`로 Dock 아이콘 없이 실행)
- `Meter.swift`, `Settings.swift`, `History.swift`, `Insights.swift`, `Advisor.swift`, `Alerts.swift`를 `swiftc -O`로 컴파일
- `codesign --force -s -`로 `TokenTrot.app` 로컬 서명
- `TokenTrot.app/Contents/MacOS/TokenTrot --check` 실행 후 `[agy CLI 직접 실행, Antigravity, Codex, Orca agy]` 순서로 오늘 집계 배열 출력

추가 실행 옵션:
- `TokenTrot.app/Contents/MacOS/TokenTrot --check`: 4개 집계 대상의 오늘 토큰 수를 출력하고 종료합니다.
- `TokenTrot.app/Contents/MacOS/TokenTrot --history`: 앱을 실행하면서 사용 이력 및 AI 분석 창을 바로 엽니다.
- `TokenTrot.app/Contents/MacOS/TokenTrot --settings`: 앱을 실행하면서 설정 창을 바로 엽니다.

> 최초 실행 시(`--settings`를 지정하지 않은 경우) 사용 이력 및 AI 연결 설정 화면이 한 번 열립니다. AI를 연결하지 않고 `연결 건너뛰기`를 선택해도 로컬 이력을 볼 수 있습니다.

#### Homebrew로 설치 (`v0.1.0`, 메뉴 막대 미터·설정 전용)

소스 빌드 없이 사전 빌드된 유니버설 `v0.1.0` 앱을 설치합니다(사용 이력·자동 알림·AI 분석 기능 미포함). `brew trust KimseungMoo/tap`은 이 탭에 대해 처음 한 번만 설정하면 됩니다.

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

> 안내: 사전 빌드 앱은 임시(ad-hoc) 서명되어 있으며 Apple 공증(notarization)을 받지 않았습니다. 최초 실행 시 macOS Gatekeeper 경고가 뜨면 **시스템 설정 > 개인정보 보호 및 보안**에서 실행을 허용한 뒤 다시 열어 주세요.

### 메뉴 및 설정 사용법

메뉴 막대의 말 아이콘을 클릭하면 다음 항목이 표시됩니다.
- 선택한 기준의 오늘 총량 (`오늘 출력/입력/전체 · N 토큰`)
- 대상별 오늘 사용량 (`Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex`, 비활성 시 `끔`)
- 최근 평균 속도 (`최근 N초 평균 · X.X 토큰/초`) 및 집계 기준 안내 (`로컬 기록 기준`)
- `사용 이력 및 AI 분석…` (`⌘H`): 사용 이력 및 AI 분석 창 열기 (소스 빌드 전용)
- `설정…` (`⌘,`): `TokenTrot 설정` 창 열기
- `TokenTrot 종료` (`⌘Q`): 앱 종료

메뉴 막대 아이콘에 마우스를 올리면 오늘 총량과 최근 평균이 툴팁으로 표시됩니다.

`설정…` 창에서 조절할 수 있는 항목:
- **집계 대상**: `Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex` 개별 켜기/끄기 (기본값 모두 켜짐)
- **토큰 기준**:
  - `출력` (기본값): 추론 토큰 포함 출력량
  - `입력`: 캐시 읽기 포함 입력량
  - `전체`: 입력 + 출력 합계
- **갱신 주기**: `1초`, `2초` (기본값), `5초`
- **평균 구간**: `10초` (기본값), `30초`, `60초`
- **메뉴 막대 표시 형식**: `자동 전환` (활성 시 초당 토큰, 유휴 시 오늘 누계 표시, 기본값), `오늘 누계`, `초당 토큰`, `누계와 속도`, `말만 표시`
- **말 애니메이션**: `끄기`, `느리게` (0.5배), `보통` (1배, 기본값), `빠르게` (2배)
- **로그인 시 TokenTrot 실행**: `SMAppService.mainApp`으로 로그인 자동 실행 등록/해제

설정은 로컬 `UserDefaults` (`local.sunmoo.TokenTrot`)에 저장됩니다.

### 사용 이력 및 AI 분석 (소스 빌드 전용)

메뉴 막대의 `사용 이력 및 AI 분석…` (`⌘H`) 또는 `--history` 옵션으로 창을 열면 기간(`오늘`, `7일`, `30일`, `전체`), 정렬 지표(`새 입력` 기본값, `전체`, `출력`), 일별 막대 차트, 묶음 기준(`작업`, `프로젝트`, `모델`, `유형 추정`, `세션`, `서비스`), 검색으로 과거 사용량을 확인할 수 있습니다. `작업` 보기에서 각 행의 `상세` 버튼을 누르면 시각, 프로젝트, 해시된 세션 ID, 새 입력·캐시·출력 토큰 수, 도구 호출 내역을 보여주는 `작업 상세` 창이 열립니다.

- **로컬 저장 및 백그라운드 갱신**: 초기 설정을 마친 뒤 자동 알림이 켜져 있으면, 앱이 실행 중인 동안 15분마다 활성화한 서비스의 로그를 백그라운드에서 증분 파싱해 `~/Library/Application Support/TokenTrot/history.sqlite`(`0700` 권한 디렉터리)에 갱신합니다(이력 창을 열거나 `새로고침`을 눌러도 즉시 갱신). 알림 권한을 허용한 경우에만 자동 점검하며, 자동 점검용 캐시에는 수치와 시각, 서비스 번호, 파일 식별 해시만 남깁니다. 이력 창을 열거나 새로고침하면 시각, 서비스, 해시된 8자리 세션 ID, 프로젝트명, 모델, 입력·출력·캐시 토큰 수, 도구 이름·호출 횟수, 요청 첫 줄 발췌(최대 120자, 기본 정규식으로 일부 패턴을 `[비공개]`로 치환하나 민감 정보가 남을 수 있음)가 기록됩니다.
- **로그 범위 제한 및 추정치**: 현재 디스크에 남아 있는 활성화 대상의 로컬 로그만 집계합니다. 이미 삭제·회전되었거나 읽기에 실패한 파일은 포함되지 않습니다(실패 파일 수는 하단에 표시). 프로젝트명은 Codex `cwd` 기준으로만 추출되며(`agy` 계열은 `미분류`), 작업 유형과 반복 호출·비캐시 입력 신호는 정확한 판정이 아닌 검토 후보 추정치입니다.
- **삭제 및 재수집**: `이력 삭제`를 누르면 `history.sqlite` 내용을 `PRAGMA secure_delete=ON; DELETE FROM history; DROP TABLE IF EXISTS pulse; VACUUM`으로 비우고 메모리상의 AI 분석 결과와 자동 알림 일정·표시된 알림도 초기화합니다. 원본 로그는 건드리지 않으며, 다음 자동 점검(켜진 경우)이나 `새로고침`, 이력 창을 다시 열 때 디스크에 남아 있는 원본 로그를 다시 읽습니다.
- **자동 로컬 사용량 알림 (`자동 알림`)**:
  - 이력 창 상단의 `자동 알림` 버튼에서 설정합니다(초기 설정 완료 후 앱이 실행 중인 동안에만 동작).
  - **기본값 및 켜기/끄기**: `사용량 요약` 기본값은 `3시간마다`(`끔`, `1`·`3`·`6`·`12`·`24`시간 선택 가능, 직전 알림 이후 오늘 `새 입력 + 출력` 합계가 늘었을 때만 알림)이고, `사용량 급증 시 알림` 기본값은 켜짐입니다. `사용량 요약`을 `끔`으로 두고 급증 알림까지 끄면 자동 알림과 15분 주기 백그라운드 이력 갱신이 모두 멈춥니다.
  - **급증 기준 및 시각 귀속 추정**: 최근 7일 중 같은 시각까지 기록이 있는 3일 이상의 누계 중앙값과 오늘 누계를 비교합니다. 중앙값의 **2배 이상**이면서 **새 입력 5만 토큰** 또는 **출력 5천 토큰** 이상 더 많을 때 하루 한 번 알립니다. 이력 기록이 작업 시각 기준으로 묶이므로 시각별 누계와 비교는 작업 시각 기준 추정치입니다.
  - **알림 권한 및 개인정보**: 자동 알림이 켜지면 macOS 알림 권한을 요청하며, 거부된 경우 `알림 설정 열기` 버튼으로 시스템 설정의 알림 화면을 열 수 있습니다. 자동 알림은 로컬에서만 동작해 **AI 호출이 없고**, 본문에는 **숫자와 배율만 표시**하며 작업 내용·프롬프트·프로젝트명은 넣지 않습니다. 알림을 클릭하면 이력 창이 열리며 `지금 점검`으로 즉시 확인할 수 있습니다. 백그라운드 점검 중 일부 로그를 읽지 못하면 요약에 누락을 표시하고 급증 판단은 보류합니다.
- **선택적 AI 연결**: AI를 연결하지 않아도(`연결 안 함` / `연결 건너뛰기`) 이력 조회가 가능합니다. 지원하는 연결 방식은 다음과 같습니다.
  - 로컬 CLI 로그인 사용: `Codex CLI` (`codex`), `Claude Code` (`claude`), `Antigravity CLI` (`agy`)
  - macOS 키체인 API 키 사용: `OpenAI API 키 · Codex CLI`는 로컬 `codex` CLI가 필요하며, 키를 macOS 키체인(`local.sunmoo.TokenTrot` / `openai`)에 보관합니다. API 사용료가 발생하며 `저장한 키 삭제`로 언제든 지울 수 있습니다.
  - CLI 실행 파일은 `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, `/bin`에서 찾으며, 모델 이름을 비우면 각 CLI 기본값을 사용합니다.
- **수동 편집 미리보기, 결과 표시 및 알림**:
  - AI 분석은 자동으로 실행되지 않습니다. `상위 작업 N건 분석`(이전 분석 요청 제외 최대 10건) 또는 항목별 `분석`을 누르면 편집 가능한 미리보기(`TextEditor`)가 열리며, 민감한 내용을 직접 지운 뒤 `분석 요청 보내기`를 눌러야 전송됩니다.
  - 요청을 보내면 편집한 텍스트가 선택한 로컬 CLI를 통해 외부 서비스로 전송되며, 해당 서비스의 사용량 또는 API 요금이 차감됩니다.
  - 분석이 끝나면 핵심 요약과 권장 행동 한 줄이 상단 카드에 표시되며 `상세 보기`에서 근거, 한계, CLI 보고 사용량을 확인할 수 있습니다. 진행 중인 분석은 창을 닫아도 계속되며, 결과는 디스크에 저장하지 않고 앱을 종료하거나 `결과 닫기`로 닫을 때까지만 메모리에 유지됩니다.
  - 전송 전 `완료 알림에 권장 행동 한 줄 표시`를 선택하면 수동 AI 분석 완료 시 macOS 한 줄 알림을 받을 수 있습니다. 이 알림은 자동 로컬 사용량 알림과 별개이며, 수동 분석을 보낸 경우에만 동작하고 작업 내용이 포함될 수 있으며 앱을 다시 시작하면 꺼집니다.
  - 호출 시 `0700` 임시 디렉터리, 제한된 환경 변수, 읽기 전용·도구 비활성화·임시 세션 플래그(지원 범위 내), 120초 제한 시간을 적용하지만, Antigravity 계획 모드에서는 도구로 추가 파일을 읽을 수 있으며 CLI 버전이나 설정에 따라 자체 지침이 추가되거나 대화 기록이 저장될 수 있습니다.

### 로그인 자동 실행

- `설정…` 창 하단의 `로그인 시 TokenTrot 실행` 토글로 켜거나 끌 수 있습니다.
- macOS에서 사용자 승인이 필요한 상태라면 설정 창에 `시스템 설정에서 로그인 항목 허용` 버튼이 표시되며, 클릭 시 시스템 설정의 로그인 항목 화면으로 이동합니다.
- `SMAppService`는 현재 `TokenTrot.app` 번들 경로를 기준으로 등록되므로, 앱을 이동하거나 삭제하기 전에 로그인 자동 실행을 먼저 끄는 것이 안전합니다.

### 종료 및 제거

- **종료**: 메뉴 막대에서 `TokenTrot 종료` (`⌘Q`)를 선택하거나 터미널에서 아래 명령을 실행합니다.
  ```bash
  pkill -x TokenTrot
  ```
- **제거**:
  1. 로그인 자동 실행을 켰다면 `설정…`에서 먼저 끕니다.
  2. TokenTrot을 종료합니다.
  3. Homebrew로 설치한 경우 아래 명령을 실행합니다.
     ```bash
     brew uninstall --cask KimseungMoo/tap/token-trot
     ```
     소스에서 빌드한 경우 `TokenTrot.app` 또는 압축을 푼 `TokenTrot-main`(클론한 경우 `TokenTrot`) 폴더를 삭제합니다.
  4. 저장된 설정, 로컬 이력 캐시, 키체인 API 키까지 지우려면:
     - OpenAI API 키를 저장했다면 종료 전에 AI 연결 화면에서 `저장한 키 삭제`를 누릅니다.
     - 설정과 이력 캐시를 삭제합니다.
       ```bash
       defaults delete local.sunmoo.TokenTrot
       rm -rf "$HOME/Library/Application Support/TokenTrot"
       ```

### 개인정보 및 집계 제한

- **원본 로그 읽기 전용**: 기존 세션 파일은 수정하지 않습니다. SQLite DB는 읽기 전용으로 열고, Codex `.jsonl` 로그는 로컬에서 순차 읽기만 수행합니다.
- **로컬 저장 및 네트워크 동작**:
  - **메뉴 막대 미터**는 네트워크 통신을 하지 않으며 대화 본문을 저장하지 않습니다.
  - **사용 이력 및 자동 알림**(소스 빌드)은 네트워크 통신이나 AI 호출 없이 로컬에서만 동작합니다. 자동 알림이 켜진 상태로 앱이 실행되는 동안 15분마다 `~/Library/Application Support/TokenTrot/history.sqlite`를 갱신하며(자동 점검에는 요청 발췌나 도구 이름을 저장하지 않음), 자동 알림 배너에는 숫자 요약과 배율만 표시하고 작업 문구는 넣지 않습니다.
  - **AI 분석**(소스 빌드)은 자동으로 실행되지 않으며, 연결을 설정하고 편집 미리보기를 검토한 뒤 `분석 요청 보내기`를 눌렀을 때만 선택한 로컬 CLI를 통해 외부로 데이터를 전송합니다. 분석 결과는 앱 종료 또는 닫기 전까지만 메모리에 보관하며, 선택적 수동 완료 알림은 자동 사용량 알림과 별개로 동작하고 작업 내용이 보일 수 있으며 앱 재시작 시 꺼집니다. 선택적 OpenAI API 키는 `UserDefaults`나 SQLite가 아닌 macOS 키체인에 저장됩니다.
- **읽는 로컬 경로**:
  - `~/.gemini/antigravity-cli/conversations/*.db` (`agy CLI · 직접 실행`)
  - `~/.gemini/antigravity/conversations/*.db` (`Antigravity`)
  - `~/.codex/sessions/**/*.jsonl` (`Codex`)
  - `~/Library/Application Support/orca/agy-sessions/*/conversations/*.db` (`Orca · agy`)
- **날짜 기준 및 중복 제외**: 로컬 시간대의 자정(`Calendar.current.startOfDay`) 이후 수정된 파일(SQLite `-wal` 포함)만 스캔합니다. SQLite 기반 대상 간에 파일명이 같은 DB는 스캔 순서(`agy CLI`, `Antigravity`, `Orca · agy`)대로 한 번만 집계합니다.
- **집계 제한 사항**:
  - 각 도구의 로컬 DB/WAL 반영 시점이나 `.jsonl` 기록 지연에 따라 실시간 수치와 초당 속도가 늦게 반영되거나 한꺼번에 올라갈 수 있습니다.
  - 상위 도구의 DB 스키마, protobuf 필드 번호, Codex `token_count` JSON 형식이 바뀌면 일부 집계가 누락될 수 있습니다.
