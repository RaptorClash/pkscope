# Pipeline de geração de banco de dados PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | **[🇵🇹 Português](README.pt.md)** | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Este diretório contém o pipeline de dados offline completo para gerar e otimizar o banco de dados de referência SQLite `assets/db/pokedex.sqlite` para PKScope.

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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data (GPL-3.0)
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── cache/web/                      # Gitignored download cache (HTML dumps & Legal_Matching_Pokeballs.xlsx)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
   - Arquivos JSON estruturados para dados básicos de espécies, estatísticas base, formas, tipos, habilidades, movimentos, nomes multilíngues e cadeias de evolução.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Fonte principal para nomes, descrições e títulos de Fitas e Marcas em vários idiomas.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Dados de fallback em alemão para locais de fitas, marcas, trocas dentro do jogo, diferenças de gênero e referências a Pokémon shiny trancados.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - Trocas dentro do jogo, Pokémon de presente e diferenças de gênero através das gerações.
5. **Planilha da Comunidade (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Matriz de Pokémon capturáveis por edição e correspondência de estética das Pokébolas.

> Os dumps de HTML baixados e `Legal_Matching_Pokeballs.xlsx` **não** são commitados no Git; `update_data.py` os busca sob demanda no diretório `tool/data_pipeline/cache/web/` ignorado pelo git (armazenado em cache internamente no CI via `actions/cache`). Veja [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) para os limites de licença.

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
4. `update_evolutions_db.py` (enriquece cadeias de evolução)
5. `update_cap_locks_and_trades.py` (injeta travas de troca e formas especiais)
6. `optimize_databases.py` (cria índices de cobertura, executa `ANALYZE`, `PRAGMA optimize;`, `VACUUM`)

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

### Etapa 3: Sincronizar Nomes de Pokémon em Múltiplos Idiomas
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Lê dinamicamente as línguas da franquia de `lib/i18n/languages.json`, altera `pokedex.sqlite` com colunas de idioma ausentes (`name_fr`, `name_ja`, etc.), e preenche os nomes localizados a partir do PokeAPI.*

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

## 6. Visão Geral do Esquema do Banco de Dados (`pokedex.sqlite`)

| Table | Description | Key Indexes |
|---|---|---|
| `pokemon` | Core species data for 1,025+ Pokémon including 10 franchise language columns (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `PRIMARY KEY (id)` |
| `forms` | Alternative, Regional, Mega, G-Max forms | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Regional Pokédex ordering mappings | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | Special groupings (Legendary, Ultra Beasts, etc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Complete learnsets across version groups | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Abilities and hidden abilities | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encounters` | In-game encounters and location types | `idx_encounters_poke (pokemon_id, version_group)` |
| `evolutions` | Recursive evolution chains | `PRIMARY KEY (species_id)` |
| `ribbons` | Ribbons across all generations | `PRIMARY KEY (id)` |
| `marks` | Marks across all generations | `PRIMARY KEY (id)` |
| `shiny_locks` | Granular shiny locks per game and form | `PRIMARY KEY (pokemon_id, form_name, game_version)` |
| `legal_balls` | Legal Pokéball matrix per generation | `idx_legal_balls_poke (pokemon_id, gen)` |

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

Todos os scripts de pipeline utilizam resolução de caminho relativo via `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Nunca codifique caminhos absolutos do sistema.
- Todos os dados de referência estáticos devem residir em `assets/db/pokedex.sqlite`.

---

## 9. Pacote de Modelo de Detecção de Formulários ML Local Opcional (`#88`)

`generate_form_ml_model.py` cria o pacote opcional de modelos ONNX para download (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` em formato `PKML` v1 com embeddings multi-protótipo normais e brilhantes em sprites 2D, renders 3D do HOME e artes oficiais, além de `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Teste de importação local:** Importe `dist_ml/pkscope_form_ml_pack.zip` diretamente na interface de configurações do Scanner via *Pacote Local (.zip)*.
- **Publicação OTA (`data-latest`):** Faça upload de `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` e `form_embeddings.bin` para o Release contínuo existente `data-latest` no GitHub (esses nomes de arquivos não colidem com `pokedex-*.sqlite.gz` ou `manifest.json`).
- **Testes de unidade (não necessita de torch):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
