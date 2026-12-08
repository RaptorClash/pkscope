# 🟣 PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | **[🇪🇸 Español](README.es.md)** | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (anteriormente *PokéVault*) es un rastreador Pokédex, Living Dex y Shiny Hunt sin conexión creado con Flutter y Dart para Android, Windows, Linux y Web, junto con una CLI nativa y una interfaz de usuario de Terminal.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Características

* **Gestión de Pokédex y Living Dex:** Mantenga múltiples Pokédex organizadas en carpetas anidadas para cualquier juego, región, generación o desafío personalizado.
* **Seguimiento de formas y tipos históricos:** Realice un seguimiento de variantes regionales, megaevoluciones, Gigantamax, diferencias de género y formas especiales (Unown, Vivillon, Alcremie, etc.), con tipos históricos precisos para cada generación en Dexes regionales más antiguos.
* **PC Box y vistas de lista:** Organiza Pokémon en una cuadrícula de PC Box de 30 ranuras o en una vista de lista con capacidad de búsqueda con edición de cuadro personalizado de arrastrar y soltar y selección por lotes.
* **Shiny Hunts y guías de métodos:** Realiza un seguimiento de las cacerías simultáneas en un panel de cacerías múltiples con contadores de encuentros, cálculo de probabilidades en tiempo real, registro de fases, temporizadores compatibles con AFK, métodos filtrados por generación/edición y caza paso a paso. guías.
* **Calculadoras y tarjetas compartidas:** Calcula tasas de captura entre generaciones (incluidas *Legends: Arceus* y *Legends: Z-A*), cadenas de reproducción Shiny de varios pasos con rutas Ditto/Baby, recomendaciones legales de Poké Ball y tarjetas de finalización Dex de alta resolución exportables.
* **Seguimiento de juego en vivo (OCR y emulador Lua):** Seguimiento de encuentros y captura automáticamente utilizando el rastreador OCR de la ventana del escritorio, el escáner OCR de la cámara móvil (pantalla completa, pantalla dividida y PiP) o scripts Lua del emulador.
* **CLI, interfaz de usuario del terminal y API en vivo local:** Controle Pokédexes y búsquedas desde el terminal a través de `pkscope` (con `--json`, REPL `shell` y exportación de libros de trabajo XLSX) o `pkscope-tui` (4 estilos visuales, mouse soporte, sprites de píxeles opcionales y 13 idiomas). Se conecta en vivo a la GUI del escritorio en ejecución a través de una API REST/WebSocket autenticada o directamente a través de SQLite WAL cuando está fuera de línea.
* **Almacenamiento sin conexión y sincronización en la nube:** Se ejecuta 100 % localmente en `pokedex.sqlite` y `user_data.sqlite` con actualizaciones incrementales de la base de datos OTA, copia de seguridad y recuperación completa de SQLite/JSON/Dex selectiva y sincronización opcional con Google Drive mediante un parche a nivel de campo. merging.
* **13 idiomas de interfaz de usuario y temas personalizados:** Traducido a 13 idiomas de interfaz de usuario con un selector de idioma de especies de Pokémon independiente (en 9 idiomas oficiales de la franquicia) y temas de colores claros/oscuros personalizables.

## 📸 Capturas de pantalla

<!-- PKSCOPE:SCREENSHOTS:START -->

| Inicio y Carpetas | Vista de Cajas PC |
| :---: | :---: |
| ![Inicio y Carpetas](../docs/screenshots/es/home.webp) | ![Vista de Cajas PC](../docs/screenshots/es/dex_box.webp) |

| Detalles de Pokémon | Panel Multicaza |
| :---: | :---: |
| ![Detalles de Pokémon](../docs/screenshots/es/pokemon_detail.webp) | ![Panel Multicaza](../docs/screenshots/es/shiny_hunts_active.webp) |

| Escáner OCR en vivo | Interfaz Terminal (pkscope-tui) |
| :---: | :---: |
| ![Escáner OCR en vivo](../docs/screenshots/es/ocr_scanner.webp) | ![Interfaz Terminal (pkscope-tui)](../docs/screenshots/es/tui.webp) |

<details>
<summary>Más vistas (Edición de Caja, Lista, Creación de Dex, Centro Shiny, Ajustes)</summary>

| Edición de Caja y Lotes | Vista de Lista |
| :---: | :---: |
| ![Edición de Caja y Lotes](../docs/screenshots/es/dex_edit.webp) | ![Vista de Lista](../docs/screenshots/es/dex_list.webp) |

| Creación de Dex y Filtros | Centro de Cazas Shiny |
| :---: | :---: |
| ![Creación de Dex y Filtros](../docs/screenshots/es/dex_creation.webp) | ![Centro de Cazas Shiny](../docs/screenshots/es/shiny_hunts_overview.webp) |

| Ajustes y Sincronización |
| :---: |
| ![Ajustes y Sincronización](../docs/screenshots/es/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Las capturas de pantalla se pueden regenerar en los 13 idiomas usando `python tool/generate_screenshots.py`.

## 🔄 Nota de migración (PokéVault → PKScope)

Con el cambio de nombre de **PokéVault** a **PKScope**, el ID del paquete de Android se movió a `com.raptorclash.pkscope` (y `com.raptorclash.pkscope.dev` para compilaciones de desarrollo en paralelo). Porque Android trata una nueva ID de aplicación como una aplicación separada:

1. PKScope se instala limpiamente junto con versiones anteriores de PokéVault sin sobrescribir los datos existentes.
2. Para transferir datos locales manualmente, cree una copia de seguridad SQLite o JSON en la configuración de PokéVault y restáurela dentro de PKScope.
3. Google Drive Cloud Sync continúa usando `pokevault_sync.json`, por lo que las copias de seguridad en la nube existentes siguen siendo compatibles entre versiones.

## 🚀 Empezando

### Requisitos previos
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canal estable)
* Dart SDK (incluido con Flutter)
* Python 3.10+ (para generación de bases de datos, traducción y scripts de captura de pantalla)

### Configuración
1. Clonar el repositorio:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instale las dependencias del espacio de trabajo de Dart & Flutter:
 ```bash
   flutter pub get
   ```
3. *(Opcional)* Reconstruya la base de datos de referencia `assets/db/pokedex.sqlite`:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Pase `--skip-download` si los volcados web locales ya están presentes.)*
4. Ejecute la aplicación:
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Arquitectura y documentación
* [Guía de arquitectura (`ARCHITECTURE.md`)](ARCHITECTURE.es.md): administración de estado (Proveedor), persistencia y migraciones de SQLite, sincronización de combinación de parches de Google Drive y puertas de calidad.
* [CLI, TUI y guía local Live-API (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): modelo de seguridad, comandos CLI (`pkscope`), navegación y estilos TUI (`pkscope-tui`) y puntos finales REST/WebSocket.
* [Guía de seguimiento del emulador Lua (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Conexión de scripts mGBA/BizHawk/DeSmuME a PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.es.md): flujo de 3 ramas (`main`, `release/*`, `feature/*`), comprobaciones de CI y artefactos de lanzamiento multiplataforma.
* [Canalización del generador de bases de datos (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.es.md): análisis de PokéAPI sin conexión, raspadores, índices y validación de SQLite.
* [Herramientas de desarrollo y lanzamiento (`tool/README.md`)](../tool/locales/README.es.md): mejora de versión (`bump_version.py`), sincronización de traducción (`translate_all.py`) y automatización de capturas de pantalla (`generate_screenshots.py`).

## 🤝 Contribuir con 
Las ubicaciones de encuentros faltantes, los tipos históricos incorrectos o las correcciones de bolas coincidentes siempre son bienvenidas a través de Problemas o Solicitudes de extracción. Para cambios de código, siga el flujo de trabajo del repositorio en [`AGENTS.md`](../AGENTS.md) y asegúrese de que la `prueba de aleteo` y el `análisis de aleteo` pasen sin advertencias.

## 🙏 Créditos y fuentes de datos
* [PokéAPI](https://pokeapi.co/): datos base de Pokémon, nombres de especies, formas y recursos artísticos.
* [Recursos comunitarios de Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): orden regional de Living Dex referencias.
* [Guía de bolas a juego](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): recomendaciones seleccionadas de bolas a juego.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Tasa de captura y fórmulas mecánicas de reproducción.

## 📄 Licencia
Licenciado bajo la [Licencia Pública General de GNU v3.0 (GPL-3.0)](../LICENSE).

**Aviso legal:** Pokémon y todos los nombres relacionados son marcas registradas de Nintendo, Creatures Inc. y GAME FREAK inc. PKScope es un proyecto independiente de fans sin fines comerciales y no está afiliado ni respaldado por Nintendo.
