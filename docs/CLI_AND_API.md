# PokéVault CLI, TUI & Local Live-API Guide

PokéVault ships with a **single-source-of-truth workspace** (`packages/pokevault_core`) powering the **Flutter GUI**, the **CLI** (`pokevault`), and the **multi-style TUI** (`pokevault-tui`).

---

## 1. Live Sync & Security Model

- **Dual-Mode Sync:**
  - **Live GUI Mode:** When the desktop GUI is running, `LocalApiServer` binds strictly to `127.0.0.1:59123` (loopback only) and generates a 256-bit Bearer token stored in `<db_dir>/.runtime/server_session.json` (user-only permissions `0600` / Windows ACL). Both CLI and TUI authenticate automatically without manual token entry. Any mutation in GUI, TUI, CLI, or Lua broadcasts immediately over WebSocket `/ws`.
  - **Direct SQLite WAL Mode:** When the GUI is closed (or `--offline` is passed), CLI and TUI open `database/user_data.sqlite` in WAL mode (`busy_timeout = 5000`). The TUI monitors `PRAGMA data_version` (~300 ms) so external CLI writes appear live automatically.
- **Browser & Network Hardening:**
  - Loopback-only by default (`127.0.0.1`).
  - LAN binding (`0.0.0.0`) is disabled by default and requires explicit opt-in **plus** a non-empty custom auth token in Desktop Settings.
  - No wildcard CORS headers (`Access-Control-Allow-Origin: *`).
  - Strict `Origin` validation on WebSocket upgrades (`403 Forbidden` for external web origins).
- **Rebrand-Safe Naming (`AppIdentity`):**
  All command names, environment variables (`POKEVAULT_DB_DIR`, `POKEVAULT_API_URL`, `POKEVAULT_TOKEN`), config files, and ports live in `packages/pokevault_core/lib/src/identity/app_identity.dart`.

---

## 2. CLI Commands (`pokevault`)

Global flags: `--json`, `--no-color`, `--offline`, `--db-dir <path>`, `-v/--version`, `-h/--help`.

```bash
pokevault status [--json]
pokevault dex list|show|create|rename|delete
pokevault folder list|create|delete
pokevault search <id|name_in_any_language> [--json]
pokevault mark --dex <id> --pokemon <id|name> [--caught|--no-caught] [--shiny|--no-shiny] [--alpha] [--form <form>] [--gender m|f]
pokevault shiny list|create|inc|phase|complete|delete
pokevault calc catch --pokemon <id|name> [--ball ultra] [--hp 10] [--status sleep]
pokevault calc breed --start <id|name> --target <id|name>
pokevault calc odds --rolls <n> [--odds 4096]
pokevault guide list|show <id>
pokevault tracker status|windows|start|stop
pokevault export --format json|csv [--out backup.json]
pokevault sync
pokevault config list|get <key>|set <key> <value>
pokevault alias list|add <name> <command...>|remove <name>
pokevault shell          # Interactive REPL console (same command parser + aliases)
pokevault tui            # Launch TUI
pokevault gui            # Launch Desktop GUI
pokevault install-path   # Add CLI & TUI directory to user PATH
```

### Custom Aliases
```bash
pokevault alias add f "mark --caught"
pokevault f --dex <dexId> --pokemon 25 --shiny
```
Built-in command collisions, duplicates (without `--force`), whitespace names, and cyclic aliases are rejected automatically.

---

## 3. Terminal UI (`pokevault-tui`)

Launch directly with `pokevault-tui` or `pokevault tui`.

- **Render Profiles** (switchable live in Tab 5 Settings or `--style <profile>`):
  - `modern`: TrueColor, rounded Unicode boxes (`╭─╮`), mouse support, optional half-block pixel art (`▀▄`).
  - `purist`: TrueColor, compact sharp boxes (`┌─┐`), keyboard-focused.
  - `classic`: 16 ANSI colors, pure ASCII (`+--+`) for SSH/legacy terminals.
  - `high-contrast`: High-contrast borders and colors.
  - Automatically respects the `NO_COLOR` environment variable and `--no-color`.
- **Shortcuts:** `Tab`/`1–5` switch views (`Pokédex`, `Home`, `Shiny Hunt`, `Tools & Guides`, `Settings`), `Arrows`/`hjkl` navigate, `Space` toggle caught, `s` toggle shiny, `v` Box/List view, `/` live search, `+`/`-`/`p` Shiny Counter, `?` Help, `q`/`Ctrl+C` quit cleanly.

---

## 4. Local REST & WebSocket API

Every endpoint requires `Authorization: Bearer <token>`:

- `GET /api/status`
- `GET/POST /api/dexes`, `PATCH/DELETE /api/dexes/:id`, `GET /api/dexes/:id/entries`
- `POST /api/dex/mark`
- `GET/POST /api/folders`, `DELETE /api/folders/:id`
- `GET /api/pokemon/search?q=...`
- `GET/POST /api/shiny/hunts`, `PATCH/DELETE /api/shiny/hunts/:id`, `POST /api/shiny/inc`, `POST /api/shiny/phase`
- `GET /api/export?format=json|csv`, `POST /api/sync`
- `GET/PATCH /api/settings`
- `GET /api/tracker/status|windows`, `POST /api/tracker/start|stop`
- `WS /ws` — real-time JSON `ApiEvent` stream (`dex_updated`, `folder_updated`, `pokemon_marked`, `hunt_updated`, `hunt_phase_added`, `settings_changed`, `sync_completed`, `tracker_event`).
