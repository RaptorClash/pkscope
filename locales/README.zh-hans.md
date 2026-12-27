> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | **[🇨🇳 简体中文](README.zh-hans.md)** | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="PKScope 标志" />

# PKScope

**离线优先的宝可梦图鉴、活跃宝可梦跟踪器及闪光宝可梦捕捉追踪器** *(前称 PokéVault)*<br />
使用 Flutter 和 Dart 构建，支持 **Android、Windows、Linux 和 Web** — 另有原生 **CLI** & **终端界面**。

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 试用在线 Web 应用</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ 下载最新版本</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 社区讨论</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="PKScope 功能展示" />

</div>

## ⚡ 为什么选择 PKScope？

| 功能 | PKScope | 典型网页追踪器 |
| :--- | :---: | :---: |
| **100% 离线优先 (SQLite)** | ✅ 在任何地方都能使用，无需互联网 | ❌ 需要浏览器/服务器 |
| **无广告、无付费墙或强制账户** | ✅ 开源 (GPL-3.0) | ⚠️ 通常有广告或受限制 |
| **实时 OCR & 模拟器 Lua 追踪** | ✅ 桌面、移动相机及 Lua 脚本 | ❌ 只能手动点击 |
| **30 插槽 PC 盒 & 历史类型** | ✅ 区域/形态/种类 精确 | ⚠️ 基础清单 |
| **闪光猎捕、概率 & 匹配球** | ✅ 内置计数器、阶段 & 指南 | ⚠️ 需要单独工具 |
| **原生 CLI & 终端界面** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ 不可用 |
| **13 种界面 + 9 种物种语言** | ✅ 独立语言选择 | ⚠️ 通常仅英文 |
| **可选云同步** | ✅ 直接 Google Drive 补丁合并 | ⚠️ 厂商锁定的服务器 |

## 📥 下载与安装（面向用户）

从 **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** 获取最新的预构建二进制文件 —— 无需编译：

| 平台 | 下载 | 备注 |
| :--- | :--- | :--- |
| **🌐 网页应用** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | 在浏览器中即时访问，无需安装 |
| **🤖 安卓** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | 直接在安卓上下载并安装 APK |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | 解压并运行 `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | 使 AppImage 可执行 (`chmod +x`) 并启动 |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | 独立的 Windows `.zip` 和 Linux `.tar.gz` 包

## ✨ 特点

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 截图

<!-- PKSCOPE:SCREENSHOTS:START -->

| 主页和嵌套文件夹 | 电脑箱视图（30 个槽位） |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| 宝可梦详情与匹配球 | 闪光捕猎追踪器 |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| 桌面 OCR 跟踪器（Windows / Linux） | 移动相机 OCR 扫描器（Android） |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>更多视图（框编辑、框管理、列表视图、Dex 创建、新闪亮狩猎、多重狩猎、终端 UI、设置）</summary>

| 盒子编辑与批量选择 | 盒子管理与网格大小 |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| 列表视图 | 德克斯创建与筛选 |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| 开始新的闪光猎捕 | 多猎捕仪表板 |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| 终端界面 (pkscope-tui) | 设置与同步 |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</详情>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 可以使用 `python tool/generate_screenshots.py` 以所有 13 种语言重新生成截图。

## 🚀 开始使用（面向开发者）

### 先决条件
* [Flutter SDK](https://docs.flutter.dev/get-started/install)（稳定通道）
* Dart SDK（与 Flutter 捆绑）
* Python 3.10+（用于数据库生成、翻译和屏幕截图脚本）

### 设置
1. 克隆仓库：
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. 安装依赖：
   ```bash
   flutter pub get
   ```
3. *(可选)* 重建捆绑的 `assets/db/pokedex.sqlite` 参考数据库 (`--skip-download` 重用现有本地网页转储)：
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. 启动应用：
   ```bash
   flutter run
   ```

## 🛠️ 构建应用程序

**Android（APK — 生产和并行开发）：**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows / Linux / Web：**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Linux 应用程序映像：**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**CLI 和 TUI 二进制文件：**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.zh-hans.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.zh-hans.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.zh-hans.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.zh-hans.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 贡献
欢迎通过 Issues、Pull Requests 或 [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) 提供缺失的遭遇地点、历史类型修正、匹配球修正和翻译改进——数据或翻译报告无需编码！

* 阅读 [贡献指南 (`CONTRIBUTING.md`)](../CONTRIBUTING.md) 以开始。
* 代码贡献应遵循 [`AGENTS.md`](../AGENTS.md)，并通过 `flutter test` 和 `flutter analyze` 检查。
* 社区参与遵循我们的 [行为准则 (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md)。
* 请按照 [`SECURITY.md`](../SECURITY.md) 所述私下报告安全问题。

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

有关完整的第三方归属和许可范围，请参见 [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md)。

## 📄 许可证
* **源代码** (`lib/`, `packages/`, `tool/`): 根据 [GNU 通用公共许可证 v3.0 (GPL-3.0)](../LICENSE) 许可。
* **数据库 (`assets/db/pokedex.sqlite`)、子模块及外部数据引用**：分许可——有关 `GPL-3.0` 代码和第三方归属内容 (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`) 之间的具体划分，请参见 [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md)。

**免责声明：** Pokémon 和所有相关名称是 Nintendo、Creatures Inc. 和 GAME FREAK inc. 的商标。 PKScope 是一个独立的非商业粉丝项目，不隶属于任天堂，也不受任天堂认可。
