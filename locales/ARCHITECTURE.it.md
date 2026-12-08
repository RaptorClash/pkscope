# Architettura e Documentazione di Sistema di PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | **[🇮🇹 Italiano](ARCHITECTURE.it.md)** | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Questo documento descrive l'architettura tecnica, la persistenza dei dati, la sincronizzazione cloud, la modularizzazione e gli standard di codice di **PKScope** (precedentemente PokéVault). Serve agli sviluppatori e agli assistenti AI come riferimento principale per le decisioni di design e le estensioni.

---

## 1. Panoramica e Stack Tecnologico

PKScope è un'app compagna multipiattaforma per collezionisti di Pokémon (Living Dex, Forme, Shiny, Nastri e Marchi, Caccia allo Shiny).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Piattaforme di destinazione**: Windows (desktop), Android, iOS, macOS, Linux, Web
- **Gestione dello stato**: [Provider](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) con rigido incapsulamento dello stato (`UnmodifyingListView`)
- **Localizzazione (i18n) e Multi-Language Core (v1.7.0)**:
 - [slang](https://pub.dev/packages/slang) per la localizzazione dell'interfaccia utente indipendente dal tipo (13 lingue supportate)
 - Disaccoppiamento completo di **Lingua dell'interfaccia utente dell'app** (`currentLanguage`) e **Pokémon Franchise Language** (`pokemonLanguage`)
 - Registro delle lingue dinamico tramite `lib/i18n/linguals.json` e codice generato `LanguageRegistry` (`lib/i18n/lingual_registry.g.dart`)
 - Schema SQLite multilingue con 9 colonne di lingue in franchising (`name_<lang>`) in `pokedex.sqlite`
 - Pipeline di traduzione automatizzata multi-motore (`tool/translate_all.py`) con caching MD5, mascheramento dei token, documenti `locales/` sincronizzazione e compilazione slang
 - `IsolateTranslator` come ponte leggero per isolati in background indipendenti dall'interfaccia utente (`compute()`)
- **Persistenza e livello DAO**:
 - SQLite tramite `sqflite` (Android/iOS), `sqflite_common_ffi` (desktop) e `sqflite_common_ffi_web` (Web)
 - Modularizzato in oggetti di accesso ai dati mirati: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` e `DatabaseMigrator`
 - `shared_preferences` per le impostazioni dell'applicazione e lo stato di onboarding
- **Sincronizzazione cloud**: API REST di Google Drive v3 (cartella AppData) tramite `googleapis` e `googleapis_auth`, coordinata dal `GoogleDriveSyncCoordinator` dedicato

---

## 2. Architettura del Sistema

Il diagramma seguente visualizza l'architettura a strati di PKScope, la separazione dei componenti UI tramite delegati, lo scarico dei task ad alto carico computazionale con isolate e il livello modulare del database DAO:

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

## 3. Architettura del Database e Modello DAO (Dual-SQLite)

PKScope distingue rigorosamente tra dati di riferimento statici e immutabili del franchise e dati dinamici di tracciamento dell'utente:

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

### 3.1 Oggetti di accesso ai dati (DAO)
Il precedente `DatabaseService` monolitico funge da facciata pulita e delega tutte le query a DAO specializzati:
- **`PokemonDao`**: gestisce tutte le operazioni di lettura su `pokedex.sqlite`. Incapsula cache in memoria per Pokémon, attacchi, nastri, palline, moduli e lucchetti lucidi.
- **`UserDexDao`**: Responsabile di tutte le operazioni CRUD sulle tabelle utente in `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), incluso il record orfano cleanup.
- **`ShinyHuntDao`**: gestisce Shiny Hunt attivi e archiviati, fasi di ricerca e contromutazioni incrementali.
- **`CloudSyncDao`**: Fornisce `exportCloudSyncData()` e `mergeCloudSyncData()` transazionale con verifica dinamica della colonna `PRAGMA table_info` per la compatibilità dello schema bidirezionale.
- **`DatabaseMigrator`**: incapsula le migrazioni dello schema (da v1 a v30+), la generazione di indici (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) e gestori di downgrade non distruttivi.

### 3.2 Portabilità e risoluzione del percorso (`DatabasePathHelper`)
In conformità con le linee guida sulla qualità del repository, i database vengono archiviati in modo portabile nella sottodirectory `database/`, **mai** nella cartella Documenti del sistema operativo dell'utente:
- **Ambiente di sviluppo (desktop)**: `<project_root>/database/` (rilevato tramite la presenza di `pubspec.yaml`).
- **Release / Portable Executable (Desktop)**: `<exe_dir>/database/` direttamente adiacente al file binario dell'applicazione.
- **Read-Only Fallback**: se la directory di esecuzione è protetta da scrittura (ad esempio `C:\Program Files`), l'applicazione torna automaticamente a `<application_support_dir>/database/`.
- **Legacy Migration**: se esistono database legacy nella cartella Documenti di Windows, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` li migra in modo trasparente, confronta i timestamp delle modifiche e crea backup di sicurezza con timestamp (`.bak_<timestamp>`).
- **Isolamento test parallelo**: durante l'esecuzione automatizzata del test, `DatabasePathHelper` isola dinamicamente i percorsi del database di test in base all'ID del processo (`pokevault_test_dbs/proc_$pid`) per prevenire collisioni di blocchi e condizioni di competizione.

---

## 4. Gestione dello Stato, Incapsulamento e Coordinamento

### 4.1 Incapsulamento dello Stato con `UnmodifiableListView`
In `DexProvider`, le collezioni di stato mutabili (`_userDexes`, `_folders`) sono private. I getter pubblici restituiscono viste di sola lettura non modificabili (`UnmodifiableListView`). Le mutazioni dello stato avvengono esclusivamente tramite metodi dedicati del dominio (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), prevenendo effetti collaterali e mutazioni in memoria non coordinate.

### 4.2 `GoogleDriveSyncCoordinator`
La sincronizzazione cloud è separata da `DexProvider` nel autonomo `GoogleDriveSyncCoordinator`:
- **Caricamento con Debounce**: Previene il throttling delle API e le condizioni di gara remote durante clic rapidi dell'utente tramite un debounce temporizzato.
- **Sincronizzazione Periodica**: Timer in background configurabile per recuperare e applicare aggiornamenti da altri dispositivi.
- **Flush del Ciclo di Vita**: Quando l'app si mette in pausa o sospende (`AppLifecycleState.paused` / `inactive`), le modifiche non persistite vengono salvate immediatamente su Google Drive.
- **Catena di Hook**: Hook di pre- e post-elaborazione (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) separano la sincronizzazione dello stato dalle chiamate di rete.

---

## 5. Logica di calcolo, separazione e sicurezza degli isolati

Le operazioni intensive dal punto di vista computazionale sono modularizzate e rinforzate per l'esecuzione in background (`compute()`):

1. **`DexBoxPacker`**:
   - Calcola la distribuzione delle liste di Pokémon nelle scatole PC standard da 30 slot (`generateBoxesIsolateTask`).
   - Supporta layout dinamici delle scatole (Kanto, Johto, Living Dex, Form Dex).

2. **`DexEntryBuilder`**:
   - Pre-costruisce i modelli di visualizzazione `DexDisplayEntry` all'interno di isolate in background (`buildEntriesIsolateTask`).

3. **`BoxSequenceCalculator`**:
   - Utility di calcolo matematico per multi-drag, scambio di slot, chiusura di gap e rilocazioni tra scatole.

4. **`IsolateTranslator` (i18n Bridge)**:
   - Gli isolate in background non hanno contesti UI Flutter (`BuildContext`). `IsolateTranslator` fornisce traduzioni di stringhe type-safe per regioni, forme e intestazioni di scatole senza accedere ai singleton UI.

---

## 6. Modularizzazione dell'UI e Modello di Interazione

L'interfaccia utente è suddivisa in sotto-widget modulari:

### 6.1 `BoxActionDelegate` & `DexBoxView`
La vista della scatola PC (`DexBoxView`) è separata dalla logica di business tramite l'interfaccia `BoxActionDelegate`:
- `DexBoxHeader`: Navigazione, titolo della scatola e statistiche di completezza.
- `DexBoxGrid`: Griglia reattiva 6x5 con dimensionamento automatico in base alla visualizzazione.
- `DexBoxSlotItem`: Slots individuali di Pokémon con sprite, indicatori di tipo, indicatori shiny e feedback drag-and-drop.

### 6.2 Dialoghi e Schermi Modulari
- **Schede di Completamento Dex**: Suddivise in `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` e pittori personalizzati per canvas (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Modulo Caccia Shiny**: Suddiviso in `HuntCounterControls` (grande display, pulsanti di conteggio), `HuntOddsCard` (probabilità) e `HuntGameMethodSelector` (preset di edizione e metodo di gioco).
- **Schermata Home**: Navigazione separata da `HomeDexTreeView` con riordino tramite trascinamento fluido.

---

## 7. Pipeline del Database Offline (`tool/data_pipeline/`)

Il database di riferimento principale `assets/db/pokedex.sqlite` è compilato tramite una pipeline Python:
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` esegue l'intera pipeline (web scraping, sincronizzazione dei sottomoduli, creazione del database, popolamento multilingue, alberi di evoluzione, Shiny Lock e ottimizzazione dell'indice SQLite) deterministicamente.
- **Fasi della pipeline**:
 1. `python update_data.py`: scarica dump wiki esterni, ball sheet di corrispondenza legale e aggiorna il sottomodulo PokeAPI.
 2. `python tool/data_pipeline/build_database.py`: aggrega tutte le fonti e crea SQLite database.
 3. `python tool/data_pipeline/update_pokemon_lang records.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: integra lucchetti lucidi per forme speciali di cap, varianti cosplay e scambi in-game.
 6. `python tool/data_pipeline/optimize_databases.py`: crea indici di copertura, esegue `ANALYZE` e compatta l'archiviazione tramite "VUOTO".

Istruzioni dettagliate per gli sviluppatori sono disponibili in [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.it.md).

---

## 8. Architettura Multilingue e di Traduzione (`tool/translate_all.py`)

PKScope v1.7.0 include una pipeline automatizzata per la localizzazione e la documentazione:

### 8.1 Selezione della Lingua Svincolata
- **Lingua dell'Interfaccia (`currentLanguage`)**: Controlla tutti gli elementi dell'interfaccia, i menu, le finestre di dialogo e le impostazioni (supporta 13 lingue tramite `slang`).
- **Lingua dei Pokémon (`pokemonLanguage`)**: Controlla i nomi, le forme e i marchi dei Pokémon indipendentemente dalla lingua dell'interfaccia (es. UI in tedesco con nomi dei Pokémon in inglese o giapponese). Se impostato su `'auto'`, segue la lingua dell'interfaccia se esistono nomi ufficiali del franchise, altrimenti ricade sull'inglese (`resolveEffectivePokemonLanguage`).

### 8.2 Configurazione e Generazione del Codice
- **`lib/i18n/languages.json`**: Configurazione JSON centrale di tutte le lingue supportate con codici ISO, bandiere, nomi nativi, stato del franchise (`isPokemonFranchise`) e codici gergali.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: Generato dal codice da `languages.json` tramite `translate_all.py`, fornendo liste type-safe e metodi di ricerca per widget e provider.

### 8.3 Pipeline di Traduzione Automatica
- **Cascata Multi-Motore**: Cascata di traduzione gratuita (Bing $ightarrow$ Google $ightarrow$ MyMemory) con supporto opzionale all'API DeepL (`DEEPL_API_KEY`).
- **Protezione di Token e Plurali**: Maschera i segnaposto dello slang (`{name}`, `{count}`), i plurali ICU e le nuove righe (`\n`) prima della trasmissione, ripristinandoli senza perdite successivamente.
- **Caching MD5 & Anti-Poisoning**: Salva le traduzioni nella cache `tool/.translation_cache.json` e impedisce che stringhe sorgente fallite o identiche avvelenino le voci della cache.
- **Sincronizzazione Documenti `locales/`**: La documentazione Markdown viene mantenuta ordinata in directory `locales/` organizzate; i collegamenti interni relativi e i banner per il cambio lingua vengono riscritti dinamicamente.

---

## 9. Garanzia di Qualità e Porta di Qualità a Tolleranza Zero

PKScope impone severi standard di qualità tramite lo sviluppo guidato dai test (TDD) e gate di qualità automatizzati:

- **Test automatizzati**: Oltre **1.880+ test** (`flutter test`) più test del pacchetto pure-Dart workspace (`dart test` in `pkscope_core`, `pkscope_cli`, `pkscope_tui`) con una **percentuale di superamento del 100%**, più unit test Python indipendenti (`test/tool/`).
- **Analisi statica**: `flutter analyze` e `dart analizza --fatal-infos` in tutti i pacchetti dell'area di lavoro con **0 errori, 0 avvisi e 0 lanci**.
- **Resilienza multipiattaforma**: stress test di confine per dimensioni estreme dello schermo (320x480 fino a 4K), dimensioni del buffer del terminale (40x12 fino a 160x50), cancellazioni rapide dei gesti e cambio di lingua/stile di runtime.
- **GitHub Actions CI**: gate di qualità CI automatizzato eseguito su ogni richiesta di commit e pull (`.github/workflows/ci.yml`).

---

## 10. Area di lavoro Dart Pub, CLI, TUI e API live locale (`v1.7.0+`)

Per ottenere un'**unica fonte di verità** attraverso la GUI di Flutter, la CLI nativa e l'interfaccia utente multi-stile, PKScope utilizza un'area di lavoro Dart Pub:
- **`packages/pkscope_core`** (Dart puro al 100%): ospita `AppIdentity`, `CliConfig` (con convalida di collisioni/cicli di alias), modelli di dominio (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO basati su `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` e `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: server HTTP + WebSocket di loopback autenticato in esecuzione all'interno della GUI desktop, protetto con un token Bearer a 256 bit per sessione (`.runtime/server_session.json`), verifica rigorosa dell'"Origine" WebSocket ed esplicito protezione LAN attiva.
- **`packages/pkscope_cli`** (`pkscope`): CLI nativa multipiattaforma (`dart build cli`) con `--json`, `shell` REPL interattiva, alias di comandi personalizzati, lanciatori `gui`/`tui` e `percorso di installazione`.
- **`packages/pkscope_tui`** (`pkscope-tui`): interfaccia utente terminale ANSI a doppio buffer senza sfarfallio con 4 profili di rendering commutabili (`modern`, `purist`, `classic`, `high-contrast`), supporto mouse SGR, pixel art a mezzo blocco opzionale e sincronizzazione live tramite WebSocket "/ws" o polling SQLite "PRAGMA data_version".

L'utilizzo completo e i dettagli API sono documentati in [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
