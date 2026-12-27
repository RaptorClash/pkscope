import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import sys
sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent / "tool"))

from extract_release_info import (
    extract_release_title,
    get_pubspec_version,
    determine_release_metadata,
)

class TestExtractReleaseInfo(unittest.TestCase):
    def test_extract_title_from_quotes_standard(self):
        content = '# PKScope v1.7.0 Release Notes — "The Language Expansion"\n\nDetails...'
        title = extract_release_title(content)
        self.assertEqual(title, "The Language Expansion")

    def test_extract_title_from_smart_quotes(self):
        content = '# PKScope v1.7.0 Release Notes — “The Smart Expansion”\n\nDetails...'
        title = extract_release_title(content)
        self.assertEqual(title, "The Smart Expansion")

    def test_extract_title_fallback_when_no_quotes(self):
        content = "# PKScope v1.7.0 Release Notes — Simple Title\n\nDetails..."
        title = extract_release_title(content, fallback_tag="v1.7.0")
        self.assertEqual(title, "PKScope v1.7.0 Release Notes — Simple Title")

    def test_extract_title_empty_content_uses_fallback(self):
        title = extract_release_title("", fallback_tag="v1.7.0")
        self.assertEqual(title, "v1.7.0")

    def test_get_pubspec_version(self):
        yaml_content = "name: pkscope\nversion: 1.7.0+9\ndescription: A test app"
        with tempfile.NamedTemporaryFile("w", delete=False, suffix=".yaml") as f:
            f.write(yaml_content)
            temp_path = f.name
        try:
            version = get_pubspec_version(temp_path)
            self.assertEqual(version, "1.7.0")
        finally:
            if os.path.exists(temp_path):
                os.remove(temp_path)

    def test_determine_release_metadata_main_branch(self):
        notes_content = '# PKScope v1.7.0 Release Notes — "The Language Expansion"\n\nBody'
        meta = determine_release_metadata(
            ref_name="main",
            input_tag="",
            notes_content=notes_content,
            pubspec_version="1.7.0",
        )
        self.assertEqual(meta["tag_name"], "v1.7.0")
        self.assertEqual(meta["artifact_version"], "1.7.0")
        self.assertEqual(meta["release_title"], "The Language Expansion")
        self.assertFalse(meta["is_prerelease"])

    def test_determine_release_metadata_beta_tag(self):
        notes_content = '# PKScope v1.7.0-beta.1 — "Beta Test Release"\n\nBody'
        meta = determine_release_metadata(
            ref_name="v1.7.0-beta.1",
            input_tag="",
            notes_content=notes_content,
            pubspec_version="1.7.0",
        )
        self.assertEqual(meta["tag_name"], "v1.7.0-beta.1")
        self.assertEqual(meta["artifact_version"], "1.7.0-beta.1")
        self.assertEqual(meta["release_title"], "Beta Test Release")
        self.assertTrue(meta["is_prerelease"])

    def test_determine_release_metadata_explicit_input(self):
        meta = determine_release_metadata(
            ref_name="main",
            input_tag="v1.7.0-rc.1",
            notes_content="No quotes here",
            pubspec_version="1.7.0",
        )
        self.assertEqual(meta["tag_name"], "v1.7.0-rc.1")
        self.assertEqual(meta["artifact_version"], "1.7.0-rc.1")
        self.assertTrue(meta["is_prerelease"])

    def test_non_release_refs_starting_with_v_fall_back_to_pubspec_version(self):
        for ref in ("verify-fix", "v-test", "vnext"):
            with self.subTest(ref_name=ref):
                meta = determine_release_metadata(
                    ref_name=ref,
                    input_tag="",
                    notes_content="Release notes",
                    pubspec_version="1.7.0",
                )
                self.assertEqual(meta["tag_name"], "v1.7.0")
                self.assertEqual(meta["artifact_version"], "1.7.0")

    def test_explicit_input_without_v_prefix_normalizes_tag_and_artifact_version(self):
        meta = determine_release_metadata(
            ref_name="main",
            input_tag="1.7.1-beta.1",
            notes_content="Beta notes",
            pubspec_version="1.7.0",
        )
        self.assertEqual(meta["tag_name"], "v1.7.1-beta.1")
        self.assertEqual(meta["artifact_version"], "1.7.1-beta.1")
        self.assertTrue(meta["is_prerelease"])

    def test_invalid_explicit_input_tag_raises_value_error(self):
        for bad_tag in ("../evil", "v1.7.1; rm -rf /", "v1.7", "latest", "v1.7.1 beta"):
            with self.subTest(input_tag=bad_tag):
                with self.assertRaises(ValueError):
                    determine_release_metadata(
                        ref_name="main",
                        input_tag=bad_tag,
                        notes_content="Notes",
                        pubspec_version="1.7.0",
                    )

    def test_cli_writes_artifact_version_to_github_output(self):
        script_path = Path(__file__).resolve().parent.parent.parent / "tool" / "extract_release_info.py"
        with tempfile.NamedTemporaryFile("w+", delete=False, suffix=".out", encoding="utf-8") as f:
            out_path = f.name
        try:
            proc = subprocess.run(
                [
                    sys.executable,
                    str(script_path),
                    "--ref",
                    "main",
                    "--tag-input",
                    "1.7.1-beta.2",
                    "--github-output",
                    out_path,
                ],
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertEqual(proc.returncode, 0)
            output_content = Path(out_path).read_text(encoding="utf-8")
            self.assertIn("tag_name=v1.7.1-beta.2\n", output_content)
            self.assertIn("artifact_version=1.7.1-beta.2\n", output_content)
            self.assertIn("is_prerelease=true\n", output_content)
        finally:
            if os.path.exists(out_path):
                os.remove(out_path)

if __name__ == "__main__":
    unittest.main()
