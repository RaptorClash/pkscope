> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | **[🇮🇹 Italiano](README.it.md)** | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="../assets/app_icon.png" width="96" alt="Logo PKScope" />

# PKScope

**Pokédex offline-first, Living Dex e tracker per la Shiny Hunt** *(precedentemente PokéVault)*<br />
Costruito con Flutter & Dart per **Android, Windows, Linux e Web** — oltre a un **CLI** nativo e **Terminal UI**.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Prova l'app web live</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Scarica l'ultima versione</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Discussioni della community</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](../LICENSE)

<br />

<img src="../docs/demo_showcase.gif" width="800" alt="Showcase delle funzionalità di PKScope" />

</div>

## ⚡ Perché PKScope?

| Capacità | PKScope | Tracker Web Tipici |
| :--- | :---: | :---: |
| **100% Offline-First (SQLite)** | ✅ Funziona ovunque senza internet | ❌ Richiede browser/server |
| **Nessuna pubblicità, paywall o account obbligatorio** | ✅ Open Source (GPL-3.0) | ⚠️ Spesso supportato da pubblicità o bloccato |
| **OCR live & Tracking Lua emulatore** | ✅ Desktop, fotocamera mobile e script Lua | ❌ Solo clic manuali |
| **30 Slot PC Box & Tipi Storici** | ✅ Regionale/modello/gen accurato | ⚠️ Checklist di base |
| **Shiny Hunts, Probabilità & Palline corrispondenti** | ✅ Contatori integrati, fasi & guide | ⚠️ Strumenti separati necessari |
| **CLI nativo & Terminal UI** | ✅ `pkscope` CLI & `pkscope-tui` | ❌ Non disponibile |
| **13 UI + 9 lingue per specie** | ✅ Selezione lingua indipendente | ⚠️ Solitamente solo inglese |
| **Sincronizzazione Cloud opzionale** | ✅ Fusione patch diretta Google Drive | ⚠️ Server vincolati al fornitore |

## 📥 Scarica e Installa (Per Utenti)

Prendi gli ultimi binari precompilati da **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — nessuna compilazione necessaria:

| Piattaforma | Download | Note |
| :--- | :--- | :--- |
| **🌐 Web App** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Accesso immediato nel browser, nessuna installazione necessaria |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Scarica e installa direttamente l'APK su Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Estrai e avvia `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Rendi eseguibile l'AppImage (`chmod +x`) e avviala |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Bundle standalone per Windows `.zip` e Linux `.tar.gz` |

## ✨Caratteristiche

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Schermate

<!-- PKSCOPE:SCREENSHOTS:START -->

| Home e Cartelle | Vista Box PC (30 slot) |
| :---: | :---: |
| ![Home e Cartelle](../docs/screenshots/it/home.webp) | ![Vista Box PC (30 slot)](../docs/screenshots/it/dex_box.webp) |

| Dettagli & Poké Ball abbinate | Tracker Caccia Shiny |
| :---: | :---: |
| ![Dettagli & Poké Ball abbinate](../docs/screenshots/it/pokemon_detail.webp) | ![Tracker Caccia Shiny](../docs/screenshots/it/shiny_hunts_overview.webp) |

| Tracker OCR Desktop (Windows / Linux) | Scanner OCR Fotocamera Mobile (Android) |
| :---: | :---: |
| ![Tracker OCR Desktop (Windows / Linux)](../docs/screenshots/it/ocr_desktop.webp) | ![Scanner OCR Fotocamera Mobile (Android)](../docs/screenshots/it/ocr_scanner.webp) |

<details>
<summary>Altre viste (Modifica Box, Gestione Box, Lista, Crea Dex, Nuova Caccia, Multi-Caccia, Terminal UI, Impostazioni)</summary>

| Modifica Box & Selezione | Gestione Box & Griglia |
| :---: | :---: |
| ![Modifica Box & Selezione](../docs/screenshots/it/dex_edit.webp) | ![Gestione Box & Griglia](../docs/screenshots/it/box_manage.webp) |

| Vista Lista | Creazione Dex e Filtri |
| :---: | :---: |
| ![Vista Lista](../docs/screenshots/it/dex_list.webp) | ![Creazione Dex e Filtri](../docs/screenshots/it/dex_creation.webp) |

| Nuova Caccia Shiny | Dashboard Multi-Caccia |
| :---: | :---: |
| ![Nuova Caccia Shiny](../docs/screenshots/it/shiny_hunt_create.webp) | ![Dashboard Multi-Caccia](../docs/screenshots/it/shiny_hunts_active.webp) |

| Interfaccia Terminale (pkscope-tui) | Impostazioni e Sincronizzazione |
| :---: | :---: |
| ![Interfaccia Terminale (pkscope-tui)](../docs/screenshots/it/tui.webp) | ![Impostazioni e Sincronizzazione](../docs/screenshots/it/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Gli screenshot possono essere rigenerati in tutte e 13 le lingue usando `python tool/generate_screenshots.py`.

## 🚀 Iniziare (Per Sviluppatori)

### Prerequisiti
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canale stabile)
* Dart SDK (in bundle con Flutter)
* Python 3.10+ (per generazione di database, traduzione e script di screenshot)

### Configurazione
1. Clone del repository:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installazione delle dipendenze:
   ```bash
   flutter pub get
   ```
3. *(Opzionale)* Ricostruzione del database di riferimento `assets/db/pokedex.sqlite` incluso (`--skip-download` riutilizza i dump web locali esistenti):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Avvio dell'app:
   ```bash
   flutter run
   ```

## 🛠️ Costruire l'App

**Android (APK — Produzione e sviluppo affiancato):**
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

**Immagine dell'app Linux:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**Binari CLI e TUI:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.it.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.it.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.it.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.it.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Contribuire
Le posizioni degli incontri mancanti, le correzioni di tipo storico, le correzioni delle Ball corrispondenti e i miglioramenti delle traduzioni sono benvenuti tramite Issues, Pull Requests o [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) — non è richiesta alcuna programmazione per i report sui dati o sulle traduzioni!

* Leggi la [Guida alla Contribuzione (`CONTRIBUTING.md`)](../CONTRIBUTING.md) per iniziare.
* I contributi al codice seguono [`AGENTS.md`](../AGENTS.md) con superamento dei controlli `flutter test` e `flutter analyze` .
* La partecipazione della comunità è disciplinata dal nostro [Codice di Condotta (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Si prega di segnalare i problemi di sicurezza in privato come descritto in [`SECURITY.md`](../SECURITY.md).

## 🙏 Crediti e fonti dati
* [PokéAPI](https://pokeapi.co/): dati base dei Pokémon, nomi di specie, moduli e risorse artistiche.
* [Risorse della comunità Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Vita regionale Riferimenti ordine Dex.
* [Guida alle palline abbinate](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Palla abbinata curata raccomandazioni.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): tasso di cattura e formule meccaniche di allevamento.

## 📄 Licenza
Concesso in licenza sotto la [GNU General Public License v3.0 (GPL-3.0)](../LICENZA).

**Disclaimer:** Pokémon e tutti i nomi correlati sono marchi di Nintendo, Creatures Inc. e GAME FREAK inc. PKScope è un progetto fan indipendente e non commerciale e non è affiliato o approvato da Nintendo.
