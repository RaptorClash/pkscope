# 🛠️ PKScope-ontwikkelaars- en onderhoudstools

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | **[🇳🇱 Nederlands](README.nl.md)** | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Deze map bevat hulpprogrammascripts en automatiseringstools voor ontwikkeling, het meten van testdekking, offline datapijplijnen, lokalisatie, het genereren van release-opmerkingen en releasebeheer.

---

## 📌 Gereedschapsoverzicht

| Script/tool ​​| Taal | Omschrijving |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python 3 | Geautomatiseerd versie- en buildnummerbeheer voor `pubspec.yaml` en Git-releases. |
| [`test_bump_version.py`](../test_bump_version.py) | Python 3 | Eenheidstestpakket voor `bump_version.py` (SemVer-validatie, regex-matching, CLI-vlaggen). |
| [`translate_all.py`](../translate_all.py) | Python 3 | Geautomatiseerde vertaalpijplijn met meerdere motoren voor UI-tekenreeksen, Slang-klassen en documentatie in `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python 3 | Genereert GitHub-release-opmerkingen in alle 13 talen, opgemaakt in overzichtelijke `<details>` vervolgkeuzelijsten. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Voert tests uit terwijl codedekking is ingeschakeld en genereert een LCOV-rapport. |
| [`data_pipeline/`](../data_pipeline/locales/README.nl.md) | Python 3 | Scrapers, JSON-import en SQLite-compilatiepijplijn voor `pokedex.sqlite`. |

---

## 🌐 Geautomatiseerde vertaalpijplijn (`translate_all.py`)

Het script `translate_all.py` synchroniseert en vertaalt alle toepassingsreeksen (`lib/i18n/strings_*.i18n.json`), genereert het Dart-taalregister (`lib/i18n/lingual_registry.g.dart`), compileert Slang-klassen en vertaalt markdown-documentatie naar gestructureerde `locales/` submappen.

### Belangrijkste kenmerken:
* **Gratis multi-engine cascade**: Valt automatisch terug naar Bing $\rightarrow$ Google $\rightarrow$ MyMemory zonder dat hiervoor betaalde API-sleutels nodig zijn.
* **Optionele DeepL-ondersteuning**: wanneer de omgevingsvariabele `DEEPL_API_KEY` is geconfigureerd, wordt DeepL gebruikt als de primaire engine.
* **Syntaxis- en tijdelijke bescherming**: veilig maskeert Slang-parameters (`{name}`, `{count}`), meervoudige ICU-blokken (`{count, plural, ...}`) en nieuwe regels (`\n`) zodat vertaal-API's de runtime-interpolatie niet beschadigen.
* **MD5-cache met anti-vergiftiging**: zet vertalingen in `tool/.translation_cache.json` voort. Mislukte/ongewijzigde bronteksten worden nooit in de cache opgeslagen als geldige doelvertalingen.
* **Batchverwerking**: Groepeert tekenreeksen in segmenten (standaard: 30), gescheiden door scheidingstekens om HTTP-verzoeken te minimaliseren en snelheidslimieten te vermijden (HTTP 429).
* **Flexibele brontaal en automatische detectie (`--source-lang`)**: Ondersteunt automatisch vertalen vanuit het Engels of Duits detecteert (`auto`) of Engels of Duits recentelijk is gewijzigd.
* **Markdown Link & navigatie herschrijven**: past automatisch relatieve koppelingen aan tussen `locales/` submappen en bovenliggende mappen, en bouwt navigatieschakelaars voor de hoogste taal.

### Algemene CLI-opdrachten:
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

### Pijplijneenheidtests:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Generator voor meertalige release-opmerkingen (`translate_release_notes.py`)

Het script `translate_release_notes.py` vertaalt concepten van release-opmerkingen naar alle 13 ondersteunde talen en structureert ze in compacte, opvouwbare GitHub `<details><summary>` vervolgkeuzelijsten:
- Titel bovenaan (`# PKScope v...`)
- Overzichtelijke lijst van alle 13 talen die in één keer zichtbaar zijn met vlagpictogrammen
- 100% compatibel met PKscope's in-app updater (`UpdateHelper.filterReleaseNotes`)

### Gebruik:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Testen:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Release Bump Tool (`bump_version.py`)

Het `bump_version.py`-script leest en werkt de applicatieversie bij in `pubspec.yaml` volgens [Semantische Versiebeheer (SemVer)](https://semver.org/), terwijl het automatisch Flutter's interne buildnummer (`+<build>`) verhoogt.

### 1. Droogloop / Voorvertoning (`--dry-run`)
Inspecteert de huidige versie en toont de geplande wijzigingen zonder bestanden te wijzigen:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Versie Ophogen (Automatisch Buildnummer Verhogen)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Specificeer Aangepast Buildnummer (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Automatisch Git Commit & Tag Maken (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Unit Tests Uitvoeren voor de Bump Tool
```bash
python tool/test_bump_version.py
```

---

## 📊 Code Coverage (`run_coverage.ps1`)

Op Windows/PowerShell kan testdekking worden gemeten met:
```powershell
.\tool\run_coverage.ps1
```
Hierdoor wordt `coverage/lcov.info` gegenereerd voor verdere analyse.
