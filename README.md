<div align="center">

<img src="docs/images/app-icon.png" alt="TokenTrot App Icon" width="96" />

# TokenTrot

**A lightweight native macOS menu bar app that tracks your AI token usage and live tokens-per-second alongside a running horse — with local history, spike alerts, and on-device diagnostics.**

[![macOS](https://img.shields.io/badge/macOS%2013%2B-Homebrew-16263E?style=flat-square)](https://github.com/KimseungMoo/homebrew-tap)
[![Native Swift](https://img.shields.io/badge/Swift%20%2B%20SwiftUI-Zero%20Dependencies-F05138?style=flat-square)](#option-2-one-line-source-build-no-git-required)
[![Local First](https://img.shields.io/badge/Privacy-Local%20Logs%20Only-2E6B52?style=flat-square)](#privacy--security)
[![Korean](https://img.shields.io/badge/Language-English%20%7C%20한국어-4B5563?style=flat-square)](#한국어-요약)

<br />

![TokenTrot Usage History and AI Analysis](docs/images/history-en.png)

</div>

---

## Why TokenTrot?

When running multiple AI coding tools at once, it is easy to lose track of how many tokens you burned today or which tasks caused uncached input spikes. **TokenTrot** is built natively with macOS frameworks (`SwiftUI`, `Charts`, `Cocoa`, `SQLite3`, `UserNotifications`, `ServiceManagement`) and **zero third-party dependencies**.

- **Glanceable Menu Bar Meter**: Displays live output speed (`t/s`) and today's total next to an animated running horse. Auto-switches between live speed while active and today's total when idle.
- **Local SQLite History & Daily Charts**: Inspect usage across Today, 7 Days, 30 Days, or All Time by **Uncached Input**, **Total**, or **Output**, with cache hit rate, grouping (Task, Project, Model, Category, Session, Service), and search.
- **Free On-Device Diagnostics & Spike Alerts**: Runs locally with zero AI calls or cost to flag low cache rates, long session accumulation, top-task concentration, and repeated tool loops — plus automatic digest and spike notifications.
- **Opt-In AI Deep Analysis**: Optionally connect an existing local CLI (`Codex`, `Claude Code`, `Antigravity`) or an OpenAI API key stored in macOS Keychain, always with an editable preview before anything is sent.

> Note: In-app menu and UI labels are currently in Korean (English screenshots below are localized previews; Korean UI screenshots are included in the [Korean section](#한국어-요약)).

---

## Screenshots

<table>
  <tr>
    <td width="60%" valign="top">
      <strong>Usage History, Daily Chart &amp; Local Diagnostics (<code>⌘H</code>)</strong><br />
      <sub>Uncached input / total / output metrics, cache hit rate, task details, on-device diagnostics, and opt-in AI analysis</sub>
      <br /><br />
      <img src="docs/images/history-en.png" alt="TokenTrot usage history and AI analysis window (English preview)" />
    </td>
    <td width="40%" valign="top">
      <strong>Menu Bar &amp; Source Settings (<code>⌘,</code>)</strong><br />
      <sub>Per-source toggles, token metric, refresh interval, menu bar format, horse speed, and launch at login</sub>
      <br /><br />
      <img src="docs/images/settings-en.png" alt="TokenTrot settings window (English preview)" />
    </td>
  </tr>
</table>

### Supported Sources & Options

| Category | Details |
| --- | --- |
| **Tracked Sources (4)** | `Orca · agy`, `agy CLI`, `Antigravity`, `Codex` (individually toggleable) |
| **Token Metrics** | `Output` *(default, includes reasoning)* · `Input` *(includes cache reads)* · `Total` *(input + output)* |
| **Menu Bar Formats** | `Auto-switch` *(default)* · `Today's Total` · `Tokens/sec` · `Total + Rate` · `Horse Only` |
| **Automatic Local Alerts** | Usage digest (`Off` / `1·3·6·12·24h`, default `3h`) · Usage spike detection *(on by default)* |
| **Analysis Providers (Opt-In)** | `Local On-Device (Free)` · `Codex CLI` · `Claude Code` · `Antigravity CLI` · `OpenAI API Key` |

---

## Quick Install (macOS 13+)

### Option 1: Install via Homebrew in 30 Seconds *(Recommended)*

Installs the prebuilt universal (`Apple Silicon` + `Intel`) app with no build tools required. `brew trust KimseungMoo/tap` is a one-time setup for this tap.

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

> [!NOTE]
> The prebuilt app is ad-hoc signed and not notarized. If macOS Gatekeeper blocks the first launch, click **Open Anyway** in **System Settings > Privacy & Security** and open it again.

- Upgrade: `brew upgrade --cask KimseungMoo/tap/token-trot`
- Uninstall:
  ```bash
  brew uninstall --cask KimseungMoo/tap/token-trot
  ```

### Option 2: One-Line Source Build *(No Git Required)*

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
curl -fL https://github.com/KimseungMoo/TokenTrot/archive/refs/heads/main.tar.gz | tar -xz \
  && cd TokenTrot-main \
  && bash build.sh \
  && open TokenTrot.app
```

### Option 3: Build from Git Clone

```bash
git clone https://github.com/KimseungMoo/TokenTrot.git
cd TokenTrot
bash build.sh
open TokenTrot.app
```

#### Optional CLI Flags

- `TokenTrot.app/Contents/MacOS/TokenTrot --check`: Print today's counts for the four sources and exit.
- `TokenTrot.app/Contents/MacOS/TokenTrot --history`: Launch and open the Usage History & AI Analysis window immediately.
- `TokenTrot.app/Contents/MacOS/TokenTrot --settings`: Launch and open the Settings window immediately.

---

## Usage History, Automatic Alerts & Opt-In AI Analysis

Click the horse icon in the menu bar and choose **`사용 이력 및 AI 분석…` (`⌘H`)** to open the dashboard.

- **Incremental Local Storage**: Reads local logs for enabled sources only and caches them in `~/Library/Application Support/TokenTrot/history.sqlite` (`0700`). Deleting history wipes only TokenTrot's database and alert schedule without touching original source logs.
- **Automatic Local Alerts**:
  - **Usage Digest**: Defaults to every 3 hours and notifies only when today's `uncached input + output` increased since the last alert.
  - **Spike Detection**: Compares today's cumulative usage up to the current time of day against the prior 7 days (requires at least 3 days of history) and sends at most one alert per day when usage reaches **2x** the median and exceeds it by **50,000** uncached input or **5,000** output tokens.
  - Notifications show numeric counts and ratios only (no prompts or project names). Turning both alerts off also stops the 15-minute background check.
- **Opt-In External AI Analysis**:
  - External AI analysis never runs automatically. Clicking analyze opens an editable preview so you can inspect and redact text before sending.
  - Local CLIs run in an isolated `0700` temp directory with a 120-second timeout. OpenAI API keys are stored in macOS Keychain (`dev.sunmoo.TokenTrot`) and can be deleted anytime from settings.

---

## Launch at Login & Full Cleanup

- **Launch at Login**: Toggle `로그인 시 TokenTrot 실행` in Settings (`⌘,`) to register via `SMAppService`. Turn it off before moving or deleting `TokenTrot.app`.
- **Remove Preferences & Local History DB**:
  ```bash
  defaults delete dev.sunmoo.TokenTrot
  rm -rf ~/Library/Application\ Support/TokenTrot
  ```

---

## Privacy & Security

- **Read-Only Local Logs**: TokenTrot only reads `~/.codex/sessions` and local Antigravity/Orca session logs; it never modifies or deletes upstream logs.
- **Offline by Default**: Menu bar metering, SQLite history, automatic alerts, and on-device diagnostics make zero network requests.
- **Explicit Consent for AI Calls**: Edited summary text is sent to an external CLI or API only when you explicitly confirm and submit an analysis request.

---

## 한국어 요약

<details>
<summary>한국어 소개 및 빠른 설치 보기</summary>

**TokenTrot**은 macOS 상단 메뉴 막대에서 오늘의 AI 토큰 사용량과 실시간 속도(`t/s`)를 달리는 말 애니메이션과 함께 보여 주고, 로컬 SQLite 사용 이력·일별 차트·무료 온디바이스 진단·급증 알림·선택적 AI 분석까지 제공하는 초경량 네이티브 앱입니다(외부 패키지 0개, macOS 13 이상 지원).

### Homebrew 30초 설치 (유니버설 바이너리)

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

처음 실행 시 macOS Gatekeeper 경고가 뜨면 **시스템 설정 > 개인정보 보호 및 보안**에서 `확인 없이 열기`를 누른 뒤 다시 실행하세요.

- **집계 대상**: `Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex`
- **프라이버시**: 메뉴 막대 미터, 로컬 이력(`~/Library/Application Support/TokenTrot/history.sqlite`), 자동 알림, 온디바이스 진단은 외부 네트워크 호출 없이 이 Mac 안에서만 동작합니다. 외부 AI 분석은 사용자가 편집 가능한 미리보기를 확인하고 직접 전송할 때만 실행됩니다.

### 한국어 UI 화면 미리보기

<table>
  <tr>
    <td width="60%" valign="top"><img src="docs/images/history.png" alt="TokenTrot 사용 이력 및 자동 진단 화면 (한국어)" /></td>
    <td width="40%" valign="top"><img src="docs/images/settings.png" alt="TokenTrot 설정 화면 (한국어)" /></td>
  </tr>
</table>

</details>
