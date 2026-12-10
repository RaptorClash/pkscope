> 🌐 **Language / Sprache:** **🇬🇧 English** | [🇩🇪 Deutsch](Installation-and-Setup-(DE))

# 🚀 Installation & Setup

PKScope provides prebuilt release packages on [GitHub Releases](https://github.com/RaptorClash/pkscope/releases) as well as full source-build support.

---

## 1. Prebuilt Downloads (End Users)

| Platform | Artifact | Notes |
| :--- | :--- | :--- |
| **Android** | `PKScope_V<version>.apk` | Built from the `prod` flavor (`com.raptorclash.pkscope`). Install via Android package installer (allow unknown sources if prompted). |
| **Windows (Full Bundle)** | `PKScope_V<version>_Windows.zip` | Portable folder containing `PKScope.exe` in root plus `bin/pkscope.exe` and `bin/pkscope-tui.exe`. Extract anywhere writable. |
| **Linux (AppImage)** | `PKScope_V<version>.AppImage` | Make executable (`chmod +x PKScope_V*.AppImage`) and run directly. |
| **Linux (Archive)** | `PKScope_V<version>.tar.gz` | Portable archive with `PKScope` GUI plus `bin/pkscope` and `bin/pkscope-tui`. |
| **Headless CLI / TUI** | `PKScope_CLI_TUI_V<version>_Windows.zip`<br>`PKScope_CLI_TUI_V<version>_Linux.tar.gz` | Standalone `bin/pkscope` and `bin/pkscope-tui` with bundled `database/pokedex.sqlite` — no GUI installation required. |
| **Web** | [GitHub Pages Web App](https://raptorclash.github.io/pkscope/) | Runs directly in modern browsers using `sqflite_common_ffi_web`. |

> 💡 **Adding CLI & TUI to PATH:** Run `bin/pkscope install-path` inside an extracted Windows or Linux bundle to add `bin/` to your user `PATH` automatically (use `--dry-run` to preview first).

---

## 2. Android Flavors (`prod` vs `dev`)

PKScope supports side-by-side Android installations when building from source:
* **`prod` (`com.raptorclash.pkscope`)**: Release package used for official APKs.
* **`dev` (`com.raptorclash.pkscope.dev` — *PKScope Dev*)**: Separate package ID and database space so you can test development builds alongside your live collection.

---

## 3. Portable Directory & Database Layout

On Desktop, PKScope keeps your databases portable inside a `database/` folder next to the executable (or in `<project_root>/database/` when running from source):
* `database/pokedex.sqlite` — Reference Pokémon, forms, encounters, shiny locks, and catch rates.
* `database/user_data.sqlite` — Your Dexes, folders, caught/shiny status, and shiny hunts.
* `database/.runtime/server_session.json` — Ephemeral loopback API session token created while the Desktop GUI is running.

*(If installed into a write-protected directory such as `C:\Program Files`, PKScope automatically falls back to your OS application support directory.)*

---

## 4. Building from Source

### Prerequisites
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (`stable` channel, Dart SDK `^3.12.2`)
* Python 3.10+ *(only needed if rebuilding `assets/db/pokedex.sqlite` or running translation/screenshot tools)*

### Commands
```bash
git clone https://github.com/RaptorClash/pkscope.git
cd pkscope
flutter pub get
flutter run
```

**Platform Builds:**
```bash
# Android
flutter build apk --flavor prod --release
flutter build apk --flavor dev --release

# Desktop & Web
flutter build windows --release
flutter build linux --release
flutter build web --release

# CLI & TUI (also works on macOS)
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

Next: Configure your first Dex in [Living Dex & PC Boxes](Living-Dex-and-Boxes).
