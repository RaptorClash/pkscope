#🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | **[🇯🇵 日本語](README.ja.md)** | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (以前の *PokéVault*) は、ネイティブ CLI とターミナル UI とともに、Android、Windows、Linux、Web 用の Flutter と Dart で構築されたオフラインファーストのポケモン図鑑、リビング デックス、シャイニー ハント トラッカーです。

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 特徴

* **ポケモン図鑑とリビング図鑑の管理:** あらゆるゲーム、地域、世代、またはカスタム チャレンジのネストされたフォルダーに整理された複数のポケモン図鑑を維持します。
* **フォームと歴史的なタイプの追跡:** 地域のバリアント、メガシンカ、キョダイマックス、性別の違い、特殊なフォーム (アンノーン、ビビヨン、アルクレミーなど) を、古い地域の世代単位で正確な歴史的なタイプで追跡します。 Dexes.
* **PC ボックスとリスト ビュー:** ドラッグ アンド ドロップのカスタム ボックス編集とバッチ選択を使用して、30 スロットの PC ボックス グリッドまたは検索可能なリスト ビューでポケモンを整理します。
* **シャイニー ハントとメソッド ガイド:** 遭遇カウンター、リアルタイム オッズ計算、フェーズ ログ、AFK 対応タイマーを備えたマルチハント ダッシュボードで同時ハントを追跡します。 
* **計算機とカードの共有:** 世代を超えた捕獲率の計算 (*レジェンド: アルセウス* および *レジェンド: Z-A* を含む)、同上/ベビー パスを備えたマルチステップのシャイニー繁殖チェーン、合法的なモンスター ボールの推奨事項、およびエクスポート可能な高解像度 Dex Completion カード。
* **ライブ ゲーム トラッキング (OCR およびエミュレータ Lua):** デスクトップ ウィンドウ OCR トラッカー、モバイル カメラ OCR スキャナ (全画面、分割画面、PiP)、またはエミュレータ Lua スクリプトを使用して、遭遇と捕獲を自動的に追跡します。
* **CLI、ターミナル UI およびローカル ライブ API:** `pkscope` 経由で端末からポケモン図鑑やハントを制御します ( `--json`、REPL `shell`、および XLSX ワークブック エクスポート）または `pkscope-tui`（4 つの視覚スタイル、マウス サポート、オプションのピクセル スプライト、および 13 の言語）。 認証済みの REST/WebSocket API 経由で実行中のデスクトップ GUI にライブ接続するか、オフライン時は SQLite WAL 経由で直接接続します。
* **オフラインファースト ストレージとクラウド同期:** OTA データベースの増分更新、完全な SQLite/JSON/選択的 Dex バックアップとリカバリ、およびオプションの Google Drive 同期を使用して、`pokedex.sqlite` および `user_data.sqlite` で 100% ローカルで実行します。 フィールド レベルのパッチのマージ。
* **13 の UI 言語とカスタム テーマ:** 独立したポケモン種言語セレクター (9 つの公式フランチャイズ言語にわたる) とカスタマイズ可能なライト/ダーク カラー テーマを使用して、13 の UI 言語に翻訳されています。

## 📸 スクリーンショット

<!-- PKSCOPE:SCREENSHOTS:START -->

| ホーム＆フォルダ | PCボックス表示 |
| :---: | :---: |
| ![ホーム＆フォルダ](../docs/screenshots/ja/home.webp) | ![PCボックス表示](../docs/screenshots/ja/dex_box.webp) |

| ポケモン詳細 | マルチハント・ダッシュボード |
| :---: | :---: |
| ![ポケモン詳細](../docs/screenshots/ja/pokemon_detail.webp) | ![マルチハント・ダッシュボード](../docs/screenshots/ja/shiny_hunts_active.webp) |

| ライブOCRスキャナー | ターミナルUI (pkscope-tui) |
| :---: | :---: |
| ![ライブOCRスキャナー](../docs/screenshots/ja/ocr_scanner.webp) | ![ターミナルUI (pkscope-tui)](../docs/screenshots/ja/tui.webp) |

<details>
<summary>その他の画面 (ボックス編集・リスト表示・図鑑作成・色違いハント・設定)</summary>

| ボックス編集モード | リスト表示 |
| :---: | :---: |
| ![ボックス編集モード](../docs/screenshots/ja/dex_edit.webp) | ![リスト表示](../docs/screenshots/ja/dex_list.webp) |

| 図鑑作成＆フィルター | 色違いハント一覧 |
| :---: | :---: |
| ![図鑑作成＆フィルター](../docs/screenshots/ja/dex_creation.webp) | ![色違いハント一覧](../docs/screenshots/ja/shiny_hunts_overview.webp) |

| 設定＆同期 |
| :---: |
| ![設定＆同期](../docs/screenshots/ja/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> スクリーンショットは `python tool/generate_screenshots.py` を使用して13言語すべてで再生成できます。

## 🔄 移行メモ (PokéVault → PKScope)

**PokéVault** から **PKScope** への名前変更により、Android パッケージ ID は `com.raptorclash.pkscope` (およびサイドバイサイド開発ビルドの場合は `com.raptorclash.pkscope.dev`) に移動しました。 Android は新しいアプリケーション ID を別のアプリとして扱うため、次のようになります。

1. PKScope は、既存のデータを上書きすることなく、古い PokéVault リリースと一緒にクリーン インストールされます。
2。 ローカル データを手動で転送するには、PokéVault 設定で SQLite または JSON バックアップを作成し、PKScope.
3 内で復元します。 Google Drive Cloud Sync は引き続き「pokevault_sync.json」を使用するため、既存のクラウド バックアップはバージョン間で互換性を維持します。

## 🚀 はじめに

### 前提条件
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (安定したチャネル)
* Dart SDK (Flutter にバンドルされている)
* Python 3.10+ (データベース生成、変換、およびスクリーンショット スクリプト用)

###
1 をセットアップします。 リポジトリのクローンを作成します:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2。 Dart & Flutter ワークスペースの依存関係をインストールします:
 ```bash
   flutter pub get
   ```
3。 *(オプション)* バンドルされている `assets/db/pokedex.sqlite` 参照データベースを再構築します:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(ローカル Web ダンプがすでに存在する場合は `--skip-download` を渡します。)*
4。 アプリを実行します:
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 アーキテクチャとドキュメント
* [アーキテクチャ ガイド (`ARCHITECTURE.md`)](ARCHITECTURE.ja.md): 状態管理 (プロバイダー)、SQLite 永続性と移行、Google ドライブのパッチマージ同期、品質ゲート。
* [CLI、TUI およびローカル ライブ API ガイド] (`docs/CLI_AND_API.md`)](docs/CLI_AND_API.md): セキュリティ モデル、CLI コマンド (`pkscope`)、TUI ナビゲーションとスタイル (`pkscope-tui`)、および REST/WebSocket エンドポイント。
* [Lua エミュレータ トラッカー ガイド] (`docs/LUA_TRACKER_GUIDE.md`)](docs/LUA_TRACKER_GUIDE.md): mGBA / BizHawk / DeSmuME スクリプトを PKScope に接続する.
* [Git ワークフローとリリース パイプライン (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ja.md): 3 ブランチ フロー (`main`、`release/*`、`feature/*`)、CI チェック、およびマルチプラットフォーム リリース アーティファクト。
* [データベース ジェネレーター パイプライン (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ja.md): オフライン PokéAPI 解析、スクレイパー、インデックス、および SQLite 検証。
* [開発者およびリリース ツール (`tool/README.md`)](../tool/locales/README.ja.md): バージョン バンピング (`bump_version.py`)、翻訳同期 (`translate_all.py`)、およびスクリーンショットの自動化 (`generate_screenshots.py`)。

## 🤝 投稿
エンカウントの場所の欠落、履歴タイプの間違い、またはマッチング ボールの修正は、問題またはプル リクエストを通じていつでも歓迎されます。 コードを変更する場合は、[`AGENTS.md`](../AGENTS.md) のリポジトリ ワークフローに従い、`flutter test` と `flutter Analysis` が警告なしでパスすることを確認してください。

## 🙏 クレジットとデータ ソース
* [PokéAPI](https://pokeapi.co/): ポケモンの基本データ、種名、フォーム、アートワーク アセット。
* [Living Dex コミュニティ リソース](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnyearpnNti4a8W-v): Regional Living Dex 注文の参照。
* [マッチング ボール ガイド](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): 厳選されたマッチング ボール 推奨事項。
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): 捕獲率と繁殖メカニズムの公式。

## 📄 License
 [GNU General Public License v3.0 (GPL-3.0)](../LICENSE) に基づいてライセンスされています。

**免責事項:** ポケモンおよび関連するすべての名前は、任天堂、Creatures Inc.、および GAME FREAK inc.の商標です。 PKScope は独立した非営利のファン プロジェクトであり、任天堂と提携または承認されていません。
