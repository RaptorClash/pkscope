> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](Home-(DE))

# 🟣 Welcome to the PKScope Wiki

**PKScope** (formerly *PokéVault*) is an offline-first **Pokédex, Living Dex, and Shiny Hunt tracker** built with Flutter and Dart for **Android, Windows, Linux, and Web**, alongside a native **CLI** (`pkscope`) and **Terminal UI** (`pkscope-tui`).

| Home & Nested Folders | PC Box View (30 Slots) |
| :---: | :---: |
| ![Home & Nested Folders](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/dex_box.webp) |

---

## ✨ What PKScope Offers

* **Multi-Dex & Nested Folders:** Organize Living Dexes, Regional Dexes, Form Dexes, and custom challenges in nested folders.
* **30-Slot PC Box & List Views:** Drag-and-drop box editing, batch selection, custom box grid sizing, and generation-accurate historical types.
* **Shiny Hunt Dashboard & Calculators:** Multi-hunt encounter tracking, phase logging, AFK-aware timers, cross-generation Catch Rate & Shiny Breeding calculators, and legal Matching Ball recommendations.
* **Live Game Tracking:** Automatic detection via **Desktop Window OCR**, **Mobile Camera OCR** (fullscreen, split-screen, PiP), and **Emulator Lua scripts** (mGBA, BizHawk, DeSmuME for Gen 1–5).
* **CLI, TUI & Local Live API:** Full terminal automation with `pkscope` and `pkscope-tui` synced live via authenticated REST/WebSocket (`127.0.0.1:59123`) or SQLite WAL when offline.
* **Offline-First & Google Drive Sync:** Portable SQLite databases (`pokedex.sqlite`, `user_data.sqlite`), incremental OTA database updates, XLSX/JSON/SQLite backups, and optional Google Drive field-level patch-merge sync.
* **13 UI Languages & 9 Franchise Languages:** Independent selection of App UI language and Pokémon species language.

---

## 📚 Wiki Contents

| Guide | Description |
| :--- | :--- |
| [Installation & Setup](Installation-and-Setup) | Download packages for Android, Windows, Linux, Web, Headless CLI/TUI, and source builds |
| [Living Dex & PC Boxes](Living-Dex-and-Boxes) | Folders, custom Dex creation, PC boxes, forms, historical types, and Share Cards |
| [Shiny Hunting & Calculators](Shiny-Hunting-and-Calculators) | Multi-hunt tracking, phase logs, hunting guides, Catch Rate, Breeding & Odds calculators |
| [Live Tracking (OCR & Lua)](Live-Tracking-OCR-and-Lua) | Desktop & Mobile OCR scanners plus `tool/pkscope_tracker.lua` for Gen 1–5 emulators |
| [CLI, TUI & Local API](CLI-TUI-and-Local-API) | `pkscope` CLI commands, `pkscope-tui` profiles & shortcuts, REST/WebSocket security |
| [Backup & Cloud Sync](Backup-and-Cloud-Sync) | Portable `database/` folder, exports, OTA database updates, and Google Drive sync |
| [FAQ & Troubleshooting](FAQ-and-Troubleshooting) | Quick answers for OCR, Lua auth, sync, database paths, and Android flavors |
| [Contributing & Architecture](Contributing-and-Architecture) | Developer setup, TDD workflow, Dart workspace structure, and documentation links |
