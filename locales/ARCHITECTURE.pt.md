# Arquitetura PKScope e documentação do sistema

> **Languages / Sprachen:** [🇩🇪 Deutsch](ARCHITECTURE.de.md) | [🇬🇧 English](../ARCHITECTURE.md) | [🇫🇷 Français](ARCHITECTURE.fr.md) | [🇪🇸 Español](ARCHITECTURE.es.md) | [🇮🇹 Italiano](ARCHITECTURE.it.md) | [🇯🇵 日本語](ARCHITECTURE.ja.md) | [🇰🇷 한국어](ARCHITECTURE.ko.md) | [🇨🇳 简体中文](ARCHITECTURE.zh-hans.md) | [🇹🇼 繁體中文](ARCHITECTURE.zh-hant.md) | **[🇵🇹 Português](ARCHITECTURE.pt.md)** | [🇳🇱 Nederlands](ARCHITECTURE.nl.md) | [🇵🇱 Polski](ARCHITECTURE.pl.md) | [🇷🇺 Русский](ARCHITECTURE.ru.md)

Este documento descreve a arquitetura técnica, persistência de dados, sincronização em nuvem, modularização e padrões de código do **PKScope** (anteriormente PokéVault). Ele serve aos desenvolvedores e assistentes de IA como referência primária para decisões de design e extensões.

---

## 1. Visão geral e pilha de tecnologia

PKScope é um aplicativo complementar multiplataforma para colecionadores de Pokémon (Living Dex, Forms, Shinies, Ribbons & Marks, Shiny Hunting).

- **Estrutura**: [Flutter 3.x](https://flutter.dev/) (Dart SDK `^3.12`)
- **Plataformas de destino**: Windows (Desktop), Android, iOS, macOS, Linux, Web
- **Gerenciamento de estado**: [Provedor](https://pub.dev/packages/provider) (`DexProvider`, `SettingsProvider`, `ShinyHuntProvider`, `TutorialProvider`, `ThemeProvider`) com encapsulamento de estado estrito (`UnmodifiableListView`)
- **Localização (i18n) e núcleo multilíngue (v1.7.0)**:
 - [gíria](https://pub.dev/packages/slang) para localização de UI com segurança de tipo (13 idiomas suportados)
 - Desconexão completa de **Idioma de UI do aplicativo** (`currentLanguage`) e **Idioma de franquia Pokémon** (`pokemonLanguage`)
 - Registro de idioma dinâmico via `lib/i18n/languages.json` e gerado por código `LanguageRegistry` (`lib/i18n/language_registry.g.dart`)
 - Esquema SQLite multilíngue com 9 colunas de idioma de franquia (`name_<lang>`) em `pokedex.sqlite`
 - Pipeline de tradução automatizada de vários mecanismos (`tool/translate_all.py`) com cache MD5, mascaramento de token, documento `locales/` sincronização e compilação de gírias
 - `IsolateTranslator` como uma ponte leve para isolados de fundo independentes da UI (`compute()`)
- **Persistência e camada DAO**:
 - SQLite via `sqflite` (Android/iOS), `sqflite_common_ffi` (Desktop) e `sqflite_common_ffi_web` (Web)
 - Modularizado em objetos de acesso a dados focados: `PokemonDao`, `UserDexDao`, `ShinyHuntDao`, `CloudSyncDao` e `DatabaseMigrator`
 - `shared_preferences` para configurações do aplicativo e estado de integração
- **Sincronização na nuvem**: Google Drive REST API v3 (pasta AppData) via `googleapis` e `googleapis_auth`, coordenado pelo `GoogleDriveSyncCoordinator` dedicado

---

## 2. Arquitetura do sistema

O diagrama a seguir visualiza a arquitetura em camadas do PKScope, a separação dos componentes da UI por meio de delegados, o descarregamento de tarefas isoladas de computação pesada e a camada modular do banco de dados DAO:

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

## 3. Arquitetura de banco de dados e modelo DAO (Dual-SQLite)

O PKScope distingue estritamente entre dados de referência de franquia estáticos imutáveis e dados dinâmicos de rastreamento de usuários:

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

### 3.1 Objetos de acesso a dados (DAOs)
O antigo `DatabaseService` monolítico serve como uma fachada limpa e delega todas as consultas a DAOs especializados:
- **`PokemonDao`**: Lida com todas as operações de leitura em `pokedex.sqlite`. Encapsula caches na memória para Pokémon, ataques, fitas, bolas, formas e bloqueios brilhantes.
- **`UserDexDao`**: Responsável por todas as operações CRUD em tabelas de usuários em `user_data.sqlite` (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`), incluindo limpeza de registros órfãos.
- **`ShinyHuntDao`**: gerencia buscas brilhantes ativas e arquivadas, fases de caça e contra-mutações incrementais.
- **`CloudSyncDao`**: fornece `exportCloudSyncData()` e `mergeCloudSyncData()` transacional com dinâmica `PRAGMA table_info` verificação de coluna para compatibilidade de esquema bidirecional.
- **`DatabaseMigrator`**: Encapsula migrações de esquema (v1 a v30+), geração de índice (`ensureUserDataIndexes`, `ensureAppDatabaseIndexes`) e manipuladores de downgrade não destrutivos.

### 3.2 Portabilidade e resolução de caminho (`DatabasePathHelper`)
Em conformidade com as diretrizes de qualidade do repositório, os bancos de dados são armazenados de forma portável no subdiretório `database/`, **nunca** na pasta de documentos do sistema operacional do usuário:
- **Ambiente de desenvolvimento (Desktop)**: `<project_root>/database/` (detectado pela presença de `pubspec.yaml`).
- **Executável de lançamento/portátil (desktop)**: `<exe_dir>/database/` diretamente adjacente ao binário do aplicativo.
- **Fallback somente leitura**: se o diretório de execução estiver protegido contra gravação (por exemplo, `C:\Program Files`), o aplicativo volta automaticamente para `<application_support_dir>/database/`.
- **Migração herdada**: se bancos de dados legados existirem na pasta Documentos do Windows, `DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded()` os migrará de forma transparente, comparará carimbos de data/hora de modificação e criará backups de segurança com carimbo de data/hora (`.bak_<timestamp>`).
- **Isolamento de teste paralelo**: durante a execução de teste automatizado, `DatabasePathHelper` isola caminhos de banco de dados de teste dinamicamente por ID de processo (`pokevault_test_dbs/proc_$pid`) para evitar colisões de bloqueio e condições de corrida.

---

## 4. Gestão de Estado, Encapsulamento e Coordenação

### 4.1 Encapsulamento de estado com `UnmodifiableListView`
Em `DexProvider`, coleções de estados mutáveis (`_userDexes`, `_folders`) são privadas. Getters públicos retornam visualizações não modificáveis ​​somente leitura (`UnmodifiableListView`). As mutações de estado ocorrem exclusivamente por meio de métodos de domínio dedicados (`createUserDex`, `deleteFolder`, `updatePokemonStatus`), evitando efeitos colaterais e mutações descoordenadas na memória.

### 4.2 `GoogleDriveSyncCoordinator`
A sincronização em nuvem é separada de `DexProvider` no `GoogleDriveSyncCoordinator`:
- **Upload debounced**: evita limitação de API e condições de corrida remota durante cliques rápidos do usuário por meio de um debouncer cronometrado.
- **Periódico Sincronização**: temporizador de segundo plano configurável para buscar e aplicar atualizações de outros dispositivos.
- **Liberação do ciclo de vida**: quando o aplicativo pausa ou suspende (`AppLifecycleState.paused` / `inactive`), as alterações não persistentes são liberadas para o Google Drive imediatamente.
- **Hook Chain**: ganchos de pré e pós-processamento (`registerBeforeUploadHook`, `registerCloudDataMergedHook`) desacopla a sincronização de estado das chamadas de rede.

---

## 5. Lógica de computação, separação e segurança de isolamento

As operações computacionalmente intensivas são modularizadas e reforçadas para execução em segundo plano (`compute()`):

1. **`DexBoxPacker`**:
 - Calcula a distribuição de listas de Pokémon em caixas de PC padrão de 30 slots (`generateBoxesIsolateTask`).
 - Suporta layouts de caixas dinâmicas (Kanto, Johto, Living Dex, Form Dex).
2. **`DexEntryBuilder`**:
 - Pré-construções `DexDisplayEntry` visualizam modelos dentro de isolados de fundo (`buildEntriesIsolateTask`).
3. **`BoxSequenceCalculator`**:
 - Utilitários de cálculo matemático para multi-drag, trocas de slots, fechamento de lacunas e realocações de caixas cruzadas.
4. **`IsolateTranslator` (i18n Bridge)**:
 - Os isolados de fundo não possuem contextos de UI Flutter (`BuildContext`). `IsolateTranslator` fornece traduções de strings com segurança de tipo para regiões, formulários e cabeçalhos de caixa sem acessar singletons de UI.

---

## 6. Modularização da UI e modelo de interação

A interface do usuário é decomposta em subwidgets modulares:

### 6.1 `BoxActionDelegate` & `DexBoxView`
A visualização do PC Box (`DexBoxView`) é dissociada da lógica de negócios por meio da interface `BoxActionDelegate`:
- `DexBoxHeader`: Navegação, título da caixa e estatísticas de integridade.
- `DexBoxGrid`: Grade 6x5 responsiva com dimensionamento automático de restrições da janela de visualização.
- `DexBoxSlotItem`: Slot individual de Pokémon com sprites, marcadores de tipo, indicadores brilhantes e feedback de arrastar e soltar.

### 6.2 Diálogos e telas modulares
- **Cartões de conclusão de Dex**: particionados em `CardAppearanceSection`, `CardTogglesSection`, `CardActionsBar` e pintores de tela personalizados (`CardPainterRenderer`, `CardPokemonMosaic`, `CardStatsSummary`).
- **Módulo Shiny Hunt**: dividido em `HuntCounterControls` (tela grande, botões de contagem), `HuntOddsCard` (probabilidades) e `HuntGameMethodSelector` (edição do jogo e predefinições de método).
- **Tela inicial**: Navegação desacoplada de `HomeDexTreeView` com reordenação suave de arrastar e soltar.

---

## 7. Pipeline de banco de dados offline (`tool/data_pipeline/`)

O banco de dados de referência principal `assets/db/pokedex.sqlite` é compilado por meio de um pipeline Python:
- **All-in-One Runner**: `python tool/data_pipeline/run_pipeline.py` executa todo o pipeline (web scraping, sincronização de submódulos, construção de banco de dados, população multilíngue, árvores de evolução, bloqueios brilhantes e otimização de índice SQLite) de forma determinística.
- **Pipeline Estágios**:
 1. `python update_data.py`: Faz download de dumps wiki externos, planilhas de correspondência legal e atualiza o submódulo PokeAPI.
 2. `python tool/data_pipeline/build_database.py`: Agrega todas as fontes e cria o banco de dados SQLite.
 3. `python tool/data_pipeline/update_pokemon_languages.py`: Sincroniza espécies localizadas nomes para todos os 9 idiomas da franquia em colunas `name_<lang>`.
 4. `python tool/data_pipeline/update_evolutions_db.py`: Injeta cadeias de evolução estruturadas a partir de registros PokeAPI brutos.
 5. `python tool/data_pipeline/update_cap_locks_and_trades.py`: Integra bloqueios brilhantes para formulários de bonés especiais, variantes de cosplay e negociações no jogo.
 6. `python tool/data_pipeline/optimize_databases.py`: Constrói índices de cobertura, executa `ANALYZE` e compacta o armazenamento por meio de `VACUUM`.

Instruções detalhadas para desenvolvedores estão disponíveis em [tool/data_pipeline/README.md](../tool/data_pipeline/locales/README.pt.md).

---

## 8. Arquitetura multilíngue e de tradução (`tool/translate_all.py`)

PKScope v1.7.0 apresenta um pipeline automatizado de localização e documentação:

### 8.1 Seleção de idioma dissociada
- **Idioma UI (`currentLanguage`)**: Controla todos os elementos da interface, menus, caixas de diálogo e configurações (suporta 13 idiomas via `slang`).
- **Idioma Pokémon (`pokemonLanguage`)**: Controla nomes, formas e marcas de Pokémon de forma independente do idioma da interface do usuário (por exemplo, interface do usuário em alemão com nomes de Pokémon em inglês ou japonês). Quando definido como `'auto'`, ele segue o idioma da UI se existirem nomes de franquia oficiais, voltando para o inglês (`resolveEffectivePokemonLanguage`).

### 8.2 Configuração e geração de código
- **`lib/i18n/languages.json`**: configuração JSON central de todos os idiomas suportados com códigos ISO, sinalizadores, nomes nativos, status de franquia (`isPokemonFranchise`) e códigos de gíria.
- **`LanguageRegistry` (`lib/i18n/language_registry.g.dart`)**: código gerado a partir de `languages.json` por `translate_all.py`, fornecendo listas de tipo seguro e métodos de pesquisa para widgets e provedores.

### 8.3 Pipeline de tradução automatizada
- **Multi-Engine Cascade**: cascata de tradução gratuita (Bing $\rightarrow$ Google $\rightarrow$ MyMemory) com suporte opcional à API DeepL (`DEEPL_API_KEY`).
- **Token e proteção plural**: mascara espaços reservados de gíria (`{name}`, `{count}`), plurais ICU e novas linhas (`\n`) antes da transmissão, restaurando-os sem perdas posteriormente.
- **MD5 Caching & Anti-Poisoning**: armazena em cache traduções em `tool/.translation_cache.json` e evita que strings de origem com falha ou idênticas envenenem entradas de cache.
- **`locales/` Sincronização de documentos**: a documentação do Markdown é mantida de forma limpa em diretórios `locales/` organizados; links internos relativos e banners de alternância de idioma são reescritos dinamicamente.

---

## 9. Garantia de qualidade e portão de qualidade com tolerância zero

O PKScope impõe padrões de qualidade rigorosos por meio de desenvolvimento orientado a testes (TDD) e portões de qualidade automatizados:

- **Testes automatizados**: mais de **1.880 testes** (`flutter test`) além de testes de pacote de espaço de trabalho puro Dart (`dart test` em `pkscope_core`, `pkscope_cli`, `pkscope_tui`) com uma **taxa de aprovação de 100%**, além de testes de unidade Python independentes (`test/tool/`).
- **Análise estática**: `flutter analyze` e `dart analyze --fatal-infos` em todos os pacotes de espaço de trabalho com **0 erros, 0 avisos e 0 lints**.
- **Resiliência entre plataformas**: testes de estresse de limite para dimensões extremas de tela (320x480 até 4K), tamanhos de buffer de terminal (40x12 até 160x50), cancelamentos rápidos de gestos e alternância de linguagem/estilo em tempo de execução.
- **GitHub Actions CI**: porta de qualidade de CI automatizada executada em cada solicitação de commit e pull (`.github/workflows/ci.yml`).

---

## 10. Dart Pub Workspace, CLI, TUI e API local ao vivo (`v1.7.0+`)

Para obter uma **Fonte Única de Verdade** em toda a GUI Flutter, CLI nativa e TUI multiestilo, o PKScope usa um espaço de trabalho Dart Pub:
- **`packages/pkscope_core`** (Dart 100% puro): Casas `AppIdentity`, `CliConfig` (com validação de colisão/ciclo de alias), modelos de domínio (`Pokemon`, `UserDex`, `ShinyHunt`, `Ribbon`, `SpecialDexModels`), DAOs baseados em `sqflite_common`, `CoreDatabaseService` (SQLite WAL + `PRAGMA data_version`), `CoreCalculators`, `CoreI18n`, `PathInstaller`, `ServerSessionStore`, `ApiEvent` e `PKScopeApiClient`.
- **`lib/services/api/local_api_server.dart`**: loopback autenticado (`127.0.0.1`) Servidor HTTP + WebSocket em execução dentro da GUI do desktop, protegido com um token Bearer de 256 bits por sessão (`.runtime/server_session.json`), verificação rigorosa de WebSocket `Origin` e proteção de LAN opcional explícita.
- **`packages/pkscope_cli`** (`pkscope`): CLI nativa de plataforma cruzada (`dart build cli`) com `--json`, REPL interativo `shell`, aliases de comando personalizados, iniciadores `gui`/`tui` e `install-path`.
- **`packages/pkscope_tui`** (`pkscope-tui`): UI de terminal ANSI com buffer duplo e sem cintilação com 4 perfis de renderização selecionáveis (`modern`, `purist`, `classic`, `high-contrast`), suporte para mouse SGR, pixel art de meio bloco opcional e sincronização ao vivo via Pesquisa WebSocket `/ws` ou SQLite `PRAGMA data_version`.

O uso completo e os detalhes da API estão documentados em [docs/CLI_AND_API.md](../docs/CLI_AND_API.md).
