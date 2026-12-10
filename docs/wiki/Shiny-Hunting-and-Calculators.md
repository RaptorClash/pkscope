> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](Shiny-Hunting-and-Calculators-(DE))

# ✨ Shiny Hunting & Calculators

PKScope combines a dedicated multi-hunt Shiny dashboard with generation-accurate calculators and curated hunting guides.

| Shiny Hunt Tracker | Start New Shiny Hunt |
| :---: | :---: |
| ![Shiny Hunt Tracker](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/shiny_hunts_overview.webp) | ![Start New Shiny Hunt](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/shiny_hunt_create.webp) |

---

## 1. Multi-Hunt Dashboard & Phase Logging

* **Run Multiple Hunts Simultaneously:** Track parallel hunts across consoles, emulators, or different games in a unified multi-hunt dashboard.
* **Generation & Method Filtering:** Select your game edition and hunting method (e.g., Soft Reset, Masuda Method, Poké Radar, Chain Fishing, SOS, Mass Outbreaks, Dynamax Adventures) with automatic odds calculation.
* **Phase Logging:** Encountered a different Shiny first? Log a phase without losing your total progress, then continue seamlessly.
* **AFK-Aware Timers:** Hunt timers pause automatically or stay accurate when you step away, and you can connect hunts directly to [Live Tracking (OCR & Lua)](Live-Tracking-OCR-and-Lua) or the [CLI & TUI](CLI-TUI-and-Local-API).
* **Step-by-Step Hunting Guides:** Built-in guides explain requirements, Shiny Charm effects, and mechanics for each method.

| Multi-Hunt Dashboard |
| :---: |
| ![Multi-Hunt Dashboard](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/shiny_hunts_active.webp) |

---

## 2. Built-in Calculators

PKScope includes calculators both in the GUI and via `pkscope calc` in the CLI:

* **Cross-Generation Catch Rate Calculator:** Supports classic formulas as well as *Pokémon Legends: Arceus* and *Pokémon Legends: Z-A*, factoring in target HP, status conditions, and Poké Ball multipliers.
* **Shiny Breeding Chain Calculator:** Computes multi-step breeding paths (including Ditto and Baby Pokémon steps) to reach your target species cleanly.
* **Odds & Rolls Calculator:** Calculate cumulative probability across encounter counts and extra Shiny rolls (e.g., `pkscope calc odds --rolls 3 --odds 4096`).
* **Legal Matching Ball Recommendations:** Check which Poké Balls are legally obtainable for a species/form and match its color palette.

Next: Automate encounter counting with [Live Tracking (OCR & Lua)](Live-Tracking-OCR-and-Lua).
