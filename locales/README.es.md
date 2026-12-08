# 🟣 PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (anteriormente *PokéVault*) es un rastreador Pokédex, Living Dex y Shiny Hunt sin conexión creado con Flutter y Dart para Android, Windows, Linux y Web, junto con una CLI nativa y una interfaz de usuario de Terminal.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Características

* **Gestión de Pokédex y Living Dex:** Organización Multi-Dex dentro de carpetas anidadas para juegos individuales, regiones, generaciones o desafíos personalizados.
* **Seguimiento de formas y tipos históricos:** Compatibilidad con variantes regionales, megaevoluciones, Gigantamax, diferencias de género y formas especiales (Unown, Vivillon, Alcremie, etc.), incluidos tipos históricos con precisión de generación en Dexes regionales más antiguos.
* **PC Vistas de cuadro y lista:** Cuadrícula interactiva de PC Box de 30 ranuras y vista de lista con capacidad de búsqueda con edición de cuadro personalizado de arrastrar y soltar y selección de lotes.
* **Shiny Hunts y guías de métodos:** Panel de control de búsqueda múltiple con contadores de encuentros, cálculo de probabilidades en tiempo real, registro de fases, temporizadores compatibles con AFK, métodos filtrados de generación/edición y guías de búsqueda paso a paso.
* **Calculadoras y Tarjetas compartidas:** Calculadora de tasa de captura entre generaciones (incluidas *Legends: Arceus* y *Legends: Z-A*), cadenas de reproducción Shiny de varios pasos con rutas Ditto/Baby, recomendaciones legales de Poké Ball y tarjetas compartidas de finalización Dex de alta resolución.
* **Seguimiento de juego en vivo (OCR y emulador Lua):** Detección automática de encuentros y capturas mediante OCR de ventana de escritorio, el escáner OCR de cámara móvil (pantalla completa, pantalla dividida y PiP) y scripts Lua del emulador.
* **CLI, interfaz de usuario de terminal y API local en vivo:** Automatización completa del terminal a través de `pkscope` (`--json`, REPL `shell`, exportación de libros de trabajo XLSX) y `pkscope-tui` (4 estilos visuales, compatibilidad con mouse, sprites de píxeles opcionales y 13 idiomas), conectados en vivo a través de una API REST/WebSocket autenticada o directamente a SQLite WAL sin conexión.
* **Almacenamiento sin conexión y sincronización en la nube:** Almacenamiento local en `pokedex.sqlite` y `user_data.sqlite` con actualizaciones incrementales de la base de datos OTA, copia de seguridad y recuperación completa de SQLite/JSON/Dex selectiva y sincronización opcional de Google Drive mediante la combinación de parches a nivel de campo.
* **13 UI Idiomas y temas personalizados:** Localización completa en 13 idiomas de la interfaz de usuario, un selector de idioma de especies de Pokémon independiente en 9 idiomas oficiales de la franquicia y temas de colores claros y oscuros personalizables.

## 📸 Capturas de pantalla

<!-- PKSCOPE:SCREENSHOTS:START -->

| Inicio y Carpetas | Vista de Cajas PC (30 ranuras) |
| :---: | :---: |
| ![Inicio y Carpetas](../docs/screenshots/es/home.webp) | ![Vista de Cajas PC (30 ranuras)](../docs/screenshots/es/dex_box.webp) |

| Detalles y Poké Balls ideales | Rastreador de Cazas Shiny |
| :---: | :---: |
| ![Detalles y Poké Balls ideales](../docs/screenshots/es/pokemon_detail.webp) | ![Rastreador de Cazas Shiny](../docs/screenshots/es/shiny_hunts_overview.webp) |

| Rastreador OCR de Escritorio (Windows / Linux) | Escáner OCR de Cámara Móvil (Android) |
| :---: | :---: |
| ![Rastreador OCR de Escritorio (Windows / Linux)](../docs/screenshots/es/ocr_desktop.webp) | ![Escáner OCR de Cámara Móvil (Android)](../docs/screenshots/es/ocr_scanner.webp) |

<details>
<summary>Más vistas (Edición de Caja, Gestión de Cajas, Lista, Crear Dex, Nueva Caza, Multicaza, Terminal UI, Ajustes)</summary>

| Edición y Selección por lote | Gestión de Cajas y Cuadrícula |
| :---: | :---: |
| ![Edición y Selección por lote](../docs/screenshots/es/dex_edit.webp) | ![Gestión de Cajas y Cuadrícula](../docs/screenshots/es/box_manage.webp) |

| Vista de Lista | Creación de Dex y Filtros |
| :---: | :---: |
| ![Vista de Lista](../docs/screenshots/es/dex_list.webp) | ![Creación de Dex y Filtros](../docs/screenshots/es/dex_creation.webp) |

| Nueva Caza Shiny | Panel Multicaza |
| :---: | :---: |
| ![Nueva Caza Shiny](../docs/screenshots/es/shiny_hunt_create.webp) | ![Panel Multicaza](../docs/screenshots/es/shiny_hunts_active.webp) |

| Interfaz Terminal (pkscope-tui) | Ajustes y Sincronización |
| :---: | :---: |
| ![Interfaz Terminal (pkscope-tui)](../docs/screenshots/es/tui.webp) | ![Ajustes y Sincronización](../docs/screenshots/es/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Las capturas de pantalla se pueden regenerar en los 13 idiomas usando `python tool/generate_screenshots.py`.

## 🚀 Empezando

### Requisitos previos
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canal estable)
* Dart SDK (incluido con Flutter)
* Python 3.10+ (para generación de bases de datos, traducción y scripts de captura de pantalla)

### Configuración
1. Clon del repositorio:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instalación de dependencia:
 ```bash
   flutter pub get
   ```
3. *(Opcional)* Reconstrucción de la base de datos de referencia `assets/db/pokedex.sqlite` incluida (`--skip-download` reutiliza los volcados web locales existentes):
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Inicio de la aplicación:
 ```bash
   flutter run
   ```

## 🛠️ Construyendo la aplicación

**Android (APK: producción y desarrollo en paralelo):**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows/Linux/Web:**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Imagen de aplicación de Linux:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**Binarios CLI y TUI:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Arquitectura y documentación
* [Guía de arquitectura (`ARCHITECTURE.md`)](ARCHITECTURE.es.md): administración de estado (proveedor), persistencia y migraciones de SQLite, sincronización de combinación de parches de Google Drive y puertas de calidad.
* [CLI, TUI y guía local de Live-API (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): modelo de seguridad, comandos CLI (`pkscope`), navegación y estilos TUI (`pkscope-tui`) y puntos finales REST/WebSocket.
* [Guía de seguimiento del emulador Lua (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Conexión de scripts mGBA/BizHawk/DeSmuME a PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.es.md): flujo de 3 ramas (`main`, `release/*`, `feature/*`), comprobaciones de CI y artefactos de lanzamiento multiplataforma.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.es.md): análisis de PokéAPI sin conexión, raspadores, índices y SQLite validation.
* [Herramientas de desarrollo y lanzamiento (`tool/README.md`)](../tool/locales/README.es.md): mejora de versión (`bump_version.py`), sincronización de traducción (`translate_all.py`) y automatización de captura de pantalla (`generate_screenshots.py`).

## 🤝 Contribuyendo
Se agradecen ubicaciones de encuentros faltantes, correcciones de tipos históricos y correcciones de Matching Ball a través de Issues o Pull Requests. Las contribuciones de código siguen el flujo de trabajo en [`AGENTS.md`](../AGENTS.md) con las verificaciones `flutter test` y `flutter analyze` aprobadas.

## 🙏 Créditos y fuentes de datos
* [PokéAPI](https://pokeapi.co/): datos base de Pokémon, nombres de especies, formas y recursos artísticos.
* [Recursos comunitarios de Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): orden regional de Living Dex referencias.
* [Guía de bolas a juego](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): recomendaciones seleccionadas de bolas a juego.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Tasa de captura y fórmulas mecánicas de reproducción.

## 📄 Licencia
Licenciado bajo la [Licencia Pública General de GNU v3.0 (GPL-3.0)](../LICENSE).

**Aviso legal:** Pokémon y todos los nombres relacionados son marcas registradas de Nintendo, Creatures Inc. y GAME FREAK inc. PKScope es un proyecto independiente de fans sin fines comerciales y no está afiliado ni respaldado por Nintendo.
