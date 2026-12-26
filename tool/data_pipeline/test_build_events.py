import datetime as dt
import json
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_events  # noqa: E402
import run_pipeline  # noqa: E402


class BuildEventsTests(unittest.TestCase):
    def _sample_mgdb_records(self) -> list[dict]:
        return [
            {
                "event_id": "g6_test_pikachu",
                "pokemon_id": 25,
                "form": "normal",
                "generation": 6,
                "game_versions": "xy,oras",
                "category": "MAIN_GEN6",
                "region_code": "EU",
                "distribution_type": "WIFI",
                "title_en": "Raw MGDB Pikachu",
                "title_de": "Raw MGDB Pikachu",
                "ot_name": "TEST",
                "trainer_id": "00123",
                "secret_id": "00456",
                "level": 50,
                "pokeball": "cherish",
                "ribbons_json": '["classic"]',
                "moves_json": '{"moves":["thunderbolt"],"relearn_moves":["celebrate"]}',
                "ability": "static",
                "nature": "jolly",
                "ivs_json": "{}",
                "evs_json": "{}",
                "held_item": "light-ball",
                "tera_type": "",
                "gender": "M",
                "shiny_type": "shiny_locked",
                "language_lock": "ANY_GAME_LANG",
                "events_gallery_path": "Released/Gen 6/Test Pikachu.wc6",
            },
            {
                "event_id": "go_should_be_excluded",
                "pokemon_id": 25,
                "form": "normal",
                "generation": 9,
                "game_versions": "pokemon_go",
                "category": "POKEMON_GO",
                "region_code": "GLOBAL",
                "distribution_type": "LOCAL_IN_LIFE",
                "title_en": "Pokémon GO Fest Pikachu",
                "title_de": "Pokémon GO Fest Pikachu",
                "events_gallery_path": "Released/GO/Fest.pk9",
            },
        ]

    def test_compute_lifecycle_status(self):
        ref = dt.date(2026, 12, 26)
        self.assertEqual(build_events.compute_lifecycle_status("2027-01-01", "2027-02-01", "", ref), "upcoming")
        self.assertEqual(build_events.compute_lifecycle_status("2026-12-01", "2027-01-10", "", ref), "active")
        self.assertEqual(build_events.compute_lifecycle_status("2020-01-01", "2020-12-31", "", ref), "expired")
        self.assertEqual(build_events.compute_lifecycle_status("2016-12-06", "", "", ref), "permanent")
        self.assertEqual(build_events.compute_lifecycle_status("2016-12-06", "", "permanent", ref), "permanent")
        self.assertEqual(build_events.compute_lifecycle_status("2025-01-01", "2025-02-01", "expired", ref), "expired")

    def test_merge_excludes_pokemon_go_and_applies_overrides(self):
        mgdb = self._sample_mgdb_records()
        overrides = [
            {
                "event_id": "g6_test_pikachu",
                "title_de": "Deutscher Pikachu-Titel",
                "start_date": "2016-01-01",
                "end_date": "2016-01-31",
                "redeem_instructions_de": "Per Wi-Fi",
                "redeem_instructions_en": "Via Wi-Fi",
            },
            {
                "event_id": "spinoff_test_manaphy",
                "pokemon_id": 490,
                "generation": 4,
                "category": "SPINOFF",
                "region_code": "GLOBAL",
                "distribution_type": "SPINOFF_TRANSFER",
                "title_en": "Ranger Manaphy",
                "title_de": "Ranger Manaphy",
                "start_date": "2006-10-30",
            },
            {
                "event_id": "g7_qr_test",
                "pokemon_id": 801,
                "generation": 7,
                "category": "MAIN_GEN7",
                "region_code": "EU",
                "distribution_type": "QR_CODE",
                "title_en": "QR Magearna",
                "title_de": "QR Magearna",
                "qr_code_payload": "TEST_QR_PAYLOAD",
            },
        ]
        merged = build_events.merge_event_records(mgdb, overrides, ref_date=dt.date(2026, 12, 26))
        ids = {r["event_id"] for r in merged}
        self.assertNotIn("go_should_be_excluded", ids)
        self.assertIn("g6_test_pikachu", ids)
        self.assertIn("spinoff_test_manaphy", ids)
        self.assertIn("g7_qr_test", ids)

        pika = next(r for r in merged if r["event_id"] == "g6_test_pikachu")
        self.assertEqual(pika["title_de"], "Deutscher Pikachu-Titel")
        self.assertEqual(pika["lifecycle_status"], "expired")
        self.assertEqual(pika["ot_name"], "TEST")

        magearna = next(r for r in merged if r["event_id"] == "g7_qr_test")
        self.assertEqual(magearna["qr_code_payload"], "TEST_QR_PAYLOAD")
        self.assertEqual(magearna["lifecycle_status"], "permanent")

    def test_write_event_distributions_creates_table_indexes_and_is_deterministic(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db1 = tmp_path / "p1.sqlite"
            db2 = tmp_path / "p2.sqlite"
            updates_out = tmp_path / "events_updates.json"

            custom_path = Path(__file__).resolve().parent / "custom_events.json"
            count1 = build_events.build_events_into_db(
                db_path=db1,
                custom_events_path=custom_path,
                mgdb_json_path=None,
                updates_out_path=updates_out,
                ref_date=dt.date(2026, 12, 26),
            )
            count2 = build_events.build_events_into_db(
                db_path=db2,
                custom_events_path=custom_path,
                mgdb_json_path=None,
                updates_out_path=None,
                ref_date=dt.date(2026, 12, 26),
            )
            self.assertEqual(count1, count2)
            self.assertGreaterEqual(count1, 25)

            conn1 = sqlite3.connect(str(db1))
            conn2 = sqlite3.connect(str(db2))
            rows1 = conn1.execute("SELECT * FROM event_distributions ORDER BY event_id").fetchall()
            rows2 = conn2.execute("SELECT * FROM event_distributions ORDER BY event_id").fetchall()
            self.assertEqual(rows1, rows2)

            indexes = {
                r[0]
                for r in conn1.execute(
                    "SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='event_distributions'"
                ).fetchall()
            }
            conn1.close()
            conn2.close()

            self.assertTrue(
                {
                    "idx_event_dist_pokemon_id",
                    "idx_event_dist_generation",
                    "idx_event_dist_region",
                    "idx_event_dist_category",
                    "idx_event_dist_lifecycle",
                }.issubset(indexes)
            )

            self.assertTrue(updates_out.exists())
            payload = json.loads(updates_out.read_text(encoding="utf-8"))
            self.assertIn("schema_version", payload)
            self.assertIn("content_hash", payload)
            self.assertIn("events", payload)
            self.assertGreaterEqual(len(payload["events"]), 1)
            # Every event in updates overlay should be upcoming, active, or permanent
            for ev in payload["events"]:
                self.assertIn(ev["lifecycle_status"], {"upcoming", "active", "permanent"})

    def test_deduplicate_events_collapses_language_and_sister_game_dupes(self):
        records = [
            {
                "event_id": "g6_20th_mew_eu_eng",
                "pokemon_id": 151,
                "form": "normal",
                "generation": 6,
                "game_versions": "X/Y",
                "category": "MAIN_GEN6",
                "region_code": "EU",
                "distribution_type": "SERIAL_CODE",
                "title_en": "20th Anniversary Mew (ENG)",
                "title_de": "20. Jubiläum Mew (ENG)",
                "ot_name": "GF",
                "trainer_id": "02016",
                "level": 100,
                "shiny_type": "shiny_locked",
                "moves_json": '{"moves":["pound"],"relearn_moves":[]}',
                "ribbons_json": '[]',
                "start_date": "2016-02-01",
                "end_date": "2016-02-24",
                "lifecycle_status": "expired",
                "events_gallery_path": "Released/Gen 6/Wondercards/Mew/Mew_ENG.wc6",
            },
            {
                "event_id": "g6_20th_mew_na_ger",
                "pokemon_id": 151,
                "form": "normal",
                "generation": 6,
                "game_versions": "OR/AS",
                "category": "MAIN_GEN6",
                "region_code": "NA",
                "distribution_type": "SERIAL_CODE",
                "title_en": "20th Anniversary Mew (GER)",
                "title_de": "20. Jubiläum Mew (GER)",
                "ot_name": "GF",
                "trainer_id": "02016",
                "level": 100,
                "shiny_type": "shiny_locked",
                "moves_json": '{"moves":["pound"],"relearn_moves":["celebrate"]}',
                "ribbons_json": '["classic"]',
                "start_date": "2016-01-30",
                "end_date": "2016-02-28",
                "lifecycle_status": "expired",
                "events_gallery_path": "Released/Gen 6/Wondercards/Mew/Mew_GER.wc6",
            },
            {
                "event_id": "g6_20th_mew_jp",
                "pokemon_id": 151,
                "form": "normal",
                "generation": 6,
                "game_versions": "X/Y",
                "category": "MAIN_GEN6",
                "region_code": "JP",
                "distribution_type": "SERIAL_CODE",
                "title_en": "20th Anniversary Mew (JPN)",
                "title_de": "20. Jubiläum Mew (JPN)",
                "ot_name": "GF",
                "trainer_id": "02016",
                "level": 100,
                "shiny_type": "shiny_locked",
                "start_date": "2016-02-01",
                "end_date": "2016-02-24",
                "lifecycle_status": "expired",
                "events_gallery_path": "Released/Gen 6/Wondercards/Mew/Mew_JPN.wc6",
            },
            # Distinct level -> must stay separate
            {
                "event_id": "g6_other_mew_lv50",
                "pokemon_id": 151,
                "form": "normal",
                "generation": 6,
                "game_versions": "X/Y",
                "category": "MAIN_GEN6",
                "region_code": "JP",
                "distribution_type": "LOCAL_IN_LIFE",
                "title_en": "20th Anniversary Mew",
                "title_de": "20. Jubiläum Mew",
                "ot_name": "GF",
                "trainer_id": "02016",
                "level": 50,
                "shiny_type": "shiny_locked",
                "lifecycle_status": "expired",
            },
            # Distinct shiny_type -> must stay separate
            {
                "event_id": "g6_shiny_mew",
                "pokemon_id": 151,
                "form": "normal",
                "generation": 6,
                "game_versions": "X/Y",
                "category": "MAIN_GEN6",
                "region_code": "JP",
                "distribution_type": "SERIAL_CODE",
                "title_en": "20th Anniversary Mew",
                "title_de": "20. Jubiläum Mew",
                "ot_name": "GF",
                "trainer_id": "02016",
                "level": 100,
                "shiny_type": "guaranteed_shiny",
                "lifecycle_status": "expired",
            },
            # Distinct OT -> must stay separate
            {
                "event_id": "g6_other_ot_mew",
                "pokemon_id": 151,
                "form": "normal",
                "generation": 6,
                "game_versions": "X/Y",
                "category": "MAIN_GEN6",
                "region_code": "EU",
                "distribution_type": "WIFI",
                "title_en": "20th Anniversary Mew",
                "title_de": "20. Jubiläum Mew",
                "ot_name": "OTHER",
                "trainer_id": "99999",
                "level": 100,
                "shiny_type": "shiny_locked",
                "lifecycle_status": "expired",
            },
        ]

        deduped = build_events.deduplicate_events(records)
        self.assertEqual(len(deduped), 4)

        merged_mew = next(
            r for r in deduped if r["level"] == 100 and r["ot_name"] == "GF" and r["shiny_type"] == "shiny_locked"
        )
        self.assertEqual(merged_mew["game_versions"], "X/Y/OR/AS")
        self.assertEqual(merged_mew["region_code"], "GLOBAL")
        self.assertEqual(merged_mew["start_date"], "2016-01-30")
        self.assertEqual(merged_mew["end_date"], "2016-02-28")
        self.assertEqual(merged_mew["ribbons_json"], '["classic"]')
        self.assertIn("celebrate", merged_mew["moves_json"])

    def test_deduplicate_events_keeps_two_regions_merged_without_global(self):
        records = [
            {
                "event_id": "ev_eu",
                "pokemon_id": 719,
                "form": "normal",
                "generation": 6,
                "game_versions": "XY",
                "category": "MAIN_GEN6",
                "region_code": "EU",
                "distribution_type": "SERIAL_CODE",
                "title_en": "October 2014 Diancie",
                "title_de": "Oktober 2014 Diancie",
                "ot_name": "NOV2014",
                "trainer_id": "11064",
                "level": 50,
                "shiny_type": "shiny_locked",
            },
            {
                "event_id": "ev_na",
                "pokemon_id": 719,
                "form": "normal",
                "generation": 6,
                "game_versions": "ORAS",
                "category": "MAIN_GEN6",
                "region_code": "NA",
                "distribution_type": "SERIAL_CODE",
                "title_en": "October 2014 Diancie",
                "title_de": "Oktober 2014 Diancie",
                "ot_name": "NOV2014",
                "trainer_id": "11064",
                "level": 50,
                "shiny_type": "shiny_locked",
            },
        ]
        deduped = build_events.deduplicate_events(records)
        self.assertEqual(len(deduped), 1)
        self.assertEqual(deduped[0]["game_versions"], "X/Y/OR/AS")
        self.assertEqual(deduped[0]["region_code"], "EU/NA")

    def test_run_pipeline_forwards_event_args_before_optimize(self):
        steps = run_pipeline.build_pipeline_steps(
            skip_download=True,
            events_gallery="/tmp/EventsGallery",
            events_updates_out="dist_db/events_updates.json",
        )
        names = [Path(script_path).name for _, script_path, _ in steps]
        self.assertIn("build_events.py", names)
        self.assertIn("optimize_databases.py", names)
        ev_idx = names.index("build_events.py")
        opt_idx = names.index("optimize_databases.py")
        self.assertLess(ev_idx, opt_idx)
        self.assertEqual(
            steps[ev_idx][2],
            [
                "--events-gallery",
                "/tmp/EventsGallery",
                "--updates-out",
                "dist_db/events_updates.json",
            ],
        )


if __name__ == "__main__":
    unittest.main()
