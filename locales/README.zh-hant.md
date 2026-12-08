# 🟣 PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | **[🇹🇼 繁體中文](README.zh-hant.md)** | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope**（前稱 *PokéVault*）是一款以離線為優先的寶可夢圖鑑、完美圖鑑與閃光捕捉追蹤器，使用 Flutter 和 Dart 為 Android、Windows、Linux 及網頁構建，同時提供原生 CLI 和終端使用者介面。

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 功能

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 截圖

<!-- PKSCOPE:SCREENSHOTS:START -->

| 主頁與資料夾 | PC 盒檢視 (30 格) |
| :---: | :---: |
| ![主頁與資料夾](../docs/screenshots/zh-hant/home.webp) | ![PC 盒檢視 (30 格)](../docs/screenshots/zh-hant/dex_box.webp) |

| 寶可夢詳情與配對球 | 閃光狩獵追蹤器 |
| :---: | :---: |
| ![寶可夢詳情與配對球](../docs/screenshots/zh-hant/pokemon_detail.webp) | ![閃光狩獵追蹤器](../docs/screenshots/zh-hant/shiny_hunts_overview.webp) |

| 桌面端 OCR 追蹤器 (Windows / Linux) | 行動端相機 OCR 掃描器 (Android) |
| :---: | :---: |
| ![桌面端 OCR 追蹤器 (Windows / Linux)](../docs/screenshots/zh-hant/ocr_desktop.webp) | ![行動端相機 OCR 掃描器 (Android)](../docs/screenshots/zh-hant/ocr_scanner.webp) |

<details>
<summary>更多檢視（盒子編輯、盒子管理、清單檢視、圖鑑建立、新增狩獵、多開面板、終端機 UI、設定）</summary>

| 盒子編輯與批次選取 | 盒子管理與網格大小 |
| :---: | :---: |
| ![盒子編輯與批次選取](../docs/screenshots/zh-hant/dex_edit.webp) | ![盒子管理與網格大小](../docs/screenshots/zh-hant/box_manage.webp) |

| 清單檢視 | 圖鑑建立與篩選 |
| :---: | :---: |
| ![清單檢視](../docs/screenshots/zh-hant/dex_list.webp) | ![圖鑑建立與篩選](../docs/screenshots/zh-hant/dex_creation.webp) |

| 新增閃光狩獵 | 多開閃光狩獵面板 |
| :---: | :---: |
| ![新增閃光狩獵](../docs/screenshots/zh-hant/shiny_hunt_create.webp) | ![多開閃光狩獵面板](../docs/screenshots/zh-hant/shiny_hunts_active.webp) |

| 終端機介面 (pkscope-tui) | 設定與雲端同步 |
| :---: | :---: |
| ![終端機介面 (pkscope-tui)](../docs/screenshots/zh-hant/tui.webp) | ![設定與雲端同步](../docs/screenshots/zh-hant/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 截圖可以使用 `python tool/generate_screenshots.py` 以所有 13 種語言重新生成。

## 🚀 開始使用

### 前置需求
* [Flutter SDK](https://docs.flutter.dev/get-started/install)（穩定版本）
* Dart SDK（隨 Flutter 捆綁提供）
* Python 3.10+（用於資料庫生成、翻譯及截圖腳本）

### 設置
1. 克隆倉庫：
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. 安裝依賴項：
   ```bash
   flutter pub get
   ```
3. *(可選)* 重新構建捆綁的 `assets/db/pokedex.sqlite` 參考資料庫（`--skip-download` 重用現有的本地網頁轉儲）：
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. 啟動應用程式：
   ```bash
   flutter run
   ```

## 🛠️ 建立應用程式

**Android（APK — 生產與並行開發）：**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows / Linux / 網頁：**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Linux AppImage:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**CLI & TUI 可執行檔:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.zh-hant.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.zh-hant.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.zh-hant.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.zh-hant.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 貢獻
歡迎透過 Issues 或 Pull Requests 提供缺失的遭遇地點、歷史類型修正和匹配球修正。程式碼貢獻遵循 [`AGENTS.md`](../AGENTS.md) 的工作流程，並通過 `flutter test` 和 `flutter analyze` 檢查。

## 🙏 致謝與資料來源
* [PokéAPI](https://pokeapi.co/): 基礎寶可夢資料、物種名稱、形態及美術資源。
* [Living Dex 社群資源](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): 區域 Living Dex 排序參考。
* [匹配精靈球指南](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): 精選匹配精靈球推薦。
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): 捕捉率與繁殖機制公式。

## 📄 授權
根據 [GNU 通用公共授權第 3.0 版 (GPL-3.0)](../LICENSE) 授權。

**免責聲明：** Pokémon 及所有相關名稱均為任天堂、Creatures Inc. 及 GAME FREAK inc. 的商標。PKScope 是一個獨立的非商業粉絲專案，與任天堂無關，也未經任天堂認可。
