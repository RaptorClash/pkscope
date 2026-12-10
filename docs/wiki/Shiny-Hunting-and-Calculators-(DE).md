> 🌐 **Language / Sprache:** [🇬🇧 English](Shiny-Hunting-and-Calculators) | **🇩🇪 Deutsch**

# ✨ Shiny Hunting & Rechner

PKScope verbindet ein übersichtliches Multi-Hunt-Dashboard mit generationsgenauen Rechnern und integrierten Hunt-Guides.

| Shiny-Hunt-Tracker | Neuen Shiny Hunt starten |
| :---: | :---: |
| ![Shiny-Hunt-Tracker](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/shiny_hunts_overview.webp) | ![Neuen Shiny Hunt starten](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/shiny_hunt_create.webp) |

---

## 1. Multi-Hunt-Dashboard & Phasen-Protokoll

* **Mehrere Hunts gleichzeitig:** Verfolge parallele Hunts über verschiedene Konsolen, Emulatoren oder Editionen hinweg in einem gemeinsamen Dashboard.
* **Editionen- & Methodenfilter:** Wähle Spiel und Methode (z. B. Soft Reset, Masuda-Methode, PokéRadar, Angler-Chaining, Quereinsteiger/SOS, Massenaufläufe, Dynamax-Abenteuer) inklusive automatischer Wahrscheinlichkeitsberechnung.
* **Phasen-Logging:** Ein anderes Shiny zuerst gefunden? Logge die Phase mit einem Klick, ohne deinen Gesamtfortschritt zu verlieren.
* **AFK-fähige Timer:** Timer bleiben bei Pausen sauber und lassen sich direkt mit dem [Live-Tracking (OCR & Lua)](Live-Tracking-OCR-and-Lua-(DE)) oder der [CLI & TUI](CLI-TUI-and-Local-API-(DE)) koppeln.
* **Schritt-für-Schritt-Guides:** Integrierte Anleitungen erklären Voraussetzungen, Schillerpin-Boni und Besonderheiten pro Methode.

| Multi-Hunt-Dashboard |
| :---: |
| ![Multi-Hunt-Dashboard](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/de/shiny_hunts_active.webp) |

---

## 2. Integrierte Rechner

Alle Rechner stehen sowohl in der App als auch über `pkscope calc` in der CLI bereit:

* **Generationsübergreifender Fangraten-Rechner:** Unterstützt klassische Formeln sowie *Pokémon-Legenden: Arceus* und *Pokémon-Legenden: Z-A* (inkl. KP-Anteil, Statusproblemen und Ball-Multiplikatoren).
* **Shiny-Zucht-Kettenrechner:** Berechnet mehrstufige Zuchtpfade (inklusive Ditto- und Baby-Pokémon-Zwischenschritten).
* **Wahrscheinlichkeits- & Rolls-Rechner:** Berechnet kumulative Chancen über Encounter-Zahlen und zusätzliche Shiny-Rolls (z. B. `pkscope calc odds --rolls 3 --odds 4096`).
* **Legale Matching-Ball-Empfehlungen:** Zeigt farblich passende und im Spiel legal erhältliche Pokébälle pro Pokémon und Form.

Weiter: Encounter automatisch zählen mit [Live-Tracking (OCR & Lua)](Live-Tracking-OCR-and-Lua-(DE)).
