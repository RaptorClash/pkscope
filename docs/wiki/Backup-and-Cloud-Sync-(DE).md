> 🌐 **Language / Sprache:** [🇬🇧 English](Backup-and-Cloud-Sync) | **🇩🇪 Deutsch**

# 💾 Backup & Cloud-Sync

PKScope arbeitet **Offline-First**: Deine komplette Sammlung liegt lokal in SQLite-Datenbanken und lässt sich flexibel sichern oder optional über Google Drive zwischen Geräten abgleichen.

| Einstellungen & Sync |
| :---: |
| ![Einstellungen & Sync](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/settings.webp) |

---

## 1. Dual-SQLite-Speicherung & Portabler `database/`-Ordner

* **`pokedex.sqlite`:** Schreibgeschützte Pokémon-Referenzdatenbank (Spezies, Formen, Attacken, Fundorte, Shiny-Locks, Fangraten).
* **`user_data.sqlite`:** Deine persönlichen Dexes, Ordner, Fang-/Shiny-/Alpha-Markierungen und Shiny Hunts.

Auf dem Desktop liegen beide Dateien portabel im Unterordner `database/` direkt neben der Programmdatei (nur bei schreibgeschützten Installationspfaden weicht PKScope auf das App-Daten-Verzeichnis des Systems aus).

---

## 2. Inkrementelle OTA-Datenbank-Updates

Neue Pokémon, Formen oder Fundort-Korrekturen erfordern kein komplettes App-Update:
* Updates lassen sich in den **Einstellungen** oder per CLI einspielen:
  ```bash
  pkscope db status
  pkscope db update
  ```
* Bei Bedarf kannst du jederzeit zurückspringen: `pkscope db downgrade <version|bundled>`.

---

## 3. Lokale Backups & Exporte

* **Vollständige SQLite-Sicherung & Wiederherstellung:** Direkter Export/Import von `user_data.sqlite`.
* **JSON- & Selektives Dex-Backup:** Sicherung einzelner Dexes oder der gesamten Sammlung.
* **XLSX- / CSV-Export (CLI):**
  ```bash
  pkscope export --format xlsx --out meine_sammlung.xlsx
  pkscope export --format json --out backup.json
  ```

---

## 4. Google-Drive-Cloud-Sync (Field-Level Patch-Merge)

Nach der Anmeldung mit Google Drive unter **Einstellungen**:
* Die Sync-Datei liegt geschützt im versteckten Google-Drive-**AppData**-Ordner (`pokevault_sync.json`).
* **Debounced & Lifecycle-sicher:** `GoogleDriveSyncCoordinator` bündelt schnelle Änderungen und lädt ungesicherte Änderungen beim Minimieren/Beenden automatisch hoch.
* **Versionssicher (`PRAGMA table_info` + Patch-Merge):**
  * Beim Import prüft `CloudSyncDao` Spalten dynamisch, damit ältere App-Versionen nicht an neueren Feldern scheitern.
  * Beim Upload führt PKScope einen **Field-Level Patch-Merge** durch, damit Zukunftsfelder anderer Geräte (z. B. einer neueren Android-Version) in der Cloud-JSON erhalten bleiben.

Weiter: [FAQ & Fehlerbehebung](FAQ-and-Troubleshooting-(DE)).
