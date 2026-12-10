> 🌐 **Language / Sprache:** [🇬🇧 English](FAQ-and-Troubleshooting) | **🇩🇪 Deutsch**

# ❓ FAQ & Fehlerbehebung

---

## Allgemein & Datenspeicherung

### Wo speichert PKScope meine Daten auf dem Desktop?
Im portablen Unterordner `database/` direkt neben `PKScope.exe` / `PKScope` (bzw. `<projekt_root>/database/` im Entwicklungsmodus). Ist der Programmordner schreibgeschützt (z. B. `C:\Program Files`), nutzt PKScope automatisch das App-Daten-Verzeichnis deines Betriebssystems.

### Kann ich Release- und Dev-Version auf Android parallel installieren?
Ja — beim Build aus dem Quellcode nutzen das `prod`-Flavor (`com.raptorclash.pkscope`) und das `dev`-Flavor (`com.raptorclash.pkscope.dev`, *PKScope Dev*) getrennte App-IDs und getrennte Datenbanken.

### Warum haben manche Pokémon in älteren Regional-Dexes andere Typen?
PKScope bildet **historische Typen** korrekt ab. Ältere Regional-Dexes zeigen die Typen der jeweiligen Generation (z. B. vor Einführung des Fee-, Stahl- oder Unlicht-Typs).

---

## Live-Tracking (OCR & Emulator-Lua)

### `401 Unauthorized` oder `No API token found` in `pkscope_tracker.lua`
1. Stelle sicher, dass die **PKScope-Desktop-GUI** läuft und die lokale Live-API unter **Einstellungen → CLI, TUI & Lokale Live-API** aktiv ist.
2. Prüfe, ob `database/.runtime/server_session.json` existiert (oder setze `PKSCOPE_DB_DIR` bzw. `CONFIG.SESSION_FILE`).
3. Im LAN-Modus (`0.0.0.0`) muss in den Desktop-Einstellungen ein eigenes Auth-Token gesetzt und in `CONFIG.AUTH_TOKEN` am Anfang von `tool/pkscope_tracker.lua` eingetragen werden.

### `404 No matching hunt` beim Hochzählen über Lua oder CLI
Entweder ist aktuell kein Shiny Hunt aktiv oder es laufen **mehrere** Hunts gleichzeitig. Starte einen Hunt oder gib die Ziel-ID explizit an (`CONFIG.HUNT_ID` in Lua bzw. `pkscope shiny inc --id <huntId>` in der CLI).

### Socket-Fehler in mGBA
Prüfe, ob die Firewall Loopback-TCP auf Port `59123` (bzw. deinem eingestellten Port) zulässt und `API_HOST` in `tool/pkscope_tracker.lua` mit den Desktop-Einstellungen übereinstimmt.

### Warum gibt es kein Lua-Tracking für Nintendo 3DS oder Switch?
Moderne Konsolen/Emulatoren (Gen 6–9) bieten meist keine stabilen Lua-RAM-Schnittstellen. Nutze für Gen 6–9 stattdessen den **Desktop-Fenster-OCR** oder den **Mobile-Kamera-OCR-Scanner**.

---

## CLI & Terminal-UI (`pkscope-tui`)

### Rahmen oder Zeichen sehen in SSH / älteren Terminals kaputt aus
Starte die TUI mit dem reinen ASCII-Profil `classic` (optional mit `--no-color`):
```bash
pkscope-tui --style classic --no-color
```

### Funktionieren `pkscope` und `pkscope-tui` auch bei geschlossener GUI?
Ja! Beide wechseln automatisch in den direkten **SQLite-WAL-Modus** (`--offline` erzwingt diesen Modus ebenfalls). Achte lediglich darauf, dass derselbe `database/`-Ordner verwendet wird (`--db-dir <pfad>` oder `PKSCOPE_DB_DIR`).

---

Noch Fragen? Erstelle gerne ein Ticket unter [GitHub Issues](https://github.com/RaptorClash/pkscope/issues).
