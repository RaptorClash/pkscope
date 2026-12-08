# 🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | **[🇮🇹 Italiano](README.it.md)** | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (precedentemente *PokéVault*) è un tracker Pokédex, Living Dex e Shiny Hunt offline-first realizzato con Flutter e Dart per Android, Windows, Linux e Web, insieme a una CLI nativa e un'interfaccia utente del terminale.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨Caratteristiche

* **Gestione Pokédex e Living Dex:** Organizzazione Multi-Dex all'interno di cartelle nidificate per singoli giochi, regioni, generazioni o sfide personalizzate.
* **Tracciamento moduli e tipi storici:** Supporto per varianti regionali, megaevoluzioni, Gigantamax, differenze di genere e forme speciali (Unown, Vivillon, Alcremie, ecc.), inclusi tipi storici accurati per generazione nei vecchi Dex regionali.
* **PC Box e visualizzazioni elenco:** Griglia interattiva PC Box da 30 slot e visualizzazione elenco ricercabile con modifica di caselle personalizzate tramite trascinamento e selezione batch.
* **Cacce brillanti e guide ai metodi:** Dashboard di caccia multipla con contatori di incontri, calcolo delle quote in tempo reale, registrazione delle fasi, timer AFK, metodi filtrati per generazione/edizione e guide di caccia passo passo.
* **Calcolatori e schede condivise:** Calcolatore del tasso di cattura di diverse generazioni (inclusi *Legends: Arceus* e *Legends: Z-A*), catene di allevamento Shiny multi-step con percorsi Ditto/Baby, raccomandazioni legali per Poké Ball e schede condivise di completamento Dex ad alta risoluzione.
* **Tracciamento del gioco dal vivo (OCR e emulatore Lua):** Rilevamento automatico di incontri e catture tramite OCR della finestra del desktop, lo scanner OCR della fotocamera mobile (schermo intero, schermo diviso e PiP) e script Lua dell'emulatore.
* **CLI, interfaccia utente terminale e API live locale:** Automazione completa del terminale tramite `pkscope` (`--json`, REPL `shell`, esportazione cartella di lavoro XLSX) e `pkscope-tui` (4 stili visivi, supporto mouse, pixel opzionale sprite e 13 lingue), connessi in tempo reale tramite un'API REST/WebSocket autenticata o direttamente a SQLite WAL quando offline.
* **Prima archiviazione offline e sincronizzazione cloud:** Archiviazione locale in `pokedex.sqlite` e `user_data.sqlite` con aggiornamenti incrementali del database OTA, backup e ripristino completo SQLite/JSON/Dex selettivo e sincronizzazione opzionale di Google Drive utilizzando patch a livello di campo merging.
* **13 lingue dell'interfaccia utente e temi personalizzati:** Localizzazione completa in 13 lingue dell'interfaccia utente, un selettore linguistico indipendente delle specie Pokémon in 9 lingue ufficiali del franchise e temi di colore Chiaro/Scuro personalizzabili.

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

> Gli screenshot possono essere rigenerati in tutte le 13 lingue utilizzando `python tool/generate_screenshots.py`.

## 🚀 Per iniziare

### Prerequisiti
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canale stabile)
* Dart SDK (in bundle con Flutter)
* Python 3.10+ (per generazione di database, traduzione e script di screenshot)

### Impostazione
1. Clone del repository:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installazione delle dipendenze:
 ```bash
   flutter pub get
   ```
3. *(Facoltativo)* Ricostruzione del database di riferimento `assets/db/pokedex.sqlite` in bundle (`--skip-download` riutilizza i dump Web locali esistenti):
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

## 📚 Architettura e documentazione
* [Guida all'architettura (`ARCHITECTURE.md`)](ARCHITECTURE.it.md): gestione dello stato (provider), persistenza e migrazioni SQLite, sincronizzazione dell'unione delle patch di Google Drive e controlli di qualità.
* [CLI, TUI e guida all'API live locale (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): modello di sicurezza, comandi CLI (`pkscope`), navigazione e stili TUI (`pkscope-tui`) ed endpoint REST/WebSocket.
* [Guida al tracker dell'emulatore Lua (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connessione degli script mGBA / BizHawk / DeSmuME a PKScope.
* [Git Workflow e Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.it.md): 3 rami flusso (`main`, `release/*`, `feature/*`), controlli CI e artefatti di rilascio multipiattaforma.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.it.md): analisi PokéAPI offline, scraper, indici, e convalida SQLite.
* [Strumenti di sviluppo e rilascio (`tool/README.md`)](../tool/locales/README.it.md): bumping della versione (`bump_version.py`), sincronizzazione della traduzione (`translate_all.py`) e automazione degli screenshot (`generate_screenshots.py`).

## 🤝 Contribuire a
Posizioni di incontri mancanti, correzioni di tipi storici e correzioni di Matching Ball sono benvenuti tramite Problemi o Richieste di pull. I contributi al codice seguono il flusso di lavoro in [`AGENTS.md`](../AGENTS.md) con il superamento dei controlli `flutter test` e `flutter analyze`.

## 🙏 Crediti e fonti dati
* [PokéAPI](https://pokeapi.co/): dati base dei Pokémon, nomi di specie, moduli e risorse artistiche.
* [Risorse della comunità Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Vita regionale Riferimenti ordine Dex.
* [Guida alle palline abbinate](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Palla abbinata curata raccomandazioni.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): tasso di cattura e formule meccaniche di allevamento.

## 📄 Licenza
Concesso in licenza sotto la [GNU General Public License v3.0 (GPL-3.0)](../LICENZA).

**Disclaimer:** Pokémon e tutti i nomi correlati sono marchi di Nintendo, Creatures Inc. e GAME FREAK inc. PKScope è un progetto fan indipendente e non commerciale e non è affiliato o approvato da Nintendo.
