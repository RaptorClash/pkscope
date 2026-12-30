# PKScope CLI, TUI & Local Live-API Guide

PKScope ships with a **single-source-of-truth workspace** (`packages/pkscope_core`) powering the **Flutter GUI**, the **CLI** (`pkscope`), and the **multi-style TUI** (`pkscope-tui`).

---

## 1. Live Sync & Security Model

- **Dual-Mode Sync:**
  - **Live GUI Mode:** When the desktop GUI is running, `LocalApiServer` binds strictly to `127.0.0.1:59123` (loopback only) by default and generates a 256-bit Bearer token stored in `<db_dir>/.runtime/server_session.json` (user-only permissions `0600` / Windows ACL). Both CLI and TUI authenticate automatically without manual token entry. Any mutation in GUI, TUI, CLI, or Lua broadcasts immediately over WebSocket `/ws`.
  - **Direct SQLite WAL Mode:** When the GUI is closed (or `--offline` is passed), CLI and TUI open `database/user_data.sqlite` in WAL mode (`busy_timeout = 5000`). The TUI monitors `PRAGMA data_version` (~300 ms) so external CLI writes appear live automatically.
- **Browser & Network Hardening:**
  - Loopback-only by default (`127.0.0.1`).
  - LAN binding (`0.0.0.0`) or custom non-loopback IPs require explicit opt-in **plus** a non-empty custom auth token in Desktop Settings (`Settings -> CLI, TUI & Local Live API`, with token visibility toggle, secure random token generator, LAN HTTP notice, and safe one-click TUI connect command copy using `PKSCOPE_TOKEN` in LAN mode instead of exposing `--token` on loopback).
  - Constant-time Bearer token verification (without token-length timing leaks).
  - DNS-rebinding `Host` header validation (`403 Forbidden` for external domains; allows loopback, configured `activeHost`, and literal IPs on wildcard `0.0.0.0`/`::`).
  - 1 MB JSON request body limit (`413 Payload Too Large`) and safe error responses without internal stack/path leakage.
  - No wildcard CORS headers (`Access-Control-Allow-Origin: *`) and strict `Origin` validation on WebSocket upgrades.
- **Rebrand-Safe Naming (`AppIdentity`):**
  All command names, environment variables (`PKSCOPE_DB_DIR`, `PKSCOPE_API_URL`, `PKSCOPE_TOKEN`, `PKSCOPE_BIN_DIR`), config files, and ports live in `packages/pkscope_core/lib/src/identity/app_identity.dart`.

---

## 2. CLI Commands (`pkscope`)

Global flags (usable before or after subcommands, before `--`): `--json`, `--no-color`, `--offline`, `--db-dir <path>`, `-v/--version`, `-h/--help`.

```bash
pkscope status [--json]
pkscope analytics [--json]           # Global collector, Shiny Luck & activity stats (alias: stats)
pkscope dex list|show|missing|create|rename|delete
pkscope dex missing <dexId> [--shiny] [--limit 50] [--json]
pkscope folder list|create|delete
pkscope info <id|name_in_any_language> [--json]
pkscope search <id|name_in_any_language> [--json]

# Single or bulk marking (supports ID ranges like 1-10)
pkscope mark <dexId> <pokemon|start-end>... [--caught|--no-caught] [--shiny|--no-shiny] [--alpha] [--form <form>] [--gender m|f]
pkscope mark --dex <id> --pokemon <id|name> [--caught|--no-caught] [--shiny|--no-shiny] [--alpha]

pkscope shiny list|create|inc|phase|pause|resume|complete|delete
pkscope shiny inc [--id <huntId>] [--step <n>] [--instance <emuId>]   # Requires --id if >1 hunt is active
pkscope calc catch --pokemon <id|name> [--ball ultra] [--hp 10] [--status sleep]
pkscope calc breed --start <id|name> --target <id|name>
pkscope calc odds --rolls <n> [--odds 4096]
pkscope guide list|show <id>
pkscope tracker status|windows|start|stop
pkscope db status [--json]
pkscope db list [--search <query>] [--all] [--json]
pkscope db update [--unpin] [--json]
pkscope db downgrade <version|bundled> [--json]
pkscope export --format json|csv|xlsx [--include-metadata] [--out backup.json|backup.xlsx]   # Emits clean raw JSON/CSV to stdout when --out is omitted; XLSX writes binary workbook to --out (or base64 JSON with --json; --include-metadata adds collector metadata columns)
pkscope sync
pkscope config list|get <key>|set <key> <value>
pkscope alias list|add <name> <command...>|remove <name>
pkscope shell                        # Interactive REPL console (supports per-line --json/--offline)
pkscope completion powershell|bash|zsh
pkscope tui                          # Launch TUI (uses PKSCOPE_BIN_DIR or sibling binary)
pkscope gui                          # Launch Desktop GUI
pkscope install-path [--dry-run]     # Add CLI & TUI bin/ directory to user PATH (auto-exports ~/.local/bin on Linux & macOS)
pkscope uninstall-path [--dry-run]
```

### Release Archives & Directory Layout
- **Windows / Linux Full Bundle (`PKScope_V<ver>_Windows.zip`, `PKScope_V<ver>.tar.gz`):**
  - Root contains the Flutter GUI (`PKScope.exe` / `PKScope`), `data/flutter_assets/...`, and `lib/`.
  - `bin/` contains `pkscope(.exe)` and `pkscope-tui(.exe)` (avoiding Windows case-insensitive filename collisions with `PKScope.exe`). `install-path` automatically targets `bin/`, and CLI/TUI resolve `<root>/database/` and `<root>/data/flutter_assets/...` automatically.
- **Windows / Linux Headless CLI/TUI Bundle (`PKScope_CLI_TUI_V<ver>_*.zip|.tar.gz`):**
  - Contains `bin/pkscope(.exe)`, `bin/pkscope-tui(.exe)`, `lib/` native libraries, and a bundled `database/pokedex.sqlite` so headless CLI/TUI works out-of-the-box without installing the GUI.
- **Android:** Distributed solely as `PKScope_V<ver>.apk` (no CLI/TUI binaries).
- **macOS (v1.7.0):** Supported via **build from source** (`dart build cli -t packages/pkscope_cli/bin/pkscope.dart` / `packages/pkscope_tui/bin/pkscope_tui.dart`); prebuilt macOS release archives are not shipped in v1.7.0.

### Custom Aliases
```bash
pkscope alias add f "mark --caught"
pkscope f --dex <dexId> --pokemon 25 --shiny
```
Built-in command collisions, duplicates (without `--force`), whitespace names, and cyclic aliases are rejected automatically.

---

## 3. Terminal UI (`pkscope-tui`)

Launch directly with `pkscope-tui` or `pkscope tui`:

```bash
pkscope-tui [--style modern|purist|classic|high-contrast] [--pixel-art off|emblem|sprites] [--offline] [--host <ip>] [--port <port>] [--token <token>] [--db-dir <path>] [--no-color]
```

> **Tip:** On loopback (`127.0.0.1`), `pkscope-tui` authenticates automatically via `.runtime/server_session.json`. For remote/LAN connections, pass the token via `PKSCOPE_TOKEN` environment variable (preferred, avoids process-list exposure) or `--token <token>`.

- **13-Language UI Localization:** Supports `de`, `en`, `fr`, `es`, `it`, `ja`, `ko`, `zh-Hans`, `zh-Hant`, `pt`, `nl`, `pl`, `ru` (switchable live in Settings).
- **Render Profiles** (switchable live in Tab 5 Settings or `--style <profile>`):
  - `modern`: TrueColor, rounded Unicode boxes (`╭─╮`), mouse support, optional half-block pixel art (`▀▄`).
  - `purist`: TrueColor, compact sharp boxes (`┌─┐`), keyboard-focused.
  - `classic`: 16 ANSI colors, pure ASCII (`+--+`) for SSH/legacy terminals.
  - `high-contrast`: High-contrast borders and colors.
  - Automatically respects the `NO_COLOR` environment variable and `--no-color`.
- **Shortcuts:** `Tab`/`1–6` switch views (`Pokédex`, `Home`, `Shiny Hunt`, `Tools & Guides`, `Settings`, `Analytics`), `Arrows`/`hjkl` navigate, `Space` toggle caught, `s` toggle shiny, `a` toggle alpha, `v` Box/List view, `f` cycle filter, `/` live search, `g` jump to `#ID` / `box N`, `<`/`>` switch Dex, `+`/`-`/`p`/`s`/`P`/`c` Shiny Counter, `?` Help, `q`/`Ctrl+C` quit cleanly.

---

## 4. Local REST & WebSocket API

Every endpoint requires `Authorization: Bearer <token>`:

- `GET /api/status`
- `GET/POST /api/dexes`, `PATCH/DELETE /api/dexes/:id`, `GET /api/dexes/:id/entries`
- `POST /api/dex/mark`
- `GET/POST /api/folders`, `DELETE /api/folders/:id`
- `GET /api/pokemon/search?q=...`
- `GET/POST /api/shiny/hunts`, `PATCH/DELETE /api/shiny/hunts/:id`, `POST /api/shiny/inc`, `POST /api/shiny/phase`
- `GET /api/export?format=json|csv|xlsx[&include_metadata=true]`, `POST /api/sync`
- `GET/PATCH /api/settings`
- `GET /api/tracker/status|windows`, `POST /api/tracker/start|stop`
- `POST /api/tracker/focus` — pushes up to 5 active/inactive enemies (`{ battleType, instanceId, enemies: [{ pokemonId, shiny, inactive }] }`) directly into Live-Fokus & Floating HUD (empty `enemies: []` clears focus).
- `WS /ws` — real-time JSON `ApiEvent` stream (`dex_updated`, `folder_updated`, `pokemon_marked`, `hunt_updated`, `hunt_phase_added`, `settings_changed`, `sync_completed`, `tracker_event`, `overlay_config_updated`).

### OBS Browser-Source Overlay & Overlay Studio
The desktop server also serves a **read-only OBS Browser-Source overlay** secured by a dedicated `ovl_` token (stored with user-only permissions in `<db_dir>/.runtime/overlay_token`, completely isolated from the main API Bearer token):

- **Read-only overlay routes (`?token=<overlayToken>`):**
  - `GET /overlay` & `GET /overlay/<profileId>` — zero-dependency transparent HTML overlay (7 starter presets: `stream-16x9`, `vertical-9x16`, `ds-dual-screen`, `compact-hunt`, `dex-bar`, `dual-hunt`, `ocr-hud`). Uses crisp CSS `zoom` scaling and **in-place live hot-reload** (no full page reload) on profile updates.
  - `GET /overlay/api/profile/<profileId>` — read-only full profile JSON for in-place live hot-reload and reconnect recovery.
  - `GET /overlay/api/snapshot` — sanitized live JSON snapshot of Shiny Hunts (including gender/form-aware sprites, offline-first fallback chain, phase history, `lastInteractionAtMs`/`updatedAtMs`), Dex progress (`totalCount`, `caughtCount`, `shinyCount`), active `trackerFocus` enemies, and connected `obsClients` (`total`, `byProfile`, `clients` with reported `width`/`height`).
  - `WS /overlay/ws` — read-only real-time event stream (ignores all client messages; disconnected immediately when the overlay token is rotated). Pass `?profileId=<id>&vw=<width>&vh=<height>` from OBS Browser Sources or `?client=studio` from Overlay Studio to track connected OBS sources per profile and detect viewport/resolution mismatches.
  - `GET /overlay/sprite/<relPath>` — offline-first sprite proxy serving `<db_dir>/image_cache/...` (with strict traversal protection and sandboxed CSP for `.svg`), redirecting to PokéAPI sprites CDN on cache miss.
- **Visual Overlay Studio:**
  - `GET /overlay/studio` — secret-free drag-&-drop layout & theme editor (tokens and optional initial `profile=<id>` are passed via URL `#fragment`, stored only in tab-scoped `sessionStorage`, and stripped from the address bar). Connects to `/overlay/ws?client=studio` for live preview, OBS connection & viewport mismatch badges, and **debounced Live Auto-Sync** (`Live-Sync: ON`) directly to connected OBS sources.
- **Admin overlay routes (main `Authorization: Bearer <apiToken>` required):**
  - `GET /api/overlay/presets`
  - `GET /api/overlay/profiles`
  - `PUT /api/overlay/profiles/:id` / `DELETE /api/overlay/profiles/:id`
  - `POST /api/overlay/profiles/import`
  - `POST /api/overlay/token/rotate`
