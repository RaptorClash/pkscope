# PKScope-architectuur en systeemdocumentatie

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | **[🇳🇱 Nederlands](ARCHITECTURE.nl.md)** | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Dit document beschrijft de technische architectuur, datapersistentie, cloudsynchronisatie, modularisatie en codestandaarden van **PKScope** (voorheen PokéVault). Het dient ontwikkelaars en AI-assistenten als primair referentiepunt voor ontwerpbeslissingen en uitbreidingen.

---

## 1. Overzicht en technologiestapel

PKScope is een platformonafhankelijke begeleidende app voor Pokémon-verzamelaars (Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Doelplatforms**: Windows (Desktop), Android, iOS, macOS, Linux, Web
- **Statusbeheer**: [Provider](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) met strikte inkapseling van de status (`UnmodifiableListView`)
- **Lokalisatie (i18n) en meertalige kern (v1.7.0)**:
 - [jargon](https://pub.dev/packages/slang) voor typeveilige UI-lokalisatie (13 ondersteunde talen)
 - Volledige ontkoppeling van **App UI Language** (`currentLanguage`) en **Pokémon Franchise Language** (`pokemonLanguage`)
 - Dynamische taalregistratie via `lib/i18n/talen.json` en door code gegenereerde `LanguageRegistry` (`lib/i18n/lingual_registry.g.dart`)
 - Meertalig SQLite-schema met 9 franchisetaalkolommen (`name_<lang>`) in `pokedex.sqlite`
 - Geautomatiseerde multi-engine vertaalpijplijn (`tool/translate_all.py`) met MD5-caching, tokenmaskering, `locales/` documentsynchronisatie en Slang compilatie
 - `IsolateTranslator` als een lichtgewicht brug voor UI-onafhankelijke achtergrondisolaten (`compute()`)
- **Persistentie en DAO-laag**:
 - SQLite via `sqflite` (Android/iOS), `sqflite_common_ffi` (Desktop) en `sqflite_common_ffi_web` (Web)
 - Gemoduleerd in gerichte gegevenstoegangsobjecten: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` en `DatabaseMigrator`
 - `shared_preferences` voor applicatie-instellingen en onboarding-status
- **Cloudsynchronisatie**: Google Drive REST API v3 (AppData-map) via `googleapis` & `googleapis_auth`, gecoördineerd door de speciale `GoogleDriveSyncCoordinator`

---

## 2. Systeemarchitectuur

Het volgende diagram visualiseert de gelaagde architectuur van PKScope, de scheiding van UI-componenten via afgevaardigden, het ontlasten van rekenintensieve isolatietaken en de modulaire DAO-databaselaag:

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

## 3. Databasearchitectuur en DAO-model (Dual-SQLite)

PKscope maakt strikt onderscheid tussen onveranderlijke statische franchisereferentiegegevens en dynamische gebruikersvolggegevens:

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

### 3.1 Data Access Objects (DAO's)
De voormalige monolithische `DatabaseService` dient als een schone façade en delegeert alle vragen aan gespecialiseerde DAO's:
- **`PokemonDao`**: handelt alle leesbewerkingen tegen `pokedex.sqlite` af. Bevat caches in het geheugen voor Pokémon, aanvallen, linten, ballen, formulieren en glimmende sloten.
- **`UserDexDao`**: verantwoordelijk voor alle CRUD-bewerkingen op gebruikerstabellen in `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), inclusief het opschonen van weesrecords.
- **`ShinyHuntDao`**: Beheert actieve en gearchiveerde glanzende jachten, jachtfasen en incrementele tellermutaties.
- **`CloudSyncDao`**: Biedt `exportCloudSyncData()` en transactionele `mergeCloudSyncData()` met dynamische `PRAGMA table_info` kolomverificatie voor bidirectionele schemacompatibiliteit.
- **`DatabaseMigrator`**: Bevat schemamigraties (v1 naar v30+), het genereren van indexen (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) en niet-destructieve downgrade-handlers.

### 3.2 Portabiliteit en padresolutie (`DatabasePathHelper`)
In overeenstemming met de kwaliteitsrichtlijnen voor repository's worden databases overdraagbaar opgeslagen in de submap `database/`, **nooit** in de map met besturingssysteemdocumenten van de gebruiker:
- **Ontwikkelomgeving (bureaublad)**: `<project_root>/database/` (gedetecteerd via de aanwezigheid van `pubspec.yaml`).
- **Release / Portable Executable (Desktop)**: `<exe_dir>/database/` direct grenzend aan de binaire applicatie.
- **Read-Only Fallback**: Als de uitvoeringsmap tegen schrijven beveiligd is (bijvoorbeeld `C:\Program Files`), valt de applicatie automatisch terug naar `<application_support_dir>/database/`.
- **Legacy Migration**: Als er oudere databases bestaan in de map Windows Documents, migreert `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` deze transparant, vergelijkt wijzigingstijdstempels en maakt veiligheidsback-ups met tijdstempel (`.bak_<timestamp>`).
- **Parallelle testisolatie**: tijdens geautomatiseerde testuitvoering isoleert `DatabasePathHelper` testdatabasepaden dynamisch op basis van proces-ID (`pokevault_test_dbs/proc_$pid`) om lock-botsingen en race-omstandigheden te voorkomen.

---

## 4. Staatsbeheer, inkapseling en coördinatie

### 4.1 Statusinkapseling met `UnmodifiableListView`
In `DexProvider` zijn veranderlijke statusverzamelingen (`_userDexes`, `_folders`) privé. Publieke getters retourneren alleen-lezen, niet-wijzigbare weergaven (`UnmodifiableListView`). Statusmutaties vinden uitsluitend plaats via speciale domeinmethoden (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), waardoor bijwerkingen en ongecoördineerde mutaties in het geheugen worden voorkomen.

### 4.2 `GoogleDriveSyncCoordinator`
Cloudsynchronisatie is gescheiden van `DexProvider` in de autonome `GoogleDriveSyncCoordinator`:
- **Debounced Upload**: Voorkomt API-throttling en raceomstandigheden op afstand tijdens snelle gebruikersklikken via een getimede debouncer.
- **Periodieke synchronisatie**: Configureerbare achtergrondtimer om op te halen en updates van andere apparaten toepassen.
- **Lifecycle Flush**: wanneer de app pauzeert of opschort (`AppLifecycleState.paused` / `inactive`), worden niet-persistente wijzigingen onmiddellijk doorgestuurd naar Google Drive.
- **Hook Chain**: hooks voor en na verwerking (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) ontkoppelen status synchronisatie van netwerkoproepen.

---

## 5. Berekeningslogica, scheiding en isolatieveiligheid

Rekeningintensieve bewerkingen zijn gemodulariseerd en gehard voor uitvoering op de achtergrond (`compute()`):

1. **`DexBoxPacker`**:
 - Berekent de distributie van Pokémon-lijsten in standaard pc-boxen met 30 slots (`generateBoxesIsolateTask`).
 - Ondersteunt dynamische box-indelingen (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 - Vooraf gebouwde `DexDisplayEntry`-weergavemodellen in achtergrondisolaten (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 - Wiskundige berekeningshulpprogramma's voor multi-drag, slot swaps, gap-closing en cross-box-verplaatsingen.
4. **`IsolateTranslator` (i18n Bridge)**:
 - Achtergrondisolaten missen Flutter UI-contexten (`BuildContext`). `IsolateTranslator` biedt typeveilige tekenreeksvertalingen voor regio's, formulieren en boxheaders zonder toegang tot UI-singletons.

---

## 6. UI-modularisatie en interactiemodel

De gebruikersinterface is opgesplitst in modulaire subwidgets:

### 6.1 `BoxActionDelegate` & `DexBoxView`
De PC Box-weergave (`DexBoxView`) is losgekoppeld van de bedrijfslogica via de `BoxActionDelegate`-interface:
- `DexBoxHeader`: navigatie, boxtitel en volledigheidsstatistieken.
- `DexBoxGrid`: responsief 6x5-raster met automatisch grootte van viewport-beperking.
- `DexBoxSlotItem`: Individuele Pokémon-slot met sprites, typemarkeringen, glanzende indicatoren en feedback via slepen en neerzetten.

### 6.2 Modulaire dialogen en schermen
- **Dex-voltooiingskaarten**: opgedeeld in `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` en aangepaste canvasschilders (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Shiny Hunt-module**: uitgesplitst in `HuntCounterControls` (groot display, telknoppen), `HuntOddsCard` (kansen) en `HuntGameMethodSelector` (speleditie en voorinstellingen voor methoden).
- **Startscherm**: navigatie ontkoppeld van `HomeDexTreeView` met soepele herschikking via slepen en neerzetten.

---

## 7. Offline databasepijplijn (`tool/data_pipeline/`)

De kernreferentiedatabase `assets/db/pokedex.sqlite` wordt samengesteld via een Python-pijplijn:
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` voert de volledige pijplijn uit (webscrapen, submodulesynchronisatie, databaseopbouw, meertalige populatie, evolutiebomen, glanzende sloten en SQLite-indexoptimalisatie) deterministisch.
- **Pipeline Fasen**:
 1. `python update_data.py`: Downloadt externe wiki-dumps, legale matchende balbladen en werkt de PokeAPI-submodule bij.
 2. `python tool/data_pipeline/build_database.py`: Voegt alle bronnen samen en maakt de SQLite-database aan.
 3. `python tool/data_pipeline/update_pokemon_linguals.py`: Synchroniseert gelokaliseerde soortnamen voor alle 9 franchisetalen in `name_<lang>` kolommen.
 4. `python tool/data_pipeline/update_evolutions_db.py`: Injecteert gestructureerde evolutieketens uit onbewerkte PokeAPI-records.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: Integreert glimmende sloten voor speciale cap-vormen, cosplayvarianten en in-game transacties.
 6. `python tool/data_pipeline/optimize_databases.py`: Bouwt dekkingsindexen, voert `ANALYZE` uit en comprimeert opslag via `VACUUM`.

Gedetailleerde ontwikkelaarsinstructies zijn beschikbaar in [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.nl.md).

---

## 8. Meertalige en vertaalarchitectuur (`tool/translate_all.py`)

PKscope v1.7.0 beschikt over een geautomatiseerde lokalisatie- en documentatiepijplijn:

### 8.1 Ontkoppelde taalselectie
- **UI-taal (`currentLanguage`)**: bestuurt alle interface-elementen, menu's, dialoogvensters en instellingen (ondersteunt 13 talen via `jargon`).
- **Pokémon-taal (`pokemonLanguage`)**: bestuurt de namen, vormen en markeringen van Pokémon, onafhankelijk van de UI-taal (bijvoorbeeld Duitse gebruikersinterface met Engelse of Japanse Pokémon namen). Wanneer ingesteld op `'auto'`, volgt het de UI-taal als er officiële franchisenamen bestaan, en valt terug naar het Engels (`resolveEffectivePokemonLanguage`).

### 8.2 Configuratie en code genereren
- **`lib/i18n/linguals.json`**: Centrale JSON-configuratie van alle ondersteunde talen met ISO-codes, vlaggen, native namen, franchisestatus (`isPokemonFranchise`) en jargoncodes.
- **`LanguageRegistry` (`lib/i18n/lingual_registry.g.dart`)**: Code-gegenereerd van `talen.json` door `translate_all.py`, dat typeveilige lijsten en opzoekmethoden voor widgets en providers biedt.

### 8.3 Geautomatiseerde vertaalpijplijn
- **Multi-Engine Cascade**: Gratis vertaalcascade (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) met optionele DeepL API-ondersteuning (`DEEPL_API_KEY`).
- **Token- en meervoudige bescherming**: Maskers Slang-plaatsaanduidingen (`{name}`, `{count}`), ICU-meervouden en nieuwe regels (`\n`) vóór verzending, en daarna zonder verlies herstellen.
- **MD5 Caching & Anti-Poisoning**: Slaat vertalingen op in `tool/.translation_cache.json` en voorkomt dat mislukte of identieke bronreeksen cache-items vergiftigen.
- **`locales/` Documentsynchronisatie**: Markdown-documentatie is netjes onderhouden in georganiseerde `locales/`-mappen; relatieve interne links en banners voor taalwisselaars worden dynamisch herschreven.

---

## 9. Kwaliteitsborging en nultolerantie-kwaliteitspoort

PKScope handhaaft strikte kwaliteitsnormen door middel van testgestuurde ontwikkeling (TDD) en geautomatiseerde kwaliteitspoorten:

- **Geautomatiseerde tests**: meer dan **1.880+ tests** (`flutter test`) plus pure-Dart-werkruimtepakkettests (`dart test` in `pkscope_core`, `pkscope_cli`, `pkscope_tui`) met een **100% slagingspercentage**, plus zelfstandige Python-eenheidstests (`test/tool/`).
- **Statische analyse**: `flutter analyse` en `dart analyse --fatal-infos` voor alle werkruimtepakketten met **0 fouten, 0 waarschuwingen en 0 lints**.
- **Veerkracht tussen platforms**: grensstresstests voor extreme schermafmetingen (320x480 tot 4K), terminalbuffergroottes (40x12 tot 160x50), snelle annulering van gebaren en wisselen van runtimetaal/stijl.
- **GitHub Actions CI**: Geautomatiseerde CI-kwaliteitspoort uitgevoerd bij elke commit- en pull-aanvraag (`.github/workflows/ci.yml`).

---

## 10. Dart Pub-werkruimte, CLI, TUI en lokale Live-API (`v1.7.0+`)

Om een **Single Source of Truth** te bereiken in de Flutter GUI, native CLI en multi-stijl TUI, gebruikt PKScope een Dart Pub-werkruimte:
- **`packages/pkscope_core`** (100% pure Dart): Huizen `AppIdentity`, `CliConfig` (met alias botsing/cyclusvalidatie), domeinmodellen (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), op `sqflite_common` gebaseerde DAO's, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` en `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: Geauthenticeerde loopback (`127.0.0.1`) HTTP + WebSocket-server draait binnen de desktop-GUI, beveiligd met een 256-bit Bearer-token per sessie (`.runtime/server_session.json`), strikte WebSocket `Origin` verificatie en expliciete opt-in LAN-bescherming.
- **`packages/pkscope_cli`** (`pkscope`): Cross-platform native CLI (`dart build cli`) met `--json`, interactieve `shell` REPL, aangepaste opdrachtaliassen, `gui`/`tui` launchers en `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): Flikkervrije, dubbelgebufferde ANSI-terminal-UI met 4 schakelbare renderprofielen (`modern`, `purist`, `classic`, `high-contrast`), SGR-muisondersteuning, optionele half-block pixel art en live-synchronisatie via WebSocket `/ws` of SQLite `PRAGMA data_version` polling.

Volledig gebruik en API-details zijn gedocumenteerd in [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
