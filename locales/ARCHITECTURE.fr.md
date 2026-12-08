# Documentation de l'architecture et du système de PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | **[🇫🇷 Français](ARCHITECTURE.fr.md)** | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | [🇵🇹 Português](ARCHITECTURE.pt.md) | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Ce document décrit l'architecture technique, la persistance des données, la synchronisation dans le cloud, la modularisation et les standards de code de **PKScope** (anciennement PokéVault). Il sert de référence principale pour les développeurs et assistants IA concernant les décisions de conception et les extensions.

---

## 1. Vue d'ensemble et pile technologique

PKScope est une application compagnon multiplateforme pour les collectionneurs de Pokémon (Dex Vivant, Formes, Shiny, Rubans & Marques, Chasse aux Shiny).

- **Framework** : [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Plateformes cibles** : Windows (ordinateur de bureau), Android, iOS, macOS, Linux, Web
- **Gestion de l'état** : [Fournisseur](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) avec encapsulation d'état stricte (`UnmodifiableListView`)
- **Localisation (i18n) et noyau multilingue (v1.7.0)** :
 - [argot](https://pub.dev/packages/slang) pour une localisation de l'interface utilisateur sécurisée (13 langues prises en charge)
 - Découplage complet de la **langue de l'interface utilisateur de l'application** (`currentLanguage`) et du **langue de la franchise Pokémon** (`pokemonLanguage`)
 - Registre de langue dynamique via `lib/i18n/languages.json` et code généré `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 - Schéma SQLite multilingue avec 9 colonnes de langue de franchise (`name_<lang>`) dans `pokedex.sqlite`
 - Pipeline de traduction multimoteur automatisé (`tool/translate_all.py`) avec mise en cache MD5, masquage de jetons, `locales/` synchronisation de documents et compilation d'argot
 - `IsolateTranslator` comme pont léger pour les isolats d'arrière-plan indépendants de l'interface utilisateur (`compute()`)
- **Persistance et couche DAO**:
 - SQLite via `sqflite` (Android/iOS), `sqflite_common_ffi` (bureau) et `sqflite_common_ffi_web` (Web)
 - Modularisés en objets d'accès aux données ciblés : `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` et `DatabaseMigrator`
 - `shared_preferences` pour les paramètres de l'application et l'état d'intégration
- **Synchronisation Cloud** : Google Drive REST API v3 (dossier AppData) via `googleapis` et `googleapis_auth`, coordonné par le `GoogleDriveSyncCoordinator` dédié

---

## 2. Architecture du système

Le diagramme suivant visualise l'architecture en couches de PKScope, la séparation des composants UI via des délégués, le déchargement des tâches intensives en calcul sur des isolates, et la couche de base de données DAO modulaire :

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

## 3. Architecture de la base de données et modèle DAO (Double-SQLite)

PKScope distingue strictement les données de référence de franchise statiques et immuables des données dynamiques de suivi utilisateur :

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

### 3.1 Objets d'accès aux données (DAO)
L'ancien `DatabaseService` monolithique sert de façade épurée et délègue toutes les requêtes à des DAO spécialisés :
- **`PokemonDao`** : gère toutes les opérations de lecture sur `pokedex.sqlite`. Encapsule les caches en mémoire pour les Pokémon, les attaques, les rubans, les boules, les formes et les verrous brillants.
- **`UserDexDao`** : Responsable de toutes les opérations CRUD sur les tables utilisateur dans `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), y compris le nettoyage des enregistrements orphelins.
- **`ShinyHuntDao`** : Gère les chasses brillantes actives et archivées, les phases de chasse et les mutations de compteurs incrémentielles.
- **`CloudSyncDao`** : Fournit `exportCloudSyncData()` et transactionnel `mergeCloudSyncData()` avec dynamique Vérification de la colonne `PRAGMA table_info` pour la compatibilité bidirectionnelle des schémas.
- **`DatabaseMigrator`** : encapsule les migrations de schéma (v1 à v30+), la génération d'index (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) et les gestionnaires de rétrogradation non destructifs.

### 3.2 Portabilité et résolution de chemin (`DatabasePathHelper`)
Conformément aux directives de qualité du référentiel, les bases de données sont stockées de manière portable dans le sous-répertoire `database/`, **jamais** dans le dossier Documents du système d'exploitation de l'utilisateur :
- **Environnement de développement (bureau)** : `<project_root>/database/` (détecté via la présence de `pubspec.yaml`).
- **Version / Exécutable portable (ordinateur de bureau)** : `<exe_dir>/database/` directement adjacent au binaire de l'application.
- **Repli en lecture seule** : Si le répertoire d'exécution est protégé en écriture (par exemple `C:\Program Files`), l'application revient automatiquement à `<application_support_dir>/database/`.
- **Migration héritée** : si des bases de données héritées existent dans le dossier Documents Windows, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` les migre de manière transparente, compare les horodatages de modification et crée des sauvegardes de sécurité horodatées (`.bak_<timestamp>`).
- **Isolement de test parallèle** : pendant l'exécution automatisée des tests, `DatabasePathHelper` isole dynamiquement les chemins de la base de données de test par ID de processus (`pokevault_test_dbs/proc_$pid`) pour éviter les collisions de verrouillage et les conditions de concurrence.

---

## 4. Gestion d'état, Encapsulation et Coordination

### 4.1 Encapsulation d'état avec `UnmodifiableListView`
Dans `DexProvider`, les collections d'états mutables (`_userDexes`, `_folders`) sont privées. Les getters publics renvoient des vues non modifiables en lecture seule (`UnmodifiableListView`). Les mutations d'état se produisent exclusivement via des méthodes de domaine dédiées (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), empêchant les effets secondaires et les mutations en mémoire non coordonnées.

### 4.2 `GoogleDriveSyncCoordinator`
La synchronisation Cloud est séparée de `DexProvider` dans le `GoogleDriveSyncCoordinator` autonome :
- **Téléchargement anti-rebond** : empêche la limitation de l'API et les conditions de concurrence à distance lors de clics rapides de l'utilisateur via un anti-rebond chronométré.
- **Synchronisation périodique** : Minuterie en arrière-plan configurable pour récupérer et appliquer les mises à jour à partir d'autres appareils.
- **Lifecycle Flush** : lorsque l'application est suspendue ou suspendue (`AppLifecycleState.paused` / `inactive`), les modifications non persistantes sont immédiatement transférées vers Google Drive.
- **Hook Chain** : hooks de pré et post-traitement (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) dissocie la synchronisation de l'état des appels réseau.

---

## 5. Logique de calcul, séparation et sécurité de l'isolement

Les opérations gourmandes en calcul sont modularisées et renforcées pour une exécution en arrière-plan (`compute()`) :

1. **`DexBoxPacker`** :
 - Calcule la distribution des listes de Pokémon dans des boîtiers PC standard à 30 emplacements (`generateBoxesIsolateTask`).
 - Prend en charge les dispositions de boîtes dynamiques (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`** :
 - Les pré-constructions `DexDisplayEntry` visualisent les modèles à l'intérieur des isolats d'arrière-plan (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`** :
 - Utilitaires de calcul mathématique pour les déplacements multiples, les échanges d'emplacements, la fermeture d'espace et les relocalisations de boîtes croisées.
4. **`IsolateTranslator` (i18n Bridge)** :
 - Les isolats d'arrière-plan manquent de contextes d'interface utilisateur Flutter (`BuildContext`). `IsolateTranslator` fournit des traductions de chaînes de type sécurisé pour les régions, les formulaires et les en-têtes de boîtes sans accéder aux singletons de l'interface utilisateur.

---

## 6. Modularisation de l'UI et Modèle d'Interaction

L'interface utilisateur est décomposée en sous-éléments modulaires :

### 6.1 `BoxActionDelegate` & `DexBoxView`
La vue PC Box (`DexBoxView`) est découplée de la logique métier via l'interface `BoxActionDelegate` :
- `DexBoxHeader` : navigation, titre de la boîte et statistiques d'exhaustivité.
- `DexBoxGrid` : grille 6x5 réactive avec dimensionnement automatique des contraintes de la fenêtre d'affichage.
- `DexBoxSlotItem` : emplacement Pokémon individuel avec sprites, marqueurs de type, indicateurs brillants et commentaires par glisser-déposer.

### 6.2 Boîtes de dialogue et écrans modulaires
- **Cartes de complétion Dex** : partitionnées en `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` et peintres sur toile personnalisés (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Shiny Hunt Module** : décomposé en `HuntCounterControls` (grand écran, boutons de comptage), `HuntOddsCard` (probabilités) et `HuntGameMethodSelector` (édition du jeu et préréglages de méthode).
- **Écran d'accueil** : Navigation découplée de `HomeDexTreeView` avec fluidité réorganisation par glisser-déposer.

---

## 7. Pipeline de base de données hors ligne (`tool/data_pipeline/`)

La base de données de référence principale `assets/db/pokedex.sqlite` est compilée via un pipeline Python :
- **All-in-One Runner** : `python tool/data_pipeline/run_pipeline.py` exécute l'intégralité du pipeline (web scraping, synchronisation des sous-modules, création de base de données, population multilingue, arbres d'évolution, verrous brillants et optimisation de l'index SQLite) de manière déterministe.
- **Pipeline Étapes** :
 1. `python update_data.py` : télécharge les dumps wiki externes, les feuilles de correspondance légales et met à jour le sous-module PokeAPI.
 2. `python tool/data_pipeline/build_database.py` : regroupe toutes les sources et crée la base de données SQLite.
 3. `python tool/data_pipeline/update_pokemon_languages.py` : synchronise les noms d'espèces localisés. pour les 9 langues de la franchise dans les colonnes `name_<lang>`.
 4. `python tool/data_pipeline/update_evolutions_db.py` : injecte des chaînes d'évolution structurées à partir des enregistrements PokeAPI bruts.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py` : intègre des verrous brillants pour les formes de casquettes spéciales, les variantes de cosplay et les échanges dans le jeu.
 6. `python tool/data_pipeline/optimize_databases.py` : crée des index couvrants, exécute `ANALYZE` et compacte le stockage via `VACUUM`.

Des instructions détaillées pour les développeurs sont disponibles dans [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.fr.md).

---

## 8. Architecture multilingue et de traduction (`tool/translate_all.py`)

PKScope v1.7.0 comprend un pipeline automatisé de localisation et de documentation :

### 8.1 Sélection de la langue découplée
- **Langue de l'interface utilisateur (`currentLanguage`)** : contrôle tous les éléments de l'interface, les menus, les boîtes de dialogue et les paramètres (prend en charge 13 langues via `slang`).
- **Langue Pokémon (`pokemonLanguage`)** : contrôle les noms, les formes et les marques des Pokémon indépendamment de l'interface utilisateur langue (par exemple, une interface utilisateur allemande avec des noms de Pokémon anglais ou japonais). Lorsqu'il est défini sur `'auto'`, il suit la langue de l'interface utilisateur si des noms de franchise officiels existent, en revenant à l'anglais (`resolveEffectivePokemonLanguage`).

### 8.2 Configuration et génération de code
- **`lib/i18n/languages.json`** : configuration JSON centrale de toutes les langues prises en charge avec codes ISO, drapeaux, noms natifs, statut de franchise (`isPokemonFranchise`) et codes d'argot.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)** : code généré à partir de `languages.json` par `translate_all.py`, fournissant des listes de type sécurisé et des méthodes de recherche pour les widgets et les fournisseurs.

### 8.3 Pipeline de traduction automatisée
- **Cascade multi-moteur** : cascade de traduction gratuite (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) avec prise en charge facultative de l'API DeepL (`DEEPL_API_KEY`).
- **Protection des jetons et du pluriel** : masques réservés à l'argot (`{name}`, `{count}`), les pluriels ICU et les nouvelles lignes (`\n`) avant la transmission, les restaurant sans perte par la suite.
- **MD5 Caching & Anti-Poisoning** : met en cache les traductions dans `tool/.translation_cache.json` et empêche les chaînes sources défaillantes ou identiques d'empoisonner les entrées du cache.
- **`locales/` Document Synchronisation** : la documentation Markdown est conservée proprement dans des répertoires `locales/` organisés ; les liens internes relatifs et les bannières de changement de langue sont réécrits dynamiquement.

---

## 9. Assurance Qualité & Porte de Qualité Tolérance Zéro

PKScope applique des normes de qualité strictes grâce au développement piloté par les tests (TDD) et à des passerelles de qualité automatisées :

- **Tests automatisés** : plus de **1 880 tests** (`flutter test`) plus des tests de packages d'espace de travail purement Dart (`dart test` dans `pkscope_core`, `pkscope_cli`, `pkscope_tui`) avec un **taux de réussite de 100 %**, plus des tests unitaires Python autonomes (`test/tool/`).
- **Analyse statique** : `flutter analyze` et `dart analyze --fatal-infos` sur tous les packages d'espace de travail avec **0 erreur, 0 avertissement et 0 charpie**.
- **Résilience multiplateforme** : tests de contrainte aux limites pour les dimensions d'écran extrêmes (320 x 480 jusqu'à 4K), tailles de tampon de terminal (40x12 jusqu'à 160x50), annulations rapides de gestes et changement de langue/style d'exécution.
- **GitHub Actions CI** : porte de qualité CI automatisée exécutée à chaque demande de validation et d'extraction (`.github/workflows/ci.yml`).

---

## 10. Espace de travail Dart Pub, CLI, TUI et API locale en direct (`v1.7.0+`)

Pour obtenir une **source unique de vérité** sur l'interface graphique Flutter, la CLI native et l'interface utilisateur multistyle, PKScope utilise un espace de travail Dart Pub :
- **`packages/pkscope_core`** (Dart 100 % pur) : maisons `AppIdentity`, `CliConfig` (avec alias collision/cycle validation), modèles de domaine (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAO basés sur `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` et `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`** : bouclage authentifié (`127.0.0.1`) Serveur HTTP + WebSocket exécuté dans l'interface graphique du bureau, sécurisé avec un jeton Bearer 256 bits par session (`.runtime/server_session.json`), vérification stricte WebSocket `Origin` et protection LAN opt-in explicite.
- **`packages/pkscope_cli`** (`pkscope`) : CLI native multiplateforme (`dart build cli`) avec `--json`, interactif `shell` REPL, alias de commande personnalisés, lanceurs `gui`/`tui` et `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`) : interface utilisateur de terminal ANSI à double tampon sans scintillement avec 4 profils de rendu commutables (`modern`, `purist`, `classic`, `high-contrast`), prise en charge de la souris SGR, pixel art demi-bloc en option et synchronisation en direct via Sondage WebSocket `/ws` ou SQLite `PRAGMA data_version`.

L'utilisation complète et les détails de l'API sont documentés dans [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
