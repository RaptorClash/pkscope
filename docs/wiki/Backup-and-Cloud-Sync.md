> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](Backup-and-Cloud-Sync-(DE))

# 💾 Backup & Cloud Sync

PKScope is built **offline-first**: your entire collection and reference data live in local SQLite databases, with optional backups and cross-device Google Drive synchronization.

| Settings & Sync |
| :---: |
| ![Settings & Sync](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/settings.webp) |

---

## 1. Dual-SQLite Storage & Portable `database/` Folder

* **`pokedex.sqlite`:** Read-only Pokémon franchise reference database (species, forms, moves, encounters, shiny locks, catch rates).
* **`user_data.sqlite`:** Your personal Pokédexes, folders, caught/shiny/alpha marks, and Shiny Hunts.

On Desktop, both databases reside inside the portable `database/` directory next to the executable (unless the directory is write-protected, in which case PKScope falls back to the OS application support directory).

---

## 2. Incremental OTA Database Updates

You don't need a full app update just to receive new Pokémon, forms, or encounter fixes:
* Check and install updates in **Settings** or via CLI:
  ```bash
  pkscope db status
  pkscope db update
  ```
* Need to revert? Roll back cleanly with `pkscope db downgrade <version|bundled>`.

---

## 3. Local Backups & Exports

PKScope supports multiple backup and export formats:
* **Full SQLite Backup & Recovery:** Back up or restore `user_data.sqlite` directly.
* **JSON & Selective Dex Backup:** Export all data or individual Dexes cleanly.
* **XLSX / CSV Export (CLI):**
  ```bash
  pkscope export --format xlsx --out my_collection.xlsx
  pkscope export --format json --out backup.json
  ```

---

## 4. Google Drive Cloud Sync (Field-Level Patch-Merge)

When signed in with Google Drive in **Settings**:
* Sync data is stored privately in your Google Drive **AppData** folder (`pokevault_sync.json`).
* **Debounced & Lifecycle-Safe:** `GoogleDriveSyncCoordinator` debounces rapid clicks and flushes pending changes automatically when the app pauses or closes.
* **Cross-Version Safe (`PRAGMA table_info` + Patch-Merge):**
  * During import, `CloudSyncDao` inspects columns dynamically so older app versions don't crash on newer cloud fields.
  * During upload, PKScope performs a **field-level patch-merge** so future fields written by another device (for example, an updated Android client) are preserved instead of overwritten.

Next: [FAQ & Troubleshooting](FAQ-and-Troubleshooting).
