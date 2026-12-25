import json
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
TOOL_DIR = REPO_ROOT / "tool"
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import test_cached  # noqa: E402


class TestDartDependencyParsing(unittest.TestCase):
    def test_strip_dart_comments_preserves_strings_and_removes_comments(self):
        src = """
        // import 'package:pkscope/fake_line_comment.dart';
        /*
          import 'package:pkscope/fake_block_comment.dart';
        */
        import 'package:pkscope/real.dart';
        const url = "https://example.com//not_a_comment";
        """
        stripped = test_cached.strip_dart_comments(src)
        self.assertNotIn("fake_line_comment.dart", stripped)
        self.assertNotIn("fake_block_comment.dart", stripped)
        self.assertIn("package:pkscope/real.dart", stripped)
        self.assertIn("https://example.com//not_a_comment", stripped)

    def test_parse_dart_directives_handles_imports_exports_parts_and_conditionals(self):
        src = """
        library foo;
        // import 'ignored.dart';
        import 'dart:async';
        import 'package:flutter_test/flutter_test.dart';
        import "package:pkscope/models/pokemon.dart" show Pokemon;
        import '../helpers/stub.dart'
            if (dart.library.io) '../helpers/io_stub.dart'
            if (dart.library.html) '../helpers/web_stub.dart' as stub;
        export 'src/public_api.dart' hide Internal;
        part 'src/part_a.dart';
        part of '../parent.dart';
        """
        uris = test_cached.parse_dart_directives(src)
        self.assertIn("package:pkscope/models/pokemon.dart", uris)
        self.assertIn("../helpers/stub.dart", uris)
        self.assertIn("../helpers/io_stub.dart", uris)
        self.assertIn("../helpers/web_stub.dart", uris)
        self.assertIn("src/public_api.dart", uris)
        self.assertIn("src/part_a.dart", uris)
        self.assertIn("../parent.dart", uris)
        self.assertNotIn("ignored.dart", uris)

    def test_transitive_dependencies_include_cycles_workspace_packages_and_assets(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "lib" / "models").mkdir(parents=True)
            (root / "lib" / "i18n").mkdir(parents=True)
            (root / "packages" / "pkscope_core" / "lib").mkdir(parents=True)
            (root / "assets" / "db").mkdir(parents=True)
            (root / "test" / "models").mkdir(parents=True)

            (root / "assets" / "db" / "pokedex.sqlite").write_bytes(b"sqlite-data")
            (root / "lib" / "i18n" / "strings_de.i18n.json").write_text("{}", encoding="utf-8")

            # Circular Dart imports + workspace package + asset reference
            (root / "lib" / "models" / "a.dart").write_text(
                "import 'b.dart';\nimport 'package:pkscope_core/core.dart';\n",
                encoding="utf-8",
            )
            (root / "lib" / "models" / "b.dart").write_text(
                "import 'a.dart';\nfinal db = 'assets/db/pokedex.sqlite';\n",
                encoding="utf-8",
            )
            (root / "packages" / "pkscope_core" / "lib" / "core.dart").write_text(
                "const x = 1;\n",
                encoding="utf-8",
            )
            (root / "test" / "flutter_test_config.dart").write_text(
                "Future<void> testExecutable(Function main) async {}\n",
                encoding="utf-8",
            )
            test_file = root / "test" / "models" / "a_test.dart"
            test_file.write_text(
                "import 'package:pkscope/models/a.dart';\nvoid main() {}\n",
                encoding="utf-8",
            )

            deps = test_cached.compute_test_dependencies(test_file, root, suite="flutter")
            rel_deps = {p.relative_to(root).as_posix() for p in deps}

            self.assertIn("test/models/a_test.dart", rel_deps)
            self.assertIn("test/flutter_test_config.dart", rel_deps)
            self.assertIn("lib/models/a.dart", rel_deps)
            self.assertIn("lib/models/b.dart", rel_deps)
            self.assertIn("packages/pkscope_core/lib/core.dart", rel_deps)
            self.assertIn("assets/db/pokedex.sqlite", rel_deps)
            self.assertNotIn("lib/i18n/strings_de.i18n.json", rel_deps)

    def test_directory_glob_rules_track_i18n_and_screenshot_fixtures(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "lib" / "i18n").mkdir(parents=True)
            (root / "test" / "i18n").mkdir(parents=True)
            (root / "test" / "screenshots" / "fixtures").mkdir(parents=True)
            (root / "assets" / "db").mkdir(parents=True)

            (root / "lib" / "i18n" / "strings_en.i18n.json").write_text("{}", encoding="utf-8")
            (root / "lib" / "i18n" / "strings_fr.i18n.json").write_text("{}", encoding="utf-8")
            (root / "test" / "screenshots" / "fixtures" / "demo.json").write_text("{}", encoding="utf-8")
            (root / "assets" / "db" / "pokedex.sqlite").write_bytes(b"db")

            i18n_test = root / "test" / "i18n" / "parity_test.dart"
            i18n_test.write_text("void main() {}\n", encoding="utf-8")
            i18n_deps = {
                p.relative_to(root).as_posix()
                for p in test_cached.compute_test_dependencies(i18n_test, root, suite="flutter")
            }
            self.assertIn("lib/i18n/strings_en.i18n.json", i18n_deps)
            self.assertIn("lib/i18n/strings_fr.i18n.json", i18n_deps)

            ss_test = root / "test" / "screenshots" / "gen_test.dart"
            ss_test.write_text("void main() {}\n", encoding="utf-8")
            ss_deps = {
                p.relative_to(root).as_posix()
                for p in test_cached.compute_test_dependencies(ss_test, root, suite="flutter")
            }
            self.assertIn("test/screenshots/fixtures/demo.json", ss_deps)
            self.assertIn("assets/db/pokedex.sqlite", ss_deps)


class TestFingerprintingAndInvalidation(unittest.TestCase):
    def _make_repo(self, root: Path) -> Path:
        (root / "lib").mkdir(parents=True)
        (root / "test").mkdir(parents=True)
        (root / "pubspec.yaml").write_text("name: pkscope\n", encoding="utf-8")
        (root / "pubspec.lock").write_text("packages: {}\n", encoding="utf-8")
        (root / "lib" / "calc.dart").write_text("int add(int a, int b) => a + b;\n", encoding="utf-8")
        t = root / "test" / "calc_test.dart"
        t.write_text("import 'package:pkscope/calc.dart';\n", encoding="utf-8")
        return t

    def test_fingerprint_changes_on_transitive_dep_lockfile_sdk_or_env(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            test_file = self._make_repo(root)

            salt1 = test_cached.build_env_salt(
                root,
                suite="flutter",
                toolchain_versions={"flutter": "3.41.0"},
                env={"GENERATE_SCREENSHOTS": "0"},
            )
            h1, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt1)
            h1_repeat, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt1)
            self.assertEqual(h1, h1_repeat)

            # Change transitive dep
            (root / "lib" / "calc.dart").write_text("int add(int a, int b) => a + b + 1;\n", encoding="utf-8")
            h2, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt1)
            self.assertNotEqual(h1, h2)

            # Change pubspec.lock
            salt_lock = test_cached.build_env_salt(
                root,
                suite="flutter",
                toolchain_versions={"flutter": "3.41.0"},
                env={"GENERATE_SCREENSHOTS": "0"},
            )
            (root / "pubspec.lock").write_text("packages:\n  foo: 1.0.0\n", encoding="utf-8")
            salt_lock2 = test_cached.build_env_salt(
                root,
                suite="flutter",
                toolchain_versions={"flutter": "3.41.0"},
                env={"GENERATE_SCREENSHOTS": "0"},
            )
            h3, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt_lock)
            h4, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt_lock2)
            self.assertNotEqual(h3, h4)

            # Change toolchain or env var
            salt_sdk = test_cached.build_env_salt(
                root,
                suite="flutter",
                toolchain_versions={"flutter": "3.42.0"},
                env={"GENERATE_SCREENSHOTS": "0"},
            )
            h5, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt_sdk)
            self.assertNotEqual(h4, h5)

            salt_env = test_cached.build_env_salt(
                root,
                suite="flutter",
                toolchain_versions={"flutter": "3.42.0"},
                env={"GENERATE_SCREENSHOTS": "1"},
            )
            h6, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt_env)
            self.assertNotEqual(h5, h6)

            salt_langs = test_cached.build_env_salt(
                root,
                suite="flutter",
                toolchain_versions={"flutter": "3.42.0"},
                env={"GENERATE_SCREENSHOTS": "1", "SCREENSHOT_LANGS": "de,en"},
            )
            h7, _ = test_cached.compute_fingerprint(test_file, root, "flutter", salt_langs)
            self.assertNotEqual(h6, h7)


class TestDartJsonReportParser(unittest.TestCase):
    def test_partial_failure_windows_paths_and_hidden_loading_errors(self):
        repo_root = Path("C:/repo") if sys.platform.startswith("win") else Path("/repo")
        a_path = str(repo_root / "test" / "a_test.dart")
        b_path = "file:///C:/repo/test/b_test.dart" if sys.platform.startswith("win") else "file:///repo/test/b_test.dart"
        c_path = str(repo_root / "test" / "c_test.dart")

        events = [
            {"type": "suite", "suite": {"id": 1, "path": a_path}},
            {"type": "suite", "suite": {"id": 2, "path": b_path}},
            {"type": "suite", "suite": {"id": 3, "path": c_path}},
            # Suite 1: hidden loading test succeeds, real test succeeds
            {"type": "testStart", "test": {"id": 10, "suiteID": 1, "name": "loading", "metadata": {"skip": False}}},
            {"type": "testDone", "testID": 10, "result": "success", "hidden": True, "skipped": False},
            {"type": "testStart", "test": {"id": 11, "suiteID": 1, "name": "passes"}},
            {"type": "testDone", "testID": 11, "result": "success", "hidden": False, "skipped": False},
            # Suite 2: real test fails
            {"type": "testStart", "test": {"id": 20, "suiteID": 2, "name": "fails"}},
            {"type": "error", "testID": 20, "error": "Expected 1 to be 2"},
            {"type": "testDone", "testID": 20, "result": "failure", "hidden": False, "skipped": False},
            # Suite 3: hidden compile/load error must fail suite 3
            {"type": "testStart", "test": {"id": 30, "suiteID": 3, "name": "loading"}},
            {"type": "error", "testID": 30, "error": "Compile error"},
            {"type": "testDone", "testID": 30, "result": "error", "hidden": True, "skipped": False},
            {"type": "done", "success": False},
        ]
        report = "\n".join(json.dumps(e) for e in events)
        results = test_cached.parse_dart_json_report(report, repo_root)

        self.assertEqual(results.get("test/a_test.dart"), "passed")
        self.assertEqual(results.get("test/b_test.dart"), "failed")
        self.assertEqual(results.get("test/c_test.dart"), "failed")

    def test_truncated_report_without_done_does_not_mark_passed(self):
        repo_root = Path("/repo")
        events = [
            {"type": "suite", "suite": {"id": 1, "path": "/repo/test/a_test.dart"}},
            {"type": "testStart", "test": {"id": 10, "suiteID": 1, "name": "ok"}},
            {"type": "testDone", "testID": 10, "result": "success", "hidden": False, "skipped": False},
            # Crash before "done" event!
        ]
        report = "\n".join(json.dumps(e) for e in events)
        results = test_cached.parse_dart_json_report(report, repo_root)
        self.assertNotEqual(results.get("test/a_test.dart"), "passed")

    def test_url_encoded_file_uri_and_unfinished_test_start(self):
        repo_root = Path("C:/my repo") if sys.platform.startswith("win") else Path("/my repo")
        uri_path = (
            "file:///C:/my%20repo/test/a_test.dart"
            if sys.platform.startswith("win")
            else "file:///my%20repo/test/a_test.dart"
        )
        unfinished_path = str(repo_root / "test" / "b_test.dart")
        events = [
            {"type": "suite", "suite": {"id": 1, "path": uri_path}},
            {"type": "suite", "suite": {"id": 2, "path": unfinished_path}},
            {"type": "testStart", "test": {"id": 10, "suiteID": 1, "name": "ok"}},
            {"type": "testDone", "testID": 10, "result": "success", "hidden": False, "skipped": False},
            # Suite 2 starts a test that never emits testDone even though done arrives
            {"type": "testStart", "test": {"id": 20, "suiteID": 2, "name": "hung"}},
            {"type": "done", "success": True},
        ]
        report = "\n".join(json.dumps(e) for e in events)
        results = test_cached.parse_dart_json_report(report, repo_root)
        self.assertEqual(results.get("test/a_test.dart"), "passed")
        self.assertEqual(results.get("test/b_test.dart"), "incomplete")


class TestRunnerEndToEndAndCLI(unittest.TestCase):
    def _create_sample_repo(self, root: Path) -> None:
        (root / "lib").mkdir(parents=True)
        (root / "test").mkdir(parents=True)
        (root / "pubspec.yaml").write_text("name: pkscope\n", encoding="utf-8")
        (root / "pubspec.lock").write_text("packages: {}\n", encoding="utf-8")
        (root / "lib" / "alpha.dart").write_text("int alpha() => 1;\n", encoding="utf-8")
        (root / "lib" / "beta.dart").write_text("int beta() => 2;\n", encoding="utf-8")
        (root / "test" / "alpha_test.dart").write_text(
            "import 'package:pkscope/alpha.dart';\nvoid main() {}\n",
            encoding="utf-8",
        )
        (root / "test" / "beta_test.dart").write_text(
            "import 'package:pkscope/beta.dart';\nvoid main() {}\n",
            encoding="utf-8",
        )

    def test_cache_hit_miss_why_failed_no_cache_name_and_clear(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._create_sample_repo(root)
            calls = []
            fail_beta = {"flag": False}

            def fake_runner(suite, batch, repo_root, pkg_dir, extra_args, json_report_path):
                calls.append((suite, list(batch), list(extra_args)))
                if json_report_path is not None:
                    events = []
                    tid = 1
                    any_fail = False
                    for idx, rel in enumerate(batch, start=1):
                        base = pkg_dir if pkg_dir is not None else repo_root
                        suite_path = str((repo_root / rel).resolve())
                        if pkg_dir is not None:
                            suite_path = str((repo_root / rel).relative_to(pkg_dir))
                        events.append({"type": "suite", "suite": {"id": idx, "path": suite_path}})
                        events.append({"type": "testStart", "test": {"id": tid, "suiteID": idx, "name": "t"}})
                        if fail_beta["flag"] and rel.endswith("beta_test.dart"):
                            any_fail = True
                            events.append({"type": "error", "testID": tid, "error": "boom"})
                            events.append({"type": "testDone", "testID": tid, "result": "failure", "hidden": False, "skipped": False})
                        else:
                            events.append({"type": "testDone", "testID": tid, "result": "success", "hidden": False, "skipped": False})
                        tid += 1
                    events.append({"type": "done", "success": not any_fail})
                    json_report_path.write_text("\n".join(json.dumps(e) for e in events), encoding="utf-8")
                    return 1 if any_fail else 0
                return 0

            versions = {"flutter": "3.41.0", "dart": "3.12.2", "python": "3.12.0"}
            env = {}

            # 1. Cold run: both run and pass
            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(len(calls), 1)
            self.assertEqual(calls[0][1], ["test/alpha_test.dart", "test/beta_test.dart"])

            # 2. Warm run: 0 ran (all cached)
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(calls, [])

            # 3. Edit lib/beta.dart -> only beta_test.dart re-runs; simulate beta failing
            (root / "lib" / "beta.dart").write_text("int beta() => 99;\n", encoding="utf-8")
            fail_beta["flag"] = True
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 1)
            self.assertEqual(len(calls), 1)
            self.assertEqual(calls[0][1], ["test/beta_test.dart"])

            # 3b. --why reports previous status was 'failed' right after failure
            from io import StringIO
            import contextlib

            why_fail_buf = StringIO()
            with contextlib.redirect_stdout(why_fail_buf):
                rc = test_cached.main(
                    ["--why", "test/beta_test.dart"],
                    repo_root=root,
                    runner_fn=fake_runner,
                    toolchain_versions=versions,
                    env=env,
                )
            self.assertEqual(rc, 0)
            self.assertIn("previous status was 'failed'", why_fail_buf.getvalue())

            # 4. --failed should re-run ONLY previously failed beta_test.dart, even if alpha is dirty
            (root / "lib" / "alpha.dart").write_text("int alpha() => 11;\n", encoding="utf-8")
            fail_beta["flag"] = False
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter", "--failed"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(len(calls), 1)
            self.assertEqual(calls[0][1], ["test/beta_test.dart"])

            # 4b. --failed when no tests have status 'failed' returns 0 with 0 runner calls
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter", "--failed"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(calls, [])

            # Re-run alpha so cache is warm again before --name check
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(calls[0][1], ["test/alpha_test.dart"])

            # 5. --name must NEVER write to cache (invalidate alpha, run with --name, then run normally -> alpha still runs)
            (root / "lib" / "alpha.dart").write_text("int alpha() => 42;\n", encoding="utf-8")
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter", "--name", "subset"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(calls[0][1], ["test/alpha_test.dart"])

            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(calls[0][1], ["test/alpha_test.dart"])

            # 6. --no-cache forces both to run even when cached
            calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter", "--no-cache"],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env=env,
            )
            self.assertEqual(rc, 0)
            self.assertEqual(calls[0][1], ["test/alpha_test.dart", "test/beta_test.dart"])

            # 7. --why reports changed file cleanly
            (root / "lib" / "alpha.dart").write_text("int alpha() => 100;\n", encoding="utf-8")
            from io import StringIO
            import contextlib

            buf = StringIO()
            with contextlib.redirect_stdout(buf):
                rc = test_cached.main(
                    ["--why", "test/alpha_test.dart"],
                    repo_root=root,
                    runner_fn=fake_runner,
                    toolchain_versions=versions,
                    env=env,
                )
            self.assertEqual(rc, 0)
            self.assertIn("lib/alpha.dart", buf.getvalue())

            # 8. --clear-cache removes cache file and tolerates corrupt JSON
            cache_file = root / ".dart_tool" / "pkscope_test_cache.json"
            self.assertTrue(cache_file.exists())
            rc = test_cached.main(["--clear-cache"], repo_root=root)
            self.assertEqual(rc, 0)
            self.assertFalse(cache_file.exists())

            cache_file.parent.mkdir(parents=True, exist_ok=True)
            cache_file.write_text("{corrupt json", encoding="utf-8")
            loaded = test_cached.load_cache(cache_file)
            self.assertEqual(loaded.get("tests"), {})

    def test_chunk_paths_for_cli_splits_long_batches(self):
        paths = [f"test/dir_{i}/some_really_long_test_file_name_{i}.dart" for i in range(150)]
        chunks = test_cached.chunk_paths_for_cli(paths, max_chars=500, max_files=20)
        self.assertGreater(len(chunks), 7)
        self.assertEqual([p for c in chunks for p in c], paths)
        for c in chunks:
            self.assertLessEqual(len(c), 20)

    def test_lazy_toolchain_detection_skips_flutter_and_dart_for_python_suite(self):
        from unittest import mock

        with mock.patch.object(test_cached.shutil, "which") as mock_which, mock.patch.object(
            test_cached.subprocess, "run"
        ) as mock_run:
            versions = test_cached.detect_toolchain_versions(suites={"python"})
        self.assertIn("python", versions)
        self.assertNotIn("flutter", versions)
        self.assertNotIn("dart", versions)
        mock_which.assert_not_called()
        mock_run.assert_not_called()

    def test_stale_cache_entries_pruned_on_full_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._create_sample_repo(root)

            def fake_runner(suite, batch, repo_root, pkg_dir, extra_args, json_report_path):
                events = []
                for idx, rel in enumerate(batch, start=1):
                    suite_path = str((repo_root / rel).resolve())
                    events.append({"type": "suite", "suite": {"id": idx, "path": suite_path}})
                    events.append({"type": "testStart", "test": {"id": idx, "suiteID": idx, "name": "t"}})
                    events.append(
                        {"type": "testDone", "testID": idx, "result": "success", "hidden": False, "skipped": False}
                    )
                events.append({"type": "done", "success": True})
                json_report_path.write_text("\n".join(json.dumps(e) for e in events), encoding="utf-8")
                return 0

            versions = {"flutter": "3.41.0", "dart": "3.12.2", "python": "3.12.0"}
            rc = test_cached.main(
                [],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env={},
            )
            self.assertEqual(rc, 0)

            cache_file = root / ".dart_tool" / "pkscope_test_cache.json"
            data_before = test_cached.load_cache(cache_file)
            self.assertIn("test/beta_test.dart", data_before["tests"])

            # Delete beta_test.dart; next full run has 0 dirty tests (alpha is cached), yet must prune beta.
            (root / "test" / "beta_test.dart").unlink()
            rc = test_cached.main(
                [],
                repo_root=root,
                runner_fn=fake_runner,
                toolchain_versions=versions,
                env={},
            )
            self.assertEqual(rc, 0)
            data_after = test_cached.load_cache(cache_file)
            self.assertIn("test/alpha_test.dart", data_after["tests"])
            self.assertNotIn("test/beta_test.dart", data_after["tests"])


class TestTempDirCleanup(unittest.TestCase):
    def _create_sample_repo(self, root: Path) -> None:
        (root / "lib").mkdir(parents=True)
        (root / "test").mkdir(parents=True)
        (root / "test" / "tool").mkdir(parents=True)
        (root / "packages" / "pkscope_core" / "test").mkdir(parents=True)
        (root / "pubspec.yaml").write_text("name: pkscope\n", encoding="utf-8")
        (root / "pubspec.lock").write_text("packages: {}\n", encoding="utf-8")
        (root / "lib" / "alpha.dart").write_text("int alpha() => 1;\n", encoding="utf-8")
        (root / "test" / "alpha_test.dart").write_text(
            "import 'package:pkscope/alpha.dart';\nvoid main() {}\n",
            encoding="utf-8",
        )
        (root / "packages" / "pkscope_core" / "test" / "core_test.dart").write_text(
            "void main() {}\n",
            encoding="utf-8",
        )
        (root / "test" / "tool" / "test_sample.py").write_text(
            "import unittest\nclass T(unittest.TestCase):\n    def test_ok(self): pass\n",
            encoding="utf-8",
        )

    def _write_passing_report(self, batch, repo_root, pkg_dir, json_report_path):
        events = []
        for idx, rel in enumerate(batch, start=1):
            suite_path = (
                str((repo_root / rel).relative_to(pkg_dir))
                if pkg_dir is not None
                else str((repo_root / rel).resolve())
            )
            events.append({"type": "suite", "suite": {"id": idx, "path": suite_path}})
            events.append({"type": "testStart", "test": {"id": idx, "suiteID": idx, "name": "t"}})
            events.append(
                {"type": "testDone", "testID": idx, "result": "success", "hidden": False, "skipped": False}
            )
        events.append({"type": "done", "success": True})
        json_report_path.write_text("\n".join(json.dumps(e) for e in events), encoding="utf-8")

    def test_cleanup_removes_proc_dirs_and_empty_parents_for_both_prefixes(self):
        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            pks = temp_root / "pkscope_test_dbs"
            pv = temp_root / "pokevault_test_dbs"
            (pks / "proc_1001").mkdir(parents=True)
            (pks / "proc_1001" / "pokedex.sqlite").write_bytes(b"db")
            (pks / "proc_1002").mkdir(parents=True)
            (pv / "proc_2001").mkdir(parents=True)
            (pv / "proc_2001" / "user_data.sqlite").write_bytes(b"db")

            removed = test_cached.cleanup_test_temp_dirs(temp_root=temp_root)
            self.assertEqual(removed, 3)
            self.assertFalse(pks.exists())
            self.assertFalse(pv.exists())

    def test_cleanup_preserves_non_proc_entries_and_non_empty_parent(self):
        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            pks = temp_root / "pkscope_test_dbs"
            (pks / "proc_1001").mkdir(parents=True)
            (pks / "keep_dir").mkdir(parents=True)
            (pks / "notes.txt").write_text("keep", encoding="utf-8")

            removed = test_cached.cleanup_test_temp_dirs(temp_root=temp_root)
            self.assertEqual(removed, 1)
            self.assertFalse((pks / "proc_1001").exists())
            self.assertTrue((pks / "keep_dir").exists())
            self.assertTrue((pks / "notes.txt").exists())
            self.assertTrue(pks.exists())

    def test_cleanup_continues_when_one_dir_is_locked(self):
        from unittest import mock

        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            pks = temp_root / "pkscope_test_dbs"
            locked = pks / "proc_1111"
            unlocked = pks / "proc_2222"
            locked.mkdir(parents=True)
            unlocked.mkdir(parents=True)

            real_rmtree = test_cached.shutil.rmtree

            def selective_rmtree(path, *args, **kwargs):
                if Path(path).resolve() == locked.resolve():
                    raise PermissionError("file in use")
                return real_rmtree(path, *args, **kwargs)

            with mock.patch.object(test_cached.shutil, "rmtree", side_effect=selective_rmtree):
                removed = test_cached.cleanup_test_temp_dirs(temp_root=temp_root)

            self.assertEqual(removed, 1)
            self.assertTrue(locked.exists())
            self.assertFalse(unlocked.exists())
            self.assertTrue(pks.exists())

    def test_main_invokes_cleanup_on_flutter_and_packages_even_on_failure_and_interrupt(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._create_sample_repo(root)
            versions = {"flutter": "3.41.0", "dart": "3.12.2", "python": "3.12.0"}

            # 1. Flutter success -> cleanup called once
            cleanup_calls = []

            def pass_runner(suite, batch, repo_root, pkg_dir, extra_args, json_report_path):
                if json_report_path is not None:
                    self._write_passing_report(batch, repo_root, pkg_dir, json_report_path)
                return 0

            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=pass_runner,
                cleanup_fn=lambda: cleanup_calls.append("called") or 0,
                toolchain_versions=versions,
                env={},
            )
            self.assertEqual(rc, 0)
            self.assertEqual(len(cleanup_calls), 1)

            # 2. Warm cache hit (0 ran) -> cleanup NOT called
            cleanup_calls.clear()
            rc = test_cached.main(
                ["--suite", "flutter"],
                repo_root=root,
                runner_fn=pass_runner,
                cleanup_fn=lambda: cleanup_calls.append("called") or 0,
                toolchain_versions=versions,
                env={},
            )
            self.assertEqual(rc, 0)
            self.assertEqual(len(cleanup_calls), 0)

            # 3. Packages failure (rc=1) -> cleanup still called
            cleanup_calls.clear()

            def fail_runner(suite, batch, repo_root, pkg_dir, extra_args, json_report_path):
                return 1

            rc = test_cached.main(
                ["--suite", "packages", "--no-cache"],
                repo_root=root,
                runner_fn=fail_runner,
                cleanup_fn=lambda: cleanup_calls.append("called") or 0,
                toolchain_versions=versions,
                env={},
            )
            self.assertEqual(rc, 1)
            self.assertEqual(len(cleanup_calls), 1)

            # 4. KeyboardInterrupt during flutter run -> cleanup still called
            cleanup_calls.clear()

            def interrupt_runner(suite, batch, repo_root, pkg_dir, extra_args, json_report_path):
                raise KeyboardInterrupt()

            with self.assertRaises(KeyboardInterrupt):
                test_cached.main(
                    ["--suite", "flutter", "--no-cache"],
                    repo_root=root,
                    runner_fn=interrupt_runner,
                    cleanup_fn=lambda: cleanup_calls.append("called") or 0,
                    toolchain_versions=versions,
                    env={},
                )
            self.assertEqual(len(cleanup_calls), 1)

            # 5. Python-only suite -> cleanup NOT called
            cleanup_calls.clear()
            rc = test_cached.main(
                ["--suite", "python", "--no-cache"],
                repo_root=root,
                runner_fn=pass_runner,
                cleanup_fn=lambda: cleanup_calls.append("called") or 0,
                toolchain_versions=versions,
                env={},
            )
            self.assertEqual(rc, 0)
            self.assertEqual(len(cleanup_calls), 0)

    def test_cleanup_removes_stale_prefix_dirs_and_preserves_fresh_and_unrelated_dirs(self):
        import os

        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            now = 1_700_000_000.0
            old_ts = now - 7200.0  # 2h ago
            fresh_ts = now - 300.0  # 5m ago

            stale_dirs = [
                temp_root / "shiny_hunt_sync_test_abc",
                temp_root / "pokevault_sync_test_123",
                temp_root / "pkscope_offline_store_test_xyz",
            ]
            for d in stale_dirs:
                d.mkdir()
                f = d / "user_data.sqlite"
                f.write_bytes(b"old")
                os.utime(f, (old_ts, old_ts))
                os.utime(d, (old_ts, old_ts))

            fresh_dir = temp_root / "pokevault_downgrade_test_fresh"
            fresh_dir.mkdir()
            fresh_file = fresh_dir / "test_user_data.sqlite"
            fresh_file.write_bytes(b"new")
            os.utime(fresh_file, (fresh_ts, fresh_ts))
            os.utime(fresh_dir, (fresh_ts, fresh_ts))

            # Dir itself is old, but a direct child file is fresh -> must be kept
            active_dir = temp_root / "shiny_hunt_sync_test_active"
            active_dir.mkdir()
            active_file = active_dir / "user_data.sqlite"
            active_file.write_bytes(b"active")
            os.utime(active_file, (fresh_ts, fresh_ts))
            os.utime(active_dir, (old_ts, old_ts))

            unrelated_dirs = [
                temp_root / "MSBuildTemp",
                temp_root / "WinGet",
                temp_root / "random_dir",
            ]
            for d in unrelated_dirs:
                d.mkdir()
                os.utime(d, (old_ts, old_ts))

            removed = test_cached.cleanup_test_temp_dirs(
                temp_root=temp_root,
                stale_prefix_max_age_seconds=3600.0,
                now=now,
            )

            self.assertEqual(removed, 3)
            for d in stale_dirs:
                self.assertFalse(d.exists(), f"Expected stale dir removed: {d}")
            self.assertTrue(fresh_dir.exists())
            self.assertTrue(active_dir.exists())
            for d in unrelated_dirs:
                self.assertTrue(d.exists(), f"Expected unrelated dir kept: {d}")

    def test_cleanup_skips_locked_stale_prefix_dir_and_cleans_others(self):
        import os
        from unittest import mock

        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            now = 1_700_000_000.0
            old_ts = now - 7200.0

            locked = temp_root / "shiny_hunt_sync_test_locked"
            unlocked = temp_root / "pokevault_sync_test_unlocked"
            for d in (locked, unlocked):
                d.mkdir()
                os.utime(d, (old_ts, old_ts))

            real_rmtree = test_cached.shutil.rmtree

            def selective_rmtree(path, *args, **kwargs):
                if Path(path).resolve() == locked.resolve():
                    raise PermissionError("file in use")
                return real_rmtree(path, *args, **kwargs)

            with mock.patch.object(test_cached.shutil, "rmtree", side_effect=selective_rmtree):
                removed = test_cached.cleanup_test_temp_dirs(
                    temp_root=temp_root,
                    stale_prefix_max_age_seconds=3600.0,
                    now=now,
                )

            self.assertEqual(removed, 1)
            self.assertTrue(locked.exists())
            self.assertFalse(unlocked.exists())

    def test_cleanup_matches_specific_pv_prefixes_and_preserves_other_pv_dirs(self):
        import os

        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            now = 1_700_000_000.0
            old_ts = now - 7200.0

            pv_test_dirs = [
                temp_root / "pv_unified_screen_abc",
                temp_root / "pv_cloud_prefs_def",
                temp_root / "pv_manual_sync_prefs_ghi",
                temp_root / "pv_app_ota_test_jkl",
            ]
            for d in pv_test_dirs:
                d.mkdir()
                os.utime(d, (old_ts, old_ts))

            unrelated_pv = temp_root / "pv_other_tool_123"
            unrelated_pv.mkdir()
            os.utime(unrelated_pv, (old_ts, old_ts))

            removed = test_cached.cleanup_test_temp_dirs(
                temp_root=temp_root,
                stale_prefix_max_age_seconds=3600.0,
                now=now,
            )

            self.assertEqual(removed, 4)
            for d in pv_test_dirs:
                self.assertFalse(d.exists(), f"Expected stale pv test dir removed: {d}")
            self.assertTrue(unrelated_pv.exists(), "Expected unrelated pv_ dir preserved")

    def test_cleanup_skips_symlinked_stale_prefix_dir(self):
        import os
        from unittest import mock

        with tempfile.TemporaryDirectory() as tmp:
            temp_root = Path(tmp)
            now = 1_700_000_000.0
            old_ts = now - 7200.0

            symlink_dir = temp_root / "pkscope_symlink_test_1"
            symlink_dir.mkdir()
            os.utime(symlink_dir, (old_ts, old_ts))

            real_dir = temp_root / "pkscope_real_test_1"
            real_dir.mkdir()
            os.utime(real_dir, (old_ts, old_ts))

            real_is_symlink = Path.is_symlink

            def fake_is_symlink(self):
                if self.name == "pkscope_symlink_test_1":
                    return True
                return real_is_symlink(self)

            with mock.patch.object(Path, "is_symlink", fake_is_symlink), \
                 mock.patch.object(Path, "iterdir", autospec=True, wraps=Path.iterdir) as mock_iterdir:
                removed = test_cached.cleanup_test_temp_dirs(
                    temp_root=temp_root,
                    stale_prefix_max_age_seconds=3600.0,
                    now=now,
                )

            self.assertEqual(removed, 1)
            self.assertTrue(symlink_dir.exists(), "Expected symlinked dir skipped")
            self.assertFalse(real_dir.exists(), "Expected real stale dir removed")
            traversed = [call.args[0] for call in mock_iterdir.call_args_list]
            self.assertNotIn(symlink_dir, traversed)


if __name__ == "__main__":
    unittest.main()
