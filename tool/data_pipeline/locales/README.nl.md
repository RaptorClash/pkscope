# PKScope-pijplijn voor het genereren van databases (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | **[🇳🇱 Nederlands](README.nl.md)** | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Deze directory bevat de volledige offline datapijplijn voor het genereren en optimaliseren van de SQLite-referentiedatabase `assets/db/pokedex.sqlite` voor PKscope.

---

## 1. Overzicht & Doelstellingen

PKScope werkt volgens een **Offline-First** filosofie. Alle statische franchisegegevens (basisstatistieken, alternatieve vormen, vangstpercentages, linten, aanvalleringen van bewegingen, ontmoetingen, shiny locks, meertalige soortennamen en bijpassende ballen) worden vooraf samengevoegd in een geoptimaliseerde SQLite-database tijdens de bouwtijd en meegeleverd met de app.

Dit elimineert runtime-netwerkvertraging, beschermt tegen API-uitval of brekende wijzigingen stroomopwaarts, en maakt volledige app-functionaliteit zonder internetverbinding mogelijk.

---

## 2. Vereisten & Installatie

- **Python 3.10+**
- **Git** met submodule-ondersteuning
- Installeer vereiste Python-pakketten:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Initialiseer en synchroniseer git-submodules:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Gegevensbronnen en directorystructuur

De pijplijn synthetiseert gegevens uit meerdere vertrouwde community- en officiële bronnen:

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
   - Gestructureerde JSON-bestanden voor kerngegevens van soorten, basisstatistieken, vormen, types, vaardigheden, bewegingen, meertalige namen en evolutieketens.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Primaire bron voor meertalige Ribbon- & Mark-namen, beschrijvingen en titels.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Duitse fallback-gegevens voor ribbon-locaties, marks, in-game ruilen, geslachtsverschillen en shiny-lock referenties.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - In-game ruilen, cadeau Pokémon en geslachtsverschillen over generaties heen.
5. **Community Spreadsheet (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Vangbare Pokémon-matrix per editie en bijpassende balesthetiek.

> Gedownloade HTML-dumps en `Legal_Matching_Pokeballs.xlsx` worden **niet** naar Git gecommit; `update_data.py` haalt ze op aanvraag binnen in de gitignored `tool/data_pipeline/cache/web/`-map (intern gecachet in CI via `actions/cache`). Zie [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) voor de licentiegrenzen.

---

## 4. End-to-end pijplijnuitvoering (alles-in-één runner)

Om de volledige pijplijn achtereenvolgens met één commando uit te voeren, voer `run_pipeline.py` uit:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

De runner coördineert automatisch:
1. `update_data.py` (externe bronnen en submodule-synchronisatie)
2. `build_database.py` (genereert `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (synchroniseert alle 10 officiële franchise-talen voor alle soorten)
4. `update_evolutions_db.py` (verrijkt evolutieketens)
5. `update_cap_locks_and_trades.py` (injecteert handels- en speciale vormsloten)
6. `optimize_databases.py` (maakt dekkende indexen, voert `ANALYZE`, `PRAGMA optimize;`, `VACUUM` uit)

---

## 5. Handmatige uitvoeringsstappen

Als u afzonderlijke pijplijnstappen moet uitvoeren:

### Stap 1: Synchroniseer onbewerkte externe gegevens en submodules
```bash
python update_data.py
```

### Stap 2: Basisdatabase compileren
```bash
python tool/data_pipeline/build_database.py
```

### Stap 3: Synchroniseer meertalige Pokémon-namen
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Leest dynamisch franchisetalen uit `lib/i18n/languages.json`, wijzigt `pokedex.sqlite` met ontbrekende taalkolommen (`name_fr`, `name_ja`, enz.), en vult gelokaliseerde namen vanuit PokeAPI in.*

### Stap 4: Verrijk evolutieketens
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Stap 5: Sloten & Transacties injecteren
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Stap 6: Dekkingsindexen maken en optimaliseren
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Overzicht van het databaseschema (`pokedex.sqlite`)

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

## 7. Verificatie en kwaliteitsborging

Zorg er na het uitvoeren van de pijplijn voor dat de gegenereerde database aan alle testinvarianten voldoet:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Pad- & Codeerconventies

Alle pijplijnscripts maken gebruik van relatieve padresolutie via `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Hardcode nooit absolute systeem paden.
- Alle statische referentiegegevens moeten zich bevinden in `assets/db/pokedex.sqlite`.

---

## 9. Optioneel Lokaal ML Formulier-Detectie Modelpakket (`#88`)

`generate_form_ml_model.py` bouwt het optioneel downloadbare ONNX modelpakket (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` in `PKML` v1-formaat met normale & glanzende multi-prototype embeddings over 2D sprites, 3D HOME renders en officieel artwork, plus `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Lokale import testing:** Importeer `dist_ml/pkscope_form_ml_pack.zip` direct in de Scanner instellingen UI via *Lokaal Pakket (.zip)*.
- **OTA publicatie (`data-latest`):** Upload `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` en `form_embeddings.bin` naar de bestaande lopende `data-latest` GitHub Release (deze bestandsnamen botsen niet met `pokedex-*.sqlite.gz` of `manifest.json`).
- **Unit tests (geen torch vereist):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
