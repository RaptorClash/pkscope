# 🛠️ PKScope 開発者およびメンテナンス ツール

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | **[🇯🇵 日本語](README.ja.md)** | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

このディレクトリには、開発、テスト カバレッジ測定、オフライン データ パイプライン、ローカリゼーション、リリース ノート生成、およびリリース管理のためのユーティリティ スクリプトと自動化ツールが含まれています。

---

## 📌 ツールの概要

| スクリプト / ツール | 言語 | 説明 |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python3 | `pubspec.yaml` および Git リリースのバージョンとビルド番号の自動管理。 |
| [`test_bump_version.py`](../test_bump_version.py) | Python3 | `bump_version.py` の単体テスト スイート (SemVer 検証、正規表現の一致、CLI フラグ)。 |
| [`translate_all.py`](../translate_all.py) | Python3 | `locales/` の UI 文字列、Slang クラス、ドキュメントの自動マルチエンジン翻訳パイプライン。 |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python3 | きれいに折りたためる `<details>` ドロップダウンにフォーマットされた GitHub リリース ノートを 13 言語すべてで生成します。 |
| [`run_coverage.ps1`](../run_coverage.ps1) | パワーシェル | コード カバレッジを有効にしてテストを実行し、LCOV レポートを生成します。 |
| [`data_pipeline/`](../data_pipeline/locales/README.ja.md) | Python3 | `pokedex.sqlite` のスクレーパー、JSON インポート、および SQLite コンパイル パイプライン。 |

---

## 🌐 自動翻訳パイプライン (`translate_all.py`)

`translate_all.py` スクリプトは、すべてのアプリケーション文字列 (`lib/i18n/strings_*.i18n.json`) を同期および変換し、Dart 言語レジストリ (`lib/i18n/language_registry.g.dart`) を生成し、Slang クラスをコンパイルし、マークダウン ドキュメントを構造化された `locales/` サブディレクトリに変換します。

### 主な機能:
* **無料マルチエンジン カスケード**: 有料 API キーを必要とせずに、Bing $\rightarrow$ Google $\rightarrow$ MyMemory に自動的にフォールバックします。
* **オプションの DeepL サポート**: `DEEPL_API_KEY` 環境変数が設定されている場合、DeepL がプライマリ エンジンとして使用されます。
* **構文と プレースホルダ保護**: Slang パラメータ (`{name}`、`{count}`)、ICU 複数ブロック (`{count, plural, ...}`)、および改行 (`\n`) を安全にマスクするため、翻訳 API がランタイム補間を破損しません。
* **アンチポイズニング付き MD5 キャッシュ**: 翻訳を保持します。 `tool/.translation_cache.json`。 失敗した/変更されていないソース テキストは、有効なターゲット翻訳としてキャッシュされることはありません。
* **リクエストのバッチ処理**: HTTP リクエストを最小限に抑え、レート制限 (HTTP 429) を回避するために、文字列を区切り文字で区切られたチャンク (デフォルト: 30) にグループ化します。
* **柔軟なソース言語と自動検出 (`--source-lang`)**: 次からの翻訳をサポートします。 英語またはドイツ語、および英語とドイツ語のどちらが最近変更されたかを自動的に検出 (`auto`) します。
* **マークダウン リンクとナビゲーションの書き換え**: `locales/` サブディレクトリと親フォルダー間の相対リンクを自動的に調整し、最上位の言語ナビゲーション スイッチャーを構築します。

### 一般的な CLI コマンド:
```bash
# Run full pipeline (UI strings + documentation + Slang compilation)
python tool/translate_all.py

# Dry run preview without making API calls or modifying files
python tool/translate_all.py --dry-run

# Only translate Flutter UI strings
python tool/translate_all.py --app-only

# Only translate documentation (with automatic source language detection)
python tool/translate_all.py --docs-only

# Translate documentation explicitly using English as source
python tool/translate_all.py --docs-only --source-lang en

# Translate only a specific language (e.g. French)
python tool/translate_all.py --lang fr

# Run with 4 concurrent worker threads
python tool/translate_all.py --workers 4
```

### パイプライン単体テスト:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 多言語リリース ノート ジェネレーター (`translate_release_notes.py`)

`translate_release_notes.py` スクリプトは、リリース ノートのドラフトをサポートされている 13 言語すべてに翻訳し、コンパクトで折りたたみ可能な GitHub に構造化します。 `<details><summary>` ドロップダウン:
- 上部のタイトル (`# PKScope v...`)
- フラグ アイコンで一度に表示される 13 言語すべてのクリーンなリスト
- PKScope のアプリ内アップデーター (`UpdateHelper.filterReleaseNotes`) と 100% 互換性があります。

### 使用法:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### テスト:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 バンプ ツールをリリース (`bump_version.py`)

`bump_version.py` スクリプトは、[セマンティック バージョニング (SemVer)](https://semver.org/) に準拠して `pubspec.yaml` のアプリケーション バージョンを読み取り、更新すると同時に、Flutter の内部ビルド番号 (`+<build>`) を自動的にインクリメントします。

### 1. ドライラン/プレビュー (`--dry-run`)
ファイルを変更せずに現在のバージョンを検査し、計画された変更を表示します:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. バージョンのバンプ（ビルド番号自動インクリメント）
```bash
python tool/bump_version.py 1.6.0
```

### 3. カスタム ビルド番号を指定します (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Git コミットとタグを自動的に作成する (`--commit` および `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. バンプツールのユニットテストの実行
```bash
python tool/test_bump_version.py
```

---

## 📊 コードカバレッジ (`run_coverage.ps1`)

Windows/PowerShell では、テストカバレッジを次の方法で測定できます:
```powershell
.\tool\run_coverage.ps1
```
これにより、さらに分析するための `coverage/lcov.info` が生成されます.
