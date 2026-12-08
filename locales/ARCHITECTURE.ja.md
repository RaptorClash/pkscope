# PKScope アーキテクチャ＆システムドキュメント

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | **[🇯🇵 日本語](ARCHITECTURE.ja.md)** | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

このドキュメントは、**PKScope**（旧PokéVault）の技術アーキテクチャ、データの永続化、クラウド同期、モジュール化、コード標準について説明しています。開発者やAIアシスタントにとって、設計上の判断や拡張のための主要な参考資料として機能します。

---

## 1. 概要と技術スタック

PKScopeは、ポケモンコレクター向けのクロスプラットフォーム補助アプリです（リビングデックス、フォルム、色違い、リボン＆マーク、色違い狩り）。

- **フレームワーク**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **ターゲット プラットフォーム**: Windows (デスクトップ)、Android、iOS、macOS、Linux、Web
- **状態管理**: [プロバイダー](https://pub.dev/packages/provider) 厳密な状態カプセル化 (`UnmodifiableListView`) を備えた (`DexProvider`、`SettingsProvider`、`ShinyHuntProvider`、`TutorialProvider`、`ThemeProvider`)
- **ローカリゼーション (i18n) および多言語コア (v1.7.0)**:
 - [slang](https://pub.dev/packages/slang) タイプセーフ UI ローカリゼーション (サポートされる 13 言語)
 - **アプリ UI 言語** (`currentLanguage`) と **Pokémon Franchise Language** (`pokemonLanguage`)
 の完全な分離 - 動的言語レジストリ経由 `lib/i18n/messages.json` およびコード生成された `LanguageRegistry` (`lib/i18n/ language_registry.g.dart`)
 - `pokedex.sqlite` 内の 9 つのフランチャイズ言語列 (`name_<lang>`) を持つ多言語 SQLite スキーマ 
 - 自動マルチエンジン翻訳 MD5 キャッシュ、トークン マスキング、`locales/` ドキュメント同期、および Slang コンパイルを特徴とするパイプライン (`tool/translate_all.py`)
 - UI に依存しないバックグラウンド分離 (`compute()`) のための軽量ブリッジとしての `IsolateTranslator`
- **永続性と DAO レイヤー**:
 - `sqflite` (Android/iOS)、`sqflite_common_ffi` (デスクトップ)、および `sqflite_common_ffi_web` (Web) を介した SQLite
 - 焦点を絞ったデータ アクセス オブジェクトにモジュール化されています: `PokemonDao`、`UserDexDao`、`ShinyHuntDao`、`CloudSyncDao`、 `DatabaseMigrator`
 - アプリケーション設定およびオンボーディング状態の `shared_preferences`
- **クラウド同期**: 専用の `GoogleDriveSyncCoordinator` によって調整される、`googleapis` および `googleapis_auth` 経由の Google Drive REST API v3 (AppData フォルダー)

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
以前のモノリシック `DatabaseService` はクリーンなファサードとして機能し、すべてのクエリを特殊な DAO に委任します:
- **`PokemonDao`**: `pokedex.sqlite` に対するすべての読み取り操作を処理します。 ポケモン、攻撃、リボン、ボール、フォーム、光沢のあるロックのメモリ内キャッシュをカプセル化します。
- **`UserDexDao`**: 孤立したレコードを含む、`user_data.sqlite` (`user_dexes`、`folders`、`folder_struct`、`user_pokemon`) のユーザー テーブルに対するすべての CRUD 操作を担当します。 cleanup.
- **`ShinyHuntDao`**: アクティブおよびアーカイブされた光沢のあるハント、ハンティング フェーズ、および増分カウンターの変更を管理します。
- **`CloudSyncDao`**: 双方向スキーマの動的な `PRAGMA table_info` 列検証を備えた `exportCloudSyncData()` およびトランザクションの `mergeCloudSyncData()` を提供します 互換性.
- **`DatabaseMigrator`**: スキーマ移行 (v1 から v30+)、インデックス生成 (`ensureUserDataIndexes`、`ensureAppDatabaseIndexes`)、および非破壊的なダウングレード ハンドラーをカプセル化します。

### 3.2 移植性とパス解決 (`DatabasePathHelper`)
リポジトリの品質ガイドラインに従って、データベースは `database/` サブディレクトリに移植可能に保存されます。ユーザーの OS ドキュメント フォルダーには **決して**ありません:
- **開発環境 (デスクトップ)**: `<project_root>/database/` (の存在によって検出されます) `pubspec.yaml`).
- **リリース/ポータブル実行可能ファイル (デスクトップ)**: アプリケーション バイナリに直接隣接する `<exe_dir>/database/`。
- **読み取り専用フォールバック**: 実行ディレクトリが書き込み保護されている場合 (例: `C:\Program Files`)、アプリケーションは自動的にフォールバックします。 `<application_support_dir>/database/`.
- **レガシー移行**: Windows ドキュメント フォルダーにレガシー データベースが存在する場合、`DatabasePathHelper.mergeLegacyDocumentsDatabasesIfNeeded()` はそれらを透過的に移行し、変更タイムスタンプを比較し、タイムスタンプ付きの安全バックアップを作成します。 (`.bak_<timestamp>`).
- **並列テスト分離**: 自動テストの実行中、`DatabasePathHelper` はプロセス ID (`pokevault_test_dbs/proc_$pid`) によってテスト データベース パスを動的に分離し、ロックの衝突や競合状態を防ぎます。

---

## 4. 状態管理、カプセル化、コーディネーション

### 4.1 `UnmodifiableListView`による状態のカプセル化
`DexProvider`では、可変の状態コレクション（`_userDexes`、`_folders`）はプライベートです。パブリックゲッターは読み取り専用の変更不可ビュー（`UnmodifiableListView`）を返します。状態の変更は専用のドメインメソッド（`createUserDex`、`deleteFolder`、`updatePokemonStatus`）を通じてのみ行われ、副作用や無秩序なメモリ上の変更を防ぎます。

### 4.2 `GoogleDriveSyncCoordinator`

クラウド同期は`DexProvider`から分離され、自律的な`GoogleDriveSyncCoordinator`に移行されます：
- **デバウンスアップロード**：タイムデバウンサーを介して迅速なユーザークリック時のAPIスロットリングやリモート競合状態を防ぎます。
- **定期同期**：バックグラウンドタイマーを設定可能で、他のデバイスからの更新を取得して適用します。
- **ライフサイクルフラッシュ**：アプリが一時停止または中断（`AppLifecycleState.paused` / `inactive`）した際、永続化されていない変更は即座にGoogle Driveに書き込まれます。
- **フックチェーン**：プリおよびポストプロセスフック（`registerBeforeUploadHook`、`registerCloudDataMergedHook`）により、状態同期がネットワーキング呼び出しから分離されます。

---

## 5. 計算ロジック、分離およびアイソレートの安全性

計算集約型の操作はモジュール化され、バックグラウンド実行用に強化されます（`compute()`）:

1. **`DexBoxPacker`**:
   - ポケモンリストを標準の30スロットPCボックスに分配することを計算します（`generateBoxesIsolateTask`）。
   - カントー、ジョウト、リビングデックス、フォームデックスなどの動的なボックスレイアウトをサポートします。
2. **`DexEntryBuilder`**:
   - バックグラウンドアイソレート内で `DexDisplayEntry` ビューモデルを事前構築します（`buildEntriesIsolateTask`）。
3. **`BoxSequenceCalculator`**:
   - マルチドラッグ、スロット交換、ギャップ閉鎖、クロスボックスの移動に関する数学的計算ユーティリティです。
4. **`IsolateTranslator` (i18n ブリッジ)**:
   - バックグラウンドアイソレートにはFlutterのUIコンテキスト（`BuildContext`）がありません。`IsolateTranslator` はUIシングルトンにアクセスせずに、地域、フォーム、ボックスヘッダーの型安全な文字列翻訳を提供します。

---

## 6. UIのモジュール化とインタラクションモデル

ユーザーインターフェイスはモジュール式のサブウィジェットに分解されます：

### 6.1 `BoxActionDelegate` と `DexBoxView`
PCボックスビュー（`DexBoxView`）は、`BoxActionDelegate` インターフェースを通じてビジネスロジックから切り離されています：
- `DexBoxHeader`: ナビゲーション、ボックスのタイトル、完了状況の統計。
- `DexBoxGrid`: 自動ビューポート制約サイズ付きのレスポンシブ 6x5 グリッド。
- `DexBoxSlotItem`: スプライト、タイプマーカー、キラキラ表示、ドラッグアンドドロップのフィードバックを持つ個々のポケモンスロット。

### 6.2 モジュラーダイアログと画面
- **デックス完了カード**：`CardAppearanceSection`、`CardTogglesSection`、`CardActionsBar`、およびカスタムキャンバスペインター（`CardPainterRenderer`、`CardPokemonMosaic`、`CardStatsSummary`）に分割。
- **色違いハントモジュール**：`HuntCounterControls`（大きな表示、カウントボタン）、`HuntOddsCard`（確率）、および`HuntGameMethodSelector`（ゲーム版と方法のプリセット）に分解。
- **ホーム画面**：ナビゲーションは`HomeDexTreeView`から分離され、スムーズなドラッグアンドドロップによる並べ替えが可能。

---

## 7. オフラインデータベースパイプライン（`tool/data_pipeline/`）

コア参照データベース `assets/db/pokedex.sqlite` は Python パイプライン経由でコンパイルされます:
- **オールインワン ランナー**: `python tool/data_pipeline/run_pipeline.py` はパイプライン全体 (Web スクレイピング、サブモジュールの同期、データベースの構築、多言語の作成、進化ツリー、光沢のあるロック、SQLite インデックスの最適化) を実行します。 決定的に。
- **パイプライン ステージ**:
 1. `python update_data.py`: 外部 wiki ダンプ、法的一致ボール シートをダウンロードし、PokeAPI サブモジュールを更新します。
 2. `python tool/data_pipeline/build_database.py`: すべてのソースを集約し、SQLite を作成します database.
 3. `python tool/data_pipeline/update_pokemon_langages.py`: 9 つのフランチャイズ言語すべてのローカライズされた種の名前を `name_<lang>` 列に同期します。
 4. `python tool/data_pipeline/update_evolutions_db.py`: 生データから構造化された進化チェーンを挿入します。 PokeAPI レコード。
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: 特殊なキャップ フォーム、コスプレ バリアント、およびゲーム内トレード用の光沢のあるロックを統合します。
 6. `python tool/data_pipeline/optimize_databases.py`: インデックスをカバーするビルド、実行 「ANALYZE」、「VACUUM」を介してストレージを圧縮します。

詳細な開発者向けの指示は[tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.ja.md)にあります。

---

## 8. 多言語・翻訳アーキテクチャ（`tool/translate_all.py`）

PKScope v1.7.0 は、自動化されたローカリゼーションとドキュメントのパイプラインを備えています。

### 8.1 分離された言語選択
- **UI言語 (`currentLanguage`)**: すべてのインターフェース要素、メニュー、ダイアログ、設定を制御します（`slang` を使用して13言語に対応）。
- **ポケモン言語 (`pokemonLanguage`)**: UI言語とは独立して、ポケモンの名前、フォルム、マークを制御します（例: ドイツ語UIでもポケモン名を英語や日本語に設定可能）。`'auto'` に設定すると、公式のフランチャイズ名が存在する場合はUI言語に従い、存在しない場合は英語にフォールバックされます (`resolveEffectivePokemonLanguage`)。

### 8.2 設定とコード生成
- **`lib/i18n/languages.json`**: ISOコード、旗、ネイティブ名、フランチャイズステータス（`isPokemonFranchise`）およびスラングコードを含む、サポートされているすべての言語の中央JSON設定。
- **`LanguageRegistry`（`lib/i18n/language_registry.g.dart`）**: `translate_all.py`によって`languages.json`からコード生成され、ウィジェットやプロバイダー向けの型安全なリストと照会メソッドを提供。

### 8.3 Automated Translation Pipeline
- **Multi-Engine Cascade**: Free translation cascade (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) with optional DeepL API support (`DEEPL_API_KEY`).
- **Token & Plural Protection**: Masks Slang placeholders (`{name}`, `{count}`), ICU plurals, and newlines (`\n`) before transmission, restoring them losslessly afterwards.
- **MD5 Caching & Anti-Poisoning**: Caches translations in `tool/.translation_cache.json` and prevents failed or identical source strings from poisoning cache entries.
- **`locales/` Document 同期**: Markdown ドキュメントは、整理された `locales/` ディレクトリにきれいに維持されます。 相対内部リンクと言語スイッチャーのバナーは動的に書き換えられます。

---

## 9. 品質保証とゼロトレランスの品質ゲート

PKScope は、テスト駆動開発 (TDD) と自動化された品質ゲートを通じて、厳格な品質基準を適用します。

- **自動テスト**: **1,880 以上のテスト** (`flutter test`) に加え、**100% の合格率**を誇る純粋な Dart ワークスペース パッケージ テスト (`pkscope_core`、`pkscope_cli`、`pkscope_tui` の `dart test`)、さらにスタンドアロンの Python 単体テスト (`test/tool/`)。
- **静的 分析**: すべてのワークスペース パッケージにわたる「フラッター分析」および「dart 分析 --fatal-infos」。**エラー 0 件、警告 0 件、リント 0 件**。
- **クロスプラットフォームの回復力**: 極端な画面サイズ (320x480 最大 4K)、端末バッファ サイズ (40x12 最大 160x50) の境界ストレス テスト。 ジェスチャのキャンセル、およびランタイム言語/スタイルの切り替え。
- **GitHub Actions CI**: コミットおよびプル リクエストごとに実行される自動化された CI 品質ゲート (`.github/workflows/ci.yml`)。

---

## 10. Dart Pub ワークスペース、CLI、TUI、ローカル ライブ API (`v1.7.0+`)

Flutter GUI、ネイティブ CLI、およびマルチスタイル TUI 全体で **単一の真実の情報源** を実現するために、PKScope は Dart Pub ワークスペースを使用します:
- **`packages/pkscope_core`** (100% pure Dart): `AppIdentity`、`CliConfig` (エイリアスの衝突/サイクル検証付き)、ドメイン モデル (`Pokemon`、 `UserDex`、`ShinyHunt`、`Ribbon`、`SpecialDexModels`)、`sqflite_common` ベースの DAO、`CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`)、`CoreCalculators`、`CoreI18n`、`PathInstaller`、`ServerSessionStore`、`ApiEvent`、 
- **`lib/services/api/local_api_server.dart`**: 認証済みループバック (`127.0.0.1`) デスクトップ GUI 内で実行される HTTP + WebSocket サーバー。セッションごとの 256 ビット ベアラー トークン (`.runtime/server_session.json`)、厳密な WebSocket で保護されています。 `Origin` 検証、および明示的なオプトイン LAN 保護。
- **`packages/pkscope_cli`** (`pkscope`): `--json`、インタラクティブな `shell` REPL、カスタム コマンド エイリアス、`gui`/`tui` ランチャー、および `install-path` を備えたクロスプラットフォーム ネイティブ CLI (`dart build cli`)。
- **`packages/pkscope_tui`** (`pkscope-tui`): 4 つの切り替え可能なレンダリング プロファイル (`modern`、`purist`、`classic`、`high-contrast`)、SGR マウスのサポート、オプションのハーフブロック ピクセル アート、および WebSocket `/ws` または SQLite `PRAGMA data_version` を介したライブ同期を備えた、ちらつきのないダブルバッファーの ANSI ターミナル UI 投票。

完全な使用法と API の詳細は、[docs/CLI_AND_API.md](../docs/CLI_AND_API.md) に文書化されています。
