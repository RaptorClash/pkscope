> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | **[🇯🇵 日本語](README.ja.md)** | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="PKScope ロゴ" />

# PKScope

**オフライン対応のポケモン図鑑、リビングデックス＆色違い探索トラッカー** *(旧 PokéVault)*<br />
Flutter と Dart で **Android、Windows、Linux、Web** に対応 — さらにネイティブ **CLI** & **ターミナル UI** を提供。

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 ライブ Web アプリを試す</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ 最新リリースをダウンロード</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 コミュニティディスカッション</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="PKScope 機能紹介" />

</div>

## ⚡ なぜPKScopeなのか？

| 機能 | PKScope | 一般的なウェブトラッカー |
| :--- | :---: | :---: |
| **完全オフライン優先 (SQLite)** | ✅ インターネットなしでも動作 | ❌ ブラウザ/サーバーが必要 |
| **広告・課金壁・必須アカウントなし** | ✅ オープンソース (GPL-3.0) | ⚠️ 広告対応やゲート付きが多い |
| **ライブOCR & エミュレーターLuaトラッキング** | ✅ デスクトップ、モバイルカメラ & Luaスクリプト対応 | ❌ 手動クリックのみ |
| **30スロットPCボックス & 履歴タイプ** | ✅ 地域/フォーム/世代に正確 | ⚠️ 基本的なチェックリストのみ |
| **色違い探索、出現率 & マッチングボール** | ✅ 組み込みカウンター、フェーズ & ガイド付き | ⚠️ 別途ツールが必要 |
| **ネイティブCLI & ターミナルUI** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ 利用不可 |
| **13 UI言語 + 9種族言語** | ✅ 独立した言語選択可能 | ⚠️ 通常は英語のみ |
| **オプションクラウド同期** | ✅ 直接Googleドライブにパッチマージ | ⚠️ ベンダー専用サーバー

## 📥 ダウンロード＆インストール（ユーザー向け）

最新の事前構築済みバイナリは **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** から入手可能です — コンパイルは不要です:

| プラットフォーム | ダウンロード | 説明 |
| :--- | :--- | :--- |
| **🌐 Webアプリ** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | ブラウザで即座にアクセス可能、インストール不要 |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | APKを直接Androidにダウンロードしてインストール |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | `pkscope.exe` を抽出して実行 |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | AppImageを実行可能にして (`chmod +x`) 起動 |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Windowsのスタンドアロン `.zip` とLinuxの `.tar.gz` バンドル |

## ✨ 特徴

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 スクリーンショット

<!-- PKSCOPE:SCREENSHOTS:START -->

| ホーム & ネストされたフォルダ | PC ボックスビュー (30スロット) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| ポケモンの詳細と一致するボール | キラ色ハントトラッカー |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| デスクトップOCRトラッカー（Windows / Linux） | モバイルカメラOCRスキャナー（Android） |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>その他のビュー (ボックス編集、ボックス管理、リストビュー、Dex 作成、新しいシャイニーハント、マルチハント、ターミナル UI、設定)</summary>

| ボックス編集と一括選択 | ボックス管理とグリッドサイズ |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| リストビュー | デックス作成とフィルター |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| 新しい色違いハントを開始 | マルチハントダッシュボード |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| ターミナルUI (pkscope-tui) | 設定と同期 |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</詳細>

<!-- PKSCOPE:SCREENSHOTS:END -->

> スクリーンショットは、`python tool/generate_screenshots.py` を使用して13のすべての言語で再生成できます。

## 🚀 始めに（開発者向け）

### 前提条件
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (安定したチャネル)
* Dart SDK (Flutter にバンドルされている)
* Python 3.10+ (データベース生成、変換、およびスクリーンショット スクリプト用)

### セットアップ
1. リポジトリのクローン:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. 依存関係のインストール:
   ```bash
   flutter pub get
   ```
3. *(オプション)* バンドルされた `assets/db/pokedex.sqlite` 参考データベースの再構築 (`--skip-download` は既存のローカルウェブダンプを再利用):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. アプリの起動:
   ```bash
   flutter run
   ```

## 🛠️ アプリを構築する

**Android (APK — 本番環境および並行開発):**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows / Linux / Web:**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Linux アプリイメージ:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**CLI および TUI バイナリ:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.ja.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ja.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ja.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.ja.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 貢献
不足している出会い場所、歴史的タイプの修正、マッチングボールの訂正、翻訳の改善は、Issues、Pull Requests、または[GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions)経由で歓迎します — データや翻訳レポートにはコーディングは必要ありません！

* 開始するには、[Contributing Guide (`CONTRIBUTING.md`)](../CONTRIBUTING.md) を読んでください。
* コードの貢献は、`flutter test` および `flutter analyze` チェックに合格した [`AGENTS.md`](../AGENTS.md) に従います。
* コミュニティ参加は、[Code of Conduct (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md) によって規定されています。
* セキュリティの問題は、[`SECURITY.md`](../SECURITY.md) に記載されている通り、非公開で報告してください。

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

完全なサードパーティの帰属およびライセンスの範囲については、[`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) を参照してください。

## 📄 ライセンス
* **ソースコード** (`lib/`, `packages/`, `tool/`): [GNU General Public License v3.0 (GPL-3.0)](../LICENSE) の下でライセンスされています。
* **データベース (`assets/db/pokedex.sqlite`)、サブモジュール & 外部データ参照**: 分割ライセンスされています — `GPL-3.0` コードとサードパーティ提供コンテンツ (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`) の正確な分離については [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) を参照してください。

**免責事項:** ポケモンおよび関連するすべての名前は、任天堂、Creatures Inc.、および GAME FREAK inc.の商標です。 PKScope は独立した非営利のファン プロジェクトであり、任天堂と提携または承認されていません。
