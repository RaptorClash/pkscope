# Конвейер генерации базы данных PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | **[🇷🇺 Русский](README.ru.md)**

Этот каталог содержит полный автономный конвейер обработки данных для генерации и оптимизации справочной базы данных SQLite `assets/db/pokedex.sqlite` для PKScope.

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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 — структурированные файлы JSON для основных данных видов, базовой статистики, форм, типов, способностей, движений, многоязычных названий и цепочек развития.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 — немецкие имена, описания лент и знаков, гендерные различия и блестящая механика.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 — полные исторические списки лент, внутриигровые обмены и подарочные покемоны разных поколений.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 — специфичные для игры подарки и внутриигровые сделки от Канто до Палдеа и Z-A.
5. **Таблица сообщества (`Legal_Matching_Pokeballs.xlsx`)**:
 — матрица пойманных покемонов для каждого выпуска и соответствующий внешний вид мяча.

---

## 4. Сквозное выполнение конвейера (универсальный бегун)

Чтобы последовательно выполнить весь конвейер с помощью одной команды, запустите `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Бегун автоматически координирует: 
1. `update_data.py` (внешние ресурсы и синхронизация подмодулей)
2. `build_database.py` (генерирует `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (синхронизирует все 10 официальных языков франшизы для всех видов)
4. `update_evolutions_db.py` (обогащает цепочки эволюции)
5. `update_cap_locks_and_trades.py` (вводит торговые и специальные блокировки формы)
6. `optimize_databases.py` (создает покрывающие индексы, запускает `ANALYZE`, `PRAGMAOptimize;`, `VACUUM`)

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

### Шаг 3: Синхронизация многоязычных имен покемонов
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Динамически читает языки франшизы из `lib/i18n/languages.json`, изменяет `pokedex.sqlite` с отсутствующими языковыми столбцами (`name_fr`, `name_ja` и т. д.) и заполняет локализованные имена из PokeAPI.*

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

| Стол | Описание | Ключевые индексы |
|---|---|---|
| `покемон` | Основные данные о видах для более чем 1025 покемонов, включая 10 языковых столбцов франшизы (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `ПЕРВИЧНЫЙ КЛЮЧ (id)` |
| `формы` | Альтернативные, Региональные, Мега, G-Max формы | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Региональные карты заказа покедекса | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `специальные_дексы` | Особые группы (Легендарные, Ультра-Чудовища и т. д.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Полные учебные материалы по группам версий | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Способности и скрытые способности | `idx_pokemon_abilities_poke (pokemon_id)` |
| `встречи` | Внутриигровые встречи и типы локаций | `idx_encounters_poke (pokemon_id, version_group)` |
| `эволюции` | Рекурсивные цепи эволюции | `ПЕРВИЧНЫЙ КЛЮЧ (species_id)` |
| `ленты` | Ленты для всех поколений | `ПЕРВИЧНЫЙ КЛЮЧ (id)` |
| `знаки` | Отметки всех поколений | `ПЕРВИЧНЫЙ КЛЮЧ (id)` |
| `shiny_locks` | Гранулированные блестящие замки на игру и форму | `ПЕРВИЧНЫЙ КЛЮЧ (pokemon_id, form_name, game_version)` |
| `юридические_шарики` | Легальная матрица покеболов на поколение | `idx_legal_balls_poke (pokemon_id, gen)` |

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
