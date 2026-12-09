# 🛠️ PKScope Entwickler- und Wartungstools

> **Languages / Sprachen:** **[🇩🇪 Deutsch](README.de.md)** | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Dieses Verzeichnis enthält Dienstprogrammskripte und Automatisierungstools für Entwicklung, Messung der Testabdeckung, Offline-Datenpipelines, Lokalisierung, Erstellung von Versionshinweisen und Versionsverwaltung.

---

## 📌 Tool-Übersicht

| Skript / Tool | Sprache | Beschreibung |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python 3 | Automatisierte Versions- und Build-Nummernverwaltung für `pubspec.yaml`- und Git-Releases. |
| [`test_bump_version.py`](../test_bump_version.py) | Python 3 | Unit-Test-Suite für `bump_version.py` (SemVer-Validierung, Regex-Abgleich, CLI-Flags). |
| [`translate_all.py`](../translate_all.py) | Python 3 | Automatisierte Multi-Engine-Übersetzungspipeline für UI-Strings, Slang-Klassen und Dokumentation in `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python 3 | Erzeugt GitHub-Versionshinweise in allen 13 Sprachen, formatiert in sauber zusammenklappbaren `<details>`-Dropdowns. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Führt Tests mit aktivierter Codeabdeckung durch und generiert einen LCOV-Bericht. |
| [`data_pipeline/`](../data_pipeline/locales/README.de.md) | Python 3 | Scraper, JSON-Importe und SQLite-Kompilierungspipeline für `pokedex.sqlite`. |

---

## 🌐 Automatisierte Übersetzungspipeline (`translate_all.py`)

Das `translate_all.py`-Skript synchronisiert und übersetzt alle Anwendungszeichenfolgen (`lib/i18n/strings_*.i18n.json`), generiert die Dart-Sprachregistrierung (`lib/i18n/language_registry.g.dart`), kompiliert Slang-Klassen und übersetzt die Markdown-Dokumentation in strukturierte `locales/`-Unterverzeichnisse.

### Hauptfunktionen:
* **Kostenlose Multi-Engine-Kaskade**: Fällt automatisch auf Bing $\rightarrow$ Google $\rightarrow$ MyMemory zurück, ohne dass kostenpflichtige API-Schlüssel erforderlich sind.
* **Optionale DeepL-Unterstützung**: Wenn die Umgebungsvariable `DEEPL_API_KEY` konfiguriert ist, wird DeepL als primäre Engine verwendet.
* **Syntax- und Platzhalterschutz**: Sicher maskiert Slang-Parameter (`{name}`, `{count}`), ICU-Pluralblöcke (`{count, plural, ...}`) und Zeilenumbrüche (`\n`), damit Übersetzungs-APIs die Laufzeitinterpolation nicht beschädigen.
* **MD5-Cache mit Anti-Poisoning**: Behält Übersetzungen in `tool/.translation_cache.json` bei. Fehlgeschlagene/unveränderte Quelltexte werden niemals als gültige Zielübersetzungen zwischengespeichert.
* **Request Batching**: Gruppiert Zeichenfolgen in durch Trennzeichen getrennte Blöcke (Standard: 30), um HTTP-Anfragen zu minimieren und Ratenbeschränkungen zu vermeiden (HTTP 429).
* **Flexible Quellsprache und automatische Erkennung (`--source-lang`)**: Unterstützt die Übersetzung aus Englisch oder Deutsch und erkennt sie automatisch (`auto`), ob Englisch oder Deutsch, wurde kürzlich geändert.
* **Markdown Link & Navigation Rewriting**: Passt automatisch relative Links zwischen `locales/` Unterverzeichnissen und übergeordneten Ordnern an und erstellt Top-Sprachnavigationsumschalter.

### Allgemeine CLI-Befehle:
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

### Pipeline-Unit-Tests:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Generator für mehrsprachige Versionshinweise (`translate_release_notes.py`)

Das Skript `translate_release_notes.py` übersetzt Versionshinweisentwürfe in alle 13 unterstützten Sprachen und strukturiert sie in kompakten, zusammenklappbaren GitHub-Dropdowns `<details><summary>`:
- Titel oben (`# PKScope v...`)
- Saubere Liste aller 13 gleichzeitig sichtbaren Sprachen mit Flaggensymbolen
- 100 % kompatibel mit In-App-Updater von PKScope (`UpdateHelper.filterReleaseNotes`)

### Verwendung:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Tests:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Release-Bump-Tool (`bump_version.py`)

Das Skript `bump_version.py` liest und aktualisiert die Anwendungsversion in `pubspec.yaml` unter Einhaltung von [Semantic Versioning (SemVer)](https://semver.org/) und erhöht gleichzeitig automatisch die interne Build-Nummer von Flutter (`+<build>`).

### 1. Probelauf / Vorschau (`--dry-run`)
Überprüft die aktuelle Version und zeigt die geplanten Änderungen an, ohne Dateien zu ändern:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Version erhöhen (automatische Erhöhung der Build-Nummer)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Geben Sie die benutzerdefinierte Build-Nummer an (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Git-Commit und Tag automatisch erstellen (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Unit-Tests für das Bump-Tool ausführen
```bash
python tool/test_bump_version.py
```

---

## 📊 Code-Abdeckung (`run_coverage.ps1`)

Unter Windows/PowerShell kann die Testabdeckung gemessen werden mit:
```powershell
.\tool\run_coverage.ps1
```
Dies erzeugt `coverage/lcov.info` für eine weitere Analyse.
