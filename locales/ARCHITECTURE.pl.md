# Dokumentacja architektury i systemu PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | **[🇵🇱 Polski](ARCHITECTURE.pl.md)** | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Ten dokument opisuje architekturę techniczną, trwałość danych, synchronizację w chmurze, modularyzację i standardy kodu **PKScope** (dawniej PokéVault). Służy programistom i asystentom AI jako główny punkt odniesienia przy podejmowaniu decyzji projektowych i rozszerzeniach.

---

## 1. Przegląd i stos technologii

PKScope to wieloplatformowa aplikacja towarzysząca dla kolekcjonerów Pokémonów (Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Platformy docelowe**: Windows (komputer stacjonarny), Android, iOS, macOS, Linux, Web
- **Zarządzanie stanem**: [Dostawca](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) ze ścisłą enkapsulacją stanu (`UnmodifyingListView`)
- **Lokalizacja (i18n) i rdzeń wielojęzyczny (v1.7.0)**:
 - [slang](https://pub.dev/packages/slang) dla bezpiecznej lokalizacji interfejsu użytkownika (13 obsługiwanych języków)
 - Całkowite oddzielenie **języka interfejsu aplikacji** (`currentLanguage`) i **języka franczyzy Pokémon** (`pokemonLanguage`)
 - dynamiczna rejestracja języka poprzez `lib/i18n/languages.json` i wygenerowany kodowo `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 - Wielojęzyczny schemat SQLite z 9 kolumnami języków franczyzowych (`name_<lang>`) w `pokedex.sqlite`
 - Zautomatyzowany potok tłumaczeń wielosilnikowych (`tool/translate_all.py`) z MD5 buforowanie, maskowanie tokenów, synchronizacja dokumentów `locales/` i kompilacja slangu
 - `IsolateTranslator` jako lekki most dla izolatów tła niezależnych od interfejsu użytkownika (`compute()`)
- **Trwałość i warstwa DAO**:
 - SQLite przez `sqflite` (Android/iOS), `sqflite_common_ffi` (komputer stacjonarny) i `sqflite_common_ffi_web` (sieć)
 - zmodularyzowane w skupione obiekty dostępu do danych: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` i `DatabaseMigrator`
 - `shared_preferences` dla ustawień aplikacji i stanu włączenia
- **Synchronizacja z chmurą**: Google Drive REST API v3 (folder AppData) przez `googleapis` i `googleapis_auth`, koordynowane przez dedykowanego `GoogleDriveSyncCoordinator`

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
Poprzednia monolityczna usługa `DatabaseService` służy jako czysta fasada i deleguje wszystkie zapytania do wyspecjalizowanych DAO:
- **`PokemonDao`**: Obsługuje wszystkie operacje odczytu względem `pokedex.sqlite`. Hermetyzuje pamięci podręczne w pamięci dla Pokémonów, ataków, wstążek, kulek, formularzy i błyszczących zamków.
- **`UserDexDao`**: Odpowiedzialny za wszystkie operacje CRUD na tabelach użytkowników w `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), łącznie z rekordem osieroconym cleanup.
- **`ShinyHuntDao`**: Zarządza aktywnymi i zarchiwizowanymi błyszczącymi polowaniami, fazami polowań i przyrostowymi mutacjami liczników.
- **`CloudSyncDao`**: Zapewnia `exportCloudSyncData()` i transakcyjne `mergeCloudSyncData()` z dynamiczną weryfikacją kolumny `PRAGMA table_info` dla schematu dwukierunkowego kompatybilność.
- **`DatabaseMigrator`**: Hermetyzuje migracje schematów (v1 do v30+), generowanie indeksów (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) i nieniszczące procedury obsługi starszej wersji.

### 3.2 Przenośność i rozpoznawanie ścieżek (`DatabasePathHelper`)
Zgodnie z wytycznymi dotyczącymi jakości repozytorium, bazy danych są przechowywane przenośnie w podkatalogu `database/`, **nigdy** w folderze Dokumenty systemu operacyjnego użytkownika:
- **Środowisko programistyczne (Desktop)**: `<project_root>/database/` (wykryte przez obecność `pubspec.yaml`).
- **Release / Portable Executable (Desktop)**: `<exe_dir>/database/` bezpośrednio obok pliku binarnego aplikacji.
- **Read-Only Fallback**: Jeśli katalog wykonawczy jest chroniony przed zapisem (np. `C:\Program Files`), aplikacja automatycznie powraca do `<application_support_dir>/database/`.
- **Migracja starszych wersji**: Jeśli w folderze Dokumenty systemu Windows istnieją starsze bazy danych, funkcja `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` przenosi je w sposób przezroczysty, porównuje znaczniki czasu modyfikacji i tworzy kopie zapasowe bezpieczeństwa ze znacznikami czasu (`.bak_<timestamp>`).
- **Parallel Test Isolation**: Podczas automatycznego wykonywania testu `DatabasePathHelper` dynamicznie izoluje ścieżki testowej bazy danych według identyfikatora procesu (`pokevault_test_dbs/proc_$pid`), aby zapobiec kolizjom blokad i warunkom wyścigu.

---

## 4. Zarządzanie stanem, hermetyzacja i koordynacja

### 4.1 Enkapsulacja stanu za pomocą `UnmodifyingListView`
W `DexProvider` zbiory o zmiennym stanie (`_userDexes`, `_folders`) są prywatne. Publiczne moduły pobierające zwracają niezmodyfikowane widoki tylko do odczytu („UnmodifyingListView”). Mutacje stanu zachodzą wyłącznie za pomocą dedykowanych metod domeny („createUserDex”, „deleteFolder”, „updatePokemonStatus”), zapobiegając efektom ubocznym i nieskoordynowanym mutacjom w pamięci.

### 4.2 `GoogleDriveSyncCoordinator`
Synchronizacja w chmurze jest oddzielona od `DexProvider` do autonomicznego `GoogleDriveSyncCoordinator`:
- **Odrzucone przesyłanie**: zapobiega ograniczaniu przepustowości interfejsu API i zdalnym warunkom wyścigu podczas szybkich kliknięć użytkownika za pomocą czasowego debouncera.
- **Okresowe Synchronizacja**: konfigurowalny licznik czasu w tle umożliwiający pobieranie i stosowanie aktualizacji z innych urządzeń.
- **Lifecycle Flush**: gdy aplikacja zostaje wstrzymana lub zawieszona („AppLifecycleState.paused” / „inactive”), nieutrwalone zmiany są natychmiast przesyłane na Dysk Google.
- **Hook Chain**: punkty zaczepienia przed i po przetwarzaniu (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) oddziela synchronizację stanu od połączeń sieciowych.

---

## 5. Logika obliczeniowa, bezpieczeństwo separacji i izolacji

Operacje wymagające dużej mocy obliczeniowej są modułowe i przystosowane do wykonywania w tle („compute()”):

1. **`DexBoxPacker`**:
 - Oblicza dystrybucję list Pokémon do standardowych 30-miejscowych pudełek PC (`generateBoxesIsolateTask`).
 - Obsługuje dynamiczne układy pudełek (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 - Wstępnie buduje modele widoku `DexDisplayEntry` wewnątrz izolacji tła (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 - Narzędzia do obliczeń matematycznych dla przeciągania wielokrotnego, zamiany gniazd, zamykania luk i relokacji między polami.
4. **`IsolateTranslator` (i18n Bridge)**:
 - Izolaty w tle nie posiadają kontekstów interfejsu użytkownika Flutter (`BuildContext`). `IsolateTranslator` zapewnia bezpieczne dla typów tłumaczenia ciągów znaków dla regionów, formularzy i nagłówków pól bez konieczności uzyskiwania dostępu do singletonów interfejsu użytkownika.

---

## 6. Modularyzacja interfejsu użytkownika i model interakcji

Interfejs użytkownika jest podzielony na modułowe podwidżety:

### 6.1 `BoxActionDelegate` & `DexBoxView`
Widok PC Box (`DexBoxView`) jest oddzielony od logiki biznesowej poprzez interfejs `BoxActionDelegate`:
- `DexBoxHeader`: Nawigacja, tytuł pudełka i statystyki kompletności.
- `DexBoxGrid`: Responsywna siatka 6x5 z automatycznym ograniczaniem rozmiaru rzutni.
- `DexBoxSlotItem`: Indywidualny slot Pokémon ze sprite'ami, znacznikami typu, błyszczącymi wskaźnikami oraz informacją zwrotną typu „przeciągnij i upuść”.

### 6.2 Modułowe okna dialogowe i ekrany
- **Karty ukończenia Dex**: podzielone na `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` i niestandardowe malarze płótna (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Moduł Shiny Hunt**: Podzielony na `HuntCounterControls` (duży wyświetlacz, przyciski zliczania), `HuntOddsCard` (prawdopodobieństwa) i `HuntGameMethodSelector` (edycja gry i ustawienia wstępne metod).
- **Ekran główny**: Nawigacja oddzielona od `HomeDexTreeView` z płynną zmianą kolejności metodą „przeciągnij i upuść”.

---

## 7. Potok bazy danych offline (`tool/data_pipeline/`)

Podstawowa referencyjna baza danych `assets/db/pokedex.sqlite` jest kompilowana za pomocą potoku Pythona:
- **All-in-One Runner**: `python Tool/data_pipeline/run_pipeline.py` wykonuje cały potok (przeszukiwanie sieci, synchronizacja submodułów, budowanie bazy danych, populacja wielojęzyczna, drzewa ewolucji, błyszczące blokady i optymalizacja indeksu SQLite) deterministycznie.
- **Etapy potoku**:
 1. `python update_data.py`: Pobiera zewnętrzne zrzuty z Wiki, legalne dopasowujące arkusze kulkowe i aktualizuje podmoduł PokeAPI.
 2. `python Tool/data_pipeline/build_database.py`: Agreguje wszystkie źródła i tworzy SQLite baza danych.
 3. `python Tool/data_pipeline/update_pokemon_languages.py`: Synchronizuje zlokalizowane nazwy gatunków dla wszystkich 9 języków franczyzowych w kolumnach `name_<lang>`.
 4. `python Tool/data_pipeline/update_evolutions_db.py`: Wstrzykuje ustrukturyzowane łańcuchy ewolucji z surowego materiału Rekordy PokeAPI.
 5. `python Tool/data_pipeline/update_cap_locks_and_trades.py`: integruje błyszczące zamki dla specjalnych form czapek, wariantów cosplayów i transakcji w grze.
 6. `python Tool/data_pipeline/optimize_databases.py`: Tworzy obejmujące indeksy, wykonuje `ANALYZE` i kompaktuje pamięć za pomocą `VACUUM`.

Szczegółowe instrukcje dla programistów są dostępne w [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.pl.md).

---

## 8. Architektura wielojęzyczna i tłumaczeniowa (`tool/translate_all.py`)

PKScope v1.7.0 zawiera zautomatyzowany potok lokalizacji i dokumentacji:

### 8.1 Wybór języka oddzielonego
- **Język interfejsu użytkownika (`currentLanguage`)**: Kontroluje wszystkie elementy interfejsu, menu, okna dialogowe i ustawienia (obsługuje 13 języków poprzez `slang`).
- **Język Pokémon (`pokemonLanguage`)**: Kontroluje nazwy Pokémonów, formularze i oznaczenia niezależnie od języka interfejsu użytkownika (np. niemieckiego) UI z angielskimi lub japońskimi nazwami Pokémonów). Po ustawieniu na „auto” następuje język interfejsu użytkownika, jeśli istnieją oficjalne nazwy franczyzowe, powracając do języka angielskiego („resolveEffectivePokemonLanguage”).

### 8.2 Konfiguracja i generowanie kodu
- **`lib/i18n/languages.json`**: Centralna konfiguracja JSON wszystkich obsługiwanych języków z kodami ISO, flagami, nazwami natywnymi, statusem franczyzy („isPokemonFranchise`) i kodami slangu.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: Kod wygenerowany z `languages.json` przez `translate_all.py`, udostępniający listy z bezpiecznym typem i metody wyszukiwania widżetów i dostawców.

### 8.3 Zautomatyzowany potok tłumaczeń
- **Kaskada wielosilnikowa**: Darmowa kaskada tłumaczeń (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) z opcjonalną obsługą API DeepL (`DEEPL_API_KEY`).
- **Ochrona tokenów i liczby mnogiej**: Symbole zastępcze masek Slang (`{name}`, `{count}`), liczby mnogie ICU i znaki nowej linii (`\n`) przed transmisją, a następnie przywracanie ich bezstratnie.
- **Buforowanie MD5 i ochrona przed zatruwaniem**: Buforuje tłumaczenia w `tool/.translation_cache.json` i zapobiega zatruwaniu pamięci podręcznej błędnym lub identycznym ciągom źródłowym wpisy.
- **`locales/` Synchronizacja dokumentów**: Dokumentacja Markdown jest utrzymywana w przejrzysty sposób w zorganizowanych katalogach `locales/`; względne linki wewnętrzne i banery zmiany języka są dynamicznie przepisywane.

---

## 9. Zapewnienie jakości i bramka jakości o zerowej tolerancji

PKScope egzekwuje rygorystyczne standardy jakości poprzez rozwój oparty na testach (TDD) i automatyczne bramki jakości:

- **Testy automatyczne**: Ponad **1880+ testów** („test trzepotania”) plus testy pakietów przestrzeni roboczej pure-Dart („test dart” w `pkscope_core`, `pkscope_cli`, `pkscope_tui`) z **100% współczynnikiem zdawalności** oraz samodzielne testy jednostkowe Pythona (`test/tool/`).
- **Analiza statyczna**: „analiza trzepotania” i „analiza dart --fatal-infos” we wszystkich pakietach obszaru roboczego z **0 błędami, 0 ostrzeżeniami i 0 lintami**.
- **Odporność na wiele platform**: Testy obciążeniowe dla ekstremalnych wymiarów ekranu (320x480 do 4K), rozmiary buforów terminala (40x12 do 160x50), szybkie gesty anulowania i przełączanie języka/stylu środowiska wykonawczego.
- **Akcje GitHub CI**: Zautomatyzowana bramka jakości CI wykonywana przy każdym żądaniu zatwierdzenia i ściągnięcia (`.github/workflows/ci.yml`).

---

## 10. Przestrzeń robocza Dart Pub, CLI, TUI i lokalny interfejs Live-API (`v1.7.0+`)

Aby osiągnąć **Pojedyncze źródło prawdy** w interfejsie Flutter GUI, natywnym interfejsie CLI i wielostylowym TUI, PKScope wykorzystuje przestrzeń roboczą Dart Pub:
- **`packages/pkscope_core`** (100% czysty Dart): Domy `AppIdentity`, `CliConfig` (z aliasem walidacji kolizji/cyklu), modele domen (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO oparte na `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` i `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: Uwierzytelniona pętla zwrotna (`127.0.0.1`) HTTP + serwer WebSocket działający w graficznym interfejsie użytkownika komputera stacjonarnego, zabezpieczony 256-bitowym tokenem nośnika na sesję (`.runtime/server_session.json`), ścisła weryfikacja `Origin` przez WebSocket i jawna ochrona sieci LAN.
- **`packages/pkscope_cli`** (`pkscope`): natywny wieloplatformowy interfejs CLI (`dart build cli`) z `--json`, interaktywna `shell` REPL, niestandardowe aliasy poleceń, Launchery `gui`/`tui` i `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): Podwójnie buforowany interfejs terminala ANSI pozbawiony migotania z 4 przełączalnymi profilami renderowania (`modern`, `purist`, `classic`, `high-contrast`), obsługa myszy SGR, opcjonalny piksel półblokowy grafika i synchronizacja na żywo poprzez odpytywanie WebSocket `/ws` lub SQLite `PRAGMA data_version`.

Pełne wykorzystanie i szczegóły API są udokumentowane w [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
