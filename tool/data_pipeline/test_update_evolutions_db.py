#!/usr/bin/env python3
"""Unit tests for update_evolutions_db.py."""

from __future__ import annotations

import io
import json
import sqlite3
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from pathlib import Path
from unittest import mock

PIPELINE_DIR = Path(__file__).resolve().parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

import update_evolutions_db as ued  # noqa: E402


def _sample_chain_payload(chain_id: int, base_species_id: int, evolved_species_id: int) -> dict:
    return {
        "id": chain_id,
        "chain": {
            "is_baby": False,
            "species": {"url": f"https://pokeapi.co/api/v2/pokemon-species/{base_species_id}/"},
            "evolution_details": [],
            "evolves_to": [
                {
                    "is_baby": False,
                    "species": {
                        "url": f"https://pokeapi.co/api/v2/pokemon-species/{evolved_species_id}/"
                    },
                    "evolution_details": [
                        {
                            "trigger": {"name": "level-up"},
                            "min_level": 16,
                        }
                    ],
                    "evolves_to": [],
                }
            ],
        },
    }


class TestUpdateEvolutionsDb(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp_path = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _create_db(self, path: Path) -> Path:
        path.parent.mkdir(parents=True, exist_ok=True)
        conn = sqlite3.connect(str(path))
        try:
            conn.execute(
                "CREATE TABLE evolutions (chain_id INTEGER PRIMARY KEY, chain_json TEXT)"
            )
            conn.commit()
        finally:
            conn.close()
        return path

    def _write_chain(self, chain_dir: Path, chain_id: int, payload: str | dict) -> Path:
        item_dir = chain_dir / str(chain_id)
        item_dir.mkdir(parents=True, exist_ok=True)
        file_path = item_dir / "index.json"
        if isinstance(payload, dict):
            file_path.write_text(json.dumps(payload), encoding="utf-8")
        else:
            file_path.write_text(payload, encoding="utf-8")
        return file_path

    def _read_rows(self, db_path: Path) -> list[tuple[int, str]]:
        conn = sqlite3.connect(str(db_path))
        try:
            return conn.execute(
                "SELECT chain_id, chain_json FROM evolutions ORDER BY chain_id ASC"
            ).fetchall()
        finally:
            conn.close()

    def test_updates_both_assets_and_dev_databases_idempotently(self) -> None:
        assets_db = self._create_db(self.tmp_path / "assets" / "db" / "pokedex.sqlite")
        dev_db = self._create_db(self.tmp_path / "database" / "pokedex.sqlite")
        chain_dir = self.tmp_path / "evolution-chain"
        self._write_chain(chain_dir, 1, _sample_chain_payload(1, 1, 2))
        self._write_chain(chain_dir, 2, _sample_chain_payload(2, 4, 5))

        with (
            mock.patch.object(ued, "ASSETS_DB_PATH", assets_db),
            mock.patch.object(ued, "DEV_DB_PATH", dev_db),
        ):
            rc1 = ued.main(chain_dir=chain_dir)
            rc2 = ued.main(chain_dir=chain_dir)

        self.assertEqual(rc1, 0)
        self.assertEqual(rc2, 0)

        assets_rows = self._read_rows(assets_db)
        dev_rows = self._read_rows(dev_db)
        self.assertEqual(len(assets_rows), 2)
        self.assertEqual(assets_rows, dev_rows)

        parsed_first = json.loads(assets_rows[0][1])
        self.assertEqual(parsed_first["species_id"], 1)
        self.assertEqual(parsed_first["evolves_to"][0]["species_id"], 2)

    def test_succeeds_when_only_assets_database_exists(self) -> None:
        assets_db = self._create_db(self.tmp_path / "assets" / "db" / "pokedex.sqlite")
        missing_dev_db = self.tmp_path / "database" / "pokedex.sqlite"
        chain_dir = self.tmp_path / "evolution-chain"
        self._write_chain(chain_dir, 1, _sample_chain_payload(1, 1, 2))

        with (
            mock.patch.object(ued, "ASSETS_DB_PATH", assets_db),
            mock.patch.object(ued, "DEV_DB_PATH", missing_dev_db),
        ):
            rc = ued.main(chain_dir=chain_dir)

        self.assertEqual(rc, 0)
        self.assertEqual(len(self._read_rows(assets_db)), 1)
        self.assertFalse(missing_dev_db.exists())

    def test_fails_nonzero_when_chain_dir_is_empty_or_missing(self) -> None:
        assets_db = self._create_db(self.tmp_path / "assets" / "db" / "pokedex.sqlite")
        empty_dir = self.tmp_path / "empty-evolution-chain"
        empty_dir.mkdir(parents=True)
        missing_dir = self.tmp_path / "missing-evolution-chain"

        for target_dir in (empty_dir, missing_dir):
            with self.subTest(chain_dir=target_dir.name):
                stderr_buf = io.StringIO()
                with (
                    mock.patch.object(ued, "ASSETS_DB_PATH", assets_db),
                    redirect_stderr(stderr_buf),
                ):
                    rc = ued.main(chain_dir=target_dir)
                self.assertNotEqual(rc, 0)
                self.assertTrue(stderr_buf.getvalue().strip())

    def test_fails_nonzero_when_no_valid_chains_can_be_parsed(self) -> None:
        assets_db = self._create_db(self.tmp_path / "assets" / "db" / "pokedex.sqlite")
        chain_dir = self.tmp_path / "corrupt-evolution-chain"
        self._write_chain(chain_dir, 1, "{not valid json")
        self._write_chain(chain_dir, 2, {})

        stderr_buf = io.StringIO()
        with (
            mock.patch.object(ued, "ASSETS_DB_PATH", assets_db),
            redirect_stderr(stderr_buf),
        ):
            rc = ued.main(chain_dir=chain_dir)

        self.assertNotEqual(rc, 0)
        self.assertTrue(stderr_buf.getvalue().strip())

    def test_fails_nonzero_when_no_target_database_exists(self) -> None:
        missing_assets = self.tmp_path / "assets" / "db" / "pokedex.sqlite"
        missing_dev = self.tmp_path / "database" / "pokedex.sqlite"
        chain_dir = self.tmp_path / "evolution-chain"
        self._write_chain(chain_dir, 1, _sample_chain_payload(1, 1, 2))

        stderr_default = io.StringIO()
        with (
            mock.patch.object(ued, "ASSETS_DB_PATH", missing_assets),
            mock.patch.object(ued, "DEV_DB_PATH", missing_dev),
            redirect_stderr(stderr_default),
        ):
            rc_default = ued.main(chain_dir=chain_dir)
        self.assertNotEqual(rc_default, 0)
        self.assertTrue(stderr_default.getvalue().strip())

        stderr_explicit = io.StringIO()
        with redirect_stderr(stderr_explicit):
            rc_explicit = ued.main(db_paths=[missing_dev], chain_dir=chain_dir)
        self.assertNotEqual(rc_explicit, 0)
        self.assertTrue(stderr_explicit.getvalue().strip())


if __name__ == "__main__":
    unittest.main()
