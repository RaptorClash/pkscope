"""Unit tests for data pipeline hygiene, web-cache resolution, and GPL-first ribbon merging."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

PIPELINE_DIR = Path(__file__).resolve().parent
REPO_ROOT = PIPELINE_DIR.parent.parent

sys.path.insert(0, str(REPO_ROOT))
sys.path.insert(0, str(PIPELINE_DIR))

import build_database  # noqa: E402
import database_constants  # noqa: E402
import update_data  # noqa: E402


EXPECTED_ACTIVE_DOWNLOADS = {
    "Legal_Matching_Pokeballs.xlsx",
    "In-game trade - Bulbapedia.html",
    "Gift Pokémon - Bulbapedia.html",
    "Tausch – PokéWiki.html",
    "Ns Pokémon – PokéWiki.html",
    "Geschlechtsunterschiede – PokéWiki.html",
    "List of Pokémon with gender differences - Bulbapedia, the community-driven Pokémon encyclopedia.html",
    "Schillernde Pokémon – PokéWiki.html",
    "Liste aller Bänder – PokéWiki.html",
    "Zeichen – PokéWiki.html",
}


class TestPipelineHygiene(unittest.TestCase):
    def test_update_data_removes_unused_downloads_and_keeps_active_ten(self) -> None:
        urls = [item["url"] for item in update_data.DOWNLOADS]
        filenames = {item["filename"] for item in update_data.DOWNLOADS}

        self.assertFalse(
            any("bisafans.de" in url.lower() for url in urls),
            "Unused Bisafans HTML downloads should be removed from update_data.DOWNLOADS",
        )
        self.assertFalse(
            any("List_of_Ribbons_in_the_games" in url for url in urls),
            "Unused Bulbapedia Ribbons HTML download should be removed from update_data.DOWNLOADS",
        )
        self.assertEqual(len(update_data.DOWNLOADS), 10)
        self.assertEqual(filenames, EXPECTED_ACTIVE_DOWNLOADS)

    def test_update_data_uses_web_cache_dir_and_honest_user_agent(self) -> None:
        self.assertEqual(
            update_data.WEB_CACHE_DIR,
            PIPELINE_DIR / "cache" / "web",
        )
        self.assertTrue(
            update_data.PIPELINE_USER_AGENT.startswith("PKScope-DataPipeline/"),
            f"Unexpected user agent: {update_data.PIPELINE_USER_AGENT}",
        )
        self.assertNotIn("Mozilla/5.0", update_data.PIPELINE_USER_AGENT)
        self.assertIn("github.com/RaptorClash/pkscope", update_data.PIPELINE_USER_AGENT)

    def test_database_constants_web_cache_resolution_and_cleanup(self) -> None:
        self.assertEqual(database_constants.WEB_CACHE_DIR, PIPELINE_DIR / "cache" / "web")
        self.assertTrue(
            database_constants.PIPELINE_USER_AGENT.startswith("PKScope-DataPipeline/")
        )
        self.assertFalse(hasattr(database_constants, "LOCAL_BULBA_PATH"))
        self.assertFalse(hasattr(database_constants, "BULBAPEDIA_URL"))

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            fake_base = tmp_path / "pipeline"
            fake_cache = fake_base / "cache" / "web"
            fake_base.mkdir(parents=True)
            fake_cache.mkdir(parents=True)

            with (
                mock.patch.object(database_constants, "BASE_DIR", fake_base),
                mock.patch.object(database_constants, "WEB_CACHE_DIR", fake_cache),
            ):
                # Neither exists -> returns cache/web path
                self.assertEqual(
                    database_constants.resolve_cached_web_file("sample.html"),
                    fake_cache / "sample.html",
                )

                # Legacy only -> falls back to BASE_DIR
                legacy_file = fake_base / "sample.html"
                legacy_file.write_text("legacy", encoding="utf-8")
                self.assertEqual(
                    database_constants.resolve_cached_web_file("sample.html"),
                    legacy_file,
                )

                # Both exist -> prefers cache/web
                cached_file = fake_cache / "sample.html"
                cached_file.write_text("cached", encoding="utf-8")
                self.assertEqual(
                    database_constants.resolve_cached_web_file("sample.html"),
                    cached_file,
                )

    def test_build_database_source_uses_pipeline_user_agent_not_mozilla(self) -> None:
        source = (PIPELINE_DIR / "build_database.py").read_text(encoding="utf-8")
        self.assertNotIn("'Mozilla/5.0'", source)
        self.assertNotIn('"Mozilla/5.0"', source)
        self.assertIn("PIPELINE_USER_AGENT", source)

    def test_parse_ribbons_json_extracts_title_de(self) -> None:
        payload = {
            "champion-ribbon": {
                "gen": 3,
                "isMark": False,
                "available": ["rse"],
                "names": {"en": "Champion Ribbon", "de": "Band des Champs"},
                "descs": {"en": "Beat the League.", "de": "Besiege die Liga."},
                "titles": {"en": "the Champion", "de": "Champ"},
            },
            "no-title-ribbon": {
                "gen": 4,
                "isMark": False,
                "available": ["dp"],
                "names": {"en": "No Title Ribbon"},
                "descs": {"en": "Desc EN."},
            },
        }
        with tempfile.TemporaryDirectory() as tmp:
            json_path = Path(tmp) / "ribbons.json"
            json_path.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
            parsed = build_database.parse_ribbons_json(json_path)

        self.assertEqual(parsed["champion-ribbon"]["title_de"], "Champ")
        self.assertEqual(parsed["no-title-ribbon"]["title_de"], "")

    def test_merge_ribbon_metadata_prioritizes_ribbons_guide_and_falls_back_to_pokewiki(
        self,
    ) -> None:
        rg_info = {
            "name_en": "Champion Ribbon",
            "name_de": "Band des Champs (RG)",
            "desc_en": "Beat the League.",
            "desc_de": "RG Beschreibung",
            "title_de": "RG Titel",
            "names_json": json.dumps({"en": "Champion Ribbon", "de": "Band des Champs (RG)"}),
            "descs_json": json.dumps({"en": "Beat the League.", "de": "RG Beschreibung"}),
        }
        pw_info = {
            "name_de": "Band des Champs (PW)",
            "desc_de": "PW Beschreibung",
            "title_de": "PW Titel",
            "location_de": "Hoenn-Liga",
        }
        merged = build_database.merge_ribbon_metadata(rg_info, pw_info)
        self.assertEqual(merged["name_de"], "Band des Champs (RG)")
        self.assertEqual(merged["desc_de"], "RG Beschreibung")
        self.assertEqual(merged["title_de"], "RG Titel")
        self.assertEqual(merged["location_de"], "Hoenn-Liga")
        self.assertEqual(json.loads(merged["names_json"])["de"], "Band des Champs (RG)")
        self.assertEqual(json.loads(merged["descs_json"])["de"], "RG Beschreibung")

        # Fallback to PokéWiki when Ribbons.Guide lacks DE fields
        rg_partial = {
            "name_en": "Effort Ribbon",
            "name_de": "",
            "desc_en": "Max EVs.",
            "desc_de": "",
            "title_de": "",
            "names_json": json.dumps({"en": "Effort Ribbon"}),
            "descs_json": json.dumps({"en": "Max EVs."}),
        }
        pw_fallback = {
            "name_de": "Fleiß-Band",
            "desc_de": "PW Fallback-Beschreibung",
            "title_de": "PW Fallback-Titel",
            "location_de": "Graphitport City",
        }
        merged_fallback = build_database.merge_ribbon_metadata(rg_partial, pw_fallback)
        self.assertEqual(merged_fallback["name_de"], "Fleiß-Band")
        self.assertEqual(merged_fallback["desc_de"], "PW Fallback-Beschreibung")
        self.assertEqual(merged_fallback["title_de"], "PW Fallback-Titel")
        self.assertEqual(merged_fallback["location_de"], "Graphitport City")


if __name__ == "__main__":
    unittest.main()
