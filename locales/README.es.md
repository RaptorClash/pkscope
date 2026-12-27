> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="Logo de PKScope" />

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
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="Demostración de Funciones de PKScope" />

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

| Carpeta Principal y Carpetas Anidadas | Vista de Caja de PC (30 Ranuras) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| Detalles de Pokémon y Bolas Correspondientes | Rastreador de Caza Shiny |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| Rastreador OCR de Escritorio (Windows / Linux) | Escáner OCR de Cámara Móvil (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<detalles>
<summary>Más vistas (Edición de cuadros, Administración de cuadros, Vista de lista, Creación de Dex, Nueva búsqueda brillante, Búsqueda múltiple, Interfaz de usuario de terminal, Configuración)</summary>

| Edición de Caja y Selección por Lote | Gestión de Cajas y Tamaño de Cuadrícula |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| Vista de lista | Creación de Dex y Filtros |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| Iniciar Nueva Caza Brillante | Panel de Caza Múltiple |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| Interfaz de Terminal (pkscope-tui) | Configuración y Sincronización |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</detalles>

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

## 🙏 Credits & Data Sources
* [PokéAPI](https://pokeapi.co/) (`BSD-3-Clause`): Base Pokémon data, species names, forms, and artwork assets.
* [Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`GPL-3.0`): Primary multi-language database for Ribbons & Marks.
* [PKHeX.Core](https://github.com/kwsch/PKHeX) (`GPL-3.0`): Event distribution database exporter (`mgdb_exporter`).
* [PokéWiki](https://www.pokewiki.de/) (`CC BY-NC-SA 3.0`): German fallback data for ribbon locations, in-game trades, gender differences, and shiny-lock references.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate) (`CC BY-NC-SA 2.5`): Capture rate, breeding mechanic formulas, gifts, trades, and gender difference references.
* [Bisafans](https://www.bisafans.de/): Guides and factual reference verification.
* [Glitch City Wiki](https://glitchcity.wiki/wiki/Guides:Mail_Writer_Codes): Gen 2 Mail Writer codes & glitch mechanics reference.
* [Blue Moon Falls](https://bluemoonfalls.com/pages/shinies/gen-1-shiny-hunting): Gen 1 DV Shiny Hunting guide.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regional Living Dex order references.
* [Matching Balls Guide](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Curated Matching Ball recommendations.

Para la atribución completa a terceros y los límites de la licencia, consulte [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md).

## 📄 Licencia
* **Código fuente** (`lib/`, `packages/`, `tool/`): Licenciado bajo la [Licencia Pública General de GNU v3.0 (GPL-3.0)](../LICENSE).
* **Base de datos (`assets/db/pokedex.sqlite`), submódulos y referencias a datos externos**: Licencia dividida — consulte [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) para la separación exacta entre el código `GPL-3.0` y el contenido atribuido a terceros (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`).

**Aviso legal:** Pokémon y todos los nombres relacionados son marcas registradas de Nintendo, Creatures Inc. y GAME FREAK inc. PKScope es un proyecto independiente de fans sin fines comerciales y no está afiliado ni respaldado por Nintendo.
