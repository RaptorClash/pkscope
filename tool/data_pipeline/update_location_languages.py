#!/usr/bin/env python3
"""Updates pokedex.sqlite with multi-language location names from offline PokeAPI dumps.

Automated & idempotent:
- Reads franchise languages dynamically from lib/i18n/languages.json and adds es-419.
- Extracts unique canonical encounter locations from the `encounters` table.
- Creates/updates `location_names(canonical_key, lang_code, display_name)` + index.
- Uses three layers in priority order:
  1. Offline PokeAPI dumps (`tool/data_pipeline/api-data/data/api/v2/location/*/index.json`)
  2. Algorithmic numbered route templates across all 10 franchise languages
  3. German translations parsed from `lib/utils/location_translator.dart`
"""

from __future__ import annotations

import json
import re
import sqlite3
import unicodedata
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
API_LOCATION_DIR = REPO_ROOT / "tool" / "data_pipeline" / "api-data" / "data" / "api" / "v2" / "location"
ASSETS_DB_PATH = REPO_ROOT / "assets" / "db" / "pokedex.sqlite"
DEV_DB_PATH = REPO_ROOT / "database" / "pokedex.sqlite"
LANGUAGES_JSON_PATH = REPO_ROOT / "lib" / "i18n" / "languages.json"
LOCATION_TRANSLATOR_DART_PATH = REPO_ROOT / "lib" / "utils" / "location_translator.dart"

_REGIONAL_ROUTE_RE = re.compile(
    r"^(?:(Kanto|Johto|Hoenn|Sinnoh|Unova|Kalos|Alola|Galar|Hisui|Paldea)\s+)?"
    r"(Sea\s+Route|Route)\s+(\d+)$",
    re.IGNORECASE,
)
_FLOOR_SUFFIX_RE = re.compile(r"\s*\(.*\)")
_SUBAREA_STRIP_RES = [
    re.compile(r"\s+(?:max\s+den|raid\s+den)\s+[a-z0-9]+$", re.IGNORECASE),
    re.compile(r"\s+hidden\s+grotto.*$", re.IGNORECASE),
    re.compile(r"\s+b?\d+f$", re.IGNORECASE),
    re.compile(r"\s+(?:north|south|east|west|upper|lower|inner|outer|entrance|interior|exterior|east\s+wing|west\s+wing|basement)$", re.IGNORECASE),
    re.compile(r"\s+(?:area|zone|floor|room|chamber)\s+[a-z0-9]+$", re.IGNORECASE),
    re.compile(r"\s+[a-z]$", re.IGNORECASE),
]
_DART_ENTRY_RE = re.compile(r"^\s*'([^'\\]+)'\s*:\s*'([^'\\]+)'\s*,", re.MULTILINE)


def _lookup_with_subarea_fallback(
    norm_key: str, mapping: dict[str, dict[str, str]]
) -> dict[str, str]:
    """Looks up [norm_key] directly, then strips floor/den/sub-area suffixes iteratively."""
    if norm_key in mapping:
        return mapping[norm_key]
    candidate = norm_key
    for _ in range(3):
        next_candidate = candidate
        for rx in _SUBAREA_STRIP_RES:
            stripped = rx.sub("", next_candidate).strip()
            if stripped and stripped != next_candidate:
                next_candidate = stripped
                if next_candidate in mapping:
                    return mapping[next_candidate]
        if next_candidate == candidate:
            break
        candidate = next_candidate
    return {}


def load_franchise_languages() -> list[str]:
    """Loads franchise language codes from languages.json and ensures es-419 is included."""
    codes: list[str] = []
    if LANGUAGES_JSON_PATH.exists():
        data = json.loads(LANGUAGES_JSON_PATH.read_text(encoding="utf-8"))
        for item in data:
            if item.get("isPokemonFranchise", False):
                code = str(item["code"])
                if code not in codes:
                    codes.append(code)
    else:
        codes = ["de", "en", "fr", "es", "it", "ja", "ko", "zh-Hans", "zh-Hant"]

    if "es-419" not in codes:
        if "es" in codes:
            codes.insert(codes.index("es") + 1, "es-419")
        else:
            codes.append("es-419")
    return codes


def _normalize_key(value: str) -> str:
    """Normalizes a location name/slug for reliable matching across PokeAPI & DB."""
    text = unicodedata.normalize("NFKD", value)
    text = "".join(ch for ch in text if not unicodedata.combining(ch))
    text = text.lower().replace("_", " ").replace("-", " ").replace(".", "")
    text = re.sub(r"['’]", "", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def generate_algorithmic_route_names(canonical_key: str) -> dict[str, str] | None:
    """Generates localized display names across all 10 franchise languages for numbered routes."""
    match = _REGIONAL_ROUTE_RE.match(canonical_key.strip())
    if not match:
        return None
    region = match.group(1)
    route_kind = match.group(2).lower()
    number = int(match.group(3))
    is_sea = "sea" in route_kind

    en_name = f"{region} " if region else ""
    en_name += f"{'Sea Route' if is_sea else 'Route'} {number}"

    return {
        "en": en_name,
        "de": f"Route {number}",
        "fr": f"{'Chenal' if is_sea else 'Route'} {number}",
        "es": f"Ruta {number}",
        "es-419": f"Ruta {number}",
        "it": f"Percorso {number}",
        "ja": f"{number}ばんどうろ",
        "ko": f"{number}번도로",
        "zh-Hans": f"{number}号道路",
        "zh-Hant": f"{number}號道路",
    }


def _load_dart_de_translations() -> dict[str, str]:
    """Extracts baseLocationTranslationsDe entries from lib/utils/location_translator.dart."""
    if not LOCATION_TRANSLATOR_DART_PATH.exists():
        return {}
    content = LOCATION_TRANSLATOR_DART_PATH.read_text(encoding="utf-8")
    marker = "baseLocationTranslationsDe = {"
    start = content.find(marker)
    if start == -1:
        return {}
    block = content[start:]
    result: dict[str, str] = {}
    for eng, ger in _DART_ENTRY_RE.findall(block):
        if eng and ger:
            result[_normalize_key(eng)] = ger
    return result


def _load_pokeapi_location_map(
    api_location_dir: Path, franchise_languages: list[str]
) -> dict[str, dict[str, str]]:
    """Loads PokeAPI location index files keyed by normalized EN name and slug."""
    if not api_location_dir.exists():
        return {}

    canonical_lang_lookup = {code.lower().replace("_", "-"): code for code in franchise_languages}
    location_map: dict[str, dict[str, str]] = {}

    for entry_dir in api_location_dir.iterdir():
        if not entry_dir.is_dir():
            continue
        index_file = entry_dir / "index.json"
        if not index_file.exists():
            continue
        try:
            payload = json.loads(index_file.read_text(encoding="utf-8"))
        except Exception:
            continue

        raw_names: dict[str, str] = {}
        for name_obj in payload.get("names", []):
            raw_lang = str(name_obj.get("language", {}).get("name", "")).lower().replace("_", "-")
            val = str(name_obj.get("name", "")).strip()
            if raw_lang and val:
                raw_names[raw_lang] = val

        resolved: dict[str, str] = {}
        for norm_lang, target_code in canonical_lang_lookup.items():
            val = raw_names.get(norm_lang)
            if not val and norm_lang == "ja":
                val = raw_names.get("ja-hrkt")
            if val:
                resolved[target_code] = val

        if not resolved:
            continue

        slug = str(payload.get("name", "")).strip()
        en_name = resolved.get("en", "")
        keys = set()
        if en_name:
            keys.add(_normalize_key(en_name))
        if slug:
            keys.add(_normalize_key(slug))
            # Strip trailing "-area" if present
            if slug.endswith("-area"):
                keys.add(_normalize_key(slug[:-5]))

        for key in keys:
            if not key:
                continue
            existing = location_map.setdefault(key, {})
            for lang_code, display_name in resolved.items():
                existing.setdefault(lang_code, display_name)

    return location_map


def _extract_canonical_locations(conn: sqlite3.Connection) -> list[str]:
    """Extracts sorted unique canonical encounter location names from `encounters`."""
    cur = conn.cursor()
    cur.execute("SELECT location_data FROM encounters")
    locations: set[str] = set()
    for (loc_data_str,) in cur.fetchall():
        if not loc_data_str:
            continue
        for loc_entry in str(loc_data_str).split("|||||"):
            base_loc = _FLOOR_SUFFIX_RE.sub("", loc_entry.split("|||")[0]).strip()
            if base_loc:
                locations.add(base_loc)
    return sorted(locations)


def _ensure_schema(conn: sqlite3.Connection) -> None:
    cur = conn.cursor()
    cur.execute(
        """
        CREATE TABLE IF NOT EXISTS location_names (
            canonical_key TEXT NOT NULL,
            lang_code TEXT NOT NULL,
            display_name TEXT NOT NULL,
            PRIMARY KEY (canonical_key, lang_code)
        )
        """
    )
    cur.execute(
        "CREATE INDEX IF NOT EXISTS idx_location_names_lang ON location_names(lang_code)"
    )
    conn.commit()


def update_database(db_path: Path, api_location_dir: Path | None = None) -> int:
    """Populates/updates `location_names` inside [db_path]. Returns total rows written."""
    if not db_path.exists():
        print(f"Database {db_path} does not exist, skipping.")
        return 0

    loc_dir = api_location_dir if api_location_dir is not None else API_LOCATION_DIR
    franchise_languages = load_franchise_languages()
    pokeapi_map = _load_pokeapi_location_map(loc_dir, franchise_languages)
    dart_de_map = _load_dart_de_translations()

    conn = sqlite3.connect(str(db_path))
    try:
        _ensure_schema(conn)
        canonical_locations = _extract_canonical_locations(conn)
        if not canonical_locations:
            print(f"No encounter locations found in {db_path}.")
            return 0

        rows_to_upsert: list[tuple[str, str, str]] = []
        for canonical_key in canonical_locations:
            norm_key = _normalize_key(canonical_key)
            algo_names = generate_algorithmic_route_names(canonical_key) or {}
            api_names = _lookup_with_subarea_fallback(norm_key, pokeapi_map)

            # Also try matching regional route stripped of region prefix against PokeAPI
            merged: dict[str, str] = {}
            merged["en"] = canonical_key

            # Algorithmic names provide complete baseline for numbered routes across 10 languages
            for lang, val in algo_names.items():
                if val:
                    merged[lang] = val

            # PokeAPI official names override algorithmic templates where available
            for lang, val in api_names.items():
                if val:
                    # Only override 'en' on exact key matches; keep canonical subarea label for EN
                    if lang == "en" and norm_key not in pokeapi_map:
                        continue
                    merged[lang] = val

            # LocationTranslator German fallback for custom / DLC / unmapped locations
            if "de" not in merged:
                dart_de = dart_de_map.get(norm_key)
                if not dart_de:
                    candidate = norm_key
                    for rx in _SUBAREA_STRIP_RES:
                        stripped = rx.sub("", candidate).strip()
                        if stripped in dart_de_map:
                            dart_de = dart_de_map[stripped]
                            break
                if dart_de:
                    merged["de"] = dart_de

            # Always preserve exact canonical key for English unless PokeAPI gave a non-empty EN name
            merged.setdefault("en", canonical_key)

            for lang_code in franchise_languages:
                display_name = merged.get(lang_code)
                if display_name:
                    rows_to_upsert.append((canonical_key, lang_code, display_name))

        cur = conn.cursor()
        cur.executemany(
            """
            INSERT INTO location_names (canonical_key, lang_code, display_name)
            VALUES (?, ?, ?)
            ON CONFLICT(canonical_key, lang_code) DO UPDATE SET
                display_name = excluded.display_name
            """,
            rows_to_upsert,
        )
        conn.commit()
        print(
            f"Updated {len(canonical_locations)} locations "
            f"({len(rows_to_upsert)} localized rows) in {db_path}."
        )
        return len(rows_to_upsert)
    finally:
        conn.close()


def main() -> None:
    update_database(ASSETS_DB_PATH)
    if DEV_DB_PATH.exists():
        update_database(DEV_DB_PATH)


if __name__ == "__main__":
    main()
