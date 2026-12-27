# Конвейер создания базы данных PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | **[🇷🇺 Русский](README.ru.md)**

Этот каталог содержит полный автономный конвейер данных для создания и оптимизации эталонной базы данных SQLite `assets/db/pokedex.sqlite` для PKScope.

---

## 1. Обзор и цели

PKScope работает на философии **Offline-First**. Все статические данные франшизы (базовые характеристики, альтернативные формы, шансы поимки, ленты, наборы изучаемых приёмов, встречи, блокировки блестящих покемонов, многоязычные названия видов и соответствующие покеболы) предварительно агрегируются в оптимизированную базу данных SQLite во время сборки и поставляются вместе с приложением.

Это устраняет сетевую задержку во время выполнения, защищает от простоя API или разрушительных изменений в вышестоящих системах и позволяет использовать все функции приложения без подключения к интернету.

---

## 2. Требования и настройка

- **Python 3.10+**
- **Git** с поддержкой подмодулей
- Установите необходимые пакеты Python:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Инициализируйте и синхронизируйте подмодули git:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Источники данных и структура каталогов

Конвейер синтезирует данные из нескольких доверенных сообществ и официальных источников:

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
   - Структурированные JSON-файлы для основных данных о видах, базовых характеристик, форм, типов, способностей, движений, многоязычных названий и цепочек эволюции.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Основной источник многоязычных названий, описаний и титулов лент и отметок.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Немецкие запасные данные о местах расположения лент, отметках, внутриигровых обменах, различиях по полу и ссылках на shiny-lock.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - Внутриигровые обмены, подарочные Покемоны и различия по полу во всех поколениях.
5. **Community Spreadsheet (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Матрица ловимых Покемонов по каждому изданию и соответствие эстетики шаров.

> Загруженные HTML дампы и `Legal_Matching_Pokeballs.xlsx` **не** коммитятся в Git; `update_data.py` загружает их по требованию в игнорируемый git каталог `tool/data_pipeline/cache/web/` (кэшируется внутренне в CI через `actions/cache`). См. [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) для информации о границах лицензий.

---

## 4. Сквозное выполнение конвейера (универсальный бегун)

Чтобы выполнить весь конвейер последовательно одной командой, выполните `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Бегун автоматически координирует:
1. `update_data.py` (синхронизация внешних ресурсов и субмодулей)
2. `build_database.py` (генерирует `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (синхронизация всех 10 официальных языков франшизы для всех видов)
4. `update_evolutions_db.py` (обогащение цепочек эволюции)
5. `update_cap_locks_and_trades.py` (внедряет блокировки торговли и специальных форм)
6. `optimize_databases.py` (создает покрывающие индексы, выполняет `ANALYZE`, `PRAGMA optimize;`, `VACUUM`)

---

## 5. Этапы выполнения вручную

Если вам нужно выполнить отдельные шаги конвейера:

### Шаг 1. Синхронизируйте необработанные внешние данные и подмодули
```bash
python update_data.py
```

### Шаг 2. Компиляция основной базы данных
```bash
python tool/data_pipeline/build_database.py
```

### Шаг 3: Синхронизация названий Покемонов на нескольких языках
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Динамически считывает языки франшизы из `lib/i18n/languages.json`, изменяет `pokedex.sqlite`, добавляя отсутствующие языковые столбцы (`name_fr`, `name_ja` и т.д.), и заполняет локализованные названия из PokeAPI.*

### Шаг 4: Обогатите цепочки эволюции
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Шаг 5. Внедрение локировок и сделок
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Шаг 6. Создайте покрывающие индексы и оптимизируйте
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Обзор схемы базы данных (`pokedex.sqlite`)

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

## 7. Проверка и обеспечение качества

После запуска конвейера убедитесь, что сгенерированная база данных удовлетворяет всем тестовым инвариантам:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Путь и соглашения по кодированию

Все скрипты конвейера используют разрешение относительных путей через `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Никогда не используйте жестко заданные абсолютные системные пути.
- Все статические справочные данные должны находиться в `assets/db/pokedex.sqlite`.

---

## 9. Дополнительный локальный пакет модели ML для обнаружения форм (`#88`)

`generate_form_ml_model.py` создает дополнительный загружаемый пакет моделей ONNX (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` в формате `PKML` v1 с нормальными и блестящими мульти-прототипными векторами для 2D спрайтов, 3D рендеров HOME и официальных иллюстраций, плюс `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Тестирование локального импорта:** Импортируйте `dist_ml/pkscope_form_ml_pack.zip` напрямую в интерфейсе настроек Сканера через *Local Pack (.zip)*.
- **Публикация OTA (`data-latest`):** Загрузите `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` и `form_embeddings.bin` в существующий текущий релиз GitHub `data-latest` (имена этих файлов не пересекаются с `pokedex-*.sqlite.gz` или `manifest.json`).
- **Юнит-тесты (без необходимости в torch):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
