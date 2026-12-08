# 🟣PKSoskop

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | **[🇵🇱 Polski](README.pl.md)** | [🇷🇺 Русский](README.ru.md)

**PKScope** (dawniej *PokéVault*) to pierwszy w trybie offline moduł śledzący Pokédex, Living Dex i Shiny Hunt, zbudowany przy użyciu Flutter i Dart dla Androida, Windows, Linux i Internetu, wraz z natywnym interfejsem CLI i interfejsem terminala.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Funkcje

* **Zarządzanie Pokédexem i Living Dex:** Organizacja Multi-Dex w zagnieżdżonych folderach dla poszczególnych gier, regionów, pokoleń lub niestandardowych wyzwań.
* **Śledzenie formularzy i typów historycznych:** Obsługa wariantów regionalnych, Mega Ewolucji, Gigantamax, różnic płci i formularzy specjalnych (Unown, Vivillon, Alcremie itp.), w tym typów historycznych zgodnych z pokoleniem w starszych regionach Dexes.
* **PC Box i widoki list:** Interaktywna siatka PC Box z 30 miejscami i przeszukiwalny widok listy z edycją niestandardowych skrzynek metodą „przeciągnij i upuść” oraz wyborem partii.
* **Shiny Hunts i przewodniki po metodach:** Pulpit nawigacyjny wielu polowań z licznikami spotkań, obliczaniem szans w czasie rzeczywistym, rejestrowaniem faz, timerami obsługującymi AFK, metodami filtrowanymi do generowania/edycji oraz przewodniki łowieckie krok po kroku.
* **Kalkulatory i karty Share:** Kalkulator współczynnika połowów międzypokoleniowych (w tym *Legends: Arceus* i *Legends: Z-A*), wieloetapowe łańcuchy hodowlane Shiny ze ścieżkami Ditto/Baby, legalne rekomendacje Poké Ball i karty akcji Dex Completion w wysokiej rozdzielczości.
* **Śledzenie gry na żywo (OCR i emulator Lua):** Automatyczne wykrywanie spotkań i przechwytywania za pomocą OCR okna pulpitu, skanera OCR kamery mobilnej (pełny ekran, podzielony ekran i PiP) oraz skryptów emulatora Lua.
* **CLI, interfejs terminala i lokalny interfejs Live-API:** Pełna automatyzacja terminala poprzez `pkscope` (`--json`, REPL `shell`, eksport skoroszytu XLSX) i `pkscope-tui` (4 style wizualne, obsługa myszy, opcjonalne ikonki pikselowe i 13 języków), połączenie na żywo za pośrednictwem uwierzytelnionego interfejsu API REST/WebSocket lub bezpośrednio do SQLite WAL w trybie offline.
* **Pamięć masowa w trybie offline i synchronizacja z chmurą:** Lokalna pamięć masowa w `pokedex.sqlite` i `user_data.sqlite` z przyrostowymi aktualizacjami baz danych OTA, pełna kopia zapasowa SQLite/JSON/selektywna Dex i odzyskiwanie i opcjonalna synchronizacja Dysku Google poprzez łączenie łat na poziomie pola.
* **13 języków interfejsu użytkownika i motywów niestandardowych:** pełna lokalizacja w 13 językach interfejsu użytkownika, niezależny selektor języków gatunków Pokémon w 9 oficjalnych językach franczyzy oraz konfigurowalne motywy kolorów jasnych/ciemnych.

## 📸 Zrzuty ekranu

<!-- PKSCOPE:SCREENSHOTS:START -->

| Ekran główny i foldery | Widok boksów PC (30 miejsc) |
| :---: | :---: |
| ![Ekran główny i foldery](../docs/screenshots/pl/home.webp) | ![Widok boksów PC (30 miejsc)](../docs/screenshots/pl/dex_box.webp) |

| Szczegóły i pasujące Poké Balle | Tracker polowań Shiny |
| :---: | :---: |
| ![Szczegóły i pasujące Poké Balle](../docs/screenshots/pl/pokemon_detail.webp) | ![Tracker polowań Shiny](../docs/screenshots/pl/shiny_hunts_overview.webp) |

| Desktopowy Tracker OCR (Windows / Linux) | Mobilny Skaner OCR z Kamery (Android) |
| :---: | :---: |
| ![Desktopowy Tracker OCR (Windows / Linux)](../docs/screenshots/pl/ocr_desktop.webp) | ![Mobilny Skaner OCR z Kamery (Android)](../docs/screenshots/pl/ocr_scanner.webp) |

<details>
<summary>Więcej widoków (Edycja boksu, Zarządzanie boksami, Lista, Tworzenie Dexa, Nowe polowanie, Multi-Hunt, Terminal UI, Ustawienia)</summary>

| Edycja boksu i zaznaczanie | Zarządzanie boksami i siatka |
| :---: | :---: |
| ![Edycja boksu i zaznaczanie](../docs/screenshots/pl/dex_edit.webp) | ![Zarządzanie boksami i siatka](../docs/screenshots/pl/box_manage.webp) |

| Widok listy | Tworzenie Dexa i filtry |
| :---: | :---: |
| ![Widok listy](../docs/screenshots/pl/dex_list.webp) | ![Tworzenie Dexa i filtry](../docs/screenshots/pl/dex_creation.webp) |

| Rozpocznij nowe polowanie Shiny | Panel wielu polowań |
| :---: | :---: |
| ![Rozpocznij nowe polowanie Shiny](../docs/screenshots/pl/shiny_hunt_create.webp) | ![Panel wielu polowań](../docs/screenshots/pl/shiny_hunts_active.webp) |

| Interfejs terminala (pkscope-tui) | Ustawienia i synchronizacja |
| :---: | :---: |
| ![Interfejs terminala (pkscope-tui)](../docs/screenshots/pl/tui.webp) | ![Ustawienia i synchronizacja](../docs/screenshots/pl/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Zrzuty ekranu można ponownie wygenerować we wszystkich 13 językach za pomocą `python tool/generate_screenshots.py`.

## 🚀 Pierwsze kroki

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
3. *(Opcjonalnie)* Odbudowa dołączonej bazy referencyjnej `assets/db/pokedex.sqlite` (`--skip-download` używa istniejących lokalnych zrzutów web):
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Architektura i dokumentacja
* [Przewodnik po architekturze (`ARCHITECTURE.md`)](ARCHITECTURE.pl.md): Zarządzanie stanem (dostawca), trwałość i migracje SQLite, synchronizacja łączenia poprawek na Dysku Google i bramki jakości.
* [Przewodnik po CLI, TUI i lokalnym interfejsie API Live-API (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Model zabezpieczeń, polecenia CLI (`pkscope`), nawigacja i style TUI (`pkscope-tui`) oraz punkty końcowe REST/WebSocket.
* [Przewodnik po emulatorze Lua (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Łączenie skryptów mGBA / BizHawk / DeSmuME z PKScope.
* [Przepływ pracy i potok wydań Git (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.pl.md): przepływ 3-gałęziowy („main”, `release/*`, `feature/*`), kontrole CI i artefakty wersji wieloplatformowych.
* [Potok generatora baz danych (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.pl.md): parsowanie PokéAPI offline, skrobaki, indeksy i sprawdzanie poprawności SQLite.
* [Narzędzia dla programistów i wydań (`tool/README.md`)](../tool/locales/README.pl.md): Podstawianie wersji (`bump_version.py`), synchronizacja tłumaczeń (`translate_all.py`) i automatyzacja zrzutów ekranu (`generate_screenshots.py`).

## 🤝 Współtworzenie
Brakujące lokalizacje spotkań, historyczne poprawki typów i korekty Pasujących Piłek są mile widziane przez Issues lub Pull Requests. Wkład w kod podlega przepływowi opisanemu w [`AGENTS.md`](../AGENTS.md) z zaliczonymi sprawdzeniami `flutter test` i `flutter analyze`.

## 🙏 Autorzy i źródła danych
* [PokéAPI](https://pokeapi.co/): Podstawowe dane Pokémonów, nazwy gatunków, formy i zasoby graficzne.
* [Zasoby społeczności Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Referencje zamówień regionalnych Living Dex.
* [Przewodnik po pasujących piłkach](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Wyselekcjonowana kula dopasowania zalecenia.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Wzory dotyczące szybkości chwytania i mechaniki hodowli.

## 📄 Licencja
Na podstawie licencji [GNU General Public License v3.0 (GPL-3.0)](../LICENCJA).

**Zastrzeżenie:** Pokémon i wszystkie powiązane nazwy są znakami towarowymi Nintendo, Creatures Inc. i GAME FREAK inc. PKScope jest niezależnym, niekomercyjnym projektem fanowskim i nie jest powiązany z Nintendo ani przez nią wspierany.
