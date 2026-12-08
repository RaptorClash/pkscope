# 🟣PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | **[🇮🇹 Italiano](README.it.md)** | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (precedentemente *PokéVault*) è un tracker Pokédex, Living Dex e Shiny Hunt offline-first realizzato con Flutter e Dart per Android, Windows, Linux e Web, insieme a una CLI nativa e un'interfaccia utente del terminale.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨Caratteristiche

* **Gestione Pokédex e Living Dex:** Mantieni più Pokédex organizzati in cartelle nidificate per qualsiasi gioco, regione, generazione o sfida personalizzata.
* **Tracciamento di forme e tipi storici:** Tieni traccia di varianti regionali, megaevoluzioni, Gigantamax, differenze di genere e forme speciali (Unown, Vivillon, Alcremie, ecc.), con tipi storici accurati per generazione nelle regioni più vecchie Dexes.
* **PC Box e visualizzazioni elenco:** Organizza i Pokémon in una griglia PC Box da 30 slot o in una visualizzazione elenco ricercabile con modifica di caselle personalizzate tramite trascinamento e selezione batch.
* **Cacce brillanti e guide ai metodi:** Tieni traccia delle cacce simultanee su un dashboard multi-caccia con contatori degli incontri, calcolo delle quote in tempo reale, registrazione delle fasi, timer AFK-aware, metodi filtrati per generazione/edizione e guide di caccia passo dopo passo.
* **Calcolatrici e schede condivise:** Calcola i tassi di cattura di generazioni diverse (incluse *Legends: Arceus* e *Legends: Z-A*), catene di allevamento Shiny multi-step con percorsi Ditto/Baby, consigli legali sulla Poké Ball e carte di completamento Dex esportabili ad alta risoluzione.
* **Monitoraggio del gioco dal vivo (OCR ed emulatore Lua):** Tieni traccia automaticamente di incontri e catture utilizzando il tracker OCR della finestra del desktop, lo scanner OCR della fotocamera mobile (schermo intero, schermo diviso e PiP) o gli script Lua dell'emulatore.
* **CLI, interfaccia utente del terminale e API live locale:** Controlla i Pokédex e le cacce dal terminale tramite `pkscope` (con `--json`, REPL "shell" e esportazione di cartelle di lavoro XLSX) o "pkscope-tui" (4 stili visivi, supporto per mouse, pixel sprite opzionali e 13 lingue). Si connette in tempo reale alla GUI desktop in esecuzione tramite un'API REST/WebSocket autenticata o direttamente tramite SQLite WAL quando offline.
* **Prima archiviazione offline e sincronizzazione cloud:** Funziona al 100% localmente su "pokedex.sqlite" e "user_data.sqlite" con aggiornamenti incrementali del database OTA, backup e ripristino completi SQLite/JSON/Dex selettivo e sincronizzazione opzionale di Google Drive utilizzando patch a livello di campo merging.
* **13 lingue dell'interfaccia utente e temi personalizzati:** Tradotto in 13 lingue dell'interfaccia utente con un selettore della lingua delle specie Pokémon indipendente (tra 9 lingue ufficiali del franchise) e temi di colore Chiaro/Scuro personalizzabili.

## 📸 Schermate

<!-- PKSCOPE:SCREENSHOTS:START -->

| Home e Cartelle | Vista Box PC |
| :---: | :---: |
| ![Home e Cartelle](../docs/screenshots/it/home.webp) | ![Vista Box PC](../docs/screenshots/it/dex_box.webp) |

| Dettagli Pokémon | Dashboard Multi-Caccia |
| :---: | :---: |
| ![Dettagli Pokémon](../docs/screenshots/it/pokemon_detail.webp) | ![Dashboard Multi-Caccia](../docs/screenshots/it/shiny_hunts_active.webp) |

| Scanner OCR Live | Interfaccia Terminale (pkscope-tui) |
| :---: | :---: |
| ![Scanner OCR Live](../docs/screenshots/it/ocr_scanner.webp) | ![Interfaccia Terminale (pkscope-tui)](../docs/screenshots/it/tui.webp) |

<details>
<summary>Altre viste (Modifica Box, Lista, Creazione Dex, Hub Caccia Shiny, Impostazioni)</summary>

| Modifica Box e Azioni Batch | Vista Lista |
| :---: | :---: |
| ![Modifica Box e Azioni Batch](../docs/screenshots/it/dex_edit.webp) | ![Vista Lista](../docs/screenshots/it/dex_list.webp) |

| Creazione Dex e Filtri | Hub Caccia Shiny |
| :---: | :---: |
| ![Creazione Dex e Filtri](../docs/screenshots/it/dex_creation.webp) | ![Hub Caccia Shiny](../docs/screenshots/it/shiny_hunts_overview.webp) |

| Impostazioni e Sincronizzazione |
| :---: |
| ![Impostazioni e Sincronizzazione](../docs/screenshots/it/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Gli screenshot possono essere rigenerati in tutte e 13 le lingue usando `python tool/generate_screenshots.py`.

## 🔄 Nota sulla migrazione (PokéVault → PKScope)

Con la ridenominazione da **PokéVault** a **PKScope**, l'ID del pacchetto Android è stato spostato in "com.raptorclash.pkscope" (e "com.raptorclash.pkscope.dev" per build di sviluppo affiancate). Poiché Android tratta un nuovo ID applicazione come un'app separata:

1. PKScope si installa in modo pulito insieme alle versioni precedenti di PokéVault senza sovrascrivere i dati esistenti.
2. Per trasferire manualmente i dati locali, crea un backup SQLite o JSON nelle Impostazioni PokéVault e ripristinalo all'interno di PKScope.
3. Google Drive Cloud Sync continua a utilizzare "pokevault_sync.json", quindi i backup cloud esistenti rimangono compatibili tra le versioni.

## 🚀 Per iniziare

### Prerequisiti
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canale stabile)
* Dart SDK (in bundle con Flutter)
* Python 3.10+ (per generazione di database, traduzione e script di screenshot)

### Impostazione
1. Clona il repository:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Installa le dipendenze dell'area di lavoro Dart & Flutter:
 ```bash
   flutter pub get
   ```
3. *(Facoltativo)* Ricostruisci il database di riferimento `assets/db/pokedex.sqlite` in bundle:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Passa `--skip-download` se sono già presenti dump web locali.)*
4. Esegui l'app:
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Architettura e documentazione
* [Guida all'architettura (`ARCHITECTURE.md`)](ARCHITECTURE.it.md): gestione dello stato (provider), persistenza e migrazioni SQLite, sincronizzazione patch-merge di Google Drive e controlli di qualità.
* [CLI, TUI e guida API live locale (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): modello di sicurezza, comandi CLI (`pkscope`), navigazione e stili TUI (`pkscope-tui`) ed endpoint REST/WebSocket.
* [Guida al tracker dell'emulatore Lua (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): connessione degli script mGBA/BizHawk/DeSmuME a PKScope.
* [Flusso di lavoro Git e pipeline di rilascio (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.it.md): flusso a 3 rami (`main`, `release/*`, `feature/*`), controlli CI e artefatti di rilascio multipiattaforma.
* [Pipeline del generatore di database (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.it.md): analisi PokéAPI offline, scraper, indici e convalida SQLite.
* [Strumenti per sviluppatori e rilascio (`tool/README.md`)](../tool/locales/README.it.md): bumping della versione (`bump_version.py`), sincronizzazione della traduzione (`translate_all.py`) e automazione degli screenshot (`generate_screenshots.py`).

## 🤝 Contributing
Posizioni di incontri mancanti, tipi storici errati o correzioni di Matching Ball sono sempre benvenuti tramite Problemi o Richieste di pull. Per le modifiche al codice, segui il flusso di lavoro del repository in [`AGENTS.md`](../AGENTS.md) e assicurati che `flutter test` e `flutter analyze` passino senza avvisi.

## 🙏 Crediti e fonti dati
* [PokéAPI](https://pokeapi.co/): dati base dei Pokémon, nomi di specie, moduli e risorse artistiche.
* [Risorse della comunità Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Vita regionale Riferimenti ordine Dex.
* [Guida alle palline abbinate](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Palla abbinata curata raccomandazioni.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): tasso di cattura e formule meccaniche di allevamento.

## 📄 Licenza
Concesso in licenza sotto la [GNU General Public License v3.0 (GPL-3.0)](../LICENZA).

**Disclaimer:** Pokémon e tutti i nomi correlati sono marchi di Nintendo, Creatures Inc. e GAME FREAK inc. PKScope è un progetto fan indipendente e non commerciale e non è affiliato o approvato da Nintendo.
