# Canal de generación de base de datos PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Este directorio contiene la canalización completa de datos fuera de línea para generar y optimizar la base de datos de referencia SQLite `assets/db/pokedex.sqlite` para PKScope.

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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data (GPL-3.0)
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── cache/web/                      # Gitignored download cache (HTML dumps & Legal_Matching_Pokeballs.xlsx)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
   - Archivos JSON estructurados para datos principales de especies, estadísticas base, formas, tipos, habilidades, movimientos, nombres multilingües y cadenas de evolución.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - Fuente principal para nombres, descripciones y títulos de cintas y marcas en múltiples idiomas.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - Datos de respaldo en alemán para ubicaciones de cintas, marcas, intercambios en el juego, diferencias de género y referencias a shiny-lock.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - Intercambios en el juego, Pokémon de regalo y diferencias de género a través de las generaciones.
5. **Hoja de cálculo de la comunidad (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - Matriz de Pokémon capturables por edición y estética de las Poké Balls correspondientes.

> Los volúmenes de HTML descargados y `Legal_Matching_Pokeballs.xlsx` **no** se comprometen en Git; `update_data.py` los obtiene bajo demanda en el directorio `tool/data_pipeline/cache/web/` ignorado por Git (almacenado en caché internamente en CI a través de `actions/cache`). Consulta [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md) para los límites de la licencia.

---

## 4. Ejecución de canalización de un extremo a otro (corredor todo en uno)

Para ejecutar todo el flujo de trabajo en secuencia con un solo comando, ejecute `run_pipeline.py`:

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
5. `update_cap_locks_and_trades.py` (inyecta bloqueos de comercio y formas especiales)
6. `optimize_databases.py` (crea índices de cobertura, ejecuta `ANALYZE`, `PRAGMA optimize;`, `VACUUM`)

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

### Paso 3: Sincronizar los nombres de Pokémon en varios idiomas
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Lee dinámicamente los idiomas de la franquicia desde `lib/i18n/languages.json`, altera `pokedex.sqlite` con columnas de idiomas faltantes (`name_fr`, `name_ja`, etc.), y llena los nombres localizados desde PokeAPI.*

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

## 6. Resumen del esquema de la base de datos (`pokedex.sqlite`)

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
- Nunca codifique rutas absolutas del sistema.
- Todos los datos de referencia estáticos deben residir en `assets/db/pokedex.sqlite`.

---

## 9. Paquete opcional de detección de formularios ML local (`#88`)

`generate_form_ml_model.py` construye el paquete de modelo ONNX descargable opcional (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` en formato `PKML` v1 con incrustaciones multi-prototipo normales y brillantes a través de sprites 2D, renders HOME 3D y arte oficial, además de `ml_form_manifest.json`):

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **Prueba de importación local:** Importa `dist_ml/pkscope_form_ml_pack.zip` directamente en la interfaz de configuración del Escáner a través de *Local Pack (.zip)*.
- **Publicación OTA (`data-latest`):** Sube `ml_form_manifest.json`, `form_mobilenetv3_small.onnx` y `form_embeddings.bin` al Release de GitHub existente en curso `data-latest` (estos nombres de archivo no colisionan con `pokedex-*.sqlite.gz` ni `manifest.json`).
- **Pruebas unitarias (no se requiere torch):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
