import json
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import parse_underleveled  # noqa: E402
import validate_database  # noqa: E402
from test_validate_database import create_minimal_valid_db  # noqa: E402


POKEMON_NAME_LOOKUP = {
    "tauboga": 17,
    "pidgeotto": 17,
    "tauboss": 18,
    "pidgeot": 18,
    "raichu": 26,
    "alola-raichu": 26,
    "lektrobal": 101,
    "electrode": 101,
    "garados": 130,
    "gyarados": 130,
    "dragoran": 149,
    "dragonite": 149,
    "brutalanda": 373,
    "salamence": 373,
    "noctuh": 164,
    "noctowl": 164,
    "gengar": 94,
    "despotar": 248,
    "tyranitar": 248,
    "turtok": 9,
    "blastoise": 9,
    "glurak": 6,
    "charizard": 6,
    "bisaflor": 3,
    "venusaur": 3,
    "machomei": 68,
    "machamp": 68,
    "magmar": 126,
    "rihornior": 464,
    "rhyperior": 464,
    "smettbo": 12,
    "butterfree": 12,
    "bibor": 15,
    "beedrill": 15,
}


SAMPLE_POKEWIKI_HTML = """
<html>
<body>
  <h2><span class="mw-headline">Wilde Pokémon</span></h2>
  <table>
    <tr>
      <th>Pokémon</th>
      <th>Level</th>
      <th>Reguläres Level</th>
      <th>Edition</th>
      <th>Fundort / Methode</th>
    </tr>
    <tr>
      <td>Tauboga</td>
      <td>Lv. 9</td>
      <td>Lv. 18</td>
      <td>Gelb</td>
      <td>Vertania-Wald</td>
    </tr>
    <tr>
      <td>Tauboga</td>
      <td>Lv. 7</td>
      <td>Lv. 18</td>
      <td>HeartGold / SoulSilver</td>
      <td>Route 31</td>
    </tr>
    <tr>
      <td>Tauboga</td>
      <td>Lv. 9</td>
      <td>Lv. 18</td>
      <td>HeartGold / SoulSilver</td>
      <td>Route 36</td>
    </tr>
    <tr>
      <td>Brutalanda</td>
      <td>Lv. 9–12</td>
      <td>Lv. 50</td>
      <td>Sonne / Mond</td>
      <td>Route 3 (SOS-Kampf)</td>
    </tr>
    <tr>
      <td>Raichu (Alola)</td>
      <td>Lv. 12</td>
      <td>Lv. 18</td>
      <td>Sonne / Mond</td>
      <td>Route 1 (SOS-Kampf)</td>
    </tr>
    <tr>
      <td>Gengar</td>
      <td>Lv. 15</td>
      <td>Lv. 25</td>
      <td>Schwert / Schild</td>
      <td>Naturzone (Dyna-Raid)</td>
    </tr>
    <tr>
      <td>Tauboga</td>
      <td>Lv. 5</td>
      <td>Lv. 18</td>
      <td>Pokémon GO</td>
      <td>Wild</td>
    </tr>
    <tr>
      <td>Dragoran</td>
      <td>Lv. 4</td>
      <td>Lv. 55</td>
      <td>Pokémon Ranger</td>
      <td>Fangkom-Mission</td>
    </tr>
  </table>

  <h2><span class="mw-headline">Tausch-Pokémon</span></h2>
  <table>
    <tr>
      <th>Pokémon</th>
      <th>Level</th>
      <th>Entwicklungslevel</th>
      <th>Spiel</th>
      <th>Ort</th>
    </tr>
    <tr>
      <td>Lektrobal</td>
      <td>Lv. 3</td>
      <td>Lv. 30</td>
      <td>Feuerrot / Blattgrün</td>
      <td>Zinnoberinsel (In-Game-Tausch)</td>
    </tr>
  </table>

  <h2><span class="mw-headline">Event-Verteilungen</span></h2>
  <table>
    <tr>
      <th>Pokémon</th>
      <th>Level</th>
      <th>Entwicklungslevel</th>
      <th>Spiel</th>
      <th>Anmerkung</th>
    </tr>
    <tr>
      <td>Dragoran</td>
      <td>Lv. 10</td>
      <td>Lv. 55</td>
      <td>Schwarz / Weiß</td>
      <td>Global Link Event-Verteilung</td>
    </tr>
  </table>

  <h2><span class="mw-headline">Spin-Offs</span></h2>
  <table>
    <tr>
      <th>Pokémon</th>
      <th>Level</th>
      <th>Entwicklungslevel</th>
      <th>Spiel</th>
      <th>Methode</th>
    </tr>
    <tr>
      <td>Garados</td>
      <td>Lv. 10</td>
      <td>Lv. 20</td>
      <td>Pokémon XD</td>
      <td>Crypto-Pokémon</td>
    </tr>
    <tr>
      <td>Noctuh</td>
      <td>Lv. 15</td>
      <td>Lv. 20</td>
      <td>Pokémon Colosseum</td>
      <td>Crypto-Pokémon</td>
    </tr>
    <tr>
      <td>Machomei</td>
      <td>Lv. 10</td>
      <td>Lv. 28</td>
      <td>Pokémon Box</td>
      <td>Übertragbares Geschenk</td>
    </tr>
    <tr>
      <td>Despotar</td>
      <td>Lv. 50</td>
      <td>Lv. 55</td>
      <td>My Pokémon Ranch</td>
      <td>Tausch-Event</td>
    </tr>
    <tr>
      <td>Glurak</td>
      <td>Lv. 5</td>
      <td>Lv. 36</td>
      <td>Pokémon Mystery Dungeon</td>
      <td>Dungeon</td>
    </tr>
    <tr>
      <td>Bisaflor</td>
      <td>Lv. 10</td>
      <td>Lv. 32</td>
      <td>Pokémon Masters EX</td>
      <td>Gefährtensuche</td>
    </tr>
  </table>

  <h2><span class="mw-headline">Trainer-Pokémon</span></h2>
  <table>
    <tr>
      <th>Pokémon</th>
      <th>Level</th>
      <th>Reguläres Level</th>
      <th>Spiel</th>
      <th>Trainer</th>
    </tr>
    <tr>
      <td>Tauboss</td>
      <td>Lv. 9</td>
      <td>Lv. 36</td>
      <td>Gold / Silber / Kristall</td>
      <td>Falk (Arenaleiter)</td>
    </tr>
    <tr>
      <td>Dragoran</td>
      <td>Lv. 47</td>
      <td>Lv. 55</td>
      <td>Gold / Silber / Kristall</td>
      <td>Siegfried (Champ)</td>
    </tr>
  </table>
</body>
</html>
"""


class TestParseUnderleveled(unittest.TestCase):
    def test_parses_mainline_and_transferable_spinoffs_and_excludes_banned(self):
        with tempfile.TemporaryDirectory() as tmp:
            html_path = Path(tmp) / "Unterlevelung – PokéWiki.html"
            html_path.write_text(SAMPLE_POKEWIKI_HTML, encoding="utf-8")

            entries = parse_underleveled.parse_pokewiki_underleveled(
                html_path,
                name_lookup=POKEMON_NAME_LOOKUP,
                fallback_path=None,
            )

            self.assertGreater(len(entries), 0)
            games_lower = [e["game_version"].lower() for e in entries]

            # Banned spin-offs & Trainer Pokémon must be excluded
            for g in games_lower:
                self.assertNotIn("pokémon go", g)
                self.assertNotIn("ranger", g)
                self.assertNotIn("mystery dungeon", g)
                self.assertNotIn("masters", g)
            self.assertFalse(
                any(e["pokemon_id"] == 18 for e in entries),
                "Falk's Pidgeot (trainer Pokémon) must be excluded",
            )
            self.assertFalse(
                any(e["pokemon_id"] == 149 and e["level"] == 47 for e in entries),
                "Lance's Dragonite (trainer Pokémon) must be excluded",
            )

            # Transferable spin-offs must be included
            self.assertTrue(any(e["pokemon_id"] == 130 and "xd" in e["game_version"].lower() for e in entries))
            self.assertTrue(any(e["pokemon_id"] == 164 and "colosseum" in e["game_version"].lower() for e in entries))
            self.assertTrue(any(e["pokemon_id"] == 68 and "box" in e["game_version"].lower() for e in entries))
            self.assertTrue(any(e["pokemon_id"] == 248 and "ranch" in e["game_version"].lower() for e in entries))

            # Event distribution must be included
            ev = [e for e in entries if e["pokemon_id"] == 149 and e["method"] == "event"]
            self.assertEqual(len(ev), 1)
            self.assertEqual(ev[0]["level"], 10)
            self.assertEqual(ev[0]["regular_evo_level"], 55)

            # Trade entry must be included
            tr = [e for e in entries if e["pokemon_id"] == 101 and e["method"] == "trade"]
            self.assertEqual(len(tr), 1)
            self.assertEqual(tr[0]["level"], 3)
            self.assertEqual(tr[0]["regular_evo_level"], 30)

            # SOS level range & form detection
            mence = [e for e in entries if e["pokemon_id"] == 373]
            self.assertEqual(len(mence), 1)
            self.assertEqual(mence[0]["method"], "sos")
            self.assertEqual(mence[0]["level"], 9)
            self.assertEqual(mence[0]["level_max"], 12)

            alola_raichu = [e for e in entries if e["pokemon_id"] == 26]
            self.assertEqual(len(alola_raichu), 1)
            self.assertEqual(alola_raichu[0]["form"], "alola")

            # Raid detection
            gengar = [e for e in entries if e["pokemon_id"] == 94]
            self.assertEqual(len(gengar), 1)
            self.assertEqual(gengar[0]["method"], "raid")

    def test_groups_same_pokemon_game_and_method_merging_locations_and_levels(self):
        with tempfile.TemporaryDirectory() as tmp:
            html_path = Path(tmp) / "Unterlevelung – PokéWiki.html"
            html_path.write_text(SAMPLE_POKEWIKI_HTML, encoding="utf-8")

            entries = parse_underleveled.parse_pokewiki_underleveled(
                html_path,
                name_lookup=POKEMON_NAME_LOOKUP,
                fallback_path=None,
            )

            pidgeotto_hgss = [
                e
                for e in entries
                if e["pokemon_id"] == 17 and "heartgold" in e["game_version"].lower()
            ]
            self.assertEqual(len(pidgeotto_hgss), 1)
            entry = pidgeotto_hgss[0]
            self.assertEqual(entry["level"], 7)
            self.assertEqual(entry["level_max"], 9)
            self.assertIn("Route 31", entry["location"])
            self.assertIn("Route 36", entry["location"])

            # Distinct game (Gelb) stays separate
            pidgeotto_yellow = [
                e
                for e in entries
                if e["pokemon_id"] == 17 and "gelb" in e["game_version"].lower()
            ]
            self.assertEqual(len(pidgeotto_yellow), 1)
            self.assertEqual(pidgeotto_yellow[0]["level"], 9)

    def test_keeps_distinct_methods_in_same_game_separate(self):
        raw = [
            {
                "pokemon_id": 17,
                "form": "normal",
                "game_version": "Sonne / Mond",
                "level": 9,
                "level_max": 0,
                "regular_evo_level": 18,
                "method": "wild",
                "location": "Route 1",
                "notes": "",
                "category": "wild",
            },
            {
                "pokemon_id": 17,
                "form": "normal",
                "game_version": "Sonne / Mond",
                "level": 10,
                "level_max": 0,
                "regular_evo_level": 18,
                "method": "sos",
                "location": "Route 2",
                "notes": "",
                "category": "sos",
            },
        ]
        grouped = parse_underleveled.group_underleveled_entries(raw)
        self.assertEqual(len(grouped), 2)
        self.assertEqual({e["method"] for e in grouped}, {"wild", "sos"})

    def test_loads_fallback_when_html_missing(self):
        fallback_path = Path(__file__).resolve().parent / "custom_underleveled_fallback.json"
        entries = parse_underleveled.parse_pokewiki_underleveled(
            Path("/nonexistent/Unterlevelung – PokéWiki.html"),
            name_lookup=POKEMON_NAME_LOOKUP,
            fallback_path=fallback_path,
        )
        self.assertGreaterEqual(len(entries), 30)
        for e in entries:
            self.assertEqual(e["obtain_type"], "underleveled")
            self.assertGreater(e["pokemon_id"], 0)
            self.assertGreater(e["level"], 0)
            if e["regular_evo_level"] > 0:
                self.assertLess(e["level"], e["regular_evo_level"])
            self.assertFalse(parse_underleveled.is_excluded_source(e["game_version"], e.get("notes", ""), e.get("location", "")))

    def test_is_excluded_source_blocks_banned_and_allows_transferable(self):
        self.assertTrue(parse_underleveled.is_excluded_source("Pokémon GO"))
        self.assertTrue(parse_underleveled.is_excluded_source("Pokémon Ranger: Finsternis über Almia"))
        self.assertTrue(parse_underleveled.is_excluded_source("Pokémon Mystery Dungeon: Team Rot"))
        self.assertTrue(parse_underleveled.is_excluded_source("Pokémon Shuffle"))
        self.assertTrue(parse_underleveled.is_excluded_source("Pokémon Masters EX"))
        self.assertTrue(parse_underleveled.is_excluded_source("Pokémon UNITE"))
        self.assertFalse(parse_underleveled.is_excluded_source("Pokémon Colosseum"))
        self.assertFalse(parse_underleveled.is_excluded_source("Pokémon XD: Der Dunkle Sturm"))
        self.assertFalse(parse_underleveled.is_excluded_source("Pokémon Box"))
        self.assertFalse(parse_underleveled.is_excluded_source("My Pokémon Ranch"))
        self.assertFalse(parse_underleveled.is_excluded_source("Pokéwalker"))
        self.assertFalse(parse_underleveled.is_excluded_source("Pokémon Dream World"))
        self.assertFalse(parse_underleveled.is_excluded_source("Gold / Silber / Kristall"))


class TestValidateUnderleveled(unittest.TestCase):
    def _create_db_with_special(self, path: Path, rows: list[tuple]) -> None:
        create_minimal_valid_db(path, extra_pokemon=20)
        conn = sqlite3.connect(str(path))
        cur = conn.cursor()
        cur.execute(
            """
            CREATE TABLE special_obtainable (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                pokemon_id INTEGER,
                given_pokemon_id INTEGER,
                obtain_type TEXT,
                game_version TEXT,
                location TEXT,
                npc_name TEXT,
                nickname TEXT,
                ot_name TEXT,
                level INTEGER,
                level_max INTEGER DEFAULT 0,
                regular_evo_level INTEGER DEFAULT 0,
                method TEXT DEFAULT '',
                category TEXT DEFAULT '',
                nature TEXT,
                ability TEXT,
                item TEXT,
                is_n_pokemon INTEGER DEFAULT 0,
                notes TEXT,
                form TEXT DEFAULT 'normal'
            )
            """
        )
        cur.executemany(
            """
            INSERT INTO special_obtainable
            (pokemon_id, given_pokemon_id, obtain_type, game_version, location,
             npc_name, nickname, ot_name, level, level_max, regular_evo_level,
             method, category, nature, ability, item, is_n_pokemon, notes, form)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            rows,
        )
        conn.commit()
        conn.close()

    def _row(self, pid=1, game="Gelb", level=9, evo_lvl=18, method="wild", loc="Vertania-Wald", notes=""):
        return (pid, -1, "underleveled", game, loc, "", "", "", level, 0, evo_lvl, method, method, "", "", "", 0, notes, "normal")

    def test_valid_underleveled_rows_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            db = Path(tmp) / "pokedex.sqlite"
            rows = [self._row(pid=1, game=f"Gelb {i}", level=9, evo_lvl=18) for i in range(30)]
            self._create_db_with_special(db, rows)
            conn = sqlite3.connect(str(db))
            try:
                validate_database._validate_underleveled(conn, skip_min_thresholds=False)
            finally:
                conn.close()

    def test_rejects_banned_pokemon_go_and_ranger(self):
        for bad_game in ("Pokémon GO", "Pokémon Ranger", "Pokémon Mystery Dungeon"):
            with tempfile.TemporaryDirectory() as tmp:
                db = Path(tmp) / "pokedex.sqlite"
                rows = [self._row(pid=1, game=bad_game, level=5, evo_lvl=18)]
                self._create_db_with_special(db, rows)
                conn = sqlite3.connect(str(db))
                try:
                    with self.assertRaises(validate_database.ValidationError):
                        validate_database._validate_underleveled(conn, skip_min_thresholds=True)
                finally:
                    conn.close()

    def test_rejects_invalid_pokemon_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            db = Path(tmp) / "pokedex.sqlite"
            rows = [self._row(pid=99999, game="Gelb", level=5, evo_lvl=18)]
            self._create_db_with_special(db, rows)
            conn = sqlite3.connect(str(db))
            try:
                with self.assertRaises(validate_database.ValidationError):
                    validate_database._validate_underleveled(conn, skip_min_thresholds=True)
            finally:
                conn.close()

    def test_rejects_level_not_below_regular_evo_level(self):
        with tempfile.TemporaryDirectory() as tmp:
            db = Path(tmp) / "pokedex.sqlite"
            rows = [self._row(pid=1, game="Gelb", level=18, evo_lvl=18)]
            self._create_db_with_special(db, rows)
            conn = sqlite3.connect(str(db))
            try:
                with self.assertRaises(validate_database.ValidationError):
                    validate_database._validate_underleveled(conn, skip_min_thresholds=True)
            finally:
                conn.close()

    def test_rejects_too_few_rows_when_thresholds_enforced(self):
        with tempfile.TemporaryDirectory() as tmp:
            db = Path(tmp) / "pokedex.sqlite"
            rows = [self._row(pid=1, game="Gelb", level=9, evo_lvl=18)]
            self._create_db_with_special(db, rows)
            conn = sqlite3.connect(str(db))
            try:
                with self.assertRaises(validate_database.ValidationError):
                    validate_database._validate_underleveled(conn, skip_min_thresholds=False)
            finally:
                conn.close()


if __name__ == "__main__":
    unittest.main()
