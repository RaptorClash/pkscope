# 🛠️ Herramientas de desarrollo y mantenimiento de PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Este directorio contiene scripts de utilidades y herramientas de automatización para desarrollo, medición de cobertura de pruebas, canales de datos fuera de línea, localización, generación de notas de versión y gestión de versiones.

---

## 📌 Descripción general de la herramienta

| Guión/Herramienta | Idioma | Descripción |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Pitón 3 | Gestión automatizada de versiones y números de compilación para `pubspec.yaml` y versiones de Git. |
| [`test_bump_version.py`](../test_bump_version.py) | Pitón 3 | Conjunto de pruebas unitarias para `bump_version.py` (validación de SemVer, coincidencia de expresiones regulares, indicadores CLI). |
| [`translate_all.py`](../translate_all.py) | Pitón 3 | Canal de traducción automatizado de múltiples motores para cadenas de interfaz de usuario, clases de jerga y documentación en `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Pitón 3 | Genera notas de la versión de GitHub en los 13 idiomas formateadas en menús desplegables `<details>` plegables y limpios. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Ejecuta pruebas con la cobertura de código habilitada y genera un informe LCOV. |
| [`data_pipeline/`](../data_pipeline/locales/README.es.md) | Pitón 3 | Scrapers, importaciones de JSON y proceso de compilación de SQLite para `pokedex.sqlite`. |

---

## 🌐 Canal de traducción automatizado (`translate_all.py`)

El script `translate_all.py` sincroniza y traduce todas las cadenas de la aplicación (`lib/i18n/strings_*.i18n.json`), genera el registro del lenguaje Dart (`lib/i18n/language_registry.g.dart`), compila clases de Slang y traduce documentación de rebajas en subdirectorios estructurados `locales/`.

### Características clave:
* **Cascada multimotor gratuita**: recurre automáticamente a Bing $\rightarrow$ Google $\rightarrow$ MyMemory sin necesidad de claves API pagas.
* **Compatibilidad con DeepL opcional**: cuando se configura la variable de entorno `DEEPL_API_KEY`, DeepL se utiliza como motor principal.
* **Sintaxis y marcador de posición Protección**: enmascara de forma segura los parámetros de slang (`{name}`, `{count}`), los bloques plurales de ICU (`{count, plural, ...}`) y las nuevas líneas (`\n`) para que las API de traducción no dañen la interpolación del tiempo de ejecución. 
* **Caché MD5 con antienvenenamiento**: persiste las traducciones en `tool/.translation_cache.json`. Los textos de origen fallidos/sin cambios nunca se almacenan en caché como traducciones de destino válidas.
* **Solicitud por lotes**: agrupa cadenas en fragmentos (predeterminado: 30) separados por delimitadores para minimizar las solicitudes HTTP y evitar límites de velocidad (HTTP 429).
* **Idioma de origen flexible y detección automática (`--source-lang`)**: admite traducción del inglés o alemán, y automáticamente detecta (`auto`) si el inglés o el alemán se modificaron más recientemente.
* **Reescritura de enlaces y navegación de Markdown**: ajusta automáticamente los enlaces relativos entre los subdirectorios `locales/` y las carpetas principales, y crea los principales conmutadores de navegación de idiomas.

### Comandos CLI comunes:
```bash
# Run full pipeline (UI strings + documentation + Slang compilation)
python tool/translate_all.py

# Dry run preview without making API calls or modifying files
python tool/translate_all.py --dry-run

# Only translate Flutter UI strings
python tool/translate_all.py --app-only

# Only translate documentation (with automatic source language detection)
python tool/translate_all.py --docs-only

# Translate documentation explicitly using English as source
python tool/translate_all.py --docs-only --source-lang en

# Translate only a specific language (e.g. French)
python tool/translate_all.py --lang fr

# Run with 4 concurrent worker threads
python tool/translate_all.py --workers 4
```

### Pruebas unitarias de canalización:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Generador de notas de versión en varios idiomas (`translate_release_notes.py`)

El script `translate_release_notes.py` traduce los borradores de las notas de la versión a los 13 idiomas admitidos y los estructura en menús desplegables compactos y plegables de GitHub `<details><summary>`:
- Título en la parte superior (`# PKScope v...`)
- Lista limpia de los 13 idiomas visibles a la vez con íconos de bandera
- 100% compatible con el actualizador en la aplicación de PKScope (`UpdateHelper.filterReleaseNotes`)

### Uso:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Pruebas:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Liberar herramienta de impacto (`bump_version.py`)

El script `bump_version.py` lee y actualiza la versión de la aplicación en `pubspec.yaml` adhiriéndose a [Semantic Versioning (SemVer)](https://semver.org/), mientras incrementa automáticamente el número de compilación interna de Flutter (`+<build>`).

### 1. Ejecución en seco/Vista previa (`--dry-run`)
Inspecciona la versión actual y muestra los cambios planificados sin modificar ningún archivo:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Actualizar Versión (Incremento Automático del Número de Compilación)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Especifique el número de compilación personalizado (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Crear automáticamente una confirmación y etiqueta de Git (`--commit` y `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Ejecutar Pruebas Unitarias para la Herramienta de Actualización
```bash
python tool/test_bump_version.py
```

---

## 📊 Cobertura de Código (`run_coverage.ps1`)

En Windows/PowerShell, la cobertura de pruebas se puede medir con:
```powershell
.\tool\run_coverage.ps1
```
Esto genera `coverage/lcov.info` para un análisis posterior.
