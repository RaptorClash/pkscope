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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 - 用于物种核心数据、基础统计数据、形式、类型、能力、动作、多语言名称和进化链的结构化 JSON 文件。
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - 德国名字、丝带和标记描述、性别差异和闪亮的机制。
3。 **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - 综合历史丝带列表、游戏内交易和跨代礼物神奇宝贝。
4。 **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - 从关东到 Paldea 和 Z-A.
5 的游戏特定礼物和游戏内交易。 **社区电子表格 (`Legal_Matching_Pokeballs.xlsx`)**：
 - 每个版本的可捕捉神奇宝贝矩阵和匹配的球美学。

---

## 4. 端到端管道执行（All-in-One Runner）

要使用单个命令按顺序执行整个管道，请运行 `run_pipeline.py`：

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

跑步者自动坐标：
1。 `update_data.py`（外部资产和子模块同步）
2。 `build_database.py`（生成 `assets/db/pokedex.sqlite`）
3。 `update_pokemon_languages.py`（同步所有物种的所有 10 种官方特许经营语言）
4。 `update_evolutions_db.py`（丰富进化链）
5。 `update_cap_locks_and_trades.py`（注入贸易和特殊形式锁）
6。 `optimize_databases.py` （创建覆盖索引，运行 `ANALYZE`、`PRAGMA optimize;`、`VACUUM`）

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

### 步骤 3：同步多语言神奇宝贝名称
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*从 `lib/i18n/languages.json` 动态读取特许经营语言，用缺少的语言列（`name_fr`、`name_ja` 等）更改 `pokedex.sqlite`，并从 PokeAPI 填充本地化名称。*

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

## 6. 数据库架构概述 (`pokedex.sqlite`)

| 表| 描述 | 主要索引 |
|---|---|---|
| `pokemon` | `pokemon` 超过 1,025 个神奇宝贝的核心物种数据，包括 10 个特许语言列（`name_de`、`name_en`、`name_fr`、`name_es`、`name_it`、`name_ja`、`name_ko`、`name_zh_hans`、 `name_zh_hant`) | `PRIMARY KEY (id)` |
| `forms` | `forms` 另类、区域性、大型、G-Max 形式 | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | `dex_orders` 区域图鉴订购映射 | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | `special_dexes` 特殊分组（传奇、究极野兽等）| `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | `pokemon_moves` 跨版本组的完整学习集 | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | `pokemon_abilities` 能力和隐藏能力| `idx_pokemon_abilities_poke (pokemon_id)` |
| `encounters` | `encounters` 游戏中的遭遇和地点类型 | `idx_encounters_poke (pokemon_id, version_group)` |
| `evolutions` | `evolutions` 递归进化链| `PRIMARY KEY (species_id)` |
| `ribbons` | `ribbons` 跨越各代的丝带| `PRIMARY KEY (id)` |
| `marks` | `marks` 跨越各代人的印记 | `PRIMARY KEY (id)` |
| `shiny_locks` | `shiny_locks` 每场比赛和形式的颗粒状闪亮锁 | `PRIMARY KEY (pokemon_id, form_name, game_version)` |
| `legal_balls` | `legal_balls` 每代合法精灵球矩阵 | `idx_legal_balls_poke (pokemon_id, gen)` | `idx_legal_balls_poke (pokemon_id, gen)`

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

所有管道脚本通过 `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
 使用相对路径解析：
- 永远不要硬编码绝对系统路径。
- 所有静态参考数据必须存放在 `assets/db/pokedex.sqlite` 中。