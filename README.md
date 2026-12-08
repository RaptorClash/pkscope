# 🟣 PKScope

> **Languages:** [🇩🇪 Deutsch](locales/README.de.md) | **[🇬🇧 English](README.md)** | [🇫🇷 Français](locales/README.fr.md) | [🇪🇸 Español](locales/README.es.md) | [🇮🇹 Italiano](locales/README.it.md) | [🇯🇵 日本語](locales/README.ja.md) | [🇰🇷 한국어](locales/README.ko.md) | [🇨🇳 简体中文](locales/README.zh-hans.md) | [🇹🇼 繁體中文](locales/README.zh-hant.md) | [🇵🇹 Português](locales/README.pt.md) | [🇳🇱 Nederlands](locales/README.nl.md) | [🇵🇱 Polski](locales/README.pl.md) | [🇷🇺 Русский](locales/README.ru.md)

**PKScope** (formerly *PokéVault*) is an offline-first Pokédex, Living Dex, and Shiny Hunt tracker built with Flutter and Dart for Android, Windows, Linux, and Web, alongside a native CLI and Terminal UI.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Features

* **Pokédex & Living Dex Management:** Maintain multiple Pokédexes organized in nested folders for any game, region, generation, or custom challenge.
* **Form & Historical Type Tracking:** Track regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), with generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Organize Pokémon in a 30-slot PC Box grid or a searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Track simultaneous hunts on a multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Compute cross-generation catch rates (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and exportable high-resolution Dex Completion Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Track encounters and catches automatically using the Desktop Window OCR tracker, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), or emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Control Pokédexes and hunts from the terminal via `pkscope` (with `--json`, REPL `shell`, and XLSX workbook export) or `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages). Connects live to the running desktop GUI over an authenticated REST/WebSocket API or directly via SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Runs 100% locally on `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Translated into 13 UI languages with an independent Pokémon species language selector (across 9 official franchise languages) and customizable Light/Dark color themes.

## 📸 Screenshots

<!-- PKSCOPE:SCREENSHOTS:START -->

| Home & Folders | PC Box View |
| :---: | :---: |
| ![Home & Folders](docs/screenshots/en/home.webp) | ![PC Box View](docs/screenshots/en/dex_box.webp) |

| Pokémon Details | Multi-Hunt Dashboard |
| :---: | :---: |
| ![Pokémon Details](docs/screenshots/en/pokemon_detail.webp) | ![Multi-Hunt Dashboard](docs/screenshots/en/shiny_hunts_active.webp) |

| Live OCR Scanner | Terminal UI (pkscope-tui) |
| :---: | :---: |
| ![Live OCR Scanner](docs/screenshots/en/ocr_scanner.webp) | ![Terminal UI (pkscope-tui)](docs/screenshots/en/tui.webp) |

<details>
<summary>More views (Box Edit Mode, List View, Dex Creation, Shiny Hunts Hub, Settings)</summary>

| Box Edit & Batch Actions | List View |
| :---: | :---: |
| ![Box Edit & Batch Actions](docs/screenshots/en/dex_edit.webp) | ![List View](docs/screenshots/en/dex_list.webp) |

| Dex Creation & Filters | Shiny Hunts Hub |
| :---: | :---: |
| ![Dex Creation & Filters](docs/screenshots/en/dex_creation.webp) | ![Shiny Hunts Hub](docs/screenshots/en/shiny_hunts_overview.webp) |

| Settings & Sync |
| :---: |
| ![Settings & Sync](docs/screenshots/en/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots can be regenerated in all 13 languages using `python tool/generate_screenshots.py`.

## 🔄 Migration Note (PokéVault → PKScope)

With the rename from **PokéVault** to **PKScope**, the Android package ID moved to `com.raptorclash.pkscope` (and `com.raptorclash.pkscope.dev` for side-by-side dev builds). Because Android treats a new application ID as a separate app:

1. PKScope installs cleanly alongside older PokéVault releases without overwriting existing data.
2. To transfer local data manually, create a SQLite or JSON backup in PokéVault Settings and restore it inside PKScope.
3. Google Drive Cloud Sync continues using `pokevault_sync.json`, so existing cloud backups remain compatible across versions.

## 🚀 Getting Started

### Prerequisites
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
* Dart SDK (bundled with Flutter)
* Python 3.10+ (for database generation, translation, and screenshot scripts)

### Setup
1. Clone the repository:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Install Dart & Flutter workspace dependencies:
   ```bash
   flutter pub get
   ```
3. *(Optional)* Rebuild the bundled `assets/db/pokedex.sqlite` reference database:
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
   *(Pass `--skip-download` if local web dumps are already present.)*
4. Run the app:
   ```bash
   flutter run
   ```

## 🛠️ Building the App

**Android (APK — Production & Side-by-Side Dev):**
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

**Linux AppImage:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**CLI & TUI Binaries:**
```bash
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](docs/GIT_WORKFLOW_AND_RELEASES.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](tool/data_pipeline/README.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](tool/README.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Contributing
Missing encounter locations, wrong historical types, or Matching Ball fixes are always welcome via Issues or Pull Requests. For code changes, please follow the repository workflow in [`AGENTS.md`](AGENTS.md) and ensure `flutter test` and `flutter analyze` pass without warnings.

## 🙏 Credits & Data Sources
* [PokéAPI](https://pokeapi.co/): Base Pokémon data, species names, forms, and artwork assets.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regional Living Dex order references.
* [Matching Balls Guide](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Curated Matching Ball recommendations.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Capture rate and breeding mechanic formulas.

## 📄 License
Licensed under the [GNU General Public License v3.0 (GPL-3.0)](LICENSE).

**Disclaimer:** Pokémon and all related names are trademarks of Nintendo, Creatures Inc., and GAME FREAK inc. PKScope is an independent, non-commercial fan project and is not affiliated with or endorsed by Nintendo.
