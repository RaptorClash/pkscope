import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(PIPELINE_DIR))

import build_database  # noqa: E402
from database_constants import resolve_cached_web_file  # noqa: E402


def _create_test_conn() -> sqlite3.Connection:
    conn = sqlite3.connect(":memory:")
    cur = conn.cursor()
    cur.executescript(
        """
        CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT);
        CREATE TABLE special_obtainable (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            pokemon_id INTEGER,
            game_version TEXT,
            obtain_type TEXT,
            form TEXT,
            location TEXT,
            npc_name TEXT,
            notes TEXT
        );
        CREATE TABLE shiny_locks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            pokemon_id INTEGER NOT NULL,
            form_name TEXT NOT NULL DEFAULT 'normal',
            game_version TEXT NOT NULL DEFAULT 'all',
            lock_type TEXT,
            notes TEXT,
            UNIQUE(pokemon_id, form_name, game_version)
        );
        """
    )
    species = [
        (25, "Pikachu", "Pikachu"),
        (133, "Evoli", "Eevee"),
        (150, "Mewtu", "Mewtwo"),
        (172, "Pichu", "Pichu"),
        (494, "Victini", "Victini"),
        (658, "Quajutsu", "Greninja"),
        (901, "Ursaluna", "Ursaluna"),
        (1007, "Koraidon", "Koraidon"),
        (1008, "Miraidon", "Miraidon"),
    ]
    cur.executemany("INSERT INTO pokemon (id, name_de, name_en) VALUES (?, ?, ?)", species)
    conn.commit()
    return conn


def _write_html(tmp_dir: Path, name: str, body: str) -> Path:
    path = tmp_dir / name
    path.write_text(f"<html><body>{body}</body></html>", encoding="utf-8")
    return path


class TestScrapeShinyLocks(unittest.TestCase):
    def test_matches_capitalized_schillernd_heading(self):
        html = """
        <div class="mw-parser-output">
          <h3>
            <span id="Pok.C3.A9mon.2C_die_niemals_Schillernd_sind"></span>
            <span class="mw-headline" id="Pokémon,_die_niemals_Schillernd_sind">Pokémon, die niemals Schillernd sind</span>
          </h3>
          <table>
            <tr><th>Edition</th><th>Pokémon</th></tr>
            <tr><td>Karmesin / Purpur</td><td><a title="Mewtu">Mewtu</a></td></tr>
          </table>
          <table>
            <tr>
              <td><a title="Koraidon">Koraidon</a></td>
              <td><a title="Miraidon">Miraidon</a></td>
            </tr>
          </table>
        </div>
        """
        with tempfile.TemporaryDirectory() as tmp:
            html_path = _write_html(Path(tmp), "capitalized.html", html)
            conn = _create_test_conn()
            try:
                locks = build_database.scrape_shiny_locks(str(html_path), conn.cursor())
                rows = conn.execute(
                    "SELECT pokemon_id, form_name, game_version, lock_type FROM shiny_locks"
                ).fetchall()
            finally:
                conn.close()

        self.assertGreaterEqual(len(locks), 3)
        self.assertIn((1007, "normal", "all", "global"), rows)
        self.assertIn((1008, "normal", "all", "global"), rows)
        self.assertIn((150, "normal", "Karmesin / Purpur", "edition"), rows)

    def test_matches_legacy_lowercase_heading(self):
        html = """
        <div class="mw-parser-output">
          <h3><span id="Pokémon,_die_niemals_schillernd_sind">Pokémon, die niemals schillernd sind</span></h3>
          <table>
            <tr><th>Edition</th><th>Pokémon</th></tr>
            <tr><td>SWSH</td><td><a title="Victini">Victini</a></td></tr>
          </table>
          <table>
            <tr><td><a title="Victini">Victini</a></td></tr>
          </table>
        </div>
        """
        with tempfile.TemporaryDirectory() as tmp:
            html_path = _write_html(Path(tmp), "lowercase.html", html)
            conn = _create_test_conn()
            try:
                build_database.scrape_shiny_locks(str(html_path), conn.cursor())
                rows = conn.execute(
                    "SELECT pokemon_id, lock_type FROM shiny_locks WHERE pokemon_id = 494"
                ).fetchall()
            finally:
                conn.close()

        self.assertIn((494, "global"), rows)
        self.assertIn((494, "edition"), rows)

    def test_matches_mw_heading_wrapper_and_stops_at_next_section(self):
        html = """
        <div class="mw-parser-output">
          <div class="mw-heading mw-heading3">
            <h3 id="Pokémon,_die_niemals_Schillernd_sind">Pokémon, die niemals Schillernd sind</h3>
          </div>
          <table>
            <tr><th>Edition</th><th>Pokémon</th></tr>
            <tr><td>Karmesin</td><td><a title="Koraidon">Koraidon</a></td></tr>
          </table>
          <table>
            <tr><td><a title="Miraidon">Miraidon</a></td></tr>
          </table>
          <div class="mw-heading mw-heading3">
            <h3 id="Nicht-Fangbare_Schillernde_Pokémon">Nicht-Fangbare Schillernde Pokémon</h3>
          </div>
          <table>
            <tr><td><a title="Victini">Victini</a></td></tr>
          </table>
        </div>
        """
        with tempfile.TemporaryDirectory() as tmp:
            html_path = _write_html(Path(tmp), "mw_heading.html", html)
            conn = _create_test_conn()
            try:
                build_database.scrape_shiny_locks(str(html_path), conn.cursor())
                rows = conn.execute(
                    "SELECT pokemon_id, lock_type FROM shiny_locks"
                ).fetchall()
            finally:
                conn.close()

        self.assertIn((1007, "edition"), rows)
        self.assertIn((1008, "global"), rows)
        self.assertNotIn((494, "global"), rows)
        self.assertNotIn((494, "edition"), rows)

    def test_edition_locks_reset_form_name_per_entry(self):
        html = """
        <div class="mw-parser-output">
          <h3><span id="Pokémon,_die_niemals_Schillernd_sind">Pokémon, die niemals Schillernd sind</span></h3>
          <table>
            <tr><th>Edition</th><th>Pokémon</th></tr>
            <tr>
              <td>HGSS / Kitakami</td>
              <td>
                <a title="Pichu">Strubbelohr-Pichu</a>
                <a title="Mewtu">Mewtu</a>
                <a title="Ursaluna">Blutmond-Ursaluna</a>
                <a title="Victini">Victini</a>
              </td>
            </tr>
          </table>
          <table>
            <tr><td><a title="Koraidon">Koraidon</a></td></tr>
          </table>
        </div>
        """
        with tempfile.TemporaryDirectory() as tmp:
            html_path = _write_html(Path(tmp), "form_reset.html", html)
            conn = _create_test_conn()
            try:
                build_database.scrape_shiny_locks(str(html_path), conn.cursor())
                rows = dict(
                    conn.execute(
                        "SELECT pokemon_id, form_name FROM shiny_locks WHERE lock_type = 'edition' AND pokemon_id IN (172, 150, 901, 494)"
                    ).fetchall()
                )
            finally:
                conn.close()

        self.assertEqual(rows.get(172), "spiky-eared")
        self.assertEqual(rows.get(150), "normal")
        self.assertEqual(rows.get(901), "bloodmoon")
        self.assertEqual(rows.get(494), "normal")

    def test_local_cached_pokewiki_html_yields_at_least_200_locks(self):
        local_html = resolve_cached_web_file("Schillernde Pokémon – PokéWiki.html")
        if not local_html.exists():
            self.skipTest(
                f"Missing cached HTML ({local_html}). Run 'python update_data.py' to populate tool/data_pipeline/cache/web/."
            )
        locks = build_database.scrape_shiny_locks(str(local_html))
        self.assertGreaterEqual(len(locks), 200)


if __name__ == "__main__":
    unittest.main()
