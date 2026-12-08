# Архитектура и системная документация PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | **[🇷🇺 Русский](ARCHITECTURE.ru.md)**

В этом документе описываются техническая архитектура, сохранение данных, облачная синхронизация, модульность и стандарты кода **PKScope** (ранее PokéVault). Он служит разработчикам и помощникам ИИ в качестве основного справочника для дизайнерских решений и расширений.

---

## 1. Обзор и стек технологий

PKScope — это кроссплатформенное сопутствующее приложение для коллекционеров покемонов (Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting).

- **Framework**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Целевые платформы**: Windows (настольный компьютер), Android, iOS, macOS, Linux, Web
- **Управление состоянием**: [Provider](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) со строгой инкапсуляцией состояния (`UnmodifiableListView`)
- **Локализация (i18n) и многоязычное ядро (v1.7.0)**:
 — [сленг](https://pub.dev/packages/slang) для типобезопасной локализации пользовательского интерфейса (13 поддерживаемых языков)
 — полное разделение **языка пользовательского интерфейса приложения** (`currentLanguage`) и **языка франшизы Pokémon** (`pokemonLanguage`)
 — динамический языковой реестр через `lib/i18n/languages.json` и кодовый `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 — многоязычная схема SQLite с 9 столбцами франчайзингового языка (`name_<lang>`) в `pokedex.sqlite`
 — автоматизированный конвейер перевода с несколькими механизмами (`tool/translate_all.py`) с кэшированием MD5, маскированием токенов, синхронизацией документов `locales/` и компиляцией сленга
 — `IsolateTranslator` в качестве облегченного моста для независимой от пользовательского интерфейса изоляции фона (`compute()`)
- **Сохранение и уровень DAO**:
 — SQLite через `sqflite` (Android/iOS), `sqflite_common_ffi` (настольный компьютер) и `sqflite_common_ffi_web` (Интернет)
 — модульно в целевые объекты доступа к данным: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` и `DatabaseMigrator`
 – `shared_preferences` для настроек приложения и состояния подключения
 – **Облачная синхронизация**: Google Drive REST API v3 (папка AppData) через `googleapis` и `googleapis_auth`, координируемые выделенным `GoogleDriveSyncCoordinator`

---

## 2. Архитектура системы

На следующей диаграмме визуализирована многоуровневая архитектура PKScope, разделение компонентов пользовательского интерфейса с помощью делегатов, разгрузка ресурсоемких изолированных задач и модульный уровень базы данных DAO:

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

## 3. Архитектура базы данных и модель DAO (Dual-SQLite)

PKScope строго различает неизменяемые статические справочные данные франшизы и динамические данные отслеживания пользователей:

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

### 3.1 Объекты доступа к данным (DAO)
Бывший монолитный `DatabaseService` служит чистым фасадом и делегирует все запросы специализированным DAO: 
- **`PokemonDao`**: обрабатывает все операции чтения для `pokedex.sqlite`. Инкапсулирует в памяти кэши для покемонов, атак, лент, шаров, форм и блестящих замков.
- **`UserDexDao`**: отвечает за все операции CRUD над пользовательскими таблицами в `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), включая очистку потерянных записей. 
- **`ShinyHuntDao`**: управляет активными и архивированными поисками, фазами поиска и дополнительными встречными мутациями.
- **`CloudSyncDao`**: обеспечивает `exportCloudSyncData()` и транзакционные `mergeCloudSyncData()` с динамической проверкой столбца `PRAGMA table_info` для совместимости двунаправленной схемы.
- **`DatabaseMigrator`**: инкапсулирует миграцию схемы (с v1 по v30+), генерацию индекса (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) и неразрушающие обработчики перехода на более раннюю версию.

### 3.2 Переносимость и разрешение путей (`DatabasePathHelper`)
В соответствии с рекомендациями по обеспечению качества репозитория базы данных переносимо хранятся в подкаталоге `database/`, **никогда** в папке «Документы ОС» пользователя:
- **Среда разработки (рабочий стол)**: `<project_root>/database/` (обнаруживается через наличие `pubspec.yaml`).
- **Выпуск / переносимый исполняемый файл (рабочий стол)**: `<exe_dir>/database/` непосредственно рядом с двоичным файлом приложения.
- **Резервный режим только для чтения**: если каталог выполнения защищен от записи (например, `C:\Program Files`), приложение автоматически возвращается к `<application_support_dir>/database/`.
- **Устаревшая миграция**: если в папке «Документы Windows» существуют устаревшие базы данных, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` переносит их прозрачно, сравнивает временные метки изменений и создает безопасные резервные копии с временными метками (`.bak_<timestamp>`).
- **Параллельная изоляция тестов**: во время автоматического выполнения теста `DatabasePathHelper` динамически изолирует пути к тестовой базе данных по идентификатору процесса (`pokevault_test_dbs/proc_$pid`), чтобы предотвратить конфликты блокировок и состояния гонки.

---

## 4. Управление состоянием, инкапсуляция и координация

### 4.1 Инкапсуляция состояния с помощью `UnmodifiableListView`
В `DexProvider` изменяемые коллекции состояний (`_userDexes`, `_folders`) являются частными. Публичные геттеры возвращают неизменяемые представления только для чтения (`UnmodifiableListView`). Мутации состояний происходят исключительно с помощью методов выделенного домена (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), предотвращая побочные эффекты и нескоординированные мутации в памяти.

### 4.2 `GoogleDriveSyncCoordinator`
Облачная синхронизация отделена от `DexProvider` на автономную `GoogleDriveSyncCoordinator`:
- **Debounced Upload**: предотвращает регулирование API и условия удаленной гонки во время быстрых кликов пользователя с помощью синхронизированного дебаунсера.
- **Периодическая синхронизация**: настраиваемый фоновый таймер для получения и применения обновлений с других устройств.
- **Сброс жизненного цикла**: когда приложение приостанавливается или приостанавливается (`AppLifecycleState.paused` / `inactive`), несохраняющиеся изменения немедленно сбрасываются на Google Диск.
- **Цепочка перехватчиков**: перехватчики предварительной и постобработки (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) отделяют синхронизацию состояния от сетевых вызовов.

---

## 5. Логика вычислений, разделение и безопасность изоляции

Операции с интенсивными вычислениями разделены на модули и защищены для фонового выполнения (`compute()`):

1. **`DexBoxPacker`**:
 - Вычисляет распределение списков покемонов в стандартные ПК-боксы на 30 слотов (`generateBoxesIsolateTask`).
 - Поддерживает динамические макеты боксов (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 — предварительно создает модели просмотра `DexDisplayEntry` внутри фоновых изолятов (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 — утилиты математических вычислений для многократного перетаскивания, замены слотов, закрытия зазоров и перемещения между блоками.
4. **`IsolateTranslator` (i18n Bridge)**:
 — в фоновых изолятах отсутствуют контексты пользовательского интерфейса Flutter (`BuildContext`). `IsolateTranslator` обеспечивает типобезопасный перевод строк для регионов, форм и заголовков блоков без доступа к одиночным элементам пользовательского интерфейса.

---

## 6. Модуляция пользовательского интерфейса и модель взаимодействия

Пользовательский интерфейс разбит на модульные подвиджеты:

### 6.1 `BoxActionDelegate` и `DexBoxView`
Представление PC Box (`DexBoxView`) отделено от бизнес-логики через интерфейс `BoxActionDelegate`: 
- `DexBoxHeader`: навигация, заголовок поля и полнота статистика.
- `DexBoxGrid`: адаптивная сетка 6x5 с автоматическим размером ограничения области просмотра.
- `DexBoxSlotItem`: отдельный слот для покемонов со спрайтами, маркерами типа, блестящими индикаторами и обратной связью при перетаскивании.

### 6.2 Модульные диалоги и экраны
- **Карточки завершения Dex**: разделены на `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` и пользовательские средства рисования холста (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Модуль Shiny Hunt**: разбит на `HuntCounterControls` (большой дисплей, кнопки подсчета), `HuntOddsCard` (вероятности) и `HuntGameMethodSelector` (версия игры и настройки методов).
- **Главный экран**: навигация отделена от `HomeDexTreeView` с плавным изменением порядка перетаскиванием.

---

## 7. Автономный конвейер базы данных (`tool/data_pipeline/`)

Базовая справочная база данных `assets/db/pokedex.sqlite` компилируется с помощью конвейера Python: 
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` детерминированно выполняет весь конвейер (очистка веб-страниц, синхронизация подмодулей, сборка базы данных, многоязычное заполнение, деревья эволюции, блестящие блокировки и оптимизация индекса SQLite).
- **Конвейер Этапы**:
 1. `python update_data.py`: загружает внешние дампы вики, таблицы допустимых совпадений и обновляет подмодуль PokeAPI.
 2. `python tool/data_pipeline/build_database.py`: объединяет все источники и создает базу данных SQLite.
 3. `python tool/data_pipeline/update_pokemon_languages.py`: Синхронизирует локализованные названия видов для всех 9 языков франшизы в столбцы `name_<lang>`.
 4. `python tool/data_pipeline/update_evolutions_db.py`: внедряет структурированные цепочки эволюции из необработанных записей PokeAPI.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: объединяет блестящие замки для особых форм кепок, вариантов косплея и внутриигровых игр. trades.
 6. `python tool/data_pipeline/optimize_databases.py`: строит покрывающие индексы, выполняет `ANALYZE` и сжимает хранилище с помощью `VACUUM`.

Подробные инструкции для разработчиков доступны в [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.ru.md).

---

## 8. Многоязычная архитектура перевода (`tool/translate_all.py`)

PKScope v1.7.0 включает автоматизированный конвейер локализации и документации:

### 8.1 Разделенный выбор языка
- **Язык пользовательского интерфейса (`currentLanguage`)**: управляет всеми элементами интерфейса, меню, диалоговыми окнами и настройками (поддерживает 13 языков через `slang`).
- **Язык покемонов (`pokemonLanguage`)**: управляет покемонами имена, формы и знаки независимо от языка пользовательского интерфейса (например, немецкий интерфейс с английскими или японскими именами покемонов). Если установлено значение `'auto'`, он следует языку пользовательского интерфейса, если существуют официальные названия франшизы, возвращаясь к английскому (`resolveEffectivePokemonLanguage`).

### 8.2 Конфигурация и генерация кода
- **`lib/i18n/languages.json`**: Центральная конфигурация JSON для всех поддерживаемых языков с кодами ISO, флагами, собственными именами, статусом франшизы (`isPokemonFranchise`) и сленговыми кодами.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: Код, сгенерированный на основе `languages.json` пользователем `translate_all.py`, предоставляющий типобезопасные списки и методы поиска для виджетов и поставщиков.

### 8.3 Автоматизированный конвейер перевода
- **Мультимашинный каскад**: бесплатный каскад переводов (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) с дополнительной поддержкой DeepL API (`DEEPL_API_KEY`).
- **Токен и множественная защита**: Маски сленговых заполнителей (`{name}`, `{count}`), множественное число ICU и символы новой строки (`\n`) перед передачей, впоследствии восстанавливая их без потерь. 
- **Кэширование MD5 и защита от отравления**: кэширует переводы в `tool/.translation_cache.json` и предотвращает отравление кеша ошибочными или идентичными исходными строками. записи.
- **`locales/` Синхронизация документов**: документация Markdown хранится в организованных каталогах `locales/`; Относительные внутренние ссылки и баннеры переключения языка динамически переписываются.

---

## 9. Обеспечение качества и гарантия качества с нулевой терпимостью

PKScope обеспечивает соблюдение строгих стандартов качества посредством разработки через тестирование (TDD) и автоматизированных контрольных показателей качества:

- **Автоматические тесты**: более **1880+ тестов** (`flutter test`), а также тесты пакетов рабочей области, созданные на основе Dart (`dart test` в `pkscope_core`, `pkscope_cli`, `pkscope_tui`) со **100% процентом прохождения**, а также автономные модульные тесты Python (`test/tool/`).
- **Статический анализ**: `flutter analyze` и `dart analyze --fatal-infos` во всех пакетах рабочей области с **0 ошибками, 0 предупреждениями и 0 проверками**.
- **Кроссплатформенная устойчивость**: граничные стресс-тесты для экранов с экстремальными размерами (от 320x480 до 4 КБ), размеры буфера терминала (от 40x12 до 160x50), быстрая отмена жестов и переключение языка/стиля во время выполнения.
- **GitHub Actions CI**: автоматический контроль качества CI, выполняемый при каждом запросе фиксации и извлечения (`.github/workflows/ci.yml`).

---

## 10. Рабочая область Dart Pub, интерфейс командной строки, TUI и локальный Live-API (`v1.7.0+`)

Чтобы обеспечить **единый источник истины** в графическом интерфейсе Flutter, встроенном интерфейсе командной строки и многостилевом TUI, PKScope использует рабочее пространство Dart Pub: 
- **`packages/pkscope_core`** (100 % чистый Dart): дома `AppIdentity`, `CliConfig` (с проверкой коллизий/циклов псевдонимов), модели предметной области (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO на основе `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` и `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: обратная связь с проверкой подлинности (`127.0.0.1`) Сервер HTTP + WebSocket, работающий внутри графического пользовательского интерфейса рабочего стола, защищенный 256-битным токеном носителя для каждого сеанса (`.runtime/server_session.json`), строгой проверкой WebSocket `Origin` и явной защитой локальной сети.
- **`packages/pkscope_cli`** (`pkscope`): собственный кросс-платформенный интерфейс командной строки (`dart build cli`) с `--json`, интерактивным `shell` REPL, настраиваемыми псевдонимами команд, средствами запуска `gui`/`tui` и `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): пользовательский интерфейс терминала ANSI с двойной буферизацией без мерцания и 4 переключаемыми профилями рендеринга (`modern`, `purist`, `classic`, `high-contrast`), поддержка мыши SGR, дополнительная пиксельная графика в форме полублока и синхронизация в реальном времени через опрос WebSocket `/ws` или SQLite `PRAGMA data_version`.

Полное использование и подробности API описаны в [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
.