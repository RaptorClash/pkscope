> 🌐 **Language / Sprache:** [🇬🇧 English](Home) | **🇩🇪 Deutsch**

# 🟣 Willkommen im PKScope-Wiki

**PKScope** (ehemals *PokéVault*) ist ein Offline-First-**Pokédex-, Living-Dex- und Shiny-Hunt-Tracker**, entwickelt mit Flutter und Dart für **Android, Windows, Linux und Web**, ergänzt durch eine native **CLI** (`pkscope`) und eine **Terminal-UI** (`pkscope-tui`).

| Startseite & Verschachtelte Ordner | PC-Box-Ansicht (30 Slots) |
| :---: | :---: |
| ![Startseite & Verschachtelte Ordner](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/home.webp) | ![PC-Box-Ansicht (30 Slots)](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/dex_box.webp) |

---

## ✨ Was PKScope bietet

* **Multi-Dex & Verschachtelte Ordner:** Organisiere Living Dexes, Regional-Dexes, Form-Dexes und eigene Challenges in beliebig verschachtelten Ordnern.
* **30-Slot-PC-Box & Listenansicht:** Drag-and-Drop-Bearbeitung, Mehrfachauswahl, anpassbare Box-Raster und generationsgenaue historische Typen.
* **Shiny-Hunt-Dashboard & Rechner:** Multi-Hunt-Tracking mit Encounter-Zählern, Phasen-Protokoll, AFK-fähigen Timern, Fangraten- & Zucht-Rechnern sowie legalen Matching-Ball-Empfehlungen.
* **Live-Spiel-Tracking:** Automatische Erkennung per **Desktop-Fenster-OCR**, **Mobile-Kamera-OCR** (Vollbild, Split-Screen, PiP) und **Emulator-Lua-Skripten** (mGBA, BizHawk, DeSmuME für Gen 1–5).
* **CLI, TUI & Lokale Live-API:** Vollständige Terminal-Steuerung über `pkscope` und `pkscope-tui`, live synchronisiert per authentifiziertem REST/WebSocket (`127.0.0.1:59123`) oder direkt über SQLite WAL im Offline-Modus.
* **Offline-First & Google-Drive-Sync:** Portable SQLite-Datenbanken (`pokedex.sqlite`, `user_data.sqlite`), inkrementelle OTA-Datenbank-Updates, XLSX-/JSON-/SQLite-Backups und optionaler Google-Drive-Patch-Merge-Sync.
* **13 UI-Sprachen & 9 Franchise-Sprachen:** Unabhängige Wahl von App-Sprache und Pokémon-Namenssprache.

---

## 📚 Wiki-Inhalte

| Anleitung | Beschreibung |
| :--- | :--- |
| [Installation & Einrichtung](Installation-and-Setup-(DE)) | Downloads für Android, Windows, Linux, Web, Headless CLI/TUI und Build aus dem Quellcode |
| [Living Dex & PC-Boxen](Living-Dex-and-Boxes-(DE)) | Ordnerstruktur, eigene Dexes, PC-Boxen, Formen, historische Typen & Share Cards |
| [Shiny Hunting & Rechner](Shiny-Hunting-and-Calculators-(DE)) | Multi-Hunt-Dashboard, Phasen-Logs, Hunt-Guides, Fangraten-, Zucht- & Odds-Rechner |
| [Live-Tracking (OCR & Lua)](Live-Tracking-OCR-and-Lua-(DE)) | Desktop- & Mobile-OCR-Scanner sowie `tool/pkscope_tracker.lua` für Gen 1–5 Emulatoren |
| [CLI, TUI & Lokale API](CLI-TUI-and-Local-API-(DE)) | `pkscope`-Befehle, `pkscope-tui`-Profile & Tastenkürzel, REST-/WebSocket-Sicherheit |
| [Backup & Cloud-Sync](Backup-and-Cloud-Sync-(DE)) | Portabler `database/`-Ordner, Exporte, OTA-Datenbank-Updates & Google-Drive-Sync |
| [FAQ & Fehlerbehebung](FAQ-and-Troubleshooting-(DE)) | Häufige Fragen zu OCR, Lua-Token, Sync, Datenbank-Pfaden und Android-Flavors |
| [Mitwirken & Architektur](Contributing-and-Architecture-(DE)) | Entwickler-Setup, TDD-Regeln, Workspace-Aufbau und weiterführende Doku |
