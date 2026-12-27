> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | **[🇳🇱 Nederlands](README.nl.md)** | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="../assets/app_icon.png" width="96" alt="PKScope Logo" />

# PKScope

**Offline-first Pokédex, Living Dex & Shiny Hunt tracker** *(voorheen PokéVault)*<br />
Gemaakt met Flutter & Dart voor **Android, Windows, Linux en Web** — plus een native **CLI** & **Terminal UI**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Probeer de Live Web App</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Download de nieuwste release</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Community Discussies</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](../LICENSE)

<br />

<img src="../docs/demo_showcase.gif" width="800" alt="PKScope Functie Showcase" />

</div>

## ⚡ Waarom PKScope?

| Mogelijkheid | PKScope | Typische Web Trackers |
| :--- | :---: | :---: |
| **100% Offline-First (SQLite)** | ✅ Werkt overal zonder internet | ❌ Browser/server vereist |
| **Geen advertenties, betalingsmuren of verplicht account** | ✅ Open Source (GPL-3.0) | ⚠️ Vaak advertentie-ondersteund of afgeschermd |
| **Live OCR & Emulator Lua-tracking** | ✅ Desktop, mobiele camera & Lua-scripts | ❌ Alleen handmatige klikken |
| **30-slot PC Box & historische types** | ✅ Regionaal/form/gen-accuraat | ⚠️ Basischecklists |
| **Shiny Hunts, kansen & matchende ballen** | ✅ Ingebouwde tellers, fasen & gidsen | ⚠️ Losse tools nodig |
| **Native CLI & Terminal UI** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ Niet beschikbaar |
| **13 UI + 9 soorten talen** | ✅ Onafhankelijke taalkeuze | ⚠️ Meestal alleen Engels |
| **Optionele cloud-synchronisatie** | ✅ Directe Google Drive patch-merge | ⚠️ Server gebonden aan leverancier |

## 📥 Downloaden & Installeren (Voor Gebruikers)

Pak de nieuwste vooraf gebouwde binaire bestanden van **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — compilatie is niet nodig:

| Platform | Download | Aantekeningen |
| :--- | :--- | :--- |
| **🌐 Web App** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Directe toegang in je browser, geen installatie nodig |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Download en installeer de APK direct op Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Pak uit en voer `pkscope.exe` uit |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Maak AppImage uitvoerbaar (`chmod +x`) en start |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Standalone Windows `.zip` en Linux `.tar.gz` pakketten |

## ✨ Kenmerken

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Schermafbeeldingen

<!-- PKSCOPE:SCREENSHOTS:START -->

| Home & Mappen | PC-Boxweergave (30 vakken) |
| :---: | :---: |
| ![Home & Mappen](../docs/screenshots/nl/home.webp) | ![PC-Boxweergave (30 vakken)](../docs/screenshots/nl/dex_box.webp) |

| Pokémon-details & Matching Balls | Shiny Hunt Tracker |
| :---: | :---: |
| ![Pokémon-details & Matching Balls](../docs/screenshots/nl/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/nl/shiny_hunts_overview.webp) |

| Desktop OCR-tracker (Windows / Linux) | Mobiele Camera OCR-scanner (Android) |
| :---: | :---: |
| ![Desktop OCR-tracker (Windows / Linux)](../docs/screenshots/nl/ocr_desktop.webp) | ![Mobiele Camera OCR-scanner (Android)](../docs/screenshots/nl/ocr_scanner.webp) |

<details>
<summary>Meer weergaven (Box bewerken, Boxbeheer, Lijst, Dex maken, Nieuwe Hunt, Multi-Hunt, Terminal UI, Instellingen)</summary>

| Box bewerken & selectie | Boxbeheer & rastergrootte |
| :---: | :---: |
| ![Box bewerken & selectie](../docs/screenshots/nl/dex_edit.webp) | ![Boxbeheer & rastergrootte](../docs/screenshots/nl/box_manage.webp) |

| Lijstweergave | Dex maken & filters |
| :---: | :---: |
| ![Lijstweergave](../docs/screenshots/nl/dex_list.webp) | ![Dex maken & filters](../docs/screenshots/nl/dex_creation.webp) |

| Nieuwe Shiny Hunt starten | Multi-Hunt-dashboard |
| :---: | :---: |
| ![Nieuwe Shiny Hunt starten](../docs/screenshots/nl/shiny_hunt_create.webp) | ![Multi-Hunt-dashboard](../docs/screenshots/nl/shiny_hunts_active.webp) |

| Terminal-UI (pkscope-tui) | Instellingen & Sync |
| :---: | :---: |
| ![Terminal-UI (pkscope-tui)](../docs/screenshots/nl/tui.webp) | ![Instellingen & Sync](../docs/screenshots/nl/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots kunnen in alle 13 talen opnieuw worden gegenereerd met `python tool/generate_screenshots.py`.

## 🚀 Aan de slag (Voor ontwikkelaars)

### Vereisten
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stabiel kanaal)
* Dart SDK (gebundeld met Flutter)
* Python 3.10+ (voor databasegeneratie, vertaling en screenshotscripts)

### Setup
1. Repository klonen:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installatie van afhankelijkheden:
   ```bash
   flutter pub get
   ```
3. *(Optioneel)* Gecombineerde `assets/db/pokedex.sqlite` referentiedatabase opnieuw opbouwen (`--skip-download` hergebruikt bestaande lokale web dumps):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. App starten:
   ```bash
   flutter run
   ```

## 🛠️ De app bouwen

**Android (APK — Productie en side-by-side ontwikkelaar):**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows/Linux/Web:**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Linux AppAfbeelding:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**CLI & TUI binaire bestanden:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.nl.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.nl.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.nl.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.nl.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Bijdragen
Ontbrekende ontmoetingslocaties, historische typecorrecties, correcties van Matching Ball en vertaalverbeteringen zijn welkom via Issues, Pull Requests of [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — er is geen codering nodig voor gegevens- of vertaalrapporten!

* Lees de [Bijdragegids (`CONTRIBUTING.md`)](../CONTRIBUTING.md) om te beginnen.
* Codebijdragen volgen [`AGENTS.md`](../AGENTS.md) met geslaagde `flutter test` en `flutter analyze` controles.
* De deelname van de gemeenschap wordt gereguleerd door onze [Gedragscode (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Meld beveiligingsproblemen privé zoals beschreven in [`SECURITY.md`](../SECURITY.md).

## 🙏 Credits en gegevensbronnen
* [PokéAPI](https://pokeapi.co/): Basis Pokémon-gegevens, soortnamen, formulieren en illustraties.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regionale Living Dex-bestelling referenties.
* [Gids voor bijpassende ballen](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): samengestelde bijpassende bal aanbevelingen.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Formules voor vangstpercentage en fokmechanisme.

## 📄 Licentie
Gelicentieerd onder de [GNU General Public License v3.0 (GPL-3.0)](../LICENTIE).

**Disclaimer:** Pokémon en alle gerelateerde namen zijn handelsmerken van Nintendo, Creatures Inc. en GAME FREAK inc. PKScope is een onafhankelijk, niet-commercieel fanproject en is niet gelieerd aan of goedgekeurd door Nintendo.
