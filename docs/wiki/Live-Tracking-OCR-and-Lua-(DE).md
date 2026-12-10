> 🌐 **Language / Sprache:** [🇬🇧 English](Live-Tracking-OCR-and-Lua) | **🇩🇪 Deutsch**

# 🎯 Live-Tracking (OCR & Emulator-Lua)

PKScope unterstützt je nach Plattform und Spielgeneration drei verschiedene Methoden zur automatischen Encounter- und Fang-Erkennung.

| Desktop-OCR-Tracker (Windows / Linux) | Mobile-Kamera-OCR-Scanner (Android) |
| :---: | :---: |
| ![Desktop-OCR-Tracker](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/ocr_desktop.webp) | ![Mobile-Kamera-OCR-Scanner](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/ocr_scanner.webp) |

---

## 1. Desktop-Fenster-OCR (Windows & Linux)

Ideal für **Gen 6–9** sowie Capture-Cards oder Emulatoren ohne Lua-Unterstützung:
1. Öffne den **OCR-Tracker** in der PKScope-Desktop-GUI.
2. Wähle das Ziel-Fenster aus (`pkscope tracker windows` zeigt verfügbare Fenster auch in der CLI).
3. Lege den Scan-Bereich auf den Namens-/Encounter-Bereich im Spiel.
4. PKScope erkennt Pokémon-Namen automatisch und erhöht deinen aktiven Shiny Hunt oder markiert Fänge.

---

## 2. Mobile-Kamera-OCR-Scanner (Android)

Richte die Smartphone-Kamera auf Konsole oder Bildschirm:
* Unterstützt **Vollbild**, **Split-Screen** und **Bild-in-Bild (PiP)**.
* Arbeitet komplett offline direkt auf dem Gerät (`google_mlkit_text_recognition`).

---

## 3. Emulator-Lua-Tracker (Gen 1 – Gen 5)

Für **Gen 1–5**-ROMs in **mGBA**, **BizHawk** und **DeSmuME** liefert PKScope das sprachunabhängige Lua-Skript [`tool/pkscope_tracker.lua`](https://github.com/RaptorClash/pkscope/blob/main/tool/pkscope_tracker.lua) mit. Da Pokémon-ROMs Spezies-IDs universell numerisch im RAM ablegen, funktioniert es gleichermaßen mit deutschen, englischen, französischen, spanischen, italienischen und japanischen ROMs.

### Unterstützte Generationen & Emulatoren

| Generation | Plattform | Unterstützte Titel / ROM-Codes | Erkennungsmethode |
| :--- | :--- | :--- | :--- |
| **Gen 1** | GB | Rot, Blau, Gelb (`POKEMON RED/BLUE/YELLOW`) | Header-Titel + DV-Shiny-Check |
| **Gen 2** | GBC | Gold, Silber, Kristall (`POKEMON_GLD/SLV`, `PM_CRYSTAL`) | Header-Titel + DV-Shiny-Check |
| **Gen 3** | GBA | Feuerrot (`BPR*`), Blattgrün (`BPG*`), Smaragd (`BPE*`), Rubin (`AXV*`), Saphir (`AXP*`) | 4-Byte-ROM-Code + PID/OTID-XOR-Entschlüsselung |
| **Gen 4** | NDS | Diamant (`ADA*`), Perl (`APA*`), Platin (`CPU*`), HeartGold (`IPK*`), SoulSilver (`IPG*`) | Pointer-Chain + PID/TID/SID-Shiny-Check |
| **Gen 5** | NDS | Schwarz (`IRB*`), Weiß (`IRA*`), Schwarz 2 (`IRE*`), Weiß 2 (`IRD*`) | RAM-Adressen + PID/TID/SID-Shiny-Check |

### Einrichtung
1. Starte die **PKScope-Desktop-GUI** und prüfe unter **Einstellungen → CLI, TUI & Lokale Live-API**, dass der Server läuft (Standard: `127.0.0.1:59123`).
2. Lokal (`127.0.0.1`) liest `tool/pkscope_tracker.lua` das Bearer-Token automatisch aus `database/.runtime/server_session.json`.
   - Bei LAN-/Remote-Betrieb (`0.0.0.0`) hinterlege ein eigenes Token in den Desktop-Einstellungen und trage es oben in `CONFIG.AUTH_TOKEN` in `tool/pkscope_tracker.lua` ein.
3. Lade `tool/pkscope_tracker.lua` im Emulator:
   * **mGBA (Gen 1–3, empfohlen):** **Tools → Scripting...** → **File → Load script...**
   * **BizHawk:** **Tools → Lua Console** → **Script → Open Script...**
   * **DeSmuME (Gen 4–5):** **Tools → Lua Scripting → New Lua Script Window...** → Datei wählen → **Run**.

### Multi-Instance-Hunting & ROM-Hacks
* **Multi-Instance (z. B. 4× Starter-Resets):** Skript duplizieren oder pro Fenster `CONFIG.INSTANCE_ID` setzen (`"emu_1"` … `"emu_4"`).
* **Automatische Phasen & Dex-Sync:** Über `CONFIG.HUNT_ID`, `CONFIG.DEX_ID`, `CONFIG.TARGET_SPECIES_ID` und `CONFIG.AUTO_LOG_PHASE` steuerbar.
* **ROM-Hacks (`CUSTOM_PROFILE`):** Abweichende RAM-Adressen lassen sich sauber über `CONFIG.CUSTOM_PROFILE` definieren (Details in [`docs/LUA_TRACKER_GUIDE.md`](https://github.com/RaptorClash/pkscope/blob/main/docs/LUA_TRACKER_GUIDE.md)).

Weiter: [CLI, TUI & Lokale API](CLI-TUI-and-Local-API-(DE)).
