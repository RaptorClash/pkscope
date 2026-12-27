"""Unit tests for Legal_Matching_Pokeballs.xlsx parsing and form-key alignment."""

from __future__ import annotations

import sqlite3
import sys
import unittest
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent
REPO_ROOT = PIPELINE_DIR.parent.parent
DB_PATH = REPO_ROOT / "assets" / "db" / "pokedex.sqlite"

sys.path.insert(0, str(PIPELINE_DIR))
import build_database  # noqa: E402
from database_constants import resolve_cached_web_file  # noqa: E402

EXCEL_PATH = resolve_cached_web_file("Legal_Matching_Pokeballs.xlsx")


class TestMatchingBallsParser(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if not EXCEL_PATH.exists():
            raise unittest.SkipTest(
                f"Missing cached Excel file ({EXCEL_PATH}). Run 'python update_data.py' to populate tool/data_pipeline/cache/web/."
            )
        assert DB_PATH.exists(), f"Missing reference DB: {DB_PATH}"
        conn = sqlite3.connect(f"{DB_PATH.resolve().as_uri()}?mode=ro", uri=True)
        try:
            cls.forms_by_pid: dict[int, set[str]] = {}
            for pid, name in conn.execute("SELECT pokemon_id, name FROM forms"):
                cls.forms_by_pid.setdefault(int(pid), set()).add(str(name))
        finally:
            conn.close()

    def test_numeric_names_do_not_overwrite_base_entries(self) -> None:
        raw_balls, key_to_url = build_database.parse_matching_balls_workbook(
            str(EXCEL_PATH)
        )
        self.assertGreaterEqual(len(key_to_url), 25)

        for uid, expected_first_ball in [
            ("2_normal", "friend_ball"),
            ("10_normal", "nest_ball"),
            ("50_normal", "nest_ball"),
            ("78_normal", "fast_ball"),
            ("638_normal", "net_ball"),
        ]:
            self.assertIn(uid, raw_balls, f"Missing {uid}")
            self.assertNotEqual(
                raw_balls[uid]["normal"],
                "any_ball",
                f"{uid} was overwritten with any_ball",
            )
            self.assertIn(expected_first_ball, raw_balls[uid]["normal"].split(","))

    def test_vivillon_sheet_parses_all_20_forms_with_matching_shiny(self) -> None:
        import openpyxl

        wb = openpyxl.load_workbook(str(EXCEL_PATH), data_only=False)
        url_to_key, _ = build_database.load_ball_url_maps(wb)
        vivillon = build_database.parse_vivillon_sheet(wb, url_to_key)

        expected_forms = {f"666_{name}" for name in self.forms_by_pid[666]}
        self.assertEqual(len(expected_forms), 20)
        self.assertEqual(set(vivillon.keys()), expected_forms)

        for uid, data in vivillon.items():
            self.assertNotEqual(data["normal"], "any_ball", f"{uid} normal missing")
            self.assertNotEqual(data["shiny"], "any_ball", f"{uid} shiny missing")
            self.assertEqual(
                data["normal"],
                data["shiny"],
                f"{uid} shiny balls must match normal balls per sheet note",
            )

        self.assertEqual(vivillon["666_poke-ball"]["normal"], "poke_ball,cherish_ball")
        self.assertEqual(
            vivillon["666_fancy"]["normal"], "heal_ball,timer_ball,cherish_ball"
        )

    def test_alcremie_sheet_parses_all_63_forms_and_shiny_row(self) -> None:
        import openpyxl

        wb = openpyxl.load_workbook(str(EXCEL_PATH), data_only=False)
        url_to_key, _ = build_database.load_ball_url_maps(wb)
        alcremie = build_database.parse_alcremie_sheet(wb, url_to_key)

        expected_forms = {
            f"869_{name}" for name in self.forms_by_pid[869] if name != "gmax"
        }
        self.assertEqual(len(expected_forms), 63)
        self.assertEqual(set(alcremie.keys()), expected_forms)

        for uid, data in alcremie.items():
            self.assertNotEqual(data["normal"], "any_ball", f"{uid} normal missing")
            self.assertNotEqual(data["shiny"], "any_ball", f"{uid} shiny missing")

        # Vanilla Cream + Strawberry Sweet => poke_ball (deduplicated)
        self.assertEqual(
            alcremie["869_vanilla-cream-strawberry-sweet"]["normal"], "poke_ball"
        )
        # Vanilla Cream + Love Sweet => poke_ball,love_ball
        self.assertEqual(
            alcremie["869_vanilla-cream-love-sweet"]["normal"], "poke_ball,love_ball"
        )
        # Shiny row => luxury_ball + sweet ball
        self.assertEqual(
            alcremie["869_vanilla-cream-strawberry-sweet"]["shiny"],
            "luxury_ball,poke_ball",
        )
        self.assertEqual(
            alcremie["869_ruby-cream-love-sweet"]["shiny"], "luxury_ball,love_ball"
        )

    def test_normalize_and_expand_eliminates_orphans_and_maps_aliases(self) -> None:
        raw_balls, _ = build_database.parse_matching_balls_workbook(str(EXCEL_PATH))
        normalized = build_database.normalize_and_expand_matching_balls(
            raw_balls, self.forms_by_pid
        )

        # Paldea Tauros
        self.assertEqual(normalized["128_paldea-combat-breed"]["normal"], "luxury_ball")
        self.assertEqual(
            normalized["128_paldea-blaze-breed"]["normal"], "luxury_ball,repeat_ball"
        )
        self.assertEqual(
            normalized["128_paldea-aqua-breed"]["normal"],
            "luxury_ball,dive_ball,heavy_ball",
        )

        # Furfrou typo fix
        self.assertEqual(normalized["676_pharaoh"]["normal"], "great_ball,net_ball")
        self.assertNotIn("676_pharoah", normalized)

        # Zygarde 10% and 50%
        self.assertEqual(normalized["718_10"]["normal"], "dusk_ball,friend_ball")
        self.assertEqual(
            normalized["718_10-power-construct"]["normal"], "dusk_ball,friend_ball"
        )
        self.assertEqual(normalized["718_50"]["normal"], "dusk_ball,friend_ball")
        self.assertEqual(
            normalized["718_50-power-construct"]["normal"], "dusk_ball,friend_ball"
        )

        # Necrozma, Calyrex, Squawkabilly, Ogerpon
        for uid in [
            "800_dusk",
            "800_dawn",
            "898_ice",
            "898_shadow",
            "931_green-plumage",
            "931_blue-plumage",
            "931_yellow-plumage",
            "931_white-plumage",
            "1017_normal",
            "1017_wellspring-mask",
            "1017_hearthflame-mask",
            "1017_cornerstone-mask",
        ]:
            self.assertIn(uid, normalized, f"Missing aliased form {uid}")
            self.assertNotEqual(normalized[uid]["normal"], "any_ball")

        # Unfezant true gender override retained
        self.assertIn("521_m", normalized)
        self.assertIn("521_f", normalized)
        self.assertIn("521_normal", normalized)
        self.assertNotEqual(normalized["521_m"]["normal"], normalized["521_f"]["normal"])

        # Multi-form expansions
        for uid in [
            "201_a",
            "201_exclamation",
            "555_galar-standard",
            "555_galar-zen",
            "647_ordinary",
            "647_resolute",
            "649_burn",
            "649_douse",
            "710_super",
            "711_small",
            "854_antique",
            "855_phony",
            "888_crowned",
            "889_crowned",
            "893_dada",
            "925_family-of-three",
            "1012_artisan",
            "1013_masterpiece",
            "493_fire",
            "493_unknown",
            "773_steel",
            "869_gmax",
            "252_vc_glitch",
            "257_vc_glitch",
        ]:
            self.assertIn(uid, normalized, f"Missing expanded/fallback form {uid}")
            self.assertNotEqual(normalized[uid]["normal"], "any_ball")

        # Orphan keys removed
        for orphan in [
            "201_all",
            "493_plates",
            "555_galar",
            "647_both",
            "649_all-drives",
            "710_all",
            "711_all",
            "773_all",
            "854_both",
            "855_both",
            "888_both",
            "889_both",
            "893_both",
            "925_both",
            "1012_both",
            "1013_both",
            "412_normal",
            "487_normal",
            "666_normal",
            "869_normal",
            "521_male",
            "521_female",
        ]:
            self.assertNotIn(orphan, normalized, f"Orphan key remained: {orphan}")

        # Full parity check: every form has a row and no unexpected orphans exist
        all_forms = {
            f"{pid}_{name}"
            for pid, names in self.forms_by_pid.items()
            for name in names
        }
        self.assertTrue(
            all_forms.issubset(normalized.keys()),
            f"Missing forms: {sorted(all_forms - set(normalized.keys()))[:20]}",
        )

        allowed_gender_overrides = {"521_m", "521_f"}
        extra_keys = set(normalized.keys()) - all_forms
        self.assertEqual(
            extra_keys,
            allowed_gender_overrides,
            f"Unexpected orphan keys: {sorted(extra_keys)}",
        )

        any_ball_normal = [
            uid for uid, data in normalized.items() if data["normal"] == "any_ball"
        ]
        self.assertEqual(any_ball_normal, [], f"Unexpected any_ball normal: {any_ball_normal[:20]}")

    def test_synthetic_multi_form_and_numeric_name_protection(self) -> None:
        raw = {
            "201_all": {"normal": "dusk_ball", "shiny": "moon_ball"},
            "676_pharoah": {"normal": "great_ball,net_ball", "shiny": "great_ball,net_ball"},
            "521_male": {"normal": "luxury_ball,dusk_ball", "shiny": "luxury_ball"},
            "521_female": {"normal": "luxury_ball", "shiny": "luxury_ball"},
            "412_normal": {"normal": "nest_ball", "shiny": "dive_ball"},
            "718_10%": {"normal": "dusk_ball", "shiny": "friend_ball"},
            "718_normal": {"normal": "dusk_ball", "shiny": "friend_ball"},
        }
        forms = {
            201: {"a", "b"},
            412: {"plant", "sandy", "trash"},
            521: {"normal"},
            676: {"natural", "pharaoh"},
            718: {"10", "10-power-construct", "50", "50-power-construct", "complete"},
        }
        res = build_database.normalize_and_expand_matching_balls(raw, forms)
        self.assertEqual(res["201_a"]["normal"], "dusk_ball")
        self.assertEqual(res["201_b"]["normal"], "dusk_ball")
        self.assertNotIn("201_all", res)
        self.assertEqual(res["676_pharaoh"]["normal"], "great_ball,net_ball")
        self.assertNotIn("676_pharoah", res)
        self.assertIn("521_m", res)
        self.assertIn("521_f", res)
        self.assertNotIn("412_normal", res)
        self.assertEqual(res["412_plant"]["normal"], "nest_ball")
        self.assertEqual(res["718_10-power-construct"]["normal"], "dusk_ball")
        self.assertEqual(res["718_50-power-construct"]["normal"], "dusk_ball")


if __name__ == "__main__":
    unittest.main()
