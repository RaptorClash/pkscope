> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](Contributing-and-Architecture-(DE))

# 🛠️ Contributing & Architecture

Contributions — from missing encounter locations, historical type fixes, and Matching Ball corrections to new features — are welcome via Issues and Pull Requests.

---

## 1. Repository Architecture Overview

PKScope uses a **Dart Pub Workspace** (`pubspec.yaml`) combined with a layered Flutter frontend and Python maintenance tooling:

* **`packages/pkscope_core`:** Pure Dart business logic, `AppIdentity`, models, `sqflite_common` DAOs, SQLite WAL support, calculators, i18n core, and API client.
* **`packages/pkscope_cli` & `packages/pkscope_tui`:** Native `pkscope` CLI and double-buffered `pkscope-tui` binaries sharing `pkscope_core`.
* **`lib/`:** Flutter UI (`Provider` state with `UnmodifiableListView`, `BoxActionDelegate`, isolate workers `DexBoxPacker` / `DexEntryBuilder` / `IsolateTranslator`, `LocalApiServer`, and `GoogleDriveSyncCoordinator`).
* **`tool/data_pipeline/`:** Deterministic Python pipeline building `assets/db/pokedex.sqlite` from PokéAPI and curated spreadsheets.
* **`tool/translate_all.py`:** Automated 13-language translation pipeline for Slang UI strings and markdown docs.

---

## 2. Engineering Rules & Zero-Tolerance Quality Gate

All code contributions follow [`AGENTS.md`](https://github.com/RaptorClash/pkscope/blob/main/AGENTS.md):
1. **Strict TDD (Tests First):** Write failing tests in `test/` before writing or changing production code in `lib/` or `packages/`.
2. **Adversarial Testing:** Cover empty states, extreme screen/terminal dimensions, rapid cancellations, and runtime language switches.
3. **UI Prototypes First:** Complex UI additions start with an interactive HTML prototype before Flutter implementation.
4. **Zero-Tolerance Quality Gate:** Every change must pass with **0 failures** and **0 analyzer/lint issues**:
   ```bash
   dart analyze --fatal-infos packages/pkscope_core packages/pkscope_cli packages/pkscope_tui
   dart analyze --fatal-infos
   flutter test
   python -m unittest discover -s test/tool
   ```

---

## 3. Git Branching Model

PKScope follows a 3-branch flow enforced by CI:
* `main` — Stable published releases only (plus `docs/*` branches for documentation/wiki updates).
* `release/<x.y.z>` — Staging branch for features and beta pre-releases.
* `feature/*`, `fix/*`, `chore/*`, `docs/*` — Short-lived work branches merged via Pull Request.

---

## 4. Deep-Dive Repository Docs

* [Architecture Guide (`ARCHITECTURE.md`)](https://github.com/RaptorClash/pkscope/blob/main/ARCHITECTURE.md)
* [Agent Guidelines & Rules (`AGENTS.md`)](https://github.com/RaptorClash/pkscope/blob/main/AGENTS.md)
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](https://github.com/RaptorClash/pkscope/blob/main/docs/GIT_WORKFLOW_AND_RELEASES.md)
* [CLI, TUI & Local Live-API (`docs/CLI_AND_API.md`)](https://github.com/RaptorClash/pkscope/blob/main/docs/CLI_AND_API.md)
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](https://github.com/RaptorClash/pkscope/blob/main/docs/LUA_TRACKER_GUIDE.md)
* [Database Pipeline (`tool/data_pipeline/README.md`)](https://github.com/RaptorClash/pkscope/blob/main/tool/data_pipeline/README.md)
* [Developer & Release Tools (`tool/README.md`)](https://github.com/RaptorClash/pkscope/blob/main/tool/README.md)

### Previewing Wiki Edits Locally
This Wiki is maintained in [`docs/wiki/`](https://github.com/RaptorClash/pkscope/tree/main/docs/wiki) and synced automatically to GitHub Wiki on merges to `main`. Preview changes locally before opening a PR:
```bash
python tool/preview_wiki.py
```
