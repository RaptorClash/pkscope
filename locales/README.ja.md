#🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | **[🇯🇵 日本語](README.ja.md)** | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (以前の *PokéVault*) は、ネイティブ CLI とターミナル UI とともに、Android、Windows、Linux、Web 用の Flutter と Dart で構築されたオフラインファーストのポケモン図鑑、リビング デックス、シャイニー ハント トラッカーです。

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 特徴

* **ポケモン図鑑とリビング図鑑の管理:** 個々のゲーム、地域、世代、またはカスタム チャレンジの入れ子になったフォルダー内のマルチ図鑑の組織。
* **フォームと歴史的タイプの追跡:** 古い地域の世代正確な歴史的タイプを含む、地域バリアント、メガシンカ、キョダイマックス、性差、特別なフォーム (アンノーン、ビビヨン、アルクレミーなど) のサポート Dexes.
* **PC ボックスとリスト ビュー:** インタラクティブな 30 スロットの PC ボックス グリッドと、ドラッグ アンド ドロップのカスタム ボックス編集とバッチ選択を備えた検索可能なリスト ビュー。
* **シャイニー ハントとメソッド ガイド:** エンカウンター カウンター、リアルタイム オッズ計算、フェーズ ログ、AFK 対応タイマー、生成/編集でフィルターされたメソッド、および ステップバイステップの狩猟ガイド。
* **計算機と共有カード:** 世代を超えた捕獲率計算機 (*レジェンド: アルセウス* および *レジェンド: Z-A* を含む)、同上/ベビー パスを備えたマルチステップのシャイニー繁殖チェーン、合法的なモンスター ボールの推奨事項、および高解像度の Dex 完了シェア カード。
* **ライブ ゲーム トラッキング (OCR およびエミュレーター Lua):** デスクトップ ウィンドウ OCR、モバイル カメラ OCR スキャナー (全画面、分割画面、PiP)、およびエミュレーター Lua スクリプトによる自動エンカウントとキャッチ検出。
* **CLI、ターミナル UI およびローカル ライブ API:** `pkscope` (`--json`、REPL `shell`、XLSX ワークブック エクスポート) による完全なターミナル自動化 `pkscope-tui` (4 つのビジュアル スタイル、マウス サポート、オプションのピクセル スプライト、および 13 の言語)、認証済み REST/WebSocket API 経由でライブ接続するか、オフライン時には SQLite WAL に直接接続します。
* **オフライン ファースト ストレージとクラウド同期:** OTA データベースの増分更新を備えた `pokedex.sqlite` および `user_data.sqlite` のローカル ストレージ、フル SQLite/JSON/選択的な Dex バックアップとリカバリ、およびフィールド レベルのパッチ マージを使用したオプションの Google ドライブ同期。
* **13 の UI 言語とカスタム テーマ:** 13 の UI 言語での完全なローカライゼーション、9 つの公式フランチャイズ言語にわたる独立したポケモン種言語セレクター、およびカスタマイズ可能なライト/ダーク カラー テーマ。

## 📸 スクリーンショット

<!-- PKSCOPE:SCREENSHOTS:START -->

| ホーム＆フォルダ | PCボックス表示 (30枠) |
| :---: | :---: |
| ![ホーム＆フォルダ](../docs/screenshots/ja/home.webp) | ![PCボックス表示 (30枠)](../docs/screenshots/ja/dex_box.webp) |

| ポケモン詳細＆オシャボ | 色違いハント・トラッカー |
| :---: | :---: |
| ![ポケモン詳細＆オシャボ](../docs/screenshots/ja/pokemon_detail.webp) | ![色違いハント・トラッカー](../docs/screenshots/ja/shiny_hunts_overview.webp) |

| デスクトップ OCR トラッカー (Windows / Linux) | モバイルカメラ OCR スキャナー (Android) |
| :---: | :---: |
| ![デスクトップ OCR トラッカー (Windows / Linux)](../docs/screenshots/ja/ocr_desktop.webp) | ![モバイルカメラ OCR スキャナー (Android)](../docs/screenshots/ja/ocr_scanner.webp) |

<details>
<summary>その他の画面 (ボックス編集・ボックス設定・リスト・図鑑作成・ハント作成・マルチハント・ターミナルUI・設定)</summary>

| ボックス編集＆一括選択 | ボックス管理＆グリッドサイズ |
| :---: | :---: |
| ![ボックス編集＆一括選択](../docs/screenshots/ja/dex_edit.webp) | ![ボックス管理＆グリッドサイズ](../docs/screenshots/ja/box_manage.webp) |

| リスト表示 | 図鑑作成＆フィルター |
| :---: | :---: |
| ![リスト表示](../docs/screenshots/ja/dex_list.webp) | ![図鑑作成＆フィルター](../docs/screenshots/ja/dex_creation.webp) |

| 新規色違いハント作成 | マルチハント・ダッシュボード |
| :---: | :---: |
| ![新規色違いハント作成](../docs/screenshots/ja/shiny_hunt_create.webp) | ![マルチハント・ダッシュボード](../docs/screenshots/ja/shiny_hunts_active.webp) |

| ターミナルUI (pkscope-tui) | 設定＆同期 |
| :---: | :---: |
| ![ターミナルUI (pkscope-tui)](../docs/screenshots/ja/tui.webp) | ![設定＆同期](../docs/screenshots/ja/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> `python tool/generate_screenshots.py` を使用して、13 言語すべてでスクリーンショットを再生成できます。

## 🚀 はじめに

### 前提条件
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (安定したチャネル)
* Dart SDK (Flutter にバンドルされている)
* Python 3.10+ (データベース生成、変換、およびスクリーンショット スクリプト用)

###
1 をセットアップします。 リポジトリ クローン:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2。 依存関係のインストール:
 ```bash
   flutter pub get
   ```
3。 *(オプション)* バンドルされた `assets/db/pokedex.sqlite` 参照データベースの再構築 (`--skip-download` は既存のローカル Web ダンプを再利用します):
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4。 アプリの起動:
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

## 📚 アーキテクチャとドキュメント
* [アーキテクチャ ガイド (`ARCHITECTURE.md`)](ARCHITECTURE.ja.md): 状態管理 (プロバイダー)、SQLite 永続性と移行、Google ドライブのパッチマージ同期、品質ゲート。
* [CLI、TUI およびローカル ライブ API ガイド] (`docs/CLI_AND_API.md`)](docs/CLI_AND_API.md): セキュリティ モデル、CLI コマンド (`pkscope`)、TUI ナビゲーションとスタイル (`pkscope-tui`)、および REST/WebSocket エンドポイント。
* [Lua エミュレータ トラッカー ガイド] (`docs/LUA_TRACKER_GUIDE.md`)](docs/LUA_TRACKER_GUIDE.md): mGBA / BizHawk / DeSmuME スクリプトを PKScope に接続する。
* [Git ワークフローとリリース パイプライン (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ja.md): 3 ブランチ フロー (`main`、`release/*`、`feature/*`)、CI チェック、およびマルチプラットフォーム リリース アーティファクト。
* [データベース ジェネレーター パイプライン (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ja.md): オフライン PokéAPI 解析、スクレイパー、インデックス、および SQLite 検証。
* [開発者およびリリース ツール (`tool/README.md`)](../tool/locales/README.ja.md): バージョン バンピング (`bump_version.py`)、翻訳同期 (`translate_all.py`)、およびスクリーンショット自動化 (`generate_screenshots.py`)。

## 🤝 貢献
エンカウントの場所の欠落、歴史的なタイプの修正、マッチングボールの修正は、問題またはプルリクエストを通じて歓迎されます。 コードの投稿は、[`AGENTS.md`](../AGENTS.md) のワークフローに従い、`flutter test` および `flutter analyze` チェックに合格します。

## 🙏 クレジットとデータ ソース
* [PokéAPI](https://pokeapi.co/): ポケモンの基本データ、種名、フォーム、アートワーク アセット。
* [Living Dex コミュニティ リソース](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnyearpnNti4a8W-v): Regional Living Dex 注文の参照。
* [マッチング ボール ガイド](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): 厳選されたマッチング ボール 推奨事項。
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): 捕獲率と繁殖メカニズムの公式。

## 📄 License
 [GNU General Public License v3.0 (GPL-3.0)](../LICENSE) に基づいてライセンスされています。

**免責事項:** ポケモンおよび関連するすべての名前は、任天堂、Creatures Inc.、および GAME FREAK inc.の商標です。 PKScope は独立した非営利のファン プロジェクトであり、任天堂と提携または承認されていません。
