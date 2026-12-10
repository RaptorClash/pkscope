> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](Live-Tracking-OCR-and-Lua-(DE))

# 🎯 Live Tracking (OCR & Emulator Lua)

PKScope supports automatic encounter and catch tracking through three live methods depending on your platform and generation.

| Desktop OCR Tracker (Windows / Linux) | Mobile Camera OCR Scanner (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/ocr_scanner.webp) |

---

## 1. Desktop Window OCR (Windows & Linux)

Ideal for **Gen 6–9** or any emulator/capture card window where Lua scripting is unavailable:
1. Open PKScope's **OCR Tracker** in the Desktop GUI.
2. Select the target game or capture window (`pkscope tracker windows` can also inspect targets from the CLI).
3. Position the OCR scan region over the encounter/name area on screen.
4. PKScope recognizes species names and increments your active Shiny Hunt or marks catches automatically.

---

## 2. Mobile Camera OCR Scanner (Android)

Point your Android device camera at a handheld/TV screen or run side-by-side:
* Supports **Fullscreen**, **Split-Screen**, and **Picture-in-Picture (PiP)** modes.
* Uses on-device text recognition (`google_mlkit_text_recognition`) so scanning works completely offline.

---

## 3. Emulator Lua Tracker (Gen 1 – Gen 5)

For **Gen 1–5** ROMs in **mGBA**, **BizHawk**, and **DeSmuME**, PKScope ships with a language-independent Lua RAM tracker ([`tool/pkscope_tracker.lua`](https://github.com/RaptorClash/pkscope/blob/main/tool/pkscope_tracker.lua)). Because ROMs store species as universal numeric IDs in RAM, it works identically across English, German, French, Spanish, Italian, and Japanese ROMs.

### Supported Generations & Emulators

| Generation | Platform | Supported Titles / ROM Codes | Detection Method |
| :--- | :--- | :--- | :--- |
| **Gen 1** | GB | Red, Blue, Yellow (`POKEMON RED/BLUE/YELLOW`) | Header title + DV Shiny check |
| **Gen 2** | GBC | Gold, Silver, Crystal (`POKEMON_GLD/SLV`, `PM_CRYSTAL`) | Header title + DV Shiny check |
| **Gen 3** | GBA | FireRed (`BPR*`), LeafGreen (`BPG*`), Emerald (`BPE*`), Ruby (`AXV*`), Sapphire (`AXP*`) | 4-byte ROM code + PID/OTID XOR decryption |
| **Gen 4** | NDS | Diamond (`ADA*`), Pearl (`APA*`), Platinum (`CPU*`), HeartGold (`IPK*`), SoulSilver (`IPG*`) | Pointer-chain + PID/TID/SID Shiny check |
| **Gen 5** | NDS | Black (`IRB*`), White (`IRA*`), Black 2 (`IRE*`), White 2 (`IRD*`) | RAM addresses + PID/TID/SID Shiny check |

### Setup Steps
1. Start the **PKScope Desktop GUI** and ensure the **Local Live API** is running in **Settings → CLI, TUI & Local Live API** (default `127.0.0.1:59123`).
2. On loopback (`127.0.0.1`), `tool/pkscope_tracker.lua` automatically reads the Bearer token from `database/.runtime/server_session.json`.
   - For remote/LAN setups (`0.0.0.0`), set a custom token in Desktop Settings and paste it into `CONFIG.AUTH_TOKEN` inside `tool/pkscope_tracker.lua`.
3. Load `tool/pkscope_tracker.lua` in your emulator:
   * **mGBA (Gen 1–3, recommended):** **Tools → Scripting...** → **File → Load script...**
   * **BizHawk:** **Tools → Lua Console** → **Script → Open Script...**
   * **DeSmuME (Gen 4–5):** **Tools → Lua Scripting → New Lua Script Window...** → select file → **Run**.

### Multi-Instance Hunting & ROM Hacks
* **Multi-Instance (e.g., 4× Starter Resets):** Duplicate the script or set `CONFIG.INSTANCE_ID` per window (`"emu_1"` … `"emu_4"`).
* **Auto Phase & Dex Sync:** Configure `CONFIG.HUNT_ID`, `CONFIG.DEX_ID`, `CONFIG.TARGET_SPECIES_ID`, and `CONFIG.AUTO_LOG_PHASE`.
* **ROM Hacks (`CUSTOM_PROFILE`):** Override memory addresses via `CONFIG.CUSTOM_PROFILE` without editing core tracker logic (see [`docs/LUA_TRACKER_GUIDE.md`](https://github.com/RaptorClash/pkscope/blob/main/docs/LUA_TRACKER_GUIDE.md)).

Next: [CLI, TUI & Local API](CLI-TUI-and-Local-API).
