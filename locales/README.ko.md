> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | **[🇰🇷 한국어](README.ko.md)** | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="PKScope 로고" />

# PKScope

**오프라인 우선 포켓몬 도감, 생물 도감 & 샤이니 사냥 트래커** *(이전에는 PokéVault)*<br />
Flutter & Dart로 제작, **Android, Windows, Linux, Web** 지원 — 추가로 네이티브 **CLI** & **터미널 UI** 포함.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 라이브 웹 앱 체험하기</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ 최신 버전 다운로드</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 커뮤니티 토론</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="PKScope 기능 쇼케이스" />

</div>

## ⚡ 왜 PKScope인가?

| 기능 | PKScope | 일반 웹 추적기 |
| :--- | :---: | :---: |
| **100% 오프라인 우선 (SQLite)** | ✅ 인터넷 없이 어디서나 작동 | ❌ 브라우저/서버 필요 |
| **광고, 결제 장벽 또는 계정 필수 없음** | ✅ 오픈 소스 (GPL-3.0) | ⚠️ 종종 광고 지원 또는 접근 제한 |
| **실시간 OCR 및 에뮬레이터 Lua 추적** | ✅ 데스크톱, 모바일 카메라 및 Lua 스크립트 | ❌ 수동 클릭만 가능 |
| **30 슬롯 PC 박스 및 히스토리 타입** | ✅ 지역/폼/세대 정확 | ⚠️ 기본 체크리스트 |
| **샤이니 헌트, 확률 및 일치 볼** | ✅ 내장 카운터, 단계 및 가이드 | ⚠️ 별도 도구 필요 |
| **네이티브 CLI 및 터미널 UI** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ 사용 불가 |
| **13 UI + 9 종 언어** | ✅ 독립적인 언어 선택 | ⚠️ 보통 영어만 지원 |
| **선택적 클라우드 동기화** | ✅ 구글 드라이브 직접 패치 병합 | ⚠️ 공급업체 제한 서버 |

## 📥 다운로드 및 설치 (사용자용)

**[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)**에서 최신 미리 빌드된 바이너리를 받아보세요 — 컴파일이 필요 없습니다:

| 플랫폼 | 다운로드 | 비고 |
| :--- | :--- | :--- |
| **🌐 웹 앱** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | 브라우저에서 즉시 접근 가능, 설치 불필요 |
| **🤖 안드로이드** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | APK를 직접 안드로이드에 다운로드하고 설치 |
| **🪟 윈도우** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | `pkscope.exe`를 추출하고 실행 |
| **🐧 리눅스** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | AppImage 실행 권한 부여(`chmod +x`) 후 실행 |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | 독립형 윈도우 `.zip` 및 리눅스 `.tar.gz` 번들 |

## ✨ 특징

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 스크린샷

<!-- PKSCOPE:SCREENSHOTS:START -->

| 홈 & 중첩된 폴더 | PC 박스 보기 (30 슬롯) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| 포켓몬 세부 정보 & 대응 볼 | 빛나는 포켓몬 사냥 추적기 |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| 데스크톱 OCR 추적기 (Windows / Linux) | 모바일 카메라 OCR 스캐너 (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>뷰 더보기(박스 편집, 박스 관리, 목록 보기, Dex 생성, New Shiny Hunt, 멀티 헌트, 터미널 UI, 설정)</summary>

| 박스 편집 및 일괄 선택 | 박스 관리 및 그리드 크기 |
| :---: | :---: |
| __배지_블록_13__ | __배지_블록_14__ |

| 목록 보기 | 덱 생성 및 필터 |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| 새로운 샤이니 사냥 시작 | 멀티 사냥 대시보드 |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| 터미널 UI (pkscope-tui) | 설정 및 동기화 |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</세부사항>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 스크린샷은 `python tool/generate_screenshots.py`를 사용하여 13개 언어 모두에서 다시 생성할 수 있습니다.

## 🚀 시작하기 (개발자를 위한)

### 전제 조건
* [Flutter SDK](https://docs.flutter.dev/get-started/install)(안정적인 채널)
* Dart SDK(Flutter와 함께 번들로 제공)
* Python 3.10+(데이터베이스 생성, 번역 및 스크린샷 스크립트용)

### 설치
1. 저장소 복제:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. 의존성 설치:
   ```bash
   flutter pub get
   ```
3. *(선택 사항)* 번들된 `assets/db/pokedex.sqlite` 참조 데이터베이스 재구성 (`--skip-download`는 기존 로컬 웹 덤프 재사용):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. 앱 실행:
   ```bash
   flutter run
   ```

## 🛠️ 앱 구축

**Android(APK — 프로덕션 및 병렬 개발):**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**윈도우/리눅스/웹:**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Linux 앱 이미지:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**CLI 및 TUI 바이너리:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.ko.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ko.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ko.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.ko.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 기여
누락된 출현 위치, 역사적 유형 수정, 매칭 볼 교정 및 번역 개선은 이슈, 풀 리퀘스트 또는 [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions)를 통해 환영합니다 — 데이터나 번역 보고서를 위해 코딩은 필요하지 않습니다!

* 시작하려면 [기여 가이드 (`CONTRIBUTING.md`)](../CONTRIBUTING.md)을 읽으세요.
* 코드 기여는 `flutter test` 및 `flutter analyze` 검사를 통과한 후 [`AGENTS.md`](../AGENTS.md)을 따릅니다.
* 커뮤니티 참여는 우리의 [행동 강령 (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md)에 의해 규제됩니다.
* 보안 문제는 [`SECURITY.md`](../SECURITY.md)에 설명된 대로 비공개로 보고해 주세요.

## 🙏 Credits & Data Sources
* [PokéAPI](https://pokeapi.co/) (`BSD-3-Clause`): Base Pokémon data, species names, forms, and artwork assets.
* [Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`GPL-3.0`): Primary multi-language database for Ribbons & Marks.
* [PKHeX.Core](https://github.com/kwsch/PKHeX) (`GPL-3.0`): Event distribution database exporter (`mgdb_exporter`).
* [PokéWiki](https://www.pokewiki.de/) (`CC BY-NC-SA 3.0`): German fallback data for ribbon locations, in-game trades, gender differences, and shiny-lock references.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate) (`CC BY-NC-SA 2.5`): Capture rate, breeding mechanic formulas, gifts, trades, and gender difference references.
* [Bisafans](https://www.bisafans.de/): Guides and factual reference verification.
* [Glitch City Wiki](https://glitchcity.wiki/wiki/Guides:Mail_Writer_Codes): Gen 2 Mail Writer codes & glitch mechanics reference.
* [Blue Moon Falls](https://bluemoonfalls.com/pages/shinies/gen-1-shiny-hunting): Gen 1 DV Shiny Hunting guide.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regional Living Dex order references.
* [Matching Balls Guide](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Curated Matching Ball recommendations.

완전한 제3자 저작권 및 라이선스 범위에 대해서는 [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md)를 참조하세요.

## 📄 라이선스
* **소스 코드** (`lib/`, `packages/`, `tool/`): [GNU 일반 공중 사용 허가서 v3.0 (GPL-3.0)](../LICENSE) 하에 라이선스가 부여됩니다.
* **데이터베이스 (`assets/db/pokedex.sqlite`), 서브모듈 및 외부 데이터 참조**: 분할 라이선스 — `GPL-3.0` 코드와 제3자 귀속 콘텐츠 (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`)의 정확한 구분은 [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md)를 참조하세요.

**면책조항:** Pokémon 및 모든 관련 이름은 Nintendo, Creatures Inc. 및 GAME FREAK inc.의 상표입니다. PKScope는 독립적인 비상업적 팬 프로젝트이며 Nintendo와 제휴하거나 보증하지 않습니다.
