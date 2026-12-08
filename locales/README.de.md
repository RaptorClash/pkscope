# 🟣 PKScope

> **Languages / Sprachen:** **[🇩🇪 Deutsch](README.de.md)** | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (ehemals *PokéVault*) ist ein Offline-First-Pokédex-, Living Dex- und Shiny Hunt-Tracker, der mit Flutter und Dart für Android, Windows, Linux und Web sowie einer nativen CLI und Terminal-Benutzeroberfläche erstellt wurde.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Funktionen

* **Pokédex- und Living Dex-Verwaltung:** Verwalten Sie mehrere Pokédexe, die in verschachtelten Ordnern für jedes Spiel, jede Region, jede Generation oder jede benutzerdefinierte Herausforderung organisiert sind.
* **Form- und historische Typverfolgung:** Verfolgen Sie regionale Varianten, Mega Evolutions, Gigantamax, Geschlechtsunterschiede und Sonderformen (Unbekannt, Vivillon, Alcremie usw.) mit generationsgenauen historischen Typen in älteren regionalen Dexes.
* **PC Box- und Listenansichten:** Organisieren Sie Pokémon in einem 30-Slot-PC-Boxraster oder einer durchsuchbaren Listenansicht mit Drag-and-Drop-Bearbeitung benutzerdefinierter Boxen und Stapelauswahl.
* **Shiny Hunts & Method Guides:** Verfolgen Sie gleichzeitige Jagden auf einem Multi-Jagd-Dashboard mit Begegnungszählern, Echtzeit-Quotenberechnung, Phasenprotokollierung, AFK-fähigen Timern, nach Generationen/Editionen gefilterten Methoden und Schritt-für-Schritt-Jagd Anleitungen.
* **Rechner und Karten zum Teilen:** Berechnen Sie generationsübergreifende Fangraten (einschließlich *Legends: Arceus* und *Legends: Z-A*), mehrstufige Shiny-Zuchtketten mit Ditto/Baby-Pfaden, legalen Pokéball-Empfehlungen und exportierbaren hochauflösenden Dex-Abschlusskarten.
* **Live-Spielverfolgung (OCR & Emulator Lua):** Verfolgen Sie Begegnungen und Fänge automatisch Verwenden des OCR-Trackers für das Desktop-Fenster, des OCR-Scanners für mobile Kameras (Vollbild, geteilter Bildschirm und PiP) oder von Emulator-Lua-Skripten.
* **CLI, Terminal-UI und lokale Live-API:** Steuern Sie Pokédexes und Jagden vom Terminal aus über „pkscope“ (mit „--json“, REPL „Shell“ und XLSX-Arbeitsmappenexport) oder „pkscope-tui“ (4 Visuals). Stile, Mausunterstützung, optionale Pixel-Sprites und 13 Sprachen). Verbindet sich live mit der laufenden Desktop-GUI über eine authentifizierte REST/WebSocket-API oder direkt über SQLite WAL, wenn offline.
* **Offline-First-Speicher und Cloud-Synchronisierung:** Läuft zu 100 % lokal auf „pokedex.sqlite“ und „user_data.sqlite“ mit inkrementellen OTA-Datenbankaktualisierungen, vollständiger SQLite/JSON/selektiver Dex-Sicherung und -Wiederherstellung und optionaler Google Drive-Synchronisierung mithilfe eines Patches auf Feldebene merging.
* **13 UI-Sprachen und benutzerdefinierte Designs:** Übersetzt in 13 UI-Sprachen mit einer unabhängigen Sprachauswahl für Pokémon-Arten (in 9 offiziellen Franchise-Sprachen) und anpassbaren hellen/dunklen Farbthemen.

## 📸 Bildschirmfotos

<!-- PKSCOPE:SCREENSHOTS:START -->

| Startseite & Ordner | PC-Box-Ansicht |
| :---: | :---: |
| ![Startseite & Ordner](../docs/screenshots/de/home.webp) | ![PC-Box-Ansicht](../docs/screenshots/de/dex_box.webp) |

| Pokémon-Details | Multi-Hunt-Dashboard |
| :---: | :---: |
| ![Pokémon-Details](../docs/screenshots/de/pokemon_detail.webp) | ![Multi-Hunt-Dashboard](../docs/screenshots/de/shiny_hunts_active.webp) |

| Live-OCR-Scanner | Terminal UI (pkscope-tui) |
| :---: | :---: |
| ![Live-OCR-Scanner](../docs/screenshots/de/ocr_scanner.webp) | ![Terminal UI (pkscope-tui)](../docs/screenshots/de/tui.webp) |

<details>
<summary>Weitere Ansichten (Box-Bearbeitung, Listenansicht, Dex-Erstellung, Shiny Hunts Hub, Einstellungen)</summary>

| Box-Bearbeitungsmodus | Listenansicht |
| :---: | :---: |
| ![Box-Bearbeitungsmodus](../docs/screenshots/de/dex_edit.webp) | ![Listenansicht](../docs/screenshots/de/dex_list.webp) |

| Dex-Erstellung & Filter | Shiny-Hunts-Übersicht |
| :---: | :---: |
| ![Dex-Erstellung & Filter](../docs/screenshots/de/dex_creation.webp) | ![Shiny-Hunts-Übersicht](../docs/screenshots/de/shiny_hunts_overview.webp) |

| Einstellungen & Sync |
| :---: |
| ![Einstellungen & Sync](../docs/screenshots/de/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots können in allen 13 Sprachen mit `python tool/generate_screenshots.py` neu erzeugt werden.

## 🔄 Migrationshinweis (PokéVault → PKScope)

Mit der Umbenennung von **PokéVault** in **PKScope** wurde die Android-Paket-ID zu „com.raptorclash.pkscope“ (und „com.raptorclash.pkscope.dev“ für parallele Entwickler-Builds) verschoben. Da Android eine neue Anwendungs-ID als separate App behandelt:

1. PKScope lässt sich sauber neben älteren PokéVault-Versionen installieren, ohne vorhandene Daten zu überschreiben.
2. Um lokale Daten manuell zu übertragen, erstellen Sie ein SQLite- oder JSON-Backup in den PokéVault-Einstellungen und stellen Sie es in PKScope.
3 wieder her. Google Drive Cloud Sync verwendet weiterhin „pokevault_sync.json“, sodass vorhandene Cloud-Backups versionübergreifend kompatibel bleiben.

## 🚀 Erste Schritte

### Voraussetzungen
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stabiler Kanal)
* Dart SDK (im Paket mit Flutter)
* Python 3.10+ (für Datenbankgenerierung, Übersetzung und Screenshot-Skripte)

### Setup
1. Klonen Sie das Repository:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installieren Sie die Arbeitsbereichsabhängigkeiten von Dart & Flutter:
 ```bash
   flutter pub get
   ```
3. *(Optional)* Erstellen Sie die gebündelte Referenzdatenbank „assets/db/pokedex.sqlite“ neu:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Übergeben Sie „--skip-download“, wenn lokale Web-Dumps bereits vorhanden sind.)*
4. Führen Sie die App aus:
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

## 🤝 Mitwirken
Fehlende Begegnungsorte, falsche historische Typen oder Korrekturen passender Bälle sind jederzeit über Issues oder Pull Requests willkommen. Befolgen Sie bei Codeänderungen bitte den Repository-Workflow in [`AGENTS.md`](../AGENTS.md) und stellen Sie sicher, dass „Flattertest“ und „Flutteranalyse“ ohne Warnungen durchlaufen werden.

## 🙏 Credits & Datenquellen
* [PokéAPI](https://pokeapi.co/): Basis-Pokémon-Daten, Artennamen, Formen und Bildmaterial.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regionale Living Dex-Reihenfolge Referenzen.
* [Matching Balls Guide](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Kuratierte Matching Ball-Empfehlungen.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Capture rate and breeding mechanic formulas.

## 📄 Lizenz
Lizenziert unter der [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).

**Haftungsausschluss:** Pokémon und alle zugehörigen Namen sind Marken von Nintendo, Creatures Inc. und GAME FREAK inc. PKScope ist ein unabhängiges, nichtkommerzielles Fanprojekt und steht in keiner Verbindung zu Nintendo und wird von Nintendo auch nicht unterstützt.
