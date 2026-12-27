# PKScope 数据库生成管道 (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | **[🇨🇳 简体中文](README.zh-hans.md)** | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

该目录包含完整的离线数据管道，用于为 PKScope 生成和优化 SQLite 参考数据库 `assets/db/pokedex.sqlite`。

---

## 1. 概述与目标

PKScope 遵循 **离线优先**（Offline-First）的理念。所有静态的特许经营数据（基础属性、替代形态、捕获率、缎带、技能学习表、遭遇信息、闪光锁、多语言物种名称以及匹配的精灵球）都在构建时预先汇总到优化过的 SQLite 数据库中，并随应用一起发布。

这消除了运行时的网络延迟，防止 API 停机或上游的破坏性更改，并允许在没有互联网连接的情况下使用完整的应用功能。

---

## 2. 需求与设置

- **Python 3.10+**
- **具有子模块支持的 Git**
- 安装所需的 Python 包：
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- 初始化和同步 git 子模块：
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. 数据源和目录结构

该管道综合了来自多个可信社区和官方来源的数据：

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
   - 提供关于宝可梦种类核心数据、基础属性、形态、类型、能力、招式、多语言名称以及进化链的结构化 JSON 文件。
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - 多语言缎带与标记名称、描述及头衔的主要来源。
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - 提供德国备用数据，包括缎带位置、标记、游戏内交换、性别差异及闪光锁定参考。
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - 各代游戏内交换、礼物宝可梦及性别差异数据。
5. **Community Spreadsheet (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - 每个版本可捕捉宝可梦的矩阵及对应的精灵球美观匹配信息。

> 下载的 HTML 转储和 `Legal_Matching_Pokeballs.xlsx` **不会** 提交到 Git；`update_data.py` 会按需将它们获取到被 git 忽略的 `tool/data_pipeline/cache/web/` 目录中（通过 `actions/cache` 在 CI 中内部缓存）。有关许可边界，请参见 [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md)。

---

## 4. 端到端管道执行（All-in-One Runner）

要用单个命令按顺序执行整个管道，请运行 `run_pipeline.py`：

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

运行器会自动协调：
1. `update_data.py`（外部资源和子模块同步）
2. `build_database.py`（生成 `assets/db/pokedex.sqlite`）
3. `update_pokemon_languages.py`（同步所有 10 种官方特许经营语言的所有物种）
4. `update_evolutions_db.py`（丰富进化链）
5. `update_cap_locks_and_trades.py`（注入交易和特殊形态锁）
6. `optimize_databases.py`（创建覆盖索引，运行 `ANALYZE`、`PRAGMA optimize;`、`VACUUM`）

---

## 5.手动执行步骤

如果您需要运行单独的管道步骤：

### 步骤 1：同步原始外部数据和子模块
```bash
python update_data.py
```

### 步骤2：编译核心数据库
```bash
python tool/data_pipeline/build_database.py
```

### 步骤 3：同步多语言宝可梦名称
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*动态从 `lib/i18n/languages.json` 读取系列语言，修改 `pokedex.sqlite` 中缺失的语言列（`name_fr`、`name_ja` 等），并从 PokeAPI 填充本地化名称。*

### 步骤4：丰富进化链
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### 步骤 5：注入锁和交易
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### 步骤 6：创建覆盖索引并优化
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. 数据库模式概览 (`pokedex.sqlite`)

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

## 7. 验证和质量保证

运行管道后，确保生成的数据库满足所有测试不变量：

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. 路径与编码规范

所有管道脚本都通过 `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
 使用相对路径解析：
- 禁止硬编码绝对系统路径。
- 所有静态参考数据必须存放在 `assets/db/pokedex.sqlite` 中。

---

## 9. 可选本地 ML 形态检测模型包 (`#88`)

`generate_form_ml_model.py` 构建了可选的可下载 ONNX 模型包 (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` 以 `PKML` v1 格式，包含二维精灵、三维 HOME 渲染和官方 artwork 的普通 & 闪亮多原型嵌入，以及 `ml_form_manifest.json`)：

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **本地导入测试：** 通过 *本地包 (.zip)* 在扫描器设置 UI 中直接导入 `dist_ml/pkscope_form_ml_pack.zip`。

- **OTA 发布 (`data-latest`)：** 将 `ml_form_manifest.json`、`form_mobilenetv3_small.onnx` 和 `form_embeddings.bin` 上传到现有的滚动 `data-latest` GitHub Release（这些文件名不会与 `pokedex-*.sqlite.gz` 或 `manifest.json` 冲突）。

- **单元测试（无需 torch）：**

```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```