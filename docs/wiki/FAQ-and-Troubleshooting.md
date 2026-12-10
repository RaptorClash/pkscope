> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](FAQ-and-Troubleshooting-(DE))

# ❓ FAQ & Troubleshooting

---

## General & Storage

### Where does PKScope store my data on Desktop?
In the portable `database/` folder right next to `PKScope.exe` / `PKScope` (or `<project_root>/database/` when running from source). If that folder is read-only (e.g., `C:\Program Files`), PKScope automatically uses your OS application support directory.

### Can I install both the stable and development Android builds?
Yes — when built from source, the `prod` flavor (`com.raptorclash.pkscope`) and `dev` flavor (`com.raptorclash.pkscope.dev`, *PKScope Dev*) install side-by-side with separate databases.

### Why are some Pokémon types different in older regional Dexes?
PKScope supports **historical type accuracy**. Older regional Dexes reflect the types that existed in that generation (for instance, before the Fairy type or Steel/Dark types were introduced).

---

## Live Tracking (OCR & Emulator Lua)

### `401 Unauthorized` or `No API token found` in `pkscope_tracker.lua`
1. Make sure the **PKScope Desktop GUI** is running and the Local Live API is enabled in **Settings → CLI, TUI & Local Live API**.
2. Verify `database/.runtime/server_session.json` exists next to your `database/` folder (or pass `PKSCOPE_DB_DIR` / `CONFIG.SESSION_FILE`).
3. If connecting over LAN (`0.0.0.0`), configure a custom Auth Token in Desktop Settings and paste it into `CONFIG.AUTH_TOKEN` inside `tool/pkscope_tracker.lua`.

### `404 No matching hunt` when Lua or CLI increments encounters
Either no Shiny Hunt is currently active, or **more than one** hunt is active at the same time. Create/resume a hunt, or specify the target hunt ID explicitly (`CONFIG.HUNT_ID` in Lua or `pkscope shiny inc --id <huntId>`).

### Socket errors in mGBA
Ensure your local firewall permits loopback TCP connections on port `59123` (or your configured port) and that `API_HOST` in `tool/pkscope_tracker.lua` matches the Desktop GUI setting.

### Why doesn't Lua work for Nintendo 3DS or Nintendo Switch games?
Modern consoles (Gen 6–9) rarely expose stable RAM scripting APIs in emulators. Use PKScope's built-in **Desktop Window OCR** or **Mobile Camera OCR Scanner** instead.

---

## CLI & Terminal UI (`pkscope-tui`)

### Characters or borders look broken in my SSH terminal or older console
Launch the TUI with the pure-ASCII `classic` profile and optionally disable color:
```bash
pkscope-tui --style classic --no-color
```

### Can I use `pkscope` and `pkscope-tui` while the Desktop GUI is closed?
Yes! Both automatically fall back to direct **SQLite WAL mode** (`--offline` also forces direct mode). Keep in mind that CLI/TUI must point to the same `database/` folder (via sibling layout or `--db-dir <path>` / `PKSCOPE_DB_DIR`).

---

Still stuck? Open a discussion or issue on [GitHub Issues](https://github.com/RaptorClash/pkscope/issues).
