# 🛠️ PKScope 开发者和维护工具

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | **[🇨🇳 简体中文](README.zh-hans.md)** | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

该目录包含用于开发、测试覆盖率测量、离线数据管道、本地化、发行说明生成和发布管理的实用程序脚本和自动化工具。

---

## 📌 工具概述

| 脚本/工具| 语言 | 描述 |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python 3 | `pubspec.yaml` 和 Git 版本的自动版本和内部版本号管理。 |
| [`test_bump_version.py`](../test_bump_version.py) | Python 3 | `bump_version.py` 的单元测试套件（SemVer 验证、正则表达式匹配、CLI 标志）。 |
| [`translate_all.py`](../translate_all.py) | Python 3 | 用于 UI 字符串、俚语类和 `locales/` 中的文档的自动多引擎翻译管道。 |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python 3 | 生成所有 13 种语言的 GitHub 发行说明，并格式化为干净的可折叠 `<details>` 下拉列表。 |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | 在启用代码覆盖率的情况下运行测试并生成 LCOV 报告。 |
| [`data_pipeline/`](../data_pipeline/locales/README.zh-hans.md) | Python 3 | `pokedex.sqlite` 的抓取器、JSON 导入和 SQLite 编译管道。 |

---

## 🌐 自动翻译管道 (`translate_all.py`)

`translate_all.py` 脚本同步并翻译所有应用程序字符串 (`lib/i18n/strings_*.i18n.json`)，生成 Dart 语言注册表 (`lib/i18n/language_registry.g.dart`)，编译 Slang 类，并将 markdown 文档翻译到结构化的 `locales/` 子目录中。

### 主要功能：
* **免费多引擎级联**：自动回退到 Bing $\rightarrow$ Google $\rightarrow$ MyMemory，无需付费 API 密钥。
* **可选 DeepL 支持**：配置 `DEEPL_API_KEY` 环境变量时，DeepL 将用作主引擎。
* **语法和占位符保护**：安全屏蔽俚语参数 (`{name}`、`{count}`)、ICU 复数块 (`{count, plural, ...}`) 和换行符 (`\n`)，因此翻译 API 不会破坏运行时插值。
* **具有防中毒功能的 MD5 缓存**：在 `tool/.translation_cache.json` 中保留翻译。 失败/未更改的源文本永远不会缓存为有效的目标翻译。
* **请求批处理**：将字符串分组为由分隔符分隔的块（默认值：30），以最大限度地减少 HTTP 请求并避免速率限制 (HTTP 429)。
* **灵活的源语言和自动检测 (`--source-lang`)**：支持从英语或德语翻译，并自动检测 (`auto`) 最近修改了英语还是德语。
* **Markdown 链接和导航重写**：自动调整 `locales/` 子目录和父文件夹之间的相对链接，并构建顶级语言导航切换器。

### 常用 CLI 命令：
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

### 管道单元测试：
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 多语言发行说明生成器 (`translate_release_notes.py`)

`translate_release_notes.py` 脚本将发行说明草稿翻译为所有 13 种受支持的语言，并将其构建为紧凑、可折叠的 GitHub `<details><summary>` 下拉菜单：
- 顶部标题 (`# PKScope v...`)
- 使用标志图标一次性显示所有 13 种语言的清晰列表
- 100% 与 PKScope 兼容 应用内更新程序 (`UpdateHelper.filterReleaseNotes`)

### 用法：
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### 测试：
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 发布凹凸工具 (`bump_version.py`)

`bump_version.py` 脚本读取并更新 `pubspec.yaml` 中的应用程序版本，遵循[语义版本控制 (SemVer)](https://semver.org/)，同时自动增加 Flutter 的内部版本号 (`+<build>`)。

### 1. 试运行/预览 (`--dry-run`)
检查当前版本并显示计划的更改，而不修改任何文件：
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2.Bump版本（自动递增构建号）
```bash
python tool/bump_version.py 1.6.0
```

### 3. 指定自定义内部版本号 (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4.自动创建Git提交和标签(`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5.运行凸起Tool
```bash
python tool/test_bump_version.py
```单元测试

---

## 📊 代码覆盖率 (`run_coverage.ps1`)

在 Windows/PowerShell 上，可以使用以下方式测量测试覆盖率：
```powershell
.\tool\run_coverage.ps1
```
这将生成 `coverage/lcov.info` 以便进一步分析。
