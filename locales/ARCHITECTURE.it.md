# Architettura e Documentazione di Sistema di PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | **[🇮🇹 Italiano](ARCHITECTURE.it.md)** | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Questo documento descrive l'architettura tecnica, la persistenza dei dati, la sincronizzazione cloud, la modularizzazione e gli standard di codice di **PKScope** (precedentemente PokéVault). Serve agli sviluppatori e agli assistenti AI come riferimento principale per le decisioni di design e le estensioni.

---

## 1. Panoramica e Stack Tecnologico

PKScope è un'app compagna multipiattaforma per collezionisti di Pokémon (Living Dex, Forme, Shiny, Nastri e Marchi, Caccia allo Shiny).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Piattaforme di destinazione**: Windows (desktop), Android, iOS, macOS, Linux, Web
- **Gestione dello stato**: [Provider](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) con rigido incapsulamento dello stato (`UnmodifiableListView`)
- **Localizzazione (i18n) e core multilingue (v1.7.0)**:
 - [slang](https://pub.dev/packages/slang) per la localizzazione dell'interfaccia utente indipendente dal tipo (13 lingue supportate)
 - Disaccoppiamento completo di **Lingua dell'interfaccia utente dell'app** (`currentLanguage`) e **Lingua del franchising Pokémon** (`pokemonLanguage`)
 - Registro delle lingue dinamico tramite `lib/i18n/languages.json` e `LanguageRegistry` generato dal codice (`lib/i18n/language_registry.g.dart`)
 - Schema SQLite multilingue con 9 colonne di lingue in franchising (`name_<lang>`) in `pokedex.sqlite`
 - Pipeline di traduzione automatizzata multi-motore (`tool/translate_all.py`) con memorizzazione nella cache MD5, mascheramento token, `locales/` sincronizzazione dei documenti e compilazione slang
 - `IsolateTranslator` come bridge leggero per isolati in background indipendenti dall'interfaccia utente (`compute()`)
- **Persistenza e livello DAO**:
 - SQLite tramite `sqflite` (Android/iOS), `sqflite_common_ffi` (desktop) e `sqflite_common_ffi_web` (Web)
 - Modularizzato in dati mirati Oggetti di accesso: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` e `DatabaseMigrator`
 - `shared_preferences` per le impostazioni dell'applicazione e lo stato di onboarding
- **Sincronizzazione cloud**: Google Drive REST API v3 (cartella AppData) tramite `googleapis` e `googleapis_auth`, coordinato dal `GoogleDriveSyncCoordinator` dedicato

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

### 3.1 Data Access Objects (DAO)
Il precedente monolitico `DatabaseService` funge da facciata pulita e delega tutte le query a DAO specializzati:
- **`PokemonDao`**: gestisce tutte le operazioni di lettura su `pokedex.sqlite`. Incapsula cache in memoria per Pokémon, attacchi, nastri, palline, forme e lucchetti lucenti.
- **`UserDexDao`**: Responsabile di tutte le operazioni CRUD sulle tabelle utente in `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), inclusa la pulizia dei record orfani.
- **`ShinyHuntDao`**: Gestisce Shiny Hunt attive e archiviate, fasi di caccia e contromutazioni incrementali.
- **`CloudSyncDao`**: Fornisce `exportCloudSyncData()` e transazionale `mergeCloudSyncData()` con verifica dinamica della colonna `PRAGMA table_info` per la compatibilità dello schema bidirezionale.
- **`DatabaseMigrator`**: incapsula le migrazioni dello schema (da v1 a v30+), generazione di indici (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) e gestori di downgrade non distruttivi.

### 3.2 Portabilità e risoluzione del percorso (`DatabasePathHelper`)
In conformità con le linee guida sulla qualità del repository, i database vengono archiviati in modo portabile nella sottodirectory `database/`, **mai** nella cartella Documenti del sistema operativo dell'utente:
- **Ambiente di sviluppo (desktop)**: `<project_root>/database/` (rilevato tramite la presenza di `pubspec.yaml`).
- **Release / Portable Executable (Desktop)**: `<exe_dir>/database/` direttamente adiacente al file binario dell'applicazione.
- **Read-Only Fallback**: se la directory di esecuzione è protetta da scrittura (ad esempio `C:\Program Files`), l'applicazione automaticamente ritorna a `<application_support_dir>/database/`.
- **Migrazione legacy**: se nella cartella Documenti di Windows sono presenti database legacy, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` li migra in modo trasparente, confronta i timestamp delle modifiche e crea backup di sicurezza con timestamp (`.bak_<timestamp>`).
- **Isolamento test parallelo**: Durante l'esecuzione automatizzata dei test, `DatabasePathHelper` isola dinamicamente i percorsi dei database di test in base all'ID processo (`pokevault_test_dbs/proc_$pid`) per evitare collisioni di blocchi e condizioni di competizione.

---

## 4. Gestione dello Stato, Incapsulamento e Coordinamento

### 4.1 Incapsulamento dello stato con `UnmodifiableListView`
In `DexProvider`, le raccolte di stati modificabili (`_userDexes`, `_folders`) sono private. I getter pubblici restituiscono visualizzazioni non modificabili di sola lettura (`UnmodifiableListView`). Le mutazioni di stato avvengono esclusivamente attraverso metodi di dominio dedicati (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), prevenendo effetti collaterali e mutazioni in memoria non coordinate.

### 4.2 `GoogleDriveSyncCoordinator`
La sincronizzazione del cloud è separata da `DexProvider` nell'`GoogleDriveSyncCoordinator` autonomo:
- **Caricamento antirimbalzo**: impedisce la limitazione dell'API e le condizioni di gara remote durante i clic rapidi dell'utente tramite un debouncer temporizzato.
- **Sincronizzazione periodica**: timer in background configurabile per recuperare e applicare aggiornamenti da altri dispositivi.
- **Lifecycle Flush**: quando l'app viene messa in pausa o sospesa (`AppLifecycleState.paused` / `inactive`), le modifiche non persistenti vengono immediatamente scaricate su Google Drive.
- **Hook Chain**: hook di pre e post-elaborazione (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) disaccoppia la sincronizzazione dello stato dalle chiamate di rete.

---

## 5. Logica di calcolo, separazione e sicurezza degli isolati

Le operazioni ad alta intensità di calcolo sono modularizzate e rafforzate per l'esecuzione in background (`compute()`):

1. **`DexBoxPacker`**:
 - Calcola la distribuzione degli elenchi di Pokémon in box PC standard da 30 slot (`generateBoxesIsolateTask`).
 - Supporta layout di box dinamici (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 - Le precostruzioni `DexDisplayEntry` visualizzano i modelli all'interno degli isolati dello sfondo (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 - Utilità di calcolo matematico per trascinamento multiplo, scambio di slot, chiusura degli spazi e riposizionamenti tra caselle.
4. **`IsolateTranslator` (i18n Bridge)**:
 - Gli isolati in background non hanno contesti dell'interfaccia utente Flutter (`BuildContext`). `IsolateTranslator` fornisce traduzioni di stringhe indipendenti dai tipi per aree, moduli e intestazioni di caselle senza accedere ai singleton dell'interfaccia utente.

---

## 6. Modularizzazione dell'UI e Modello di Interazione

L'interfaccia utente è suddivisa in sotto-widget modulari:

### 6.1 `BoxActionDelegate` & `DexBoxView`
La vista PC Box (`DexBoxView`) è disaccoppiata dalla logica aziendale tramite l'interfaccia `BoxActionDelegate`:
- `DexBoxHeader`: navigazione, titolo della casella e completezza statistiche.
- `DexBoxGrid`: griglia reattiva 6x5 con dimensionamento automatico dei vincoli del viewport.
- `DexBoxSlotItem`: slot Pokémon individuale con sprite, indicatori di tipo, indicatori luminosi e feedback drag-and-drop.

### 6.2 Finestre di dialogo e schermate modulari
- **Schede di completamento Dex**: suddivise in `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` e pittori di tele personalizzati (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Modulo Shiny Hunt**: suddiviso in `HuntCounterControls` (display ampio, pulsanti di conteggio), `HuntOddsCard` (probabilità) e `HuntGameMethodSelector` (edizione del gioco e metodi preimpostati).
- **Schermata principale**: navigazione disaccoppiata da `HomeDexTreeView` con riordino semplice tramite trascinamento.

---

## 7. Pipeline di database offline (`tool/data_pipeline/`)

Il database di riferimento principale `assets/db/pokedex.sqlite` è compilato tramite una pipeline Python:
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` esegue l'intera pipeline (web scraping, sincronizzazione dei sottomoduli, creazione del database, popolamento multilingue, alberi di evoluzione, Shiny Lock e ottimizzazione dell'indice SQLite) in modo deterministico.
- **Pipeline Fasi**:
 1. `python update_data.py`: scarica dump wiki esterni, fogli di corrispondenza legali e aggiorna il sottomodulo PokeAPI.
 2. `python tool/data_pipeline/build_database.py`: aggrega tutte le fonti e crea il database SQLite.
 3. `python tool/data_pipeline/update_pokemon_languages.py`: sincronizza i nomi delle specie localizzate per tutte e 9 le lingue del franchising nelle colonne `name_<lang>`.
 4. `python tool/data_pipeline/update_evolutions_db.py`: inserisce catene di evoluzione strutturate da record PokeAPI grezzi.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: integra serrature lucide per speciali forme di cap, varianti cosplay e scambi in-game.
 6. `python tool/data_pipeline/optimize_databases.py`: crea indici di copertura, esegue `ANALYZE` e compatta l'archiviazione tramite `VACUUM`.

Istruzioni dettagliate per gli sviluppatori sono disponibili in [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.it.md).

---

## 8. Architettura multilingue e di traduzione (`tool/translate_all.py`)

PKScope v1.7.0 include una pipeline automatizzata per la localizzazione e la documentazione:

### 8.1 Selezione della lingua disaccoppiata
- **Lingua UI (`currentLanguage`)**: controlla tutti gli elementi dell'interfaccia, i menu, le finestre di dialogo e le impostazioni (supporta 13 lingue tramite `slang`).
- **Lingua Pokémon (`pokemonLanguage`)**: controlla i Pokémon nomi, forme e marchi indipendentemente dalla lingua dell'interfaccia utente (ad esempio interfaccia utente tedesca con nomi Pokémon inglesi o giapponesi). Se impostato su `'auto'`, segue la lingua dell'interfaccia utente se esistono nomi di franchising ufficiali, ricorrendo all'inglese (`resolveEffectivePokemonLanguage`).

### 8.2 Configurazione e generazione di codice
- **`lib/i18n/languages.json`**: configurazione JSON centrale di tutte le lingue supportate con codici ISO, bandiere, nomi nativi, stato di franchising (`isPokemonFranchise`) e codici slang.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: codice generato da `languages.json` da `translate_all.py`, che fornisce elenchi indipendenti dai tipi e metodi di ricerca per widget e provider.

### 8.3 Pipeline di traduzione automatizzata
- **Multi-Engine Cascade**: traduzione a cascata gratuita (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) con supporto API DeepL opzionale (`DEEPL_API_KEY`).
- **Token e Plural Protection**: Maschere segnaposto slang (`{name}`, `{count}`), plurali ICU e caratteri di fine riga (`\n`) prima della trasmissione, ripristinandoli successivamente senza perdite.
- **MD5 Caching e anti-avvelenamento**: memorizza nella cache le traduzioni in `tool/.translation_cache.json` e impedisce alle stringhe di origine identiche o non riuscite di avvelenare la cache voci.
- **`locales/` Sincronizzazione dei documenti**: la documentazione Markdown viene mantenuta in modo pulito nelle directory `locales/` organizzate; i relativi link interni e i banner di cambio lingua vengono riscritti dinamicamente.

---

## 9. Garanzia di Qualità e Porta di Qualità a Tolleranza Zero

PKScope impone severi standard di qualità tramite lo sviluppo guidato dai test (TDD) e gate di qualità automatizzati:

- **Test automatizzati**: oltre **1.880+ test** (`flutter test`) più test del pacchetto pure-Dart workspace (`dart test` in `pkscope_core`, `pkscope_cli`, `pkscope_tui`) con una **percentuale di superamento del 100%**, più unit test Python autonomi (`test/tool/`).
- **Analisi statica**: `flutter analyze` e `dart analyze --fatal-infos` in tutti i pacchetti dell'area di lavoro con **0 errori, 0 avvisi e 0 lanugine**.
- **Resilienza multipiattaforma**: test di stress limite per dimensioni dello schermo estreme (320x480 fino a 4K), dimensioni del buffer del terminale (40x12 fino a 160x50), cancellazioni rapide dei gesti e cambio di lingua/stile di runtime.
- **GitHub Actions CI**: gate di qualità CI automatizzato eseguito su ogni richiesta di commit e pull (`.github/workflows/ci.yml`).

---

## 10. Area di lavoro Dart Pub, CLI, TUI e API live locale (`v1.7.0+`)

Per ottenere un'**unica fonte di verità** attraverso la GUI Flutter, la CLI nativa e l'interfaccia utente multi-stile, PKScope utilizza un'area di lavoro Dart Pub:
- **`packages/pkscope_core`** (Dart puro al 100%): Case `AppIdentity`, `CliConfig` (con convalida di collisione/ciclo di alias), modelli di dominio (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO basati su `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` e `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: server HTTP + WebSocket di loopback autenticato (`127.0.0.1`) in esecuzione all'interno della GUI desktop, protetto con un token Bearer a 256 bit per sessione (`.runtime/server_session.json`), verifica rigorosa del WebSocket `Origin` e protezione LAN con consenso esplicito.
- **`packages/pkscope_cli`** (`pkscope`): CLI nativa multipiattaforma (`dart build cli`) con `--json`, interattivo `shell` REPL, alias di comando personalizzati, `gui`/`tui` launcher e `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): interfaccia utente del terminale ANSI a doppio buffer senza sfarfallio con 4 profili di rendering commutabili (`modern`, `purist`, `classic`, `high-contrast`), supporto per mouse SGR, pixel art a mezzo blocco opzionale e sincronizzazione live tramite WebSocket `/ws` o polling SQLite `PRAGMA data_version`.

L'utilizzo completo e i dettagli API sono documentati in [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
