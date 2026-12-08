# 🟣PKSoskop

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | **[🇵🇱 Polski](README.pl.md)** | [🇷🇺 Русский](README.ru.md)

**PKScope** (dawniej *PokéVault*) to pierwszy w trybie offline moduł śledzący Pokédex, Living Dex i Shiny Hunt, zbudowany przy użyciu Flutter i Dart dla Androida, Windows, Linux i Internetu, wraz z natywnym interfejsem CLI i interfejsem terminala.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Funkcje

* **Zarządzanie Pokédexami i Living Dex:** Utrzymuj wiele Pokédexów zorganizowanych w zagnieżdżonych folderach dla dowolnej gry, regionu, generacji lub niestandardowego wyzwania.
* **Śledzenie formularzy i typów historycznych:** Śledź warianty regionalne, Mega Ewolucje, Gigantamax, różnice płci i formy specjalne (Unown, Vivillon, Alcremie itp.), z typami historycznymi dokładnymi do generacji w starszych regionach Dexes.
* **PC Box i widoki list:** Organizuj Pokémony w 30-miejscowej siatce PC Box lub w widoku listy z możliwością przeszukiwania z edycją niestandardowych pudełek metodą „przeciągnij i upuść” oraz wyborem partii.
* **Błyszczące polowania i przewodniki po metodach:** Śledź jednoczesne polowania na pulpicie na wiele polowań z licznikami spotkań, obliczaniem szans w czasie rzeczywistym, rejestrowaniem faz, licznikami obsługującymi AFK, metody filtrowane według generacji/edycji oraz szczegółowe przewodniki łowieckie.
* **Kalkulatory i karty udostępniania:** Oblicz współczynniki połowów między generacjami (w tym *Legends: Arceus* i *Legends: Z-A*), wieloetapowe łańcuchy hodowlane Shiny ze ścieżkami Ditto/Baby, legalne rekomendacje Poké Ball i możliwość eksportowania Dex Completion w wysokiej rozdzielczości Karty.
* **Śledzenie gier na żywo (OCR i emulator Lua):** Śledź automatycznie napotkane spotkania i złapane za pomocą modułu śledzącego OCR w oknie pulpitu, skanera OCR kamery mobilnej (pełny ekran, podzielony ekran i PiP) lub emulatorów skryptów Lua.
* **CLI, interfejs terminala i lokalne API na żywo:** Kontroluj Pokédexy i polowania z terminala przez `pkscope` (z `--json`, REPL `shell` i eksportem skoroszytu XLSX) lub `pkscope-tui` (4 style wizualne, obsługa myszy, opcjonalne sprite'y pikselowe i 13 języków). Łączy się na żywo z działającym graficznym interfejsem użytkownika za pośrednictwem uwierzytelnionego interfejsu API REST/WebSocket lub bezpośrednio przez SQLite WAL w trybie offline.
* **Pamięć masowa i synchronizacja w chmurze w trybie offline:** Działa w 100% lokalnie na `pokedex.sqlite` i `user_data.sqlite` z przyrostowymi aktualizacjami baz danych OTA, pełnym tworzeniem kopii zapasowych i odzyskiwaniem SQLite/JSON/selektywnych Dex oraz opcjonalną synchronizacją z Dyskiem Google przy użyciu łączenia łatek na poziomie pola.
* **13 języków interfejsu użytkownika i motywów niestandardowych:** Przetłumaczone na 13 języków interfejsu użytkownika z niezależnym selektorem języków gatunków Pokémon (w 9 oficjalnych językach franczyzy) i konfigurowalnymi motywami kolorów jasnych/ciemnych.

## 📸 Zrzuty ekranu

<!-- PKSCOPE:SCREENSHOTS:START -->

| Ekran główny i foldery | Widok boksów PC |
| :---: | :---: |
| ![Ekran główny i foldery](../docs/screenshots/pl/home.webp) | ![Widok boksów PC](../docs/screenshots/pl/dex_box.webp) |

| Szczegóły Pokémona | Panel wielu polowań |
| :---: | :---: |
| ![Szczegóły Pokémona](../docs/screenshots/pl/pokemon_detail.webp) | ![Panel wielu polowań](../docs/screenshots/pl/shiny_hunts_active.webp) |

| Skaner OCR na żywo | Interfejs terminala (pkscope-tui) |
| :---: | :---: |
| ![Skaner OCR na żywo](../docs/screenshots/pl/ocr_scanner.webp) | ![Interfejs terminala (pkscope-tui)](../docs/screenshots/pl/tui.webp) |

<details>
<summary>Więcej widoków (Edycja boksu, Lista, Tworzenie Dexa, Centrum Shiny, Ustawienia)</summary>

| Edycja boksu i akcje grupowe | Widok listy |
| :---: | :---: |
| ![Edycja boksu i akcje grupowe](../docs/screenshots/pl/dex_edit.webp) | ![Widok listy](../docs/screenshots/pl/dex_list.webp) |

| Tworzenie Dexa i filtry | Centrum polowań Shiny |
| :---: | :---: |
| ![Tworzenie Dexa i filtry](../docs/screenshots/pl/dex_creation.webp) | ![Centrum polowań Shiny](../docs/screenshots/pl/shiny_hunts_overview.webp) |

| Ustawienia i synchronizacja |
| :---: |
| ![Ustawienia i synchronizacja](../docs/screenshots/pl/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Zrzuty ekranu można ponownie wygenerować we wszystkich 13 językach za pomocą `python tool/generate_screenshots.py`.

## 🔄 Notatka migracyjna (PokéVault → PKScope)

Wraz ze zmianą nazwy z **PokéVault** na **PKScope**, identyfikator pakietu Androida został przeniesiony na `com.raptorclash.pkscope` (i `com.raptorclash.pkscope.dev` w przypadku kompilacji deweloperskich side-by-side). Ponieważ Android traktuje nowy identyfikator aplikacji jako osobną aplikację:

1. PKScope instaluje się bezproblemowo wraz ze starszymi wersjami PokéVault bez nadpisywania istniejących danych.
2. Aby ręcznie przesłać dane lokalne, utwórz kopię zapasową SQLite lub JSON w Ustawieniach PokéVault i przywróć ją w PKScope.
3. Google Drive Cloud Sync nadal korzysta z pliku „pokevault_sync.json”, więc istniejące kopie zapasowe w chmurze pozostają kompatybilne we wszystkich wersjach.

## 🚀 Pierwsze kroki

### Wymagania wstępne
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (kanał stabilny)
* Dart SDK (w zestawie z Flutter)
* Python 3.10+ (do generowania baz danych, tłumaczenia i skryptów zrzutów ekranu)

### Konfiguracja
1. Sklonuj repozytorium:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Zainstaluj zależności obszaru roboczego Dart & Flutter:
 ```bash
   flutter pub get
   ```
3. *(Opcjonalnie)* Odbuduj dołączoną referencyjną bazę danych `assets/db/pokedex.sqlite`:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Pomiń `--skip-download`, jeśli lokalne zrzuty internetowe są już obecne.)*
4. Uruchom aplikację:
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
Brakujące lokalizacje spotkań, błędne typy historyczne lub poprawki dotyczące dopasowania piłki są zawsze mile widziane w ramach problemów lub próśb o wycofanie. W przypadku zmian w kodzie postępuj zgodnie z procedurą repozytorium w [`AGENTS.md`](../AGENTS.md) i upewnij się, że „test trzepotania” i „analiza trzepotania” przeszły bez ostrzeżeń.

## 🙏 Autorzy i źródła danych
* [PokéAPI](https://pokeapi.co/): Podstawowe dane Pokémonów, nazwy gatunków, formy i zasoby graficzne.
* [Zasoby społeczności Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Referencje zamówień regionalnych Living Dex.
* [Przewodnik po pasujących piłkach](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Wyselekcjonowana kula dopasowania zalecenia.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Wzory dotyczące szybkości chwytania i mechaniki hodowli.

## 📄 Licencja
Na podstawie licencji [GNU General Public License v3.0 (GPL-3.0)](../LICENCJA).

**Zastrzeżenie:** Pokémon i wszystkie powiązane nazwy są znakami towarowymi Nintendo, Creatures Inc. i GAME FREAK inc. PKScope jest niezależnym, niekomercyjnym projektem fanowskim i nie jest powiązany z Nintendo ani przez nią wspierany.
