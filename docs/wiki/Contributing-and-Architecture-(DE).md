> 🌐 **Language / Sprache:** [🇬🇧 English](Contributing-and-Architecture) | **🇩🇪 Deutsch**

# 🛠️ Mitwirken & Architektur

Beiträge — von fehlenden Fundorten, historischen Typ-Korrekturen und Matching-Ball-Ergänzungen bis hin zu neuen Features — sind über Issues und Pull Requests jederzeit willkommen.

---

## 1. Architektur-Überblick

PKScope nutzt einen **Dart Pub Workspace** (`pubspec.yaml`) mit sauber geschichtetem Flutter-Frontend und Python-Automatisierung:

* **`packages/pkscope_core`:** Reine Dart-Geschäftslogik, `AppIdentity`, Datenmodelle, `sqflite_common`-DAOs, SQLite-WAL-Support, Rechner, i18n-Kern und API-Client.
* **`packages/pkscope_cli` & `packages/pkscope_tui`:** Native `pkscope`-CLI und flimmerfreie `pkscope-tui` auf Basis von `pkscope_core`.
* **`lib/`:** Flutter-UI (`Provider`-State mit `UnmodifiableListView`, `BoxActionDelegate`, Isolate-Worker `DexBoxPacker` / `DexEntryBuilder` / `IsolateTranslator`, `LocalApiServer` und `GoogleDriveSyncCoordinator`).
* **`tool/data_pipeline/`:** Deterministische Python-Pipeline zur Erzeugung von `assets/db/pokedex.sqlite` aus PokéAPI und gepflegten Tabellen.
* **`tool/translate_all.py`:** Automatisierte Übersetzungs-Pipeline für alle 13 UI-Sprachen und Markdown-Dokumentation.

---

## 2. Entwicklungsregeln & Quality Gate

Alle Code-Beiträge folgen den Richtlinien in [`AGENTS.md`](https://github.com/RaptorClash/pkscope/blob/main/AGENTS.md):
1. **Striktes TDD (Erst Tests, dann Code):** Zuerst fehlschlagende Tests in `test/` schreiben, bevor Produktionscode in `lib/` oder `packages/` geändert wird.
2. **Adversarial Testing:** Randfälle wie leere Zustände, extreme Bildschirm-/Terminalgrößen, abgebrochene Gesten und Sprachwechsel zur Laufzeit testen.
3. **UI-Prototyp vor UI-Code:** Größere UI-Features starten mit einem interaktiven HTML-Prototyp.
4. **Zero-Tolerance Quality Gate:** Jeder Stand muss mit **0 Fehlern** und **0 Analyzer-Warnungen** durchlaufen:
   ```bash
   dart analyze --fatal-infos packages/pkscope_core packages/pkscope_cli packages/pkscope_tui
   dart analyze --fatal-infos
   flutter test
   python -m unittest discover -s test/tool
   ```

---

## 3. Git-Branch-Modell

PKScope nutzt ein per CI abgesichertes 3-Branch-Modell:
* `main` — Ausschließlich stabile Releases (sowie `docs/*`-Branches für Doku- und Wiki-Updates).
* `release/<x.y.z>` — Staging-Branch für Features und Beta-Pre-Releases.
* `feature/*`, `fix/*`, `chore/*`, `docs/*` — Kurzlebige Arbeits-Branches, die per Pull Request gemergt werden.

---

## 4. Weiterführende Repository-Dokumentation

* [Architektur-Leitfaden (`ARCHITECTURE.md`)](https://github.com/RaptorClash/pkscope/blob/main/ARCHITECTURE.md)
* [Agent-Richtlinien & Qualitätsstandards (`AGENTS.md`)](https://github.com/RaptorClash/pkscope/blob/main/AGENTS.md)
* [Git-Workflow & Release-Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](https://github.com/RaptorClash/pkscope/blob/main/docs/GIT_WORKFLOW_AND_RELEASES.md)
* [CLI, TUI & Lokale Live-API (`docs/CLI_AND_API.md`)](https://github.com/RaptorClash/pkscope/blob/main/docs/CLI_AND_API.md)
* [Emulator-Lua-Tracker-Guide (`docs/LUA_TRACKER_GUIDE.md`)](https://github.com/RaptorClash/pkscope/blob/main/docs/LUA_TRACKER_GUIDE.md)
* [Datenbank-Pipeline (`tool/data_pipeline/README.md`)](https://github.com/RaptorClash/pkscope/blob/main/tool/data_pipeline/README.md)
* [Entwickler- & Release-Tools (`tool/README.md`)](https://github.com/RaptorClash/pkscope/blob/main/tool/README.md)

### Wiki-Änderungen lokal vorab prüfen
Dieses Wiki liegt in [`docs/wiki/`](https://github.com/RaptorClash/pkscope/tree/main/docs/wiki) und wird beim Merge in `main` automatisch ins GitHub-Wiki synchronisiert. Für eine lokale Live-Vorschau vor dem PR:
```bash
python tool/preview_wiki.py
```
