> **Languages / Sprachen:** **[🇩🇪 Deutsch](README.de.md)** | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="PKScope-Logo" />

# PKScope

**Offline-first Pokédex, Living Dex & Shiny Hunt Tracker** *(ehemals PokéVault)*<br />
Erstellt mit Flutter & Dart für **Android, Windows, Linux und Web** — plus eine native **CLI** & **Terminal-Benutzeroberfläche**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Live-Web-App ausprobieren</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Neueste Version herunterladen</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Community-Diskussionen</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="PKScope Funktionsübersicht" />

</div>

## ⚡ Warum PKScope?

| Fähigkeit | PKScope | Typische Web-Tracker |
| :--- | :---: | :---: |
| **100% Offline-First (SQLite)** | ✅ Funktioniert überall ohne Internet | ❌ Browser/Server erforderlich |
| **Keine Werbung, Paywalls oder obligatorisches Konto** | ✅ Open Source (GPL-3.0) | ⚠️ Oft werbegestützt oder gesperrt |
| **Live-OCR & Emulator-Lua-Tracking** | ✅ Desktop, mobile Kamera & Lua-Skripte | ❌ Nur manuelles Klicken |
| **30-Slot-PC-Box & historische Typen** | ✅ Regional/form/gen-accurat | ⚠️ Basis-Checklisten |
| **Shiny Hunts, Wahrscheinlichkeiten & passende Bälle** | ✅ Eingebaute Zähler, Phasen & Guides | ⚠️ Separate Tools erforderlich |
| **Native CLI & Terminal-UI** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ Nicht verfügbar |
| **13 UI- + 9 Arten-Sprachen** | ✅ Unabhängige Sprachauswahl | ⚠️ Meist nur Englisch |
| **Optionale Cloud-Synchronisation** | ✅ Direkte Google-Drive-Patch-Zusammenführung | ⚠️ Anbietergebundene Server |

## 📥 Herunterladen & Installieren (Für Benutzer)

Lade die neuesten vorgefertigten Binärdateien von **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** herunter — keine Kompilierung erforderlich:

| Plattform | Download | Hinweise |
| :--- | :--- | :--- |
| **🌐 Web-App** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Sofortiger Zugriff im Browser, keine Installation erforderlich |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | APK direkt auf Android herunterladen und installieren |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | `pkscope.exe` extrahieren und ausführen |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | AppImage ausführbar machen (`chmod +x`) und starten |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Eigenständige Windows `.zip` und Linux `.tar.gz` Pakete |

## ✨ Funktionen

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Bildschirmfotos

<!-- PKSCOPE:SCREENSHOTS:START -->

| Startseite & Verschachtelte Ordner | PC-Box-Ansicht (30 Slots) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| Pokémon-Details & passende Bälle | Shiny-Jagd-Tracker |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| Desktop OCR Tracker (Windows / Linux) | Mobiler Kamera-OCR-Scanner (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>Weitere Ansichten (Box-Bearbeitung, Box-Verwaltung, Listenansicht, Dex-Erstellung, neue Shiny Hunt, Multi-Hunt, Terminal-Benutzeroberfläche, Einstellungen)</summary>

| Box-Bearbeitung & Stapelauswahl | Box-Verwaltung & Rastergröße |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| Listenansicht | Dex-Erstellung & Filter |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| Neue Shiny-Jagd starten | Multi-Jagd-Dashboard |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| Terminal-UI (pkscope-tui) | Einstellungen & Synchronisation |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots können in allen 13 Sprachen mit `python tool/generate_screenshots.py` erneut erstellt werden.

## 🚀 Erste Schritte (Für Entwickler)

### Voraussetzungen
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stabiler Kanal)
* Dart SDK (im Paket mit Flutter)
* Python 3.10+ (für Datenbankgenerierung, Übersetzung und Screenshot-Skripte)

### Einrichtung
1. Repository klonen:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Abhängigkeiten installieren:
   ```bash
   flutter pub get
   ```
3. *(Optional)* Wiederaufbau der gebündelten `assets/db/pokedex.sqlite` Referenzdatenbank (`--skip-download` verwendet vorhandene lokale Web-Dumps):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. App starten:
   ```bash
   flutter run
   ```

## 🛠️ Erstellen der App

**Android (APK – Produktion und Side-by-Side-Entwicklung):**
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

**CLI- & TUI-Binärdateien:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.de.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.de.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.de.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.de.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Beitrag leisten
Fehlende Begegnungsorte, Korrekturen historischer Typen, Anpassungen von Bällen und Übersetzungsverbesserungen sind über Issues, Pull Requests oder [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) willkommen – kein Programmieraufwand für Daten- oder Übersetzungsberichte erforderlich!

* Lies den [Leitfaden für Beiträge (`CONTRIBUTING.md`)](../CONTRIBUTING.md), um loszulegen.
* Code-Beiträge folgen [`AGENTS.md`](../AGENTS.md) mit bestandenen `flutter test` und `flutter analyze` Prüfungen.
* Die Teilnahme an der Community wird durch unseren [Verhaltenskodex (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md) geregelt.
* Bitte melde Sicherheitsprobleme privat, wie in [`SECURITY.md`](../SECURITY.md) beschrieben.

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

Für vollständige Angaben zur Drittanbieterzuordnung und Lizenzgrenzen siehe [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md).

## 📄 Lizenz
* **Quellcode** (`lib/`, `packages/`, `tool/`): Lizenziert unter der [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).
* **Datenbank (`assets/db/pokedex.sqlite`), Untermodule & externe Datenverweise**: Geteilt lizenziert — siehe [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) für die genaue Trennung zwischen `GPL-3.0`-Code und drittanbieterzugeordnetem Inhalt (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`).

**Haftungsausschluss:** Pokémon und alle zugehörigen Namen sind Marken von Nintendo, Creatures Inc. und GAME FREAK inc. PKScope ist ein unabhängiges, nichtkommerzielles Fanprojekt und steht in keiner Verbindung zu Nintendo und wird von Nintendo auch nicht unterstützt.
