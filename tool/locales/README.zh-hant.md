# 🛠️ PKScope 開發及維護工具

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | **[🇹🇼 繁體中文](README.zh-hant.md)** | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

此目錄包含用於開發、測試覆蓋率測量、離線數據管道、本地化、版本說明生成和版本管理的工具腳本及自動化工具。

---

## 📌 工具概覽

| Script / Tool | Language | Description |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python 3 | Automated version and build number management for `pubspec.yaml` and Git releases. |
| [`test_bump_version.py`](../test_bump_version.py) | Python 3 | Unit test suite for `bump_version.py` (SemVer validation, regex matching, CLI flags). |
| [`translate_all.py`](../translate_all.py) | Python 3 | Automated multi-engine translation pipeline for UI strings, Slang classes, and documentation in `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python 3 | Generates GitHub release notes in all 13 languages formatted into clean collapsible `<details>` dropdowns. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Runs tests with code coverage enabled and generates an LCOV report. |
| [`data_pipeline/`](../data_pipeline/locales/README.zh-hant.md) | Python 3 | Scrapers, JSON imports, and SQLite compilation pipeline for `pokedex.sqlite`. |

---

## 🌐 自動化翻譯流程（`translate_all.py`）

`translate_all.py` 腳本會同步並翻譯所有應用程式字串（`lib/i18n/strings_*.i18n.json`）、生成 Dart 語言註冊表（`lib/i18n/language_registry.g.dart`）、編譯 Slang 類別，並將 Markdown 文件翻譯到結構化的 `locales/` 子目錄中。

### Key Features:
* **Free Multi-Engine Cascade**: Automatically falls back across Bing $\rightarrow$ Google $\rightarrow$ MyMemory without requiring paid API keys.
* **Optional DeepL Support**: When the `DEEPL_API_KEY` environment variable is configured, DeepL is used as the primary engine.
* **Syntax & Placeholder Protection**: Safely masks Slang parameters (`{name}`, `{count}`), ICU plural blocks (`{count, plural, ...}`), and newlines (`\n`) so translation APIs don't corrupt runtime interpolation.
* **MD5 Cache with Anti-Poisoning**: Persists translations in `tool/.translation_cache.json`. Failed/unchanged source texts are never cached as valid target translations.
* **Request Batching**: Groups strings into chunks (default: 30) separated by delimiters to minimize HTTP requests and avoid rate limits (HTTP 429).
* **Flexible Source Language & Auto-Detection (`--source-lang`)**: Supports translating from English or German, and automatically detects (`auto`) whether English or German was more recently modified.
* **Markdown Link & Navigation Rewriting**: Automatically adjusts relative links between `locales/` subdirectories and parent folders, and builds top language navigation switchers.

### 常用 CLI 命令:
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

### 管線單元測試:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 多語言發行說明生成器（`translate_release_notes.py`）

`translate_release_notes.py` 腳本可將發行說明草稿翻譯成所有 13 種支援語言，並將它們整理成緊湊且可折疊的 GitHub `<details><summary>` 下拉選單：
- 標題置於頂端 (`# PKScope v...`)
- 清晰列出所有 13 種語言，同時顯示旗幟圖示
- 完全相容於 PKScope 的應用程式內更新工具 (`UpdateHelper.filterReleaseNotes`)

### 使用方法:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### 測試:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 發行版本更新工具（`bump_version.py`）

`bump_version.py` 腳本會讀取並更新 `pubspec.yaml` 中的應用程式版本，遵循 [Semantic Versioning (SemVer)](https://semver.org/)，同時自動遞增 Flutter 的內部建置號碼 (`+<build>`)。

### 1. 預演 / 預覽 (`--dry-run`)
檢查當前版本並顯示計劃中的變更而不修改任何文件：
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. 提升版本號（自動增加建置號）
```bash
python tool/bump_version.py 1.6.0
```

### 3. 指定自訂版本號（`--build`）
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. 自動創建 Git 提交與標籤 (`--commit` 與 `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. 執行 Bump 工具的單元測試
```bash
python tool/test_bump_version.py
```

---

## 📊 代碼覆蓋率 (`run_coverage.ps1`)

在 Windows/PowerShell 上，可以使用以下方式測量測試覆蓋率：
```powershell
.\tool\run_coverage.ps1
```
這會生成 `coverage/lcov.info` 以供進一步分析。
