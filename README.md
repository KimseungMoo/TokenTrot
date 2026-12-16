# TokenTrot

[English](#tokentrot) | [한국어 가이드](#한국어-가이드)

A lightweight macOS menu bar app that displays today's AI token usage and recent tokens-per-second rate alongside an animated running horse icon. Built natively with Swift, SwiftUI, Cocoa, SQLite3, and ServiceManagement with no external packages.

> Note: The in-app menu and settings labels are currently in Korean.

## Requirements

- macOS (macOS 13 or later for `SMAppService` login items and grouped SwiftUI settings)
- Homebrew (for installing the prebuilt universal app without needing a source build)
- Xcode Command Line Tools (`swiftc`, `codesign`): required to build from source (`xcode-select --install`)

## Install and Run

### Homebrew (Recommended)

Installs the prebuilt universal app without needing a source build. Running `brew trust KimseungMoo/tap` is a one-time setup for this tap:

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

> Note: The prebuilt app is ad-hoc signed and not notarized. On first launch, macOS Gatekeeper may block it; if so, allow it in **System Settings > Privacy & Security** and open it again.

### Build from Source (Alternative)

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
- Generates `TokenTrot.app/Contents/Info.plist` (`CFBundleIdentifier`: `local.sunmoo.TokenTrot`, `LSUIElement`: `true` so it runs without a Dock icon)
- Compiles `Meter.swift` and `Settings.swift` with `swiftc -O`
- Ad-hoc signs `TokenTrot.app` with `codesign --force -s -`
- Runs `TokenTrot.app/Contents/MacOS/TokenTrot --check` to print today's token counts in order: `[agy CLI, Antigravity, Codex, Orca agy]`

Optional CLI flags:
- `TokenTrot.app/Contents/MacOS/TokenTrot --check`: Print today's counts for the four sources and exit.
- `TokenTrot.app/Contents/MacOS/TokenTrot --settings`: Launch the app and open the Settings window immediately.

## Menu and Settings

Click the horse icon in the menu bar to view:
- Today's total for the selected metric (`오늘 출력/입력/전체 · N 토큰`)
- Per-source breakdown (`Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex`, or `끔` when disabled)
- Recent rolling average (`최근 N초 평균 · X.X 토큰/초`) and metric note (`로컬 기록 기준`)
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
  4. Optionally remove saved preferences:
     ```bash
     defaults delete local.sunmoo.TokenTrot
     ```

## Privacy and Aggregation Limitations

- **Local and read-only**: TokenTrot makes no network requests and never modifies session files. SQLite databases are opened read-only, and Codex `.jsonl` logs are read sequentially from local disk. The app extracts token counters and timestamps from those local records; it does not store conversation contents.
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

오늘 AI 토큰 사용량과 최근 초당 토큰 속도를 달리는 말 아이콘과 함께 macOS 메뉴 막대에 표시하는 초경량 네이티브 앱입니다. 외부 패키지 없이 Swift, SwiftUI, Cocoa, SQLite3, ServiceManagement 프레임워크만으로 빌드됩니다.

### 요구 사항

- macOS (로그인 항목 `SMAppService` 및 그룹형 설정 화면 사용을 위해 macOS 13 이상 권장)
- Homebrew (소스 빌드 없이 사전 빌드된 유니버설 앱 설치용)
- Xcode Command Line Tools (`swiftc`, `codesign`): 소스에서 직접 빌드할 때 필요 (`xcode-select --install`)

### 설치 및 실행

#### Homebrew로 설치 (권장)

소스 빌드 없이 사전 빌드된 유니버설 앱을 설치합니다. `brew trust KimseungMoo/tap`은 이 탭에 대해 처음 한 번만 설정하면 됩니다.

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

> 안내: 사전 빌드 앱은 임시(ad-hoc) 서명되어 있으며 Apple 공증(notarization)을 받지 않았습니다. 최초 실행 시 macOS Gatekeeper 경고가 뜨면 **시스템 설정 > 개인정보 보호 및 보안**에서 실행을 허용한 뒤 다시 열어 주세요.

#### 소스에서 빌드 (대안)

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
- `TokenTrot.app/Contents/Info.plist` 생성 (`CFBundleIdentifier`: `local.sunmoo.TokenTrot`, `LSUIElement`: `true`로 Dock 아이콘 없이 실행)
- `Meter.swift`, `Settings.swift`를 `swiftc -O`로 컴파일
- `codesign --force -s -`로 `TokenTrot.app` 로컬 서명
- `TokenTrot.app/Contents/MacOS/TokenTrot --check` 실행 후 `[agy CLI 직접 실행, Antigravity, Codex, Orca agy]` 순서로 오늘 집계 배열 출력

추가 실행 옵션:
- `TokenTrot.app/Contents/MacOS/TokenTrot --check`: 4개 집계 대상의 오늘 토큰 수를 출력하고 종료합니다.
- `TokenTrot.app/Contents/MacOS/TokenTrot --settings`: 앱을 실행하면서 설정 창을 바로 엽니다.

### 메뉴 및 설정 사용법

메뉴 막대의 말 아이콘을 클릭하면 다음 항목이 표시됩니다.
- 선택한 기준의 오늘 총량 (`오늘 출력/입력/전체 · N 토큰`)
- 대상별 오늘 사용량 (`Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex`, 비활성 시 `끔`)
- 최근 평균 속도 (`최근 N초 평균 · X.X 토큰/초`) 및 집계 기준 안내 (`로컬 기록 기준`)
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
  4. 저장된 설정까지 지우려면 아래 명령을 실행합니다.
     ```bash
     defaults delete local.sunmoo.TokenTrot
     ```

### 개인정보 및 집계 제한

- **로컬 읽기 전용**: 네트워크 통신을 하지 않으며 기존 세션 파일을 수정하지 않습니다. SQLite DB는 읽기 전용으로 열고, Codex `.jsonl` 로그는 로컬에서 순차 읽기만 수행합니다. 로컬 기록에서 토큰 수치와 타임스탬프를 추출하며 대화 본문을 별도로 저장하지 않습니다.
- **읽는 로컬 경로**:
  - `~/.gemini/antigravity-cli/conversations/*.db` (`agy CLI · 직접 실행`)
  - `~/.gemini/antigravity/conversations/*.db` (`Antigravity`)
  - `~/.codex/sessions/**/*.jsonl` (`Codex`)
  - `~/Library/Application Support/orca/agy-sessions/*/conversations/*.db` (`Orca · agy`)
- **날짜 기준 및 중복 제외**: 로컬 시간대의 자정(`Calendar.current.startOfDay`) 이후 수정된 파일(SQLite `-wal` 포함)만 스캔합니다. SQLite 기반 대상 간에 파일명이 같은 DB는 스캔 순서(`agy CLI`, `Antigravity`, `Orca · agy`)대로 한 번만 집계합니다.
- **집계 제한 사항**:
  - 각 도구의 로컬 DB/WAL 반영 시점이나 `.jsonl` 기록 지연에 따라 실시간 수치와 초당 속도가 늦게 반영되거나 한꺼번에 올라갈 수 있습니다.
  - 상위 도구의 DB 스키마, protobuf 필드 번호, Codex `token_count` JSON 형식이 바뀌면 일부 집계가 누락될 수 있습니다.
