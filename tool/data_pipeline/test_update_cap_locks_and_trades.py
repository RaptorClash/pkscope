#!/usr/bin/env python3
"""Unit tests for update_cap_locks_and_trades.py."""

from __future__ import annotations

import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import update_cap_locks_and_trades as ucl  # noqa: E402


EXPECTED_CAP_COSPLAY_STARTER_COUNT = 16  # 7 caps + 1 partner-cap + 6 cosplay + 2 starters


class TestUpdateCapLocksAndTrades(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp_path = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _create_db(self, path: Path, *, with_unique_constraint: bool = False) -> None:
        conn = sqlite3.connect(str(path))
        cur = conn.cursor()
        cur.execute(
            """
            CREATE TABLE special_obtainable (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                pokemon_id INTEGER,
                obtain_type TEXT,
                game_version TEXT,
                notes TEXT,
                form TEXT
            )
            """
        )
        if with_unique_constraint:
            cur.execute(
                """
                CREATE TABLE shiny_locks (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    pokemon_id INTEGER NOT NULL,
                    form_name TEXT NOT NULL DEFAULT 'normal',
                    game_version TEXT NOT NULL DEFAULT 'all',
                    lock_type TEXT,
                    notes TEXT,
                    UNIQUE(pokemon_id, form_name, game_version)
                )
                """
            )
        else:
            cur.execute(
                """
                CREATE TABLE shiny_locks (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    pokemon_id INTEGER,
                    form_name TEXT DEFAULT 'normal',
                    game_version TEXT DEFAULT 'all',
                    lock_type TEXT,
                    notes TEXT
                )
                """
            )
        conn.commit()
        conn.close()

    def test_idempotent_across_repeated_runs_without_table_unique_constraint(self) -> None:
        db_path = self.tmp_path / "legacy.sqlite"
        self._create_db(db_path, with_unique_constraint=False)

        conn = sqlite3.connect(str(db_path))
        conn.execute(
            "INSERT INTO special_obtainable (pokemon_id, obtain_type, game_version, notes, form) "
            "VALUES (26, 'trade', ?, 'In-game trade', 'normal')",
            ("Let's Go Pikachu",),
        )
        # Pre-seed duplicate rows simulating prior buggy pipeline runs
        conn.executemany(
            "INSERT INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
            "VALUES (?, ?, ?, ?, ?)",
            [
                (25, "alola-cap", "all", "global", "dup old"),
                (25, "alola-cap", "all", "global", "dup newer"),
                (25, "cosplay", "all", "global", "old cosplay"),
                (1007, "normal", "all", "global", "unrelated lock"),
            ],
        )
        conn.commit()
        conn.close()

        ucl.update_db(db_path)
        ucl.update_db(db_path)

        conn = sqlite3.connect(str(db_path))
        cur = conn.cursor()

        dup_groups = cur.execute(
            """
            SELECT pokemon_id, form_name, game_version, COUNT(*) AS cnt
            FROM shiny_locks
            GROUP BY pokemon_id, form_name, game_version
            HAVING cnt > 1
            """
        ).fetchall()
        self.assertEqual(dup_groups, [])

        # 16 managed rows + 1 unrelated lock (1007)
        total = cur.execute("SELECT COUNT(*) FROM shiny_locks").fetchone()[0]
        self.assertEqual(total, EXPECTED_CAP_COSPLAY_STARTER_COUNT + 1)

        managed = cur.execute(
            """
            SELECT pokemon_id, form_name, game_version
            FROM shiny_locks
            WHERE pokemon_id IN (25, 133)
            """
        ).fetchall()
        self.assertEqual(len(managed), EXPECTED_CAP_COSPLAY_STARTER_COUNT)
        self.assertEqual(len(set(managed)), EXPECTED_CAP_COSPLAY_STARTER_COUNT)

        indexes = [r[1] for r in cur.execute("PRAGMA index_list(shiny_locks)").fetchall()]
        self.assertIn("idx_shiny_locks_unique", indexes)

        trade_form = cur.execute(
            "SELECT form FROM special_obtainable WHERE pokemon_id = 26"
        ).fetchone()[0]
        self.assertEqual(trade_form, "alola")

        journal_mode = cur.execute("PRAGMA journal_mode;").fetchone()[0]
        self.assertEqual(str(journal_mode).lower(), "delete")

        conn.close()

    def test_normalizes_null_form_name_and_game_version_before_dedup(self) -> None:
        db_path = self.tmp_path / "null_keys.sqlite"
        self._create_db(db_path, with_unique_constraint=False)

        conn = sqlite3.connect(str(db_path))
        conn.executemany(
            "INSERT INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
            "VALUES (?, ?, ?, ?, ?)",
            [
                (25, None, None, "global", "legacy null 1"),
                (25, None, None, "global", "legacy null 2"),
            ],
        )
        conn.commit()
        conn.close()

        ucl.update_db(db_path)

        conn = sqlite3.connect(str(db_path))
        cur = conn.cursor()

        null_rows = cur.execute(
            "SELECT COUNT(*) FROM shiny_locks WHERE form_name IS NULL OR game_version IS NULL"
        ).fetchone()[0]
        self.assertEqual(null_rows, 0)

        normal_rows = cur.execute(
            "SELECT notes FROM shiny_locks WHERE pokemon_id = 25 AND form_name = 'normal' AND game_version = 'all'"
        ).fetchall()
        self.assertEqual(len(normal_rows), 1)
        self.assertEqual(normal_rows[0][0], "legacy null 2")

        conn.close()

    def test_idempotent_with_table_unique_constraint(self) -> None:
        db_path = self.tmp_path / "new_schema.sqlite"
        self._create_db(db_path, with_unique_constraint=True)

        ucl.update_db(db_path)
        ucl.update_db(db_path)

        conn = sqlite3.connect(str(db_path))
        cur = conn.cursor()

        total = cur.execute("SELECT COUNT(*) FROM shiny_locks").fetchone()[0]
        self.assertEqual(total, EXPECTED_CAP_COSPLAY_STARTER_COUNT)

        dup_groups = cur.execute(
            """
            SELECT pokemon_id, form_name, game_version, COUNT(*) AS cnt
            FROM shiny_locks
            GROUP BY pokemon_id, form_name, game_version
            HAVING cnt > 1
            """
        ).fetchall()
        self.assertEqual(dup_groups, [])

        conn.close()


if __name__ == "__main__":
    unittest.main()
