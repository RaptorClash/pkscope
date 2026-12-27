# PKScope 資料庫生成管線 (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | **[🇹🇼 繁體中文](README.zh-hant.md)** | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

此目錄包含用於 PKScope 的 SQLite 參考資料庫 `assets/db/pokedex.sqlite` 的完整離線數據管道，以及生成和優化該資料庫的流程。

---

## 1. 概述與目標

PKScope 採用**離線優先**的理念運作。所有靜態系列資料（基礎屬性、替代形態、捕獲率、徽章、招式學習組、遇敵、閃光鎖定、多語言物種名稱，以及對應的精靈球）都會在建置時預先彙總至優化的 SQLite 資料庫，並隨應用程式一起發佈。

這樣可以消除執行時的網路延遲，防護 API 停機或上游變更造成的問題，並允許在沒有網路連線的情況下完整使用應用程式的功能。

---

## 2. 需求與設置

- **Python 3.10+**
- **Git** 支援子模組
- 安裝所需的 Python 套件:
  ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- 初始化並同步 git 子模組:
  ```bash
  git submodule update --init --recursive
  ```

---

## 3. 資料來源與目錄結構

該管道綜合來自多個可信賴社群和官方來源的數據：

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
   - 提供物種核心資料、基礎能力值、形態、屬性、特性、招式、多語言名稱及進化鏈的結構化 JSON 檔案。
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - 多語言彩帶與標記名稱、描述及稱號的主要來源。
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - 德文備援資料，包括彩帶位置、標記、遊戲內交換、性別差異及閃光鎖定參考。
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - 各世代遊戲內交換、贈送寶可夢及性別差異資訊。
5. **社群試算表 (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - 每個版本可捕獲寶可夢矩陣及相應的球體美感匹配。

> 下載的 HTML 備份與 `Legal_Matching_Pokeballs.xlsx` **不**會提交到 Git；`update_data.py` 會按需將它們抓取到被 Git 忽略的 `tool/data_pipeline/cache/web/` 目錄中（在 CI 中透過 `actions/cache` 內部緩存）。請參見 [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) 了解授權範圍。

---

## 4. 端到端流水線執行（全能執行器）

要使用單個命令按順序執行整個流程，請運行 `run_pipeline.py`：

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

運行者自動協調：
1. `update_data.py`（外部資產和子模組同步）
2. `build_database.py`（生成 `assets/db/pokedex.sqlite`）
3. `update_pokemon_languages.py`（同步所有 10 種官方特許經營語言的所有物種）
4. `update_evolutions_db.py`（充實進化鏈）
5. `update_cap_locks_and_trades.py`（注入交易和特殊形態鎖定）
6. `optimize_databases.py`（創建覆蓋索引，運行 `ANALYZE`、`PRAGMA optimize;`、`VACUUM`）

---

## 5. 手動執行步驟

如果你需要執行單個管道步驟：

### 步驟 1：同步原始外部數據與子模組
```bash
python update_data.py
```

### 步驟 2：編譯核心數據庫
```bash
python tool/data_pipeline/build_database.py
```

### 步驟 3：同步多語言寶可夢名稱
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*動態從 `lib/i18n/languages.json` 讀取系列語言，修改具有缺失語言欄位的 `pokedex.sqlite`（`name_fr`、`name_ja` 等），並從 PokeAPI 填充本地化名稱。*

### 步驟 4：豐富進化鏈
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### 步驟 5：注入鎖定與交易
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### 步驟 6：建立覆蓋索引並優化
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. 資料庫結構概覽 (`pokedex.sqlite`)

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

## 7. 驗證與品質保證

運行管道後，確保生成的資料庫符合所有測試不變式：

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. 路徑與編碼慣例

所有管道腳本都透過 `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
 使用相對路徑解析 - 絕不硬編碼絕對系統路徑。
- 所有靜態參考資料必須位於 `assets/db/pokedex.sqlite`。

---

## 9. 選用的本地 ML 形態檢測模型包 (`#88`)

`generate_form_ml_model.py` 建構了可選下載的 ONNX 模型包 (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` 為 `PKML` v1 格式，包含 2D 精靈、3D HOME 渲染及官方藝術作品的普通與光亮多原型嵌入，以及 `ml_form_manifest.json`)：

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **本地導入測試：** 可透過 *Local Pack (.zip)* 在掃描器設置 UI 中直接導入 `dist_ml/pkscope_form_ml_pack.zip`。
- **OTA 發佈 (`data-latest`)：** 將 `ml_form_manifest.json`、`form_mobilenetv3_small.onnx` 和 `form_embeddings.bin` 上傳至現有的滾動 `data-latest` GitHub 釋出（這些檔案名稱不會與 `pokedex-*.sqlite.gz` 或 `manifest.json` 衝突）。
- **單元測試（不需要 Torch）：**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
