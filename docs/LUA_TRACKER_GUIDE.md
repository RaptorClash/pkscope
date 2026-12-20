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
| **Gen 1** | GB | Red, Blue, Yellow (`POKEMON RED/BLUE/YELLOW`) | Header title + DV Shiny check |
| **Gen 2** | GBC | Gold, Silver, Crystal (`POKEMON_GLD/SLV`, `PM_CRYSTAL`) | Header title + DV Shiny check |
| **Gen 3** | GBA | FireRed (`BPR*`), LeafGreen (`BPG*`), Emerald (`BPE*`), Ruby (`AXV*`), Sapphire (`AXP*`) | 4-byte ROM code + PID/OTID XOR decryption |
| **Gen 4** | NDS | Diamond (`ADA*`), Pearl (`APA*`), Platinum (`CPU*`), HeartGold (`IPK*`), SoulSilver (`IPG*`) | Pointer-chain + PID/TID/SID Shiny check |
| **Gen 5** | NDS | Black (`IRB*`), White (`IRA*`), Black 2 (`IRE*`), White 2 (`IRD*`) | RAM addresses (up to 3 slots via stride `0xDC` for Rotation/Triple battles) + HP/PID/TID/SID Shiny check |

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
4. If connecting to a custom host/port, verify `--url_post` / Lua HTTP permissions in BizHawk's config and set `CONFIG.AUTH_TOKEN` if needed.

### DeSmuME (Gen 4–5 NDS)
1. Load your NDS ROM in DeSmuME (with Lua support enabled).
2. Open **Tools → Lua Scripting → New Lua Script Window...**
3. Browse to `tool/pkscope_tracker.lua` and click **Run**.

---

## 4. Configuration Options (`CONFIG` block)

Edit the top of `tool/pkscope_tracker.lua`:

- `API_HOST` / `API_PORT`: Default `127.0.0.1:59123`.
- `SESSION_FILE`: Optional explicit path to `server_session.json` (auto-discovered via `PKSCOPE_DB_DIR` or `./database/.runtime/server_session.json`).
- `AUTH_TOKEN`: Manual Bearer token fallback when `server_session.json` is not on the same machine.
- `INSTANCE_ID`: Emulator slot ID (`"emu_1"` … `"emu_4"`).
- `HUNT_ID`: Target Shiny Hunt ID (leave `""` when only one hunt is active).
- `DEX_ID`: Target Dex ID (e.g. `"dex_kanto"`) to sync caught Pokémon automatically via `POST /api/dex/mark`.
- `TARGET_SPECIES_ID` & `AUTO_LOG_PHASE`: If a Shiny appears whose National Dex ID differs from `TARGET_SPECIES_ID`, logs a phase automatically via `POST /api/shiny/phase`.
- `PUSH_FOCUS`: When `true` (default), pushes all enemy slots (up to 3 in Gen 5 Rotation/Triple battles, deduplicated by PID so rotating never double-counts encounters; `inactive` marks fainted slots with `HP == 0`) directly into PKScope's Live-Fokus & Floating HUD via `POST /api/tracker/focus`.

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

- **`401 Unauthorized` or `No API token found`:** Ensure PKScope Desktop GUI is running and `SESSION_FILE` (or `PKSCOPE_DB_DIR`) points to `database/.runtime/server_session.json`, or set `CONFIG.AUTH_TOKEN`.
- **`404 No matching hunt`:** You either have no active Shiny Hunt or multiple active hunts; set `CONFIG.HUNT_ID` explicitly.
- **Socket errors in mGBA:** Confirm firewall rules allow loopback TCP on port `59123` and `API_HOST` matches Desktop Settings.
