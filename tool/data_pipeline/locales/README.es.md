# Canal de Generación de Base de Datos PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Este directorio contiene la canalización de datos completa y fuera de línea para generar y optimizar la base de datos de referencia SQLite `assets/db/pokedex.sqlite` para PKScope.

---

## 1. Resumen y Objetivos

PKScope opera bajo una filosofía **Primero sin Conexión**. Todos los datos estáticos de la franquicia (estadísticas base, formas alternativas, tasas de captura, cintas, conjuntos de movimientos, encuentros, bloqueos de variocolor, nombres de especies multilingües y Pokéballs correspondientes) se agregan previamente en una base de datos SQLite optimizada durante la construcción y se incluyen con la aplicación.

Esto elimina la latencia de red en tiempo de ejecución, protege contra tiempos de inactividad de la API o cambios conflictivos en upstream, y permite la funcionalidad completa de la aplicación sin conexión a internet.

---

## 2. Requisitos y Configuración

- **Python 3.10+**
- **Git** con soporte de submódulo
- Instalar los paquetes de Python requeridos:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Inicializar y sincronizar submódulos de git:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Fuentes de datos y estructura de directorios

El canal sintetiza datos de múltiples fuentes oficiales y comunitarias confiables:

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
 - Archivos JSON estructurados para datos centrales de especies, estadísticas base, formas, tipos, habilidades, movimientos, nombres multilingües y cadenas de evolución.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - Nombres alemanes, descripciones de cintas y marcas, diferencias de género y mecánicas brillantes.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - Listas completas de cintas históricas, intercambios en el juego y Pokémon de regalo a través de generaciones.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - Regalos específicos del juego e intercambios dentro del juego desde Kanto hasta Paldea y Z-A.
5. **Hoja de cálculo comunitaria (`Legal_Matching_Pokeballs.xlsx`)**:
 - Matriz de Pokémon capturables por edición y estética de bolas coincidentes.

---

## 4. Ejecución de canalización de un extremo a otro (corredor todo en uno)

Para ejecutar toda la canalización en secuencia con un solo comando, ejecute `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

El corredor coordina automáticamente:
1. `update_data.py` (activos externos y sincronización de submódulos)
2. `build_database.py` (genera `assets/db/pokedex.sqlite`)
3. `update_pokemon_languages.py` (sincroniza los 10 idiomas oficiales de la franquicia para todas las especies)
4. `update_evolutions_db.py` (enriquece las cadenas de evolución)
5. `update_cap_locks_and_trades.py` (inyecta bloqueos comerciales y de formularios especiales)
6. `optimize_databases.py` (crea índices de cobertura, ejecuta `ANALYZE`, `PRAGMA optimizar;`, `VACUUM`)

---

## 5. Pasos de ejecución manual

Si necesita ejecutar pasos de canalización individuales:

### Paso 1: Sincronizar datos externos sin procesar y submódulos
```bash
python update_data.py
```

### Paso 2: compilar la base de datos principal
```bash
python tool/data_pipeline/build_database.py
```

### Paso 3: Sincronizar nombres de Pokémon en varios idiomas
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Lee dinámicamente los idiomas de la franquicia desde `lib/i18n/languages.json`, modifica `pokedex.sqlite` con columnas de idioma faltantes (`name_fr`, `name_ja`, etc.) y completa nombres localizados desde PokeAPI.*

### Paso 4: Enriquecer las cadenas de evolución
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Paso 5: Inyectar cerraduras y cambios
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Paso 6: Crear índices de cobertura y optimizar
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Descripción general del esquema de base de datos (`pokedex.sqlite`)

| Mesa | Descripción | Índices clave |
|---|---|---|
| `pokémon` | Datos básicos de especies para más de 1025 Pokémon, incluidas 10 columnas de idiomas de franquicia (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `CLAVE PRIMARIA (id)` |
| `formularios` | Formas alternativas, regionales, mega y G-Max | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Asignaciones de pedidos de la Pokédex regional | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `índices_especiales` | Agrupaciones especiales (Legendarios, Ultrabestias, etc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `movimientos_pokemon` | Conjuntos de aprendizaje completos en todos los grupos de versiones | `idx_pokemon_moves_poke (pokemon_id, grupo_versión)` |
| `habilidades_pokemon` | Habilidades y habilidades ocultas | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encuentros` | Encuentros en el juego y tipos de ubicaciones | `idx_encuentros_poke (pokemon_id, grupo_versión)` |
| `evoluciones` | Cadenas de evolución recursivas | `CLAVE PRIMARIA (id_especie)` |
| `cintas` | Cintas para todas las generaciones | `CLAVE PRIMARIA (id)` |
| `marcas` | Marcas de todas las generaciones | `CLAVE PRIMARIA (id)` |
| `bloques_brillantes` | Mechones granulares brillantes por juego y forma | `CLAVE PRIMARIA (pokemon_id, nombre_formulario, versión_juego)` |
| `bolas_legales` | Matriz legal de Pokéball por generación | `idx_legal_balls_poke (pokemon_id, gen)` |

---

## 7. Verificación y garantía de calidad

Después de ejecutar la canalización, asegúrese de que la base de datos generada satisfaga todos los invariantes de prueba:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Convenciones de Ruta y Codificación

Todos los scripts de la tubería utilizan la resolución de rutas relativas a través de `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Nunca codificar rutas absolutas del sistema.
- Todos los datos de referencia estáticos deben residir en `assets/db/pokedex.sqlite`.
