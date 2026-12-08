# 🟣 PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | **[🇹🇼 繁體中文](README.zh-hant.md)** | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope**（前稱 *PokéVault*）是一款以離線為優先的寶可夢圖鑑、完美圖鑑與閃光捕捉追蹤器，使用 Flutter 和 Dart 為 Android、Windows、Linux 及網頁構建，同時提供原生 CLI 和終端使用者介面。

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ 功能

* **Pokédex 與 Living Dex 管理：** 將任意遊戲、地區、世代或自訂挑戰的多個圖鑑整理於巢狀資料夾中。
* **形態與歷史屬性追蹤：** 追蹤地區形態、Mega 進化、超極巨化、性別差異及特殊形態（未知圖騰、彩粉蝶、霜奶仙等），並在舊版地區圖鑑中顯示符合世代的歷史屬性。
* **電腦盒與清單檢視：** 在 30 格電腦盒網格或可搜尋的清單檢視中管理寶可夢，支援拖放編輯自訂盒子與批次選取。
* **閃光狩獵與方法指南：** 在多開狩獵面板同時追蹤多個狩獵進度，支援遭遇計數器、即時機率計算、階段紀錄、支援 AFK 暫停的計時器、按世代與版本篩選的方法及詳細攻略。
* **計算器與分享卡：** 計算跨世代捕獲率（包含《阿爾宙斯》與《傳說 Z-A》）、含百變怪／幼年寶可夢路徑的多步驟閃光孵蛋連鎖、合法精靈球推薦，並匯出高解析度圖鑑完成分享卡。
* **即時遊戲追蹤（OCR 與模擬器 Lua）：** 透過桌面視窗 OCR 追蹤器、行動端相機 OCR 掃描器（全螢幕、分割畫面與子母畫面 PiP）或模擬器 Lua 腳本自動記錄遭遇與捕獲。
* **CLI、終端機介面與本地 Live-API：** 透過 `pkscope`（支援 `--json`、REPL `shell` 與 XLSX 工作簿匯出）或 `pkscope-tui`（4 種視覺風格、滑鼠支援、可選像素精靈與 13 種語言）從終端機控制圖鑑與狩獵。可透過驗證的 REST/WebSocket API 即時連線至執行中的桌面版 GUI，或在離線時直接透過 SQLite WAL 存取。
* **離線優先儲存與雲端同步：** 100% 本地運行於 `pokedex.sqlite` 與 `user_data.sqlite`，支援增量 OTA 資料庫更新、完整 SQLite／JSON／選擇性圖鑑備份與還原，以及基於欄位級 Patch 合併的選用 Google 雲端硬碟同步。
* **13 種介面語言與自訂主題：** 支援 13 種介面語言與獨立的寶可夢官方語言選擇（涵蓋 9 種官方譯名語言），並提供可自訂的淺色／深色色彩主題。

## 📸 截圖

<!-- PKSCOPE:SCREENSHOTS:START -->

| 主頁與資料夾 | PC 盒檢視 |
| :---: | :---: |
| ![主頁與資料夾](../docs/screenshots/zh-hant/home.webp) | ![PC 盒檢視](../docs/screenshots/zh-hant/dex_box.webp) |

| 寶可夢詳情 | 多開閃光狩獵面板 |
| :---: | :---: |
| ![寶可夢詳情](../docs/screenshots/zh-hant/pokemon_detail.webp) | ![多開閃光狩獵面板](../docs/screenshots/zh-hant/shiny_hunts_active.webp) |

| 即時 OCR 掃描器 | 終端機介面 (pkscope-tui) |
| :---: | :---: |
| ![即時 OCR 掃描器](../docs/screenshots/zh-hant/ocr_scanner.webp) | ![終端機介面 (pkscope-tui)](../docs/screenshots/zh-hant/tui.webp) |

<details>
<summary>更多檢視（盒子編輯模式、清單檢視、圖鑑建立、閃光狩獵中心、設定）</summary>

| 盒子編輯與批次操作 | 清單檢視 |
| :---: | :---: |
| ![盒子編輯與批次操作](../docs/screenshots/zh-hant/dex_edit.webp) | ![清單檢視](../docs/screenshots/zh-hant/dex_list.webp) |

| 圖鑑建立與篩選 | 閃光狩獵中心 |
| :---: | :---: |
| ![圖鑑建立與篩選](../docs/screenshots/zh-hant/dex_creation.webp) | ![閃光狩獵中心](../docs/screenshots/zh-hant/shiny_hunts_overview.webp) |

| 設定與雲端同步 |
| :---: |
| ![設定與雲端同步](../docs/screenshots/zh-hant/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> 可使用 `python tool/generate_screenshots.py` 重新產生所有 13 種語言的截圖。

## 🔄 遷移註記 （PokéVault → PKScope）

隨著從 **PokéVault** 改名為 **PKScope**，Android 軟體包 ID 變更為 `com.raptorclash.pkscope`（開發版並行安裝則為 `com.raptorclash.pkscope.dev`）。因為 Android 將新的應用程式 ID 視為獨立的應用程式：

1. PKScope 可以與舊版 PokéVault 一起乾淨安裝，而不會覆蓋現有數據。
2. 若要手動傳輸本地數據，請在 PokéVault 設定中建立 SQLite 或 JSON 備份，然後在 PKScope 中還原它。
3. Google 雲端硬碟同步繼續使用 `pokevault_sync.json`，因此現有的雲端備份在各版本間仍然相容。

## 🚀 開始使用

### 前置需求
* [Flutter SDK](https://docs.flutter.dev/get-started/install)（穩定版本）
* Dart SDK（隨 Flutter 捆綁提供）
* Python 3.10+（用於資料庫生成、翻譯及截圖腳本）

### 安裝設定
1. 克隆存儲庫：
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. 安裝 Dart 與 Flutter 工作區依賴：
   ```bash
   flutter pub get
   ```
3. *(可選)* 重新構建打包的 `assets/db/pokedex.sqlite` 參考資料庫：
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
   *(如果本地網頁資料已存在，請傳入 `--skip-download`。)*
4. 運行應用程式：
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 架構與文件
* [架構指南 (`ARCHITECTURE.md`)](ARCHITECTURE.zh-hant.md): 狀態管理 (Provider)、SQLite 持久化與遷移、Google 雲端硬碟 Patch 合併同步及品質門檻。
* [CLI、TUI 與本地 Live-API 指南 (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): 安全模型、CLI 指令 (`pkscope`)、TUI 操作與風格 (`pkscope-tui`) 及 REST/WebSocket 端點。
* [Lua 模擬器追蹤器指南 (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): 將 mGBA / BizHawk / DeSmuME 腳本連線至 PKScope。
* [Git 工作流程與發佈管線 (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.zh-hant.md): 3 分支流程 (`main`、`release/*`、`feature/*`)、CI 檢查與多平台發佈產物。
* [資料庫產生管線 (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.zh-hant.md): 離線 PokéAPI 解析、資料抓取、索引與 SQLite 驗證。
* [開發與發佈工具 (`tool/README.md`)](../tool/locales/README.zh-hant.md): 版本更新 (`bump_version.py`)、翻譯同步 (`translate_all.py`) 與截圖自動化 (`generate_screenshots.py`)。

## 🤝 貢獻
缺少的遭遇地點、錯誤的歷史類型或匹配球修正，總是歡迎通過 Issues 或 Pull Requests 提出。對於代碼更改，請遵循 [`AGENTS.md`](../AGENTS.md) 中的倉庫工作流程，並確保 `flutter test` 和 `flutter analyze` 無警告通過。

## 🙏 致謝與資料來源
* [PokéAPI](https://pokeapi.co/): 基礎寶可夢資料、物種名稱、形態及美術資源。
* [Living Dex 社群資源](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): 區域 Living Dex 排序參考。
* [匹配精靈球指南](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): 精選匹配精靈球推薦。
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): 捕捉率與繁殖機制公式。

## 📄 授權
根據 [GNU 通用公共授權第 3.0 版 (GPL-3.0)](../LICENSE) 授權。

**免責聲明：** Pokémon 及所有相關名稱均為任天堂、Creatures Inc. 及 GAME FREAK inc. 的商標。PKScope 是一個獨立的非商業粉絲專案，與任天堂無關，也未經任天堂認可。
