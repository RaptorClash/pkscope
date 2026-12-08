# Pipeline de génération de base de données PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | **[🇫🇷 Français](README.fr.md)** | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Ce répertoire contient la pipeline de données hors ligne complète pour générer et optimiser la base de données SQLite de référence `assets/db/pokedex.sqlite` pour PKScope.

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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)** :
 - Fichiers JSON structurés pour les données de base des espèces, les statistiques de base, les formulaires, les types, les capacités, les mouvements, les noms multilingues et les chaînes d'évolution.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)** :
 - Noms allemands, descriptions de rubans et de marques, différences entre les sexes et mécaniques brillantes.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - Listes de rubans historiques complètes, échanges en jeu et cadeaux Pokémon à travers les générations.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)** :
 - Cadeaux spécifiques au jeu et échanges en jeu de Kanto via Paldea et Z-A.
5. **Feuille de calcul communautaire (`Legal_Matching_Pokeballs.xlsx`)** :
 - Matrice Pokémon attrapable par édition et esthétique de balle correspondante.

---

## 4. Exécution de pipeline de bout en bout (exécuteur tout-en-un)

Pour exécuter l'intégralité du pipeline en séquence avec une seule commande, exécutez « run_pipeline.py » :

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Le coureur coordonne automatiquement :
1. `update_data.py` (actifs externes et synchronisation des sous-modules)
2. `build_database.py` (génère `assets/db/pokedex.sqlite`)
3. `update_pokemon_linguals.py` (synchronise les 10 langues officielles de la franchise pour toutes les espèces)
4. `update_evolutions_db.py` (enrichit les chaînes d'évolution)
5. `update_cap_locks_and_trades.py` (injecte des verrous commerciaux et des formulaires spéciaux)
6. `optimize_databases.py` (crée des index de couverture, exécute `ANALYZE`, `PRAGMA optimise;`, `VACUUM`)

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

### Étape 3 : Synchroniser les noms de Pokémon multilingues
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Lit dynamiquement les langues de franchise à partir de `lib/i18n/linguals.json`, modifie `pokedex.sqlite` avec les colonnes de langue manquantes (`name_fr`, `name_ja`, etc.) et remplit les noms localisés à partir de PokeAPI.*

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

## 6. Présentation du schéma de base de données (`pokedex.sqlite`)

| Tableau | Descriptif | Index clés |
|---|---|---|
| `Pokémon` | Données d'espèces de base pour plus de 1 025 Pokémon, y compris 10 colonnes de langue de franchise (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `CLÉ PRIMAIRE (id)` |
| `formulaires` | Formulaires alternatifs, régionaux, méga, G-Max | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Cartographies régionales de commande des Pokédex | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dex` | Groupes spéciaux (Légendaire, Ultra Beasts, etc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Ensembles d'apprentissage complets dans tous les groupes de versions | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Capacités et capacités cachées | `idx_pokemon_abilities_poke (pokemon_id)` |
| `rencontres` | Rencontres en jeu et types de lieux | `idx_encounters_poke (pokemon_id, version_group)` |
| `évolutions` | Chaînes d'évolution récursives | `CLÉ PRIMAIRE (species_id)` |
| `rubans` | Des rubans à travers toutes les générations | `CLÉ PRIMAIRE (id)` |
| `marques` | Des marques à travers toutes les générations | `CLÉ PRIMAIRE (id)` |
| `shiny_locks` | Mèches brillantes granulaires par jeu et forme | `CLÉ PRIMAIRE (pokemon_id, form_name, game_version)` |
| `legal_balls` | Matrice Pokéball légale par génération | `idx_legal_balls_poke (pokemon_id, génération)` |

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

Tous les scripts de pipeline utilisent la résolution de chemin relative via `pathlib.Path` :
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Ne jamais coder en dur des chemins système absolus.
- Toutes les données de référence statiques doivent résider dans `assets/db/pokedex.sqlite`.
