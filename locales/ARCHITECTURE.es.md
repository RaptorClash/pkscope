# Documentación de Arquitectura y Sistema de PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | **[🇪🇸 Español](ARCHITECTURE.es.md)** | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Este documento describe la arquitectura técnica, la persistencia de datos, la sincronización en la nube, la modularización y los estándares de código de **PKScope** (anteriormente PokéVault). Sirve a desarrolladores y asistentes de IA como referencia principal para decisiones de diseño y extensiones.

---

## 1. Descripción general y pila tecnológica

PKScope es una aplicación complementaria multiplataforma para coleccionistas de Pokémon (Living Dex, Formas, Brillantes, Cintas y Marcas, Captura de Brillantes).

- **Marco**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Plataformas de destino**: Windows (escritorio), Android, iOS, macOS, Linux, Web
- **Administración de estado**: [Proveedor](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) con encapsulación de estado estricta (`UnmodifiableListView`)
- **Localización (i18n) y núcleo multilingüe (v1.7.0)**:
 - [jerga](https://pub.dev/packages/slang) para localización de UI con seguridad de tipos (13 idiomas admitidos)
 - Desacoplamiento completo de **App UI Language** (`currentLanguage`) y **Pokémon Franchise Language** (`pokemonLanguage`)
 - Registro de idioma dinámico a través de `lib/i18n/languages.json` y generado por código `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 - Esquema SQLite multilingüe con 9 columnas de lenguaje de franquicia (`name_<lang>`) en `pokedex.sqlite`
 - Canal de traducción automatizado de múltiples motores (`tool/translate_all.py`) con almacenamiento en caché MD5, enmascaramiento de tokens, `locales/` sincronización de documentos y compilación de jerga
 - `IsolateTranslator` como un puente ligero para aislamientos de fondo independientes de la interfaz de usuario (`compute()`)
- **Persistencia y capa DAO**:
 - SQLite vía `sqflite` (Android/iOS), `sqflite_common_ffi` (Escritorio) y `sqflite_common_ffi_web` (Web)
 - Modularizado en objetos de acceso a datos enfocados: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` y `DatabaseMigrator`
 - `shared_preferences` para la configuración de la aplicación y el estado de incorporación
- **Sincronización en la nube**: Google Drive REST API v3 (carpeta AppData) a través de `googleapis` y `googleapis_auth`, coordinado por el `GoogleDriveSyncCoordinator` dedicado

---

## 2. Arquitectura del Sistema

El siguiente diagrama visualiza la arquitectura por capas de PKScope, la separación de componentes de la interfaz de usuario mediante delegados, la descarga de tareas de cálculo pesado a isolate, y la capa de base de datos DAO modular:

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

## 3. Arquitectura de la Base de Datos y Modelo DAO (Dual-SQLite)

PKScope distingue estrictamente entre los datos de referencia inmutables de la franquicia y los datos dinámicos de seguimiento del usuario:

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

### 3.1 Objetos de acceso a datos (DAO)
El antiguo monolítico `DatabaseService` sirve como una fachada limpia y delega todas las consultas a DAO especializados:
- **`PokemonDao`**: Maneja todas las operaciones de lectura contra `pokedex.sqlite`. Encapsula cachés en memoria para Pokémon, ataques, cintas, bolas, formas y candados brillantes.
- **`UserDexDao`**: Responsable de todas las operaciones CRUD en tablas de usuario en `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), incluida la limpieza de registros huérfanos.
- **`ShinyHuntDao`**: Administra búsquedas brillantes activas y archivadas, fases de búsqueda y contramutaciones incrementales.
- **`CloudSyncDao`**: Proporciona `exportCloudSyncData()` y `mergeCloudSyncData()` transaccional con `PRAGMA table_info` verificación de columna para compatibilidad de esquema bidireccional. 
- **`DatabaseMigrator`**: encapsula migraciones de esquema (v1 a v30+), generación de índice (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) y controladores de degradación no destructivos.

### 3.2 Portabilidad y resolución de ruta (`DatabasePathHelper`)
De conformidad con las pautas de calidad del repositorio, las bases de datos se almacenan de forma portátil en el subdirectorio `database/`, **nunca** en la carpeta Documentos del sistema operativo del usuario:
- **Entorno de desarrollo (escritorio)**: `<project_root>/database/` (detectado mediante la presencia de `pubspec.yaml`).
- **Versión/ejecutable portátil (escritorio)**: `<exe_dir>/database/` directamente adyacente al binario de la aplicación.
- **Reserva de solo lectura**: si el directorio de ejecución está protegido contra escritura (por ejemplo, `C:\Program Files`), la aplicación vuelve automáticamente a `<application_support_dir>/database/`.
- **Migración heredada**: si existen bases de datos heredadas en la carpeta Documentos de Windows, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` las migra de forma transparente, compara las marcas de tiempo de modificación y crea copias de seguridad con marca de tiempo (`.bak_<timestamp>`).
- **Aislamiento de pruebas paralelas**: durante la ejecución de pruebas automatizadas, `DatabasePathHelper` aísla las rutas de la base de datos de prueba dinámicamente por ID de proceso (`pokevault_test_dbs/proc_$pid`) para evitar colisiones de bloqueo y condiciones de carrera.

---

## 4. Gestión del Estado, Encapsulación y Coordinación

### 4.1 Encapsulación de estado con `UnmodifiableListView`
En `DexProvider`, las colecciones de estados mutables (`_userDexes`, `_folders`) son privadas. Los captadores públicos devuelven vistas no modificables de solo lectura (`UnmodifiableListView`). Las mutaciones de estado ocurren exclusivamente a través de métodos de dominio dedicados (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), lo que previene efectos secundarios y mutaciones en memoria descoordinadas.

### 4.2 `GoogleDriveSyncCoordinator`
La sincronización en la nube se separa de `DexProvider` en el `GoogleDriveSyncCoordinator` autónomo:
- **Carga antirrebote**: evita la limitación de API y las condiciones de carrera remota durante los clics rápidos del usuario a través de un antirrebote cronometrado.
- **Periódico Sincronización**: temporizador en segundo plano configurable para buscar y aplicar actualizaciones desde otros dispositivos.
- **Lifecycle Flush**: cuando la aplicación se pausa o suspende (`AppLifecycleState.paused` / `inactive`), los cambios no persistentes se descargan en Google Drive inmediatamente.
- **Hook Chain**: enlaces de procesamiento previo y posterior (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) desacopla la sincronización del estado de las llamadas de red.

---

## 5. Lógica de Computación, Separación y Seguridad de Islas

Las operaciones computacionalmente intensivas están modularizadas y reforzadas para la ejecución en segundo plano (`compute()`):

1. **`DexBoxPacker`**:
 - Calcula la distribución de listas de Pokémon en cajas de PC estándar de 30 ranuras (`generateBoxesIsolateTask`).
 - Admite diseños de cajas dinámicas (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 - Las compilaciones previas `DexDisplayEntry` ven modelos dentro de aislamientos de fondo (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 - Utilidades de cálculo matemático para arrastre múltiple, intercambios de ranuras, cierre de espacios y reubicaciones entre cajas.
4. **`IsolateTranslator` (i18n Bridge)**:
 - Los aislamientos de fondo carecen de contextos de interfaz de usuario de Flutter (`BuildContext`). `IsolateTranslator` proporciona traducciones de cadenas con seguridad de tipos para regiones, formularios y encabezados de cuadros sin acceder a elementos únicos de la interfaz de usuario.

---

## 6. Modularización de la IU y Modelo de Interacción

La interfaz de usuario se descompone en subwidgets modulares:

### 6.1 `BoxActionDelegate` & `DexBoxView`
La vista PC Box (`DexBoxView`) se desacopla de la lógica empresarial a través de la interfaz `BoxActionDelegate`:
- `DexBoxHeader`: navegación, título del cuadro y estadísticas de integridad.
- `DexBoxGrid`: Cuadrícula responsiva de 6x5 con tamaño de restricción de ventana gráfica automática. 
- `DexBoxSlotItem`: Ranura de Pokémon individual con sprites, marcadores de tipo, indicadores brillantes y comentarios de arrastrar y soltar.

### 6.2 Diálogos y pantallas modulares
- **Tarjetas de finalización Dex**: divididas en `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` y pintores de lienzos personalizados (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Módulo Shiny Hunt**: dividido en `HuntCounterControls` (pantalla grande, botones de conteo), `HuntOddsCard` (probabilidades) y `HuntGameMethodSelector` (edición del juego y ajustes preestablecidos de métodos).
- **Pantalla de inicio**: Navegación desacoplada de `HomeDexTreeView` con fluidez Reordenación con arrastrar y soltar.

---

## 7. Canalización de base de datos sin conexión (`tool/data_pipeline/`)

La base de datos de referencia principal `assets/db/pokedex.sqlite` se compila a través de una canalización de Python:
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` ejecuta toda la canalización (raspado web, sincronización de submódulos, creación de bases de datos, población en varios idiomas, árboles de evolución, bloqueos brillantes y optimización del índice SQLite) de forma determinista.
- **Pipeline Etapas**:
 1. `python update_data.py`: Descarga volcados de wiki externos, hojas de bolas de coincidencia legal y actualiza el submódulo PokeAPI.
 2. `python tool/data_pipeline/build_database.py`: Agrega todas las fuentes y crea la base de datos SQLite.
 3. `python tool/data_pipeline/update_pokemon_languages.py`: Sincroniza nombres de especies localizados para los 9 idiomas de la franquicia en `name_<lang>` columnas.
 4. `python tool/data_pipeline/update_evolutions_db.py`: Inyecta cadenas de evolución estructuradas a partir de registros PokeAPI sin procesar.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: Integra candados brillantes para formas de gorras especiales, variantes de cosplay y en el juego trades.
 6. `python tool/data_pipeline/optimize_databases.py`: crea índices de cobertura, ejecuta `ANALYZE` y compacta el almacenamiento a través de `VACUUM`.

Instrucciones detalladas para desarrolladores están disponibles en [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.es.md).

---

## 8. Arquitectura de traducción y varios idiomas (`tool/translate_all.py`)

PKScope v1.7.0 cuenta con un sistema automatizado de localización y documentación:

### 8.1 Selección de idioma desacoplado
- **Idioma de UI (`currentLanguage`)**: controla todos los elementos de la interfaz, menús, cuadros de diálogo y configuraciones (admite 13 idiomas a través de `slang`).
- **Idioma de Pokémon (`pokemonLanguage`)**: controla los nombres, formas y marcas de Pokémon independientemente del idioma de la interfaz de usuario (por ejemplo, interfaz de usuario alemana con nombres de Pokémon en inglés o japonés). Cuando se establece en `'auto'`, sigue el idioma de la interfaz de usuario si existen nombres de franquicia oficiales, volviendo al inglés (`resolveEffectivePokemonLanguage`).

### 8.2 Configuración y generación de código
- **`lib/i18n/languages.json`**: configuración JSON central de todos los idiomas admitidos con códigos ISO, banderas, nombres nativos, estado de franquicia (`isPokemonFranchise`) y códigos de jerga.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: código generado a partir de `languages.json` por `translate_all.py`, que proporciona listas con seguridad de tipos y métodos de búsqueda para widgets y proveedores.

### 8.3 Canalización de traducción automatizada
- **Cascada multimotor**: cascada de traducción gratuita (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) con compatibilidad opcional con API DeepL (`DEEPL_API_KEY`).
- **Protección de token y plural**: enmascara los marcadores de posición de jerga (`{name}`, `{count}`), plurales de ICU y nuevas líneas (`\n`) antes de la transmisión, restaurándolas sin pérdidas después.
- **MD5 Caching & Anti-Poisoning**: almacena en caché las traducciones en `tool/.translation_cache.json` y evita que cadenas de origen idénticas o fallidas envenenen las entradas de la caché.
- **`locales/` Sincronización de documentos**: la documentación de Markdown se mantiene limpia en directorios organizados `locales/`; Los enlaces internos relativos y los banners de cambio de idioma se reescriben dinámicamente.

---

## 9. Aseguramiento de la Calidad y Puerta de Calidad de Tolerancia Cero

PKScope aplica estrictos estándares de calidad mediante desarrollo guiado por pruebas (TDD) y controles de calidad automatizados:

- **Pruebas automatizadas**: más de **1880+ pruebas** (`flutter test`) más pruebas del paquete de espacio de trabajo puro de Dart (`dart test` en `pkscope_core`, `pkscope_cli`, `pkscope_tui`) con una **tasa de aprobación del 100%**, además de pruebas unitarias de Python independientes (`test/tool/`).
- **Análisis estático**: `flutter analyze` y `dart analyze --fatal-infos` en todos los paquetes de espacio de trabajo con **0 errores, 0 advertencias y 0 pelusas**.
- **Resiliencia multiplataforma**: pruebas de estrés de límites para dimensiones de pantalla extremas (320x480 hasta 4K), tamaños de búfer de terminal (40x12 hasta 160x50), cancelaciones rápidas de gestos y cambio de idioma/estilo en tiempo de ejecución.
- **GitHub Actions CI**: puerta de calidad de CI automatizada ejecutada en cada confirmación y solicitud de extracción (`.github/workflows/ci.yml`).

---

## 10. Espacio de trabajo de Dart Pub, CLI, TUI y API en vivo local (`v1.7.0+`)

Para lograr una **Fuente única de la verdad** en la GUI de Flutter, la CLI nativa y la TUI de múltiples estilos, PKScope utiliza un espacio de trabajo de Dart Pub:
- **`packages/pkscope_core`** (100% puro Dart): Casas `AppIdentity`, `CliConfig` (con validación de ciclo/colisión de alias), modelos de dominio (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO basados en `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` y `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: bucle invertido autenticado (`127.0.0.1`) Servidor HTTP + WebSocket que se ejecuta dentro de la GUI del escritorio, protegido con un token de portador de 256 bits por sesión (`.runtime/server_session.json`), verificación estricta de WebSocket `Origin` y protección LAN de suscripción explícita.
- **`packages/pkscope_cli`** (`pkscope`): CLI nativa multiplataforma (`dart build cli`) con `--json`, REPL interactivo `shell`, alias de comandos personalizados, lanzadores `gui`/`tui` y `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): Interfaz de usuario de terminal ANSI con doble búfer y sin parpadeos con 4 perfiles de renderizado conmutables (`modern`, `purist`, `classic`, `high-contrast`), compatibilidad con mouse SGR, pixel art de medio bloque opcional y sincronización en vivo a través de WebSocket Sondeo `/ws` o SQLite `PRAGMA data_version`.

El uso completo y los detalles de la API están documentados en [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
