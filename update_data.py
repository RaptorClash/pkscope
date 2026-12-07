"""Automated scraper and updater for Pokédex reference assets.

Fetches external web documentation, HTML tables, and Excel sheets (Bulbapedia,
PokéWiki, Bisafans) into the `tool/data_pipeline/` directory and synchronizes Git submodules
prior to executing database compilation (`tool/data_pipeline/build_database.py`).
"""

import argparse
import os
from pathlib import Path
import ssl
import subprocess
import sys
import time
import urllib.request

REPO_ROOT = Path(__file__).resolve().parent
PIPELINE_DIR = REPO_ROOT / "tool" / "data_pipeline"
MIN_DOWNLOAD_BYTES = 2048
BLOCK_MARKERS = (
    b"Just a moment...",
    b"Attention Required! | Cloudflare",
    b"cf-browser-verification",
    b"Access denied | ",
)

DOWNLOADS = [
    {
        "url": "https://bulbapedia.bulbagarden.net/wiki/List_of_Ribbons_in_the_games",
        "filename": "List of Ribbons in the games - Bulbapedia, the community-driven Pokémon encyclopedia.html",
    },
    {
        "url": "https://www.pokewiki.de/Liste_aller_B%C3%A4nder",
        "filename": "Liste aller Bänder – PokéWiki.html",
    },
    {"url": "https://www.pokewiki.de/Zeichen", "filename": "Zeichen – PokéWiki.html"},
    {
        "url": "https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/export?format=xlsx",
        "filename": "Legal_Matching_Pokeballs.xlsx",
    },
    {
        "url": "https://bulbapedia.bulbagarden.net/wiki/In-game_trade",
        "filename": "In-game trade - Bulbapedia.html",
    },
    {
        "url": "https://bulbapedia.bulbagarden.net/wiki/Gift_Pok%C3%A9mon",
        "filename": "Gift Pokémon - Bulbapedia.html",
    },
    {
        "url": "https://www.pokewiki.de/Tausch",
        "filename": "Tausch – PokéWiki.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/sonne-mond/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon Sonne Mond - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/schwarz-2-weiss-2/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon Schwarz 2 Weiß 2 - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/omega-rubin-alpha-saphir/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon Omega Rubin Alpha Saphir - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/pikachu-evoli/tausche-geschenke.php",
        "filename": "Tausche Geschenke Pikachu Evoli - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/schild-schwert/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon Schild Schwert - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/strahlender-diamant-leuchtende-perle/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon Strahlender Diamant Leuchtende Perle - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/karmesin-purpur/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon Karmesin Purpur - Bisafans.html",
    },
    {
        "url": "https://www.bisafans.de/spiele/editionen/z-a/geschenkte-pokemon.php",
        "filename": "Geschenkte Pokémon ZA - Bisafans.html",
    },
    {
        "url": "https://www.pokewiki.de/Ns_Pok%C3%A9mon",
        "filename": "Ns Pokémon – PokéWiki.html",
    },
    {
        "url": "https://www.pokewiki.de/Geschlechtsunterschiede",
        "filename": "Geschlechtsunterschiede – PokéWiki.html",
    },
    {
        "url": "https://bulbapedia.bulbagarden.net/wiki/List_of_Pok%C3%A9mon_with_gender_differences",
        "filename": "List of Pokémon with gender differences - Bulbapedia, the community-driven Pokémon encyclopedia.html",
    },
    {
        "url": "https://www.pokewiki.de/Schillernde_Pok%C3%A9mon",
        "filename": "Schillernde Pokémon – PokéWiki.html",
    },
]


def download_file(url, filepath, retries=2, timeout=30):
    """Downloads [url] atomically to [filepath], rejecting tiny or anti-bot error pages."""
    print(f"Lade herunter: {filepath}...")
    req = urllib.request.Request(
        url, headers={"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"}
    )

    ctx = ssl.create_default_context()
    tmp_path = f"{filepath}.tmp"

    for attempt in range(1, retries + 2):
        try:
            with urllib.request.urlopen(req, context=ctx, timeout=timeout) as response:
                status = getattr(response, "status", 200)
                if status != 200:
                    raise RuntimeError(f"Unexpected HTTP status {status}")
                payload = response.read()

            if len(payload) < MIN_DOWNLOAD_BYTES:
                raise RuntimeError(
                    f"Download too small ({len(payload)} bytes < {MIN_DOWNLOAD_BYTES})"
                )

            if str(filepath).lower().endswith(".xlsx") and payload[:4] != b"PK\x03\x04":
                raise RuntimeError("Invalid XLSX payload (missing ZIP PK magic header)")

            sample = payload[:8192]
            for marker in BLOCK_MARKERS:
                if marker in sample:
                    raise RuntimeError(f"Blocked/anti-bot page detected ({marker!r})")

            with open(tmp_path, "wb") as f:
                f.write(payload)
            os.replace(tmp_path, filepath)
            print(" -> Erfolgreich!")
            return True
        except Exception as e:
            if os.path.exists(tmp_path):
                try:
                    os.remove(tmp_path)
                except OSError:
                    pass
            if attempt <= retries:
                print(f" -> Versuch {attempt} fehlgeschlagen ({e}), wiederhole...")
                time.sleep(2)
            else:
                print(
                    f" -> Fehler beim Download (bestehende Datei bleibt unverändert): {e}"
                )
    return False


def main():
    """Executes file downloads and updates git submodules."""
    parser = argparse.ArgumentParser(
        description="Lädt externe Pokémon-Referenzdaten und aktualisiert Git-Submodule."
    )
    parser.add_argument(
        "--remote-submodules",
        action="store_true",
        help="Aktualisiert Git-Submodule auf die neuesten Remote-Commits (für CI-Läufe).",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Bricht mit Exit-Code != 0 ab, sobald irgendein Download fehlschlägt.",
    )
    args = parser.parse_args()

    PIPELINE_DIR.mkdir(parents=True, exist_ok=True)

    print("=== DATEIEN WERDEN HERUNTERGELADEN ===")
    failures = 0
    missing_failures = 0
    for item in DOWNLOADS:
        filepath = PIPELINE_DIR / item["filename"]
        if not download_file(item["url"], str(filepath)):
            failures += 1
            if not filepath.exists():
                missing_failures += 1

    print("\n=== GIT SUBMODULES WERDEN AKTUALISIERT ===")
    try:
        sub_cmd = ["git", "submodule", "update", "--init", "--recursive"]
        if args.remote_submodules:
            sub_cmd.append("--remote")
        subprocess.run(sub_cmd, cwd=str(REPO_ROOT), check=True)
        print(" -> Submodules erfolgreich auf den neuesten Stand gebracht!")
    except Exception as e:
        print(f"FEHLER beim Aktualisieren der Submodules: {e}")
        raise SystemExit(1)

    if missing_failures > 0:
        print(
            f"\n[ERROR] {missing_failures} Download(s) fehlgeschlagen und keine lokale Cache-Datei vorhanden.",
            file=sys.stderr,
        )
        raise SystemExit(1)

    if failures > 0 and args.strict:
        print(
            f"\n[ERROR] {failures} Download(s) fehlgeschlagen (--strict aktiv).",
            file=sys.stderr,
        )
        raise SystemExit(1)

    if failures > 0:
        print(f"\n[!] Hinweis: {failures} Download(s) fehlgeschlagen; bestehende Cache-Dateien wurden beibehalten.")
        if os.environ.get("GITHUB_ACTIONS") == "true":
            print(
                f"::warning::{failures} external data download(s) failed; reused cached repository files."
            )

    print(
        "\nUpdater erfolgreich beendet! Du kannst nun 'python tool/data_pipeline/build_database.py' ausführen."
    )


if __name__ == "__main__":
    main()
