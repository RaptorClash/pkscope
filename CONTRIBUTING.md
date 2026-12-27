# Contributing to PKScope

Thank you for your interest in contributing to **PKScope**! Whether you are a Pokémon fan fixing a missing encounter location or a developer building a new feature, your help is welcome.

---

## Non-Developer Contributions (No Coding Required!)

You can help improve PKScope directly through GitHub — no setup needed:

* **Report missing or incorrect Pokémon data** (encounter locations, historical types, forms, or Matching Ball suggestions) using the [Pokémon Data Issue Template](.github/ISSUE_TEMPLATE/03_pokemon_data.yml).
* **Fix or improve translations** in any of PKScope's 13 supported languages using the [Translation / i18n Issue Template](.github/ISSUE_TEMPLATE/04_translation_i18n.yml).
* **Report bugs** or **suggest features** with the [Bug Report](.github/ISSUE_TEMPLATE/01_bug_report.yml) and [Feature Request](.github/ISSUE_TEMPLATE/02_feature_request.yml) templates.
* **Join the community** in [GitHub Discussions](https://github.com/RaptorClash/pkscope/discussions) to share Living Dex milestones, Shiny Hunts, and ideas.

---

## Developer Contributions

### 1. Branching Model
PKScope enforces branch flow rules via CI (see [`docs/GIT_WORKFLOW_AND_RELEASES.md`](docs/GIT_WORKFLOW_AND_RELEASES.md)):

* **Code changes** (`feature/*`, `fix/*`, `refactor/*`, `test/*`, `chore/*`, `ci/*`, `perf/*`, `build/*`, `style/*`) branch off and target the active **`release/x.y.z`** branch.
* **Documentation-only changes** (`docs/*`) and **urgent hotfixes** (`hotfix/*`) may target **`main`** directly.

### 2. Local Setup
```bash
git clone https://github.com/RaptorClash/pkscope.git
cd pkscope
flutter pub get
flutter run
```

Prerequisites:
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
* Dart SDK (bundled with Flutter)
* Python 3.10+ (optional — for data pipeline, translation sync, and screenshot scripts)

### 3. Workflow & Quality Gates
Please follow the engineering rules in [`AGENTS.md`](AGENTS.md):

1. **Tests First (TDD):** Write failing tests in `test/` (or `packages/*/test/`) before modifying production code in `lib/`.
2. **Localization:** Never hand-edit generated `lib/i18n/strings_*.g.dart` files. Edit `lib/i18n/strings_en.i18n.json` (and `strings_de.i18n.json` if needed), then run `dart run slang`.
3. **Quality Gate (must pass with 0 failures/warnings):**
   ```bash
   flutter test
   flutter analyze
   ```
   If you modify any workspace package under `packages/`, also run `dart test` and `dart analyze` for that package.

### 4. Opening a Pull Request
1. Keep PRs focused on a single bugfix, feature, or documentation change.
2. Fill out the [Pull Request Template](.github/PULL_REQUEST_TEMPLATE.md) and link related issues (`Fixes #123`).
3. Ensure CI checks pass before requesting a review.

---

## Code of Conduct
By participating in this project, you agree to abide by the [Code of Conduct](CODE_OF_CONDUCT.md).
