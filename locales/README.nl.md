#🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | **[🇳🇱 Nederlands](README.nl.md)** | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (voorheen *PokéVault*) is een offline eerste Pokédex-, Living Dex- en Shiny Hunt-tracker gebouwd met Flutter en Dart voor Android, Windows, Linux en Web, naast een native CLI en Terminal UI.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Kenmerken

* **Pokédex- en Living Dex-beheer:** Beheer meerdere Pokédexen, geordend in geneste mappen voor elk spel, regio, generatie of aangepaste uitdaging.
* **Vorm- en historisch type-tracking:** Volg regionale varianten, mega-evoluties, Gigantamax, genderverschillen en speciale vormen (Unown, Vivillon, Alcremie, enz.), met generatie-nauwkeurige historische typen in oudere regionale Dexes.
* **PC Box & Lijstweergaven:** Organiseer Pokémon in een PC Box-raster met 30 slots of een doorzoekbare Lijstweergave met aangepaste boxbewerking via slepen en neerzetten en batchselectie.
* **Shiny Hunts & Method Guides:** Volg gelijktijdige jachten op een multi-hunt-dashboard met ontmoetingstellers, real-time oddsberekening, faseregistratie, AFK-bewuste timers, op generatie/editie gefilterde methoden en stapsgewijze jacht gidsen.
* **Rekenmachines en deelkaarten:** Bereken de vangstpercentages van verschillende generaties (inclusief *Legends: Arceus* en *Legends: Z-A*), uit meerdere stappen bestaande glanzende voortplantingsketens met Ditto/Baby-paden, wettelijke Poké Ball-aanbevelingen en exporteerbare Dex Completion Cards met hoge resolutie.
* **Live Game Tracking (OCR & Emulator Lua):** Houd ontmoetingen en vangsten automatisch bij via het bureaublad Window OCR-tracker, de Mobile Camera OCR-scanner (volledig scherm, gesplitst scherm en PiP) of Lua-scripts emulator.
* **CLI, Terminal UI & Local Live-API:** Beheer Pokédexes en hunts vanaf de terminal via `pkscope` (met `--json`, REPL `shell` en XLSX-werkmapexport) of `pkscope-tui` (4 visuele stijlen, muisondersteuning, optionele pixel sprites en 13 talen). Maakt live verbinding met de actieve desktop-GUI via een geverifieerde REST/WebSocket API of rechtstreeks via SQLite WAL wanneer offline.
* **Offline-First opslag en cloudsynchronisatie:** Draait 100% lokaal op `pokedex.sqlite` en `user_data.sqlite` met incrementele OTA-database-updates, volledige SQLite/JSON/selectieve Dex-back-up en -herstel en optionele Google Drive-synchronisatie met behulp van patch op veldniveau samenvoegen.
* **13 UI-talen en aangepaste thema's:** Vertaald in 13 UI-talen met een onafhankelijke taalkiezer voor Pokémon-soorten (in 9 officiële franchisetalen) en aanpasbare lichte/donkere kleurthema's.

## 📸 Schermafbeeldingen

<!-- PKSCOPE:SCREENSHOTS:START -->

| Home & Mappen | PC-Boxweergave |
| :---: | :---: |
| ![Home & Mappen](../docs/screenshots/nl/home.webp) | ![PC-Boxweergave](../docs/screenshots/nl/dex_box.webp) |

| Pokémon-details | Multi-Hunt-dashboard |
| :---: | :---: |
| ![Pokémon-details](../docs/screenshots/nl/pokemon_detail.webp) | ![Multi-Hunt-dashboard](../docs/screenshots/nl/shiny_hunts_active.webp) |

| Live OCR-scanner | Terminal-UI (pkscope-tui) |
| :---: | :---: |
| ![Live OCR-scanner](../docs/screenshots/nl/ocr_scanner.webp) | ![Terminal-UI (pkscope-tui)](../docs/screenshots/nl/tui.webp) |

<details>
<summary>Meer weergaven (Box bewerken, Lijstweergave, Dex maken, Shiny Hunts Hub, Instellingen)</summary>

| Box bewerken & batchacties | Lijstweergave |
| :---: | :---: |
| ![Box bewerken & batchacties](../docs/screenshots/nl/dex_edit.webp) | ![Lijstweergave](../docs/screenshots/nl/dex_list.webp) |

| Dex maken & filters | Shiny Hunts Hub |
| :---: | :---: |
| ![Dex maken & filters](../docs/screenshots/nl/dex_creation.webp) | ![Shiny Hunts Hub](../docs/screenshots/nl/shiny_hunts_overview.webp) |

| Instellingen & Sync |
| :---: |
| ![Instellingen & Sync](../docs/screenshots/nl/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Screenshots kunnen in alle 13 talen opnieuw worden gegenereerd met `python tool/generate_screenshots.py`.

## 🔄 Migratienotitie (PokéVault → PKScope)

Met de hernoeming van **PokéVault** naar **PKScope** is de Android-pakket-ID verplaatst naar `com.raptorclash.pkscope` (en `com.raptorclash.pkscope.dev` voor side-by-side ontwikkelaarsbuilds). Omdat Android een nieuwe applicatie-ID als een aparte app behandelt:

1. PKScope wordt netjes naast oudere PokéVault-releases geïnstalleerd zonder bestaande gegevens te overschrijven.
2. Om lokale gegevens handmatig over te dragen, maakt u een SQLite- of JSON-back-up in PokéVault-instellingen en herstelt u deze in PKscope.
3. Google Drive Cloud Sync blijft `pokevault_sync.json` gebruiken, dus bestaande cloudback-ups blijven compatibel tussen versies.

## 🚀 Aan de slag

### Vereisten
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stabiel kanaal)
* Dart SDK (gebundeld met Flutter)
* Python 3.10+ (voor databasegeneratie, vertaling en screenshotscripts)

### Instelling
1. Kloon de repository:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installeer de afhankelijkheden van de Dart & Flutter-werkruimte:
 ```bash
   flutter pub get
   ```
3. *(Optioneel)* Herbouw de gebundelde `assets/db/pokedex.sqlite` referentiedatabase:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Geef `--skip-download` door als lokale webdumps al aanwezig zijn.)*
4. Voer de app uit:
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Architectuur en documentatie
* [Architectuurgids (`ARCHITECTURE.md`)](ARCHITECTURE.nl.md): Statusbeheer (Provider), SQLite-persistentie en -migraties, Google Drive patch-merge-synchronisatie en kwaliteitspoorten.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Beveiligingsmodel, CLI-opdrachten (`pkscope`), TUI-navigatie en -stijlen (`pkscope-tui`) en REST/WebSocket-eindpunten.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): mGBA / BizHawk / DeSmuME-scripts verbinden met PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.nl.md): stroom met 3 takken (`main`, `release/*`, `feature/*`), CI-controles en release-artefacten voor meerdere platforms.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.nl.md): Offline PokéAPI-parsing, scrapers, indexen en SQLite-validatie.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.nl.md): Versie-bumping (`bump_version.py`), vertalingssynchronisatie (`translate_all.py`) en screenshot-automatisering (`generate_screenshots.py`).

## 🤝 Bijdragen
Ontbrekende ontmoetingslocaties, verkeerde historische typen of Matching Ball-fixes zijn altijd welkom via Issues of Pull Requests. Voor codewijzigingen volgt u de workflow in de repository in [`AGENTS.md`](../AGENTS.md) en zorgt u ervoor dat `flutter test` en `flutter analyse` zonder waarschuwingen slagen.

## 🙏 Credits en gegevensbronnen
* [PokéAPI](https://pokeapi.co/): Basis Pokémon-gegevens, soortnamen, formulieren en illustraties.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regionale Living Dex-bestelling referenties.
* [Gids voor bijpassende ballen](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): samengestelde bijpassende bal aanbevelingen.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Formules voor vangstpercentage en fokmechanisme.

## 📄 Licentie
Gelicentieerd onder de [GNU General Public License v3.0 (GPL-3.0)](../LICENTIE).

**Disclaimer:** Pokémon en alle gerelateerde namen zijn handelsmerken van Nintendo, Creatures Inc. en GAME FREAK inc. PKScope is een onafhankelijk, niet-commercieel fanproject en is niet gelieerd aan of goedgekeurd door Nintendo.
