> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](CLI-TUI-and-Local-API-(DE))

# 💻 CLI, TUI & Local Live-API

PKScope shares a pure-Dart core (`packages/pkscope_core`) across the **Flutter GUI**, the **CLI** (`pkscope`), and the **Terminal UI** (`pkscope-tui`).

| Terminal UI (`pkscope-tui`) |
| :---: |
| ![Terminal UI (pkscope-tui)](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/tui.webp) |

---

## 1. Dual-Mode Live Sync & Security

* **Live GUI Mode:** When the desktop GUI is open, `LocalApiServer` listens on `127.0.0.1:59123` (loopback-only by default) and writes a 256-bit Bearer token to `database/.runtime/server_session.json`. `pkscope` and `pkscope-tui` authenticate automatically, and changes broadcast over WebSocket `/ws` in real time.
* **Direct SQLite WAL Mode:** When the GUI is closed (or `--offline` is passed), CLI and TUI read/write `database/user_data.sqlite` directly in SQLite WAL mode (`busy_timeout = 5000`). The TUI polls `PRAGMA data_version` (~300 ms) so external CLI changes appear automatically.
* **LAN Opt-In:** Binding to `0.0.0.0` or a non-loopback IP requires explicit opt-in **and** a custom token in **Settings → CLI, TUI & Local Live API**. Pass tokens remotely via the `PKSCOPE_TOKEN` environment variable rather than `--token` on the command line.

---

## 2. CLI Commands (`pkscope`)

Global flags: `--json`, `--no-color`, `--offline`, `--db-dir <path>`, `-v/--version`, `-h/--help`.

```bash
pkscope status [--json]
pkscope dex list|show|missing|create|rename|delete
pkscope folder list|create|delete
pkscope info <id|name_in_any_language> [--json]
pkscope search <id|name_in_any_language> [--json]

# Mark single species or ID ranges (e.g. 1-10)
pkscope mark <dexId> <pokemon|start-end>... [--caught|--no-caught] [--shiny|--no-shiny] [--alpha] [--form <form>] [--gender m|f]

pkscope shiny list|create|inc|phase|pause|resume|complete|delete
pkscope calc catch --pokemon <id|name> [--ball ultra] [--hp 10] [--status sleep]
pkscope calc breed --start <id|name> --target <id|name>
pkscope calc odds --rolls <n> [--odds 4096]
pkscope tracker status|windows|start|stop
pkscope db status|list|update|downgrade
pkscope export --format json|csv|xlsx [--out backup.xlsx]
pkscope sync
pkscope shell                     # Interactive REPL
pkscope completion powershell|bash|zsh
pkscope tui                       # Launch Terminal UI
pkscope gui                       # Launch Desktop GUI
pkscope install-path [--dry-run]  # Add bin/ to user PATH
```

Custom command aliases are also supported (e.g., `pkscope alias add f "mark --caught"`).

---

## 3. Terminal UI (`pkscope-tui`)

Launch with `pkscope-tui` or `pkscope tui`:

```bash
pkscope-tui [--style modern|purist|classic|high-contrast] [--pixel-art off|emblem|sprites] [--offline] [--host <ip>] [--port <port>] [--db-dir <path>] [--no-color]
```

* **Render Profiles:** `modern` (TrueColor + rounded Unicode + mouse), `purist` (compact sharp boxes), `classic` (16 ANSI colors + ASCII for SSH/legacy terminals), `high-contrast`.
* **13 UI Languages:** Switchable live in Tab 5 (Settings).
* **Core Shortcuts:**
  * `Tab` / `1–5`: Switch views (*Pokédex*, *Home*, *Shiny Hunt*, *Tools & Guides*, *Settings*)
  * `Arrows` / `hjkl`: Navigate
  * `Space` / `s` / `a`: Toggle caught / shiny / alpha
  * `v`: Box / List view · `f`: Cycle filter · `/`: Search · `g`: Jump to `#ID` or `box N`
  * `+` / `-` / `p` / `P` / `c`: Shiny Counter actions · `?`: Help · `q`: Quit

For full REST & WebSocket endpoints, see [`docs/CLI_AND_API.md`](https://github.com/RaptorClash/pkscope/blob/main/docs/CLI_AND_API.md).

Next: [Backup & Cloud Sync](Backup-and-Cloud-Sync).
