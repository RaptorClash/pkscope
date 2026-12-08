# PKScope 아키텍처 및 시스템 문서

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | **[🇰🇷 한국어](ARCHITECTURE.ko.md)** | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

이 문서에서는 **PKScope**(이전 PokéVault)의 기술 아키텍처, 데이터 지속성, 클라우드 동기화, 모듈화 및 코드 표준에 대해 설명합니다. 개발자와 AI 보조자가 설계 결정 및 확장을 위한 기본 참조 자료로 사용됩니다.

---

## 1. 개요 및 기술 스택

PKScope는 포켓몬 수집가(Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting)를 위한 크로스 플랫폼 동반 앱입니다.

- **프레임워크**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **대상 플랫폼**: Windows(데스크톱), Android, iOS, macOS, Linux, Web
- **상태 관리**: [공급자](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`), 엄격한 상태 캡슐화(`UnmodifiableListView`)
- **현지화(i18n) 및 다중 언어 코어(v1.7.0)**:
 - 유형이 안전한 UI 현지화를 위한 [속어](https://pub.dev/packages/slang)(지원되는 13개 언어)
 - **앱 UI 언어**(`currentLanguage`) 및 **포켓몬 프랜차이즈 언어**(`pokemonLanguage`)
의 완전한 분리 - `lib/i18n/languages.json` 및 코드 생성 `LanguageRegistry`을 통한 동적 언어 레지스트리 (`lib/i18n/language_registry.g.dart`)
 - `pokedex.sqlite`
에 9개의 프랜차이즈 언어 열(`name_<lang>`)이 있는 다국어 SQLite 스키마 - MD5 캐싱, 토큰 마스킹, `locales/` 문서 동기화 및 속어 컴파일을 갖춘 자동화된 다중 엔진 번역 파이프라인(`tool/translate_all.py`)
 - UI 독립적인 백그라운드 격리를 위한 경량 브리지인 `IsolateTranslator` (`compute()`)
- **지속성 및 DAO 레이어**:
 - `sqflite`(Android/iOS), `sqflite_common_ffi`(데스크톱) 및 `sqflite_common_ffi_web`을 통한 SQLite (웹)
 - 집중된 데이터 액세스 개체로 모듈화됨: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` 및 `DatabaseMigrator`
 - 애플리케이션 설정 및 온보딩 상태를 위한 `shared_preferences`
- **클라우드 동기화**: 전용 `GoogleDriveSyncCoordinator`에 의해 조정되는 `googleapis` 및 `googleapis_auth`을 통한 Google 드라이브 REST API v3(AppData 폴더)

---

## 2. 시스템 아키텍처

다음 다이어그램은 PKScope의 계층화된 아키텍처, 대리자를 통한 UI 구성 요소 분리, 컴퓨팅 집약적인 격리 작업 오프로드 및 모듈식 DAO 데이터베이스 계층을 시각화합니다.

```mermaid
flowchart TD
    subgraph UI["Presentation Layer (UI & Widgets)"]
        HomeScreen["HomeScreen & HomeDexTreeView"]
        DexScreen["DexScreen & DexAppBarActions"]
        DexBoxView["DexBoxView (Header, Grid, SlotItem)"]
        ShinyHuntScreen["ShinyHuntCounterScreen & Widgets"]
        DexCard["DexCompletionCard & Dialog Sections"]
    end

    subgraph Delegates["Delegates & Action Layer"]
        BoxActionDelegate["BoxActionDelegate & DefaultBoxActionDelegate"]
    end

    subgraph State["State Management (Providers & Coordination)"]
        DexProvider["DexProvider (UnmodifiableListView State)"]
        SyncCoordinator["GoogleDriveSyncCoordinator (Debounce & Hooks)"]
        ShinyHuntProvider["ShinyHuntProvider (In-Memory Buffer)"]
        SettingsProvider["SettingsProvider & ThemeProvider"]
    end

    subgraph Computation["Computation & Isolate Bridge"]
        DexBoxPacker["DexBoxPacker (compute Isolate Task)"]
        DexEntryBuilder["DexEntryBuilder (compute Isolate Task)"]
        BoxSeqCalc["BoxSequenceCalculator (Multi-Drag & Shifts)"]
        IsolateTranslator["IsolateTranslator (UI-free i18n Bridge)"]
    end

    subgraph DAOs["Data Access Layer (DAOs & Migrator)"]
        DatabaseService["DatabaseService (Central Facade)"]
        PokemonDao["PokemonDao (Read-Only pokedex.sqlite)"]
        UserDexDao["UserDexDao (CRUD user_data.sqlite)"]
        ShinyHuntDao["ShinyHuntDao (CRUD shiny_hunts)"]
        CloudSyncDao["CloudSyncDao (Export & PRAGMA Patch-Merge)"]
        DatabaseMigrator["DatabaseMigrator (Schema v1-v30+, Indexes)"]
    end

    subgraph Storage["Persistence & Filesystem"]
        PathHelper["DatabasePathHelper (Portable Paths & Test Isolation)"]
        PokedexDB[("pokedex.sqlite (Reference Data)")]
        UserDataDB[("user_data.sqlite (User Data)")]
        GoogleDrive[("Google Drive AppData (pokevault_sync.json)")]
    end

    DexScreen --> BoxActionDelegate
    BoxActionDelegate --> DexBoxView
    DexBoxView --> DexProvider
    HomeScreen --> DexProvider
    ShinyHuntScreen --> ShinyHuntProvider
    DexCard --> DexProvider

    DexProvider --> SyncCoordinator
    DexProvider --> DexBoxPacker
    DexProvider --> DexEntryBuilder
    DexBoxPacker --> IsolateTranslator
    DexEntryBuilder --> IsolateTranslator

    DexProvider --> DatabaseService
    ShinyHuntProvider --> DatabaseService
    SyncCoordinator --> GoogleDrive
    SyncCoordinator --> CloudSyncDao

    DatabaseService --> PokemonDao
    DatabaseService --> UserDexDao
    DatabaseService --> ShinyHuntDao
    DatabaseService --> CloudSyncDao
    DatabaseService --> DatabaseMigrator

    DatabaseService --> PathHelper
    PokemonDao --> PokedexDB
    UserDexDao --> UserDataDB
    ShinyHuntDao --> UserDataDB
    CloudSyncDao --> UserDataDB
```

---

## 3. 데이터베이스 아키텍처 및 DAO 모델(이중 SQLite)

PKScope는 변경 불가능한 정적 프랜차이즈 참조 데이터와 동적 사용자 추적 데이터를 엄격하게 구분합니다.

```
┌─────────────────────────────────────────┐       ┌─────────────────────────────────────────┐
│             pokedex.sqlite              │       │            user_data.sqlite             │
│   (Read-Only Reference Data/PokemonDao) │       │   (Read-Write User Data / UserDexDao)   │
├─────────────────────────────────────────┤       ├─────────────────────────────────────────┤
│ • pokemon (1025+ National Dex)          │       │ • user_dexes (Configurations)           │
│ • forms (Mega, G-Max, Regional)         │       │ • folders (Folder Hierarchy)            │
│ • encounters & dex_orders               │       │ • folder_structure (Relations)          │
│ • pokemon_moves & abilities             │       │ • user_pokemon (Status/Shinies)         │
│ • ribbons, marks & catch_rates          │       │ • shiny_hunts (Counters & Phases)       │
│ • shiny_locks (502+ global & loc locks) │       │                                         │
└─────────────────────────────────────────┘       └─────────────────────────────────────────┘
```

### 3.1 데이터 액세스 개체(DAO)
이전의 모놀리식 `DatabaseService`은 깔끔한 외관 역할을 하며 모든 쿼리를 특수 DAO에 위임합니다. 
- **`PokemonDao`**: `pokedex.sqlite`에 대한 모든 읽기 작업을 처리합니다. 포켓몬, 공격, 리본, 공, 양식 및 반짝이는 자물쇠에 대한 메모리 내 캐시를 캡슐화합니다.
- **`UserDexDao`**: `user_data.sqlite`(`user_dexes`, `folders`, `folder_structure`, `user_pokemon`)의 사용자 테이블에 대한 모든 CRUD 작업을 담당합니다. 고아 레코드 정리 포함.
- **`ShinyHuntDao`**: 활성 및 보관된 빛나는 헌트, 헌팅 단계 및 증분 카운터 변형을 관리합니다.
- **`CloudSyncDao`**: 양방향 스키마에 대한 동적 `PRAGMA table_info` 열 확인과 함께 `exportCloudSyncData()` 및 트랜잭션 `mergeCloudSyncData()` 제공 호환성.
- **`DatabaseMigrator`**: 스키마 마이그레이션(v1에서 v30+), 인덱스 생성(`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) 및 비파괴적인 다운그레이드 처리기를 캡슐화합니다.

### 3.2 이식성 및 경로 확인(`DatabasePathHelper`)
저장소 품질 지침에 따라 데이터베이스는 `database/` 하위 디렉터리에 이식 가능하게 저장되며 **절대로** 사용자의 OS 문서 폴더:
- **개발 환경(데스크톱)**: `<project_root>/database/`(다음 존재를 통해 감지됨) `pubspec.yaml`).
- **릴리스/휴대용 실행 파일(데스크톱)**: `<exe_dir>/database/` 애플리케이션 바이너리에 직접 인접합니다.
- **읽기 전용 대체**: 실행 디렉터리가 쓰기 금지된 경우(예: `C:\Program Files`) 애플리케이션은 자동으로 다음으로 대체됩니다. `<application_support_dir>/database/`.
- **레거시 마이그레이션**: Windows 문서 폴더에 레거시 데이터베이스가 있는 경우 `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()`는 이를 투명하게 마이그레이션하고 수정 타임스탬프를 비교하고 타임스탬프가 지정된 안전 백업을 생성합니다(`.bak_<timestamp>`).
- **병렬 테스트 격리**: 자동화된 테스트 실행 중에 `DatabasePathHelper`은 프로세스 ID(`pokevault_test_dbs/proc_$pid`)별로 테스트 데이터베이스 경로를 동적으로 격리하여 잠금 충돌 및 경합 조건을 방지합니다.

---

## 4. 상태 관리, 캡슐화 및 조정

### 4.1 `UnmodifiableListView`
을 사용한 상태 캡슐화 `DexProvider`에서 변경 가능한 상태 컬렉션(`_userDexes`, `_folders`)은 비공개입니다. 공개 getter는 수정 불가능한 읽기 전용 뷰(`UnmodifiableListView`)를 반환합니다. 상태 돌연변이는 전용 도메인 메서드(`createUserDex`, `deleteFolder`, `updatePokemonStatus`)를 통해서만 발생하여 부작용과 조정되지 않은 메모리 내 돌연변이를 방지합니다.

### 4.2 `GoogleDriveSyncCoordinator`
클라우드 동기화는 `DexProvider`에서 자율 `GoogleDriveSyncCoordinator`:
-로 분리됩니다. **디바운스된 업로드**: 시간이 지정된 디바운서를 통해 빠른 사용자 클릭 중에 API 제한 및 원격 경합 상태를 방지합니다.
- **주기적 동기화**: 구성 가능한 백그라운드 타이머 다른 장치에서 업데이트를 가져오고 적용합니다.
- **Lifecycle Flush**: 앱이 일시 중지되거나 일시 중지되면(`AppLifecycleState.paused` / `inactive`) 유지되지 않은 변경 사항이 즉시 Google 드라이브에 플러시됩니다.
- **Hook Chain**: 사전 및 사후 처리 후크(`registerBeforeUploadHook`, `registerCloudDataMergedHook`)가 상태 동기화를 분리합니다. 네트워킹 통화에서.

---

## 5. 계산 논리, 분리 및 격리 안전

계산 집약적인 작업은 백그라운드 실행을 위해 모듈화되고 강화됩니다(`compute()`).

1. **`DexBoxPacker`**:
 - 포켓몬 목록의 표준 30슬롯 PC 상자(`generateBoxesIsolateTask`)에 대한 분포를 계산합니다.
 - 동적 상자 레이아웃을 지원합니다(Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 - 배경 분리 내에서 `DexDisplayEntry` 뷰 모델을 사전 빌드합니다(`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 - 멀티 드래그, 슬롯 교체, 간격 닫기 및 크로스박스 재배치를 위한 수학적 계산 유틸리티.
4. **`IsolateTranslator` (i18n Bridge)**:
 - 배경 격리에는 Flutter UI 컨텍스트(`BuildContext`)가 부족합니다. `IsolateTranslator`는 UI 싱글톤에 액세스하지 않고도 영역, 양식 및 상자 헤더에 대해 유형이 안전한 문자열 번역을 제공합니다.

---

## 6. UI 모듈화 및 상호작용 모델

사용자 인터페이스는 모듈식 하위 위젯으로 분해됩니다.

### 6.1 `BoxActionDelegate` & `DexBoxView`
PC Box 보기(`DexBoxView`)는 `BoxActionDelegate` 인터페이스를 통해 비즈니스 로직에서 분리됩니다. 
- `DexBoxHeader`: 탐색, 상자 제목 및 완전성 통계.
- `DexBoxGrid`: 자동 뷰포트 제약 크기 조정 기능을 갖춘 반응형 6x5 그리드.
- `DexBoxSlotItem`: 스프라이트, 유형 마커, 반짝이는 표시기 및 드래그 앤 드롭 피드백이 포함된 개별 포켓몬 슬롯.

### 6.2 모듈식 대화 상자 및 화면
- **Dex 완성 카드**: `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` 및 사용자 정의 캔버스 페인터(`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`)로 분할됩니다.
- **반짝이는 헌트 모듈**: `HuntCounterControls`(대형 디스플레이, 카운트 버튼), `HuntOddsCard`(확률) 및 `HuntGameMethodSelector`(게임 에디션 및 방법 사전 설정)으로 분류됩니다.
- **홈 화면**: 부드러운 드래그 앤 드롭 재정렬을 통해 `HomeDexTreeView`에서 탐색이 분리되었습니다.

---

## 7. 오프라인 데이터베이스 파이프라인(`tool/data_pipeline/`)

핵심 참조 데이터베이스 `assets/db/pokedex.sqlite`은 Python 파이프라인을 통해 컴파일됩니다. 
- **올인원 실행기**: `python tool/data_pipeline/run_pipeline.py`는 전체 파이프라인(웹 스크래핑, 하위 모듈 동기화, 데이터베이스 빌드, 다국어 채우기, 진화 트리, 반짝이는 잠금 및 SQLite 인덱스 최적화)을 결정론적으로 실행합니다.
- **파이프라인 단계**:
 1. `python update_data.py`: 외부 위키 덤프, 법적 일치 공표 시트를 다운로드하고 PokeAPI 하위 모듈을 업데이트합니다.
 2. `python tool/data_pipeline/build_database.py`: 모든 소스를 집계하고 SQLite 데이터베이스를 생성합니다.
 3. `python tool/data_pipeline/update_pokemon_languages.py`: 9개 프랜차이즈 언어 모두에 대한 현지화된 종 이름을 `name_<lang>` 열.
 4. `python tool/data_pipeline/update_evolutions_db.py`: 원시 PokeAPI 기록에서 구조화된 진화 체인을 주입합니다.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: 특수 모자 형태, 코스프레 변형 및 게임 내 거래를 위해 빛나는 잠금 장치를 통합합니다.
 6. `python tool/data_pipeline/optimize_databases.py`: 빌드 인덱스를 덮고, `ANALYZE`을 실행하고, `VACUUM`을 통해 저장소를 압축합니다.

자세한 개발자 지침은 [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.ko.md)에서 확인할 수 있습니다.

---

## 8. 다국어 및 번역 아키텍처 (`tool/translate_all.py`)

PKScope v1.7.0은 자동화된 현지화 및 문서화 파이프라인을 제공합니다.

### 8.1 분리된 언어 선택
- **UI 언어(`currentLanguage`)**: 모든 인터페이스 요소, 메뉴, 대화 상자 및 설정을 제어합니다(`slang`을 통해 13개 언어 지원).
- **포켓몬 언어(`pokemonLanguage`)**: UI 언어와 독립적으로 포켓몬 이름, 형태 및 표시를 제어합니다. (예: 영어 또는 일본어 포켓몬 이름이 포함된 독일어 UI) `'auto'`으로 설정하면 공식 프랜차이즈 이름이 있는 경우 UI 언어를 따르고 영어(`resolveEffectivePokemonLanguage`)로 돌아갑니다.

### 8.2 구성 및 코드 생성
- **`lib/i18n/languages.json`**: ISO 코드, 플래그, 기본 이름, 프랜차이즈 상태(`isPokemonFranchise`) 및 속어 코드가 포함된 모든 지원 언어의 중앙 JSON 구성
- **`LanguageRegistry`(`lib/i18n/language_registry.g.dart`)**: 코드 생성 `languages.json` by `translate_all.py`, 위젯과 공급자에 대한 유형 안전 목록과 조회 방법을 제공합니다.

### 8.3 자동 번역 파이프라인
- **다중 엔진 캐스케이드**: 선택적 DeepL API 지원(`DEEPL_API_KEY`)이 포함된 무료 번역 캐스케이드(Bing $\rightarrow$ Google $\rightarrow$ MyMemory).
- **토큰 및 복수 보호**: 마스크 속어 자리 표시자(`{name}`, `{count}`), ICU 복수형 및 줄 바꿈(`\n`)을 전송 전에 처리하고 나중에 손실 없이 복원합니다.
- **MD5 캐싱 및 중독 방지**: `tool/.translation_cache.json`에 번역을 캐시하고 실패하거나 동일한 소스 문자열이 캐시 항목을 중독시키는 것을 방지합니다.
- **`locales/` 문서 동기화**: 마크다운 문서는 정리된 `locales/` 디렉터리에 깔끔하게 유지됩니다. 상대 내부 링크와 언어 전환기 배너는 동적으로 다시 작성됩니다.

---

## 9. 품질 보증 및 무관용 품질 게이트

PKScope는 TDD(테스트 중심 개발) 및 자동화된 품질 게이트를 통해 엄격한 품질 표준을 시행합니다.

- **자동 테스트**: **1,880개 이상의 테스트**(`flutter test`) 및 **100% 합격률**의 순수 Dart 작업 공간 패키지 테스트(`pkscope_core`, `pkscope_cli`, `pkscope_tui`의 `dart test`) 및 독립형 Python 단위 테스트 (`test/tool/`).
- **정적 분석**: 모든 작업 공간 패키지에 걸쳐 **오류 0개, 경고 0개, 린트 0개**를 포함하는 `flutter analyze` 및 `dart analyze --fatal-infos`.
- **교차 플랫폼 탄력성**: 극단적인 화면 크기(320x480 최대 4K)에 대한 경계 스트레스 테스트, 터미널 버퍼 크기(40x12~160x50), 신속한 제스처 취소 및 런타임 언어/스타일 전환.
- **GitHub Actions CI**: 모든 커밋 및 풀 요청(`.github/workflows/ci.yml`)에서 실행되는 자동화된 CI 품질 게이트.

---

## 10. Dart Pub 작업 공간, CLI, TUI 및 로컬 라이브 API(`v1.7.0+`)

Flutter GUI, 기본 CLI 및 다중 스타일 TUI에서 **단일 정보 소스**를 달성하기 위해 PKScope는 Dart Pub 작업 공간:
- **`packages/pkscope_core`**(100% 순수 Dart)을 사용합니다. `AppIdentity`, `CliConfig`(별칭 충돌/주기 검증 포함), 도메인 모델(`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), `sqflite_common` 기반 DAO, `CoreDatabaseService`(SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` 및 `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: 인증된 루프백(`127.0.0.1`) 세션별 보안으로 데스크톱 GUI 내에서 실행되는 HTTP + WebSocket 서버 256비트 전달자 토큰(`.runtime/server_session.json`), 엄격한 WebSocket `Origin` 확인 및 명시적인 옵트인 LAN 보호.
- **`packages/pkscope_cli`**(`pkscope`): `--json`이 포함된 크로스 플랫폼 기본 CLI(`dart build cli`), 대화형 `shell` REPL, 사용자 정의 명령 별칭, `gui`/`tui` 실행 프로그램 및 `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): 4개의 전환 가능한 렌더 프로필이 있는 깜박임 없는 이중 버퍼 ANSI 터미널 UI (`modern`, `purist`, `classic`, `high-contrast`), SGR 마우스 지원, 선택적 하프 블록 픽셀 아트 및 WebSocket `/ws` 또는 SQLite `PRAGMA data_version` 폴링을 통한 실시간 동기화.

전체 사용법 및 API 세부정보는 [docs/CLI_AND_API.md](../docs/CLI_AND_API.md)에 문서화되어 있습니다.
