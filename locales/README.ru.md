# 🟣 ПКСкопе

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | **[🇷🇺 Русский](README.ru.md)**

**PKScope** (ранее *PokéVault*) — это оффлайн-трекер Pokédex, Living Dex и Shiny Hunt, созданный с помощью Flutter и Dart для Android, Windows, Linux и Интернета, а также встроенный интерфейс командной строки и пользовательский интерфейс терминала.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Особенности

* **Управление Pokédex и Living Dex:** Организация Multi-Dex внутри вложенных папок для отдельных игр, регионов, поколений или пользовательских испытаний.
* **Отслеживание форм и исторических типов:** Поддержка региональных вариантов, Mega Evolutions, Gigantamax, гендерных различий и специальных форм (Unown, Vivillon, Alcremie и т. д.), включая исторические типы с точностью до поколения в старых регионах. Dexes.
* **Просмотры ПК-бокса и списков:** Интерактивная сетка ПК-бокса на 30 слотов и просмотр списка с возможностью поиска с возможностью перетаскивания пользовательского редактирования ящика и пакетного выбора.
* **Shiny Hunts & Method Guides:** Панель управления несколькими охотами со счетчиками встреч, расчетом шансов в реальном времени, журналированием фаз, таймерами с поддержкой AFK, методами с фильтрацией генерации/издания и пошаговые руководства по охоте.
* **Калькуляторы и общие карты:** Калькулятор коэффициента вылова между поколениями (включая *Legends: Arceus* и *Legends: Z-A*), многоэтапные цепочки размножения Shiny с путями Ditto/Baby, легальные рекомендации Poké Ball и карты акций Dex Completion с высоким разрешением.
* **Отслеживание игры в реальном времени (OCR и эмулятор Lua):** автоматическое обнаружение и обнаружение с помощью оптического распознавания символов в окне рабочего стола, сканера оптического распознавания символов мобильной камеры (полноэкранный режим, разделение экрана и PiP) и сценариев Lua эмулятора.
* **CLI, пользовательский интерфейс терминала и локальный Live-API:** полная автоматизация терминала с помощью `pkscope` (`--json`, REPL `shell`, рабочая книга XLSX) экспорт) и `pkscope-tui` (4 визуальных стиля, поддержка мыши, дополнительные пиксельные спрайты и 13 языков), подключенные либо в реальном времени через аутентифицированный REST/WebSocket API, либо напрямую к SQLite WAL в автономном режиме. 
* **Автономное хранилище и синхронизация в облаке:** Локальное хранилище в `pokedex.sqlite` и `user_data.sqlite` с инкрементными обновлениями базы данных OTA, полное Резервное копирование и восстановление SQLite/JSON/выборочного Dex, а также дополнительная синхронизация с Google Диском с использованием объединения исправлений на уровне поля.
* **13 языков пользовательского интерфейса и пользовательские темы:** Полная локализация на 13 языках пользовательского интерфейса, независимый выбор языков видов покемонов на 9 официальных языках франшизы и настраиваемые светлые/темные цветовые темы.

## 📸 Скриншоты

<!-- PKSCOPE:SCREENSHOTS:START -->

| Главная и папки | ПК-боксы (30 ячеек) |
| :---: | :---: |
| ![Главная и папки](../docs/screenshots/ru/home.webp) | ![ПК-боксы (30 ячеек)](../docs/screenshots/ru/dex_box.webp) |

| Детали Покемона и подбор болов | Трекер шайни-охоты |
| :---: | :---: |
| ![Детали Покемона и подбор болов](../docs/screenshots/ru/pokemon_detail.webp) | ![Трекер шайни-охоты](../docs/screenshots/ru/shiny_hunts_overview.webp) |

| Десктопный OCR-трекер (Windows / Linux) | Мобильный OCR-сканер камеры (Android) |
| :---: | :---: |
| ![Десктопный OCR-трекер (Windows / Linux)](../docs/screenshots/ru/ocr_desktop.webp) | ![Мобильный OCR-сканер камеры (Android)](../docs/screenshots/ru/ocr_scanner.webp) |

<details>
<summary>Ещё экраны (Редактирование бокса, Настройка боксов, Список, Создание декса, Новая охота, Мульти-хант, Терминальный UI, Настройки)</summary>

| Редактирование и выделение бокса | Управление боксами и сетка |
| :---: | :---: |
| ![Редактирование и выделение бокса](../docs/screenshots/ru/dex_edit.webp) | ![Управление боксами и сетка](../docs/screenshots/ru/box_manage.webp) |

| Список | Создание декса и фильтры |
| :---: | :---: |
| ![Список](../docs/screenshots/ru/dex_list.webp) | ![Создание декса и фильтры](../docs/screenshots/ru/dex_creation.webp) |

| Начать новую шайни-охоту | Мульти-хант панель |
| :---: | :---: |
| ![Начать новую шайни-охоту](../docs/screenshots/ru/shiny_hunt_create.webp) | ![Мульти-хант панель](../docs/screenshots/ru/shiny_hunts_active.webp) |

| Терминальный интерфейс (pkscope-tui) | Настройки и синхронизация |
| :---: | :---: |
| ![Терминальный интерфейс (pkscope-tui)](../docs/screenshots/ru/tui.webp) | ![Настройки и синхронизация](../docs/screenshots/ru/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Скриншоты можно восстановить на всех 13 языках с помощью `python tool/generate_screenshots.py`.

## 🚀 Начало работы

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
2. Установка зависимости: 
 ```bash
   flutter pub get
   ```
3. *(Необязательно)* Включенная перестройка эталонной базы данных `assets/db/pokedex.sqlite` (`--skip-download` повторно использует существующие локальные веб-дампы): 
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

## 📚 Архитектура и документация
* [Руководство по архитектуре (`ARCHITECTURE.md`)](ARCHITECTURE.ru.md): управление состоянием (поставщик), сохранение и миграция SQLite, синхронизация исправлений и слияний Google Диска и контроль качества.
* [CLI, TUI и локальное руководство по Live-API (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): модель безопасности, команды CLI (`pkscope`), навигация и стили TUI (`pkscope-tui`) и конечные точки REST/WebSocket.
* [Руководство по трекеру эмулятора Lua] (`docs/LUA_TRACKER_GUIDE.md`)](docs/LUA_TRACKER_GUIDE.md): подключение сценариев mGBA / BizHawk / DeSmuME к PKScope.
* [Рабочий процесс Git и конвейер выпуска (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ru.md): поток с 3 ветвями (`main`, `release/*`, `feature/*`), проверки CI и артефакты многоплатформенного выпуска.
* [Конвейер генератора базы данных (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ru.md): автономный анализ PokéAPI, парсеры, индексы и SQLite валидация.
* [Инструменты разработчика и выпуска (`tool/README.md`)](../tool/locales/README.ru.md): обновление версии (`bump_version.py`), синхронизация перевода (`translate_all.py`) и автоматизация снимков экрана (`generate_screenshots.py`).

## 🤝 Вклад
Приветствуются предложения по отсутствующим местам встреч, исправлениям исторических типов и корректировкам Matching Ball через Issues или Pull Requests. Вклады в код следуют рабочему процессу, описанному в [`AGENTS.md`](../AGENTS.md), с прохождением проверок `flutter test` и `flutter analyze`.

## 🙏 Авторы и источники данных
* [PokéAPI](https://pokeapi.co/): базовые данные о покемонах, названия видов, формы и графические объекты.
* [Сообщество Living Dex Ресурсы](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): ссылки на региональные заказы Living Dex.
* [Соответствующие шары] Руководство](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): рекомендации по подобранным мячам.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): скорость поимки и механические формулы размножения.

## 📄 Лицензия
Лицензия на условиях [GNU General Public License v3.0 (GPL-3.0)](../ЛИЦЕНЗИЯ).

**Отказ от ответственности:** Pokémon и все связанные с ними названия являются товарными знаками Nintendo, Creatures Inc. и GAME FREAK inc. PKScope — это независимый некоммерческий фанатский проект, не связанный с Nintendo и не одобренный ею.
