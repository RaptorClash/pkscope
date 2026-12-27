# Potok generowania bazy danych PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | **[🇵🇱 Polski](README.pl.md)** | [🇷🇺 Русский](README.ru.md)

Ten katalog zawiera kompletny potok danych offline do generowania i optymalizacji referencyjnej bazy danych SQLite `assets/db/pokedex.sqlite` dla PKScope.

---

## 1. Przegląd i cele

PKScope działa w filozofii **Offline-First**. Wszystkie statyczne dane franczyzy (bazowe statystyki, alternatywne formy, wskaźniki złapania, wstążki, zestawy nauki ruchów, spotkania, blokady shiny, wielojęzyczne nazwy gatunków i dopasowane kule) są wstępnie zebrane w zoptymalizowanej bazie danych SQLite w czasie kompilacji i dołączone do aplikacji.

To eliminuje opóźnienia sieciowe podczas działania, chroni przed przestojami API lub awariami zmian w górnym strumieniu i pozwala na pełną funkcjonalność aplikacji bez połączenia z internetem.

---

## 2. Wymagania i konfiguracja

- **Python 3.10+**
- **Git** z obsługą podmodułów
- Zainstaluj wymagane pakiety Pythona:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Inicjuj i synchronizuj podmoduły git:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Źródła danych i struktura katalogów

Potok syntetyzuje dane z wielu zaufanych społeczności i oficjalnych źródeł:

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
   - Strukturalne pliki JSON zawierające podstawowe dane o gatunkach, podstawowe statystyki, formy, typy, zdolności, ruchy, nazwy w wielu językach oraz łańcuchy ewolucyjne.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Główne źródło nazw wstążek i znaków, opisów i tytułów w wielu językach.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Niemieckie dane zastępcze dotyczące lokalizacji wstążek, znaków, wymian w grze, różnic płci oraz odniesień do shiny-lock.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - Wymiany w grze, Pokémony upominkowe oraz różnice płci w kolejnych generacjach.
5. **Community Spreadsheet (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Macierz możliwych do złapania Pokémonów według edycji i dopasowanie estetyki pokeballi.

> Pobierane zrzuty HTML i `Legal_Matching_Pokeballs.xlsx` **nie** są zatwierdzane do Git; `update_data.py` pobiera je na żądanie do katalogu `tool/data_pipeline/cache/web/` ignorowanego przez git (buforowane wewnętrznie w CI za pomocą `actions/cache`). Zobacz [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) w celu poznania granic licencji.

---

## 4. Kompleksowe wykonanie rurociągu (wszystko w jednym)

Aby wykonać cały proces sekwencyjnie za pomocą jednej komendy, uruchom `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Biegacz automatycznie koordynuje:
1. `update_data.py` (zewnętrzne zasoby i synchronizacja podmodułów)
2. `build_database.py` (generuje `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (synchronizuje wszystkie 10 oficjalnych języków franczyzowych dla wszystkich gatunków)
4. `update_evolutions_db.py` (wzbogaca łańcuchy ewolucyjne)
5. `update_cap_locks_and_trades.py` (wstrzykuje blokady handlu i specjalnych form)
6. `optimize_databases.py` (tworzy indeksy pokrywające, uruchamia `ANALYZE`, `PRAGMA optimize;`, `VACUUM`)

---

## 5. Kroki wykonania ręcznego

Jeśli chcesz uruchomić poszczególne etapy potoku:

### Krok 1: Synchronizuj surowe dane zewnętrzne i moduły podrzędne
```bash
python update_data.py
```

### Krok 2: Skompiluj podstawową bazę danych
```bash
python tool/data_pipeline/build_database.py
```

### Krok 3: Synchronizuj wielojęzyczne nazwy Pokémonów
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Dynamicznie odczytuje języki franczyzy z `lib/i18n/languages.json`, modyfikuje `pokedex.sqlite` o brakujące kolumny językowe (`name_fr`, `name_ja` itd.), i wypełnia zlokalizowane nazwy z PokeAPI.*

### Krok 4: Wzbogać łańcuchy ewolucji
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Krok 5: Wstrzykiwanie blokad i transakcji
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Krok 6: Utwórz indeksy pokrywające i optymalizuj
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Przegląd schematu bazy danych (`pokedex.sqlite`)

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

## 7. Weryfikacja i zapewnienie jakości

Po uruchomieniu potoku upewnij się, że wygenerowana baza danych spełnia wszystkie niezmienniki testowe:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Konwencje dotyczące ścieżek i kodowania

Wszystkie skrypty potoków wykorzystują rozwiązywanie ścieżek względnych za pomocą `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Nigdy nie stosuj sztywnych, absolutnych ścieżek systemowych.
- Wszystkie statyczne dane referencyjne muszą znajdować się w `assets/db/pokedex.sqlite`.

---

## 9. Opcjonalny lokalny pakiet modeli ML do wykrywania formularzy (`#88`)

`generate_form_ml_model.py` buduje opcjonalny pakiet modeli ONNX do pobrania (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` w formacie `PKML` v1 z normalnymi i błyszczącymi wieloprototypowymi osadzeniami w 2D sprite'ach, renderach 3D HOME oraz oficjalnej grafice, plus `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Testowanie lokalnego importu:** Importuj `dist_ml/pkscope_form_ml_pack.zip` bezpośrednio w interfejsie ustawień Skanera przez *Local Pack (.zip)*.
- **Publikacja OTA (`data-latest`):** Prześlij `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` i `form_embeddings.bin` do istniejącego, bieżącego wydania `data-latest` na GitHub (te nazwy plików nie kolidują z `pokedex-*.sqlite.gz` ani `manifest.json`).
- **Testy jednostkowe (bez wymaganego torch):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
