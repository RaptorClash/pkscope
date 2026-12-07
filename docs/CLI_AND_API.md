# PokéVault CLI, TUI & Local Live-API Guide

PokéVault ships with a **single-source-of-truth workspace** (`packages/pokevault_core`) powering the **Flutter GUI**, the **CLI** (`pokevault`), and the **multi-style TUI** (`pokevault-tui`).

---

## 1. Live Sync & Security Model

- **Dual-Mode Sync:**
  - **Live GUI Mode:** When the desktop GUI is running, `LocalApiServer` binds strictly to `127.0.0.1:59123` (loopback only) by default and generates a 256-bit Bearer token stored in `<db_dir>/.runtime/server_session.json` (user-only permissions `0600` / Windows ACL). Both CLI and TUI authenticate automatically without manual token entry. Any mutation in GUI, TUI, CLI, or Lua broadcasts immediately over WebSocket `/ws`.
  - **Direct SQLite WAL Mode:** When the GUI is closed (or `--offline` is passed), CLI and TUI open `database/user_data.sqlite` in WAL mode (`busy_timeout = 5000`). The TUI monitors `PRAGMA data_version` (~300 ms) so external CLI writes appear live automatically.
- **Browser & Network Hardening:**
  - Loopback-only by default (`127.0.0.1`).
  - LAN binding (`0.0.0.0`) or custom non-loopback IPs require explicit opt-in **plus** a non-empty custom auth token in Desktop Settings (`Settings -> CLI, TUI & Local Live API`, with token visibility toggle, secure random token generator, LAN HTTP notice, and safe one-click TUI connect command copy using `POKEVAULT_TOKEN` in LAN mode instead of exposing `--token` on loopback).
  - Constant-time Bearer token verification (without token-length timing leaks).
  - DNS-rebinding `Host` header validation (`403 Forbidden` for external domains; allows loopback, configured `activeHost`, and literal IPs on wildcard `0.0.0.0`/`::`).
  - 1 MB JSON request body limit (`413 Payload Too Large`) and safe error responses without internal stack/path leakage.
  - No wildcard CORS headers (`Access-Control-Allow-Origin: *`) and strict `Origin` validation on WebSocket upgrades.
- **Rebrand-Safe Naming (`AppIdentity`):**
  All command names, environment variables (`POKEVAULT_DB_DIR`, `POKEVAULT_API_URL`, `POKEVAULT_TOKEN`, `POKEVAULT_BIN_DIR`), config files, and ports live in `packages/pokevault_core/lib/src/identity/app_identity.dart`.

---

## 2. CLI Commands (`pokevault`)

Global flags (usable before or after subcommands, before `--`): `--json`, `--no-color`, `--offline`, `--db-dir <path>`, `-v/--version`, `-h/--help`.

```bash
pokevault status [--json]
pokevault dex list|show|missing|create|rename|delete
pokevault dex missing <dexId> [--shiny] [--limit 50] [--json]
pokevault folder list|create|delete
pokevault info <id|name_in_any_language> [--json]
pokevault search <id|name_in_any_language> [--json]

# Single or bulk marking (supports ID ranges like 1-10)
pokevault mark <dexId> <pokemon|start-end>... [--caught|--no-caught] [--shiny|--no-shiny] [--alpha] [--form <form>] [--gender m|f]
pokevault mark --dex <id> --pokemon <id|name> [--caught|--no-caught] [--shiny|--no-shiny] [--alpha]

pokevault shiny list|create|inc|phase|pause|resume|complete|delete
pokevault shiny inc [--id <huntId>] [--step <n>] [--instance <emuId>]   # Requires --id if >1 hunt is active
pokevault calc catch --pokemon <id|name> [--ball ultra] [--hp 10] [--status sleep]
pokevault calc breed --start <id|name> --target <id|name>
pokevault calc odds --rolls <n> [--odds 4096]
pokevault guide list|show <id>
pokevault tracker status|windows|start|stop
pokevault db status [--json]
pokevault db list [--search <query>] [--all] [--json]
pokevault db update [--unpin] [--json]
pokevault db downgrade <version|bundled> [--json]
pokevault export --format json|csv|xlsx [--out backup.json|backup.xlsx]   # Emits clean raw JSON/CSV to stdout when --out is omitted; XLSX writes binary workbook to --out (or base64 JSON with --json)
pokevault sync
pokevault config list|get <key>|set <key> <value>
pokevault alias list|add <name> <command...>|remove <name>
pokevault shell                        # Interactive REPL console (supports per-line --json/--offline)
pokevault completion powershell|bash|zsh
pokevault tui                          # Launch TUI (uses POKEVAULT_BIN_DIR or sibling binary)
pokevault gui                          # Launch Desktop GUI
pokevault install-path [--dry-run]     # Add CLI & TUI bin/ directory to user PATH (auto-exports ~/.local/bin on Linux & macOS)
pokevault uninstall-path [--dry-run]
```

### Release Archives & Directory Layout
- **Windows / Linux Full Bundle (`PokeVault_V<ver>_Windows.zip`, `PokeVault_V<ver>.tar.gz`):**
  - Root contains the Flutter GUI (`PokeVault.exe` / `PokeVault`), `data/flutter_assets/...`, and `lib/`.
  - `bin/` contains `pokevault(.exe)` and `pokevault-tui(.exe)` (avoiding Windows case-insensitive filename collisions with `PokeVault.exe`). `install-path` automatically targets `bin/`, and CLI/TUI resolve `<root>/database/` and `<root>/data/flutter_assets/...` automatically.
- **Windows / Linux Headless CLI/TUI Bundle (`PokeVault_CLI_TUI_V<ver>_*.zip|.tar.gz`):**
  - Contains `bin/pokevault(.exe)`, `bin/pokevault-tui(.exe)`, `lib/` native libraries, and a bundled `database/pokedex.sqlite` so headless CLI/TUI works out-of-the-box without installing the GUI.
- **Android:** Distributed solely as `PokeVault_V<ver>.apk` (no CLI/TUI binaries).
- **macOS (v1.7.0):** Supported via **build from source** (`dart build cli -t packages/pokevault_cli/bin/pokevault.dart` / `packages/pokevault_tui/bin/pokevault_tui.dart`); prebuilt macOS release archives are not shipped in v1.7.0.

### Custom Aliases
```bash
pokevault alias add f "mark --caught"
pokevault f --dex <dexId> --pokemon 25 --shiny
```
Built-in command collisions, duplicates (without `--force`), whitespace names, and cyclic aliases are rejected automatically.

---

## 3. Terminal UI (`pokevault-tui`)

Launch directly with `pokevault-tui` or `pokevault tui`:

```bash
pokevault-tui [--style modern|purist|classic|high-contrast] [--pixel-art off|emblem|sprites] [--offline] [--host <ip>] [--port <port>] [--token <token>] [--db-dir <path>] [--no-color]
```

> **Tip:** On loopback (`127.0.0.1`), `pokevault-tui` authenticates automatically via `.runtime/server_session.json`. For remote/LAN connections, pass the token via `POKEVAULT_TOKEN` environment variable (preferred, avoids process-list exposure) or `--token <token>`.

- **13-Language UI Localization:** Supports `de`, `en`, `fr`, `es`, `it`, `ja`, `ko`, `zh-Hans`, `zh-Hant`, `pt`, `nl`, `pl`, `ru` (switchable live in Settings).
- **Render Profiles** (switchable live in Tab 5 Settings or `--style <profile>`):
  - `modern`: TrueColor, rounded Unicode boxes (`╭─╮`), mouse support, optional half-block pixel art (`▀▄`).
  - `purist`: TrueColor, compact sharp boxes (`┌─┐`), keyboard-focused.
  - `classic`: 16 ANSI colors, pure ASCII (`+--+`) for SSH/legacy terminals.
  - `high-contrast`: High-contrast borders and colors.
  - Automatically respects the `NO_COLOR` environment variable and `--no-color`.
- **Shortcuts:** `Tab`/`1–5` switch views (`Pokédex`, `Home`, `Shiny Hunt`, `Tools & Guides`, `Settings`), `Arrows`/`hjkl` navigate, `Space` toggle caught, `s` toggle shiny, `a` toggle alpha, `v` Box/List view, `f` cycle filter, `/` live search, `g` jump to `#ID` / `box N`, `<`/`>` switch Dex, `+`/`-`/`p`/`s`/`P`/`c` Shiny Counter, `?` Help, `q`/`Ctrl+C` quit cleanly.

---

## 4. Local REST & WebSocket API

Every endpoint requires `Authorization: Bearer <token>`:

- `GET /api/status`
- `GET/POST /api/dexes`, `PATCH/DELETE /api/dexes/:id`, `GET /api/dexes/:id/entries`
- `POST /api/dex/mark`
- `GET/POST /api/folders`, `DELETE /api/folders/:id`
- `GET /api/pokemon/search?q=...`
- `GET/POST /api/shiny/hunts`, `PATCH/DELETE /api/shiny/hunts/:id`, `POST /api/shiny/inc`, `POST /api/shiny/phase`
- `GET /api/export?format=json|csv|xlsx`, `POST /api/sync`
- `GET/PATCH /api/settings`
- `GET /api/tracker/status|windows`, `POST /api/tracker/start|stop`
- `WS /ws` — real-time JSON `ApiEvent` stream (`dex_updated`, `folder_updated`, `pokemon_marked`, `hunt_updated`, `hunt_phase_added`, `settings_changed`, `sync_completed`, `tracker_event`).
