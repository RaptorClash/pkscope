# Pipeline di generazione del database PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | **[🇮🇹 Italiano](README.it.md)** | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Questa directory contiene la pipeline di dati offline completa per generare e ottimizzare il database di riferimento SQLite `assets/db/pokedex.sqlite` per PKScope.

---

## 1. Panoramica e Obiettivi

PKScope opera secondo una filosofia **Offline-First**. Tutti i dati statici del franchise (statistiche di base, forme alternative, tassi di cattura, nastrini, set di mosse apprese, incontri, blocchi shiny, nomi di specie multilingua e ball corrispondenti) vengono pre-aggregati in un database SQLite ottimizzato al momento della build e inclusi nell'app.

Questo elimina la latenza di rete a runtime, protegge dai downtime delle API o dai cambiamenti upstream che potrebbero interrompere il servizio e consente la piena funzionalità dell'app senza connessione a internet.

---

## 2. Requisiti e Configurazione

- **Python 3.10+**
- **Git** con supporto sottomodulo
- Installa i pacchetti Python richiesti:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Inizializza e sincronizza i sottomoduli git:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Origini dati e struttura delle directory

La pipeline sintetizza i dati provenienti da più community affidabili e fonti ufficiali:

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
 - File JSON strutturati per dati fondamentali sulle specie, statistiche di base, moduli, tipi, abilità, mosse, nomi multilingue e catene di evoluzione.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - Nomi tedeschi, descrizioni di nastri e marchi, differenze di genere e meccaniche brillanti.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - Elenchi storici completi di nastri, scambi in-game e Pokémon in regalo da generazioni.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - Regali specifici del gioco e scambi in-game da Kanto a Paldea e Z-A.
5. **Foglio di calcolo della comunità (`Legal_Matching_Pokeballs.xlsx`)**:
 - Matrice dei Pokémon catturabili per edizione ed estetica della palla corrispondente.

---

## 4. Esecuzione della pipeline end-to-end (runner all-in-one)

Per eseguire l'intera pipeline in sequenza con un singolo comando, esegui `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Il corridore coordina automaticamente:
1. `update_data.py` (risorse esterne e sincronizzazione del sottomodulo)
2. `build_database.py` (genera `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (sincronizza tutte le 10 lingue ufficiali del franchising per tutte le specie)
4. `update_evolutions_db.py` (arricchisce le catene evolutive)
5. `update_cap_locks_and_trades.py` (inietta blocchi commerciali e moduli speciali)
6. `optimize_databases.py` (crea indici di copertura, esegue `ANALYZE`, `PRAGMA optimize;`, `VACUUM`)

---

## 5. Passaggi di esecuzione manuale

Se è necessario eseguire singoli passaggi della pipeline:

### Passaggio 1: sincronizzare dati esterni non elaborati e sottomoduli
```bash
python update_data.py
```

### Passaggio 2: compilazione del database principale
```bash
python tool/data_pipeline/build_database.py
```

### Passaggio 3: sincronizza i nomi Pokémon multilingue
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Legge dinamicamente le lingue del franchise da `lib/i18n/languages.json`, altera `pokedex.sqlite` con colonne di lingua mancanti (`name_fr`, `name_ja`, ecc.) e popola i nomi localizzati da PokeAPI.*

### Passaggio 4: arricchisci le catene evolutive
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Passaggio 5: Inserimento di serrature e scambi
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Passaggio 6: crea indici di copertura e ottimizza
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Panoramica dello schema del database (`pokedex.sqlite`)

| Tabella | Descrizione | Indici chiave |
|---|---|---|
| `pokemon` | Dati principali sulle specie per oltre 1.025 Pokémon, incluse 10 colonne linguistiche del franchise (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `PRIMARY KEY (id)` |
| `forms` | Forme alternative, regionali, mega, G-Max | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Mappature degli ordini del Pokédex regionale | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | Raggruppamenti speciali (Leggendari, Ultracreature, ecc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Set di apprendimento completi nei gruppi di versioni | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Abilità e abilità nascoste | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encounters` | Incontri nel gioco e tipi di posizione | `idx_encounters_poke (pokemon_id, version_group)` |
| `evolutions` | Catene evolutive ricorsive | `PRIMARY KEY (species_id)` |
| `ribbons` | Nastri di tutte le generazioni | `PRIMARY KEY (id)` |
| `marks` | Segni attraverso tutte le generazioni | `PRIMARY KEY (id)` |
| `shiny_locks` | Ciocche lucide granulari per gioco e forma | `PRIMARY KEY (pokemon_id, form_name, game_version)` |
| `legal_balls` | Matrice Pokéball legale per generazione | `idx_legal_balls_poke (pokemon_id, gen)` |

---

## 7. Verifica e garanzia di qualità

Dopo aver eseguito la pipeline, assicurati che il database generato soddisfi tutte le invarianti del test:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Convenzioni di Percorso e di Codifica

Tutti gli script della pipeline utilizzano la risoluzione dei percorsi relativi tramite `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Non codificare mai percorsi di sistema assoluti.
- Tutti i dati di riferimento statici devono risiedere in `assets/db/pokedex.sqlite`.
