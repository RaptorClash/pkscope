# PKScope-Datenbank-Generierungspipeline (`tool/data_pipeline/`)

> **Languages / Sprachen:** **[🇩🇪 Deutsch](README.de.md)** | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Dieses Verzeichnis enthält die vollständige Offline-Datenpipeline zur Erstellung und Optimierung der SQLite-Referenzdatenbank `assets/db/pokedex.sqlite` für PKScope.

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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 – Strukturierte JSON-Dateien für Artenkerndaten, Basisstatistiken, Formen, Typen, Fähigkeiten, Bewegungen, mehrsprachige Namen und Evolutionsketten.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 – Deutsche Namen, Band- und Markenbeschreibungen, Geschlechtsunterschiede und glänzende Mechaniken.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 – Umfassende historische Bandlisten, In-Game-Handel und Geschenk-Pokémon über Generationen hinweg.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 – Spielspezifische Geschenke und In-Game-Trades von Kanto über Paldea und Z-A.
5. **Community-Tabelle (`Legal_Matching_Pokeballs.xlsx`)**:
 – Fangbare Pokémon-Matrix pro Edition und passende Ballästhetik.

---

## 4. End-to-End-Pipeline-Ausführung (All-in-One-Runner)

Um die gesamte Pipeline nacheinander mit einem einzigen Befehl auszuführen, führen Sie „run_pipeline.py“ aus:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Der Läufer koordiniert automatisch:
1. „update_data.py“ (externe Assets und Submodul-Synchronisierung)
2. „build_database.py“ (generiert „assets/db/pokedex.sqlite“)
3. „update_pokemon_linguals.py“ (synchronisiert alle 10 offiziellen Franchise-Sprachen für alle Arten)
4. `update_evolutions_db.py` (bereichert Evolutionsketten)
5. `update_cap_locks_and_trades.py` (fügt Handels- und Sonderformsperren ein)
6. `optimize_databases.py` (erstellt abdeckende Indizes, führt `ANALYZE`, `PRAGMA activate;`, `VACUUM` aus)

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

### Schritt 3: Mehrsprachige Pokémon-Namen synchronisieren
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Liest Franchise-Sprachen dynamisch aus „lib/i18n/linguals.json“, ändert „pokedex.sqlite“ mit fehlenden Sprachspalten („name_fr“, „name_ja“ usw.) und füllt lokalisierte Namen aus PokeAPI.*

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

## 6. Übersicht über das Datenbankschema („pokedex.sqlite“)

| Tabelle | Beschreibung | Schlüsselindizes |
|---|---|---|
| „Pokémon“ | Kernartendaten für mehr als 1.025 Pokémon, einschließlich 10 Franchise-Sprachspalten („name_de“, „name_en“, „name_fr“, „name_es“, „name_it“, „name_ja“, „name_ko“, „name_zh_hans“, „name_zh_hant“) | `PRIMÄRSCHLÜSSEL (id)` |
| `Formulare` | Alternative, regionale, Mega- und G-Max-Formulare | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Regionale Pokédex-Bestellzuordnungen | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | Spezielle Gruppierungen (Legendär, Ultrabestien usw.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Komplette Lernsätze über Versionsgruppen hinweg | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Fähigkeiten und verborgene Fähigkeiten | `idx_pokemon_abilities_poke (pokemon_id)` |
| „Begegnungen“ | Begegnungen und Ortstypen im Spiel | `idx_encounters_poke (pokemon_id, version_group)` |
| „Entwicklungen“ | Rekursive Evolutionsketten | `PRIMÄRSCHLÜSSEL (species_id)` |
| `Bänder` | Bänder über alle Generationen hinweg | `PRIMÄRSCHLÜSSEL (id)` |
| `Marken` | Marken über alle Generationen hinweg | `PRIMÄRSCHLÜSSEL (id)` |
| `shiny_locks` | Körnige glänzende Locken pro Spiel und Form | `PRIMÄRSCHLÜSSEL (pokemon_id, form_name, game_version)` |
| `legal_balls` | Legale Pokéball-Matrix pro Generation | `idx_legal_balls_poke (pokemon_id, gen)` |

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

Alle Pipeline-Skripte verwenden relative Pfadauflösung über `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Absolut fest codierte Systempfade niemals verwenden.
- Alle statischen Referenzdaten müssen in `assets/db/pokedex.sqlite` gespeichert werden.
