import gzip
import hashlib
import json
import sqlite3
import tempfile
import unittest
from pathlib import Path

import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import validate_database  # noqa: E402


REQUIRED_TABLES_WITH_COUNTS = {
    "pokemon": 1025,
    "forms": 1585,
    "dex_orders": 11867,
    "special_dexes": 1405,
    "pokemon_moves": 580682,
    "pokemon_abilities": 2411,
    "encounters": 8562,
    "evolutions": 540,
    "ribbons": 159,
    "shiny_locks": 517,
    "matching_balls": 1861,
    "abilities": 284,
    "moves": 797,
    "event_distributions": 30,
}


def create_minimal_valid_db(path: Path, row_overrides: dict | None = None, extra_pokemon: int = 0) -> None:
    """Creates a minimal valid SQLite database with all required tables for testing."""
    conn = sqlite3.connect(str(path))
    cur = conn.cursor()
    cur.executescript(
        """
        CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT);
        CREATE TABLE forms (id INTEGER PRIMARY KEY, pokemon_id INTEGER, name TEXT);
        CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);
        CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);
        CREATE TABLE pokemon_moves (pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT);
        CREATE TABLE pokemon_abilities (pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER);
        CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT);
        CREATE TABLE evolutions (chain_id INTEGER PRIMARY KEY, chain_json TEXT);
        CREATE TABLE ribbons (id TEXT PRIMARY KEY, name_en TEXT, name_de TEXT, is_mark INTEGER, names_json TEXT, descs_json TEXT);
        CREATE TABLE shiny_locks (id INTEGER PRIMARY KEY, pokemon_id INTEGER, form_name TEXT, game_version TEXT, lock_type TEXT);
        CREATE TABLE matching_balls (unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT);
        CREATE TABLE abilities (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT);
        CREATE TABLE moves (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT);
        CREATE TABLE event_distributions (
            event_id TEXT PRIMARY KEY,
            pokemon_id INTEGER NOT NULL,
            generation INTEGER NOT NULL,
            category TEXT NOT NULL,
            region_code TEXT NOT NULL,
            distribution_type TEXT NOT NULL,
            lifecycle_status TEXT NOT NULL
        );
        """
    )

    counts = {
        "pokemon": 10 + extra_pokemon,
        "forms": 12,
        "dex_orders": 20,
        "special_dexes": 8,
        "pokemon_moves": 50,
        "pokemon_abilities": 15,
        "encounters": 30,
        "evolutions": 6,
        "ribbons": 10,
        "shiny_locks": 5,
        "matching_balls": 10,
        "abilities": 10,
        "moves": 10,
        "event_distributions": 5,
    }
    if row_overrides:
        counts.update(row_overrides)

    for i in range(1, counts["pokemon"] + 1):
        cur.execute("INSERT INTO pokemon VALUES (?, ?, ?)", (i, f"PokeDE_{i}", f"PokeEN_{i}"))
    for i in range(1, counts["forms"] + 1):
        cur.execute("INSERT INTO forms VALUES (?, ?, ?)", (i, 1, f"Form_{i}"))
    for i in range(1, counts["dex_orders"] + 1):
        cur.execute("INSERT INTO dex_orders VALUES (?, ?, ?)", ("national", i, i))
    for i in range(1, counts["special_dexes"] + 1):
        cur.execute("INSERT INTO special_dexes VALUES (?, ?)", ("legendary", i))
    for i in range(1, counts["pokemon_moves"] + 1):
        cur.execute("INSERT INTO pokemon_moves VALUES (?, ?, ?, ?, ?)", (1, i, "level-up", i, "sv"))
    for i in range(1, counts["pokemon_abilities"] + 1):
        cur.execute("INSERT INTO pokemon_abilities VALUES (?, ?, ?)", (1, i, 0))
    for i in range(1, counts["encounters"] + 1):
        cur.execute("INSERT INTO encounters VALUES (?, ?, ?, ?)", (1, "9", "scarlet", "Area Zero"))
    for i in range(1, counts["evolutions"] + 1):
        cur.execute("INSERT INTO evolutions VALUES (?, ?)", (i, "{}"))
    for i in range(1, counts["ribbons"] + 1):
        cur.execute(
            "INSERT INTO ribbons VALUES (?, ?, ?, ?, ?, ?)",
            (
                f"r_{i}",
                f"Ribbon {i}",
                f"Band {i}",
                0,
                json.dumps({"en": f"Ribbon {i}", "de": f"Band {i}"}),
                json.dumps({"en": f"Desc {i}", "de": f"Beschreibung {i}"}),
            ),
        )
    for i in range(1, counts["shiny_locks"] + 1):
        cur.execute("INSERT INTO shiny_locks VALUES (?, ?, ?, ?, ?)", (i, i, "normal", "sv", "locked"))
    for i in range(1, counts["matching_balls"] + 1):
        cur.execute("INSERT INTO matching_balls VALUES (?, ?, ?)", (f"{i}_normal", "[]", "[]"))
    for i in range(1, counts["abilities"] + 1):
        cur.execute("INSERT INTO abilities VALUES (?, ?, ?)", (i, f"Fähigkeit {i}", f"Ability {i}"))
    for i in range(1, counts["moves"] + 1):
        cur.execute("INSERT INTO moves VALUES (?, ?, ?)", (i, f"Attacke {i}", f"Move {i}"))
    for i in range(1, counts["event_distributions"] + 1):
        cur.execute(
            "INSERT INTO event_distributions VALUES (?, ?, ?, ?, ?, ?, ?)",
            (f"ev_{i}", i, 9, "MAIN_GEN9", "GLOBAL", "WIFI", "expired"),
        )

    conn.commit()
    conn.close()


class ValidateDatabaseTests(unittest.TestCase):
    def test_valid_db_passes_and_produces_deterministic_content_hash(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db1 = tmp_path / "db1.sqlite"
            db2 = tmp_path / "db2.sqlite"
            create_minimal_valid_db(db1)
            create_minimal_valid_db(db2)
            # Vacuum db2 separately so binary headers/pages may differ while content matches
            conn2 = sqlite3.connect(str(db2))
            conn2.execute("VACUUM;")
            conn2.close()

            out1 = tmp_path / "out1"
            res1 = validate_database.validate_and_package(
                db_path=db1,
                out_dir=out1,
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            res2 = validate_database.validate_and_package(
                db_path=db2,
                out_dir=tmp_path / "out2",
                version="2026.12.06",
                skip_min_thresholds=True,
            )

            self.assertEqual(res1["content_hash"], res2["content_hash"])
            self.assertTrue(res1["changed"])
            manifest = json.loads((out1 / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest["latest_version"], "2026.12.05")
            self.assertEqual(manifest["schema_version"], 1)
            self.assertEqual(len(manifest["versions"]), 1)

            gz_path = out1 / "pokedex-2026.12.05.sqlite.gz"
            self.assertTrue(gz_path.exists())
            decompressed = gzip.decompress(gz_path.read_bytes())
            self.assertEqual(hashlib.sha256(decompressed).hexdigest(), manifest["versions"][0]["sha256_sqlite"])
            self.assertEqual(hashlib.sha256(gz_path.read_bytes()).hexdigest(), manifest["versions"][0]["sha256_gzip"])

    def test_corrupt_sqlite_fails_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            corrupt = Path(tmp) / "corrupt.sqlite"
            corrupt.write_bytes(b"not a sqlite database at all")
            with self.assertRaises(validate_database.ValidationError):
                validate_database.validate_and_package(
                    db_path=corrupt,
                    out_dir=Path(tmp) / "out",
                    version="2026.12.05",
                    skip_min_thresholds=True,
                )

    def test_missing_required_table_fails_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            db = Path(tmp) / "missing.sqlite"
            conn = sqlite3.connect(str(db))
            conn.execute("CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT)")
            conn.commit()
            conn.close()
            with self.assertRaises(validate_database.ValidationError):
                validate_database.validate_and_package(
                    db_path=db,
                    out_dir=Path(tmp) / "out",
                    version="2026.12.05",
                    skip_min_thresholds=True,
                )

    def test_row_drop_over_10_percent_fails_regression_check(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_prev = tmp_path / "prev.sqlite"
            create_minimal_valid_db(db_prev, row_overrides={"encounters": 100})
            prev_out = tmp_path / "prev_out"
            validate_database.validate_and_package(
                db_path=db_prev,
                out_dir=prev_out,
                version="2026.12.01",
                skip_min_thresholds=True,
            )

            db_new = tmp_path / "new.sqlite"
            # 50 encounters vs 100 previous = 50% drop -> must fail!
            create_minimal_valid_db(db_new, row_overrides={"encounters": 50})
            with self.assertRaises(validate_database.ValidationError):
                validate_database.validate_and_package(
                    db_path=db_new,
                    out_dir=tmp_path / "new_out",
                    previous_manifest_path=prev_out / "manifest.json",
                    version="2026.12.05",
                    skip_min_thresholds=True,
                )

    def test_unchanged_content_hash_marks_changed_false_and_preserves_history(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "db.sqlite"
            create_minimal_valid_db(db)
            out1 = tmp_path / "out1"
            validate_database.validate_and_package(
                db_path=db,
                out_dir=out1,
                version="2026.12.01",
                skip_min_thresholds=True,
            )

            # Same content again
            res_same = validate_database.validate_and_package(
                db_path=db,
                out_dir=tmp_path / "out2",
                previous_manifest_path=out1 / "manifest.json",
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            self.assertFalse(res_same["changed"])

            # Now add 2 pokemon -> changed=True, diff_summary computed, history length=2
            db3 = tmp_path / "db3.sqlite"
            create_minimal_valid_db(db3, extra_pokemon=2)
            out3 = tmp_path / "out3"
            res_changed = validate_database.validate_and_package(
                db_path=db3,
                out_dir=out3,
                previous_manifest_path=out1 / "manifest.json",
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            self.assertTrue(res_changed["changed"])
            manifest1 = json.loads((out1 / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest1["versions"][0]["diff_kind"], "initial")
            self.assertEqual(manifest1["versions"][0]["diff_counts"], {})
            self.assertEqual(manifest1["versions"][0]["diff_summary"], "Initial OTA snapshot")

            manifest3 = json.loads((out3 / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(len(manifest3["versions"]), 2)
            self.assertEqual(manifest3["versions"][0]["version"], "2026.12.05")
            self.assertEqual(manifest3["versions"][1]["version"], "2026.12.01")
            self.assertEqual(manifest3["versions"][0]["diff_kind"], "changes")
            self.assertEqual(manifest3["versions"][0]["diff_counts"], {"pokemon": 2})
            self.assertIn("+2 Pokémon", manifest3["versions"][0]["diff_summary"])

            # Modify an existing row without changing row counts -> diff_kind == 'corrections'
            db4 = tmp_path / "db4.sqlite"
            create_minimal_valid_db(db4, extra_pokemon=2)
            conn4 = sqlite3.connect(str(db4))
            conn4.execute("UPDATE pokemon SET name_en = 'CorrectedName' WHERE id = 1")
            conn4.commit()
            conn4.close()
            out4 = tmp_path / "out4"
            res_corr = validate_database.validate_and_package(
                db_path=db4,
                out_dir=out4,
                previous_manifest_path=out3 / "manifest.json",
                version="2026.12.06",
                skip_min_thresholds=True,
            )
            self.assertTrue(res_corr["changed"])
            manifest4 = json.loads((out4 / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest4["versions"][0]["diff_kind"], "corrections")
            self.assertEqual(manifest4["versions"][0]["diff_counts"], {})
            self.assertEqual(
                manifest4["versions"][0]["diff_summary"],
                "Data corrections (row counts unchanged)",
            )

    def test_same_day_version_collision_adds_suffix(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db1 = tmp_path / "db1.sqlite"
            create_minimal_valid_db(db1)
            out1 = tmp_path / "out1"
            validate_database.validate_and_package(
                db_path=db1,
                out_dir=out1,
                version="2026.12.05",
                skip_min_thresholds=True,
            )

            db2 = tmp_path / "db2.sqlite"
            create_minimal_valid_db(db2, extra_pokemon=1)
            out2 = tmp_path / "out2"
            res2 = validate_database.validate_and_package(
                db_path=db2,
                out_dir=out2,
                previous_manifest_path=out1 / "manifest.json",
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            self.assertEqual(res2["version"], "2026.12.05.2")

    def test_force_publishes_new_snapshot_when_content_hash_unchanged(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "db.sqlite"
            create_minimal_valid_db(db)
            out1 = tmp_path / "out1"
            validate_database.validate_and_package(
                db_path=db,
                out_dir=out1,
                version="2026.12.05",
                skip_min_thresholds=True,
            )

            out2 = tmp_path / "out2"
            res_forced = validate_database.validate_and_package(
                db_path=db,
                out_dir=out2,
                previous_manifest_path=out1 / "manifest.json",
                version="2026.12.05",
                skip_min_thresholds=True,
                force=True,
            )
            self.assertTrue(res_forced["changed"])
            self.assertEqual(res_forced["version"], "2026.12.05.2")
            self.assertIsNotNone(res_forced["archive_path"])
            self.assertTrue(Path(res_forced["archive_path"]).exists())

            manifest2 = json.loads((out2 / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(len(manifest2["versions"]), 2)
            self.assertEqual(manifest2["versions"][0]["version"], "2026.12.05.2")

    def test_wal_mode_or_nonempty_wal_sidecar_fails_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "wal.sqlite"
            create_minimal_valid_db(db)
            conn = sqlite3.connect(str(db))
            try:
                conn.execute("PRAGMA journal_mode=WAL;")
                conn.execute("INSERT INTO pokemon VALUES (999, 'WalDE', 'WalEN')")
                conn.commit()
                with self.assertRaises(validate_database.ValidationError):
                    validate_database.validate_and_package(
                        db_path=db,
                        out_dir=tmp_path / "out",
                        version="2026.12.05",
                        skip_min_thresholds=True,
                    )
            finally:
                conn.close()

    def test_content_hash_streams_rows_and_handles_blob_columns(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "blob.sqlite"
            create_minimal_valid_db(db)
            conn = sqlite3.connect(str(db))
            conn.execute("CREATE TABLE extra_blobs (id INTEGER PRIMARY KEY, payload BLOB)")
            conn.execute("INSERT INTO extra_blobs VALUES (1, ?)", (b"\x00\x01\xffpoke",))
            conn.commit()
            try:
                digest1 = validate_database.compute_deterministic_content_hash(conn)
                digest2 = validate_database.compute_deterministic_content_hash(conn)
                self.assertEqual(digest1, digest2)
                self.assertEqual(len(digest1), 64)
            finally:
                conn.close()

    def test_malformed_previous_manifest_raises_validation_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "db.sqlite"
            create_minimal_valid_db(db)

            bad_list = tmp_path / "bad_list.json"
            bad_list.write_text("[]", encoding="utf-8")
            with self.assertRaises(validate_database.ValidationError):
                validate_database.validate_and_package(
                    db_path=db,
                    out_dir=tmp_path / "out1",
                    previous_manifest_path=bad_list,
                    version="2026.12.05",
                    skip_min_thresholds=True,
                )

            missing_ver = tmp_path / "missing_ver.json"
            missing_ver.write_text(json.dumps({"versions": [{}]}), encoding="utf-8")
            with self.assertRaises(validate_database.ValidationError):
                validate_database.validate_and_package(
                    db_path=db,
                    out_dir=tmp_path / "out2",
                    previous_manifest_path=missing_ver,
                    version="2026.12.05",
                    skip_min_thresholds=True,
                )

    def test_gzip_archive_is_deterministic_across_runs(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "db.sqlite"
            create_minimal_valid_db(db)
            res1 = validate_database.validate_and_package(
                db_path=db,
                out_dir=tmp_path / "out1",
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            import time

            time.sleep(1.1)
            res2 = validate_database.validate_and_package(
                db_path=db,
                out_dir=tmp_path / "out2",
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            gz1 = Path(res1["archive_path"]).read_bytes()
            gz2 = Path(res2["archive_path"]).read_bytes()
            self.assertEqual(gz1, gz2)

    def test_diff_labels_include_dex_orders_special_dexes_and_pokemon_abilities(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db1 = tmp_path / "db1.sqlite"
            create_minimal_valid_db(db1)
            out1 = tmp_path / "out1"
            validate_database.validate_and_package(
                db_path=db1,
                out_dir=out1,
                version="2026.12.01",
                skip_min_thresholds=True,
            )

            db2 = tmp_path / "db2.sqlite"
            create_minimal_valid_db(
                db2,
                row_overrides={
                    "dex_orders": 22,
                    "special_dexes": 10,
                    "pokemon_abilities": 17,
                },
            )
            out2 = tmp_path / "out2"
            validate_database.validate_and_package(
                db_path=db2,
                out_dir=out2,
                previous_manifest_path=out1 / "manifest.json",
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            manifest2 = json.loads((out2 / "manifest.json").read_text(encoding="utf-8"))
            latest = manifest2["versions"][0]
            self.assertEqual(latest["diff_kind"], "changes")
            self.assertEqual(
                latest["diff_counts"],
                {"dex_orders": 2, "special_dexes": 2, "pokemon_abilities": 2},
            )

    def test_pruned_assets_reports_dropped_history_entries(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db = tmp_path / "db.sqlite"
            create_minimal_valid_db(db)

            old_entries = [
                {
                    "version": f"2025.01.{i:02d}",
                    "asset_name": f"pokedex-2025.01.{i:02d}.sqlite.gz",
                    "content_hash": f"h{i}",
                    "row_counts": {"pokemon": 10},
                }
                for i in range(1, validate_database.MAX_HISTORY_VERSIONS + 1)
            ]
            prev_manifest = tmp_path / "prev_manifest.json"
            prev_manifest.write_text(
                json.dumps({"manifest_version": 1, "versions": old_entries}),
                encoding="utf-8",
            )
            res = validate_database.validate_and_package(
                db_path=db,
                out_dir=tmp_path / "out",
                previous_manifest_path=prev_manifest,
                version="2026.12.05",
                skip_min_thresholds=True,
            )
            self.assertEqual(
                res["pruned_assets"],
                [old_entries[-1]["asset_name"]],
            )


    def test_validate_database_rejects_ribbons_missing_i18n_columns(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            for missing_col in ("names_json", "descs_json"):
                db = tmp_path / f"missing_{missing_col}.sqlite"
                create_minimal_valid_db(db)
                conn = sqlite3.connect(str(db))
                conn.execute(f"ALTER TABLE ribbons DROP COLUMN {missing_col}")
                conn.commit()
                conn.close()
                with self.assertRaises(validate_database.ValidationError) as ctx:
                    validate_database.validate_and_package(
                        db_path=db,
                        out_dir=tmp_path / f"out_{missing_col}",
                        version="2026.12.06",
                        skip_min_thresholds=True,
                    )
                self.assertIn(missing_col, str(ctx.exception))


class RibbonLocalizationPipelineTests(unittest.TestCase):
    SUBMODULE_JSON = Path(__file__).resolve().parent / "ribbons_guide" / "data" / "ribbons.json"

    def test_parse_ribbons_json_extracts_multilingual_names_and_descs(self):
        import build_database  # noqa: E402

        fixture = {
            "cool-ribbon-hoenn": {
                "gen": 3,
                "isMark": False,
                "available": ["ruby", "sapphire", "emerald"],
                "names": {
                    "en": "Cool Ribbon",
                    "de": "Band der Coolness",
                    "es-ES": "Cinta Carisma",
                    "fr": "Ruban Sang-froid",
                    "it": "Fiocco Classe",
                    "ja": "クールリボン",
                    "ko": "쿨리본",
                    "zh-Hans": "帅气奖章",
                    "zh-Hant": "帥氣獎章",
                },
                "descs": {
                    "en": "Hoenn Cool Contest winner!",
                    "de": "Hoenn Coolness-Wettbewerb Sieger!",
                    "es-419": "Ganador concurso carisma.",
                    "fr": "Gagnant concours sang-froid !",
                    "it": "Vincitore gara di classe!",
                    "ja": "ホウエン コンテスト ゆうしょう！",
                    "ko": "호연 콘테스트 우승!",
                    "zh-Hans": "丰缘优胜！",
                    "zh-Hant": "豐緣優勝！",
                },
            },
            "no-desc-mark": {
                "gen": 9,
                "isMark": True,
                "available": ["scar", "vio"],
                "names": {"en": "Test Mark"},
            },
        }
        with tempfile.TemporaryDirectory() as tmp:
            tmp_json = Path(tmp) / "ribbons.json"
            tmp_json.write_text(json.dumps(fixture, ensure_ascii=False), encoding="utf-8")

            ribbons = build_database.parse_ribbons_json(tmp_json)
            self.assertEqual(len(ribbons), 2)

            cool = ribbons["cool-ribbon-hoenn"]
            self.assertEqual(cool["name_en"], "Cool Ribbon")
            self.assertEqual(cool["name_de"], "Band der Coolness")
            self.assertEqual(cool["desc_en"], "Hoenn Cool Contest winner!")
            self.assertEqual(cool["desc_de"], "Hoenn Coolness-Wettbewerb Sieger!")
            self.assertEqual(cool["is_mark"], 0)
            self.assertEqual(cool["min_gen"], 3)
            self.assertEqual(cool["available_games"], "ruby,sapphire,emerald")

            names = json.loads(cool["names_json"])
            descs = json.loads(cool["descs_json"])
            self.assertEqual(names["es"], "Cinta Carisma")
            self.assertEqual(descs["es"], "Ganador concurso carisma.")
            for lang_key in ("en", "de", "es", "fr", "it", "ja", "ko", "zh-hans", "zh-hant"):
                self.assertTrue(names.get(lang_key), f"missing name for {lang_key}")
                self.assertTrue(descs.get(lang_key), f"missing desc for {lang_key}")

            no_desc = ribbons["no-desc-mark"]
            self.assertEqual(no_desc["is_mark"], 1)
            self.assertEqual(no_desc["desc_en"], "")
            self.assertNotEqual(no_desc["desc_en"], "No description available.")

    @unittest.skipUnless(
        SUBMODULE_JSON.exists(),
        "ribbons_guide submodule not checked out",
    )
    def test_get_ribbons_from_submodule_extracts_multilingual_names_and_descs(self):
        import build_database  # noqa: E402

        ribbons = build_database.get_ribbons_from_submodule()
        self.assertGreater(len(ribbons), 100)
        cool = ribbons["cool-ribbon-hoenn"]
        self.assertEqual(cool["name_en"], "Cool Ribbon")
        self.assertEqual(cool["name_de"], "Band der Coolness")
        self.assertNotEqual(cool["desc_en"], "No description available.")
        self.assertTrue(cool["desc_en"])
        self.assertIn("Hoenn", cool["desc_de"])

        names = json.loads(cool["names_json"])
        descs = json.loads(cool["descs_json"])
        for lang_key in ("en", "de", "es", "fr", "it", "ja", "ko"):
            self.assertTrue(names.get(lang_key), f"missing name for {lang_key}")
            self.assertTrue(descs.get(lang_key), f"missing desc for {lang_key}")

        champion = ribbons["champion-ribbon"]
        champ_names = json.loads(champion["names_json"])
        champ_descs = json.loads(champion["descs_json"])
        for lang_key in ("en", "de", "es", "fr", "it", "ja", "ko", "zh-hans", "zh-hant"):
            self.assertTrue(champ_names.get(lang_key), f"missing champion name for {lang_key}")
            self.assertTrue(champ_descs.get(lang_key), f"missing champion desc for {lang_key}")

    def test_bundled_pokedex_sqlite_has_multilingual_ribbons_without_placeholders(self):
        repo_root = Path(__file__).resolve().parents[2]
        db_path = repo_root / "assets" / "db" / "pokedex.sqlite"
        self.assertTrue(db_path.exists())
        conn = sqlite3.connect(str(db_path))
        try:
            cur = conn.cursor()
            cols = {c[1] for c in cur.execute("PRAGMA table_info(ribbons)").fetchall()}
            self.assertIn("names_json", cols)
            self.assertIn("descs_json", cols)

            placeholders = cur.execute(
                "SELECT COUNT(*) FROM ribbons WHERE desc_en = 'No description available.' OR desc_de = 'No description available.'"
            ).fetchone()[0]
            self.assertEqual(placeholders, 0)

            row = cur.execute(
                "SELECT name_en, name_de, desc_en, desc_de, names_json, descs_json FROM ribbons WHERE id = 'champion-ribbon'"
            ).fetchone()
            self.assertIsNotNone(row)
            self.assertEqual(row[0], "Champion Ribbon")
            self.assertEqual(row[1], "Band des Champs")
            self.assertTrue(row[2])
            self.assertTrue(row[3])
            names = json.loads(row[4])
            descs = json.loads(row[5])
            self.assertIn("fr", names)
            self.assertIn("ja", descs)
            self.assertIn("zh-hans", descs)
            self.assertIn("zh-hant", descs)
        finally:
            conn.close()


class TestMatchingBallsValidation(unittest.TestCase):
    def _create_db(self, path: Path) -> sqlite3.Connection:
        conn = sqlite3.connect(str(path))
        conn.executescript(
            """
            CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT);
            CREATE TABLE forms (id INTEGER PRIMARY KEY, pokemon_id INTEGER, name TEXT);
            CREATE TABLE ball_urls (ball_name TEXT PRIMARY KEY, image_url TEXT);
            CREATE TABLE matching_balls (unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT);
            """
        )
        conn.executemany(
            "INSERT INTO ball_urls VALUES (?, ?)",
            [
                ("poke_ball", "https://example.com/poke.png"),
                ("friend_ball", "https://example.com/friend.png"),
                ("luxury_ball", "https://example.com/luxury.png"),
                ("net_ball", "https://example.com/net.png"),
            ],
        )
        conn.executemany(
            "INSERT INTO pokemon VALUES (?, ?, ?)",
            [
                (2, "Bisaknosp", "Ivysaur"),
                (10, "Raupy", "Caterpie"),
                (50, "Digda", "Diglett"),
                (78, "Gallopa", "Rapidash"),
                (521, "Fasasnob", "Unfezant"),
                (638, "Kobalium", "Cobalion"),
                (666, "Vivillon", "Vivillon"),
                (869, "Pokusan", "Alcremie"),
            ],
        )
        form_id = 1
        for pid in (2, 10, 50, 78, 521, 638):
            conn.execute("INSERT INTO forms VALUES (?, ?, ?)", (form_id, pid, "normal"))
            form_id += 1
            conn.execute(
                "INSERT INTO matching_balls VALUES (?, ?, ?)",
                (f"{pid}_normal", "poke_ball", "luxury_ball"),
            )
        # Genuine gender overrides for #521
        conn.execute(
            "INSERT INTO matching_balls VALUES (?, ?, ?)",
            ("521_m", "luxury_ball", "any_ball"),
        )
        conn.execute(
            "INSERT INTO matching_balls VALUES (?, ?, ?)",
            ("521_f", "friend_ball", "any_ball"),
        )
        for i in range(20):
            fname = f"pat-{i}"
            conn.execute("INSERT INTO forms VALUES (?, ?, ?)", (form_id, 666, fname))
            form_id += 1
            conn.execute(
                "INSERT INTO matching_balls VALUES (?, ?, ?)",
                (f"666_{fname}", "net_ball", "net_ball"),
            )
        for i in range(63):
            fname = f"sweet-{i}"
            conn.execute("INSERT INTO forms VALUES (?, ?, ?)", (form_id, 869, fname))
            form_id += 1
            conn.execute(
                "INSERT INTO matching_balls VALUES (?, ?, ?)",
                (f"869_{fname}", "poke_ball", "luxury_ball"),
            )
        conn.commit()
        return conn

    def test_valid_matching_balls_passes_and_allows_shiny_any_ball(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "ok.sqlite"
            conn = self._create_db(db_path)
            try:
                # Should not raise even though 521_m / 521_f have shiny_balls='any_ball'
                validate_database._validate_matching_balls(
                    conn, skip_min_thresholds=False
                )
            finally:
                conn.close()

    def test_rejects_unknown_ball_key_not_in_ball_urls(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "bad_ball.sqlite"
            create_minimal_valid_db(db_path)
            conn = sqlite3.connect(str(db_path))
            try:
                conn.execute(
                    "CREATE TABLE ball_urls (ball_name TEXT PRIMARY KEY, image_url TEXT)"
                )
                conn.execute(
                    "INSERT INTO ball_urls VALUES ('poke_ball', 'https://example.com/poke.png')"
                )
                conn.execute(
                    "UPDATE matching_balls SET normal_balls = 'nonexistent_ball' WHERE unique_id = '1_normal'"
                )
                conn.commit()
            finally:
                conn.close()

            with self.assertRaises(validate_database.ValidationError) as ctx:
                validate_database.validate_and_package(
                    db_path=db_path,
                    out_dir=Path(tmp) / "out",
                    skip_min_thresholds=True,
                )
            self.assertIn("nonexistent_ball", str(ctx.exception))

    def test_rejects_any_ball_normal_on_full_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "any_norm.sqlite"
            conn = self._create_db(db_path)
            try:
                conn.execute(
                    "UPDATE matching_balls SET normal_balls = 'any_ball' WHERE unique_id = '2_normal'"
                )
                conn.commit()
                with self.assertRaises(validate_database.ValidationError) as ctx:
                    validate_database._validate_matching_balls(
                        conn, skip_min_thresholds=False
                    )
                self.assertIn("any_ball", str(ctx.exception))
            finally:
                conn.close()

    def test_rejects_orphan_matching_balls_id_on_full_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "orphan.sqlite"
            conn = self._create_db(db_path)
            try:
                conn.execute(
                    "INSERT INTO matching_balls VALUES ('676_pharoah', 'poke_ball', 'poke_ball')"
                )
                conn.commit()
                with self.assertRaises(validate_database.ValidationError) as ctx:
                    validate_database._validate_matching_balls(
                        conn, skip_min_thresholds=False
                    )
                self.assertIn("676_pharoah", str(ctx.exception))
            finally:
                conn.close()

    def test_rejects_missing_form_in_matching_balls_on_full_validation(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "missing_form.sqlite"
            conn = self._create_db(db_path)
            try:
                conn.execute("INSERT INTO forms VALUES (9999, 638, 'special-missing')")
                conn.commit()
                with self.assertRaises(validate_database.ValidationError) as ctx:
                    validate_database._validate_matching_balls(
                        conn, skip_min_thresholds=False
                    )
                self.assertIn("638_special-missing", str(ctx.exception))
            finally:
                conn.close()

    def test_allows_matching_balls_prune_drop_when_full_form_parity_holds(self):
        repo_root = Path(__file__).resolve().parents[2]
        db_path = repo_root / "assets" / "db" / "pokedex.sqlite"
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            prev_manifest = tmp_path / "prev_manifest.json"
            prev_manifest.write_text(
                json.dumps(
                    {
                        "manifest_version": 1,
                        "schema_version": 1,
                        "latest_version": "2026.12.20",
                        "versions": [
                            {
                                "version": "2026.12.20",
                                "content_hash": "old-hash",
                                "row_counts": {
                                    "forms": 1585,
                                    "matching_balls": 1861,
                                },
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            result = validate_database.validate_and_package(
                db_path=db_path,
                out_dir=tmp_path / "out",
                previous_manifest_path=prev_manifest,
                version="2026.12.26",
                skip_min_thresholds=False,
            )
            self.assertTrue(result["changed"])


class TestShinyLocksValidation(unittest.TestCase):
    def test_rejects_duplicate_shiny_locks(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "dup_locks.sqlite"
            create_minimal_valid_db(db_path)
            conn = sqlite3.connect(str(db_path))
            try:
                conn.execute(
                    "INSERT INTO shiny_locks (pokemon_id, form_name, game_version, lock_type) "
                    "VALUES (1, 'normal', 'sv', 'locked')"
                )
                conn.commit()
            finally:
                conn.close()

            with self.assertRaises(validate_database.ValidationError) as ctx:
                validate_database.validate_and_package(
                    db_path=db_path,
                    out_dir=tmp_path / "out",
                    skip_min_thresholds=True,
                )
            msg = str(ctx.exception).lower()
            self.assertIn("shiny_locks", msg)
            self.assertIn("duplicate", msg)

    def test_rejects_null_key_columns_in_shiny_locks(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            for col_name, row_vals in (
                ("form_name", (999, None, "all", "global")),
                ("game_version", (999, "normal", None, "global")),
            ):
                db_path = tmp_path / f"null_{col_name}.sqlite"
                create_minimal_valid_db(db_path)
                conn = sqlite3.connect(str(db_path))
                try:
                    conn.execute(
                        "INSERT INTO shiny_locks (pokemon_id, form_name, game_version, lock_type) "
                        "VALUES (?, ?, ?, ?)",
                        row_vals,
                    )
                    conn.commit()
                finally:
                    conn.close()

                with self.assertRaises(validate_database.ValidationError) as ctx:
                    validate_database.validate_and_package(
                        db_path=db_path,
                        out_dir=tmp_path / f"out_{col_name}",
                        skip_min_thresholds=True,
                    )
                msg = str(ctx.exception).lower()
                self.assertIn("shiny_locks", msg)
                self.assertIn("null", msg)

    def test_bundled_pokedex_sqlite_has_no_duplicate_shiny_locks(self):
        repo_root = Path(__file__).resolve().parents[2]
        db_path = repo_root / "assets" / "db" / "pokedex.sqlite"
        self.assertTrue(db_path.exists())
        conn = sqlite3.connect(f"{db_path.resolve().as_uri()}?mode=ro", uri=True)
        try:
            null_count = int(
                conn.execute(
                    "SELECT COUNT(*) FROM shiny_locks "
                    "WHERE pokemon_id IS NULL OR form_name IS NULL OR game_version IS NULL"
                ).fetchone()[0]
            )
            self.assertEqual(null_count, 0)

            dup_groups = conn.execute(
                "SELECT pokemon_id, form_name, game_version, COUNT(*) AS cnt "
                "FROM shiny_locks "
                "GROUP BY pokemon_id, form_name, game_version "
                "HAVING cnt > 1"
            ).fetchall()
            self.assertEqual(dup_groups, [])
        finally:
            conn.close()


if __name__ == "__main__":
    unittest.main()
