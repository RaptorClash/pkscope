> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | **[🇫🇷 Français](README.fr.md)** | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="../assets/app_icon.png" width="96" alt="Logo PKScope" />

# PKScope

**Pokédex, Living Dex et tracker de chasse Shiny priorisant le hors-ligne** *(anciennement PokéVault)*<br />
Construit avec Flutter & Dart pour **Android, Windows, Linux et Web** — ainsi qu'une **CLI** et une **interface Terminal** natives.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Essayez l'application Web en direct</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Télécharger la dernière version</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Discussions de la communauté</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](../LICENSE)

<br />

<img src="../docs/demo_showcase.gif" width="800" alt="Présentation des fonctionnalités de PKScope" />

</div>

## ⚡ Pourquoi PKScope ?

| Capacité | PKScope | Traceurs Web typiques |
| :--- | :---: | :---: |
| **100% Hors-ligne (SQLite)** | ✅ Fonctionne partout sans internet | ❌ Nécessite un navigateur/serveur |
| **Pas de publicités, de paywalls ou de compte obligatoire** | ✅ Open Source (GPL-3.0) | ⚠️ Souvent financé par la publicité ou restreint |
| **OCR en direct & Suivi Lua Émulateur** | ✅ Caméra Desktop, Mobile & scripts Lua | ❌ Clic manuel uniquement |
| **Boîte PC 30 emplacements & types historiques** | ✅ Régional/formulaire/précis par génération | ⚠️ Listes de contrôle basiques |
| **Chasses Brillantes, Probabilités & Boules correspondantes** | ✅ Compteurs intégrés, phases & guides | ⚠️ Outils séparés requis |
| **CLI natif & UI Terminal** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ Non disponible |
| **13 UI + 9 langues espèces** | ✅ Sélection de langue indépendante | ⚠️ Généralement seulement en anglais |
| **Synchronisation Cloud optionnelle** | ✅ Fusion directe via Google Drive | ⚠️ Serveurs verrouillés par le fournisseur |

## 📥 Télécharger & Installer (Pour les utilisateurs)

Téléchargez les derniers binaires précompilés depuis **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — aucune compilation requise :

| Plateforme | Télécharger | Notes |
| :--- | :--- | :--- |
| **🌐 Application Web** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Accès instantané dans votre navigateur, aucune installation nécessaire |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Télécharger et installer l'APK directement sur Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Extraire et exécuter `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Rendre AppImage exécutable (`chmod +x`) et lancer |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Bundles Windows `.zip` et Linux `.tar.gz` autonomes |

## ✨ Fonctionnalités

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Captures d’écran

<!-- PKSCOPE:SCREENSHOTS:START -->

| Accueil & Dossiers | Vue Boîtes PC (30 emplacements) |
| :---: | :---: |
| ![Accueil & Dossiers](../docs/screenshots/fr/home.webp) | ![Vue Boîtes PC (30 emplacements)](../docs/screenshots/fr/dex_box.webp) |

| Détails & Poké Balls adaptées | Suivi des Chasses Shiny |
| :---: | :---: |
| ![Détails & Poké Balls adaptées](../docs/screenshots/fr/pokemon_detail.webp) | ![Suivi des Chasses Shiny](../docs/screenshots/fr/shiny_hunts_overview.webp) |

| Tracker OCR Bureau (Windows / Linux) | Scanner OCR Caméra Mobile (Android) |
| :---: | :---: |
| ![Tracker OCR Bureau (Windows / Linux)](../docs/screenshots/fr/ocr_desktop.webp) | ![Scanner OCR Caméra Mobile (Android)](../docs/screenshots/fr/ocr_scanner.webp) |

<details>
<summary>Plus de vues (Édition Boîte, Gestion Boîtes, Liste, Création Dex, Nouvelle Chasse, Multi-Chasses, Terminal UI, Paramètres)</summary>

| Édition & Sélection par lot | Gestion des Boîtes & Grille |
| :---: | :---: |
| ![Édition & Sélection par lot](../docs/screenshots/fr/dex_edit.webp) | ![Gestion des Boîtes & Grille](../docs/screenshots/fr/box_manage.webp) |

| Vue Liste | Création de Dex & Filtres |
| :---: | :---: |
| ![Vue Liste](../docs/screenshots/fr/dex_list.webp) | ![Création de Dex & Filtres](../docs/screenshots/fr/dex_creation.webp) |

| Nouvelle Chasse Shiny | Tableau Multi-Chasses |
| :---: | :---: |
| ![Nouvelle Chasse Shiny](../docs/screenshots/fr/shiny_hunt_create.webp) | ![Tableau Multi-Chasses](../docs/screenshots/fr/shiny_hunts_active.webp) |

| Interface Terminal (pkscope-tui) | Paramètres & Sync |
| :---: | :---: |
| ![Interface Terminal (pkscope-tui)](../docs/screenshots/fr/tui.webp) | ![Paramètres & Sync](../docs/screenshots/fr/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Les captures d'écran peuvent être régénérées dans les 13 langues en utilisant `python tool/generate_screenshots.py`.

## 🚀 Commencer (Pour les développeurs)

### Prérequis
* [SDK Flutter](https://docs.flutter.dev/get-started/install) (canal stable)
* SDK Dart (fourni avec Flutter)
* Python 3.10+ (pour la génération de bases de données, la traduction et les scripts de capture d'écran)

### Configuration
1. Clone du dépôt :
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installation des dépendances :
   ```bash
   flutter pub get
   ```
3. *(Optionnel)* Reconstruction de la base de données de référence `assets/db/pokedex.sqlite` incluse (`--skip-download` réutilise les dumps web locaux existants) :
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Lancement de l'application :
   ```bash
   flutter run
   ```

## 🛠️ Construire l'application

**Android (APK — Production et développement côte à côte) :**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows/Linux/Web :**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Image d'application Linux :**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**Binaires CLI et TUI :**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.fr.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.fr.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.fr.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.fr.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Contribution
Les lieux de rencontre manquants, les corrections de type historiques, les corrections de Matching Ball et les améliorations de traduction sont les bienvenus via Issues, Pull Requests ou [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — aucune compétence en programmation n'est requise pour les rapports de données ou de traduction !

* Lisez le [Guide de contribution (`CONTRIBUTING.md`)](../CONTRIBUTING.md) pour commencer.
* Les contributions de code suivent [`AGENTS.md`](../AGENTS.md) avec des vérifications `flutter test` et `flutter analyze` réussies.
* La participation de la communauté est régie par notre [Code de conduite (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Veuillez signaler les problèmes de sécurité en privé comme décrit dans [`SECURITY.md`](../SECURITY.md).

## 🙏 Crédits & Sources de Données
* [PokéAPI](https://pokeapi.co/): Données de base des Pokémon, noms d'espèces, formes et ressources artistiques.
* [Ressources de la Communauté Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Références pour l'ordre régional du Living Dex.
* [Guide des Balls Correspondantes](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Recommandations de Balls Correspondantes sélectionnées.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Formules de taux de capture et de reproduction.

## 📄 Licence
Sous licence [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).

**Avertissement :** Pokémon et tous les noms associés sont des marques déposées de Nintendo, Creatures Inc. et GAME FREAK inc. PKScope est un projet de fans indépendant et non commercial et n'est pas affilié à Nintendo ni approuvé par celui-ci.
