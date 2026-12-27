> **Languages / Sprachen:** [🇩🇪 Deutsch](locales/README.de.md) | **[🇬🇧 English](README.md)** | [🇫🇷 Français](locales/README.fr.md) | [🇪🇸 Español](locales/README.es.md) | [🇮🇹 Italiano](locales/README.it.md) | [🇯🇵 日本語](locales/README.ja.md) | [🇰🇷 한국어](locales/README.ko.md) | [🇨🇳 简体中文](locales/README.zh-hans.md) | [🇹🇼 繁體中文](locales/README.zh-hant.md) | [🇵🇹 Português](locales/README.pt.md) | [🇳🇱 Nederlands](locales/README.nl.md) | [🇵🇱 Polski](locales/README.pl.md) | [🇷🇺 Русский](locales/README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="PKScope Logo" />

# PKScope

**Offline-first Pokédex, Living Dex & Shiny Hunt tracker** *(formerly PokéVault)*<br />
Built with Flutter & Dart for **Android, Windows, Linux, and Web** — plus a native **CLI** & **Terminal UI**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Try Live Web App</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Download Latest Release</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Community Discussions</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="PKScope Feature Showcase" />

</div>

## ⚡ Why PKScope?

| Capability | PKScope | Typical Web Trackers |
| :--- | :---: | :---: |
| **100% Offline-First (SQLite)** | ✅ Works anywhere without internet | ❌ Browser/server required |
| **No Ads, Paywalls or Mandatory Account** | ✅ Open Source (GPL-3.0) | ⚠️ Often ad-supported or gated |
| **Live OCR & Emulator Lua Tracking** | ✅ Desktop, Mobile Camera & Lua scripts | ❌ Manual clicking only |
| **30-Slot PC Box & Historical Types** | ✅ Regional/form/gen-accurate | ⚠️ Basic checklists |
| **Shiny Hunts, Odds & Matching Balls** | ✅ Built-in counters, phases & guides | ⚠️ Separate tools needed |
| **Native CLI & Terminal UI** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ Not available |
| **13 UI + 9 Species Languages** | ✅ Independent language selection | ⚠️ Usually English only |
| **Optional Cloud Sync** | ✅ Direct Google Drive patch-merge | ⚠️ Vendor-locked servers |

## 📥 Download & Install (For Users)

Grab the latest pre-built binaries from **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — no compilation required:

| Platform | Download | Notes |
| :--- | :--- | :--- |
| **🌐 Web App** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Instant access in your browser, no install needed |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Download and install the APK directly on Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Extract and run `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Make AppImage executable (`chmod +x`) and launch |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Standalone Windows `.zip` and Linux `.tar.gz` bundles |

## ✨ Features

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Screenshots

<!-- PKSCOPE:SCREENSHOTS:START -->

| Home & Nested Folders | PC Box View (30 Slots) |
| :---: | :---: |
| ![Home & Nested Folders](docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](docs/screenshots/en/dex_box.webp) |

| Pokémon Details & Matching Balls | Shiny Hunt Tracker |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](docs/screenshots/en/shiny_hunts_overview.webp) |

| Desktop OCR Tracker (Windows / Linux) | Mobile Camera OCR Scanner (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>More views (Box Edit, Box Management, List View, Dex Creation, New Shiny Hunt, Multi-Hunt, Terminal UI, Settings)</summary>

| Box Edit & Batch Selection | Box Management & Grid Size |
| :---: | :---: |
| ![Box Edit & Batch Selection](docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](docs/screenshots/en/box_manage.webp) |

| List View | Dex Creation & Filters |
| :---: | :---: |
| ![List View](docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](docs/screenshots/en/dex_creation.webp) |

| Start New Shiny Hunt | Multi-Hunt Dashboard |
| :---: | :---: |
| ![Start New Shiny Hunt](docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](docs/screenshots/en/shiny_hunts_active.webp) |

| Terminal UI (pkscope-tui) | Settings & Sync |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](docs/screenshots/en/tui.webp) | ![Settings & Sync](docs/screenshots/en/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots can be regenerated in all 13 languages using `python tool/generate_screenshots.py`.

## 🚀 Getting Started (For Developers)

### Prerequisites
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
* Dart SDK (bundled with Flutter)
* Python 3.10+ (for database generation, translation, and screenshot scripts)

### Setup
1. Repository clone:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Dependency installation:
   ```bash
   flutter pub get
   ```
3. *(Optional)* Bundled `assets/db/pokedex.sqlite` reference database rebuild (`--skip-download` reuses existing local web dumps):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. App launch:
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
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](docs/GIT_WORKFLOW_AND_RELEASES.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](tool/data_pipeline/README.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](tool/README.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Contributing
Missing encounter locations, historical type fixes, Matching Ball corrections, and translation improvements are welcome via Issues, Pull Requests, or [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — no coding required for data or translation reports!

* Read the [Contributing Guide (`CONTRIBUTING.md`)](CONTRIBUTING.md) to get started.
* Code contributions follow [`AGENTS.md`](AGENTS.md) with passing `flutter test` and `flutter analyze` checks.
* Community participation is governed by our [Code of Conduct (`CODE_OF_CONDUCT.md`)](CODE_OF_CONDUCT.md).
* Please report security issues privately as described in [`SECURITY.md`](SECURITY.md).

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

For complete third-party attribution and license boundaries, see [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md).

## 📄 License
* **Source code** (`lib/`, `packages/`, `tool/`): Licensed under the [GNU General Public License v3.0 (GPL-3.0)](LICENSE).
* **Database (`assets/db/pokedex.sqlite`), submodules & external data references**: Split-licensed — see [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) for the exact separation between `GPL-3.0` code and third-party attributed content (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`).

**Disclaimer:** Pokémon and all related names are trademarks of Nintendo, Creatures Inc., and GAME FREAK inc. PKScope is an independent, non-commercial fan project and is not affiliated with or endorsed by Nintendo.
