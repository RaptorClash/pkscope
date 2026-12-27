> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | **[🇷🇺 Русский](README.ru.md)**

<div align="center">

<img src="assets/app_icon.png" width="96" alt="Логотип PKScope" />

# PKScope

**Оффлайн-первый Покедекс, Living Dex и трекер Shiny Hunt** *(ранее PokéVault)*<br />
Создано с использованием Flutter и Dart для **Android, Windows, Linux и Web** — плюс родной **CLI** и **Terminal UI**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Попробовать веб-приложение вживую</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Скачать последнюю версию</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Обсуждения сообщества</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="Демонстрация функций PKScope" />

</div>

## ⚡ Почему PKScope?

| Возможность | PKScope | Типичные веб-трекеры |
| :--- | :---: | :---: |
| **100% автономная работа (SQLite)** | ✅ Работает везде без Интернета | ❌ Требуется браузер/сервер |
| **Без рекламы, платных стен и обязательной регистрации** | ✅ Открытый исходный код (GPL-3.0) | ⚠️ Часто поддерживается рекламой или ограничен |
| **Реальное OCR и отслеживание Lua в эмуляторе** | ✅ Настольные ПК, камеры мобильных устройств и скрипты Lua | ❌ Только ручное нажатие |
| **ПК-бокс на 30 слотов и исторические типы** | ✅ Регионально/формально/тип точно | ⚠️ Простейшие контрольные списки |
| **Охота на Shiny, шансы и совпадающие шары** | ✅ Встроенные счетчики, фазы и гайды | ⚠️ Требуются отдельные инструменты |
| **Нативный CLI и терминальный интерфейс** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ Недоступно |
| **13 интерфейсных + 9 языков для видов** | ✅ Независимый выбор языка | ⚠️ Обычно только английский |
| **Дополнительная синхронизация через облако** | ✅ Прямое слияние патчей с Google Drive | ⚠️ Серверы, привязанные к поставщику |

## 📥 Скачать и установить (для пользователей)

Скачайте последние готовые бинарные файлы с **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — компиляция не требуется:

| Платформа | Загрузка | Примечания |
| :--- | :--- | :--- |
| **🌐 Веб-приложение** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Мгновенный доступ в браузере, установка не требуется |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Загрузите и установите APK прямо на Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Распакуйте и запустите `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Сделайте AppImage исполняемым (`chmod +x`) и запустите |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Самодостаточные сборки для Windows `.zip` и Linux `.tar.gz` |

## ✨ Особенности

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Скриншоты

<!-- PKSCOPE:SCREENSHOTS:START -->

| Дом и вложенные папки | Просмотр PC Box (30 слотов) |
| :---: | :---: |
| ![Home & Nested Folders](../docs/screenshots/en/home.webp) | ![PC Box View (30 Slots)](../docs/screenshots/en/dex_box.webp) |

| Детали покемона и подходящие шары | Трекер охоты на блестящих |
| :---: | :---: |
| ![Pokémon Details & Matching Balls](../docs/screenshots/en/pokemon_detail.webp) | ![Shiny Hunt Tracker](../docs/screenshots/en/shiny_hunts_overview.webp) |

| Десктопный OCR-трекер (Windows / Linux) | Мобильный OCR-сканер с камерой (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>Больше представлений (редактирование ящиков, управление ящиками, просмотр списка, создание Dex, новая блестящая охота, множественный поиск, пользовательский интерфейс терминала, настройки)</summary>

| Редактирование коробки и массовый выбор | Управление коробкой и размер сетки |
| :---: | :---: |
| ![Box Edit & Batch Selection](../docs/screenshots/en/dex_edit.webp) | ![Box Management & Grid Size](../docs/screenshots/en/box_manage.webp) |

| Просмотр списка | Создание и фильтры Dex |
| :---: | :---: |
| ![List View](../docs/screenshots/en/dex_list.webp) | ![Dex Creation & Filters](../docs/screenshots/en/dex_creation.webp) |

| Начать новый Shiny Hunt | Панель управления многими охотами |
| :---: | :---: |
| ![Start New Shiny Hunt](../docs/screenshots/en/shiny_hunt_create.webp) | ![Multi-Hunt Dashboard](../docs/screenshots/en/shiny_hunts_active.webp) |

| Терминальный интерфейс (pkscope-tui) | Настройки и синхронизация |
| :---: | :---: |
| ![Terminal UI (pkscope-tui)](../docs/screenshots/en/tui.webp) | ![Settings & Sync](../docs/screenshots/en/settings.webp) |

</подробнее>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Скриншоты можно восстановить на всех 13 языках с помощью `python tool/generate_screenshots.py`.

## 🚀 Начало работы (для разработчиков)

### Предварительные требования
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (стабильный канал)
* Dart SDK (в комплекте с Flutter)
* Python 3.10+ (для создания баз данных, перевода и сценариев создания снимков экрана)

### Настройка
1. Клон репозитория:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Установка зависимостей:
   ```bash
   flutter pub get
   ```
3. *(Необязательно)* Пересборка подключенной справочной базы `assets/db/pokedex.sqlite` (`--skip-download` использует существующие локальные веб-дампы):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Запуск приложения:
   ```bash
   flutter run
   ```

## 🛠️ Создание приложения

**Android (APK — производственная и параллельная разработка):**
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

**Изображение приложения Linux:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**Двоичные файлы CLI и TUI:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.ru.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ru.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ru.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.ru.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Вклад
Отсутствующие места встреч, исправления исторического типа, корректировки совпадений мячей и улучшения перевода приветствуются через Issues, Pull Requests или [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — для отчетов о данных или переводах программирование не требуется!

* Прочитайте [Руководство по участию (`CONTRIBUTING.md`)](../CONTRIBUTING.md), чтобы начать.
* Внесение кода следует [`AGENTS.md`](../AGENTS.md) с успешным прохождением проверок `flutter test` и `flutter analyze`.
* Участие в сообществе регулируется нашим [Кодексом поведения (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Пожалуйста, сообщайте о проблемах безопасности конфиденциально, как описано в [`SECURITY.md`](../SECURITY.md).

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

Для полной атрибуции сторонних материалов и границ лицензий см. [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md).

## 📄 Лицензия
* **Исходный код** (`lib/`, `packages/`, `tool/`): лицензируется на условиях [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).
* **База данных (`assets/db/pokedex.sqlite`), подмодули и ссылки на внешние данные**: разделённая лицензия — см. [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) для точного разделения между кодом `GPL-3.0` и контентом сторонних авторов (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`).

**Отказ от ответственности:** Pokémon и все связанные с ними названия являются товарными знаками Nintendo, Creatures Inc. и GAME FREAK inc. PKScope — это независимый некоммерческий фанатский проект, не связанный с Nintendo и не одобренный ею.
