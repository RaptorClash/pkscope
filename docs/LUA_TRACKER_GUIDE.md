# PKScope Emulator Lua Tracker Guide (`tool/pkscope_tracker.lua`)

PKScope includes a language-independent Lua RAM tracker (`tool/pkscope_tracker.lua`) for **Gen 1–5** games running in **mGBA**, **BizHawk**, and **DeSmuME**. Because Pokémon ROMs store species as universal numeric IDs in memory, the tracker works identically across German, English, French, Spanish, Italian, and Japanese ROMs.

> **Note for Gen 6+ (3DS / Nintendo Switch):** Modern consoles rarely expose stable Lua RAM scripting APIs. For Gen 6–9 games, use PKScope's built-in **Desktop OCR Scanner** or **Mobile Live-Scanner** instead.

---

## 1. Prerequisites

1. Start the **PKScope Desktop GUI**.
2. Open **Settings → CLI, TUI & Local Live API** and ensure the Local API server is running (default: `127.0.0.1:59123`).
3. On loopback (`127.0.0.1`), PKScope writes a secure session file automatically to:
   - `<db_dir>/.runtime/server_session.json` (e.g. `database/.runtime/server_session.json`).
   - `tool/pkscope_tracker.lua` reads this token automatically (`Authorization: Bearer <token>`).
   - For **LAN / remote** setups (`0.0.0.0`), configure a custom Auth Token in Desktop Settings and paste it into `CONFIG.AUTH_TOKEN` at the top of `tool/pkscope_tracker.lua`.

---

## 2. Supported Games (Gen 1 – Gen 5)

| Generation | Platform | Supported Titles / ROM Codes | Detection Method |
| :--- | :--- | :--- | :--- |
| **Gen 1** | GB | Red, Blue, Yellow (`POKEMON RED/BLUE/YELLOW`) | Header title + `wIsInBattle` (wild vs. trainer) + DV Shiny check + `wPokedexOwned` / `wBoxCount` catch detection |
| **Gen 2** | GBC | Gold, Silver, Crystal (`POKEMON_GLD`, `POKEMON_SLV`, `PM_CRYSTAL` — all regions/languages) | Region-agnostic header prefix + `wBattleMode` (wild vs. trainer) + DV Shiny check + `wPokedexOwned` catch detection |
| **Gen 3** | GBA | FireRed (`BPR*`), LeafGreen (`BPG*`), Emerald (`BPE*`), Ruby (`AXV*` IWRAM), Sapphire (`AXP*` IWRAM) | 4-byte ROM code + PID/OTID XOR decryption |
| **Gen 4** | NDS | Diamond (`ADA*`), Pearl (`APA*`), Platinum (`CPU*`), HeartGold (`IPK*`), SoulSilver (`IPG*`) | Pointer-chain + PRNG decryption & block unshuffle + strict 16-bit checksum + Block-A OTID Shiny check |
| **Gen 5** | NDS | Black (`IRB*`), White (`IRA*`), Black 2 (`IRE*`), White 2 (`IRD*`) | PRNG decryption & block unshuffle + strict 16-bit checksum + encrypted HP (`0x8E`) across up to 3 Rotation/Triple slots (`0xDC` stride) + Block-A OTID Shiny check (with `tidAddr` fallback) |

---

## 3. Emulator Setup

### mGBA (Recommended for Gen 1–3, Single & Multi-Instance)
1. Launch your Pokémon ROM in mGBA.
2. Open **Tools → Scripting...**
3. Click **File → Load script...** and select `tool/pkscope_tracker.lua`.
4. **Multi-Instance Hunting (e.g. 4× Starter Resets):**
   - Duplicate the script or edit `CONFIG.INSTANCE_ID` per window (`"emu_1"`, `"emu_2"`, `"emu_3"`, `"emu_4"`).
   - Every encounter sends `POST /api/shiny/inc` with its `instanceId` to your active hunt (or specify `CONFIG.HUNT_ID`).

### BizHawk
1. Load your ROM in BizHawk (`EmuHawk.exe`).
2. Open **Tools → Lua Console**.
3. Click **Script → Open Script...** and load `tool/pkscope_tracker.lua`.
4. By default (`TRANSPORT = "auto"`), BizHawk uses PKScope's built-in authenticated **file-spool bridge** (`<db_dir>/.runtime/lua_spool/`) automatically — no extra Python bridge or HTTP header hacks needed.
   - If you run a custom external HTTP bridge that injects `Authorization: Bearer <token>`, set `CONFIG.HTTP_BRIDGE_URL` (and optionally `CONFIG.TRANSPORT = "http_bridge"`).

### DeSmuME (Gen 4–5 NDS)
1. Load your NDS ROM in DeSmuME (with Lua support enabled).
2. Open **Tools → Lua Scripting → New Lua Script Window...**
3. Browse to `tool/pkscope_tracker.lua` and click **Run**.
4. Standard DeSmuME builds lack `socket.tcp` and `comm.httpPost`; with `TRANSPORT = "auto"`, the tracker automatically writes atomic, token-authenticated `.json` events into `<db_dir>/.runtime/lua_spool/` which PKScope Desktop processes in real time.

---

## 4. Configuration Options (`CONFIG` block)

Edit the top of `tool/pkscope_tracker.lua`:

- `API_HOST` / `API_PORT`: Default `127.0.0.1:59123`.
- `SESSION_FILE`: Optional explicit path to `server_session.json` (auto-discovered via `PKSCOPE_DB_DIR` or `./database/.runtime/server_session.json`). Cached in memory with a 30s TTL (so one-way file-spool clients also pick up rotated tokens after a Desktop restart) and reloaded immediately on `401` or connection errors.
- `AUTH_TOKEN`: Manual Bearer token fallback when `server_session.json` is not on the same machine.
- `TRANSPORT`: `"auto"` (default), `"socket"`, `"spool"`, or `"http_bridge"`. `"auto"` prefers `socket.tcp` (mGBA / LuaSocket), falls back to `http_bridge` if `HTTP_BRIDGE_URL` is set, and otherwise uses the built-in authenticated file spool (`lua_spool`) for BizHawk & DeSmuME.
- `SPOOL_DIR`: Optional override for the file-spool directory (auto-derived as `<dir_of_server_session.json>/lua_spool`).
- `HTTP_BRIDGE_URL`: Optional opt-in URL for an external HTTP bridge when using BizHawk `comm.httpPost` (responses are strictly checked for errors / non-`2xx` / `401`).
- `INSTANCE_ID`: Emulator slot ID (`"emu_1"` … `"emu_4"`).
- `HUNT_ID`: Target Shiny Hunt ID (leave `""` when only one hunt is active).
- `DEX_ID`: Target Dex ID (e.g. `"dex_kanto"`) to sync caught Pokémon automatically via `POST /api/dex/mark`.
- `TARGET_SPECIES_ID` & `AUTO_LOG_PHASE`: If a Shiny appears whose National Dex ID differs from `TARGET_SPECIES_ID`, logs a phase automatically via `POST /api/shiny/phase`.
- `PUSH_FOCUS`: When `true` (default), pushes all enemy slots (up to 3 in Gen 5 Rotation/Triple battles, deduplicated by PID so rotating never double-counts encounters; `inactive` marks fainted slots with `HP == 0`) directly into PKScope's Live-Fokus & Floating HUD via `POST /api/tracker/focus`.
- **Gen 1/2 Battle & Catch Semantics**:
  - `battleMode == 1` (wild): tracks encounters, Shiny phases, catches, and Live-Fokus.
  - `battleMode == 2` (trainer): displays enemies in Live-Fokus HUD only (never increments encounter/phase or marks catches).
  - `battleMode == 0` / `0xFF`: clears stale `enemySpeciesAddr` values and empties Live-Fokus.
  - Catch detection (`AUTO_MARK_CAUGHT`) fires at most once per wild battle when `wPokedexOwned` flips `0 -> 1` (handles full 6-mon parties going to PC Box), `partyCount` increases, or Gen 1 WRAM `wBoxCount` (`0xDA80`/`0xDA7F`) increases (handles duplicate/Shiny catches with a full party). In Gen 2, box counts reside in disabled SRAM and are intentionally not read.
- **Emulator-Core Guards**: `detectGameProfile()` checks the active core (`emu:platform()` in mGBA, `emu.getsystemid()` in BizHawk, NDS on DeSmuME) before probing `0x080000AC` (GBA), `0x023FFE0C` (NDS), or `0x0134` (GB/GBC) so foreign RAM buses are never read.

### Extending for ROM Hacks & Custom Revisions (`CUSTOM_PROFILE`)

If a ROM hack or specific localized revision shifts memory addresses, define `CONFIG.CUSTOM_PROFILE` without modifying the core script:

```lua
CUSTOM_PROFILE = {
  gen = 3,
  name = "Radical Red / Custom Hack",
  partyCountAddr = 0x02024029,
  partyAddr = 0x02024284,
  enemyAddr = 0x0202402C,
}
```

---

## 5. Troubleshooting

- **`401 Unauthorized` or `No API token found`:** Ensure PKScope Desktop GUI is running and `SESSION_FILE` (or `PKSCOPE_DB_DIR`) points to `database/.runtime/server_session.json`, or set `CONFIG.AUTH_TOKEN`. The tracker caches `server_session.json` in memory (refreshed automatically every 30s for file-spool clients) and reloads it immediately if a `401` or connection error occurs after a Desktop restart.
- **`404 No matching hunt`:** You either have no active Shiny Hunt or multiple active hunts; set `CONFIG.HUNT_ID` explicitly.
- **File-spool errors in BizHawk / DeSmuME (`Spool write failed`):** Ensure PKScope Desktop is running (which creates `database/.runtime/lua_spool/` automatically) or set `CONFIG.SPOOL_DIR` to the exact `.runtime/lua_spool` directory. Only the 4 tracker endpoints (`/api/shiny/inc`, `/api/shiny/phase`, `/api/dex/mark`, `/api/tracker/focus`) are accepted via spool; files must be ≤ 64 KB and carry the active session token.
- **Socket errors or timeouts in mGBA:** mGBA uses non-blocking sockets (`sock:add("received", ...)`). The tracker reads responses asynchronously and closes stalled sockets after ~180 frames (~3s). Confirm firewall rules allow loopback TCP on port `59123` and `API_HOST` matches Desktop Settings.

---

## 6. Running Unit Tests

The Lua tracker ships with a standalone unit test suite (`tool/test_pkscope_tracker.lua`) covering Gen 4/5 PRNG decryption & block unshuffle test vectors, strict checksum rejection, Gen 3 Ruby/Sapphire IWRAM addresses, language-independent Gen 2 detection, emulator-core header guards, and Gen 1/2 battle/6-mon catch state transitions:

```bash
# With native Lua 5.4 (used in CI)
lua5.4 tool/test_pkscope_tracker.lua

# Cross-platform runner (prefers native lua/luajit, falls back to Python lupa)
python tool/run_lua_tests.py
```
