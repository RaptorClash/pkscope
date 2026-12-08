# 🛠️ Narzędzia programistyczne i konserwacyjne PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | **[🇵🇱 Polski](README.pl.md)** | [🇷🇺 Русский](README.ru.md)

Ten katalog zawiera skrypty narzędziowe i narzędzia automatyzacji do programowania, pomiaru pokrycia testów, potoków danych offline, lokalizacji, generowania notatek o wersji i zarządzania wersjami.

---

## 📌 Przegląd narzędzi

| Skrypt / narzędzie | Język | Opis |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python 3 | Zautomatyzowane zarządzanie wersjami i numerami kompilacji dla wydań `pubspec.yaml` i Git. |
| [`test_bump_version.py`](../test_bump_version.py) | Python 3 | Zestaw testów jednostkowych dla `bump_version.py` (walidacja SemVer, dopasowanie wyrażeń regularnych, flagi CLI). |
| [`translate_all.py`](../translate_all.py) | Python 3 | Zautomatyzowany potok tłumaczeń na wielu silnikach dla ciągów interfejsu użytkownika, klas slangu i dokumentacji w `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python 3 | Generuje informacje o wersji GitHub we wszystkich 13 językach sformatowane w przejrzyste, zwijane listy rozwijane `<details>`. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Uruchamia testy z włączonym pokryciem kodu i generuje raport LCOV. |
| [`data_pipeline/`](../data_pipeline/locales/README.pl.md) | Python 3 | Skrobaki, import JSON i potok kompilacji SQLite dla `pokedex.sqlite`. |

---

## 🌐 Zautomatyzowany proces tłumaczeń (`translate_all.py`)

Skrypt `translate_all.py` synchronizuje i tłumaczy wszystkie ciągi aplikacji (`lib/i18n/strings_*.i18n.json`), generuje rejestr języka Dart (`lib/i18n/language_registry.g.dart`), kompiluje klasy Slang i tłumaczy dokumentację przecen na ustrukturyzowane podkatalogi `locales/`.

### Najważniejsze funkcje:
* **Bezpłatna kaskada obejmująca wiele silników**: Automatycznie korzysta z Bing $\rightarrow$ Google $\rightarrow$ MyMemory bez konieczności płatnych kluczy API.
* **Opcjonalna obsługa DeepL**: Po skonfigurowaniu zmiennej środowiskowej `DEEPL_API_KEY` DeepL jest używany jako silnik podstawowy.
* **Ochrona składni i symboli zastępczych**: Bezpiecznie maskuje parametry slangu (`{name}`, `{count}`), bloki liczby mnogiej ICU (`{count, plural, ...}`) i znaki nowej linii (`\n`), dzięki czemu interfejsy API tłumaczenia nie zakłócają interpolacji czasu wykonywania.
* **Pamięci podręcznej MD5 z funkcją Anti-Poisoning**: Utrzymuje tłumaczenia w `tool/.translation_cache.json`. Nieudane/niezmienione teksty źródłowe nigdy nie są buforowane jako prawidłowe tłumaczenia docelowe.
* **Łączenie wsadowe żądań**: Grupuje ciągi znaków w fragmenty (domyślnie: 30) oddzielone ogranicznikami, aby zminimalizować żądania HTTP i uniknąć ograniczeń szybkości (HTTP 429).
* **Elastyczny język źródłowy i automatyczne wykrywanie (`--source-lang`)**: Obsługuje tłumaczenie z języka angielskiego lub niemieckiego i automatycznie wykrywa (`auto`), czy język angielski czy niemiecki był ostatnio modyfikowany.
* **Przepisywanie linków do Markdown i nawigacji**: Automatycznie dostosowuje względne łącza między podkatalogami `locales/` i folderami nadrzędnymi oraz tworzy przełączniki nawigacji w najważniejszych językach.

### Typowe polecenia CLI:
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

### Testy jednostkowe rurociągu:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Generator informacji o wersji dla wielu języków (`translate_release_notes.py`)

Skrypt `translate_release_notes.py` tłumaczy wersje robocze informacji o wersji na wszystkie 13 obsługiwanych języków i tworzy z nich kompaktowy, składany GitHub `<details><summary>` menu rozwijane:
- Tytuł u góry (`# PKScope v...`)
- Czysta lista wszystkich 13 języków widocznych jednocześnie z ikonami flag
- W 100% kompatybilny z aktualizatorem w aplikacji PKScope (`UpdateHelper.filterReleaseNotes`)

### Użycie:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Testy:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Zwolnij narzędzie podbicia (`bump_version.py`)

Skrypt `bump_version.py` odczytuje i aktualizuje wersję aplikacji w `pubspec.yaml` zgodną z [Wersjonowaniem semantycznym (SemVer)](https://semver.org/), jednocześnie automatycznie zwiększając wewnętrzny numer kompilacji Fluttera (`+<build>`).

### 1. Próba próbna / podgląd (`--dry-run`)
 Sprawdza aktualną wersję i wyświetla planowane zmiany bez modyfikowania jakichkolwiek plików:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Zwiększ wersję (Automatyczne zwiększanie numeru kompilacji)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Określ niestandardowy numer kompilacji (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Automatycznie utwórz zatwierdzenie i tag Git (`--commit` i `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Uruchom testy jednostkowe dla narzędzia Bump
```bash
python tool/test_bump_version.py
```

---

## 📊 Pokrycie kodu (`run_coverage.ps1`)

Na Windows/PowerShell pokrycie testów można mierzyć za pomocą:
```powershell
.\tool\run_coverage.ps1
```
To generuje `coverage/lcov.info` do dalszej analizy.
