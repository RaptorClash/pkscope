> 🌐 **Language / Sprache:** [🇬🇧 English](Installation-and-Setup) | **🇩🇪 Deutsch**

# 🚀 Installation & Einrichtung

Fertige Installationspakete stehen unter [GitHub Releases](https://github.com/RaptorClash/pkscope/releases) bereit. Alternativ lässt sich PKScope auf allen unterstützten Plattformen direkt aus dem Quellcode bauen.

---

## 1. Fertige Downloads (Endnutzer)

| Plattform | Paket | Hinweise |
| :--- | :--- | :--- |
| **Android** | `PKScope_V<version>.apk` | Basierend auf dem `prod`-Flavor (`com.raptorclash.pkscope`). Direkt über die APK installieren. |
| **Windows (Komplettpaket)** | `PKScope_V<version>_Windows.zip` | Portabler Ordner mit `PKScope.exe` im Hauptverzeichnis sowie `bin/pkscope.exe` und `bin/pkscope-tui.exe`. In einen beschreibbaren Ordner entpacken. |
| **Linux (AppImage)** | `PKScope_V<version>.AppImage` | Ausführbar machen (`chmod +x PKScope_V*.AppImage`) und starten. |
| **Linux (Archiv)** | `PKScope_V<version>.tar.gz` | Portables Archiv mit `PKScope`-GUI sowie `bin/pkscope` und `bin/pkscope-tui`. |
| **Headless CLI / TUI** | `PKScope_CLI_TUI_V<version>_Windows.zip`<br>`PKScope_CLI_TUI_V<version>_Linux.tar.gz` | Eigenständige `bin/pkscope` und `bin/pkscope-tui` inklusive `database/pokedex.sqlite` — funktioniert ohne installierte GUI. |
| **Web** | [GitHub Pages Web-App](https://raptorclash.github.io/pkscope/) | Läuft direkt im Browser über `sqflite_common_ffi_web`. |

> 💡 **CLI & TUI zum `PATH` hinzufügen:** Führe `bin/pkscope install-path` im entpackten Windows- oder Linux-Paket aus, um `bin/` automatisch in deinen Benutzer-`PATH` aufzunehmen (mit `--dry-run` vorab prüfbar).

---

## 2. Android-Flavors (`prod` vs. `dev`)

Beim Bauen aus dem Quellcode unterstützt PKScope zwei parallel installierbare Android-Flavors:
* **`prod` (`com.raptorclash.pkscope`)**: Offizielles Release-Paket.
* **`dev` (`com.raptorclash.pkscope.dev` — *PKScope Dev*)**: Eigenständige App-ID und getrennte Datenbank zum sicheren Testen neben deiner Haupt-Sammlung.

---

## 3. Portables Ordner- & Datenbank-Layout

Auf dem Desktop speichert PKScope alle Datenbanken portabel im Unterordner `database/` direkt neben der Programmdatei (bzw. in `<projekt_root>/database/` in der Entwicklung):
* `database/pokedex.sqlite` — Referenzdaten (Pokémon, Formen, Fundorte, Shiny-Locks, Fangraten).
* `database/user_data.sqlite` — Deine Dexes, Ordner, Fang-/Shiny-Status und Shiny Hunts.
* `database/.runtime/server_session.json` — Temporäres Loopback-Session-Token, solange die Desktop-GUI läuft.

*(Liegt die App in einem schreibgeschützten Ordner wie `C:\Program Files`, weicht PKScope automatisch auf das App-Daten-Verzeichnis des Betriebssystems aus.)*

---

## 4. Aus dem Quellcode bauen

### Voraussetzungen
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (`stable` Channel, Dart SDK `^3.12.2`)
* Python 3.10+ *(nur nötig für das Neu-Erstellen von `assets/db/pokedex.sqlite` oder Übersetzungs-/Screenshot-Skripte)*

### Befehle
```bash
git clone https://github.com/RaptorClash/pkscope.git
cd pkscope
flutter pub get
flutter run
```

**Plattform-Builds:**
```bash
# Android
flutter build apk --flavor prod --release
flutter build apk --flavor dev --release

# Desktop & Web
flutter build windows --release
flutter build linux --release
flutter build web --release

# CLI & TUI (funktioniert so auch unter macOS)
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

Weiter geht es mit [Living Dex & PC-Boxen](Living-Dex-and-Boxes-(DE)).
