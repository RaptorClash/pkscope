# 🟣 ПКСкопе

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | **[🇷🇺 Русский](README.ru.md)**

**PKScope** (ранее *PokéVault*) — это оффлайн-трекер Pokédex, Living Dex и Shiny Hunt, созданный с помощью Flutter и Dart для Android, Windows, Linux и Интернета, а также встроенный интерфейс командной строки и пользовательский интерфейс терминала.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Особенности

* **Управление Pokédex и Living Dex:** Поддерживайте несколько покедексов, организованных во вложенных папках для любой игры, региона, поколения или пользовательского испытания.
* **Отслеживание форм и исторических типов:** Отслеживайте региональные варианты, мегаэволюции, гигантамакс, гендерные различия и специальные формы (Unown, Vivillon, Alcremie и т. д.) с историческими типами с точностью до поколения в старых регионах. Dexes.
* **Просмотр ПК-бокса и списка:** Организуйте покемонов в сетке ПК-бокса с 30 слотами или в виде списка с возможностью поиска с возможностью перетаскивания пользовательского редактирования поля и пакетного выбора.
* **Блестящие охоты и руководства по методам:** Отслеживайте одновременные охоты на панели управления несколькими охотами со счетчиками встреч, расчетом шансов в реальном времени, регистрацией фаз, поддержкой AFK таймеры, методы с фильтрацией по генерации/изданию и пошаговые руководства по охоте.
* **Калькуляторы и карты обмена:** Вычисление коэффициентов вылова между поколениями (включая *Legends: Arceus* и *Legends: Z-A*), многоэтапные цепочки размножения Shiny с путями Ditto/Baby, легальные рекомендации Poké Ball и экспортируемое завершение Dex в высоком разрешении. Cards.
* **Отслеживание в реальном времени (OCR и эмулятор Lua):** Автоматическое отслеживание встреч и уловов с помощью средства отслеживания OCR в окне рабочего стола, сканера OCR мобильной камеры (полноэкранный режим, разделенный экран и PiP) или сценариев Lua эмулятора.
* **CLI, пользовательский интерфейс терминала и локальный Live-API:** Управляйте покедексами и охотой с терминала через `pkscope` (с `--json`, REPL `shell` и экспортом книг XLSX) или `pkscope-tui` (4 визуальных стиля, поддержка мыши, дополнительные пиксельные спрайты и 13 языков). Подключается в реальном времени к работающему графическому интерфейсу рабочего стола через аутентифицированный API REST/WebSocket или напрямую через SQLite WAL в автономном режиме.
* **Автономное хранилище и облачная синхронизация:** Запускается на 100 % локально на `pokedex.sqlite` и `user_data.sqlite` с инкрементальными обновлениями базы данных OTA, полным резервным копированием и восстановлением SQLite/JSON/выборочного Dex, а также дополнительной синхронизацией Google Диска с использованием уровня поля. patch merging.
* **13 языков пользовательского интерфейса и пользовательские темы:** Переведены на 13 языков пользовательского интерфейса с независимым выбором языка вида покемонов (на 9 официальных языках франшизы) и настраиваемыми светлыми/темными цветовыми темами.

## 📸 Скриншоты

<!-- PKSCOPE:SCREENSHOTS:START -->

| Главная и папки | ПК-боксы |
| :---: | :---: |
| ![Главная и папки](../docs/screenshots/ru/home.webp) | ![ПК-боксы](../docs/screenshots/ru/dex_box.webp) |

| Детали Покемона | Мульти-хант панель |
| :---: | :---: |
| ![Детали Покемона](../docs/screenshots/ru/pokemon_detail.webp) | ![Мульти-хант панель](../docs/screenshots/ru/shiny_hunts_active.webp) |

| OCR-сканер в реальном времени | Терминальный интерфейс (pkscope-tui) |
| :---: | :---: |
| ![OCR-сканер в реальном времени](../docs/screenshots/ru/ocr_scanner.webp) | ![Терминальный интерфейс (pkscope-tui)](../docs/screenshots/ru/tui.webp) |

<details>
<summary>Ещё экраны (Редактирование бокса, Список, Создание декса, Шайни-охота, Настройки)</summary>

| Редактирование бокса | Список |
| :---: | :---: |
| ![Редактирование бокса](../docs/screenshots/ru/dex_edit.webp) | ![Список](../docs/screenshots/ru/dex_list.webp) |

| Создание декса и фильтры | Центр шайни-охоты |
| :---: | :---: |
| ![Создание декса и фильтры](../docs/screenshots/ru/dex_creation.webp) | ![Центр шайни-охоты](../docs/screenshots/ru/shiny_hunts_overview.webp) |

| Настройки и синхронизация |
| :---: |
| ![Настройки и синхронизация](../docs/screenshots/ru/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Скриншоты можно сгенерировать заново на всех 13 языках с помощью `python tool/generate_screenshots.py`.

## 🔄 Заметка о миграции (PokéVault → PKScope)

После переименования с **PokéVault** на **PKScope** идентификатор пакета Android переместился на com.raptorclash.pkscope (и com.raptorclash.pkscope.dev для параллельных сборок разработчиков). Поскольку Android рассматривает новый идентификатор приложения как отдельное приложение:

1. PKScope устанавливается вместе со старыми версиями PokéVault без перезаписи существующих данных.
2. Чтобы перенести локальные данные вручную, создайте резервную копию SQLite или JSON в настройках PokéVault и восстановите ее внутри PKScope.
3. Google Drive Cloud Sync продолжает использовать pokevault_sync.json, поэтому существующие облачные резервные копии остаются совместимыми между версиями.

## 🚀 Начало работы

### Предварительные требования
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (стабильный канал)
* Dart SDK (в комплекте с Flutter)
* Python 3.10+ (для создания баз данных, перевода и сценариев создания снимков экрана)

### Настройка
1. Клонируйте репозиторий: 
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Установите зависимости рабочего пространства Dart & Flutter: 
 ```bash
   flutter pub get
   ```
3. *(Необязательно)* Перестройте связанную справочную базу данных `assets/db/pokedex.sqlite`: 
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Передайте `--skip-download`, если локальные веб-дампы уже присутствуют.) *
4. Запустите приложение: 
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Архитектура и документация
* [Руководство по архитектуре (`ARCHITECTURE.md`)](ARCHITECTURE.ru.md): управление состоянием (поставщик), сохранение и миграция SQLite, синхронизация исправлений и слияний Google Диска и контроль качества.
* [CLI, TUI и локальное руководство по Live-API (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): модель безопасности, команды CLI (`pkscope`), навигация и стили TUI (`pkscope-tui`) и конечные точки REST/WebSocket.
* [Руководство по трекеру эмулятора Lua] (`docs/LUA_TRACKER_GUIDE.md`)](docs/LUA_TRACKER_GUIDE.md): Подключение сценариев mGBA / BizHawk / DeSmuME к PKScope.
* [Рабочий процесс Git и конвейер выпуска (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.ru.md): 3-ветвевой поток (`main`, `release/*`, `feature/*`), проверки CI и артефакты многоплатформенного выпуска.
* [Конвейер генератора базы данных (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.ru.md): автономный анализ PokéAPI, очистители, индексы и проверка SQLite.
* [Инструменты разработчика и выпуска (`tool/README.md`)](../tool/locales/README.ru.md): обновление версии (`bump_version.py`), синхронизация перевода (`translate_all.py`) и автоматизация снимков экрана (`generate_screenshots.py`).

## 🤝 Вклад 
Отсутствующие места встреч, неправильные исторические типы или исправления совпадающих мячей всегда приветствуются через Проблемы или запросы на включение. При внесении изменений в код следуйте рабочему процессу репозитория в [`AGENTS.md`](../AGENTS.md) и убедитесь, что `flutter test` и `flutter Analysis` проходят без предупреждений.

## 🙏 Авторы и источники данных
* [PokéAPI](https://pokeapi.co/): базовые данные о покемонах, названия видов, формы и графические объекты.
* [Сообщество Living Dex Ресурсы](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): ссылки на региональные заказы Living Dex.
* [Соответствующие шары] Руководство](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): рекомендации по подобранным мячам.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): скорость поимки и механические формулы размножения.

## 📄 Лицензия
Лицензия на условиях [GNU General Public License v3.0 (GPL-3.0)](../ЛИЦЕНЗИЯ).

**Отказ от ответственности:** Pokémon и все связанные с ними названия являются товарными знаками Nintendo, Creatures Inc. и GAME FREAK inc. PKScope — это независимый некоммерческий фанатский проект, не связанный с Nintendo и не одобренный ею.
