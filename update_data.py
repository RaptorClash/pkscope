"""Automated scraper and updater for Pokédex reference assets.

Fetches external web documentation, HTML tables, and Excel sheets (Bulbapedia,
PokéWiki, Bisafans) into the `tool/data_pipeline/` directory and synchronizes Git submodules
prior to executing database compilation (`tool/data_pipeline/build_database.py`).
"""

import argparse
import os
import urllib.request
import subprocess
import ssl
import time

PIPELINE_DIR = os.path.join("tool", "data_pipeline")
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
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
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
    args = parser.parse_args()

    os.makedirs(PIPELINE_DIR, exist_ok=True)

    print("=== DATEIEN WERDEN HERUNTERGELADEN ===")
    failures = 0
    for item in DOWNLOADS:
        filepath = os.path.join(PIPELINE_DIR, item["filename"])
        if not download_file(item["url"], filepath):
            failures += 1

    print("\n=== GIT SUBMODULES WERDEN AKTUALISIERT ===")
    try:
        sub_cmd = ["git", "submodule", "update", "--init"]
        if args.remote_submodules:
            sub_cmd.append("--remote")
        subprocess.run(sub_cmd, check=True)
        print(" -> Submodules erfolgreich auf den neuesten Stand gebracht!")
    except Exception as e:
        print(f"FEHLER beim Aktualisieren der Submodules: {e}")
        raise SystemExit(1)

    if failures > 0:
        print(f"\n[!] Hinweis: {failures} Download(s) fehlgeschlagen; bestehende Cache-Dateien wurden beibehalten.")

    print(
        "\nUpdater erfolgreich beendet! Du kannst nun 'python tool/data_pipeline/build_database.py' ausführen."
    )


if __name__ == "__main__":
    main()
