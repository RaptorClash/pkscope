# PKScope Agent & Contributor Guidelines

PKScope is an offline-first Pokédex, Living Dex, and Shiny Hunt tracker built with Flutter and Dart (Android, Windows, Linux, Web), plus three Dart workspace packages (`pkscope_core`, `pkscope_cli`, `pkscope_tui`).

---

## 1. Context Budget & Hygiene (Read First)

Keep LLM context lean by avoiding generated, cached, and multi-language files unless your task specifically targets them.

### Do NOT Bulk-Read or Grep
- **Generated / localized Dart & JSON (`~8.2 MB`)**: `lib/i18n/strings_*.g.dart` and non-English `lib/i18n/strings_*.i18n.json`.
  - When editing copy, inspect only the relevant key block in `lib/i18n/strings_en.i18n.json` (and `strings_de.i18n.json` if needed), then regenerate via `dart run slang` (or `python tool/translate_all.py` for 13-language sync). Never hand-edit `*.g.dart`.
- **Translation cache (`~4.8 MB`)**: `tool/.translation_cache.json`.
- **Translated docs & release history**: `locales/`, `docs/locales/`, `docs/wiki/`, and `RELEASE_NOTES.md` (`~87 KB`).
- **Assets, builds & local runtime data**: `assets/`, `build/`, `coverage/`, `database/`, `.agents/teamwork/`, and `tool/data_pipeline/cache/`.

### Efficient Search, Read & Test Discipline
- **Scope searches**: Always target a specific directory (e.g. `lib/screens/dex/`, `packages/pkscope_core/lib/`) instead of grepping the entire repository root.
- **Read slices, not whole files**: Inspect only the relevant line range or symbol block in large files.
- **Run targeted tests while iterating**: During Red/Green TDD loops, run only the affected test file (`flutter test test/path/to/feature_test.dart`). Run the full suite only for the final Quality Gate.

---

## 2. Repository Map

- `lib/main.dart` — Flutter app entrypoint and startup wiring
- `lib/constants/` — App constants, Pokémon types, ball metadata, theme tokens
- `lib/data/` — SQLite database helpers, migrations, and data access layers
- `lib/models/` — Domain models (Dexes, Pokémon forms, Shiny Hunts, OCR, sync)
- `lib/providers/` — `Provider` state management
- `lib/screens/` & `lib/widgets/` — UI screens and reusable components
- `lib/services/` — Google Drive sync, local REST/WebSocket Live-API, OCR, backup/OTA
- `lib/utils/` — Calculators, formatters, validators, shared helpers
- `lib/i18n/` — `slang` localization sources (`strings_*.i18n.json`) & generated code (`*.g.dart`)
- `packages/pkscope_core/` — Shared pure-Dart core, API client, and SQLite logic
- `packages/pkscope_cli/` — `pkscope` CLI (`--json`, REPL `shell`, XLSX export)
- `packages/pkscope_tui/` — `pkscope-tui` Terminal UI
- `test/` — Unit, widget, database, i18n, and E2E tests
- `tool/` — Python release, i18n, screenshot, Lua tracker, and `data_pipeline/` scripts
- `docs/` — Architecture, API/CLI, Lua tracker, and Git/release workflow guides

---

## 3. On-Demand Documentation (Progressive Disclosure)

Load these tracked documents only when working on the corresponding subsystem:

| Topic | Document |
| :--- | :--- |
| State management (`Provider`), SQLite schema & migrations, Google Drive patch-merge sync | [`ARCHITECTURE.md`](ARCHITECTURE.md) |
| Local REST/WebSocket Live-API, security model, `pkscope` CLI & `pkscope-tui` | [`docs/CLI_AND_API.md`](docs/CLI_AND_API.md) |
| Emulator Lua scripts (mGBA, BizHawk, DeSmuME) | [`docs/LUA_TRACKER_GUIDE.md`](docs/LUA_TRACKER_GUIDE.md) |
| 3-branch Git flow (`main`, `release/*`, `feature/*`, `docs/*`), CI & releases | [`docs/GIT_WORKFLOW_AND_RELEASES.md`](docs/GIT_WORKFLOW_AND_RELEASES.md) |
| Version bumping, 13-language translation sync, screenshot automation | [`tool/README.md`](tool/README.md) |
| Offline PokéAPI parsing, scrapers, indexes & `pokedex.sqlite` pipeline | [`tool/data_pipeline/README.md`](tool/data_pipeline/README.md) |

---

## 4. Mandatory Engineering Workflow (5 Core Rules)

### 1. Strict TDD (Tests First)
- Never write or modify production code in `lib/` or `packages/*/lib/` before failing tests exist in `test/` (or `packages/*/test/`).
- Follow **Red → Green → Refactor** without exception:
  1. **Red**: Add deterministic tests covering expected behavior and edge cases; verify they fail first.
  2. **Green**: Implement the minimal clean change until targeted tests pass.
  3. **Refactor**: Clean up without introducing regressions.

### 2. Adversarial & Edge-Case Testing
- Never stop at the happy path. Test boundary and failure cases relevant to the change:
  - **Viewport & layout bounds**: Narrow screens (`320×480`), landscape orientation, and zero `RenderFlex` overflow errors.
  - **Empty & invalid states**: 0 boxes, empty search results, missing/null optional fields.
  - **Concurrency & rapid input**: Rapid repeated taps, cancelled gestures, out-of-order async responses.
  - **Runtime localization**: Switching locales (e.g. DE ↔ EN) dynamically at runtime.

### 3. UI Visual Alignment
- Before implementing new screens, widgets, dialogs, bottom sheets, or major layout changes, create a visual mockup first so layout, hierarchy, and interactions can be reviewed early:
  - Preferred: an interactive HTML prototype (e.g. a standalone `.html` file in the conversation's artifact directory) to test tabs, states, colors, and responsiveness.
  - Alternative: a detailed visual layout preview in the implementation plan.

### 4. Persistence, Migration & Sync Safety
- **Portable storage**: Store `user_data.sqlite` and `pokedex.sqlite` strictly inside `database/` (workspace root in dev, executable-relative or platform app-data in release) — never in the OS Documents directory.
- **Idempotent & reversible migrations**: Use guarded helpers such as `_addColumnIfNotExists` and support `onDowngrade` cleanly (`Up → Down → Up` without crashing).
- **Non-destructive writes**: Prefer explicit local updates/merges over `ConflictAlgorithm.replace` so existing fields are not wiped.
- **Query performance**: Maintain indexes on large tables (`pokemon_moves`, `encounters`, `shiny_hunts`).
- **Cross-platform cloud sync**: Validate imported schemas dynamically via `PRAGMA table_info`, and use field-level patch-merging on Google Drive uploads so unknown fields from newer app versions on other devices are preserved.

### 5. Zero-Tolerance Quality Gate
A task is complete only when **all** of the following pass cleanly:
1. `flutter test` passes with **100% pass rate** (0 failures, 0 errors).
2. `flutter analyze` reports **0 errors, 0 warnings, and 0 lints**.
3. If any package under `packages/` was modified, `dart test` and `dart analyze` also pass with 0 issues inside that package.

---

## 5. Complex Changes & Communication

- **3-Role Committee for complex changes**: For multi-module features, DB migrations, or sync changes, separate responsibilities into:
  1. **Test Architect** — defines TDD specs and adversarial boundary tests.
  2. **Core Developer** — implements minimal clean code and indexes.
  3. **QA Adversary & Gatekeeper** — stress-tests edge cases, audits query plans, and signs off on the Quality Gate.
- **Milestone-focused updates**: Avoid noisy per-tool chatter. Report concise progress at phase transitions (e.g. Red tests ready → Implementation → Final verification) and emit a brief heartbeat on long-running suites or builds.

---

## 6. Common Commands

```powershell
# Setup & localization codegen
flutter pub get
dart run slang

# Targeted TDD iteration (preferred during development)
flutter test test/path/to/specific_test.dart

# Fast Go-style cached test runner (skips unchanged passing tests via .dart_tool/pkscope_test_cache.json)
.\tool\test.ps1                          # Windows wrapper (or: python tool/test_cached.py)
python tool/test_cached.py test/models/  # Cache-aware subset run
python tool/test_cached.py --why test/models/pokemon_test.dart
python tool/test_cached.py --failed      # Only uncached / previously failing tests
python tool/test_cached.py --no-cache    # Force full uncached run

# Final Quality Gate (root app — use full uncached run before final sign-off)
flutter test
flutter analyze

# Workspace packages (when touched)
dart test packages/pkscope_core
dart analyze packages/pkscope_core packages/pkscope_cli packages/pkscope_tui
```
