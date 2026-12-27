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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data (GPL-3.0)
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── cache/web/                      # Gitignored download cache (HTML dumps & Legal_Matching_Pokeballs.xlsx)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
   - File JSON strutturati per dati fondamentali sulle specie, statistiche base, forme, tipi, abilità, mosse, nomi multilingue e catene evolutive.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Fonte principale per nomi, descrizioni e titoli di nastri e marchi in più lingue.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Dati di riserva in tedesco per posizioni dei nastri, marchi, scambi in gioco, differenze di genere e riferimenti ai Pokémon shinylock.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - Scambi in gioco, Pokémon regalo e differenze di genere attraverso le generazioni.
5. **Foglio di calcolo della community (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Matrice dei Pokémon catturabili per edizione e abbinamento estetico delle Poké Ball.

> I dump HTML scaricati e `Legal_Matching_Pokeballs.xlsx` **non** vengono salvati in Git; `update_data.py` li recupera su richiesta nella directory `tool/data_pipeline/cache/web/` ignorata da Git (memorizzata nella cache internamente in CI tramite `actions/cache`). Vedi [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) per i confini delle licenze.

---

## 4. Esecuzione della pipeline end-to-end (runner all-in-one)

Per eseguire l'intera pipeline in sequenza con un solo comando, esegui `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Il runner coordina automaticamente:
1. `update_data.py` (asset esterni e sincronizzazione dei sottoprogetti)
2. `build_database.py` (genera `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (sincronizza tutte le 10 lingue ufficiali del franchise per tutte le specie)
4. `update_evolutions_db.py` (arricchisce le catene evolutive)
5. `update_cap_locks_and_trades.py` (inietta blocchi di scambio e forme speciali)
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

### Passo 3: Sincronizzare i nomi dei Pokémon in più lingue
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Legge dinamicamente le lingue del franchise da `lib/i18n/languages.json`, modifica `pokedex.sqlite` con le colonne linguistiche mancanti (`name_fr`, `name_ja`, ecc.), e popola i nomi localizzati da PokeAPI.*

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
- Non codificate mai percorsi di sistema assoluti.
- Tutti i dati di riferimento statici devono risiedere in `assets/db/pokedex.sqlite`.

---

## 9. Pacchetto Modello di Rilevamento Moduli ML Locale Opzionale (`#88`)

`generate_form_ml_model.py` costruisce il pacchetto modello ONNX opzionale scaricabile (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` in formato `PKML` v1 con embedding multi-prototipo normali e lucidi su sprite 2D, render 3D HOME e artwork ufficiale, oltre a `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Test di importazione locale:** Importa `dist_ml/pkscope_form_ml_pack.zip` direttamente nell'interfaccia delle impostazioni dello Scanner tramite *Pacchetto Locale (.zip)*.
- **Pubblicazione OTA (`data-latest`):** Carica `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` e `form_embeddings.bin` sul Release GitHub `data-latest` esistente (questi nomi file non confliggono con `pokedex-*.sqlite.gz` o `manifest.json`).
- **Test unitari (torch non richiesto):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
