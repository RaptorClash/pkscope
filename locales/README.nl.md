#🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | **[🇳🇱 Nederlands](README.nl.md)** | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (voorheen *PokéVault*) is een offline eerste Pokédex-, Living Dex- en Shiny Hunt-tracker gebouwd met Flutter en Dart voor Android, Windows, Linux en Web, naast een native CLI en Terminal UI.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Kenmerken

* **Pokédex en Living Dex Management:** Multi-Dex-organisatie in geneste mappen voor individuele games, regio's, generaties of aangepaste uitdagingen.
* **Formulier en historisch type volgen:** Ondersteuning voor regionale varianten, Mega Evolutions, Gigantamax, genderverschillen en speciale vormen (Unown, Vivillon, Alcremie, etc.), inclusief generatie-nauwkeurige historische typen in oudere regionale Dexes.
* **PC Box & Lijstweergaven:** Interactief PC Box-raster met 30 slots en doorzoekbare Lijstweergave met aangepaste boxbewerking via slepen en neerzetten en batchselectie.
* **Shiny Hunts & Methodegidsen:** Multi-hunt-dashboard met ontmoetingstellers, real-time oddsberekening, faseregistratie, AFK-bewuste timers, op generatie/editie gefilterde methoden en stap-voor-stap jachtgidsen.
* **Rekenmachines en delen Kaarten:** Vangsnelheidscalculator voor meerdere generaties (inclusief *Legends: Arceus* en *Legends: Z-A*), glanzende broedketens met meerdere stappen met Ditto/Baby-paden, wettelijke Poké Ball-aanbevelingen en Dex Completion Share-kaarten met hoge resolutie.
* **Live Game Tracking (OCR & Emulator Lua):** Automatische detectie van ontmoetingen en vangsten via OCR in het bureaubladvenster, de OCR-scanner voor mobiele camera's (volledig scherm, gesplitst scherm en PiP) en emulator Lua-scripts.
* **CLI, Terminal UI & Local Live-API:** Volledige terminalautomatisering via `pkscope` (`--json`, REPL `shell`, XLSX-werkmapexport) en `pkscope-tui` (4 visuele stijlen, muisondersteuning, optionele pixelsprites en 13 talen), live verbonden via een geverifieerde REST/WebSocket API of rechtstreeks naar SQLite WAL wanneer offline.
* **Offline-First opslag en cloudsynchronisatie:** Lokale opslag in `pokedex.sqlite` en `user_data.sqlite` met incrementele OTA-database-updates, volledige SQLite/JSON/selectieve Dex-back-up en -herstel, en optionele Google Drive-synchronisatie met behulp van patch-samenvoeging op veldniveau.
* **13 UI-talen en Aangepaste thema's:** Volledige lokalisatie in 13 UI-talen, een onafhankelijke taalkiezer voor Pokémon-soorten in 9 officiële franchisetalen en aanpasbare lichte/donkere kleurthema's.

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

> Schermafbeeldingen kunnen in alle 13 talen opnieuw worden gegenereerd met behulp van `python tool/generate_screenshots.py`.

## 🚀 Aan de slag

### Vereisten
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stabiel kanaal)
* Dart SDK (gebundeld met Flutter)
* Python 3.10+ (voor databasegeneratie, vertaling en screenshotscripts)

### Instelling
1. Repository-kloon:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Afhankelijkheidsinstallatie:
 ```bash
   flutter pub get
   ```
3. *(Optioneel)* Gebundelde `assets/db/pokedex.sqlite` referentiedatabase opnieuw opbouwen (`--skip-download` gebruikt bestaande lokale webdumps):
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. App-lancering:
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

## 📚 Architectuur en documentatie
* [Architectuurgids (`ARCHITECTURE.md`)](ARCHITECTURE.nl.md): Statusbeheer (Provider), SQLite-persistentie en -migraties, Google Drive patch-merge-synchronisatie en kwaliteitspoorten.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Beveiligingsmodel, CLI-opdrachten (`pkscope`), TUI-navigatie en -stijlen (`pkscope-tui`) en REST/WebSocket-eindpunten.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): mGBA / BizHawk / DeSmuME-scripts verbinden met PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.nl.md): stroom met 3 takken (`main`, `release/*`, `feature/*`), CI-controles en release-artefacten voor meerdere platforms.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.nl.md): Offline PokéAPI-parsing, scrapers, indexen en SQLite validatie.
* [Hulpprogramma's voor ontwikkelaars en releases (`tool/README.md`)](../tool/locales/README.nl.md): Versieverbetering (`bump_version.py`), vertaalsynchronisatie (`translate_all.py`) en automatisering van screenshots (`generate_screenshots.py`).

## 🤝 Bijdragen
Ontbrekende ontmoetingslocaties, historische typecorrecties en Correcties van Passing Ball zijn welkom via Issues of Pull Requests. Codebijdragen volgen de workflow in [`AGENTS.md`](../AGENTS.md) met geslaagde `flutter test` en `flutter analyze` controles.

## 🙏 Credits en gegevensbronnen
* [PokéAPI](https://pokeapi.co/): Basis Pokémon-gegevens, soortnamen, formulieren en illustraties.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regionale Living Dex-bestelling referenties.
* [Gids voor bijpassende ballen](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): samengestelde bijpassende bal aanbevelingen.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Formules voor vangstpercentage en fokmechanisme.

## 📄 Licentie
Gelicentieerd onder de [GNU General Public License v3.0 (GPL-3.0)](../LICENTIE).

**Disclaimer:** Pokémon en alle gerelateerde namen zijn handelsmerken van Nintendo, Creatures Inc. en GAME FREAK inc. PKScope is een onafhankelijk, niet-commercieel fanproject en is niet gelieerd aan of goedgekeurd door Nintendo.
