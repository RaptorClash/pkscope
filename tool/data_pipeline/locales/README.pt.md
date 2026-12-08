# Pipeline de Geração do Banco de Dados PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | **[🇵🇹 Português](README.pt.md)** | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Este diretório contém o pipeline completo de dados offline para gerar e otimizar o banco de dados de referência SQLite `assets/db/pokedex.sqlite` para o PKScope.

---

## 1. Visão Geral e Objetivos

O PKScope opera com uma filosofia **Offline-First**. Todos os dados estáticos da franquia (estatísticas base, formas alternativas, taxas de captura, fitas, aprendizados de golpes, encontros, bloqueios para shiny, nomes de espécies multilíngues e Pokébolas correspondentes) são pré-agregados em um banco de dados SQLite otimizado durante o processo de build e enviados junto ao aplicativo.

Isso elimina a latência de rede em tempo de execução, protege contra indisponibilidade da API ou alterações problemáticas de fontes externas e permite a funcionalidade completa do aplicativo sem conexão com a internet.

---

## 2. Requisitos e Configuração

- **Python 3.10+**
- **Git** com suporte a submódulo
- Instale os pacotes Python necessários:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Inicialize e sincronize submódulos git:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Fontes de dados e estrutura de diretório

O pipeline sintetiza dados de várias fontes oficiais e comunitárias confiáveis:

```text
tool/data_pipeline/
├── run_pipeline.py                 # All-in-One Runner: Executes all scripts sequentially
├── build_database.py               # Core database compiler script
├── database_constants.py           # Types, generation mappings & ID constants
├── update_pokemon_languages.py     # Synchronizes multi-lingual species names from PokeAPI
├── update_evolutions_db.py         # Evolution tree resolution script
├── update_cap_locks_and_trades.py  # In-game trades and cap/cosplay shiny locks
├── optimize_databases.py           # Index creation, PRAGMA ANALYZE & VACUUM
├── api-data/                       # Git submodule: Official PokeAPI JSON dump
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 - Arquivos JSON estruturados para dados principais de espécies, estatísticas básicas, formas, tipos, habilidades, movimentos, nomes multilíngues e cadeias de evolução.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - Nomes alemães, descrições de fitas e marcas, diferenças de gênero e mecânica brilhante.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - Listas históricas abrangentes de fitas, trocas no jogo e Pokémon de presentes através de gerações.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - Presentes específicos do jogo e negociações no jogo de Kanto até Paldea e Z-A.
5. **Planilha da comunidade (`Legal_Matching_Pokeballs.xlsx`)**:
 - Matriz de Pokémon capturáveis ​​por edição e estética de bola correspondente.

---

## 4. Execução de pipeline ponta a ponta (executor multifuncional)

Para executar todo o pipeline em sequência com um único comando, execute `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

O corredor coordena automaticamente:
1. `update_data.py` (ativos externos e sincronização de submódulos)
2. `build_database.py` (gera `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (sincroniza todos os 10 idiomas oficiais da franquia para todas as espécies)
4. `update_evolutions_db.py` (enriquece as cadeias de evolução)
5. `update_cap_locks_and_trades.py` (injeta comércio e bloqueios de formulários especiais)
6. `optimize_databases.py` (cria índices de cobertura, executa `ANALYZE`, `PRAGMA Optimize;`, `VACUUM`)

---

## 5. Etapas de execução manual

Se você precisar executar etapas individuais do pipeline:

### Etapa 1: sincronizar dados externos brutos e submódulos
```bash
python update_data.py
```

### Etapa 2: Compilar o banco de dados principal
```bash
python tool/data_pipeline/build_database.py
```

### Etapa 3: Sincronizar nomes de Pokémon multilíngues
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Lê dinamicamente os idiomas de franquia de `lib/i18n/languages.json`, altera `pokedex.sqlite` com colunas de idioma ausentes (`name_fr`, `name_ja`, etc.) e preenche nomes localizados de PokeAPI.*

### Etapa 4: Enriquecer Cadeias de Evolução
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Etapa 5: Injetar bloqueios e negociações
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Etapa 6: Criar índices de cobertura e otimizar
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Visão geral do esquema do banco de dados (`pokedex.sqlite`)

| Tabela | Descrição | Índices principais |
|---|---|---|
| `Pokémon` | Dados principais de espécies para mais de 1.025 Pokémon, incluindo 10 colunas de idiomas de franquia (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `CHAVE PRIMÁRIA (id)` |
| `formulários` | Formulários Alternativos, Regionais, Mega, G-Max | `idx_forms_poke (pokemon_id)` |
| `dex_pedidos` | Mapeamentos de pedidos regionais da Pokédex | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `dexes_especiais` | Agrupamentos especiais (Lendários, Ultra Beasts, etc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Conjuntos de aprendizado completos em grupos de versões | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Habilidades e habilidades ocultas | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encontros` | Encontros no jogo e tipos de localização | `idx_encounters_poke (pokemon_id, version_group)` |
| `evoluções` | Cadeias de evolução recursivas | `CHAVE PRIMÁRIA (species_id)` |
| `fitas` | Fitas em todas as gerações | `CHAVE PRIMÁRIA (id)` |
| `marcas` | Marcas em todas as gerações | `CHAVE PRIMÁRIA (id)` |
| `brilhantes_locks` | Bloqueios brilhantes granulares por jogo e forma | `CHAVE PRIMÁRIA (pokemon_id, form_name, game_version)` |
| `bolas_legais` | Matriz legal de Pokébola por geração | `idx_legal_balls_poke (pokemon_id, gen)` |

---

## 7. Verificação e garantia de qualidade

Depois de executar o pipeline, certifique-se de que o banco de dados gerado atenda a todos os invariantes de teste:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Convenções de Caminho e Codificação

Todos os scripts do pipeline utilizam resolução de caminho relativo via `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Nunca codifique caminhos absolutos do sistema.
- Todos os dados de referência estáticos devem residir em `assets/db/pokedex.sqlite`.
