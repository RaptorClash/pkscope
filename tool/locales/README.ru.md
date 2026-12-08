# 🛠️ Инструменты разработки и обслуживания PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | **[🇷🇺 Русский](README.ru.md)**

Этот каталог содержит служебные сценарии и инструменты автоматизации для разработки, измерения тестового покрытия, автономных конвейеров данных, локализации, создания примечаний к выпуску и управления выпусками.

---

## 📌 Обзор инструмента

| Скрипт / Инструмент | Язык | Описание |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Питон 3 | Автоматизированное управление версиями и номерами сборок для выпусков `pubspec.yaml` и Git. |
| [`test_bump_version.py`](../test_bump_version.py) | Питон 3 | Набор модульных тестов для `bump_version.py` (проверка SemVer, сопоставление регулярных выражений, флаги CLI). |
| [`translate_all.py`](../translate_all.py) | Питон 3 | Автоматизированный конвейер перевода с несколькими механизмами для строк пользовательского интерфейса, классов сленга и документации в `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Питон 3 | Создает примечания к выпуску GitHub на всех 13 языках, отформатированные в удобные раскрывающиеся списки `<details>`. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Запускает тесты с включенным покрытием кода и генерирует отчет LCOV. |
| [`data_pipeline/`](../data_pipeline/locales/README.ru.md) | Питон 3 | Скребки, импорт JSON и конвейер компиляции SQLite для pokedex.sqlite. |

---

## 🌐 Автоматический конвейер перевода (`translate_all.py`)

Сценарий `translate_all.py` синхронизирует и переводит все строки приложения (`lib/i18n/strings_*.i18n.json`), генерирует реестр языка Dart (`lib/i18n/language_registry.g.dart`), компилирует классы сленга и переводит документацию по уценке в структурированные подкаталоги `locales/`.

### Ключевые особенности:
* **Бесплатный каскад нескольких механизмов**: автоматически переключается на Bing $\rightarrow$ Google $\rightarrow$ MyMemory без необходимости платных ключей API.
* **Дополнительная поддержка DeepL**: если настроена переменная среды `DEEPL_API_KEY`, DeepL используется в качестве основного механизма.
* **Синтаксис Защита заполнителей**: безопасно маскирует сленговые параметры (`{name}`, `{count}`), блоки множественного числа ICU (`{count, plural, ...}`) и символы новой строки (`\n`), чтобы API-интерфейсы перевода не нарушали интерполяцию во время выполнения.
* **Кэш MD5 с защитой от отравления**: сохраняет переводы в `инструмент/.translation_cache.json`. Неудачные/неизмененные исходные тексты никогда не кэшируются как действительные целевые переводы.
* **Пакетирование запросов**: группирует строки в фрагменты (по умолчанию: 30), разделенные разделителями, чтобы минимизировать HTTP-запросы и избежать ограничений скорости (HTTP 429).
* **Гибкий исходный язык и автоматическое определение (`--source-lang`)**: поддерживает перевод с английского или 
* **Markdown Link & Navigation Rewriting**: автоматически настраивает относительные ссылки между подкаталогами `locales/` и родительскими папками, а также создает переключатели навигации для основных языков.

### Общие команды CLI:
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

### Модульные тесты конвейера:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Генератор многоязычных примечаний к выпуску (`translate_release_notes.py`)

Скрипт `translate_release_notes.py` переводит черновики примечаний к выпуску на все 13 поддерживаемых языков и структурирует их в компактные, свертываемые раскрывающиеся списки GitHub `<details><summary>`:
- Заголовок вверху (`# PKScope v...`)
- Очистка списка всех 13 языков, видимых одновременно со значками флагов
- 100% совместимость с средством обновления внутри приложения PKScope (UpdateHelper.filterReleaseNotes).

### Использование:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Тесты:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Инструмент Увеличения Версии (`bump_version.py`)

Скрипт `bump_version.py` читает и обновляет версию приложения в `pubspec.yaml` в соответствии с [Семантическим Версионированием (SemVer)](https://semver.org/), автоматически увеличивая внутренний номер сборки Flutter (`+<build>`).

### 1. Пробный запуск / Предварительный просмотр (`--dry-run`)
Проверяет текущую версию и отображает планируемые изменения без изменения файлов:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Увеличение версии (Авто-инкремент номера сборки)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Указание пользовательского номера сборки (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Автоматическое создание коммита и тега Git (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Запуск модульных тестов для инструмента увеличения версии
```bash
python tool/test_bump_version.py
```

---

## 📊 Покрытие кода (`run_coverage.ps1`)

В Windows/PowerShell покрытие тестов можно измерить с помощью:
```powershell
.\tool\run_coverage.ps1
```
Это генерирует `coverage/lcov.info` для дальнейшего анализа.
