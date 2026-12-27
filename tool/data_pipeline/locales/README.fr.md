# Pipeline de génération de base de données PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | **[🇫🇷 Français](README.fr.md)** | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Ce répertoire contient le pipeline de données hors ligne complet pour générer et optimiser la base de données de référence SQLite `assets/db/pokedex.sqlite` pour PKScope.

---

## 1. Vue d'ensemble et objectifs

PKScope fonctionne selon une philosophie **Offline-First**. Toutes les données statiques de la franchise (statistiques de base, formes alternatives, taux de capture, rubans, ensembles d'apprentissage de mouvements, rencontres, verrous shiny, noms d'espèces multilingues et balls correspondantes) sont pré-agrégées dans une base de données SQLite optimisée lors de la compilation et fournies avec l'application.

Cela élimine la latence réseau à l'exécution, protège contre les interruptions d'API ou les modifications majeures en amont, et permet le fonctionnement complet de l'application sans connexion Internet.

---

## 2. Exigences et configuration

- **Python 3.10+**
- **Git** avec prise en charge des sous-modules
- Installez les packages Python requis :
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Initialisez et synchronisez les sous-modules git :
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Sources de données et structure des répertoires

Le pipeline synthétise les données provenant de plusieurs communautés de confiance et sources officielles :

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
   - Fichiers JSON structurés pour les données principales des espèces, les statistiques de base, les formes, les types, les capacités, les mouvements, les noms multilingues et les chaînes d'évolution.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Source principale pour les noms, descriptions et titres multilingues des Rubans et Marques.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Données de secours en allemand pour les emplacements de rubans, les marques, les échanges en jeu, les différences de genre et les références au shiny-lock.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - Échanges en jeu, Pokémon cadeaux et différences de genre à travers les générations.
5. **Feuille de calcul communautaire (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Matrice des Pokémon capturables par édition et esthétique des balles correspondantes.

> Les dumps HTML téléchargés et `Legal_Matching_Pokeballs.xlsx` ne sont **pas** committés sur Git ; `update_data.py` les récupère à la demande dans le répertoire `tool/data_pipeline/cache/web/` ignoré par git (mis en cache en interne dans CI via `actions/cache`). Voir [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) pour les limites de licence.

---

## 4. Exécution de pipeline de bout en bout (exécuteur tout-en-un)

Pour exécuter l'ensemble du pipeline en séquence avec une seule commande, exécutez `run_pipeline.py` :

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Le coureur coordonne automatiquement :
1. `update_data.py` (actifs externes et synchronisation des sous-modules)
2. `build_database.py` (génère `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (synchronise les 10 langues officielles des franchises pour toutes les espèces)
4. `update_evolutions_db.py` (enrichit les chaînes d'évolution)
5. `update_cap_locks_and_trades.py` (injecte les verrous de commerce et de formes spéciales)
6. `optimize_databases.py` (crée des index de couverture, exécute `ANALYZE`, `PRAGMA optimize;`, `VACUUM`)

---

## 5. Étapes d'exécution manuelle

Si vous devez exécuter des étapes de pipeline individuelles :

### Étape 1 : Synchroniser les données externes brutes et les sous-modules
```bash
python update_data.py
```

### Étape 2 : Compiler la base de données principale
```bash
python tool/data_pipeline/build_database.py
```

### Étape 3 : Synchroniser les noms de Pokémon en plusieurs langues
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Lit dynamiquement les langues de la franchise depuis `lib/i18n/languages.json`, modifie `pokedex.sqlite` avec les colonnes de langues manquantes (`name_fr`, `name_ja`, etc.), et remplit les noms localisés depuis PokeAPI.*

### Étape 4 : Enrichir les chaînes d'évolution
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Étape 5 : Injecter des verrous et des échanges
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Étape 6 : Créer des index de couverture et optimiser
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Vue d'ensemble du schéma de base de données (`pokedex.sqlite`)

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

## 7. Vérification et assurance qualité

Après avoir exécuté le pipeline, assurez-vous que la base de données générée satisfait tous les invariants de test :

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Chemin et conventions de codage

Tous les scripts de pipeline utilisent la résolution de chemin relatif via `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
 - Ne jamais coder en dur des chemins système absolus.
 - Toutes les données de référence statiques doivent résider dans `assets/db/pokedex.sqlite`.

---

## 9. Pack de Modèle Local ML de Détection de Formes Optionnel (`#88`)

`generate_form_ml_model.py` construit le pack de modèles téléchargeable optionnel ONNX (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` au format `PKML` v1 avec des embeddings multi-prototypes normaux & brillants à travers des sprites 2D, des rendus 3D HOME, et des artworks officiels, plus `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Test d'importation locale :** Importez `dist_ml/pkscope_form_ml_pack.zip` directement dans l'interface des paramètres du Scanner via *Pack Local (.zip)*.
- **Publication OTA (`data-latest`) :** Téléchargez `ml_form_manifest.json`, `form_mobilenetv3_small.onnx`, et `form_embeddings.bin` vers le Release GitHub existant en cours (`data-latest`) (ces noms de fichiers ne créent pas de conflits avec `pokedex-*.sqlite.gz` ou `manifest.json`).
- **Tests unitaires (torch non requis) :**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
