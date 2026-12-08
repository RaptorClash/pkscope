# PKScope アーキテクチャ＆システムドキュメント

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | **[🇯🇵 日本語](ARCHITECTURE.ja.md)** | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

このドキュメントは、**PKScope**（旧PokéVault）の技術アーキテクチャ、データの永続化、クラウド同期、モジュール化、コード標準について説明しています。開発者やAIアシスタントにとって、設計上の判断や拡張のための主要な参考資料として機能します。

---

## 1. 概要と技術スタック

PKScopeは、ポケモンコレクター向けのクロスプラットフォーム補助アプリです（リビングデックス、フォルム、色違い、リボン＆マーク、色違い狩り）。

- **フレームワーク**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **ターゲット プラットフォーム**: Windows (デスクトップ)、Android、iOS、macOS、Linux、Web
- **状態管理**: [プロバイダー](https://pub.dev/packages/provider) 厳密な状態カプセル化 (`UnmodifiableListView`)
- ** ローカリゼーション (i18n) および多言語コア (v1.7.0)**:
 - タイプセーフ UI ローカリゼーション用の [スラング](https://pub.dev/packages/slang) (サポートされている 13 言語)
 - **アプリ UI 言語** (`currentLanguage`) と **Pokémon フランチャイズ言語** の完全な分離 (`pokemonLanguage`)
 - `lib/i18n/languages.json` およびコード生成された `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 による動的言語レジストリ - 9 つのフランチャイズ言語列 (`name_<lang>`) を持つ多言語 SQLite スキーマ `pokedex.sqlite`
 - MD5 キャッシュ、トークン マスキング、`locales/` ドキュメント同期、スラング コンパイルを特徴とする自動化されたマルチエンジン翻訳パイプライン (`tool/translate_all.py`)
 - UI に依存しない背景分離のための軽量ブリッジとしての `IsolateTranslator` (`compute()`)
- **永続性と DAO レイヤー**:
 - `sqflite` (Android/iOS)、`sqflite_common_ffi` (デスクトップ)、および `sqflite_common_ffi_web` (Web) 経由の SQLite 
 - 集中的なデータ アクセスにモジュール化 オブジェクト: `PokemonDao`、`UserDexDao`、`ShinyHuntDao`、`CloudSyncDao`、`DatabaseMigrator`
 - アプリケーション設定とオンボーディング状態の `shared_preferences`
- **クラウド同期**: Google Drive REST `googleapis` および `googleapis_auth` 経由の API v3 (AppData フォルダー)、専用の `GoogleDriveSyncCoordinator` によって調整

---

## 2. システムアーキテクチャ

以下の図は、PKScopeのレイヤードアーキテクチャ、デリゲートによるUIコンポーネントの分離、計算負荷の高いアイソレートタスクのオフロード、そしてモジュラーDAOデータベース層を可視化したものです。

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

## 3. データベースアーキテクチャとDAOモデル（デュアルSQLite）

PKScopeは、変更不可能な静的フランチャイズ参照データと動的なユーザートラッキングデータを厳密に区別します:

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

### 3.1 データ アクセス オブジェクト (DAO)
以前のモノリシック `DatabaseService` はクリーンなファサードとして機能し、すべてのクエリを特殊な DAO に委任します。
- **`PokemonDao`**: `pokedex.sqlite` に対するすべての読み取り操作を処理します。 ポケモン、攻撃、リボン、ボール、フォーム、光沢のあるロックのメモリ内キャッシュをカプセル化します。
- **`UserDexDao`**: `user_data.sqlite` (`user_dexes`、`folders`、`folder_structure`、 `user_pokemon`) (孤立レコードのクリーンアップを含む)。
- **`ShinyHuntDao`**: アクティブおよびアーカイブされた光沢のあるハント、ハンティング フェーズ、増分カウンターの変更を管理します。
- **`CloudSyncDao`**: `exportCloudSyncData()` およびトランザクション `mergeCloudSyncData()` を提供します。 双方向のスキーマ互換性のための動的な `PRAGMA table_info` 列検証を使用します。
- **`DatabaseMigrator`**: スキーマの移行 (v1 から v30+)、インデックスの生成 (`ensureUserDataIndexes`、`ensureAppDatabaseIndexes`)、および非破壊的なダウングレード ハンドラーをカプセル化します。

### 3.2 移植性とパス解決 (`DatabasePathHelper`)
リポジトリの品質ガイドラインに従って、データベースは `database/` サブディレクトリに移植可能に保存されます。ユーザーの OS ドキュメント フォルダーには**決して**ありません:
- **開発環境 (デスクトップ)**: `<project_root>/database/` (検出されました) `pubspec.yaml` の存在を介して)。
- **リリース/ポータブル実行可能ファイル (デスクトップ)**: `<exe_dir>/database/` はアプリケーション バイナリに直接隣接します。
- **読み取り専用フォールバック**: 実行ディレクトリが書き込み保護されている場合 (例: `C:\Program Files`)、アプリケーションは自動的にフォールバックします。 `<application_support_dir>/database/`.
- **レガシー移行**: Windows ドキュメント フォルダーにレガシー データベースが存在する場合、`DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` はそれらを透過的に移行し、変更タイムスタンプを比較し、タイムスタンプ付きの安全バックアップ (`.bak_<timestamp>`) を作成します。
- **並列テスト分離**: 自動テスト実行中に、 `DatabasePathHelper` は、プロセス ID (`pokevault_test_dbs/proc_$pid`) によってテスト データベース パスを動的に分離し、ロックの衝突や競合状態を防ぎます。

---

## 4. 状態管理、カプセル化、コーディネーション

### 4.1 `UnmodifiableListView`
 `DexProvider` では、可変状態コレクション (`_userDexes`、`_folders`) はプライベートです。 パブリックゲッターは、読み取り専用の変更不可能なビュー (`UnmodifiableListView`) を返します。 状態の変更は専用のドメイン メソッド (`createUserDex`、`deleteFolder`、`updatePokemonStatus`) を通じてのみ発生し、副作用や調整されていないメモリ内変更を防ぎます。

### 4.2 `GoogleDriveSyncCoordinator`
クラウド同期は、`DexProvider` から自律的な `GoogleDriveSyncCoordinator`:
- **デバウンス アップロード**: 時限デバウンサーを介して、ユーザーの素早いクリック時の API スロットリングとリモート競合状態を防止します。
- **定期同期**: 他のデバイスから更新を取得して適用するための構成可能なバックグラウンド タイマー。
- **ライフサイクル フラッシュ**: アプリが一時停止または一時停止すると (`AppLifecycleState.paused` / `inactive`)、永続化されていない変更はすぐに Google ドライブにフラッシュされます。
- **フック チェーン**: 前処理フックと後処理フック (`registerBeforeUploadHook`、`registerCloudDataMergedHook`) 状態の同期をネットワーク呼び出しから切り離します。

---

## 5. 計算ロジック、分離およびアイソレートの安全性

計算量の多い操作はモジュール化され、バックグラウンドで実行できるように強化されています (`compute()`)。

1. **`DexBoxPacker`**:
 - 標準の 30 スロット PC ボックスへのポケモン リストの分布を計算します (`generateBoxesIsolateTask`)。
 - 動的なボックス レイアウトをサポートします (カント、ジョウト、リビング デックス、フォーム デックス)。
2。 **`DexEntryBuilder`**:
 - 背景分離領域 (`buildEntriesIsolateTask`) 内に `DexDisplayEntry` ビュー モデルを事前構築します。
3。 **`BoxSequenceCalculator`**:
 - マルチドラッグ、スロット スワップ、ギャップ クローズ、クロスボックス再配置のための数学的計算ユーティリティ。
4。 **`IsolateTranslator` (i18n Bridge)**:
 - バックグラウンド分離には Flutter UI コンテキストがありません (`BuildContext`)。 `IsolateTranslator` は、UI シングルトンにアクセスせずに、領域、フォーム、ボックス ヘッダーのタイプ セーフな文字列変換を提供します。

---

## 6. UIのモジュール化とインタラクションモデル

ユーザーインターフェイスはモジュール式のサブウィジェットに分解されます：

### 6.1 `BoxActionDelegate` および `DexBoxView`
PC ボックス ビュー (`DexBoxView`) は、`BoxActionDelegate` インターフェイスを介してビジネス ロジックから切り離されています:
- `DexBoxHeader`: ナビゲーション、ボックス タイトル、完全性 統計。
- `DexBoxGrid`: 自動ビューポート制約サイズ設定を備えた応答性の高い 6x5 グリッド。
- `DexBoxSlotItem`: スプライト、タイプ マーカー、光沢のあるインジケーター、ドラッグ アンド ドロップ フィードバックを備えた個別のポケモン スロット。

### 6.2 モジュール式ダイアログと画面
- **Dex 完了カード**: `CardAppearanceSection`、`CardTogglesSection`、`CardActionsBar`、およびカスタム キャンバス ペインター (`CardPainterRenderer`、`CardPokemonMosaic`、 `CardStatsSummary`).
- **シャイニー ハント モジュール**: `HuntCounterControls` (大型ディスプレイ、カウント ボタン)、`HuntOddsCard` (確率)、および `HuntGameMethodSelector` (ゲーム エディションとメソッド プリセット) に分割されます。
- **ホーム画面**: ナビゲーションは分離されています `HomeDexTreeView` によるスムーズなドラッグ アンド ドロップによる並べ替え。

---

## 7. オフライン データベース パイプライン (`tool/data_pipeline/`)

コア参照データベース `assets/db/pokedex.sqlite` は、Python パイプライン経由でコンパイルされます: 
- **オールインワン ランナー**: `python tool/data_pipeline/run_pipeline.py` は、パイプライン全体 (Web スクレイピング、サブモジュール同期、データベース構築、多言語作成、進化ツリー、光沢のあるロック、SQLite インデックス最適化) を決定的に実行します。
- **パイプライン ステージ**:
 1. `python update_data.py`: 外部 Wiki ダンプ、法的一致ボール シートをダウンロードし、PokeAPI サブモジュールを更新します。
 2. `python tool/data_pipeline/build_database.py`: すべてのソースを集約し、SQLite データベースを作成します。
 3. `python tool/data_pipeline/update_pokemon_languages.py`: 9 つのフランチャイズ言語すべてのローカライズされた種名を `name_<lang>` 列に同期します。
 4. `python tool/data_pipeline/update_evolutions_db.py`: 生の PokeAPI レコードから構造化された進化チェーンを挿入します。
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: 光沢のあるロックを統合します。 
 6. `python tool/data_pipeline/optimize_databases.py`: インデックスをカバーするものを構築し、`ANALYZE` を実行し、`VACUUM` を介してストレージを圧縮します。

詳細な開発者向けの指示は[tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.ja.md)にあります。

---

## 8. 多言語および翻訳アーキテクチャ (`tool/translate_all.py`)

PKScope v1.7.0 は、自動化されたローカリゼーションとドキュメントのパイプラインを備えています。

### 8.1 分離された言語選択
- **UI 言語 (`currentLanguage`)**: すべてのインターフェイス要素、メニュー、ダイアログ、設定を制御します (`slang` 経由で 13 の言語をサポート)。
- **ポケモン言語 (`pokemonLanguage`)**: ポケモンの名前、形、およびマークを制御します。 UI 言語とは独立しています (例: 英語または日本語のポケモン名を持つドイツ語の UI)。 `'auto'` に設定すると、公式フランチャイズ名が存在する場合は UI 言語に従い、英語 (`resolveEffectivePokemonLanguage`) に戻ります。

### 8.2 構成とコード生成
- **`lib/i18n/languages.json`**: ISO コード、フラグ、ネイティブ名、フランチャイズ ステータス (`isPokemonFranchise`)、スラング コードを含む、サポートされているすべての言語の中央 JSON 構成。
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: `translate_all.py` によって `languages.json` からコード生成され、ウィジェットとプロバイダーにタイプセーフなリストとルックアップ メソッドを提供します。

### 8.3 自動翻訳パイプライン
- **マルチエンジン カスケード**: オプションの DeepL API サポート (`DEEPL_API_KEY`) を備えた無料翻訳カスケード (Bing $\rightarrow$ Google $\rightarrow$ MyMemory)。
- **トークンと複数形の保護**: スラング プレースホルダーをマスク (`{name}`、`{count}`)、ICU 複数形、および改行 (`\n`) を送信前に保存し、後でロスレスで復元します。
- **MD5 キャッシュとアンチポイズニング**: 翻訳を `tool/.translation_cache.json` にキャッシュし、失敗したソース文字列または同一のソース文字列によるキャッシュのポイズニングを防ぎます。 エントリ.
- **`locales/` ドキュメントの同期**: マークダウン ドキュメントは、整理された `locales/` ディレクトリにクリーンに維持されます。 相対内部リンクと言語スイッチャーのバナーは動的に書き換えられます。

---

## 9. 品質保証とゼロトレランスの品質ゲート

PKScope は、テスト駆動開発 (TDD) と自動化された品質ゲートを通じて、厳格な品質基準を適用します。

- **自動テスト**: **1,880 以上のテスト** (`flutter test`) に加え、**100% の合格率**を誇る Pure-Dart ワークスペース パッケージ テスト (`pkscope_core`、`pkscope_cli`、`pkscope_tui` の `dart test`)、およびスタンドアロン Python 単体テスト (`test/tool/`).
- **静的分析**: `flutter analyze` および `dart analyze --fatal-infos` すべてのワークスペース パッケージで **0 エラー、0 警告、0 lints**。
- **クロスプラットフォームの回復力**: 極端な画面サイズに対する境界ストレス テスト (320x480 最大 4K)、ターミナル バッファ サイズ (40x12 最大 160x50)、素早いジェスチャ キャンセル、ランタイム言語/スタイルの切り替え。
- **GitHub Actions CI**: コミットおよびプル リクエストごとに実行される自動化された CI 品質ゲート (`.github/workflows/ci.yml`)。

---

## 10. Dart Pub ワークスペース、CLI、TUI、ローカル ライブ API (`v1.7.0+`)

Flutter GUI、ネイティブ CLI、およびマルチスタイル TUI 全体で **単一の真実の情報源** を実現するために、PKScope は Dart Pub ワークスペースを使用します:
- **`packages/pkscope_core`** (100% pure Dart): Houses `AppIdentity`、`CliConfig` (エイリアスの衝突/サイクル検証あり)、ドメイン モデル (`Pokemon`、`UserDex`、`ShinyHunt`、`Ribbon`、`SpecialDexModels`)、`sqflite_common` ベースの DAO、`CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`)、 `CoreCalculators`、`CoreI18n`、`PathInstaller`、`ServerSessionStore`、`ApiEvent`、および `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: 認証済みループバック (`127.0.0.1`) デスクトップ GUI 内で実行される HTTP + WebSocket サーバー。セッションごとの 256 ビット ベアラー トークン (`.runtime/server_session.json`)、厳格な WebSocket `Origin` 検証、および明示的なオプトイン LAN 保護で保護されています。
- **`packages/pkscope_cli`** (`pkscope`): `--json`、対話型 `shell` REPL、カスタム コマンド エイリアス、`gui`/`tui` ランチャーを備えたクロスプラットフォーム ネイティブ CLI (`dart build cli`)、および `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): 4 つの切り替え可能なレンダリング プロファイル (`modern`、`purist`、`classic`、 `high-contrast`)、SGR マウスのサポート、オプションのハーフブロック ピクセル アート、WebSocket `/ws` または SQLite `PRAGMA data_version` ポーリングによるライブ同期。

完全な使用法と API の詳細は、[docs/CLI_AND_API.md](../docs/CLI_AND_API.md) に文書化されています。
