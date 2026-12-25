#!/usr/bin/env python3
"""Unit tests for update_location_languages.py."""

from __future__ import annotations

import json
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import update_location_languages as ull  # noqa: E402


class TestUpdateLocationLanguages(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp_path = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _create_sample_db(self, path: Path, locations: list[str]) -> None:
        conn = sqlite3.connect(str(path))
        cur = conn.cursor()
        cur.execute(
            "CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT)"
        )
        for idx, loc in enumerate(locations, start=1):
            cur.execute(
                "INSERT INTO encounters VALUES (?, ?, ?, ?)",
                (idx, "gen_1", "red", f"{loc}|||walk|||5|||50"),
            )
        conn.commit()
        conn.close()

    def _create_sample_api_data(self, root: Path) -> Path:
        loc_dir = root / "location"
        entries = [
            (
                "1",
                {
                    "name": "canalave-city",
                    "names": [
                        {"language": {"name": "en"}, "name": "Canalave City"},
                        {"language": {"name": "de"}, "name": "Fleetburg"},
                        {"language": {"name": "fr"}, "name": "Joliberges"},
                        {"language": {"name": "es"}, "name": "Ciudad Canal"},
                        {"language": {"name": "es-419"}, "name": "Ciudad Canal"},
                        {"language": {"name": "it"}, "name": "Canalipoli"},
                        {"language": {"name": "ja"}, "name": "ミオシティ"},
                        {"language": {"name": "ja-hrkt"}, "name": "ミオシティ"},
                        {"language": {"name": "ko"}, "name": "운하시티"},
                        {"language": {"name": "zh-hans"}, "name": "水脉市"},
                        {"language": {"name": "zh-hant"}, "name": "水脈市"},
                    ],
                },
            ),
            (
                "2",
                {
                    "name": "viridian-forest",
                    "names": [
                        {"language": {"name": "en"}, "name": "Viridian Forest"},
                        {"language": {"name": "de"}, "name": "Vertania-Wald"},
                        {"language": {"name": "fr"}, "name": "Forêt de Jade"},
                        {"language": {"name": "ja-hrkt"}, "name": "トキワのもり"},
                    ],
                },
            ),
        ]
        for folder, payload in entries:
            d = loc_dir / folder
            d.mkdir(parents=True, exist_ok=True)
            (d / "index.json").write_text(json.dumps(payload), encoding="utf-8")
        return loc_dir

    def test_load_franchise_languages_includes_all_10_with_es_419(self) -> None:
        langs = ull.load_franchise_languages()
        codes = [l for l in langs]
        for expected in [
            "de",
            "en",
            "fr",
            "es",
            "es-419",
            "it",
            "ja",
            "ko",
            "zh-Hans",
            "zh-Hant",
        ]:
            self.assertIn(expected, codes)
        self.assertEqual(len(codes), 10)

    def test_generate_route_names_all_10_languages(self) -> None:
        route1 = ull.generate_algorithmic_route_names("Route 1")
        self.assertEqual(route1["en"], "Route 1")
        self.assertEqual(route1["de"], "Route 1")
        self.assertEqual(route1["fr"], "Route 1")
        self.assertEqual(route1["es"], "Ruta 1")
        self.assertEqual(route1["es-419"], "Ruta 1")
        self.assertEqual(route1["it"], "Percorso 1")
        self.assertEqual(route1["ja"], "1ばんどうろ")
        self.assertEqual(route1["ko"], "1번도로")
        self.assertEqual(route1["zh-Hans"], "1号道路")
        self.assertEqual(route1["zh-Hant"], "1號道路")

        sea = ull.generate_algorithmic_route_names("Sea Route 20")
        self.assertEqual(sea["de"], "Route 20")
        self.assertEqual(sea["es"], "Ruta 20")
        self.assertEqual(sea["it"], "Percorso 20")
        self.assertEqual(sea["fr"], "Chenal 20")

        regional = ull.generate_algorithmic_route_names("Kalos Route 13")
        self.assertEqual(regional["en"], "Kalos Route 13")
        self.assertEqual(regional["de"], "Route 13")
        self.assertEqual(regional["es-419"], "Ruta 13")
        self.assertEqual(regional["ja"], "13ばんどうろ")

        self.assertIsNone(ull.generate_algorithmic_route_names("Canalave City"))
        self.assertIsNone(ull.generate_algorithmic_route_names("Route 101 Area"))

    def test_update_database_creates_table_index_and_is_idempotent(self) -> None:
        db_path = self.tmp_path / "pokedex.sqlite"
        api_loc_dir = self._create_sample_api_data(self.tmp_path)
        self._create_sample_db(
            db_path,
            [
                "Canalave City (Gift)",
                "Viridian Forest",
                "Route 201",
                "Pallet Town",
            ],
        )

        # First run
        ull.update_database(db_path, api_location_dir=api_loc_dir)
        # Second run (idempotency check)
        ull.update_database(db_path, api_location_dir=api_loc_dir)

        conn = sqlite3.connect(str(db_path))
        cur = conn.cursor()

        # Table schema check
        cols = [r[1] for r in cur.execute("PRAGMA table_info(location_names)").fetchall()]
        self.assertEqual(cols, ["canonical_key", "lang_code", "display_name"])

        # Index check
        indexes = [
            r[1] for r in cur.execute("PRAGMA index_list(location_names)").fetchall()
        ]
        self.assertIn("idx_location_names_lang", indexes)

        # PokeAPI mapping check (all 10 langs incl. es-419)
        rows = dict(
            cur.execute(
                "SELECT lang_code, display_name FROM location_names WHERE canonical_key = ?",
                ("Canalave City",),
            ).fetchall()
        )
        self.assertEqual(rows["de"], "Fleetburg")
        self.assertEqual(rows["en"], "Canalave City")
        self.assertEqual(rows["fr"], "Joliberges")
        self.assertEqual(rows["es"], "Ciudad Canal")
        self.assertEqual(rows["es-419"], "Ciudad Canal")
        self.assertEqual(rows["it"], "Canalipoli")
        self.assertEqual(rows["ja"], "ミオシティ")
        self.assertEqual(rows["ko"], "운하시티")
        self.assertEqual(rows["zh-Hans"], "水脉市")
        self.assertEqual(rows["zh-Hant"], "水脈市")

        # ja-hrkt fallback to ja when ja missing
        vf = dict(
            cur.execute(
                "SELECT lang_code, display_name FROM location_names WHERE canonical_key = ?",
                ("Viridian Forest",),
            ).fetchall()
        )
        self.assertEqual(vf["ja"], "トキワのもり")
        self.assertEqual(vf["de"], "Vertania-Wald")

        # Algorithmic route check
        r201 = dict(
            cur.execute(
                "SELECT lang_code, display_name FROM location_names WHERE canonical_key = ?",
                ("Route 201",),
            ).fetchall()
        )
        self.assertEqual(r201["it"], "Percorso 201")
        self.assertEqual(r201["ja"], "201ばんどうろ")
        self.assertEqual(r201["ko"], "201번도로")
        self.assertEqual(r201["zh-Hans"], "201号道路")
        self.assertEqual(r201["zh-Hant"], "201號道路")

        # LocationTranslator German fallback check
        pt = dict(
            cur.execute(
                "SELECT lang_code, display_name FROM location_names WHERE canonical_key = ?",
                ("Pallet Town",),
            ).fetchall()
        )
        self.assertEqual(pt["de"], "Alabastia")
        self.assertEqual(pt["en"], "Pallet Town")

        # No duplicates
        total_rows = cur.execute("SELECT COUNT(*) FROM location_names").fetchone()[0]
        distinct_rows = cur.execute(
            "SELECT COUNT(*) FROM (SELECT DISTINCT canonical_key, lang_code FROM location_names)"
        ).fetchone()[0]
        self.assertEqual(total_rows, distinct_rows)

        conn.close()


if __name__ == "__main__":
    unittest.main()
