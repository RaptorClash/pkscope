import unittest
import sys
import os

# Add project root to sys.path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from tool.bump_version import (
    WORKSPACE_PUBSPEC_PATHS,
    parse_version,
    calculate_next_version,
    update_pubspec_content,
    update_app_identity_version,
    update_appimage_version,
    sync_workspace_pubspecs,
)

class TestBumpVersion(unittest.TestCase):
    def test_parse_version(self):
        v_name, build = parse_version("1.5.0+6")
        self.assertEqual(v_name, "1.5.0")
        self.assertEqual(build, 6)

        v_name2, build2 = parse_version("2.1.3")
        self.assertEqual(v_name2, "2.1.3")
        self.assertEqual(build2, 1)

    def test_calculate_patch(self):
        next_v = calculate_next_version("1.5.0", 6, "patch")
        self.assertEqual(next_v, "1.5.1+7")

    def test_calculate_minor(self):
        next_v = calculate_next_version("1.5.0", 6, "minor")
        self.assertEqual(next_v, "1.6.0+7")

    def test_calculate_major(self):
        next_v = calculate_next_version("1.5.0", 6, "major")
        self.assertEqual(next_v, "2.0.0+7")

    def test_calculate_beta_initial(self):
        next_v = calculate_next_version("1.6.1", 8, "beta")
        self.assertEqual(next_v, "1.7.0-beta.1+9")

    def test_calculate_beta_increment(self):
        next_v = calculate_next_version("1.7.0-beta.1", 9, "beta")
        self.assertEqual(next_v, "1.7.0-beta.2+10")

    def test_calculate_explicit_version(self):
        next_v = calculate_next_version("1.5.0", 6, "1.6.0")
        self.assertEqual(next_v, "1.6.0+7")

    def test_calculate_explicit_with_build(self):
        next_v = calculate_next_version("1.5.0", 6, "1.6.0+15")
        self.assertEqual(next_v, "1.6.0+15")

    def test_update_pubspec_content(self):
        sample = """name: pkscope
description: "PKScope app."
version: 1.5.0+6

environment:
  sdk: ^3.12.2
"""
        updated = update_pubspec_content(sample, "1.6.0+7")
        self.assertIn("version: 1.6.0+7\n", updated)
        self.assertIn("name: pkscope\n", updated)

    def test_update_app_identity_version(self):
        sample = """class AppIdentity {
  static const String appName = 'PKScope';
  static const String appVersion = '1.7.0';
  static const String cliCommand = 'pkscope';
}
"""
        updated = update_app_identity_version(sample, "1.8.0-beta.1")
        self.assertIn("static const String appVersion = '1.8.0-beta.1';", updated)
        self.assertIn("static const String appName = 'PKScope';", updated)

        with self.assertRaises(ValueError):
            update_app_identity_version("class AppIdentity {}", "1.8.0")

    def test_sync_workspace_pubspecs(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            pkg_paths = []
            for name in ("pkscope_core", "pkscope_cli", "pkscope_tui"):
                p_dir = os.path.join(tmp, name)
                os.makedirs(p_dir, exist_ok=True)
                p_file = os.path.join(p_dir, "pubspec.yaml")
                with open(p_file, "w", encoding="utf-8") as f:
                    f.write(f"name: {name}\nversion: 1.7.0\npublish_to: 'none'\n")
                pkg_paths.append(p_file)

            updated = sync_workspace_pubspecs("1.8.0-beta.1", pkg_paths)
            self.assertEqual(updated, pkg_paths)
            for p_file in pkg_paths:
                with open(p_file, "r", encoding="utf-8") as f:
                    self.assertIn("version: 1.8.0-beta.1\n", f.read())

        self.assertEqual(len(WORKSPACE_PUBSPEC_PATHS), 3)

    def test_update_appimage_version(self):
        sample = """version: 1

AppDir:
  path: ./AppDir
  app_info:
    id: pkscope
    name: PKScope
    icon: pkscope
    version: '1.0.0'
    exec: usr/bin/PKScope
"""
        updated = update_appimage_version(sample, "1.8.0-beta.1")
        self.assertIn("    version: '1.8.0-beta.1'\n", updated)
        self.assertIn("version: 1\n", updated)

        with self.assertRaises(ValueError):
            update_appimage_version("version: 1\nAppDir:\n  path: ./AppDir\n", "1.8.0")

if __name__ == '__main__':
    unittest.main()
