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
    "Unterlevelung – PokéWiki.html",
}


class TestPipelineHygiene(unittest.TestCase):
    def test_update_data_removes_unused_downloads_and_keeps_active_eleven(self) -> None:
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
        self.assertEqual(len(update_data.DOWNLOADS), 11)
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

    def test_update_data_bulbapedia_entries_have_mediawiki_api_and_are_optional(
        self,
    ) -> None:
        bulba_items = [
            item
            for item in update_data.DOWNLOADS
            if "bulbapedia.bulbagarden.net" in item["url"]
        ]
        other_items = [
            item
            for item in update_data.DOWNLOADS
            if "bulbapedia.bulbagarden.net" not in item["url"]
        ]
        self.assertEqual(len(bulba_items), 3)
        for item in bulba_items:
            api_url = item.get("mediawiki_api_url", "")
            self.assertTrue(
                api_url.startswith("https://bulbapedia.bulbagarden.net/w/api.php?"),
                f"Missing/invalid mediawiki_api_url for {item['filename']}: {api_url}",
            )
            self.assertTrue(
                item.get("optional"),
                f"Bulbapedia entry should be marked optional: {item['filename']}",
            )
        for item in other_items:
            self.assertFalse(
                item.get("optional", False),
                f"Non-Bulbapedia entry should remain required: {item['filename']}",
            )

    def test_download_mediawiki_api_extracts_html_text(self) -> None:
        fake_html = "<html><body>" + ("<p>In-game trade data</p>" * 120) + "</body></html>"
        payload = json.dumps(
            {"parse": {"title": "In-game trade", "text": fake_html}}
        ).encode("utf-8")

        class _FakeResponse:
            status = 200

            def read(self) -> bytes:
                return payload

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

        with tempfile.TemporaryDirectory() as tmp:
            out_file = Path(tmp) / "trade.html"
            with mock.patch("urllib.request.urlopen", return_value=_FakeResponse()):
                ok = update_data.download_mediawiki_html(
                    "https://bulbapedia.bulbagarden.net/w/api.php?action=parse&page=In-game_trade&prop=text&format=json&formatversion=2",
                    str(out_file),
                )
            self.assertTrue(ok)
            self.assertTrue(out_file.exists())
            self.assertEqual(out_file.read_text(encoding="utf-8"), fake_html)

    def test_scrape_gender_differences_works_with_pokewiki_only(self) -> None:
        import sqlite3

        conn = sqlite3.connect(":memory:")
        cur = conn.cursor()
        cur.execute("CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT)")
        cur.execute("INSERT INTO pokemon (id, name_de) VALUES (25, 'Pikachu')")

        pokewiki_html = (
            "<html><body><table>"
            "<tr><th>Pokémon</th><th>M</th><th>W</th><th>Unterschied</th><th>Hinweis</th></tr>"
            "<tr><td>Pikachu</td><td></td><td></td><td>Herzförmiger Schweif</td><td>Seit Gen 4</td></tr>"
            "</table></body></html>"
        )
        with tempfile.TemporaryDirectory() as tmp:
            pw_path = Path(tmp) / "pw_gender.html"
            pw_path.write_text(pokewiki_html, encoding="utf-8")
            missing_bulba = Path(tmp) / "does_not_exist.html"
            rows = build_database.scrape_gender_differences(
                str(pw_path), str(missing_bulba), cur
            )
        conn.close()

        self.assertEqual(len(rows), 1)
        pid, desc_de, desc_en = rows[0]
        self.assertEqual(pid, 25)
        self.assertIn("Herzförmiger Schweif", desc_de)
        self.assertEqual(desc_en, "")

    def test_load_gifts_fallback_returns_factual_entries_without_wiki_prose(
        self,
    ) -> None:
        entries = build_database.load_gifts_fallback()
        self.assertGreaterEqual(len(entries), 40)
        for entry in entries:
            self.assertEqual(entry.get("obtain_type"), "gift")
            self.assertGreater(int(entry.get("pokemon_id", 0)), 0)
            self.assertEqual(
                entry.get("notes"),
                "",
                "Fallback gift JSON must contain pure facts with empty notes (no wiki prose)",
            )

    def test_load_trades_fallback_returns_factual_entries_without_wiki_prose(
        self,
    ) -> None:
        entries = build_database.load_trades_fallback()
        self.assertGreaterEqual(len(entries), 200)
        for entry in entries:
            self.assertEqual(entry.get("obtain_type"), "trade")
            self.assertGreater(int(entry.get("pokemon_id", 0)), 0)
            self.assertEqual(
                entry.get("notes"),
                "",
                "Fallback trade JSON must contain pure facts with empty notes (no wiki prose)",
            )


    def test_scrape_bulbapedia_gifts_skips_stadium_and_reads_gen3_to_gen9(self) -> None:
        html = """
        <html><body>
          <h3><span class="mw-headline">Generation II</span></h3>
          <table class="roundy">
            <tr><td><a>Togepi</a></td><td>x</td><td>Violet City</td><td>5</td><td>Egg</td></tr>
          </table>
          <h4><span class="mw-headline">In Pokémon Stadium 2</span></h4>
          <table class="roundy">
            <tr><td><a>Gligar</a></td><td>x</td><td>Stadium 2</td><td>5</td><td>Prize</td></tr>
          </table>
          <h3><span class="mw-headline">Generation III</span></h3>
          <h4><span class="mw-headline">Ruby, Sapphire, and Emerald</span></h4>
          <table class="roundy">
            <tr><td><a>Castform</a></td><td>x</td><td>Weather Institute</td><td>25</td><td>Gift</td></tr>
          </table>
          <h3><span class="mw-headline">Generation V</span></h3>
          <h4><span class="mw-headline">Black\xa02 and White\xa02</span></h4>
          <table class="roundy">
            <tr><td><a>Eevee</a></td><td>x</td><td>Castelia City</td><td>10</td><td>Gift</td></tr>
          </table>
          <h3><span class="mw-headline">Generation IX</span></h3>
          <h4><span class="mw-headline">Pokémon Scarlet and Violet</span></h4>
          <table class="roundy">
            <tr><td><a>Charmander</a></td><td>x</td><td>Blueberry Academy</td><td>5</td><td>Gift</td></tr>
          </table>
          <h2><span class="mw-headline">In animation</span></h2>
          <table class="roundy">
            <tr><td><a>Pikachu</a></td><td>x</td><td>Anime</td><td>1</td><td>Should stop</td></tr>
          </table>
        </body></html>
        """
        name_map = {
            "Togepi": 175,
            "Gligar": 207,
            "Castform": 351,
            "Eevee": 133,
            "Charmander": 4,
            "Pikachu": 25,
        }
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "gifts.html"
            p.write_text(html, encoding="utf-8")
            with mock.patch.object(
                build_database,
                "get_id_by_name",
                side_effect=lambda name: name_map.get(name, -1),
            ):
                gifts = build_database.scrape_bulbapedia_gifts(str(p))

        games_by_pid = {g["pokemon_id"]: g["game_version"] for g in gifts}
        self.assertEqual(games_by_pid.get(175), "Gold/Silber/Kristall")
        self.assertNotIn(207, games_by_pid)
        self.assertEqual(games_by_pid.get(351), "Ruby, Sapphire, and Emerald")
        self.assertEqual(games_by_pid.get(133), "Black 2 and White 2")
        self.assertEqual(games_by_pid.get(4), "Pokémon Scarlet and Violet")
        self.assertNotIn(25, games_by_pid)


if __name__ == "__main__":
    unittest.main()
