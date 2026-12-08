# PKScope-Architektur und Systemdokumentation

> **Languages / Sprachen:** **[🇩🇪 Deutsch](ARCHITECTURE.de.md)** | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Dieses Dokument beschreibt die technische Architektur, Datenpersistenz, Cloud-Synchronisierung, Modularisierung und Codestandards von **PKScope** (ehemals PokéVault). Es dient Entwicklern und KI-Assistenten als primäre Referenz für Designentscheidungen und Erweiterungen.

---

## 1. Überblick und Technologie-Stack

PKScope ist eine plattformübergreifende Begleit-App für Pokémon-Sammler (Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK „^3.12“)
- **Zielplattformen**: Windows (Desktop), Android, iOS, macOS, Linux, Web
- **Statusverwaltung**: [Anbieter](https://pub.dev/packages/provider) („DexProvider“, „SettingsProvider“, „ShinyHuntProvider“, „TutorialProvider“, „ThemeProvider“) mit strenger Zustandskapselung („UnmodifiableListView“)
- **Lokalisierung (i18n) & Multi-Language Core (v1.7.0)**:
 – [Slang](https://pub.dev/packages/slang) für Typsichere UI-Lokalisierung (13 unterstützte Sprachen)
 – Vollständige Entkopplung von **App UI Language** (`currentLanguage`) und **Pokémon Franchise Language** (`pokemonLanguage`)
 - Dynamische Sprachregistrierung über `lib/i18n/linguals.json` und codegeneriertes `LanguageRegistry` (`lib/i18n/lingual_registry.g.dart`)
 – Mehrsprachiges SQLite-Schema mit 9 Franchise-Sprachspalten (`name_<lang>`) in `pokedex.sqlite`
 – Automatisierte Multi-Engine-Übersetzungspipeline (`tool/translate_all.py`) mit MD5-Caching, Token-Maskierung, `locales/`-Dokumentsynchronisierung und Slang Kompilierung
 – `IsolateTranslator` als leichte Brücke für UI-unabhängige Hintergrundisolate (`compute()`)
- **Persistenz- und DAO-Ebene**:
 - SQLite über `sqflite` (Android/iOS), `sqflite_common_ffi` (Desktop) und `sqflite_common_ffi_web` (Web)
 – Modularisiert in fokussierte Datenzugriffsobjekte: „PokemonDao“, „UserDexDao“, „ShinyHuntDao“, „CloudSyncDao“ und „DatabaseMigrator“
 – „shared_preferences“ für Anwendungseinstellungen und Onboarding-Status
- **Cloud-Synchronisierung**: Google Drive REST API v3 (AppData-Ordner) über „googleapis“ und „googleapis_auth“, koordiniert vom dedizierten „GoogleDriveSyncCoordinator“.

---

## 2. Systemarchitektur

Das folgende Diagramm veranschaulicht die geschichtete Architektur von PKScope, die Trennung von UI-Komponenten über Delegaten, die Auslagerung rechenintensiver Isolieraufgaben und die modulare DAO-Datenbankschicht:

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

## 3. Datenbankarchitektur und DAO-Modell (Dual-SQLite)

PKScope unterscheidet strikt zwischen unveränderlichen statischen Franchise-Referenzdaten und dynamischen Benutzer-Tracking-Daten:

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

### 3.1 Datenzugriffsobjekte (DAOs)
Der frühere monolithische „DatabaseService“ dient als saubere Fassade und delegiert alle Abfragen an spezialisierte DAOs:
- **`PokemonDao`**: Verarbeitet alle Lesevorgänge für „pokedex.sqlite“. Kapselt In-Memory-Caches für Pokémon, Angriffe, Bänder, Bälle, Formen und glänzende Schlösser.
- **`UserDexDao`**: Verantwortlich für alle CRUD-Vorgänge an Benutzertabellen in `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), einschließlich der Bereinigung verwaister Datensätze.
- **`ShinyHuntDao`**: Verwaltet aktive und archivierte Shiny Hunts, Hunting-Phasen und inkrementelle Zählermutationen.
- **`CloudSyncDao`**: Bietet `exportCloudSyncData()` und transaktionales `mergeCloudSyncData()` mit dynamischer `PRAGMA table_info`-Spaltenüberprüfung für bidirektionale Schemakompatibilität.
- **`DatabaseMigrator`**: Kapselt Schemamigrationen (v1 bis v30+), Indexgenerierung („ensureUserDataIndexes“, „ensureAppDatabaseIndexes“) und zerstörungsfreie Downgrade-Handler.

### 3.2 Portabilität und Pfadauflösung (`DatabasePathHelper`)
In Übereinstimmung mit den Repository-Qualitätsrichtlinien werden Datenbanken portierbar im Unterverzeichnis „database/“ gespeichert, **niemals** im Ordner „OS-Dokumente“ des Benutzers:
- **Entwicklungsumgebung (Desktop)**: „<project_root>/database/“ (erkannt durch das Vorhandensein von `pubspec.yaml`).
- **Release/Portable Executable (Desktop)**: `<exe_dir>/database/` direkt neben der Anwendungsbinärdatei.
- **Read-Only Fallback**: Wenn das Ausführungsverzeichnis schreibgeschützt ist (z. B. `C:\Program Files`), greift die Anwendung automatisch auf zurück `<application_support_dir>/database/`.
- **Legacy-Migration**: Wenn Legacy-Datenbanken im Windows-Dokumentordner vorhanden sind, migriert „DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()“ diese transparent, vergleicht Änderungszeitstempel und erstellt zeitgestempelte Sicherheitsbackups (`.bak_<timestamp>`).
- **Parallele Testisolierung**: Während der automatisierten Testausführung isoliert „DatabasePathHelper“ Testdatenbankpfade dynamisch nach Prozess-ID („pokevault_test_dbs/proc_$pid“), um Sperrkollisionen und Race-Bedingungen zu verhindern.

---

## 4. Zustandsverwaltung, Kapselung und Koordination

### 4.1 Zustandskapselung mit „UnmodifiableListView“
In „DexProvider“ sind veränderbare Zustandssammlungen („_userDexes“, „_folders“) privat. Öffentliche Getter geben schreibgeschützte, nicht veränderbare Ansichten („UnmodifiableListView“) zurück. Zustandsmutationen erfolgen ausschließlich über dedizierte Domänenmethoden („createUserDex“, „deleteFolder“, „updatePokemonStatus“) und verhindern so Nebenwirkungen und unkoordinierte In-Memory-Mutationen.

### 4.2 „GoogleDriveSyncCoordinator“
Die Cloud-Synchronisierung ist von „DexProvider“ in den autonomen „GoogleDriveSyncCoordinator“ getrennt:
- **Entprellter Upload**: Verhindert API-Drosselung und Remote-Race-Bedingungen bei schnellen Benutzerklicks über einen zeitgesteuerten Debouncer.
- **Periodische Synchronisierung**: Konfigurierbarer Hintergrund-Timer zum Abrufen und Updates von anderen Geräten anwenden.
- **Lifecycle Flush**: Wenn die App angehalten oder angehalten wird („AppLifecycleState.paused“ / „inactive“), werden nicht persistente Änderungen sofort an Google Drive übertragen.
- **Hook-Kette**: Vor- und Nachverarbeitungs-Hooks („registerBeforeUploadHook“, „registerCloudDataMergedHook“) entkoppeln die Statussynchronisierung vom Netzwerk Anrufe.

---

## 5. Berechnungslogik, Trennung und Isolationssicherheit

Rechenintensive Operationen werden modularisiert und für die Hintergrundausführung („compute()“) gehärtet:

1. **`DexBoxPacker`**:
 – Berechnet die Verteilung von Pokémon-Listen in Standard-PC-Boxen mit 30 Steckplätzen (`generateBoxesIsolateTask`).
 – Unterstützt dynamische Box-Layouts (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 – Erstellt vorab „DexDisplayEntry“-Ansichtsmodelle innerhalb von Hintergrundisolaten („buildEntriesIsolateTask“).
3. **`BoxSequenceCalculator`**:
 – Mathematische Berechnungsdienstprogramme für Multi-Drag, Slot-Swaps, Gap-Closing und Cross-Box-Verschiebungen.
4. **`IsolateTranslator` (i18n Bridge)**:
 – Hintergrundisoliert fehlende Flutter-UI-Kontexte (`BuildContext`). „IsolateTranslator“ bietet typsichere Zeichenfolgenübersetzungen für Regionen, Formulare und Box-Header, ohne auf UI-Singletons zuzugreifen.

---

## 6. UI-Modularisierung und Interaktionsmodell

Die Benutzeroberfläche ist in modulare Unter-Widgets zerlegt:

### 6.1 „BoxActionDelegate“ und „DexBoxView“
Die PC-Box-Ansicht („DexBoxView“) ist über die „BoxActionDelegate“-Schnittstelle von der Geschäftslogik entkoppelt:
- „DexBoxHeader“: Navigation, Boxtitel und Vollständigkeitsstatistiken.
- „DexBoxGrid“: Responsive 6x5-Raster mit automatischer Größenbeschränkung für Ansichtsfenster.
- „DexBoxSlotItem“: Individueller Pokémon-Slot mit Sprites, Typmarkierungen, glänzenden Indikatoren und Drag-and-Drop-Feedback.

### 6.2 Modulare Dialoge und Bildschirme
- **Dex Completion Cards**: Unterteilt in „CardAppearanceSection“, „CardTogglesSection“, „CardActionsBar“ und benutzerdefinierte Canvas-Maler („CardPainterRenderer“, „CardPokemonMosaic“, „CardStatsSummary“).
- **Shiny Hunt-Modul**: Aufgeschlüsselt in „HuntCounterControls“ (großes Display, Zählschaltflächen), „HuntOddsCard“ (Wahrscheinlichkeiten) und „HuntGameMethodSelector“ (Spieledition und Methodenvoreinstellungen).
- **Startbildschirm**: Von „HomeDexTreeView“ entkoppelte Navigation mit reibungsloser Drag-and-Drop-Neuordnung.

---

## 7. Offline-Datenbankpipeline (`tool/data_pipeline/`)

Die Kernreferenzdatenbank „assets/db/pokedex.sqlite“ wird über eine Python-Pipeline kompiliert:
- **All-in-One Runner**: „python tool/data_pipeline/run_pipeline.py“ führt die gesamte Pipeline (Web Scraping, Submodul-Synchronisierung, Datenbankaufbau, mehrsprachige Population, Evolutionsbäume, Shiny Locks und SQLite-Indexoptimierung) deterministisch aus.
- **Pipeline-Stufen**:
 1. „python update_data.py“: Lädt externe Wiki-Dumps und legal Matching Ball Sheets herunter und aktualisiert das PokeAPI-Submodul.
 2. „python tool/data_pipeline/build_database.py“: Aggregiert alle Quellen und erstellt die SQLite-Datenbank.
 3. „python tool/data_pipeline/update_pokemon_linguals.py`: Synchronisiert lokalisierte Artennamen für alle 9 Franchise-Sprachen in „name_<lang>“-Spalten.
 4. `python tool/data_pipeline/update_evolutions_db.py`: Fügt strukturierte Evolutionsketten aus rohen PokeAPI-Datensätzen ein.
 5. `python „tool/data_pipeline/update_cap_locks_and_trades.py“: Integriert glänzende Schlösser für spezielle Kappenformen, Cosplay-Varianten und In-Game-Trades.
 6. „python tool/data_pipeline/optimize_databases.py“: Erstellt abdeckende Indizes, führt „ANALYZE“ aus und komprimiert den Speicher über „VACUUM“.

Detaillierte Entwickleranweisungen finden Sie in [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.de.md).

---

## 8. Mehrsprachige und Übersetzungsarchitektur (`tool/translate_all.py`)

PKScope v1.7.0 verfügt über eine automatisierte Lokalisierungs- und Dokumentationspipeline:

### 8.1 Entkoppelte Sprachauswahl
- **UI-Sprache (`currentLanguage`)**: Steuert alle Oberflächenelemente, Menüs, Dialoge und Einstellungen (unterstützt 13 Sprachen über `slang`).
- **Pokémon-Sprache (`pokemonLanguage`)**: Steuert Pokémon-Namen, -Formen und -Markierungen unabhängig von der UI-Sprache (z. B. deutsche UI mit englischen oder japanischen Pokémon). Namen). Wenn es auf „auto“ gesetzt ist, folgt es der UI-Sprache, wenn offizielle Franchise-Namen vorhanden sind, und greift auf Englisch zurück („resolveEffectivePokemonLanguage“).

### 8.2 Konfiguration und Codegenerierung
- **`lib/i18n/linguals.json`**: Zentrale JSON-Konfiguration aller unterstützten Sprachen mit ISO-Codes, Flags, nativen Namen, Franchise-Status (`isPokemonFranchise`) und Slang-Codes.
- **`LanguageRegistry` (`lib/i18n/lingual_registry.g.dart`)**: Von „translate_all.py“ aus „sprachen.json“ generierter Code, der typsichere Listen und Suchmethoden für Widgets und Anbieter bereitstellt.

### 8.3 Automatisierte Übersetzungspipeline
- **Multi-Engine-Kaskade**: Kostenlose Übersetzungskaskade (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) mit optionaler DeepL-API-Unterstützung (`DEEPL_API_KEY`).
- **Token- und Pluralschutz**: Maskiert Slang-Platzhalter (`{name}`, `{count}`), ICU-Pluralformen und Zeilenumbrüche (`\n`) vor der Übertragung, die anschließend verlustfrei wiederhergestellt werden.
- **MD5 Caching & Anti-Poisoning**: Zwischenspeichert Übersetzungen in `tool/.translation_cache.json` und verhindert, dass fehlgeschlagene oder identische Quellzeichenfolgen Cache-Einträge vergiften.
- **`locales/` Dokumentsynchronisierung**: Markdown-Dokumentation wird sauber in organisierten „locales/“-Verzeichnissen verwaltet; Relative interne Links und Sprachumschalter-Banner werden dynamisch umgeschrieben.

---

## 9. Qualitätssicherung und Null-Toleranz-Qualitätstor

PKScope setzt strenge Qualitätsstandards durch testgetriebene Entwicklung (TDD) und automatisierte Qualitätstore durch:

- **Automatisierte Tests**: Über **1.880+ Tests** („Flutter-Test“) plus reine Dart-Workspace-Pakettests („Dart-Test“ in „pkscope_core“, „pkscope_cli“, „pkscope_tui“) mit einer **100-prozentigen Erfolgsquote**, plus eigenständige Python-Komponententests (`test/tool/`).
- **Statische Analyse**: „Flutter-Analyse“ und „dart analysieren --fatal-infos“ über alle Arbeitsbereichspakete hinweg mit **0 Fehlern, 0 Warnungen und 0 Lints**.
- **Plattformübergreifende Ausfallsicherheit**: Grenzbelastungstests für extreme Bildschirmabmessungen (320x480 bis 4K), Terminalpuffergrößen (40x12 bis 160x50), schnelle Gestenabbrüche und Laufzeitsprache/-stil Switching.
- **GitHub Actions CI**: Automatisiertes CI-Qualitätsgate, das bei jeder Commit- und Pull-Anfrage ausgeführt wird (`.github/workflows/ci.yml`).

---

## 10. Dart Pub Workspace, CLI, TUI und lokale Live-API (`v1.7.0+`)

Um eine **Single Source of Truth** über die Flutter-GUI, die native CLI und die Multi-Style-TUI zu erreichen, verwendet PKScope einen Dart Pub Workspace:
- **`packages/pkscope_core`** (100 % reines Dart): Enthält „AppIdentity“, „CliConfig“ (mit Alias-Kollisions-/Zyklusvalidierung), Domänenmodelle („Pokemon“, „UserDex“, „ShinyHunt“, „Ribbon“, „SpecialDexModels“, „sqflite_common“-basierte DAOs, „CoreDatabaseService“ (SQLite WAL + „PRAGMA data_version“), „CoreCalculators“, „CoreI18n“, „PathInstaller“, „ServerSessionStore“, „ApiEvent“ und „PKScopeApiClient“.
- **`lib/services/api/local_api_server.dart`**: Authentifizierter Loopback-HTTP + WebSocket-Server (`127.0.0.1`), der in der Desktop-GUI ausgeführt wird, gesichert mit einem 256-Bit-Bearer-Token pro Sitzung (`.runtime/server_session.json`), strikter WebSocket-Ursprungsüberprüfung und explizitem Opt-in-LAN-Schutz.
- **`packages/pkscope_cli`** (`pkscope`): Plattformübergreifende native CLI (`dart build cli`) mit `--json`, interaktivem `Shell`-REPL, benutzerdefinierten Befehlsaliasen, `gui`/`tui`-Launchern und `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): Flimmerfrei Doppelt gepufferte ANSI-Terminal-Benutzeroberfläche mit 4 umschaltbaren Renderprofilen („modern“, „puristisch“, „klassisch“, „hochkontrast“), SGR-Mausunterstützung, optionaler Halbblock-Pixelkunst und Live-Synchronisierung über WebSocket „/ws“ oder SQLite „PRAGMA data_version“-Abfrage.

Vollständige Nutzungs- und API-Details sind in [docs/CLI_AND_API.md](../docs/CLI_AND_API.md) dokumentiert.
