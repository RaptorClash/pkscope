> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | **[🇵🇱 Polski](README.pl.md)** | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="Logo PKScope" />

# PKScope

**Offline-first Pokédex, Living Dex i tracker polowań na Shiny** *(dawniej PokéVault)*<br />
Zbudowane w Flutter & Dart dla **Android, Windows, Linux i Web** — plus natywny **CLI** & **Terminal UI**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Wypróbuj aplikację webową na żywo</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Pobierz najnowszą wersję</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Dyskusje społeczności</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="Prezentacja funkcji PKScope" />

</div>

## ⚡ Dlaczego PKScope?

| Możliwość | PKScope | Typowe trackery internetowe |
| :--- | :---: | :---: |
| **100% Najpierw offline (SQLite)** | ✅ Działa wszędzie bez internetu | ❌ Wymaga przeglądarki/serwera |
| **Brak reklam, paywalli ani obowiązkowego konta** | ✅ Open Source (GPL-3.0) | ⚠️ Często wspierane reklamami lub ograniczone |
| **Live OCR i śledzenie emulatora Lua** | ✅ Desktop, aparat mobilny i skrypty Lua | ❌ Tylko ręczne kliknięcia |
| **30-slotowa skrzynka PC i historyczne typy** | ✅ Dokładne regionalnie/formularz/gen | ⚠️ Podstawowe listy kontrolne |
| **Shiny Hunts, szanse i dopasowanie kul** | ✅ Wbudowane liczniki, fazy i przewodniki | ⚠️ Wymagane oddzielne narzędzia |
| **Natywne CLI i interfejs terminalowy** | ✅ `pkscope` CLI i `pkscope-tui` | ❌ Niedostępne |
| **13 interfejsów + 9 języków gatunków** | ✅ Niezależny wybór języka | ⚠️ Zwykle tylko angielski |
| **Opcjonalna synchronizacja w chmurze** | ✅ Bezpośrednia integracja patch-merge z Google Drive | ⚠️ Serwery zamknięte u dostawcy |

## 📥 Pobierz i zainstaluj (dla użytkowników)

Pobierz najnowsze gotowe binaria z **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — kompilacja nie jest wymagana:

| Platforma | Pobierz | Uwagi |
| :--- | :--- | :--- |
| **🌐 Aplikacja Webowa** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Natychmiastowy dostęp w przeglądarce, bez instalacji |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Pobierz i zainstaluj APK bezpośrednio na Androidzie |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Wypakuj i uruchom `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Uczyń AppImage wykonalnym (`chmod +x`) i uruchom |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Samodzielne pakiety Windows `.zip` i Linux `.tar.gz` |

## ✨ Funkcje

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Zrzuty ekranu

<!-- PKSCOPE:SCREENSHOTS:START -->

| Foldery główne i zagnieżdżone | Widok PC Box (30 slotów) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| Szczegóły Pokémonów i Pasujące Piłki | Śledzenie Polowania na Shiny |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| Śledzenie OCR na komputerze (Windows / Linux) | Skaner OCR z aparatu w telefonie (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>Więcej widoków (edycja skrzynek, zarządzanie skrzynkami, widok listy, tworzenie Dexów, nowe błyszczące polowanie, wielokrotne polowanie, interfejs użytkownika terminala, ustawienia)</summary>

| Edycja pól & wybór wsadowy | Zarządzanie polami & rozmiar siatki |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| Widok listy | Tworzenie Dexa & filtry |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| Rozpocznij nową polowanie na Shiny | Panel wielopolowań |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| Interfejs terminala (pkscope-tui) | Ustawienia & synchronizacja |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Zrzuty ekranu mogą być wygenerowane ponownie we wszystkich 13 językach przy użyciu `python tool/generate_screenshots.py`.

## 🚀 Rozpoczęcie (dla programistów)

### Wymagania wstępne
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (kanał stabilny)
* Dart SDK (w zestawie z Flutter)
* Python 3.10+ (do generowania baz danych, tłumaczenia i skryptów zrzutów ekranu)

### Konfiguracja
1. Klonowanie repozytorium:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instalacja zależności:
   ```bash
   flutter pub get
   ```
3. *(Opcjonalnie)* Odbudowa dołączonej bazy odniesienia `assets/db/pokedex.sqlite` (`--skip-download` wykorzystuje istniejące lokalne zrzuty sieci):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Uruchomienie aplikacji:
   ```bash
   flutter run
   ```

## 🛠️ Tworzenie aplikacji

**Android (APK — wersja produkcyjna i programowanie równoległe):**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows / Linux / Internet:**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Obraz aplikacji dla systemu Linux:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

** Pliki binarne CLI i TUI:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.pl.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.pl.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.pl.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.pl.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Współtworzenie
Brakujące lokalizacje spotkań, poprawki typów historycznych, korekty Pasujących Piłek i ulepszenia tłumaczeń są mile widziane przez Issues, Pull Requests lub [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — nie jest wymagane kodowanie dla raportów danych lub tłumaczeń!

* Przeczytaj [Przewodnik dla współtwórców (`CONTRIBUTING.md`)](../CONTRIBUTING.md), aby zacząć.
* Wkład w kod przebiega zgodnie z [`AGENTS.md`](../AGENTS.md) z zaliczonymi kontrolami `flutter test` i `flutter analyze`.
* Udział społeczności jest regulowany przez nasz [Kodeks postępowania (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Prosimy o prywatne zgłaszanie problemów związanych z bezpieczeństwem, jak opisano w [`SECURITY.md`](../SECURITY.md).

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

Aby uzyskać pełne informacje o przypisaniu do stron trzecich i granicach licencji, zobacz [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md).

## 📄 Licencja
* **Kod źródłowy** (`lib/`, `packages/`, `tool/`): Licencjonowany na warunkach [GNU General Public License w wersji 3.0 (GPL-3.0)](../LICENSE).
* **Baza danych (`assets/db/pokedex.sqlite`), submoduły i odwołania do danych zewnętrznych**: Licencja podzielona — zobacz [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) dla dokładnego rozgraniczenia między kodem `GPL-3.0` a treściami przypisanymi osobom trzecim (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`).

**Zastrzeżenie:** Pokémon i wszystkie powiązane nazwy są znakami towarowymi Nintendo, Creatures Inc. i GAME FREAK inc. PKScope jest niezależnym, niekomercyjnym projektem fanowskim i nie jest powiązany z Nintendo ani przez nią wspierany.
