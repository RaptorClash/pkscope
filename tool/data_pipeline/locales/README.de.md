# PKScope-Datenbankgenerierungspipeline (`tool/data_pipeline/`)

> **Languages / Sprachen:** **[🇩🇪 Deutsch](README.de.md)** | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Dieses Verzeichnis enthält die vollständige Offline-Datenpipeline zum Generieren und Optimieren der SQLite-Referenzdatenbank `assets/db/pokedex.sqlite` für PKScope.

---

## 1. Übersicht & Ziele

PKScope arbeitet nach einer **Offline-First**-Philosophie. Alle statischen Franchise-Daten (Basiswerte, alternative Formen, Fangraten, Bänder, Angriffs-Lernsets, Begegnungen, Shiny-Sperren, mehrsprachige Artennamen und passende Bälle) werden zur Build-Zeit voraggregiert in einer optimierten SQLite-Datenbank gespeichert und mit der App ausgeliefert.

Dies eliminiert Laufzeit-Netzwerklatenzen, schützt vor API-Ausfällen oder fehlerhaften Änderungen von Drittanbietern und ermöglicht die vollständige Funktionalität der App ohne Internetverbindung.

---

## 2. Anforderungen & Einrichtung

- **Python 3.10+**
- **Git** mit Submodul-Unterstützung
- Erforderliche Python-Pakete installieren:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Git-Submodule initialisieren und synchronisieren:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Datenquellen und Verzeichnisstruktur

Die Pipeline synthetisiert Daten aus mehreren vertrauenswürdigen Community- und offiziellen Quellen:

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
   - Strukturierte JSON-Dateien für Spezies-Kerndaten, Basiswerte, Formen, Typen, Fähigkeiten, Attacken, mehrsprachige Namen und Evolutionsketten.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Primäre Quelle für mehrsprachige Ribbon- & Mark-Namen, Beschreibungen und Titel.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Deutsche Fallback-Daten für Ribbon-Standorte, Marks, In-Game-Trades, Geschlechtsunterschiede und Shiny-Lock-Referenzen.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - In-Game-Trades, Geschenk-Pokémon und Geschlechtsunterschiede über die Generationen hinweg.
5. **Community Spreadsheet (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Fangbare Pokémon-Matrix pro Edition und passende Ball-Ästhetik.

> Heruntergeladene HTML-Dumps und `Legal_Matching_Pokeballs.xlsx` werden **nicht** in Git committet; `update_data.py` lädt sie bei Bedarf in das git-ignorierte Verzeichnis `tool/data_pipeline/cache/web/` (intern im CI über `actions/cache` zwischengespeichert). Siehe [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) für Lizenzgrenzen.

---

## 4. End-to-End-Pipeline-Ausführung (All-in-One-Runner)

Um die gesamte Pipeline nacheinander mit einem einzigen Befehl auszuführen, führen Sie `run_pipeline.py` aus:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Der Runner koordiniert automatisch:
1. `update_data.py` (externe Assets und Submodul-Synchronisation)
2. `build_database.py` (generiert `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (synchronisiert alle 10 offiziellen Franchise-Sprachen für alle Spezies)
4. `update_evolutions_db.py` (bereichert Evolutionsketten)
5. `update_cap_locks_and_trades.py` (fügt Handels- und Spezialform-Sperren ein)
6. `optimize_databases.py` (erstellt Abdeckungsindizes, führt `ANALYZE`, `PRAGMA optimize;`, `VACUUM` aus)

---

## 5. Manuelle Ausführungsschritte

Wenn Sie einzelne Pipeline-Schritte ausführen müssen:

### Schritt 1: Externe Rohdaten und Submodule synchronisieren
```bash
python update_data.py
```

### Schritt 2: Kerndatenbank kompilieren
```bash
python tool/data_pipeline/build_database.py
```

### Schritt 3: Synchronisiere mehrsprachige Pokémon-Namen
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Liest dynamisch die Franchise-Sprachen von `lib/i18n/languages.json`, verändert `pokedex.sqlite` mit fehlenden Sprachspalten (`name_fr`, `name_ja` usw.) und füllt die lokalisierten Namen aus der PokeAPI ein.*

### Schritt 4: Evolutionsketten anreichern
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Schritt 5: Sperren und Trades einfügen
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Schritt 6: Abdeckindizes erstellen und optimieren
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Datenbankschema Übersicht (`pokedex.sqlite`)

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

## 7. Verifizierung und Qualitätssicherung

Stellen Sie nach dem Ausführen der Pipeline sicher, dass die generierte Datenbank alle Testinvarianten erfüllt:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Pfad- und Codierungsrichtlinien

Alle Pipeline-Skripte verwenden die relative Pfadauflösung über `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Niemals absolute Systempfade hartcodieren.
- Alle statischen Referenzdaten müssen in `assets/db/pokedex.sqlite` gespeichert werden.

---

## 9. Optionales lokales ML-Form-Erkennungsmodell-Paket (`#88`)

`generate_form_ml_model.py` erstellt das optionale herunterladbare ONNX-Modellpaket (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` im `PKML` v1-Format mit normalen & glänzenden Multi-Prototyp-Embeddings für 2D-Sprites, 3D-HOME-Renderings und offizielles Artwork, plus `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Lokaler Importtest:** Importiere `dist_ml/pkscope_form_ml_pack.zip` direkt in der Scanner-Einstellungen-UI über *Lokales Paket (.zip)*.
- **OTA-Veröffentlichung (`data-latest`):** Lade `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` und `form_embeddings.bin` in das bestehende rollende `data-latest` GitHub-Release hoch (diese Dateinamen kollidieren nicht mit `pokedex-*.sqlite.gz` oder `manifest.json`).
- **Unit-Tests (kein Torch erforderlich):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
