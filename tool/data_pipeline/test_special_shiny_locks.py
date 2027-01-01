"""Unit tests for special_obtainable shiny-lock classification, form normalization, and gift scraper fixes."""

import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import build_database  # noqa: E402
import validate_database  # noqa: E402
from special_shiny_locks import (  # noqa: E402
    classify_special_obtainable,
    normalize_gift_entry,
)


def _entry(
    pokemon_id: int,
    game_version: str,
    obtain_type: str = "gift",
    form: str = "normal",
    notes: str = "",
    is_n_pokemon: int = 0,
    method: str = "",
    level: int = 5,
    location: str = "",
) -> dict:
    return {
        "pokemon_id": pokemon_id,
        "obtain_type": obtain_type,
        "game_version": game_version,
        "form": form,
        "notes": notes,
        "is_n_pokemon": is_n_pokemon,
        "method": method,
        "level": level,
        "location": location,
    }


class TestClassifySpecialObtainable(unittest.TestCase):
    def test_n_pokemon_always_shiny_locked(self) -> None:
        self.assertEqual(
            classify_special_obtainable(
                _entry(509, "Schwarz 2 / Weiß 2", obtain_type="gift", is_n_pokemon=1)
            ),
            (1, 0),
        )

    def test_trades_locked_except_lgpe_alola(self) -> None:
        self.assertEqual(
            classify_special_obtainable(
                _entry(122, "Rot/Blau/Gelb", obtain_type="trade")
            ),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(
                _entry(26, "Let's Go, Pikachu! and Let's Go, Eevee!", obtain_type="trade", form="alola")
            ),
            (0, 0),
        )

    def test_gen1_yellow_starter_pikachu_locked_other_rby_unlocked(self) -> None:
        self.assertEqual(
            classify_special_obtainable(
                _entry(25, "Rot/Blau/Gelb", notes="Yellow only First partner Pokémon")
            ),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(
                _entry(25, "Rot/Blau/Gelb", notes="Red and Blue only First partner Pokémon", location="Professor Oak's Laboratory")
            ),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(1, "Rot/Blau/Gelb", notes="Red and Blue only")),
            (0, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(131, "Rot/Blau/Gelb", location="Silph Co. 7F")),
            (0, 0),
        )

    def test_gen2_odd_egg_is_not_guaranteed_shiny(self) -> None:
        self.assertEqual(
            classify_special_obtainable(
                _entry(172, "Gold/Silber/Kristall", notes="Odd Egg Increased chance of being Shiny")
            ),
            (0, 0),
        )

    def test_gen3_colosseum_ho_oh_locked_others_unlocked(self) -> None:
        self.assertEqual(
            classify_special_obtainable(_entry(250, "Colosseum")),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(311, "Colosseum")),
            (0, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(152, "XD: Gale of Darkness")),
            (0, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(131, "FireRed and LeafGreen")),
            (0, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(351, "Ruby, Sapphire, and Emerald")),
            (0, 0),
        )

    def test_gen4_gifts_unlocked(self) -> None:
        self.assertEqual(
            classify_special_obtainable(_entry(133, "Diamond, Pearl, and Platinum")),
            (0, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(236, "HeartGold and SoulSilver")),
            (0, 0),
        )

    def test_gen5_bw_b2w2_locks_and_guaranteed_shinies(self) -> None:
        self.assertEqual(
            classify_special_obtainable(_entry(570, "Black and White")),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(511, "Black and White")),
            (0, 0),
        )
        for pid in (570, 133, 585):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Black 2 and White 2")),
                (1, 0),
            )
        for pid in (443, 147):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Black 2 and White 2")),
                (0, 1),
            )

    def test_gen6_xy_oras_locks_and_unlocked_starters_fossils(self) -> None:
        for pid in (448, 131):
            self.assertEqual(classify_special_obtainable(_entry(pid, "X and Y")), (1, 0))
        for pid in (1, 4, 7, 650, 653, 656, 696, 698):
            self.assertEqual(classify_special_obtainable(_entry(pid, "X and Y")), (0, 0))
        self.assertEqual(
            classify_special_obtainable(_entry(25, "Omega Ruby and Alpha Sapphire", form="cosplay")),
            (1, 0),
        )
        for pid in (152, 374, 380, 381, 387, 495, 564):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Omega Ruby and Alpha Sapphire")),
                (0, 0),
            )

    def test_gen7_sm_usum_lgpe(self) -> None:
        for pid in (718, 789, 801, 658):
            self.assertEqual(classify_special_obtainable(_entry(pid, "Sun and Moon")), (1, 0))
            self.assertEqual(classify_special_obtainable(_entry(pid, "Ultra Sun and Ultra Moon")), (1, 0))
        self.assertEqual(
            classify_special_obtainable(
                _entry(20, "Ultra Sun and Ultra Moon", form="totem", notes="Collect at least 20 Totem Stickers")
            ),
            (1, 0),
        )
        for pid in (25, 138, 722, 772, 803):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Ultra Sun and Ultra Moon")),
                (0, 0),
            )
        self.assertEqual(
            classify_special_obtainable(
                _entry(25, "Let's Go, Pikachu! and Let's Go, Eevee!", form="starter")
            ),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(
                _entry(133, "Let's Go, Pikachu! and Let's Go, Eevee!", form="starter")
            ),
            (1, 0),
        )
        for pid in (1, 4, 7, 53, 59, 131, 137):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Let's Go, Pikachu! and Let's Go, Eevee!")),
                (0, 0),
            )

    def test_gen8_swsh_bdsp_pla(self) -> None:
        for pid in (1, 4, 7, 25, 133, 137, 772, 789, 803, 810, 813, 816, 848, 891):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Sword and Shield")),
                (1, 0),
                f"SwSh pid={pid} must be locked",
            )
        for pid in (880, 881, 882, 883):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Sword and Shield")),
                (0, 0),
                f"SwSh fossil pid={pid} must be huntable",
            )
        for pid in (151, 385):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Brilliant Diamond and Shining Pearl")),
                (1, 0),
            )
        for pid in (37, 155, 493, 501, 722):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Legends: Arceus")),
                (1, 0),
            )

    def test_gen9_sv_plza(self) -> None:
        self.assertEqual(
            classify_special_obtainable(
                _entry(446, "Pokémon Scarlet and Violet", notes="Ogre Oustin' Hard Difficulty")
            ),
            (0, 1),
        )
        for pid in (387, 390, 393):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Scarlet and Violet")),
                (0, 0),
            )
        for pid in (52, 58, 906, 909, 912, 1007, 1008):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Scarlet and Violet")),
                (1, 0),
            )
        for pid in (142, 696, 698):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Legends: Z-A")),
                (0, 0),
            )
        for pid in (1, 4, 7, 152, 158, 359, 448, 498, 618, 650, 653, 656, 665, 670, 720, 801, 809, 999):
            self.assertEqual(
                classify_special_obtainable(_entry(pid, "Pokémon Legends: Z-A")),
                (1, 0),
                f"PLZA gift pid={pid} must be locked",
            )

    def test_underleveled_locks(self) -> None:
        self.assertEqual(
            classify_special_obtainable(_entry(101, "Feuerrot / Blattgrün", obtain_type="underleveled", method="trade")),
            (1, 0),
        )
        self.assertEqual(
            classify_special_obtainable(_entry(68, "Schwarz / Weiß", obtain_type="underleveled", method="event")),
            (1, 0),
        )
        for gv in ("Pokémon XD", "Pokéwalker", "Pokémon Dream World", "My Pokémon Ranch"):
            self.assertEqual(
                classify_special_obtainable(_entry(229, gv, obtain_type="underleveled", method="spinoff")),
                (1, 0),
            )
        for method in ("wild", "sos", "raid"):
            self.assertEqual(
                classify_special_obtainable(_entry(373, "Sonne / Mond", obtain_type="underleveled", method=method)),
                (0, 0),
            )


class TestNormalizeGiftEntry(unittest.TestCase):
    def test_normalizes_missing_forms_across_gen6_to_gen9(self) -> None:
        self.assertEqual(normalize_gift_entry(_entry(25, "Omega Ruby and Alpha Sapphire"))["form"], "cosplay")
        self.assertEqual(
            normalize_gift_entry(_entry(25, "Let's Go, Pikachu! and Let's Go, Eevee!", notes="Partner Pokémon"))["form"],
            "starter",
        )
        self.assertEqual(
            normalize_gift_entry(_entry(133, "Let's Go, Pikachu! and Let's Go, Eevee!", notes="Partner Pokémon"))["form"],
            "starter",
        )
        self.assertEqual(
            normalize_gift_entry(_entry(37, "Pokémon Legends: Arceus", location="Whiteout Valley"))["form"],
            "alola",
        )
        self.assertEqual(
            normalize_gift_entry(_entry(52, "Pokémon Scarlet and Violet", notes="Salvatore"))["form"],
            "galar",
        )
        self.assertEqual(
            normalize_gift_entry(_entry(58, "Pokémon Scarlet and Violet", notes="Bloodmoon Beast"))["form"],
            "hisui",
        )
        self.assertEqual(
            normalize_gift_entry(_entry(670, "Pokémon Legends: Z-A", level=72, notes="Infinite Z-A Royale"))["form"],
            "eternal",
        )
        self.assertEqual(
            normalize_gift_entry(_entry(20, "Ultra Sun and Ultra Moon", notes="Collect at least 20 Totem Stickers"))["form"],
            "totem",
        )


class TestBulbapediaGiftScraperFixes(unittest.TestCase):
    def test_preserves_spaces_and_handles_lgpe_partner_rowspan(self) -> None:
        html = """
        <html><body>
          <h3><span class="mw-headline">Generation VII</span></h3>
          <h4><span class="mw-headline">Let's Go, Pikachu! and Let's Go, Eevee!</span></h4>
          <table class="roundy">
            <tr><th>Species</th><th>Received from</th><th>Location</th><th>Level</th><th>Notes</th></tr>
            <tr><td></td><td><a>Partner Pikachu</a></td><td></td><td>Professor Oak</td><td>Professor Oak's Laboratory</td><td>5</td><td>Let's Go, Pikachu! only<br>Partner Pokémon*</td></tr>
            <tr><td></td><td><a>Partner Eevee</a></td><td>Let's Go, Eevee! only<br>Partner Pokémon*</td></tr>
          </table>
          <h3><span class="mw-headline">Generation IX</span></h3>
          <h4><span class="mw-headline">Pokémon Scarlet and Violet</span></h4>
          <table class="roundy">
            <tr><th>Species</th><th>Received from</th><th>Location</th><th>Level</th><th>Notes</th></tr>
            <tr><td></td><td><a>Koraidon</a></td><td></td><td>Koraidon</td><td>Zero Lab</td><td>68</td><td>Pokémon Scarlet only.<br>Paradise Protection Protocol.</td></tr>
            <tr><td></td><td><a>Miraidon</a></td><td></td><td>Miraidon</td><td>Pokémon Violet only.<br>Paradise Protection Protocol.</td></tr>
          </table>
          <h4><span class="mw-headline">Pokémon Legends: Z-A</span></h4>
          <table class="roundy">
            <tr><th>Species</th><th>Received from</th><th>Location</th><th>Level</th><th>Notes</th></tr>
            <tr><td></td><td><a>Aerodactyl</a></td><td></td><td>Lab</td><td>Pokémon Research Lab 2F</td><td>20</td><td>First revival.<br>Repeat attempts can be Shiny.</td></tr>
          </table>
        </body></html>
        """
        name_map = {
            "Pikachu": 25,
            "Eevee": 133,
            "Koraidon": 1007,
            "Miraidon": 1008,
            "Aerodactyl": 142,
        }
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "gifts.html"
            p.write_text(html, encoding="utf-8")
            with mock.patch.object(
                build_database,
                "get_id_by_name",
                side_effect=lambda name: name_map.get(name, -1),
            ):
                gifts = build_database.scrape_bulbapedia_gifts(str(p))

        by_pid = {g["pokemon_id"]: g for g in gifts}
        self.assertIn(25, by_pid)
        self.assertIn(133, by_pid)
        self.assertEqual(by_pid[25]["form"], "starter")
        self.assertEqual(by_pid[133]["form"], "starter")
        self.assertIn("Pikachu", by_pid[25]["notes"])
        self.assertIn("Eevee", by_pid[133]["notes"])
        self.assertEqual(by_pid[1008]["location"], "Zero Lab")
        self.assertEqual(by_pid[1008]["level"], 68)
        self.assertIn("First revival. Repeat attempts can be Shiny.", by_pid[142]["notes"])


class TestValidateSpecialObtainables(unittest.TestCase):
    def _create_db(self, rows: list[tuple]) -> sqlite3.Connection:
        conn = sqlite3.connect(":memory:")
        conn.execute("CREATE TABLE pokemon (id INTEGER PRIMARY KEY)")
        for pid in (1, 142, 152, 696, 698, 810, 880, 906):
            conn.execute("INSERT INTO pokemon (id) VALUES (?)", (pid,))
        conn.execute(
            """
            CREATE TABLE special_obtainable (
                id INTEGER PRIMARY KEY,
                pokemon_id INTEGER,
                obtain_type TEXT,
                game_version TEXT,
                form TEXT,
                is_shiny_locked INTEGER DEFAULT 0,
                is_guaranteed_shiny INTEGER DEFAULT 0
            )
            """
        )
        conn.executemany(
            "INSERT INTO special_obtainable (pokemon_id, obtain_type, game_version, form, is_shiny_locked, is_guaranteed_shiny) VALUES (?, ?, ?, ?, ?, ?)",
            rows,
        )
        return conn

    def test_rejects_both_locked_and_guaranteed_shiny(self) -> None:
        conn = self._create_db([(906, "gift", "Pokémon Scarlet and Violet", "normal", 1, 1)])
        with self.assertRaises(validate_database.ValidationError):
            validate_database._validate_special_obtainables(conn)

    def test_rejects_null_flag(self) -> None:
        conn = self._create_db([(906, "gift", "Pokémon Scarlet and Violet", "normal", None, 0)])
        with self.assertRaises(validate_database.ValidationError):
            validate_database._validate_special_obtainables(conn)

    def test_passes_valid_flags_and_sanity_checks(self) -> None:
        conn = self._create_db([
            (906, "gift", "Pokémon Scarlet and Violet", "normal", 1, 0),
            (810, "gift", "Pokémon Sword and Shield", "normal", 1, 0),
            (152, "gift", "Pokémon Legends: Z-A", "normal", 1, 0),
            (880, "gift", "Pokémon Sword and Shield", "normal", 0, 0),
            (142, "gift", "Pokémon Legends: Z-A", "normal", 0, 0),
        ])
        validate_database._validate_special_obtainables(conn)


if __name__ == "__main__":
    unittest.main()
