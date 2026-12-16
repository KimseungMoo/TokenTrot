<div align="center">

<img src="docs/images/app-icon.png" alt="TokenTrot 앱 아이콘" width="96" />

# TokenTrot

**macOS 메뉴 막대에서 AI 토큰 사용량과 실시간 속도를 달리는 말과 함께 확인하고, 로컬 이력·급증 알림·절감 진단까지 한 번에 보는 초경량 네이티브 앱**

[![macOS](https://img.shields.io/badge/macOS%2013%2B-Homebrew%20지원-16263E?style=flat-square)](https://github.com/KimseungMoo/homebrew-tap)
[![Native Swift](https://img.shields.io/badge/Swift%20%2B%20SwiftUI-외부%20패키지%200개-F05138?style=flat-square)](#방법-2-스크립트-한-줄-소스-빌드-git-없이)
[![Local First](https://img.shields.io/badge/Privacy-로컬%20로그%20전용-2E6B52?style=flat-square)](#보안-및-프라이버시)
[![English](https://img.shields.io/badge/Language-한국어%20%7C%20English-4B5563?style=flat-square)](#english-summary)

<br />

![TokenTrot 사용 이력 및 로컬 자동 진단 화면](docs/images/history.png)

</div>

---

## 왜 TokenTrot인가요?

AI 코딩 도구를 여러 개 띄워 작업하다 보면 오늘 토큰을 얼마나 썼는지, 어떤 작업에서 새 입력(비캐시)이 몰렸는지 놓치기 쉽습니다. **TokenTrot**은 외부 패키지 없이 macOS 기본 프레임워크(`SwiftUI`, `Charts`, `Cocoa`, `SQLite3`, `UserNotifications`, `ServiceManagement`)만으로 만든 **초경량 메뉴 막대 앱**입니다.

- **메뉴 막대에서 한눈에 확인**: 실시간 출력 속도(`t/s`)와 오늘 누계 토큰을 달리는 말 애니메이션과 함께 보여 줍니다. 활성 상태에서는 속도, 대기 중에는 오늘 누계로 자동 전환됩니다.
- **로컬 SQLite 사용 이력과 일별 차트**: 오늘·7일·30일·전체 기간별로 **새 입력(비캐시)**, 전체, 출력 토큰과 캐시 적중률을 집계하고 작업·프로젝트·모델·유형·세션·서비스별로 묶어 검색할 수 있습니다.
- **무료 로컬 자동 진단과 급증 알림**: 외부 AI 호출이나 비용 없이 이 Mac 안에서 캐시율·세션 누적·상위 편중·도구 반복 패턴을 진단하고, 평소보다 토큰 사용이 급증하면 알림으로 알려 줍니다.
- **선택적 AI 심층 분석**: 원할 때만 로컬 구독 CLI(`Codex`, `Claude Code`, `Antigravity`)나 OpenAI API 키를 연결해, 전송 전 편집 가능한 미리보기를 확인한 뒤 분석을 요청할 수 있습니다.

---

## 화면 미리보기

<table>
  <tr>
    <td width="60%" valign="top">
      <strong>사용 이력 · 일별 차트 · 로컬 자동 진단 (<code>⌘H</code>)</strong><br />
      <sub>기간별 새 입력/전체/출력 집계, 캐시율, 작업 상세 조회, 로컬 무료 진단 및 선택적 AI 분석</sub>
      <br /><br />
      <img src="docs/images/history.png" alt="TokenTrot 사용 이력 및 AI 분석 화면" />
    </td>
    <td width="40%" valign="top">
      <strong>메뉴 막대 및 집계 설정 (<code>⌘,</code>)</strong><br />
      <sub>소스별 집계 켜기/끄기, 토큰 기준, 갱신 주기, 표시 형식, 말 속도, 로그인 시 자동 실행</sub>
      <br /><br />
      <img src="docs/images/settings.png" alt="TokenTrot 설정 화면" />
    </td>
  </tr>
</table>

### 지원 도구 및 주요 옵션

| 항목 | 지원 내용 |
| --- | --- |
| **집계 대상 (4종)** | `Orca · agy`, `agy CLI · 직접 실행`, `Antigravity`, `Codex` (개별 켜기/끄기) |
| **토큰 기준** | `출력` *(기본, 추론 포함)* · `입력` *(캐시 읽기 포함)* · `전체` *(입력 + 출력)* |
| **메뉴 막대 표시 형식** | `자동 전환` *(기본)* · `오늘 누계` · `초당 토큰` · `누계와 속도` · `말만 표시` |
| **자동 로컬 알림** | 사용량 요약 (`끄기` / `1·3·6·12·24시간`, 기본 `3시간`) · 사용량 급증 감지 *(기본 켜짐)* |
| **분석 방식 (선택)** | `로컬 자동 진단 (무료)` · `Codex CLI` · `Claude Code` · `Antigravity CLI` · `OpenAI API 키` |

---

## 가장 쉬운 설치 방법 (macOS 13+)

### 방법 1: Homebrew로 30초 설치 *(추천)*

빌드 도구 없이 유니버설(`Apple Silicon` + `Intel`) 앱을 바로 설치합니다. `brew trust KimseungMoo/tap`은 최초 1회만 실행하면 됩니다.

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

> [!NOTE]
> 사전 빌드 앱은 ad-hoc 서명(미공증) 상태입니다. 처음 실행할 때 macOS Gatekeeper가 차단하면 **시스템 설정 > 개인정보 보호 및 보안** 하단에서 `확인 없이 열기`를 누른 뒤 다시 실행하세요.

- 업데이트: `brew upgrade --cask KimseungMoo/tap/token-trot`
- 제거:
  ```bash
  brew uninstall --cask KimseungMoo/tap/token-trot
  ```

### 방법 2: 스크립트 한 줄 소스 빌드 *(Git 없이)*

Xcode Command Line Tools(`xcode-select --install`)가 설치된 환경에서 최신 소스를 바로 빌드해 실행합니다.

```bash
curl -fL https://github.com/KimseungMoo/TokenTrot/archive/refs/heads/main.tar.gz | tar -xz \
  && cd TokenTrot-main \
  && bash build.sh \
  && open TokenTrot.app
```

### 방법 3: Git 클론 후 빌드

```bash
git clone https://github.com/KimseungMoo/TokenTrot.git
cd TokenTrot
bash build.sh
open TokenTrot.app
```

#### 선택 CLI 옵션

- `TokenTrot.app/Contents/MacOS/TokenTrot --check`: 오늘 집계된 4개 소스별 토큰 수를 출력하고 종료
- `TokenTrot.app/Contents/MacOS/TokenTrot --history`: 실행과 동시에 사용 이력 및 AI 분석 창 열기
- `TokenTrot.app/Contents/MacOS/TokenTrot --settings`: 실행과 동시에 설정 창 열기

---

## 사용 이력 · 자동 알림 · 선택적 AI 분석

메뉴 막대 아이콘을 클릭해 **`사용 이력 및 AI 분석…` (`⌘H`)**을 열면 상세 대시보드를 볼 수 있습니다.

- **로컬 저장 및 증분 갱신**: 활성 소스의 로컬 로그만 읽어 `~/Library/Application Support/TokenTrot/history.sqlite`(권한 `0700`)에 증분 저장합니다. `이력 삭제`를 누르면 원본 로그를 건드리지 않고 앱 내부 DB와 알림 스케줄만 초기화합니다.
- **자동 로컬 알림 (`자동 알림`)**:
  - **사용량 요약**: 기본 3시간마다 오늘의 `새 입력 + 출력`이 이전 알림보다 증가했을 때만 요약 알림을 보냅니다.
  - **사용량 급증 감지**: 최근 7일 같은 시각까지의 중앙값 대비 **2배 이상**이면서 `새 입력 +50,000` 또는 `출력 +5,000`을 넘으면 하루 최대 1회 알립니다(최소 3일 이상 기록 필요).
  - 알림에는 수치와 비율만 표시되며 프롬프트나 프로젝트 이름은 포함되지 않습니다. 두 옵션을 모두 끄면 백그라운드 15분 주기 점검도 함께 중단됩니다.
- **선택적 외부 AI 분석**:
  - 외부 AI 호출은 사용자가 직접 `상위 작업 N건 분석` 또는 행의 `분석`을 눌렀을 때만 실행됩니다.
  - 전송 전 편집 가능한 미리보기 창에서 민감한 텍스트를 직접 지운 뒤 보낼 수 있으며, 로컬 CLI는 격리된 `0700` 임시 디렉터리와 120초 타임아웃으로 실행됩니다.
  - OpenAI API 키를 쓰면 macOS 키체인(`dev.sunmoo.TokenTrot`)에 보관되며 `저장한 키 삭제`로 언제든 지울 수 있습니다.

---

## 로그인 시 자동 실행 및 완전 제거

- **자동 실행**: `설정…` (`⌘,`) 하단의 `로그인 시 TokenTrot 실행`을 켜면 macOS `SMAppService`로 등록됩니다. 앱 위치를 옮기거나 삭제하기 전에 옵션을 먼저 끄세요.
- **설정 및 로컬 이력까지 완전히 삭제**:
  ```bash
  defaults delete dev.sunmoo.TokenTrot
  rm -rf ~/Library/Application\ Support/TokenTrot
  ```

---

## 보안 및 프라이버시

- **로컬 로그 읽기 전용**: `~/.codex/sessions`, Antigravity·Orca 로컬 세션 기록만 읽기 전용으로 집계하며 원본 로그를 수정하거나 삭제하지 않습니다.
- **기본 오프라인 동작**: 메뉴 막대 미터, 로컬 사용 이력, 자동 로컬 진단, 급증 알림은 외부 네트워크 요청을 보내지 않습니다.
- **명시적 전송 원칙**: 사용자가 직접 AI 분석 미리보기를 확인하고 전송을 누른 경우에만 선택한 로컬 CLI 또는 API로 편집된 요약 텍스트가 전달됩니다.

---

## English Summary

<details>
<summary>Click to view English overview &amp; quick install</summary>

**TokenTrot** is a lightweight native macOS menu bar app (`Swift`, `SwiftUI`, `Charts`, `SQLite3`, zero external dependencies) that shows today's AI token usage and live tokens-per-second alongside an animated running horse, plus local usage history, automatic spike/digest alerts, free on-device diagnostics, and optional AI-assisted analysis.

> Note: In-app UI labels are currently in Korean. Requires macOS 13 (Ventura) or later.

### Quick Install via Homebrew (Universal Binary)

```bash
brew tap KimseungMoo/tap
brew trust KimseungMoo/tap
brew install --cask KimseungMoo/tap/token-trot
open -a TokenTrot
```

If macOS Gatekeeper blocks the first launch (ad-hoc signed), allow it in **System Settings > Privacy & Security** and open it again.

### Build from Source

```bash
git clone https://github.com/KimseungMoo/TokenTrot.git
cd TokenTrot
bash build.sh
open TokenTrot.app
```

- **Tracked local sources**: `Orca · agy`, `agy CLI`, `Antigravity`, and `Codex`.
- **Privacy**: Menu bar metering, SQLite history (`~/Library/Application Support/TokenTrot/history.sqlite`), automatic alerts, and local diagnostics run 100% locally with no network calls. External AI analysis is strictly opt-in with an editable preview before sending.

</details>
