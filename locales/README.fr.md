# 🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | **[🇫🇷 Français](README.fr.md)** | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (anciennement *PokéVault*) est un premier tracker hors ligne pour Pokédex, Living Dex et Shiny Hunt, construit avec Flutter et Dart pour Android, Windows, Linux et Web, ainsi qu'une CLI native et une interface utilisateur de terminal.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Fonctionnalités

* **Gestion des Pokédex et Living Dex :** Organisation multi-Dex dans des dossiers imbriqués pour des jeux individuels, des régions, des générations ou des défis personnalisés.
* **Suivi des formulaires et des types historiques :** Prise en charge des variantes régionales, Mega Evolutions, Gigantamax, des différences de genre et des formes spéciales (Unown, Vivillon, Alcremie, etc.), y compris les types historiques précis par génération dans les anciens Dex régionaux.
* **PC Box & Vues de liste :** Grille PC Box interactive à 30 emplacements et vue de liste consultable avec édition de boîtes personnalisées par glisser-déposer et sélection de lots.
* **Chasses brillantes et guides de méthodes :** Tableau de bord de chasses multiples avec compteurs de rencontres, calcul des cotes en temps réel, enregistrement des phases, minuteries compatibles AFK, méthodes filtrées par génération/édition et guides de chasse étape par étape.
* **Calculatrices et partage Cartes :** Calculateur de taux de capture intergénérationnel (y compris *Legends : Arceus* et *Legends : Z-A*), chaînes d'élevage Shiny en plusieurs étapes avec chemins Idem/Baby, recommandations légales de Poké Ball et cartes de partage de complétion Dex haute résolution.
* **Suivi du jeu en direct (OCR et émulateur Lua) :** Détection automatique des rencontres et des captures via Desktop Window OCR, le scanner OCR de la caméra mobile (plein écran, écran partagé et PiP), et scripts d'émulateur Lua.
* **CLI, interface utilisateur du terminal et API locale en direct :** Automatisation complète du terminal via `pkscope` (`--json`, REPL `shell`, exportation de classeur XLSX) et `pkscope-tui` (4 styles visuels, prise en charge de la souris, sprites de pixels en option et 13 langues), connectés soit en direct via une API REST/WebSocket authentifiée, soit directement à SQLite WAL en mode hors connexion.
* **Stockage hors ligne et synchronisation cloud :** Stockage local dans `pokedex.sqlite` et `user_data.sqlite` avec mises à jour incrémentielles de la base de données OTA, sauvegarde et récupération complètes SQLite/JSON/Dex sélectives et synchronisation facultative de Google Drive à l'aide de la fusion de correctifs au niveau du champ.
* **13 langues d'interface utilisateur et thèmes personnalisés :** Localisation complète dans 13 interfaces utilisateur langues, un sélecteur de langue indépendant des espèces de Pokémon dans 9 langues officielles de la franchise et des thèmes de couleurs clairs/foncés personnalisables.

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

> Les captures d'écran peuvent être régénérées dans les 13 langues à l'aide de `python tool/generate_screenshots.py`.

## 🚀 Commencer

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
3. *(Optionnel)* Reconstruction de la base de données de référence incluse `assets/db/pokedex.sqlite` (`--skip-download` réutilise les dumps web locaux existants) :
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Architecture et documentation
* [Guide d'architecture (`ARCHITECTURE.md`)](ARCHITECTURE.fr.md) : gestion de l'état (fournisseur), persistance et migrations SQLite, synchronisation de fusion de correctifs Google Drive et portes de qualité.
* [Guide CLI, TUI et API locale en direct (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md) : modèle de sécurité, commandes CLI (`pkscope`), navigation et styles TUI (`pkscope-tui`) et points de terminaison REST/WebSocket.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md) : Connexion des scripts mGBA / BizHawk / DeSmuME à PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.fr.md) : flux à 3 branches (`main`, `release/*`, `feature/*`), vérifications CI et artefacts de version multiplateforme.
* [Pipeline du générateur de base de données (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.fr.md) : analyse PokéAPI hors ligne, scrapers, index et validation SQLite.
* [Outils de développement et de publication (`tool/README.md`)](../tool/locales/README.fr.md) : changement de version (`bump_version.py`), synchronisation de traduction (`translate_all.py`) et automatisation des captures d'écran (`generate_screenshots.py`).

## 🤝 Contribution
Les emplacements d'apparition manquants, les corrections de types historiques et les corrections de la Poké Ball correspondante sont les bienvenus via Issues ou Pull Requests. Les contributions de code suivent le flux de travail décrit dans [`AGENTS.md`](../AGENTS.md) avec succès des vérifications `flutter test` et `flutter analyze`.

## 🙏 Crédits & Sources de Données
* [PokéAPI](https://pokeapi.co/): Données de base des Pokémon, noms d'espèces, formes et ressources artistiques.
* [Ressources de la Communauté Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Références pour l'ordre régional du Living Dex.
* [Guide des Balls Correspondantes](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Recommandations de Balls Correspondantes sélectionnées.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Formules de taux de capture et de reproduction.

## 📄 Licence
Sous licence [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).

**Avertissement :** Pokémon et tous les noms associés sont des marques déposées de Nintendo, Creatures Inc. et GAME FREAK inc. PKScope est un projet de fans indépendant et non commercial et n'est pas affilié à Nintendo ni approuvé par celui-ci.
