#!/usr/bin/env python3
"""Unit tests for run_pipeline.py step ordering and script integrity."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

import run_pipeline  # noqa: E402


class TestRunPipeline(unittest.TestCase):
    def _assert_forms_fix_order(self, *, skip_download: bool) -> None:
        steps = run_pipeline.build_pipeline_steps(skip_download=skip_download)
        script_paths = [path for _, path, _ in steps]
        script_names = [path.name for path in script_paths]

        self.assertIn("fix_forms_metadata.py", script_names)
        self.assertIn("build_database.py", script_names)
        self.assertIn("optimize_databases.py", script_names)

        build_idx = script_names.index("build_database.py")
        fix_idx = script_names.index("fix_forms_metadata.py")
        optimize_idx = script_names.index("optimize_databases.py")

        self.assertGreater(fix_idx, build_idx)
        self.assertLess(fix_idx, optimize_idx)

        for path in script_paths:
            with self.subTest(script=str(path)):
                self.assertTrue(path.exists(), f"Missing pipeline script: {path}")

    def test_build_pipeline_steps_includes_fix_forms_metadata_with_download(self) -> None:
        self._assert_forms_fix_order(skip_download=False)

    def test_build_pipeline_steps_includes_fix_forms_metadata_skip_download(self) -> None:
        self._assert_forms_fix_order(skip_download=True)


if __name__ == "__main__":
    unittest.main()
