import unittest
import sys
import os
import re

# Ensure tool folder is on sys.path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', 'tool')))

from translate_all import (
    mask_placeholders,
    unmask_placeholders,
    compute_text_hash,
    rewrite_markdown_links,
    generate_header_language_nav,
    collect_uncached_strings,
    get_target_doc_path,
    get_source_doc_path,
    auto_detect_source_lang,
    translate_markdown_file,
)

class TestTranslationPipeline(unittest.TestCase):
    def test_mask_and_unmask_slang_variables(self):
        original = "Hallo {name}, du hast {count} Pokémon gefangen!\nGlückwunsch!"
        masked, placeholders = mask_placeholders(original)
        
        # Check that {name}, {count}, and \n were protected
        self.assertNotIn("{name}", masked)
        self.assertNotIn("{count}", masked)
        self.assertNotIn("\n", masked)
        
        # Simulate translation of text surrounding tokens
        simulated_translated = masked.replace("Hallo", "Hello").replace("gefangen", "caught").replace("Glückwunsch", "Congrats")
        
        restored = unmask_placeholders(simulated_translated, placeholders)
        self.assertEqual(restored, "Hello {name}, du hast {count} Pokémon caught!\nCongrats!")

    def test_mask_and_unmask_plural_slang_constructs(self):
        original = "Gefunden: {count, plural, =1{1 Eintrag} other{# Einträge}} im Dex."
        masked, placeholders = mask_placeholders(original)
        self.assertNotIn("{count, plural", masked)
        
        restored = unmask_placeholders(masked, placeholders)
        self.assertEqual(restored, original)

    def test_compute_text_hash(self):
        h1 = compute_text_hash("Hallo Welt")
        h2 = compute_text_hash("Hallo Welt")
        h3 = compute_text_hash("Hello World")
        self.assertEqual(h1, h2)
        self.assertNotEqual(h1, h3)

    def test_rewrite_markdown_links(self):
        doc = "Hier ist die [Dokumentation](tool/README.de.md) und der [Workflow](docs/GIT_WORKFLOW_AND_RELEASES.md)."
        rewritten = rewrite_markdown_links(doc, target_lang="fr", is_target_in_locales=False)
        
        self.assertIn("tool/locales/README.fr.md", rewritten)
        self.assertIn("docs/locales/GIT_WORKFLOW_AND_RELEASES.fr.md", rewritten)

    def test_rewrite_markdown_links_when_target_in_locales(self):
        doc = "Hier ist das Skript [bump_version.py](bump_version.py) und die [Data Pipeline](data_pipeline/README.md)."
        rewritten = rewrite_markdown_links(doc, target_lang="de", is_target_in_locales=True)
        # Sibling files in parent dir must be prefixed with ../
        self.assertIn("../bump_version.py", rewritten)
        # Other doc links must point to their respective locales folder
        self.assertIn("../data_pipeline/locales/README.de.md", rewritten)

    def test_rewrite_markdown_links_architecture_and_docs(self):
        doc = "Siehe [Architektur](ARCHITECTURE.md) und [Workflow](docs/GIT_WORKFLOW_AND_RELEASES.md)."
        # From root to German
        rewritten_root = rewrite_markdown_links(doc, target_lang="de", is_target_in_locales=False)
        self.assertIn("locales/ARCHITECTURE.de.md", rewritten_root)
        self.assertIn("docs/locales/GIT_WORKFLOW_AND_RELEASES.de.md", rewritten_root)

        # From locales/ folder to German (both in same locales folder -> sibling)
        rewritten_locale = rewrite_markdown_links(doc, target_lang="de", is_target_in_locales=True)
        self.assertIn("ARCHITECTURE.de.md", rewritten_locale)
        self.assertNotIn("../ARCHITECTURE.de.md", rewritten_locale)
        self.assertNotIn("../../ARCHITECTURE.md", rewritten_locale)
        self.assertIn("../docs/locales/GIT_WORKFLOW_AND_RELEASES.de.md", rewritten_locale)

    def test_rewrite_markdown_links_prevents_double_parent_traversal(self):
        # Even if source already has ../, it must not become ../../
        doc = "Siehe [Architektur](../ARCHITECTURE.md) und [CLI](../docs/CLI_AND_API.md)."
        rewritten = rewrite_markdown_links(doc, target_lang="de", is_target_in_locales=True)
        self.assertIn("ARCHITECTURE.de.md", rewritten)
        self.assertIn("../docs/CLI_AND_API.md", rewritten)
        self.assertNotIn("../../", rewritten)

    def test_generate_header_language_nav_architecture(self):
        languages = [
            {"code": "en", "flag": "🇬🇧", "nameNative": "English"},
            {"code": "de", "flag": "🇩🇪", "nameNative": "Deutsch"},
        ]
        nav_root = generate_header_language_nav("ARCHITECTURE.md", languages, current_lang="en", is_in_locales=False)
        self.assertIn("**[🇬🇧 English](ARCHITECTURE.md)**", nav_root)
        self.assertIn("[🇩🇪 Deutsch](locales/ARCHITECTURE.de.md)", nav_root)

        nav_locale = generate_header_language_nav("ARCHITECTURE.de.md", languages, current_lang="de", is_in_locales=True)
        self.assertIn("[🇬🇧 English](../ARCHITECTURE.md)", nav_locale)
        self.assertIn("**[🇩🇪 Deutsch](ARCHITECTURE.de.md)**", nav_locale)

    def test_generate_header_language_nav_canonical_and_locales(self):
        languages = [
            {"code": "en", "flag": "🇬🇧", "nameNative": "English"},
            {"code": "de", "flag": "🇩🇪", "nameNative": "Deutsch"},
            {"code": "fr", "flag": "🇫🇷", "nameNative": "Français"},
        ]
        # Canonical English README (outside locales)
        nav_root = generate_header_language_nav("README.md", languages, current_lang="en", is_in_locales=False)
        self.assertIn("**[🇬🇧 English](README.md)**", nav_root)
        self.assertIn("[🇩🇪 Deutsch](locales/README.de.md)", nav_root)
        self.assertIn("[🇫🇷 Français](locales/README.fr.md)", nav_root)

        # Translated README inside locales folder
        nav_locale = generate_header_language_nav("README.de.md", languages, current_lang="de", is_in_locales=True)
        self.assertIn("[🇬🇧 English](../README.md)", nav_locale)
        self.assertIn("**[🇩🇪 Deutsch](README.de.md)**", nav_locale)
        self.assertIn("[🇫🇷 Français](README.fr.md)", nav_locale)

    def test_collect_uncached_strings(self):
        source = {
            "key1": "Hallo Welt",
            "key2": "Speichern",
            "nested": {
                "key3": "Abbrechen"
            }
        }
        # target already has genuine translation for key1, but key2 is equal to source (untranslated), and key3 is missing
        target = {
            "key1": "Hello World",
            "key2": "Speichern"
        }
        cache = {}
        uncached = set()
        collect_uncached_strings(source, target, "en", cache, uncached)
        
        # key1 should have been populated into cache
        h1 = compute_text_hash("Hallo Welt")
        self.assertEqual(cache["en"][h1], "Hello World")
        # key2 and key3 should be marked as uncached
        self.assertIn("Speichern", uncached)
        self.assertIn("Abbrechen", uncached)
        self.assertNotIn("Hallo Welt", uncached)

    def test_doc_path_resolution(self):
        from pathlib import Path
        canonical = Path("tool/README.md")
        
        # English resolves to canonical
        en_target = get_target_doc_path(canonical, "en")
        self.assertEqual(en_target, Path("tool/README.md"))
        
        # Non-English resolves into locales folder
        de_target = get_target_doc_path(canonical, "de")
        self.assertEqual(de_target, Path("tool/locales/README.de.md"))
        
        fr_target = get_target_doc_path(canonical, "fr")
        self.assertEqual(fr_target, Path("tool/locales/README.fr.md"))

    def test_source_doc_resolution(self):
        from pathlib import Path
        canonical = Path("tool/README.md")
        
        # When source is English
        src_en = get_source_doc_path(canonical, "en")
        self.assertEqual(src_en, Path("tool/README.md"))
        
        # When source is German
        src_de = get_source_doc_path(canonical, "de")
        self.assertEqual(src_de, Path("tool/locales/README.de.md"))

    def test_auto_detect_source_lang_by_mtime(self):
        import tempfile
        import time
        from pathlib import Path

        with tempfile.TemporaryDirectory() as tmpdir:
            tmppath = Path(tmpdir)
            canonical = tmppath / "README.md"
            locales_dir = tmppath / "locales"
            locales_dir.mkdir()
            de_file = locales_dir / "README.de.md"

            # 1. German created first, then English updated -> English should be detected
            de_file.write_text("Deutsch", encoding="utf-8")
            time.sleep(0.05)
            canonical.write_text("English", encoding="utf-8")
            self.assertEqual(auto_detect_source_lang(canonical), "en")

            # 2. German touched/updated -> German should be detected
            time.sleep(0.05)
            de_file.write_text("Neues Deutsch", encoding="utf-8")
            self.assertEqual(auto_detect_source_lang(canonical), "de")

    def test_translate_markdown_skips_multi_badge_paragraph(self):
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        import translate_all

        badges = "\n".join([
            "[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)",
            "![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)",
            "![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)",
        ])
        with tempfile.TemporaryDirectory() as tmpdir:
            root = Path(tmpdir)
            src = root / "README.md"
            dst = root / "locales" / "README.de.md"
            dst.parent.mkdir(parents=True)
            src.write_text(f"# PKScope\n\n{badges}\n\nSimple text.\n", encoding="utf-8")
            langs = [
                {"code": "en", "flag": "🇬🇧", "nameNative": "English"},
                {"code": "de", "flag": "🇩🇪", "nameNative": "Deutsch"},
            ]

            def fake_batch(uncached, target_lang, cache, batch_size=8, source_lang="en"):
                cache_key = target_lang if source_lang == "de" else f"{source_lang}->{target_lang}"
                lang_cache = cache.setdefault(cache_key, {})
                for item in uncached:
                    # Simulate translator mangling any placeholder sent to it
                    lang_cache[compute_text_hash(item)] = item.replace("BADGE", "ABZEICHEN").replace("Simple text.", "Einfacher Text.")

            def fake_single(text, target_lang, cache, source_lang="en"):
                cache_key = target_lang if source_lang == "de" else f"{source_lang}->{target_lang}"
                return cache.get(cache_key, {}).get(compute_text_hash(text), text.replace("BADGE", "ABZEICHEN"))

            with patch.object(translate_all, "batch_translate_strings", side_effect=fake_batch), \
                 patch.object(translate_all, "translate_single_string", side_effect=fake_single):
                translate_markdown_file(
                    src,
                    "de",
                    langs,
                    {},
                    source_lang="en",
                    overwrite=True,
                )

            out = dst.read_text(encoding="utf-8")
            self.assertNotIn("ABZEICHEN", out)
            self.assertIn("[![CI Quality Gate]", out)
            self.assertIn("![License]", out)

    def test_translate_markdown_protects_inline_code_spans(self):
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        import translate_all

        md_body = (
            "# PKScope\n\n"
            "Run `pkscope` (`--json`, `shell`) with `pokedex.sqlite` and `dart build cli`.\n\n"
            "```bash\n"
            "dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out\n"
            "```\n"
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            root = Path(tmpdir)
            src = root / "README.md"
            dst = root / "locales" / "README.de.md"
            dst.parent.mkdir(parents=True)
            src.write_text(md_body, encoding="utf-8")
            langs = [
                {"code": "en", "flag": "🇬🇧", "nameNative": "English"},
                {"code": "de", "flag": "🇩🇪", "nameNative": "Deutsch"},
            ]

            sent_to_translator = []

            def fake_batch(uncached, target_lang, cache, batch_size=8, source_lang="en"):
                cache_key = target_lang if source_lang == "de" else f"{source_lang}->{target_lang}"
                lang_cache = cache.setdefault(cache_key, {})
                for item in uncached:
                    sent_to_translator.append(item)
                    # Simulate translator quoting backticks or mangling casing/spaces if unprotected
                    mangled = (
                        item.replace("Run ", "Starte ")
                        .replace(" with ", " mit ")
                        .replace(" and ", " und ")
                        .replace("`shell`", "„Shell“")
                        .replace("`pkscope`", "„pkscope“")
                        .replace("__INLINE_CODE_", "__inline_code_")
                    )
                    lang_cache[compute_text_hash(item)] = mangled

            def fake_single(text, target_lang, cache, source_lang="en"):
                cache_key = target_lang if source_lang == "de" else f"{source_lang}->{target_lang}"
                return cache.get(cache_key, {}).get(compute_text_hash(text), text)

            with patch.object(translate_all, "batch_translate_strings", side_effect=fake_batch), \
                 patch.object(translate_all, "translate_single_string", side_effect=fake_single):
                translate_markdown_file(
                    src,
                    "de",
                    langs,
                    {},
                    source_lang="en",
                    overwrite=True,
                )

            out = dst.read_text(encoding="utf-8")
            # Raw backtick spans must not be sent directly to the translator
            self.assertTrue(any("__INLINE_CODE_" in s for s in sent_to_translator))
            self.assertFalse(any("`pkscope`" in s for s in sent_to_translator))
            # Restored output must preserve exact backtick code spans
            self.assertIn("`pkscope`", out)
            self.assertIn("`--json`", out)
            self.assertIn("`shell`", out)
            self.assertIn("`pokedex.sqlite`", out)
            self.assertIn("`dart build cli`", out)
            self.assertIn("dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out", out)
            self.assertNotIn("„Shell“", out)
            self.assertNotIn("„pkscope“", out)

if __name__ == '__main__':
    unittest.main()
