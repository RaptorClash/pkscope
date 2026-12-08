# 🛠️ Outils de développement et de maintenance PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | **[🇫🇷 Français](README.fr.md)** | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Ce répertoire contient des scripts utilitaires et des outils d'automatisation pour le développement, la mesure de la couverture des tests, les pipelines de données hors ligne, la localisation, la génération de notes de version et la gestion des versions.

---

## 📌 Présentation de l'outil

| Script/Outil | Langue | Description |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Python3 | Gestion automatisée des versions et des numéros de build pour les versions « pubspec.yaml » et Git. |
| [`test_bump_version.py`](../test_bump_version.py) | Python3 | Suite de tests unitaires pour `bump_version.py` (validation SemVer, correspondance d'expressions régulières, indicateurs CLI). |
| [`translate_all.py`](../translate_all.py) | Python3 | Pipeline de traduction multimoteur automatisé pour les chaînes d'interface utilisateur, les classes d'argot et la documentation dans « locales/ ». |
| [`translate_release_notes.py`](../translate_release_notes.py) | Python3 | Génère des notes de version GitHub dans les 13 langues formatées dans des listes déroulantes `<details>` propres et pliables. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Exécute des tests avec la couverture de code activée et génère un rapport LCOV. |
| [`data_pipeline/`](../data_pipeline/locales/README.fr.md) | Python3 | Scrapers, importations JSON et pipeline de compilation SQLite pour « pokedex.sqlite ». |

---

## 🌐 Pipeline de traduction automatisée (`translate_all.py`)

Le script `translate_all.py` synchronise et traduit toutes les chaînes d'application (`lib/i18n/strings_*.i18n.json`), génère le registre du langage Dart (`lib/i18n/lingual_registry.g.dart`), compile les classes Slang et traduit la documentation markdown en sous-répertoires `locales/` structurés.

### Principales fonctionnalités :
* **Cascade multi-moteurs gratuite** : revient automatiquement sur Bing $\rightarrow$ Google $\rightarrow$ MyMemory sans nécessiter de clés API payantes.
* **Prise en charge facultative de DeepL** : lorsque la variable d'environnement `DEEPL_API_KEY` est configurée, DeepL est utilisé comme moteur principal.
* **Protection de la syntaxe et des espaces réservés** : en toute sécurité masque les paramètres d'argot (`{name}`, `{count}`), les blocs pluriels ICU (`{count, plural, ...}`) et les nouvelles lignes (`\n`) afin que les API de traduction ne corrompent pas l'interpolation d'exécution.
* **Cache MD5 avec anti-empoisonnement** : conserve les traductions dans `tool/.translation_cache.json`. Les textes sources ayant échoué/inchangés ne sont jamais mis en cache en tant que traductions cibles valides.
* **Request Batching** : regroupe les chaînes en morceaux (par défaut : 30) séparés par des délimiteurs pour minimiser les requêtes HTTP et éviter les limites de débit (HTTP 429).
* **Langue source flexible et détection automatique (`--source-lang`)** : prend en charge la traduction de l'anglais ou de l'allemand et détecte automatiquement (`auto`) si l'anglais ou l'allemand a été modifié plus récemment.
* **Markdown Link & Navigation Rewriting** : ajuste automatiquement les liens relatifs entre les sous-répertoires `locales/` et les dossiers parents, et crée les meilleurs sélecteurs de langue de navigation.

### Commandes CLI courantes :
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

### Tests unitaires de pipeline :
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Générateur de notes de version multilingues (`translate_release_notes.py`)

Le script `translate_release_notes.py` traduit les brouillons de notes de version dans les 13 langues prises en charge et les structure dans des listes déroulantes GitHub compactes et pliables `<details><summary>` :
- Titre en haut (`# PKScope v...`)
- Liste propre des 13 langues visibles en même temps avec des icônes de drapeau
- 100 % compatible avec le programme de mise à jour intégré à l'application de PKScope (`UpdateHelper.filterReleaseNotes`)

### Utilisation :
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Tests :
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Outil de mise à jour de version (`bump_version.py`)

Le script `bump_version.py` lit et met à jour la version de l'application dans `pubspec.yaml` en respectant la [Version Sémantique (SemVer)](https://semver.org/), tout en incrémentant automatiquement le numéro de build interne de Flutter (`+<build>`).

### 1. Exécution à blanc / Aperçu (`--dry-run`)
Inspecte la version actuelle et affiche les changements prévus sans modifier aucun fichier :
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Mise à jour de version (Incrémentation automatique du numéro de build)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Spécifier un numéro de build personnalisé (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Créer automatiquement un commit Git et un tag (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Exécuter les tests unitaires pour l'outil de mise à jour
```bash
python tool/test_bump_version.py
```

---

## 📊 Couverture du code (`run_coverage.ps1`)

Sous Windows/PowerShell, la couverture des tests peut être mesurée avec :
```powershell
.\tool\run_coverage.ps1
```
Cela génère `coverage/lcov.info` pour une analyse ultérieure.
