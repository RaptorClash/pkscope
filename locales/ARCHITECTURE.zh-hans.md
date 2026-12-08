# PKScope 架构和系统文档

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | **[🇨🇳 简体中文](ARCHITECTURE.zh-hans.md)** | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

本文档描述了**PKScope**（原PokéVault）的技术架构、数据持久化、云同步、模块化和代码标准。 它为开发人员和人工智能助手提供设计决策和扩展的主要参考。

---

## 1. 概述和技术堆栈

PKScope 是一款面向 Pokémon 收藏者的跨平台配套应用程序（Living Dex、Forms、Shinies、Ribbons & Marks、Shiny Hunting）。

- **框架**：[Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **目标平台**：Windows（桌面）、Android、iOS、macOS、Linux、Web
- **状态管理**：[Provider](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`、`ShinyHuntProvider`、`TutorialProvider`、`ThemeProvider`) 具有严格的状态封装 (`UnmodifiableListView`)
- **本地化 (i18n) 和多语言核心 (v1.7.0)**:
 - [俚语](https://pub.dev/packages/slang) 类型安全的 UI 本地化（支持 13 种语言）
 - **应用程序 UI 语言** (`currentLanguage`) 和 **Pokémon 系列语言** (`pokemonLanguage`)
 完全解耦 - 通过 `lib/i18n/languages.json` 和代码生成的 `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 进行动态语言注册 - 多语言 `pokedex.sqlite`
 中具有 9 个特许语言列 (`name_<lang>`) 的 SQLite 架构 - 自动多引擎翻译管道 (`tool/translate_all.py`)，具有 MD5 缓存、令牌屏蔽、`locales/` 文档同步和俚语编译
 - `IsolateTranslator` 作为 UI 独立后台隔离的轻量级桥梁 (`compute()`)
- **持久性和 DAO 层**:
 - SQLite 通过 `sqflite` (Android/iOS)、`sqflite_common_ffi` (桌面) 和 `sqflite_common_ffi_web` (Web)
 - 模块化为重点数据访问对象：`PokemonDao`， `UserDexDao`、`ShinyHuntDao`、`CloudSyncDao` 和 `DatabaseMigrator`
 - `shared_preferences` 用于应用程序设置和载入状态
- **云同步**：Google Drive REST API v3（AppData 文件夹）通过 `googleapis` & `googleapis_auth`，由专用 `GoogleDriveSyncCoordinator` 协调

---

## 2.系统架构

下图直观地展示了 PKScope 的分层架构、通过委托分离 UI 组件、卸载计算量大的隔离任务以及模块化 DAO 数据库层：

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

## 3. 数据库架构和 DAO 模型（Dual-SQLite）

PKScope 严格区分不可变的静态特许经营参考数据和动态用户跟踪数据：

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

### 3.1 数据访问对象 (DAO)
 以前的整体 `DatabaseService` 作为一个干净的外观，并将所有查询委托给专门的 DAO：
- **`PokemonDao`**：处理针对 `pokedex.sqlite` 的所有读取操作。 封装 Pokémon、攻击、丝带、球、表格和闪亮锁的内存缓存。
- **`UserDexDao`**：负责 `user_data.sqlite`（`user_dexes`、`folders`、`folder_structure`、`user_pokemon`）中用户表的所有 CRUD 操作，包括孤儿表 记录清理。
- **`ShinyHuntDao`**：管理活动和存档的闪亮搜索、搜索阶段和增量反突变。
- **`CloudSyncDao`**：为 `exportCloudSyncData()` 和事务性 `mergeCloudSyncData()` 提供动态 `PRAGMA table_info` 列验证，以实现双向架构兼容性。
- **`DatabaseMigrator`**：封装架构迁移（v1 到 v30+）、索引生成（`ensureUserDataIndexes`、`ensureAppDatabaseIndexes`）和非破坏性降级处理程序。

### 3.2 可移植性和路径解析 (`DatabasePathHelper`)
根据存储库质量准则，数据库可移植地存储在 `database/` 子目录中，**从不**存储在用户的操作系统文档文件夹中：
- **开发环境（桌面）**：`<project_root>/database/`（通过是否存在检测到 `pubspec.yaml`).
- **发布/可移植可执行文件（桌面）**：`<exe_dir>/database/` 直接与应用程序二进制文件相邻。
- **只读回退**：如果执行目录受写保护（例如 `C:\Program Files`），则应用程序会自动回退到 `<application_support_dir>/database/`.
- **旧版迁移**：如果 Windows 文档文件夹中存在旧版数据库，`DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` 会透明地迁移它们，比较修改时间戳，并创建带时间戳的安全备份 (`.bak_<timestamp>`).
- **并行测试隔离**：在自动测试执行期间，`DatabasePathHelper` 隔离测试数据库 按进程 ID (`pokevault_test_dbs/proc_$pid`) 动态路径，以防止锁冲突和竞争条件。

---

## 4. 状态管理、封装和协调

### 4.1 使用 `UnmodifiableListView`
 进行状态封装 在 `DexProvider` 中，可变状态集合（`_userDexes`、`_folders`）是私有的。 公共 getter 返回只读且不可修改的视图 (`UnmodifiableListView`)。 状态突变仅通过专用域方法（`createUserDex`、`deleteFolder`、`updatePokemonStatus`）发生，防止副作用和不协调的内存突变。

### 4.2 `GoogleDriveSyncCoordinator`
云同步从 `DexProvider` 分离到自主 `GoogleDriveSyncCoordinator`:
- **去抖上传**：通过定时去抖器防止快速用户点击期间的 API 限制和远程竞争条件。
- **定期同步**：可配置后台计时器 从其他设备获取并应用更新。
- **生命周期刷新**：当应用暂停或暂停 (`AppLifecycleState.paused` / `inactive`) 时，未保留的更改将立即刷新到 Google 云端硬盘。
- **挂钩链**：预处理和后处理挂钩（`registerBeforeUploadHook`、`registerCloudDataMergedHook`）将状态同步从 网络通话。

---

## 5. 计算逻辑、分离和隔离安全

计算密集型操作已模块化并针对后台执行进行了强化 (`compute()`)：

1. **`DexBoxPacker`**:
 - 计算 Pokémon 列表到标准 30 槽 PC 盒子的分布 (`generateBoxesIsolateTask`).
 - 支持动态盒子布局（Kanto、Johto、Living Dex、Form Dex）.
2. **`DexEntryBuilder`**：
 - 在背景隔离区中预构建 `DexDisplayEntry` 视图模型 (`buildEntriesIsolateTask`).
3。 **`BoxSequenceCalculator`**：
 - 用于多拖动、槽交换、间隙闭合和跨框重定位的数学计算实用程序。
4。 **`IsolateTranslator`（i18n 桥）**：
 - 后台隔离缺少 Flutter UI 上下文 (`BuildContext`)。 `IsolateTranslator` 为区域、表单和框标题提供类型安全的字符串转换，而无需访问 UI 单例。

---

## 6. UI模块化&交互模型

用户界面被分解为模块化的子小部件：

### 6.1 `BoxActionDelegate` & `DexBoxView`
PC Box 视图 (`DexBoxView`) 通过 `BoxActionDelegate` 接口与业务逻辑解耦：
- `DexBoxHeader`：导航、框标题和完整性统计。
- `DexBoxGrid`：响应式 6x5 网格，具有自动视口约束大小。
- `DexBoxSlotItem`：带有精灵、类型标记、闪亮指示器和拖放反馈的单独 Pokémon 插槽。

### 6.2 模块化对话框和屏幕
- **Dex 完成卡**：分为 `CardAppearanceSection`、`CardTogglesSection`、`CardActionsBar` 和自定义画布画家（`CardPainterRenderer`、`CardPokemonMosaic`、`CardStatsSummary`）.
- **闪亮的狩猎模块**：分为`HuntCounterControls`（大显示屏、计数按钮）、`HuntOddsCard`（概率）和`HuntGameMethodSelector`（游戏版本和方法预设）。
- **主屏幕**：通过平滑的拖放重新排序与`HomeDexTreeView`解耦导航。

---

## 7. 离线数据库管道 (`tool/data_pipeline/`)

核心参考数据库 `assets/db/pokedex.sqlite` 通过 Python 管道进行编译：
- **All-in-One Runner**：`python tool/data_pipeline/run_pipeline.py` 确定性地执行整个管道（网页抓取、子模块同步、数据库构建、多语言填充、进化树、闪亮锁和 SQLite 索引优化）。
- **管道阶段**：
 1. `python update_data.py`：下载外部 wiki 转储、合法匹配球表，并更新 PokeAPI 子模块。
 2. `python tool/data_pipeline/build_database.py`：聚合所有源并创建 SQLite 数据库。
 3. `python tool/data_pipeline/update_pokemon_languages.py`：将所有 9 种特许语言的本地化物种名称同步到 `name_<lang>` columns.
 4. `python tool/data_pipeline/update_evolutions_db.py`：从原始 PokeAPI 记录中注入结构化进化链。
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`：集成用于特殊帽形式、角色扮演变体和游戏内交易的闪亮锁。
 6. `python tool/data_pipeline/optimize_databases.py`：构建覆盖索引，执行 `ANALYZE`，并通过 `VACUUM` 压缩存储。

详细的开发人员说明可在 [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.zh-hans.md) 中找到。

---

## 8. 多语言和翻译架构 (`tool/translate_all.py`)

PKScope v1.7.0 具有自动本地化和文档管道：

### 8.1 解耦语言选择
- **UI 语言 (`currentLanguage`)**：控制所有界面元素、菜单、对话框和设置（通过 `slang` 支持 13 种语言）。
- **神奇宝贝语言 (`pokemonLanguage`)**：独立于 UI 语言控制神奇宝贝名称、形态和标记 （例如带有英语或日语神奇宝贝名称的德语 UI）。 当设置为 `'auto'` 时，如果存在官方特许经营名称，它将遵循 UI 语言，回退到英语 (`resolveEffectivePokemonLanguage`)。

### 8.2 配置和代码生成
- **`lib/i18n/languages.json`**：所有受支持语言的中央 JSON 配置，包括 ISO 代码、标志、本机名称、特许经营状态 (`isPokemonFranchise`) 和俚语代码。
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**：从 `languages.json` 生成代码 通过 `translate_all.py`，为小部件和提供程序提供类型安全列表和查找方法。

### 8.3 自动翻译管道
- **多引擎级联**：自由翻译级联 (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) 以及可选的 DeepL API 支持 (`DEEPL_API_KEY`).
- **令牌和复数保护**：掩码俚语占位符 (`{name}`, `{count}`)、ICU 复数和换行符 (`\n`) 在传输前无损恢复。
- **MD5 缓存和防中毒**：在 `tool/.translation_cache.json` 中缓存翻译，并防止失败或相同的源字符串污染缓存条目。
- **`locales/` 文档同步**： Markdown 文档干净地保存在有组织的 `locales/` 目录中； 相关内部链接和语言切换横幅是动态重写的。

---

## 9. 质量保证和零容忍质量门

PKScope 通过测试驱动开发 (TDD) 和自动化质量关卡执行严格的质量标准：

- **自动化测试**：超过 **1,880 多个测试** (`flutter test`) 加上纯 Dart 工作区包测试（`pkscope_core`、`pkscope_cli`、`pkscope_tui` 中的 `dart test`），**100% 通过率**，加上独立的 Python 单元测试 (`test/tool/`).
- **静态分析**：所有工作区包中的 `flutter analyze` 和 `dart analyze --fatal-infos` 具有 **0 个错误、0 个警告和 0 个 lint**.
- **跨平台弹性**：极端屏幕尺寸（320x480 至 320x480）的边界应力测试 4K）、终端缓冲区大小（40x12 至 160x50）、快速手势取消和运行时语言/样式切换。
- **GitHub Actions CI**：在每个提交和拉取请求上执行自动 CI 质量门 (`.github/workflows/ci.yml`)。

---

## 10.Dart Pub 工作区、CLI、TUI 和本地 Live-API (`v1.7.0+`)

为了在 Flutter GUI、原生 CLI 和多风格 TUI 上实现**单一事实来源**，PKScope 使用 Dart Pub 工作区：
- **`packages/pkscope_core`**（100% 纯 Dart）：Houses `AppIdentity`、`CliConfig`（具有别名冲突/循环验证）、域模型（`Pokemon`、 `UserDex`、`ShinyHunt`、`Ribbon`、`SpecialDexModels`)、`sqflite_common` 基于 DAO、`CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`)、`CoreCalculators`、 `CoreI18n`、`PathInstaller`、`ServerSessionStore`、`ApiEvent` 和 `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**：经过身份验证的环回 (`127.0.0.1`) HTTP + WebSocket 服务器在桌面 GUI 内运行，通过安全保护 每会话 256 位承载令牌 (`.runtime/server_session.json`)、严格的 WebSocket `Origin` 验证和显式选择加入 LAN 保护。
- **`packages/pkscope_cli`** (`pkscope`)：具有 `--json` 的跨平台本机 CLI (`dart build cli`)，交互式 `shell` REPL、自定义命令别名、`gui`/`tui` 启动器和 `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`)：具有 4 个可切换渲染配置文件的无闪烁双缓冲 ANSI 终端 UI （`modern`、`purist`、`classic`、`high-contrast`）、SGR 鼠标支持、可选的半块像素艺术以及通过 WebSocket `/ws` 或 SQLite `PRAGMA data_version` 轮询进行实时同步。

完整的用法和 API 详细信息记录在 [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
 中