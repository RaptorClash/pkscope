# 🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | **[🇰🇷 한국어](README.ko.md)** | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope**(이전 *PokéVault*)는 기본 CLI 및 터미널 UI와 함께 Android, Windows, Linux 및 웹용 Flutter 및 Dart를 사용하여 구축된 오프라인 최초의 Pokédex, Living Dex 및 Shiny Hunt 추적기입니다.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 특징

* **Pokédex 및 Living Dex 관리:** 개별 게임, 지역, 세대 또는 사용자 지정 챌린지를 위한 중첩 폴더 내부의 Multi-Dex 조직입니다.
* **양식 및 역사적 유형 추적:** 이전 지역 Dexes의 세대별 정확한 역사적 유형을 포함하여 지역 변형, Mega Evolutions, Gigantamax, 성별 차이 및 특수 형태(Unown, Vivillon, Alcremie 등)를 지원합니다.
* **PC Box 및 목록 보기:** 드래그 앤 드롭 사용자 정의 상자 편집 및 배치 선택 기능이 있는 대화형 30슬롯 PC Box 그리드 및 검색 가능한 목록 보기.
* **반짝이는 헌트 및 방법 가이드:** 만남 카운터, 실시간 확률 계산, 단계 로깅, AFK 인식 타이머, 생성/에디션 필터링 방법 및 단계별 헌팅 가이드가 포함된 다중 헌트 대시보드.
* **계산기 및 공유 카드:** 세대 간 포획률 계산기(*Legends: Arceus* 및 *Legends: Z-A* 포함), Ditto/Baby 경로가 있는 다단계 Shiny 번식 체인, 합법적인 포켓볼 권장 사항 및 고해상도 Dex Completion 공유 카드.
* **라이브 게임 추적(OCR 및 에뮬레이터 Lua):** 데스크톱 창 OCR, 모바일 카메라 OCR 스캐너를 통한 자동 조우 및 포획 감지 (전체 화면, 분할 화면 및 PiP) 및 에뮬레이터 Lua 스크립트.
* **CLI, 터미널 UI 및 로컬 라이브 API:** `pkscope`(`--json`, REPL `shell`, XLSX 통합 문서 내보내기) 및 `pkscope-tui`(4개의 시각적 스타일, 마우스 지원, 선택적 픽셀 스프라이트 및 13개 언어)를 통한 전체 터미널 자동화는 인증된 REST/WebSocket API를 통해 라이브로 연결되거나 직접 오프라인 시 SQLite WAL.
* **오프라인 우선 스토리지 및 클라우드 동기화:** 증분 OTA 데이터베이스 업데이트가 포함된 `pokedex.sqlite` 및 `user_data.sqlite`의 로컬 스토리지, 전체 SQLite/JSON/선택적 Dex 백업 및 복구, 필드 레벨 패치 병합을 사용한 선택적 Google Drive 동기화.
* **13가지 UI 언어 및 사용자 정의 테마:** 13가지 UI 언어, 독립적인 포켓몬 종 언어로 완전한 현지화 9개 공식 프랜차이즈 언어 선택기와 사용자 정의 가능한 밝은/어두운 색상 테마.

## 📸 스크린샷

<!-- PKSCOPE:SCREENSHOTS:START -->

| 홈 & 폴더 | PC 박스 보기 (30슬롯) |
| :---: | :---: |
| ![홈 & 폴더](../docs/screenshots/ko/home.webp) | ![PC 박스 보기 (30슬롯)](../docs/screenshots/ko/dex_box.webp) |

| 포켓몬 상세 & 매칭 볼 | 이로치 헌트 트래커 |
| :---: | :---: |
| ![포켓몬 상세 & 매칭 볼](../docs/screenshots/ko/pokemon_detail.webp) | ![이로치 헌트 트래커](../docs/screenshots/ko/shiny_hunts_overview.webp) |

| 데스크톱 OCR 트래커 (Windows / Linux) | 모바일 카메라 OCR 스캐너 (Android) |
| :---: | :---: |
| ![데스크톱 OCR 트래커 (Windows / Linux)](../docs/screenshots/ko/ocr_desktop.webp) | ![모바일 카메라 OCR 스캐너 (Android)](../docs/screenshots/ko/ocr_scanner.webp) |

<details>
<summary>더 많은 화면 (박스 편집, 박스 관리, 목록 보기, 도감 생성, 새 헌트, 멀티 헌트, 터미널 UI, 설정)</summary>

| 박스 편집 & 일괄 선택 | 박스 관리 & 그리드 크기 |
| :---: | :---: |
| ![박스 편집 & 일괄 선택](../docs/screenshots/ko/dex_edit.webp) | ![박스 관리 & 그리드 크기](../docs/screenshots/ko/box_manage.webp) |

| 목록 보기 | 도감 생성 및 필터 |
| :---: | :---: |
| ![목록 보기](../docs/screenshots/ko/dex_list.webp) | ![도감 생성 및 필터](../docs/screenshots/ko/dex_creation.webp) |

| 새 이로치 헌트 시작 | 멀티 헌트 대시보드 |
| :---: | :---: |
| ![새 이로치 헌트 시작](../docs/screenshots/ko/shiny_hunt_create.webp) | ![멀티 헌트 대시보드](../docs/screenshots/ko/shiny_hunts_active.webp) |

| 터미널 UI (pkscope-tui) | 설정 및 동기화 |
| :---: | :---: |
| ![터미널 UI (pkscope-tui)](../docs/screenshots/ko/tui.webp) | ![설정 및 동기화](../docs/screenshots/ko/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 스크린샷은 `python tool/generate_screenshots.py`를 사용하여 13개 언어 모두로 다시 생성할 수 있습니다.

## 🚀 시작하기

### 전제 조건
* [Flutter SDK](https://docs.flutter.dev/get-started/install)(안정적인 채널)
* Dart SDK(Flutter와 함께 번들로 제공)
* Python 3.10+(데이터베이스 생성, 번역 및 스크린샷 스크립트용)

### 설정
1. 저장소 클론:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. 의존성 설치:
   ```bash
   flutter pub get
   ```
3. *(선택 사항)* 번들된 `assets/db/pokedex.sqlite` 참조 데이터베이스 재구성 (`--skip-download` 옵션은 기존 로컬 웹 덤프 재사용):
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 아키텍처 및 문서
* [아키텍처 가이드(`ARCHITECTURE.md`)](ARCHITECTURE.ko.md): 상태 관리(공급자), SQLite 지속성 및 마이그레이션, Google 드라이브 패치 병합 동기화 및 품질 게이트.
* [CLI, TUI 및 로컬 라이브 API 가이드 (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): 보안 모델, CLI 명령(`pkscope`), TUI 탐색 및 스타일(`pkscope-tui`), REST/WebSocket 엔드포인트.
* [Lua 에뮬레이터 추적기 가이드 (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): mGBA / BizHawk / DeSmuME 스크립트를 PKScope.
*에 연결 [Git 워크플로 및 릴리스 파이프라인 (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ko.md): 3-브랜치 흐름(`main`, `release/*`, `feature/*`), CI 검사 및 다중 플랫폼 릴리스 아티팩트.
* [데이터베이스 생성기 파이프라인 (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ko.md): 오프라인 PokéAPI 구문 분석, 스크래퍼, 인덱스 및 SQLite 유효성 검사.
* [개발자 및 릴리스 도구(`tool/README.md`)](../tool/locales/README.ko.md): 버전 범핑(`bump_version.py`), 번역 동기화(`translate_all.py`) 및 스크린샷 자동화(`generate_screenshots.py`).

## 🤝 기여
누락된 등장 위치, 역사적 타입 수정, Matching Ball 수정 사항은 Issues 또는 Pull Requests를 통해 환영합니다. 코드 기여는 [`AGENTS.md`](../AGENTS.md)에 있는 워크플로우를 따르며, `flutter test`와 `flutter analyze` 검사를 통과해야 합니다.

## 🙏 크레딧 및 데이터 소스
* [PokéAPI](https://pokeapi.co/): 기본 포켓몬 데이터, 종 이름, 양식 및 아트워크 자산.
* [Living Dex 커뮤니티 리소스](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): 지역 Living Dex 주문 참조.
* [매칭볼 가이드](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): 선별된 매칭볼 추천.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): 포획 속도 및 번식 메커니즘 공식.

## 📄 라이선스
[GNU General Public License v3.0(GPL-3.0)](../LICENSE)에 따라 라이선스가 부여됩니다.

**면책조항:** Pokémon 및 모든 관련 이름은 Nintendo, Creatures Inc. 및 GAME FREAK inc.의 상표입니다. PKScope는 독립적인 비상업적 팬 프로젝트이며 Nintendo와 제휴하거나 보증하지 않습니다.
