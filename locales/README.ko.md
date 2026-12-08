# 🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | **[🇰🇷 한국어](README.ko.md)** | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope**(이전 *PokéVault*)는 기본 CLI 및 터미널 UI와 함께 Android, Windows, Linux 및 웹용 Flutter 및 Dart를 사용하여 구축된 오프라인 최초의 Pokédex, Living Dex 및 Shiny Hunt 추적기입니다.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 특징

* **Pokédex 및 Living Dex 관리:** 모든 게임, 지역, 세대 또는 사용자 지정 챌린지에 대해 여러 Pokédex를 중첩된 폴더에 구성하여 유지합니다.
* **형태 및 역사적 유형 추적:** 이전 지역 Dexes의 세대별 정확한 역사적 유형을 사용하여 지역 변형, Mega Evolutions, Gigantamax, 성별 차이 및 특수 형태(Unown, Vivillon, Alcremie 등)를 추적합니다.
* **PC 박스 및 목록 보기:** 드래그 앤 드롭 사용자 정의 상자 편집 및 일괄 선택을 통해 30슬롯 PC 상자 그리드 또는 검색 가능한 목록 보기에서 포켓몬을 구성합니다.
* **빛나는 사냥 및 방법 가이드:** 만남 카운터, 실시간 확률 계산, 단계 로깅, AFK 인식 타이머, 생성/에디션 필터링 방법 및 단계별 사냥을 통해 다중 사냥 대시보드에서 동시 사냥을 추적합니다. guides.
* **계산기 및 공유 카드:** 세대 간 포획률 계산(*Legends: Arceus* 및 *Legends: Z-A* 포함), Ditto/Baby 경로가 있는 다단계 Shiny 번식 체인, 합법적인 포켓볼 권장 사항 및 내보낼 수 있는 고해상도 Dex 완료 카드.
* **라이브 게임 추적(OCR 및 에뮬레이터 Lua):** 추적 데스크톱 창 OCR 추적기, 모바일 카메라 OCR 스캐너(전체 화면, 분할 화면 및 PiP) 또는 에뮬레이터 Lua 스크립트를 사용하여 자동으로 발견하고 포착합니다.
* **CLI, 터미널 UI 및 로컬 라이브 API:** `pkscope`(`--json`, REPL `shell` 및 XLSX 통합 문서 내보내기 사용) 또는 `pkscope-tui`(4가지 시각적 스타일, 마우스)를 통해 터미널에서 Pokédexes 및 헌트를 제어합니다. 지원, 선택적 픽셀 스프라이트 및 13개 언어). 인증된 REST/WebSocket API를 통해 또는 오프라인일 때 SQLite WAL을 통해 직접 실행 중인 데스크톱 GUI에 실시간으로 연결합니다.
* **오프라인 우선 스토리지 및 클라우드 동기화:** 증분 OTA 데이터베이스 업데이트, 전체 SQLite/JSON/선택적 Dex 백업 및 복구, 필드 수준 패치 병합을 사용하는 선택적 Google 드라이브 동기화를 통해 'pokedex.sqlite' 및 'user_data.sqlite'에서 100% 로컬로 실행됩니다.
* **13가지 UI 언어 및 사용자 정의 테마:** 독립적인 포켓몬 종 언어 선택기(9개 공식 프랜차이즈 언어) 및 사용자 정의 가능한 밝은/어두운 색상 테마를 사용하여 13가지 UI 언어로 번역되었습니다.

## 📸 스크린샷

<!-- PKSCOPE:SCREENSHOTS:START -->

| 홈 & 폴더 | PC 박스 보기 |
| :---: | :---: |
| ![홈 & 폴더](../docs/screenshots/ko/home.webp) | ![PC 박스 보기](../docs/screenshots/ko/dex_box.webp) |

| 포켓몬 상세 정보 | 멀티 헌트 대시보드 |
| :---: | :---: |
| ![포켓몬 상세 정보](../docs/screenshots/ko/pokemon_detail.webp) | ![멀티 헌트 대시보드](../docs/screenshots/ko/shiny_hunts_active.webp) |

| 실시간 OCR 스캐너 | 터미널 UI (pkscope-tui) |
| :---: | :---: |
| ![실시간 OCR 스캐너](../docs/screenshots/ko/ocr_scanner.webp) | ![터미널 UI (pkscope-tui)](../docs/screenshots/ko/tui.webp) |

<details>
<summary>더 많은 화면 (박스 편집, 목록 보기, 도감 생성, 이로치 헌트, 설정)</summary>

| 박스 편집 및 일괄 작업 | 목록 보기 |
| :---: | :---: |
| ![박스 편집 및 일괄 작업](../docs/screenshots/ko/dex_edit.webp) | ![목록 보기](../docs/screenshots/ko/dex_list.webp) |

| 도감 생성 및 필터 | 이로치 헌트 허브 |
| :---: | :---: |
| ![도감 생성 및 필터](../docs/screenshots/ko/dex_creation.webp) | ![이로치 헌트 허브](../docs/screenshots/ko/shiny_hunts_overview.webp) |

| 설정 및 동기화 |
| :---: |
| ![설정 및 동기화](../docs/screenshots/ko/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 스크린샷은 `python tool/generate_screenshots.py`를 사용하여 13개 언어 모두로 다시 생성할 수 있습니다.

## 🔄 마이그레이션 노트 (PokéVault → PKScope)

**PokéVault**에서 **PKScope**로 이름이 바뀌면서 Android 패키지 ID는 `com.raptorclash.pkscope`(및 병렬 개발 빌드의 경우 `com.raptorclash.pkscope.dev`)로 이동되었습니다. Android는 새 애플리케이션 ID를 별도의 앱으로 처리하므로 다음과 같습니다.

1. PKScope는 기존 데이터를 덮어쓰지 않고 이전 PokéVault 릴리스와 함께 깔끔하게 설치됩니다.
2. 로컬 데이터를 수동으로 전송하려면 PokéVault 설정에서 SQLite 또는 JSON 백업을 생성하고 PKScope.
3 내에서 복원하세요. Google 드라이브 클라우드 동기화는 'pokevault_sync.json'을 계속 사용하므로 기존 클라우드 백업은 여러 버전에서 호환됩니다.

## 🚀 시작하기

### 전제 조건
* [Flutter SDK](https://docs.flutter.dev/get-started/install)(안정적인 채널)
* Dart SDK(Flutter와 함께 번들로 제공)
* Python 3.10+(데이터베이스 생성, 번역 및 스크린샷 스크립트용)

### 설정
1. 저장소를 복제합니다:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Dart & Flutter 작업공간 종속성을 설치합니다:
 ```bash
   flutter pub get
   ```
3. *(선택 사항)* 번들 `assets/db/pokedex.sqlite` 참조 데이터베이스를 다시 빌드합니다. 
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(로컬 웹 덤프가 이미 있는 경우 `--skip-download`를 전달합니다.)*
4. 앱을 실행하세요:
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
인카운터 위치 누락, 잘못된 기록 유형 또는 일치하는 공 수정 사항은 언제든지 문제 또는 끌어오기 요청을 통해 환영합니다. 코드 변경의 경우 [`AGENTS.md`](../AGENTS.md)의 저장소 워크플로를 따르고 `flutter test` 및 `flutter analyze`가 경고 없이 통과하는지 확인하세요.

## 🙏 크레딧 및 데이터 소스
* [PokéAPI](https://pokeapi.co/): 기본 포켓몬 데이터, 종 이름, 양식 및 아트워크 자산.
* [Living Dex 커뮤니티 리소스](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): 지역 Living Dex 주문 참조.
* [매칭볼 가이드](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): 선별된 매칭볼 추천.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): 포획 속도 및 번식 메커니즘 공식.

## 📄 라이선스
[GNU General Public License v3.0(GPL-3.0)](../LICENSE)에 따라 라이선스가 부여됩니다.

**면책조항:** Pokémon 및 모든 관련 이름은 Nintendo, Creatures Inc. 및 GAME FREAK inc.의 상표입니다. PKScope는 독립적인 비상업적 팬 프로젝트이며 Nintendo와 제휴하거나 보증하지 않습니다.
