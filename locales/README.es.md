> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="../assets/app_icon.png" width="96" alt="Logo de PKScope" />

# PKScope

**Pokédex, Living Dex y rastreador de caza de Shiny con prioridad offline** *(anteriormente PokéVault)*<br />
Construido con Flutter y Dart para **Android, Windows, Linux y Web** — además de un **CLI** nativo y **UI de Terminal**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Probar la Aplicación Web en Vivo</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Descargar Última Versión</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Discusiones de la Comunidad</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](../LICENSE)

<br />

<img src="../docs/demo_showcase.gif" width="800" alt="Demostración de Funciones de PKScope" />

</div>

## ⚡ ¿Por qué PKScope?

| Capacidad | PKScope | Rastreo Típico en la Web |
| :--- | :---: | :---: |
| **100% Offline-First (SQLite)** | ✅ Funciona en cualquier lugar sin internet | ❌ Requiere navegador/servidor |
| **Sin anuncios, muros de pago o cuentas obligatorias** | ✅ Código abierto (GPL-3.0) | ⚠️ A menudo con anuncios o con acceso restringido |
| **OCR en vivo y seguimiento con Lua en emulador** | ✅ Escritorio, cámara móvil y scripts Lua | ❌ Solo clic manual |
| **Caja de PC de 30 ranuras y tipos históricos** | ✅ Precisión regional/forma/generación | ⚠️ Listas de verificación básicas |
| **Caza brillante, probabilidades y bolas coincidentes** | ✅ Contadores incorporados, fases y guías | ⚠️ Se necesitan herramientas separadas |
| **CLI nativo y UI de terminal** | ✅ `pkscope` CLI y `pkscope-tui` | ❌ No disponible |
| **13 interfaces + 9 idiomas de especies** | ✅ Selección de idioma independiente | ⚠️ Usualmente solo en inglés |
| **Sincronización en la nube opcional** | ✅ Fusión directa de parches en Google Drive | ⚠️ Servidores bloqueados por el proveedor |

## 📥 Descargar e instalar (Para usuarios)

Obtén los últimos binarios precompilados desde **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — no se requiere compilación:

| Plataforma | Descargar | Notas |
| :--- | :--- | :--- |
| **🌐 Aplicación Web** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Acceso instantáneo en tu navegador, no se necesita instalación |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Descarga e instala el APK directamente en Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Extrae y ejecuta `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Haz ejecutable AppImage (`chmod +x`) y lanza |
| **⌨️ CLI y TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Paquetes independientes para Windows `.zip` y Linux `.tar.gz` |

## ✨ Características

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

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

> Las capturas de pantalla se pueden regenerar en los 13 idiomas utilizando `python tool/generate_screenshots.py`.

## 🚀 Comenzando (Para Desarrolladores)

### Requisitos previos
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canal estable)
* Dart SDK (incluido con Flutter)
* Python 3.10+ (para generación de bases de datos, traducción y scripts de captura de pantalla)

### Configuración
1. Clonación del repositorio:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instalación de dependencias:
   ```bash
   flutter pub get
   ```
3. *(Opcional)* Reconstrucción de la base de datos de referencia `assets/db/pokedex.sqlite` incluida (`--skip-download` reutiliza volcados web locales existentes):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Lanzamiento de la aplicación:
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

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.es.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.es.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.es.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.es.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Contribuyendo
Se agradecen ubicaciones de encuentros faltantes, correcciones de tipos históricos, correcciones de Ball Matching y mejoras en la traducción a través de Issues, Pull Requests o [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — ¡no se requiere codificación para informes de datos o traducción!

* Lea la [Guía de Contribución (`CONTRIBUTING.md`)](../CONTRIBUTING.md) para comenzar.
* Las contribuciones de código siguen [`AGENTS.md`](../AGENTS.md) con chequeos `flutter test` y `flutter analyze` aprobados.
* La participación de la comunidad se rige por nuestro [Código de Conducta (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Por favor, reporte problemas de seguridad de forma privada como se describe en [`SECURITY.md`](../SECURITY.md).

## 🙏 Créditos y fuentes de datos
* [PokéAPI](https://pokeapi.co/): datos base de Pokémon, nombres de especies, formas y recursos artísticos.
* [Recursos comunitarios de Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): orden regional de Living Dex referencias.
* [Guía de bolas a juego](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): recomendaciones seleccionadas de bolas a juego.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Tasa de captura y fórmulas mecánicas de reproducción.

## 📄 Licencia
Licenciado bajo la [Licencia Pública General de GNU v3.0 (GPL-3.0)](../LICENSE).

**Aviso legal:** Pokémon y todos los nombres relacionados son marcas registradas de Nintendo, Creatures Inc. y GAME FREAK inc. PKScope es un proyecto independiente de fans sin fines comerciales y no está afiliado ni respaldado por Nintendo.
