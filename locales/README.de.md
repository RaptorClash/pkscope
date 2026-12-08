# 🟣 PKScope

> **Languages / Sprachen:** **[🇩🇪 Deutsch](README.de.md)** | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (ehemals *PokéVault*) ist ein Offline-First-Pokédex-, Living Dex- und Shiny Hunt-Tracker, der mit Flutter und Dart für Android, Windows, Linux und Web sowie einer nativen CLI und Terminal-Benutzeroberfläche erstellt wurde.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Funktionen

* **Pokédex- und Living-Dex-Verwaltung:** Multi-Dex-Organisation in verschachtelten Ordnern für einzelne Spiele, Regionen, Generationen oder benutzerdefinierte Herausforderungen.
* **Form- und historische Typverfolgung:** Unterstützung für regionale Varianten, Mega Evolutions, Gigantamax, Geschlechtsunterschiede und Sonderformen (Icognito, Vivillon, Alcremie usw.), einschließlich generationsgenauer historischer Typen in älteren regionalen Dexes.
* **PC-Box & Listenansichten:** Interaktives 30-Slot-PC-Box-Raster und durchsuchbare Listenansicht mit Drag-and-Drop-Bearbeitung benutzerdefinierter Boxen und Stapelauswahl.
* **Shiny Hunts & Method Guides:** Multi-Jagd-Dashboard mit Begegnungszählern, Echtzeit-Quotenberechnung, Phasenprotokollierung, AFK-fähigen Timern, nach Generierung/Edition gefilterten Methoden und Schritt-für-Schritt-Jagdanleitungen.
* **Rechner und Share Cards:** Generationsübergreifender Fangratenrechner (einschließlich *Legends: Arceus* und *Legends: Z-A*), mehrstufige Shiny-Zuchtketten mit Ditto/Baby-Pfaden, legale Pokéball-Empfehlungen und hochauflösende Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatische Begegnungs- und Fangerkennung über Desktop-Fenster-OCR, den OCR-Scanner der mobilen Kamera (Vollbild, geteilter Bildschirm und PiP) und Emulator-Lua-Skripte.
* **CLI, Terminal-UI und lokale Live-API:** Vollständige Terminalautomatisierung über „pkscope“ („--json“, REPL „Shell“, XLSX-Arbeitsmappenexport) und „pkscope-tui“ (4 visuelle Stile, Mausunterstützung, optionale Pixel-Sprites und 13 Sprachen), entweder live über eine authentifizierte REST/WebSocket-API oder direkt mit SQLite WAL verbunden, wenn offline.
* **Offline-First-Speicher und Cloud-Synchronisierung:** Lokaler Speicher in „pokedex.sqlite“ und „user_data.sqlite“ mit inkrementellen OTA-Datenbankaktualisierungen, vollständiger SQLite/JSON/selektiver Dex-Sicherung und -Wiederherstellung und optionaler Google Drive-Synchronisierung mithilfe der Patch-Zusammenführung auf Feldebene.
* **13 UI-Sprachen und benutzerdefinierte Designs:** Vollständige Lokalisierung in 13 UI Sprachen, eine unabhängige Sprachauswahl für Pokémon-Arten in 9 offiziellen Franchise-Sprachen und anpassbare Hell/Dunkel-Farbthemen.

## 📸 Bildschirmfotos

<!-- PKSCOPE:SCREENSHOTS:START -->

| Startseite & Ordner | PC-Box-Ansicht (30 Slots) |
| :---: | :---: |
| ![Startseite & Ordner](../docs/screenshots/de/home.webp) | ![PC-Box-Ansicht (30 Slots)](../docs/screenshots/de/dex_box.webp) |

| Pokémon-Details & Matching Balls | Shiny Hunt Tracker |
| :---: | :---: |
| ![Pokémon-Details & Matching Balls](../docs/screenshots/de/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/de/shiny_hunts_overview.webp) |

| Desktop-OCR-Tracker (Windows / Linux) | Mobiler Kamera-OCR-Scanner (Android) |
| :---: | :---: |
| ![Desktop-OCR-Tracker (Windows / Linux)](../docs/screenshots/de/ocr_desktop.webp) | ![Mobiler Kamera-OCR-Scanner (Android)](../docs/screenshots/de/ocr_scanner.webp) |

<details>
<summary>Weitere Ansichten (Box-Bearbeitung, Boxen verwalten, Listenansicht, Dex-Erstellung, Neuer Hunt, Multi-Hunt, Terminal UI, Einstellungen)</summary>

| Box-Bearbeitung & Auswahl | Boxen bearbeiten & Rastergröße |
| :---: | :---: |
| ![Box-Bearbeitung & Auswahl](../docs/screenshots/de/dex_edit.webp) | ![Boxen bearbeiten & Rastergröße](../docs/screenshots/de/box_manage.webp) |

| Listenansicht | Dex-Erstellung & Filter |
| :---: | :---: |
| ![Listenansicht](../docs/screenshots/de/dex_list.webp) | ![Dex-Erstellung & Filter](../docs/screenshots/de/dex_creation.webp) |

| Neuen Shiny Hunt starten | Multi-Hunt-Dashboard |
| :---: | :---: |
| ![Neuen Shiny Hunt starten](../docs/screenshots/de/shiny_hunt_create.webp) | ![Multi-Hunt-Dashboard](../docs/screenshots/de/shiny_hunts_active.webp) |

| Terminal UI (pkscope-tui) | Einstellungen & Sync |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/de/tui.webp) | ![Einstellungen & Sync](../docs/screenshots/de/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots können in allen 13 Sprachen mit `python tool/generate_screenshots.py` neu erzeugt werden.

## 🚀 Erste Schritte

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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Architektur und Dokumentation
* [Architekturhandbuch (`ARCHITECTURE.md`)](ARCHITECTURE.de.md): Statusverwaltung (Anbieter), SQLite-Persistenz und -Migrationen, Google Drive-Patch-Merge-Synchronisierung und Quality Gates.
* [CLI-, TUI- und lokaler Live-API-Leitfaden (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Sicherheitsmodell, CLI-Befehle (`pkscope`), TUI-Navigation und -Stile (`pkscope-tui`) und REST/WebSocket-Endpunkte.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): mGBA-/BizHawk-/DeSmuME-Skripte mit PKScope verbinden.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.de.md): 3-Branch-Flow (`main`, `release/*`, `feature/*`), CI-Prüfungen und plattformübergreifende Release-Artefakte.
* [Datenbankgenerator-Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.de.md): Offline-PokéAPI-Analyse, Scraper, Indizes und SQLite-Validierung.
* [Entwickler- und Release-Tools (`tool/README.md`)](../tool/locales/README.de.md): Versions-Bumping (`bump_version.py`), Übersetzungssynchronisierung (`translate_all.py`) und Screenshot-Automatisierung („generate_screenshots.py“).

## 🤝 Beitrag leisten
Fehlende Begegnungsorte, historische Typ-Korrekturen und Matching Ball Korrekturen sind über Issues oder Pull Requests willkommen. Code-Beiträge folgen dem Workflow in [`AGENTS.md`](../AGENTS.md) mit bestandenen `flutter test` und `flutter analyze` Prüfungen.

## 🙏 Credits & Datenquellen
* [PokéAPI](https://pokeapi.co/): Basis-Pokémon-Daten, Artennamen, Formen und Bildmaterial.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regionale Living Dex-Reihenfolge Referenzen.
* [Matching Balls Guide](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Kuratierte Matching Ball-Empfehlungen.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Capture rate and breeding mechanic formulas.

## 📄 Lizenz
Lizenziert unter der [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).

**Haftungsausschluss:** Pokémon und alle zugehörigen Namen sind Marken von Nintendo, Creatures Inc. und GAME FREAK inc. PKScope ist ein unabhängiges, nichtkommerzielles Fanprojekt und steht in keiner Verbindung zu Nintendo und wird von Nintendo auch nicht unterstützt.
