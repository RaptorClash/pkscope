# PKScope Database Generatie Pipeline (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | **[🇳🇱 Nederlands](README.nl.md)** | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Deze map bevat de complete offline dataverwerkingspijplijn om de SQLite-referentiedatabase `assets/db/pokedex.sqlite` voor PKScope te genereren en optimaliseren.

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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 - Gestructureerde JSON-bestanden voor kerngegevens van soorten, basisstatistieken, vormen, typen, vaardigheden, bewegingen, meertalige namen en evolutieketens.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - Duitse namen, lint- en merkbeschrijvingen, geslachtsverschillen en glanzende mechanica.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - Uitgebreide historische lintlijsten, in-game transacties en cadeau-Pokémon over generaties heen.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - Spelspecifieke geschenken en in-game transacties van Kanto via Paldea en Z-A.
5. **Community Spreadsheet (`Legal_Matching_Pokeballs.xlsx`)**:
 - Vangbare Pokémon-matrix per editie en bijpassende bal-esthetiek.

---

## 4. End-to-end pijplijnuitvoering (alles-in-één runner)

Om de hele pijplijn achtereenvolgens uit te voeren met een enkele opdracht, voer je `run_pipeline.py` uit:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

De loper coördineert automatisch:
1. `update_data.py` (externe assets en submodulesynchronisatie)
2. `build_database.py` (genereert `assets/db/pokedex.sqlite`)
3. `update_pokemon_linguals.py` (synchroniseert alle 10 officiële franchisetalen voor alle soorten)
4. `update_evolutions_db.py` (verrijkt evolutieketens)
5. `update_cap_locks_and_trades.py` (injecteert handels- en speciale formuliervergrendelingen)
6. `optimize_databases.py` (creëert overkoepelende indexen, voert `ANALYZE`, `PRAGMA optimize;`, `VACUUM` uit)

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
*Leest dynamisch franchisetalen uit `lib/i18n/linguals.json`, wijzigt `pokedex.sqlite` met ontbrekende taalkolommen (`name_fr`, `name_ja`, enz.), en vult gelokaliseerde namen uit PokeAPI in.*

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

## 6. Overzicht databaseschema (`pokedex.sqlite`)

| Tabel | Beschrijving | Sleutelindexen |
|---|---|---|
| `Pokemon` | Kernsoortgegevens voor meer dan 1.025 Pokémon, waaronder 10 franchisetaalkolommen (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `PRIMARY SLEUTEL (id)` |
| `formulieren` | Alternatieve, regionale, mega-, G-Max-formulieren | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Regionale Pokédex-besteltoewijzingen | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `speciale_dexes` | Speciale groeperingen (Legendary, Ultra Beasts, etc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Volledige leersets voor verschillende versiegroepen | `idx_pokemon_moves_poke (pokemon_id, versiegroep)` |
| `pokemon_vaardigheden` ​​| Vaardigheden en verborgen vaardigheden | `idx_pokemon_abilities_poke (pokemon_id)` |
| `ontmoetingen` | In-game ontmoetingen en locatietypen | `idx_encounters_poke (pokemon_id, versiegroep)` |
| `evoluties` | Recursieve evolutieketens | `PRIMARY SLEUTEL (soort_id)` |
| `linten` | Linten van alle generaties | `PRIMARY SLEUTEL (id)` |
| `merken` | Merken over alle generaties heen | `PRIMARY SLEUTEL (id)` |
| `glimmende_sloten` | Korrelige glanzende lokken per spel en vorm | `PRIMARY KEY (Pokemon_id, form_name, game_version)` |
| `legale_ballen` | Juridische Pokéball-matrix per generatie | `idx_legal_balls_poke (pokemon_id, gen)` |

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
- Nooit absolute systeem paden hardcoderen.
- Alle statische referentiegegevens moeten aanwezig zijn in `assets/db/pokedex.sqlite`.
