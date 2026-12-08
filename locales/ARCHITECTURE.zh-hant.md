# PKScope 架構與系統文件

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | **[🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md)** | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

本文件描述了 **PKScope**（前稱 PokéVault）的技術架構、數據持久化、雲端同步、模組化以及程式碼標準。它作為開發者和 AI 助手進行設計決策和擴展的主要參考資料。

---

## 1. 概覽與技術堆疊

PKScope 是一款跨平台的 Pokémon 收藏者伴侶應用程式（涵蓋活躍圖鑑、形態、閃光寶可夢、緞帶與標記、閃光狩獵）。

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Target Platforms**: Windows (Desktop), Android, iOS, macOS, Linux, Web
- **State Management**: [Provider](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) with strict state encapsulation (`UnmodifiableListView`)
- **Localization (i18n) & Multi-Language Core (v1.7.0)**:
  - [slang](https://pub.dev/packages/slang) for type-safe UI localization (13 supported languages)
  - Complete decoupling of **App UI Language** (`currentLanguage`) and **Pokémon Franchise Language** (`pokemonLanguage`)
  - Dynamic language registry via `lib/i18n/languages.json` and code-generated `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
  - Multi-language SQLite schema with 9 franchise language columns (`name_<lang>`) in `pokedex.sqlite`
  - Automated multi-engine translation pipeline (`tool/translate_all.py`) featuring MD5 caching, token masking, `locales/` document synchronization, and Slang compilation
  - `IsolateTranslator` as a lightweight bridge for UI-independent background isolates (`compute()`)
- **Persistence & DAO Layer**:
  - SQLite via `sqflite` (Android/iOS), `sqflite_common_ffi` (Desktop), and `sqflite_common_ffi_web` (Web)
  - Modularized into focused Data Access Objects: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao`, and `DatabaseMigrator`
  - `shared_preferences` for application settings and onboarding state
- **Cloud Synchronization**: Google Drive REST API v3 (AppData folder) via `googleapis` & `googleapis_auth`, coordinated by the dedicated `GoogleDriveSyncCoordinator`

---

## 2. 系統架構

下圖呈現了 PKScope 的分層架構、透過委派分離 UI 元件、卸載計算密集的隔離任務，以及模組化 DAO 資料庫層：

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

## 3. 資料庫架構與 DAO 模型（雙 SQLite）

PKScope 嚴格區分不可變的靜態特許經營參考資料和動態使用者追蹤資料：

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

### 3.1 Data Access Objects (DAOs)
The former monolithic `DatabaseService` serves as a clean facade and delegates all queries to specialized DAOs:
- **`PokemonDao`**: Handles all read operations against `pokedex.sqlite`. Encapsulates in-memory caches for Pokémon, attacks, ribbons, balls, forms, and shiny locks.
- **`UserDexDao`**: Responsible for all CRUD operations on user tables in `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), including orphan record cleanup.
- **`ShinyHuntDao`**: Manages active and archived shiny hunts, hunting phases, and incremental counter mutations.
- **`CloudSyncDao`**: Provides `exportCloudSyncData()` and transactional `mergeCloudSyncData()` with dynamic `PRAGMA table_info` column verification for bidirectional schema compatibility.
- **`DatabaseMigrator`**: Encapsulates schema migrations (v1 to v30+), index generation (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`), and non-destructive downgrade handlers.

### 3.2 Portability & Path Resolution (`DatabasePathHelper`)
In compliance with repository quality guidelines, databases are stored portably in the `database/` subdirectory, **never** in the user's OS Documents folder:
- **Development Environment (Desktop)**: `<project_root>/database/` (detected via the presence of `pubspec.yaml`).
- **Release / Portable Executable (Desktop)**: `<exe_dir>/database/` directly adjacent to the application binary.
- **Read-Only Fallback**: If the execution directory is write-protected (e.g. `C:\Program Files`), the application automatically falls back to `<application_support_dir>/database/`.
- **Legacy Migration**: If legacy databases exist in the Windows Documents folder, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` migrates them transparently, compares modification timestamps, and creates timestamped safety backups (`.bak_<timestamp>`).
- **Parallel Test Isolation**: During automated test execution, `DatabasePathHelper` isolates test database paths dynamically by process ID (`pokevault_test_dbs/proc_$pid`) to prevent lock collisions and race conditions.

---

## 4. 狀態管理、封裝與協調

### 4.1 使用 `UnmodifiableListView` 封裝狀態
在 `DexProvider` 中，可變的狀態集合（`_userDexes`、`_folders`）是私有的。公共 getter 返回只讀的不可修改視圖（`UnmodifiableListView`）。狀態變更僅通過專門的領域方法（`createUserDex`、`deleteFolder`、`updatePokemonStatus`）進行，以防止副作用和未協調的記憶體內變更。

### 4.2 `GoogleDriveSyncCoordinator`
雲端同步已從 `DexProvider` 中拆分，成為獨立的 `GoogleDriveSyncCoordinator`：
- **防抖上傳**：透過計時防抖器防止在快速點擊時發生 API 節流和遠端競態條件。
- **週期同步**：可配置的背景計時器，用於從其他設備抓取並應用更新。
- **生命週期刷新**：當應用暫停或掛起 (`AppLifecycleState.paused` / `inactive`) 時，未持久化的變更會立即刷新到 Google Drive。
- **掛鉤鏈**：前處理與後處理掛鉤 (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) 將狀態同步與網路呼叫解耦。

---

## 5. 計算邏輯、分離與隔離安全

計算密集的操作已被模組化並強化以便在背景中執行 (`compute()`)：

1. **`DexBoxPacker`**:
   - 計算寶可夢列表分配到標準30格PC盒子的分布 (`generateBoxesIsolateTask`)。
   - 支援動態盒子布局（關都、城都、完全圖鑑、形態圖鑑）。
2. **`DexEntryBuilder`**:
   - 在背景隔離執行緒中預先建構 `DexDisplayEntry` 視圖模型 (`buildEntriesIsolateTask`)。
3. **`BoxSequenceCalculator`**:
   - 用於多重拖曳、格子交換、空格填補及跨盒搬移的數學計算工具。
4. **`IsolateTranslator` (i18n 橋接)**:
   - 背景隔離執行緒缺乏 Flutter UI 上下文 (`BuildContext`)。`IsolateTranslator` 提供區域、形態及盒子標題的型別安全字串翻譯，而無需訪問 UI 單例。

---

## 6. 使用者介面模組化與互動模型

使用者介面被分解為模組化子小工具：

### 6.1 `BoxActionDelegate` 與 `DexBoxView`
PC 盒子視圖（`DexBoxView`）透過 `BoxActionDelegate` 介面與業務邏輯解耦：
- `DexBoxHeader`：導航、盒子標題與完整性統計。
- `DexBoxGrid`：具有自動視口限制大小的響應式 6x5 網格。
- `DexBoxSlotItem`：單個寶可夢格子，包含精靈圖、屬性標記、閃光指示以及拖放反饋。

### 6.2 模組化對話框與畫面
- **圖鑑完成卡片**：分為 `CardAppearanceSection`、`CardTogglesSection`、`CardActionsBar` 以及自定義畫布繪製器 (`CardPainterRenderer`、`CardPokemonMosaic`、`CardStatsSummary`)。
- **閃光狩獵模組**：細分為 `HuntCounterControls`（大型顯示、計數按鈕）、`HuntOddsCard`（機率顯示）和 `HuntGameMethodSelector`（遊戲版本與方法預設）。
- **主畫面**：導航從 `HomeDexTreeView` 解耦，並支援順暢的拖放重新排序。

---

## 7. 離線資料庫流程（`tool/data_pipeline/`）

The core reference database `assets/db/pokedex.sqlite` is compiled via a Python pipeline:
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` executes the entire pipeline (web scraping, submodule sync, database build, multi-language population, evolution trees, shiny locks, and SQLite index optimization) deterministically.
- **Pipeline Stages**:
  1. `python update_data.py`: Downloads external wiki dumps, legal matching ball sheets, and updates the PokeAPI submodule.
  2. `python tool/data_pipeline/build_database.py`: Aggregates all sources and creates the SQLite database.
  3. `python tool/data_pipeline/update_pokemon_languages.py`: Synchronizes localized species names for all 9 franchise languages into `name_<lang>` columns.
  4. `python tool/data_pipeline/update_evolutions_db.py`: Injects structured evolution chains from raw PokeAPI records.
  5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: Integrates shiny locks for special cap forms, cosplay variants, and in-game trades.
  6. `python tool/data_pipeline/optimize_databases.py`: Builds covering indexes, executes `ANALYZE`, and compacts storage via `VACUUM`.

詳細的開發者說明可參見 [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.zh-hant.md)。

---

## 8. 多語言與翻譯架構 (`tool/translate_all.py`)

PKScope v1.7.0 具備自動化的本地化與文件處理流程：

### 8.1 分離的語言選擇
- **介面語言 (`currentLanguage`)**：控制所有介面元素、選單、對話框和設定（透過 `slang` 支援 13 種語言）。
- **寶可夢語言 (`pokemonLanguage`)**：獨立於介面語言控制寶可夢名稱、形態和標記（例如德文介面搭配英文或日文寶可夢名稱）。當設為 `'auto'` 時，如果官方授權的名稱存在，將跟隨介面語言，否則退回至英文（`resolveEffectivePokemonLanguage`）。

### 8.2 配置與代碼生成
- **`lib/i18n/languages.json`**：所有支援語言的中央 JSON 配置，包括 ISO 代碼、旗幟、本地名稱、特許經營狀態（`isPokemonFranchise`）及俚語代碼。
- **`LanguageRegistry`（`lib/i18n/language_registry.g.dart`）**：由 `translate_all.py` 根據 `languages.json` 生成的代碼，提供用於小部件和提供者的型別安全列表及查找方法。

### 8.3 自動翻譯流程
- **多引擎串接**：免費翻譯串接（Bing $ightarrow$ Google $ightarrow$ MyMemory），可選支援 DeepL API (`DEEPL_API_KEY`)。
- **標記與複數保護**：在傳送前遮蔽俚語佔位符（`{name}`、`{count}`）、ICU 複數與換行符號（`
`），之後無損恢復。
- **MD5 快取與防中毒**：將翻譯快取於 `tool/.translation_cache.json`，並防止失敗或相同的來源字串污染快取條目。
- **`locales/` 文件同步**：Markdown 文件乾淨地維護在有組織的 `locales/` 目錄中；相對內部連結與語言切換橫幅會動態重寫。

---

## 9. 品質保證與零容忍品質關卡

PKScope 通過測試驅動開發（TDD）和自動化質量閘門執行嚴格的質量標準：

- **自動化測試**：超過 **1,880+ 測試**（`flutter test`）以及純 Dart 工作區套件測試（在 `pkscope_core`、`pkscope_cli`、`pkscope_tui` 執行 `dart test`）且 **100% 通過率**，再加上獨立的 Python 單元測試（`test/tool/`）。
- **靜態分析**：在所有工作區套件上執行 `flutter analyze` 和 `dart analyze --fatal-infos`，結果 **0 錯誤、0 警告、0 Lint**。
- **跨平台韌性**：針對極端螢幕尺寸（從 320x480 到 4K）、終端緩衝區尺寸（40x12 到 160x50）、快速手勢取消，以及運行時語言/樣式切換進行邊界壓力測試。
- **GitHub Actions CI**：在每次提交和拉取請求時執行的自動化 CI 品質閘門（`.github/workflows/ci.yml`）。

---

## 10. Dart Pub 工作區、CLI、TUI 及本地即時 API（`v1.7.0+`）

To achieve a **Single Source of Truth** across the Flutter GUI, native CLI, and multi-style TUI, PKScope uses a Dart Pub Workspace:
- **`packages/pkscope_core`** (100% pure Dart): Houses `AppIdentity`, `CliConfig` (with alias collision/cycle validation), domain models (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), `sqflite_common`-based DAOs, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent`, and `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: Authenticated loopback (`127.0.0.1`) HTTP + WebSocket server running inside the desktop GUI, secured with a per-session 256-bit Bearer token (`.runtime/server_session.json`), strict WebSocket `Origin` verification, and explicit opt-in LAN protection.
- **`packages/pkscope_cli`** (`pkscope`): Cross-platform native CLI (`dart build cli`) with `--json`, interactive `shell` REPL, custom command aliases, `gui`/`tui` launchers, and `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): Flicker-free double-buffered ANSI terminal UI with 4 switchable render profiles (`modern`, `purist`, `classic`, `high-contrast`), SGR mouse support, optional half-block pixel art, and live synchronization via WebSocket `/ws` or SQLite `PRAGMA data_version` polling.

完整的使用方式和 API 詳細資訊已記錄在 [docs/CLI_AND_API.md](../docs/CLI_AND_API.md)。
