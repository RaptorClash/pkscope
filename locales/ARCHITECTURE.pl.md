# Dokumentacja architektury i systemu PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | **[🇵🇱 Polski](ARCHITECTURE.pl.md)** | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Ten dokument opisuje architekturę techniczną, trwałość danych, synchronizację w chmurze, modularyzację i standardy kodu **PKScope** (dawniej PokéVault). Służy programistom i asystentom AI jako główny punkt odniesienia przy podejmowaniu decyzji projektowych i rozszerzeniach.

---

## 1. Przegląd i stos technologii

PKScope to wieloplatformowa aplikacja towarzysząca dla kolekcjonerów Pokémonów (Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Platformy docelowe**: Windows (komputer stacjonarny), Android, iOS, macOS, Linux, Web
- **Zarządzanie stanem**: [Dostawca](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) ze ścisłą enkapsulacją stanu (`UnmodifiableListView`)
- **Lokalizacja (i18n) i Multi-Language Core (v1.7.0)**:
 - [slang](https://pub.dev/packages/slang) dla bezpiecznej lokalizacji interfejsu użytkownika (13 obsługiwanych języków)
 - Całkowite oddzielenie **języka interfejsu aplikacji** (`currentLanguage`) i **języka franczyzowego Pokémon** (`pokemonLanguage`)
 - Dynamiczny rejestr języków poprzez `lib/i18n/languages.json` i generowany kod `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 - Wielojęzyczny schemat SQLite z 9 kolumnami języka franczyzowego (`name_<lang>`) w `pokedex.sqlite`
 — zautomatyzowany, wielosilnikowy potok tłumaczeń (`tool/translate_all.py`) obejmujący buforowanie MD5, maskowanie tokenów, synchronizację dokumentów `locales/` i kompilację slangu
 - `IsolateTranslator` jako lekki pomost dla izolatów tła niezależnych od interfejsu użytkownika (`compute()`)
- **Trwałość i warstwa DAO**:
 - SQLite przez `sqflite` (Android/iOS), `sqflite_common_ffi` (komputer stacjonarny) i `sqflite_common_ffi_web` (sieć)
 - Modularyzowany w skoncentrowany dostęp do danych Obiekty: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` i `DatabaseMigrator`
 - `shared_preferences` dla ustawień aplikacji i stanu wdrożenia
- **Synchronizacja z chmurą**: Google Drive REST API v3 (folder AppData) za pośrednictwem `googleapis` i `googleapis_auth`, koordynowany przez dedykowany `GoogleDriveSyncCoordinator`

---

## 2. Architektura systemu

Poniższy diagram ilustruje warstwową architekturę PKScope, separację komponentów interfejsu użytkownika za pośrednictwem delegatów, odciążanie izolujących zadań wymagających dużej mocy obliczeniowej oraz modułową warstwę bazy danych DAO:

```mermaid
flowchart TD
    subgraph UI["Presentation Layer (UI & Widgets)"]
        HomeScreen["HomeScreen & HomeDexTreeView"]
        DexScreen["DexScreen & DexAppBarActions"]
        DexBoxView["DexBoxView (Header, Grid, SlotItem)"]
        ShinyHuntScreen["ShinyHuntCounterScreen & Widgets"]
        DexCard["DexCompletionCard & Dialog Sections"]
    end

    subgraph Delegates["Delegates & Action Layer"]
        BoxActionDelegate["BoxActionDelegate & DefaultBoxActionDelegate"]
    end

    subgraph State["State Management (Providers & Coordination)"]
        DexProvider["DexProvider (UnmodifiableListView State)"]
        SyncCoordinator["GoogleDriveSyncCoordinator (Debounce & Hooks)"]
        ShinyHuntProvider["ShinyHuntProvider (In-Memory Buffer)"]
        SettingsProvider["SettingsProvider & ThemeProvider"]
    end

    subgraph Computation["Computation & Isolate Bridge"]
        DexBoxPacker["DexBoxPacker (compute Isolate Task)"]
        DexEntryBuilder["DexEntryBuilder (compute Isolate Task)"]
        BoxSeqCalc["BoxSequenceCalculator (Multi-Drag & Shifts)"]
        IsolateTranslator["IsolateTranslator (UI-free i18n Bridge)"]
    end

    subgraph DAOs["Data Access Layer (DAOs & Migrator)"]
        DatabaseService["DatabaseService (Central Facade)"]
        PokemonDao["PokemonDao (Read-Only pokedex.sqlite)"]
        UserDexDao["UserDexDao (CRUD user_data.sqlite)"]
        ShinyHuntDao["ShinyHuntDao (CRUD shiny_hunts)"]
        CloudSyncDao["CloudSyncDao (Export & PRAGMA Patch-Merge)"]
        DatabaseMigrator["DatabaseMigrator (Schema v1-v30+, Indexes)"]
    end

    subgraph Storage["Persistence & Filesystem"]
        PathHelper["DatabasePathHelper (Portable Paths & Test Isolation)"]
        PokedexDB[("pokedex.sqlite (Reference Data)")]
        UserDataDB[("user_data.sqlite (User Data)")]
        GoogleDrive[("Google Drive AppData (pokevault_sync.json)")]
    end

    DexScreen --> BoxActionDelegate
    BoxActionDelegate --> DexBoxView
    DexBoxView --> DexProvider
    HomeScreen --> DexProvider
    ShinyHuntScreen --> ShinyHuntProvider
    DexCard --> DexProvider

    DexProvider --> SyncCoordinator
    DexProvider --> DexBoxPacker
    DexProvider --> DexEntryBuilder
    DexBoxPacker --> IsolateTranslator
    DexEntryBuilder --> IsolateTranslator

    DexProvider --> DatabaseService
    ShinyHuntProvider --> DatabaseService
    SyncCoordinator --> GoogleDrive
    SyncCoordinator --> CloudSyncDao

    DatabaseService --> PokemonDao
    DatabaseService --> UserDexDao
    DatabaseService --> ShinyHuntDao
    DatabaseService --> CloudSyncDao
    DatabaseService --> DatabaseMigrator

    DatabaseService --> PathHelper
    PokemonDao --> PokedexDB
    UserDexDao --> UserDataDB
    ShinyHuntDao --> UserDataDB
    CloudSyncDao --> UserDataDB
```

---

## 3. Architektura bazy danych i model DAO (Dual-SQLite)

PKScope ściśle rozróżnia niezmienne, statyczne dane referencyjne franczyzy i dynamiczne dane śledzenia użytkowników:

```
┌─────────────────────────────────────────┐       ┌─────────────────────────────────────────┐
│             pokedex.sqlite              │       │            user_data.sqlite             │
│   (Read-Only Reference Data/PokemonDao) │       │   (Read-Write User Data / UserDexDao)   │
├─────────────────────────────────────────┤       ├─────────────────────────────────────────┤
│ • pokemon (1025+ National Dex)          │       │ • user_dexes (Configurations)           │
│ • forms (Mega, G-Max, Regional)         │       │ • folders (Folder Hierarchy)            │
│ • encounters & dex_orders               │       │ • folder_structure (Relations)          │
│ • pokemon_moves & abilities             │       │ • user_pokemon (Status/Shinies)         │
│ • ribbons, marks & catch_rates          │       │ • shiny_hunts (Counters & Phases)       │
│ • shiny_locks (502+ global & loc locks) │       │                                         │
└─────────────────────────────────────────┘       └─────────────────────────────────────────┘
```

### 3.1 Obiekty dostępu do danych (DAO)
Poprzedni monolityczny `DatabaseService` służy jako czysta fasada i deleguje wszystkie zapytania do wyspecjalizowanych obiektów DAO:
- **`PokemonDao`**: Obsługuje wszystkie operacje odczytu względem `pokedex.sqlite`. Hermetyzuje pamięci podręczne w pamięci dla Pokémonów, ataków, wstążek, kulek, formularzy i błyszczących zamków.
- **`UserDexDao`**: Odpowiedzialny za wszystkie operacje CRUD na tabelach użytkowników w `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), w tym czyszczenie rekordów osieroconych.
- **`ShinyHuntDao`**: Zarządza aktywnymi i zarchiwizowanymi błyszczącymi polowaniami, fazami polowań i przyrostowymi mutacjami liczników.
- **`CloudSyncDao`**: Zapewnia `exportCloudSyncData()` i transakcyjne `mergeCloudSyncData()` z dynamiczna weryfikacja kolumn `PRAGMA table_info` pod kątem zgodności schematu dwukierunkowego.
- **`DatabaseMigrator`**: Hermetyzuje migracje schematów (wersja 1 do wersji 30+), generowanie indeksu (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) i nieniszczące procedury obsługi starszej wersji.

### 3.2 Przenośność i rozpoznawanie ścieżek (`DatabasePathHelper`)
Zgodnie z wytycznymi dotyczącymi jakości repozytorium, bazy danych są przechowywane przenośnie w podkatalogu `database/`, **nigdy** w folderze Dokumenty systemu operacyjnego użytkownika:
- **Środowisko programistyczne (komputer stacjonarny)**: `<project_root>/database/` (wykryty na podstawie obecności `pubspec.yaml`).
- **Release / Portable Executable (Desktop)**: `<exe_dir>/database/` bezpośrednio przylegający do pliku binarnego aplikacji.
- **Read-Only Fallback**: Jeśli katalog wykonawczy jest chroniony przed zapisem (np. `C:\Program Files`), aplikacja automatycznie przestaje działać powrót do `<application_support_dir>/database/`.
- **Migracja do starszych wersji**: Jeśli w folderze Dokumenty systemu Windows znajdują się starsze bazy danych, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` migruje je w sposób przezroczysty, porównuje znaczniki czasu modyfikacji i tworzy kopie zapasowe bezpieczeństwa ze znacznikami czasu (`.bak_<timestamp>`).
- **Izolacja testu równoległego**: Podczas testu automatycznego wykonanie, `DatabasePathHelper` dynamicznie izoluje ścieżki testowej bazy danych według identyfikatora procesu (`pokevault_test_dbs/proc_$pid`), aby zapobiec kolizjom blokad i warunkom wyścigu.

---

## 4. Zarządzanie stanem, hermetyzacja i koordynacja

### 4.1 Enkapsulacja stanu za pomocą `UnmodifiableListView`
W `DexProvider` zbiory o zmiennym stanie (`_userDexes`, `_folders`) są prywatne. Publiczne moduły pobierające zwracają niezmodyfikowane widoki tylko do odczytu (`UnmodifiableListView`). Mutacje stanu zachodzą wyłącznie za pomocą dedykowanych metod dziedzinowych (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), zapobiegając efektom ubocznym i nieskoordynowanym mutacjom w pamięci.

### 4.2 `GoogleDriveSyncCoordinator`
Synchronizacja w chmurze jest oddzielona od `DexProvider` do autonomicznej `GoogleDriveSyncCoordinator`:
- **Odrzucone przesyłanie**: zapobiega ograniczaniu przepustowości interfejsu API i warunkom zdalnego wyścigu podczas szybkich kliknięć użytkownika za pomocą opóźnionego odbijania.
- **Synchronizacja okresowa**: konfigurowalny licznik czasu w tle umożliwiający pobieranie i stosowanie aktualizacji z innych urządzeń.
- **Płukanie cyklu życia**: gdy aplikacja jest wstrzymywana lub zawieszana (`AppLifecycleState.paused` / `inactive`), nieutrwalone zmiany są natychmiast przesyłane na Dysk Google.
- **Łańcuch haków**: punkty zaczepienia przed i po przetwarzaniu (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) oddziel synchronizację stanu od połączeń sieciowych.

---

## 5. Logika obliczeniowa, bezpieczeństwo separacji i izolacji

Operacje wymagające dużej mocy obliczeniowej są modułowe i przystosowane do wykonywania w tle (`compute()`):

1. **`DexBoxPacker`**:
 - Oblicza dystrybucję list Pokémon do standardowych 30-miejscowych pudełek PC (`generateBoxesIsolateTask`).
 - Obsługuje dynamiczne układy pudełek (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 — Kompilacje wstępne `DexDisplayEntry` wyświetl modele wewnątrz izolatów tła (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 — Narzędzia do obliczeń matematycznych dla przeciągania wielokrotnego, zamiany gniazd, zamykania luk i relokacji między polami.
4. **`IsolateTranslator` (mostek i18n)**:
 — Izolacje w tle nie zawierają kontekstów interfejsu użytkownika Flutter (`BuildContext`). `IsolateTranslator` zapewnia bezpieczne dla typu tłumaczenia ciągów dla regionów, formularzy i nagłówków pól bez uzyskiwania dostępu do pojedynczych elementów interfejsu użytkownika.

---

## 6. Modularyzacja interfejsu użytkownika i model interakcji

Interfejs użytkownika jest podzielony na modułowe podwidżety:

### 6.1 `BoxActionDelegate` & `DexBoxView`
Widok PC Box (`DexBoxView`) jest oddzielony od logiki biznesowej poprzez interfejs `BoxActionDelegate`:
- `DexBoxHeader`: Nawigacja, tytuł pudełka i kompletność statystyki.
- `DexBoxGrid`: Responsywna siatka 6x5 z automatycznym ograniczaniem rozmiaru rzutni.
- `DexBoxSlotItem`: Indywidualny slot Pokémonów ze sprite'ami, znacznikami typów, błyszczącymi wskaźnikami i funkcją „przeciągnij i upuść”.

### 6.2 Modułowe okna dialogowe i ekrany
- **Karty ukończenia Dex**: podzielone na `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` i niestandardowe malarze na płótnie (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Moduł Shiny Hunt**: podzielony na `HuntCounterControls` (duży wyświetlacz, przyciski zliczania), `HuntOddsCard` (prawdopodobieństwa) i `HuntGameMethodSelector` (edycja gry i ustawienia wstępne metod).
- **Ekran główny**: Nawigacja oddzielona od `HomeDexTreeView` z płynną zmianą kolejności metodą „przeciągnij i upuść”.

---

## 7. Potok bazy danych offline (`tool/data_pipeline/`)

Podstawowa referencyjna baza danych `assets/db/pokedex.sqlite` jest kompilowana za pomocą potoku Pythona:
- **Uruchamiacz typu „wszystko w jednym”**: `python tool/data_pipeline/run_pipeline.py` wykonuje cały potok (przeszukiwanie sieci, synchronizacja submodułów, budowanie bazy danych, populacja wielojęzyczna, drzewa ewolucji, błyszczące blokady i optymalizacja indeksu SQLite) w sposób deterministyczny.
- **Etapy potoku**:
 1. `python update_data.py`: Pobiera zewnętrzne zrzuty wiki, legalne arkusze kulkowe i aktualizuje podmoduł PokeAPI.
 2. `python tool/data_pipeline/build_database.py`: Agreguje wszystkie źródła i tworzy bazę danych SQLite.
 3. `python tool/data_pipeline/update_pokemon_languages.py`: Synchronizuje zlokalizowane nazwy gatunków dla wszystkich 9 języków franczyzowych w `name_<lang>` kolumnach.
 4. `python tool/data_pipeline/update_evolutions_db.py`: Wstrzykuje ustrukturyzowane łańcuchy ewolucji z surowych rekordów PokeAPI.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: Integruje błyszczące zamki dla specjalnego limitu formularze, warianty cosplayów i transakcje w grze.
 6. `python tool/data_pipeline/optimize_databases.py`: Tworzy indeksy obejmujące, wykonuje `ANALYZE` i kompaktuje pamięć za pomocą `VACUUM`.

Szczegółowe instrukcje dla programistów są dostępne w [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.pl.md).

---

## 8. Architektura wielojęzyczna i tłumaczeniowa (`tool/translate_all.py`)

PKScope v1.7.0 zawiera zautomatyzowany potok lokalizacji i dokumentacji:

### 8.1 Wybór języka oddzielonego
- **Język interfejsu użytkownika (`currentLanguage`)**: Kontroluje wszystkie elementy interfejsu, menu, okna dialogowe i ustawienia (obsługuje 13 języków poprzez `slang`).
- **Język Pokémon (`pokemonLanguage`)**: Kontroluje nazwy Pokémon, formularze, i oznaczenia niezależne od języka interfejsu użytkownika (np. niemiecki interfejs użytkownika z angielskimi lub japońskimi nazwami Pokémonów). Po ustawieniu na `'auto'`, język interfejsu użytkownika jest zgodny z językiem interfejsu użytkownika, jeśli istnieją oficjalne nazwy franczyzowe, powracając do języka angielskiego (`resolveEffectivePokemonLanguage`).

### 8.2 Konfiguracja i generowanie kodu
- **`lib/i18n/languages.json`**: Centralna konfiguracja JSON wszystkich obsługiwanych języków z kodami ISO, flagami, nazwami natywnymi, statusem franczyzy (`isPokemonFranchise`) i kodami slangu.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: Wygenerowany kod z `languages.json` autorstwa `translate_all.py`, udostępniającego listy z bezpiecznym typem i metody wyszukiwania widżetów i dostawców.

### 8.3 Zautomatyzowany potok tłumaczeń
- **Kaskada wielosilnikowa**: Bezpłatna kaskada tłumaczeń (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) z opcjonalną obsługą API DeepL (`DEEPL_API_KEY`).
- **Ochrona tokenów i liczby mnogiej**: Symbole zastępcze masek Slang (`{name}`, `{count}`), liczby mnogiej ICU i znaki nowej linii (`\n`) przed transmisją, przywracając je później bezstratnie.
- **Buforowanie MD5 i zapobieganie zatruwaniu**: Buforuje tłumaczenia w `tool/.translation_cache.json` i zapobiega zatruwaniu pamięci podręcznej błędnym lub identycznym ciągom źródłowym wpisy.
- **`locales/` Synchronizacja dokumentów**: Dokumentacja Markdown jest utrzymywana w przejrzysty sposób w zorganizowanych katalogach `locales/`; względne linki wewnętrzne i banery zmiany języka są dynamicznie przepisywane.

---

## 9. Zapewnienie jakości i bramka jakości o zerowej tolerancji

PKScope egzekwuje rygorystyczne standardy jakości poprzez rozwój oparty na testach (TDD) i automatyczne bramki jakości:

- **Testy automatyczne**: ponad **1880 testów** (`flutter test`) plus testy pakietów obszaru roboczego Pure-Dart (`dart test` w `pkscope_core`, `pkscope_cli`, `pkscope_tui`) z **100% współczynnikiem zdawalności** oraz samodzielne testy jednostkowe Pythona (`test/tool/`).
- **Analiza statyczna**: `flutter analyze` i `dart analyze --fatal-infos` we wszystkich pakietach obszaru roboczego z **0 błędami, 0 ostrzeżeniami i 0 lintami**.
- **Odporność na wiele platform**: Testy obciążeniowe graniczne dla ekstremalnych wymiarów ekranu (320x480 do 4K), rozmiary buforów terminali (40x12 do 160x50), szybkie anulowanie gestów i przełączanie języka/stylu w czasie wykonywania.
- **Akcje GitHub CI**: Automatyczna bramka jakości CI wykonywana przy każdym żądaniu zatwierdzenia i ściągnięcia (`.github/workflows/ci.yml`).

---

## 10. Przestrzeń robocza Dart Pub, CLI, TUI i lokalny interfejs API na żywo (`v1.7.0+`)

Aby osiągnąć **pojedyncze źródło prawdy** w interfejsie graficznym Flutter, natywnym interfejsie CLI i wielostylowym TUI, PKScope wykorzystuje przestrzeń roboczą Dart Pub:
- **`packages/pkscope_core`** (w 100% czysty Dart): domy `AppIdentity`, `CliConfig` (z aliasem sprawdzania kolizji/cyklu), modele domen (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO oparte na `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` i `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: Uwierzytelniona pętla zwrotna (`127.0.0.1`) Serwer HTTP + WebSocket działający w graficznym interfejsie użytkownika komputera stacjonarnego, zabezpieczony 256-bitowym tokenem nośnika na sesję (`.runtime/server_session.json`), ścisła weryfikacja protokołu WebSocket `Origin` i jawna ochrona sieci LAN typu opt-in.
- **`packages/pkscope_cli`** (`pkscope`): wieloplatformowy natywny interfejs CLI (`dart build cli`) z `--json`, interaktywnym `shell` REPL, niestandardowymi aliasami poleceń, programami uruchamiającymi `gui`/`tui` i `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): Podwójnie buforowany interfejs terminala ANSI pozbawiony migotania z 4 przełączalnymi profilami renderowania (`modern`, `purist`, `classic`, `high-contrast`), obsługę myszy SGR, opcjonalną grafikę pikselową w kształcie półbloku i synchronizację na żywo przez odpytywanie WebSocket `/ws` lub SQLite `PRAGMA data_version`.

Pełne wykorzystanie i szczegóły API są udokumentowane w [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
