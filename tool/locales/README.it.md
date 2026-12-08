# 🛠️ Strumenti di sviluppo e manutenzione PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | **[🇮🇹 Italiano](README.it.md)** | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Questa directory contiene script di utilità e strumenti di automazione per lo sviluppo, la misurazione della copertura dei test, le pipeline di dati offline, la localizzazione, la generazione di note di rilascio e la gestione dei rilasci.

---

## 📌 Panoramica degli strumenti

| Script/Strumento | Lingua | Descrizione |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Pitone 3 | Gestione automatizzata delle versioni e dei numeri di build per le versioni "pubspec.yaml" e Git. |
| [`test_bump_version.py`](../test_bump_version.py) | Pitone 3 | Suite di test unitari per `bump_version.py` (convalida SemVer, corrispondenza regex, flag CLI). |
| [`translate_all.py`](../translate_all.py) | Pitone 3 | Pipeline di traduzione automatizzata multi-motore per stringhe dell'interfaccia utente, classi slang e documentazione in "locali/". |
| [`translate_release_notes.py`](../translate_release_notes.py) | Pitone 3 | Genera note sulla versione di GitHub in tutte le 13 lingue formattate in menu a discesa "<dettagli>" semplici e comprimibili. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Esegue i test con la copertura del codice abilitata e genera un report LCOV. |
| [`data_pipeline/`](../data_pipeline/locales/README.it.md) | Pitone 3 | Scraper, importazioni JSON e pipeline di compilazione SQLite per "pokedex.sqlite". |

---

## 🌐 Pipeline di traduzione automatizzata (`translate_all.py`)

Lo script `translate_all.py` sincronizza e traduce tutte le stringhe dell'applicazione (`lib/i18n/strings_*.i18n.json`), genera il registro delle lingue Dart (`lib/i18n/lingual_registry.g.dart`), compila classi Slang e traduce la documentazione markdown in sottodirectory strutturate `locales/`.

### Caratteristiche principali:
* **Cascade multi-motore gratuito**: ricade automaticamente su Bing $\rightarrow$ Google $\rightarrow$ MyMemory senza richiedere chiavi API a pagamento.
* **Supporto DeepL opzionale**: quando la variabile di ambiente `DEEPL_API_KEY` è configurata, DeepL viene utilizzato come motore principale.
* **Sintassi & Protezione segnaposto**: maschera in modo sicuro i parametri slang (`{name}`, `{count}`), i blocchi plurali ICU (`{count, plural, ...}`) e i ritorni a capo (`\n`) in modo che le API di traduzione non danneggino l'interpolazione runtime.
* **Cache MD5 con anti-avvelenamento**: mantiene le traduzioni in `tool/.translation_cache.json`. I testi di origine non riusciti/non modificati non vengono mai memorizzati nella cache come traduzioni di destinazione valide.
* **Request Batching**: raggruppa le stringhe in blocchi (impostazione predefinita: 30) separate da delimitatori per ridurre al minimo le richieste HTTP ed evitare limiti di velocità (HTTP 429).
* **Lingua di origine flessibile e rilevamento automatico (`--source-lang`)**: supporta la traduzione dall'inglese o dal tedesco, e rileva automaticamente (`auto`) se l'inglese o il tedesco sono stati modificati più recentemente.
* **Riscrittura collegamenti Markdown e navigazione**: regola automaticamente i collegamenti relativi tra le sottodirectory `locales/` e le cartelle principali e crea i selettori di navigazione delle lingue principali.

### Comandi CLI comuni:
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

### Unit test della pipeline:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Generatore di note di rilascio multilingue (`translate_release_notes.py`)

Lo script `translate_release_notes.py` traduce le bozze delle note di rilascio in tutte le 13 lingue supportate e le struttura in menu a discesa GitHub compatti e comprimibili `<details><summary>`:
- Titolo in alto (`# PKScope v...`)
- Elenco pulito di tutte le 13 lingue visibili contemporaneamente con le icone dei flag
- Compatibile al 100% con l'aggiornamento in-app di PKScope ("UpdateHelper.filterReleaseNotes")

### Utilizzo:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Test:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Strumento di Aggiornamento Versione (`bump_version.py`)

Lo script `bump_version.py` legge e aggiorna la versione dell'applicazione in `pubspec.yaml` seguendo [Semantic Versioning (SemVer)](https://semver.org/), incrementando automaticamente anche il numero di build interno di Flutter (`+<build>`).

### 1. Esecuzione di Prova / Anteprima (`--dry-run`)
Ispeziona la versione corrente e mostra le modifiche pianificate senza modificare alcun file:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Aggiornamento Versione (Auto-incremento Numero Build)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Specificare Numero Build Personalizzato (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Creare Automaticamente Commit e Tag Git (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Eseguire Test Unitari per lo Strumento di Aggiornamento
```bash
python tool/test_bump_version.py
```

---

## 📊 Copertura del codice (`run_coverage.ps1`)

Su Windows/PowerShell, la copertura dei test può essere misurata con:
```powershell
.\tool\run_coverage.ps1
```
Questo genera `coverage/lcov.info` per ulteriori analisi.
