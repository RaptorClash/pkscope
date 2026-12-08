# 🟣 PK范围

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | **[🇨🇳 简体中文](README.zh-hans.md)** | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope**（以前称为 *PokéVault*）是一款离线优先的 Pokédex、Living Dex 和 Shiny Hunt 跟踪器，使用 Flutter 和 Dart 构建，适用于 Android、Windows、Linux 和 Web，以及本机 CLI 和终端 UI。

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 特点

* ** Pokédex 和 Living Dex 管理：** 为任何游戏、地区、世代或自定义挑战维护在嵌套文件夹中组织的多个 Pokédex。
* **形态和历史类型跟踪：** 跟踪区域变体、Mega Evolutions、Gigantamax、性别差异和特殊形态（Unown、Vivillon、Alcremie 等），并在较旧的区域 Dex 中提供世代精确的历史类型。
* **PC 盒子和列表视图：** 通过拖放自定义盒子编辑和批量选择，在 30 槽 PC 盒子网格或可搜索列表视图中组织 Pokémon。
* **闪亮狩猎和方法指南：** 通过遇到计数器、实时赔率计算、阶段记录、AFK 感知计时器、生成/版本过滤方法和逐步狩猎，在多狩猎仪表板上跟踪同时狩猎 指南.
* **计算器和共享卡：**计算跨代捕获率（包括*传奇：阿尔宙斯*和*传奇：Z-A*）、具有 Ditto/Baby 路径的多步闪亮繁殖链、合法的精灵球推荐以及可导出的高分辨率 Dex 完成卡。
* **实时游戏跟踪（OCR 和模拟器 Lua）：** 跟踪遭遇和遭遇 使用桌面窗口 OCR 跟踪器、移动相机 OCR 扫描仪（全屏、分屏和画中画）或模拟器 Lua 脚本自动捕获。
* **CLI、终端 UI 和本地 Live-API：** 通过“pkscope”（使用“--json”、REPL“shell”和 XLSX 工作簿导出）或“pkscope-tui”（4 种视觉样式、鼠标支持、 可选的像素精灵和 13 种语言）。 通过经过身份验证的 REST/WebSocket API 或在离线时直接通过 SQLite WAL 实时连接到正在运行的桌面 GUI。
* **离线优先存储和云同步：** 在 `pokedex.sqlite` 和 `user_data.sqlite` 上本地运行 100%，具有增量 OTA 数据库更新、完整 SQLite/JSON/选择性 Dex 备份和恢复以及使用字段级补丁合并的可选 Google Drive 同步。
* **13 种 UI 语言和自定义主题：** 翻译成 13 种 UI 语言，具有独立的神奇宝贝物种语言选择器（跨 9 种官方特许经营语言）和可定制的浅色/深色主题。

## 📸 截图

<!-- PKSCOPE:SCREENSHOTS:START -->

| 主页与文件夹 | PC 盒视图 |
| :---: | :---: |
| ![主页与文件夹](../docs/screenshots/zh-hans/home.webp) | ![PC 盒视图](../docs/screenshots/zh-hans/dex_box.webp) |

| 宝可梦详情 | 多开闪光狩猎面板 |
| :---: | :---: |
| ![宝可梦详情](../docs/screenshots/zh-hans/pokemon_detail.webp) | ![多开闪光狩猎面板](../docs/screenshots/zh-hans/shiny_hunts_active.webp) |

| 实时 OCR 扫描器 | 终端界面 (pkscope-tui) |
| :---: | :---: |
| ![实时 OCR 扫描器](../docs/screenshots/zh-hans/ocr_scanner.webp) | ![终端界面 (pkscope-tui)](../docs/screenshots/zh-hans/tui.webp) |

<details>
<summary>更多视图（箱子编辑模式、列表视图、图鉴创建、闪光狩猎中心、设置）</summary>

| 箱子编辑与批量操作 | 列表视图 |
| :---: | :---: |
| ![箱子编辑与批量操作](../docs/screenshots/zh-hans/dex_edit.webp) | ![列表视图](../docs/screenshots/zh-hans/dex_list.webp) |

| 图鉴创建与筛选 | 闪光狩猎中心 |
| :---: | :---: |
| ![图鉴创建与筛选](../docs/screenshots/zh-hans/dex_creation.webp) | ![闪光狩猎中心](../docs/screenshots/zh-hans/shiny_hunts_overview.webp) |

| 设置与云同步 |
| :---: |
| ![设置与云同步](../docs/screenshots/zh-hans/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 截图可以使用 `python tool/generate_screenshots.py` 在所有 13 种语言中重新生成。

## 🔄 迁移说明 (PokéVault → PKScope)

从 **PokéVault** 重命名为 **PKScope** 后，Android 包 ID 移至“com.raptorclash.pkscope”（以及用于并行开发版本的“com.raptorclash.pkscope.dev”）。 因为 Android 将新的应用程序 ID 视为单独的应用程序：

1. PKScope 可以与旧版 PokéVault 一起干净地安装，而不会覆盖现有数据。
2。 要手动传输本地数据，请在 PokéVault 设置中创建 SQLite 或 JSON 备份，然后在 PKScope.
3 内恢复。 Google Drive Cloud Sync 继续使用“pokevault_sync.json”，因此现有的云备份在各个版本之间保持兼容。

## 🚀 开始使用

### 先决条件
* [Flutter SDK](https://docs.flutter.dev/get-started/install)（稳定通道）
* Dart SDK（与 Flutter 捆绑）
* Python 3.10+（用于数据库生成、翻译和屏幕截图脚本）

### 设置
1。 克隆存储库：
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2。 安装 Dart & Flutter 工作区依赖项：
 ```bash
   flutter pub get
   ```
3。 *（可选）* 重建捆绑的 `assets/db/pokedex.sqlite` 参考数据库：
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *（如果本地 Web 转储已存在，则传递 `--skip-download`。）*
4。 运行应用程序：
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 架构和文档
* [架构指南 (`ARCHITECTURE.md`)](ARCHITECTURE.zh-hans.md)：状态管理（提供程序）、SQLite 持久性和迁移、Google Drive 补丁合并同步和质量门。
* [CLI、TUI 和本地 Live-API 指南 (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md)：安全模型、CLI 命令 (`pkscope`)、TUI 导航和样式 (`pkscope-tui`) 以及 REST/WebSocket 端点。
* [Lua 模拟器跟踪器指南 (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md)：将 mGBA / BizHawk / DeSmuME 脚本连接到 PKScope.
* [Git 工作流程和发布管道 (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.zh-hans.md)：3 分支流程（`main`、`release/*`、`feature/*`）、CI 检查和多平台发布工件。
* [数据库生成器管道 (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.zh-hans.md)：离线 PokéAPI 解析、抓取工具、索引和 SQLite 验证。
* [开发者和发布工具 (`tool/README.md`)](../tool/locales/README.zh-hans.md)：版本提升 (`bump_version.py`)、翻译同步 (`translate_all.py`) 和屏幕截图自动化 （`generate_screenshots.py`）。

## 🤝 贡献
缺失的遭遇位置、错误的历史类型或匹配球修复始终欢迎通过问题或拉取请求。 对于代码更改，请遵循 [`AGENTS.md`](../AGENTS.md) 中的存储库工作流程，并确保 `flutter test` 和 `flutteranalysis` 通过且没有警告。

## 🙏 积分和数据源
* [PokéAPI](https://pokeapi.co/)：基本神奇宝贝数据、物种名称、形态和艺术品资产。
* [Living Dex 社区资源](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v)：区域 Living Dex 订单 参考文献.
* [匹配球指南](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959)：精选匹配球建议.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate)：捕获率和繁殖机制公式。

## 📄 许可证
根据 [GNU 通用公共许可证 v3.0 (GPL-3.0)]（许可证）获得许可。

**免责声明：** Pokémon 和所有相关名称是 Nintendo、Creatures Inc. 和 GAME FREAK inc. 的商标。 PKScope 是一个独立的非商业粉丝项目，不隶属于任天堂，也不受任天堂认可。
