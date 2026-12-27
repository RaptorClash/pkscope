> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | **[🇹🇼 繁體中文](README.zh-hant.md)** | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="PKScope 標誌" />

# PK範圍

**離線優先的寶可夢圖鑑、活躍 Dex 與閃光捕捉追蹤器** *(前稱 PokéVault)*<br />
使用 Flutter & Dart 建置，適用於 **Android、Windows、Linux 與 Web** — 另有原生 **CLI** 與 **終端使用者介面**。

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 試用線上 Web 應用</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ 下載最新版本</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 社群討論</strong></a>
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

## ⚡ 為什麼選擇 PKScope？

| 功能 | PKScope | 典型網頁追蹤器 |
| :--- | :---: | :---: |
| **完全離線優先（SQLite）** | ✅ 可在任何地方使用，無需網路 | ❌ 需要瀏覽器/伺服器 |
| **無廣告、無付費牆或強制帳號** | ✅ 開源 (GPL-3.0) | ⚠️ 通常有廣告支援或受限制 |
| **即時 OCR 與 Lua 模擬器追蹤** | ✅ 桌面、手機相機 & Lua 腳本 | ❌ 僅限手動點擊 |
| **30 插槽電腦盒 & 歷史類型** | ✅ 區域/形態/基因精確 | ⚠️ 基本清單檢查 |
| **閃光狩獵、機率 & 對應球** | ✅ 內建計數器、階段 & 指南 | ⚠️ 需要獨立工具 |
| **原生 CLI & 終端界面** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ 不可用 |
| **13 種 UI + 9 種寶可夢語言** | ✅ 可獨立選擇語言 | ⚠️ 通常僅有英文 |
| **可選雲端同步** | ✅ 直接 Google Drive 補丁合併 | ⚠️ 受限於廠商伺服器 |

## 📥 下載與安裝（給用戶用）

從 **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** 獲取最新的預建二進位檔 — 無需編譯：

| 平台 | 下載 | 注意事項 |
| :--- | :--- | :--- |
| **🌐 網頁應用程式** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | 直接在瀏覽器中即時使用，無需安裝 |
| **🤖 安卓** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | 直接在安卓上下載並安裝 APK |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | 解壓並運行 `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | 使 AppImage 可執行 (`chmod +x`) 並啟動 |
| **⌨️ 命令列介面 & 文字介面** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Windows 獨立 `.zip` 與 Linux `.tar.gz` 套件 |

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

| 主頁與巢狀資料夾 | 電腦盒檢視 (30 插槽) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| 寵物小精靈詳情與對應精靈球 | 閃光狩獵追蹤器 |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| 桌面 OCR 追蹤器 (Windows / Linux) | 行動相機 OCR 掃描器 (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>更多檢視（方塊編輯、方塊管理、列表檢視、Dex 創建、新的閃光捕捉、多重捕捉、終端介面、設定）</summary>

| 方框編輯 & 批量選擇 | 方框管理 & 網格大小 |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| 列表檢視 | 圖鑑創建 & 篩選器 |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| 開始新的閃亮搜尋 | 多重搜尋儀表板 |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| 終端機介面 (pkscope-tui) | 設定 & 同步 |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 截圖可以透過 `python tool/generate_screenshots.py` 在所有 13 種語言中重新生成。

## 🚀 開始使用（給開發者）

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
歡迎透過 Issues、Pull Requests 或 [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) 提供缺失的遭遇地點、歷史類型修正、匹配球修正以及翻譯改進——資料或翻譯報告不需要編碼！

* 閱讀 [貢獻指南 (`CONTRIBUTING.md`)](../CONTRIBUTING.md) 以開始。
* 代碼貢獻須遵循 [`AGENTS.md`](../AGENTS.md)，並通過 `flutter test` 及 `flutter analyze` 檢查。
* 社群參與受我們的 [行為準則 (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md) 管轄。
* 請按照 [`SECURITY.md`](../SECURITY.md) 的說明私下回報安全問題。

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

關於完整的第三方歸屬和許可範圍，請參見 [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md)。

## 📄 授權
* **原始程式碼** (`lib/`, `packages/`, `tool/`): 授權於 [GNU 通用公共授權第 3 版 (GPL-3.0)](../LICENSE).
* **資料庫 (`assets/db/pokedex.sqlite`)、子模組與外部資料參考**: 分裂授權 — 請參見 [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) 以了解 `GPL-3.0` 程式碼與第三方歸屬內容 (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`) 之間的完整區分。

**免責聲明：** Pokémon 及所有相關名稱均為任天堂、Creatures Inc. 及 GAME FREAK inc. 的商標。PKScope 是一個獨立的非商業粉絲專案，與任天堂無關，也未經任天堂認可。
