# 🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | **[🇫🇷 Français](README.fr.md)** | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (anciennement *PokéVault*) est un premier tracker hors ligne pour Pokédex, Living Dex et Shiny Hunt, construit avec Flutter et Dart pour Android, Windows, Linux et Web, ainsi qu'une CLI native et une interface utilisateur de terminal.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Fonctionnalités

* **Gestion des Pokédex et des Dex vivants :** Gérez plusieurs Pokédex organisés dans des dossiers imbriqués pour n'importe quel jeu, région, génération ou défi personnalisé.
* **Suivi des formes et des types historiques :** Suivez les variantes régionales, les méga-évolutions, le Gigantamax, les différences de genre et les formes spéciales (Unown, Vivillon, Alcremie, etc.), avec des types historiques précis par génération dans les anciens Dex régionaux.
* **PC Vues de boîte et de liste :** Organisez les Pokémon dans une grille PC Box à 30 emplacements ou dans une vue de liste consultable avec édition de boîtes personnalisées par glisser-déposer et sélection de lots.
* **Chasses brillantes et guides de méthodes :** Suivez les chasses simultanées sur un tableau de bord multi-chasse avec compteurs de rencontres, calcul des cotes en temps réel, enregistrement des phases, minuteries compatibles AFK, méthodes filtrées par génération/édition et chasse étape par étape. guides.
* **Calculatrices et cartes de partage :** Calculez les taux de capture intergénérationnels (y compris *Legends : Arceus* et *Legends : Z-A*), les chaînes d'élevage Shiny en plusieurs étapes avec les chemins Idem/Baby, les recommandations légales de Poké Ball et les cartes de complétion Dex haute résolution exportables.
* **Suivi du jeu en direct (OCR et émulateur Lua) :** Suivez les rencontres et les captures. automatiquement à l'aide du tracker OCR de la fenêtre du bureau, du scanner OCR de la caméra mobile (plein écran, écran partagé et PiP) ou des scripts Lua de l'émulateur.
* **CLI, interface utilisateur du terminal et API locale en direct :** Contrôlez les Pokédex et les chasses depuis le terminal via `pkscope` (avec `--json`, REPL `shell` et l'exportation du classeur XLSX) ou `pkscope-tui` (4 visuels styles, prise en charge de la souris, sprites de pixels en option et 13 langues). Se connecte en direct à l'interface graphique du bureau en cours d'exécution via une API REST/WebSocket authentifiée ou directement via SQLite WAL en mode hors connexion.
* **Stockage hors ligne et synchronisation cloud :** Fonctionne à 100 % localement sur « pokedex.sqlite » et « user_data.sqlite » avec mises à jour incrémentielles de la base de données OTA, sauvegarde et récupération complètes SQLite/JSON/Dex sélectives et synchronisation facultative de Google Drive à l'aide d'un correctif au niveau du champ. fusion.
* **13 langues d'interface utilisateur et thèmes personnalisés :** Traduit en 13 langues d'interface utilisateur avec un sélecteur de langue d'espèce Pokémon indépendant (dans 9 langues officielles de la franchise) et des thèmes de couleurs clairs/foncés personnalisables.

## 📸 Captures d’écran

<!-- PKSCOPE:SCREENSHOTS:START -->

| Accueil & Dossiers | Vue Boîtes PC |
| :---: | :---: |
| ![Accueil & Dossiers](../docs/screenshots/fr/home.webp) | ![Vue Boîtes PC](../docs/screenshots/fr/dex_box.webp) |

| Détails du Pokémon | Tableau Multi-Chasses |
| :---: | :---: |
| ![Détails du Pokémon](../docs/screenshots/fr/pokemon_detail.webp) | ![Tableau Multi-Chasses](../docs/screenshots/fr/shiny_hunts_active.webp) |

| Scanner OCR en direct | Interface Terminal (pkscope-tui) |
| :---: | :---: |
| ![Scanner OCR en direct](../docs/screenshots/fr/ocr_scanner.webp) | ![Interface Terminal (pkscope-tui)](../docs/screenshots/fr/tui.webp) |

<details>
<summary>Plus de vues (Édition Boîte, Liste, Création Dex, Hub Chasses Shiny, Paramètres)</summary>

| Mode Édition & Actions par lot | Vue Liste |
| :---: | :---: |
| ![Mode Édition & Actions par lot](../docs/screenshots/fr/dex_edit.webp) | ![Vue Liste](../docs/screenshots/fr/dex_list.webp) |

| Création de Dex & Filtres | Hub Chasses Shiny |
| :---: | :---: |
| ![Création de Dex & Filtres](../docs/screenshots/fr/dex_creation.webp) | ![Hub Chasses Shiny](../docs/screenshots/fr/shiny_hunts_overview.webp) |

| Paramètres & Sync |
| :---: |
| ![Paramètres & Sync](../docs/screenshots/fr/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Les captures d'écran peuvent être régénérées dans les 13 langues à l'aide de `python tool/generate_screenshots.py`.

## 🔄 Note de migration (PokéVault → PKScope)

Avec le changement de nom de **PokéVault** en **PKScope**, l'ID du package Android a été déplacé vers `com.raptorclash.pkscope` (et `com.raptorclash.pkscope.dev` pour les versions de développement côte à côte). Parce qu'Android traite un nouvel ID d'application comme une application distincte :

1. PKScope s'installe proprement avec les anciennes versions de PokéVault sans écraser les données existantes.
2. Pour transférer des données locales manuellement, créez une sauvegarde SQLite ou JSON dans les paramètres de PokéVault et restaurez-la dans PKScope.
3. Google Drive Cloud Sync continue d'utiliser « pokevault_sync.json », de sorte que les sauvegardes cloud existantes restent compatibles entre les versions.

## 🚀 Commencer

### Prérequis
* [SDK Flutter](https://docs.flutter.dev/get-started/install) (canal stable)
* SDK Dart (fourni avec Flutter)
* Python 3.10+ (pour la génération de bases de données, la traduction et les scripts de capture d'écran)

### Configuration
1. Clonez le référentiel :
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installez les dépendances de l'espace de travail Dart & Flutter :
 ```bash
   flutter pub get
   ```
3. *(Facultatif)* Reconstruisez la base de données de référence `assets/db/pokedex.sqlite` :
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Passez `--skip-download` si les vidages Web locaux sont déjà présents.)*
4. Exécutez l'application :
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

## 🤝 Contribuer
Les lieux de rencontre manquants, les types historiques erronés ou les correctifs de Matching Ball sont toujours les bienvenus via des problèmes ou des demandes d'extraction. Pour les modifications de code, veuillez suivre le flux de travail du référentiel dans [`AGENTS.md`](../AGENTS.md) et assurez-vous que le test de flottement et l'analyse de flottement réussissent sans avertissement.

## 🙏 Crédits & Sources de Données
* [PokéAPI](https://pokeapi.co/): Données de base des Pokémon, noms d'espèces, formes et ressources artistiques.
* [Ressources de la Communauté Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Références pour l'ordre régional du Living Dex.
* [Guide des Balls Correspondantes](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Recommandations de Balls Correspondantes sélectionnées.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Formules de taux de capture et de reproduction.

## 📄 Licence
Sous licence [GNU General Public License v3.0 (GPL-3.0)](../LICENSE).

**Avertissement :** Pokémon et tous les noms associés sont des marques déposées de Nintendo, Creatures Inc. et GAME FREAK inc. PKScope est un projet de fans indépendant et non commercial et n'est pas affilié à Nintendo ni approuvé par celui-ci.
