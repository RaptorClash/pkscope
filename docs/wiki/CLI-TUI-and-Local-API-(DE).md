> 🌐 **Language / Sprache:** [🇬🇧 English](CLI-TUI-and-Local-API) | **🇩🇪 Deutsch**

# 💻 CLI, TUI & Lokale Live-API

PKScope teilt sich einen gemeinsamen Dart-Kern (`packages/pkscope_core`) für **Flutter-GUI**, **CLI** (`pkscope`) und **Terminal-UI** (`pkscope-tui`).

| Terminal-UI (`pkscope-tui`) |
| :---: |
| ![Terminal-UI (pkscope-tui)](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/tui.webp) |

---

## 1. Dual-Mode Live-Sync & Sicherheit

* **Live-GUI-Modus:** Solange die Desktop-GUI läuft, startet `LocalApiServer` lokal auf `127.0.0.1:59123` (standardmäßig nur Loopback) und legt ein 256-Bit-Bearer-Token in `database/.runtime/server_session.json` ab. `pkscope` und `pkscope-tui` authentifizieren sich automatisch und synchronisieren Änderungen in Echtzeit über WebSocket `/ws`.
* **Direkter SQLite-WAL-Modus:** Ist die GUI geschlossen (oder `--offline` aktiv), arbeiten CLI und TUI direkt im SQLite-WAL-Modus auf `database/user_data.sqlite` (`busy_timeout = 5000`). Die TUI prüft `PRAGMA data_version` (~300 ms), sodass CLI-Änderungen live erscheinen.
* **LAN-Freigabe (Opt-in):** Das Binden an `0.0.0.0` erfordert ein explizites Opt-in **und** ein eigenes Token unter **Einstellungen → CLI, TUI & Lokale Live-API**. Übergib das Token im LAN bevorzugt per Umgebungsvariable `PKSCOPE_TOKEN` statt über `--token`.

---

## 2. CLI-Befehle (`pkscope`)

Globale Flags: `--json`, `--no-color`, `--offline`, `--db-dir <pfad>`, `-v/--version`, `-h/--help`.

```bash
pkscope status [--json]
pkscope dex list|show|missing|create|rename|delete
pkscope folder list|create|delete
pkscope info <id|name_in_beliebiger_sprache> [--json]
pkscope search <id|name_in_beliebiger_sprache> [--json]

# Einzelne Pokémon oder ID-Bereiche (z. B. 1-10) markieren
pkscope mark <dexId> <pokemon|start-end>... [--caught|--no-caught] [--shiny|--no-shiny] [--alpha] [--form <form>] [--gender m|f]

pkscope shiny list|create|inc|phase|pause|resume|complete|delete
pkscope calc catch --pokemon <id|name> [--ball ultra] [--hp 10] [--status sleep]
pkscope calc breed --start <id|name> --target <id|name>
pkscope calc odds --rolls <n> [--odds 4096]
pkscope tracker status|windows|start|stop
pkscope db status|list|update|downgrade
pkscope export --format json|csv|xlsx [--out backup.xlsx]
pkscope sync
pkscope shell                     # Interaktive REPL-Konsole
pkscope completion powershell|bash|zsh
pkscope tui                       # Terminal-UI starten
pkscope gui                       # Desktop-GUI starten
pkscope install-path [--dry-run]  # bin/ zum Benutzer-PATH hinzufügen
```

Eigene Kurzbefehle lassen sich per Alias anlegen (z. B. `pkscope alias add f "mark --caught"`).

---

## 3. Terminal-UI (`pkscope-tui`)

Start über `pkscope-tui` oder `pkscope tui`:

```bash
pkscope-tui [--style modern|purist|classic|high-contrast] [--pixel-art off|emblem|sprites] [--offline] [--host <ip>] [--port <port>] [--db-dir <pfad>] [--no-color]
```

* **Darstellungsprofile:** `modern` (TrueColor + abgerundete Boxen + Maus), `purist` (kompakt/scharfkantig), `classic` (16 ANSI-Farben + ASCII für SSH/ältere Terminals), `high-contrast`.
* **13 UI-Sprachen:** Live umschaltbar in Tab 5 (Einstellungen).
* **Wichtigste Tastenkürzel:**
  * `Tab` / `1–5`: Ansichten wechseln (*Pokédex*, *Home*, *Shiny Hunt*, *Tools & Guides*, *Einstellungen*)
  * `Pfeiltasten` / `hjkl`: Navigieren
  * `Leertaste` / `s` / `a`: Gefangen / Shiny / Alpha umschalten
  * `v`: Box-/Listenansicht · `f`: Filter wechseln · `/`: Suche · `g`: Sprung zu `#ID` oder `box N`
  * `+` / `-` / `p` / `P` / `c`: Shiny-Counter · `?`: Hilfe · `q`: Beenden

Alle REST- & WebSocket-Endpunkte sind in [`docs/CLI_AND_API.md`](https://github.com/RaptorClash/pkscope/blob/main/docs/CLI_AND_API.md) dokumentiert.

Weiter: [Backup & Cloud-Sync](Backup-and-Cloud-Sync-(DE)).
