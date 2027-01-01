#!/usr/bin/env python3
"""Parser for legally obtainable underleveled Pokémon from PokéWiki's `Unterlevelung` page.

Extracts obtainable entries from mainline games (Gen 1–9) and transferable spin-offs /
companion apps (Colosseum, XD, Pokémon Box, My Pokémon Ranch, Pokéwalker, Dream World),
while strictly excluding Pokémon GO, non-transferable spin-offs (Ranger, Mystery Dungeon,
Shuffle, Masters, Unite, etc.), and uncatchable Trainer/Gym Leader/Champion Pokémon.

Groups results canonically by `(pokemon_id, form, normalized_game_key, method)`.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any

from bs4 import BeautifulSoup

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_FALLBACK_PATH = BASE_DIR / "custom_underleveled_fallback.json"

MIN_UNDERLEVELED_ROWS = 30

# Sources that are never legally transferable to mainline games / Pokémon HOME
EXCLUDED_GAME_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(r"pok[eé]mon\s+go\b", re.IGNORECASE),
    re.compile(r"\bpgo\b", re.IGNORECASE),
    re.compile(r"(?<!let's\s)(?<!let’s\s)(?<!lets\s)\bgo\b", re.IGNORECASE),
    re.compile(r"\branger\b", re.IGNORECASE),
    re.compile(r"mystery\s+dungeon", re.IGNORECASE),
    re.compile(r"\bshuffle\b", re.IGNORECASE),
    re.compile(r"\bmasters(\s+ex)?\b", re.IGNORECASE),
    re.compile(r"\bunite\b", re.IGNORECASE),
    re.compile(r"\brumble\b", re.IGNORECASE),
    re.compile(r"\bquest\b", re.IGNORECASE),
    re.compile(r"\bcaf[eé]\b", re.IGNORECASE),
    re.compile(r"\bsleep\b", re.IGNORECASE),
    re.compile(r"\btcg\b", re.IGNORECASE),
    re.compile(r"\bsnap\b", re.IGNORECASE),
    re.compile(r"\bpuzzle\b", re.IGNORECASE),
    re.compile(r"\bpicross\b", re.IGNORECASE),
    re.compile(r"\bduel\b", re.IGNORECASE),
    re.compile(r"\bconquest\b", re.IGNORECASE),
    re.compile(r"\bpokk[eé]n\b", re.IGNORECASE),
    re.compile(r"\bmagikarp\s+jump\b", re.IGNORECASE),
)

# Heading keywords indicating non-obtainable sections (trainers, excluded spin-offs)
EXCLUDED_HEADING_KEYWORDS: tuple[str, ...] = (
    "trainer",
    "arenaleiter",
    "gym leader",
    "top vier",
    "top 4",
    "elite four",
    "champ",
    "rivale",
    "rival",
    "boss",
    "pokémon go",
    "pokemon go",
    "ranger",
    "mystery dungeon",
    "shuffle",
    "masters",
    "unite",
    "rumble",
    "quest",
    "café",
    "cafe",
    "sleep",
    "trivia",
    "weblinks",
    "einzelnachweise",
    "siege",
    "anime",
    "manga",
    "sammelkartenspiel",
    "tcg",
)

# Transferable spin-off markers (never excluded)
TRANSFERABLE_SPINOFF_KEYWORDS: tuple[str, ...] = (
    "colosseum",
    "gale of darkness",
    "dunkle sturm",
    "pokémon xd",
    "pokemon xd",
    "pokémon box",
    "pokemon box",
    "my pokémon ranch",
    "my pokemon ranch",
    "pokéwalker",
    "pokewalker",
    "traumwelt",
    "dream world",
)

_LEVEL_RANGE_RE = re.compile(r"(\d{1,3})\s*[-–—]\s*(\d{1,3})")
_SINGLE_INT_RE = re.compile(r"\b(\d{1,3})\b")
_PAREN_FORM_RE = re.compile(r"\(([^)]+)\)")
_CITATION_RE = re.compile(r"\[[^\]]*\]")

_FORM_ALIASES: dict[str, str] = {
    "alola": "alola",
    "alolan": "alola",
    "alola-form": "alola",
    "galar": "galar",
    "galarian": "galar",
    "galar-form": "galar",
    "hisui": "hisui",
    "hisuian": "hisui",
    "hisui-form": "hisui",
    "paldea": "paldea",
    "paldean": "paldea",
    "paldea-form": "paldea",
}


def is_excluded_source(game_version: str, notes: str = "", location: str = "") -> bool:
    """Returns True if the entry belongs to Pokémon GO or a non-transferable spin-off."""
    text = f"{game_version} {notes} {location}".strip()
    if not text:
        return False
    lower = game_version.lower()
    # Explicit transferable spin-offs are allowed unless game_version itself hits a banned marker
    for pattern in EXCLUDED_GAME_PATTERNS:
        if pattern.search(lower):
            return True
    combined_lower = f"{game_version} {location}".lower()
    if any(k in combined_lower for k in ("pokémon go", "pokemon go", "ranger", "mystery dungeon", "masters ex")):
        return True
    return False


def _is_excluded_heading(heading_text: str) -> bool:
    lower = heading_text.strip().lower()
    if not lower:
        return False
    return any(kw in lower for kw in EXCLUDED_HEADING_KEYWORDS)


def normalize_game_key(game_version: str) -> str:
    """Normalizes a German/English game string into a canonical edition grouping key."""
    g = (game_version or "").lower().replace("’", "'").strip()
    if not g:
        return "other"

    if "colosseum" in g:
        return "colosseum"
    if "xd" in g or "gale of darkness" in g or "dunkle sturm" in g:
        return "xd"
    if "pokémon box" in g or "pokemon box" in g or re.search(r"\bbox\b", g):
        return "pokemon_box"
    if "ranch" in g:
        return "my_pokemon_ranch"
    if "pokéwalker" in g or "pokewalker" in g:
        return "pokewalker"
    if "traumwelt" in g or "dream world" in g:
        return "dream_world"

    if "let's go" in g or "lets go" in g or "lgpe" in g:
        return "lgpe"
    if "feuerrot" in g or "blattgrün" in g or "blattgruen" in g or "firered" in g or "leafgreen" in g or "frbg" in g or "frlg" in g:
        return "frlg"
    if "gelb" in g or "yellow" in g:
        if "rot" in g or "blau" in g or "red" in g or "blue" in g or "rbg" in g:
            return "rby"
        return "yellow"
    if "rot" in g or "blau" in g or "red" in g or "blue" in g or "grün" in g or "rbg" in g or "rby" in g:
        return "rby"

    if "heartgold" in g or "soulsilver" in g or "hgss" in g:
        return "hgss"
    if "kristall" in g or "crystal" in g:
        if "gold" in g or "silber" in g or "silver" in g or "gsk" in g:
            return "gsc"
        return "crystal"
    if "gold" in g or "silber" in g or "silver" in g or "gsk" in g or "gsc" in g:
        return "gsc"

    if "omega" in g or "alpha saphir" in g or "alpha sapphire" in g or "oras" in g:
        return "oras"
    if "smaragd" in g or "emerald" in g:
        if "rubin" in g or "saphir" in g or "ruby" in g or "sapphire" in g or "rss" in g:
            return "rse"
        return "emerald"
    if "rubin" in g or "saphir" in g or "ruby" in g or "sapphire" in g or "rss" in g or "rse" in g:
        return "rse"

    if "strahlender diamant" in g or "leuchtende perle" in g or "brilliant diamond" in g or "shining pearl" in g or "sdlp" in g or "bdsp" in g:
        return "bdsp"
    if "platin" in g or "platinum" in g:
        if "diamant" in g or "perl" in g or "diamond" in g or "pearl" in g or "dppt" in g:
            return "dppt"
        return "platinum"
    if "diamant" in g or "perl" in g or "diamond" in g or "pearl" in g or "dppt" in g:
        return "dppt"

    if "schwarz 2" in g or "weiß 2" in g or "weiss 2" in g or "black 2" in g or "white 2" in g or "s2w2" in g or "b2w2" in g:
        return "b2w2"
    if "schwarz" in g or "weiß" in g or "weiss" in g or "black" in g or "white" in g or re.search(r"\b(sw|bw)\b", g):
        return "bw"

    if "z-a" in g or "plza" in g:
        return "plza"
    if re.search(r"\bx\s*(?:/|and|und)\s*y\b", g) or re.search(r"\bxy\b", g) or "pokémon x" in g or "pokémon y" in g:
        return "xy"

    if "ultrasonne" in g or "ultramond" in g or "ultra sun" in g or "ultra moon" in g or "usum" in g:
        return "usum"
    if "sonne" in g or "mond" in g or "sun" in g or "moon" in g or "somo" in g:
        return "sm"

    if "legenden: arceus" in g or "legends: arceus" in g or "pla" in g:
        return "la"
    if "schwert" in g or "schild" in g or "sword" in g or "shield" in g or "swsh" in g:
        return "swsh"

    if "karmesin" in g or "purpur" in g or "scarlet" in g or "violet" in g or "kapu" in g:
        return "sv"

    return re.sub(r"[^a-z0-9]+", "_", g).strip("_") or "other"


def detect_method(text: str, heading_context: str = "", explicit_method: str = "") -> str:
    """Normalizes the acquisition method into one of wild/sos/raid/trade/gift/event/spinoff."""
    if explicit_method:
        m = explicit_method.strip().lower()
        if m in ("wild", "sos", "raid", "trade", "gift", "event", "spinoff"):
            return m

    combined = f"{heading_context} {text}".lower()
    if any(k in combined for k in ("sos", "hilferuf", "quereinsteiger")):
        return "sos"
    if any(k in combined for k in ("raid", "dyna", "tera-raid", "max raid")):
        return "raid"
    if any(k in combined for k in ("event", "verteilung", "distribution", "global link", "geheimgeschenk", "mystery gift", "seriencode")):
        return "event"
    if any(k in combined for k in ("tausch", "trade", "in-game-tausch")):
        return "trade"
    if any(k in combined for k in ("geschenk", "gift", "erhalten", "starter")):
        return "gift"
    if any(k in combined for k in TRANSFERABLE_SPINOFF_KEYWORDS) or any(k in combined for k in ("crypto", "shadow", "spin-off", "spinoff")):
        return "spinoff"
    return "wild"


def _parse_level_span(raw: str) -> tuple[int, int]:
    cleaned = _CITATION_RE.sub("", raw or "").strip()
    range_match = _LEVEL_RANGE_RE.search(cleaned)
    if range_match:
        a = int(range_match.group(1))
        b = int(range_match.group(2))
        lo, hi = (a, b) if a <= b else (b, a)
        return lo, (hi if hi > lo else 0)
    single_match = _SINGLE_INT_RE.search(cleaned)
    if single_match:
        return int(single_match.group(1)), 0
    return 0, 0


def _clean_text(text: str) -> str:
    return re.sub(r"\s+", " ", _CITATION_RE.sub("", text or "")).strip()


def _resolve_pokemon_and_form(raw_name: str, name_lookup: dict[str, int]) -> tuple[int, str]:
    cleaned = _clean_text(raw_name)
    if not cleaned:
        return -1, "normal"

    form = "normal"
    paren_match = _PAREN_FORM_RE.search(cleaned)
    if paren_match:
        form_text = paren_match.group(1).strip().lower()
        for alias, canonical in _FORM_ALIASES.items():
            if alias in form_text:
                form = canonical
                break
        cleaned_no_paren = _PAREN_FORM_RE.sub("", cleaned).strip()
    else:
        cleaned_no_paren = cleaned

    lower_full = cleaned.lower()
    lower_base = cleaned_no_paren.lower()

    for prefix, canonical in (
        ("alola-", "alola"),
        ("alolan ", "alola"),
        ("galar-", "galar"),
        ("galarian ", "galar"),
        ("hisui-", "hisui"),
        ("hisuian ", "hisui"),
        ("paldea-", "paldea"),
        ("paldean ", "paldea"),
    ):
        if lower_base.startswith(prefix):
            form = canonical
            stripped = lower_base[len(prefix):].strip()
            pid = name_lookup.get(lower_base) or name_lookup.get(stripped)
            if pid:
                return pid, form

    pid = name_lookup.get(lower_base) or name_lookup.get(lower_full)
    if pid:
        return pid, form
    return -1, form


def _detect_columns(headers: list[str]) -> dict[str, int]:
    cols: dict[str, int] = {}
    for idx, h in enumerate(headers):
        hl = h.lower()
        if "pokémon" in hl or "pokemon" in hl or hl in ("name", "spezies"):
            cols.setdefault("pokemon", idx)
        elif any(k in hl for k in ("regulär", "regular", "entwicklungslevel", "entwicklung", "evo", "min. level", "mindestlevel")):
            cols.setdefault("evo_level", idx)
        elif "level" in hl or "lv" in hl:
            cols.setdefault("level", idx)
        elif any(k in hl for k in ("edition", "spiel", "game", "version")):
            cols.setdefault("game", idx)
        elif any(k in hl for k in ("ort", "fundort", "location", "methode", "method", "quelle", "bemerkung", "anmerkung", "hinweis")):
            cols.setdefault("location", idx)
    return cols


def group_underleveled_entries(entries: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Groups entries by `(pokemon_id, form, normalized_game_key, method)`.

    Merges multiple locations into a single deduplicated comma-separated string and
    computes the overall `min(level)` and `max(level_max)`.
    """
    grouped: dict[tuple[int, str, str, str], dict[str, Any]] = {}
    location_lists: dict[tuple[int, str, str, str], list[str]] = {}
    notes_lists: dict[tuple[int, str, str, str], list[str]] = {}

    for entry in entries:
        pid = int(entry.get("pokemon_id", -1))
        if pid <= 0:
            continue
        game_version = _clean_text(str(entry.get("game_version", "")))
        location = _clean_text(str(entry.get("location", "")))
        notes = _clean_text(str(entry.get("notes", "")))
        if is_excluded_source(game_version, notes, location):
            continue

        lvl = int(entry.get("level", 0) or 0)
        lvl_max = int(entry.get("level_max", 0) or 0)
        if lvl <= 0:
            continue
        evo_lvl = int(entry.get("regular_evo_level", 0) or 0)
        if evo_lvl > 0 and lvl >= evo_lvl:
            continue

        form = str(entry.get("form") or "normal").strip().lower() or "normal"
        method = str(entry.get("method") or "wild").strip().lower() or "wild"
        category = str(entry.get("category") or method).strip().lower() or method
        game_key = normalize_game_key(game_version)
        key = (pid, form, game_key, method)

        effective_max = lvl_max if lvl_max > lvl else lvl

        if key not in grouped:
            grouped[key] = {
                "pokemon_id": pid,
                "given_pokemon_id": -1,
                "obtain_type": "underleveled",
                "game_version": game_version,
                "location": "",
                "npc_name": "",
                "nickname": "",
                "ot_name": "",
                "level": lvl,
                "level_max": lvl_max if lvl_max > lvl else 0,
                "regular_evo_level": evo_lvl,
                "method": method,
                "category": category,
                "nature": "",
                "ability": "",
                "item": "",
                "is_n_pokemon": 0,
                "notes": "",
                "form": form,
                "_max_seen": effective_max,
            }
            location_lists[key] = []
            notes_lists[key] = []
        else:
            existing = grouped[key]
            if lvl < existing["level"]:
                existing["level"] = lvl
            if effective_max > existing["_max_seen"]:
                existing["_max_seen"] = effective_max
            if existing["_max_seen"] > existing["level"]:
                existing["level_max"] = existing["_max_seen"]
            if existing["regular_evo_level"] <= 0 and evo_lvl > 0:
                existing["regular_evo_level"] = evo_lvl

        if location and location not in location_lists[key]:
            location_lists[key].append(location)
        if notes and notes not in notes_lists[key]:
            notes_lists[key].append(notes)

    result: list[dict[str, Any]] = []
    for key in sorted(grouped.keys()):
        item = grouped[key]
        item.pop("_max_seen", None)
        item["location"] = ", ".join(location_lists[key])
        item["notes"] = " | ".join(notes_lists[key])
        result.append(item)
    return result


def load_underleveled_fallback(fallback_path: Path | None = DEFAULT_FALLBACK_PATH) -> list[dict[str, Any]]:
    """Loads curated offline fallback entries from JSON."""
    if fallback_path is None or not Path(fallback_path).exists():
        return []
    raw = json.loads(Path(fallback_path).read_text(encoding="utf-8"))
    if not isinstance(raw, list):
        return []
    return group_underleveled_entries(raw)


def parse_pokewiki_underleveled(
    html_path: str | Path,
    name_lookup: dict[str, int] | None = None,
    fallback_path: Path | None = DEFAULT_FALLBACK_PATH,
) -> list[dict[str, Any]]:
    """Parses `Unterlevelung – PokéWiki.html` into grouped `special_obtainable` dicts."""
    path = Path(html_path)
    lookup = {k.strip().lower(): int(v) for k, v in (name_lookup or {}).items()}

    if not path.exists():
        return load_underleveled_fallback(fallback_path)

    html = path.read_text(encoding="utf-8", errors="ignore")
    if not html.strip():
        return load_underleveled_fallback(fallback_path)

    soup = BeautifulSoup(html, "html.parser")
    raw_entries: list[dict[str, Any]] = []

    current_headings: dict[str, str] = {"h2": "", "h3": "", "h4": ""}

    for el in soup.find_all(["h2", "h3", "h4", "table"]):
        if el.name in ("h2", "h3", "h4"):
            headline = el.find(class_="mw-headline")
            text = _clean_text(headline.get_text(" ") if headline else el.get_text(" "))
            current_headings[el.name] = text
            if el.name == "h2":
                current_headings["h3"] = ""
                current_headings["h4"] = ""
            elif el.name == "h3":
                current_headings["h4"] = ""
            continue

        heading_context = " ".join(v for v in current_headings.values() if v)
        if _is_excluded_heading(heading_context):
            continue

        rows = el.find_all("tr")
        if len(rows) < 2:
            continue

        header_cells = rows[0].find_all(["th", "td"])
        headers = [_clean_text(c.get_text(" ")) for c in header_cells]
        col_map = _detect_columns(headers)
        if "pokemon" not in col_map or "level" not in col_map:
            continue

        for tr in rows[1:]:
            cells = tr.find_all(["td", "th"])
            if len(cells) <= max(col_map.values()):
                continue

            poke_raw = _clean_text(cells[col_map["pokemon"]].get_text(" "))
            pid, form = _resolve_pokemon_and_form(poke_raw, lookup)
            if pid <= 0:
                continue

            lvl, lvl_max = _parse_level_span(cells[col_map["level"]].get_text(" "))
            if lvl <= 0:
                continue

            evo_lvl = 0
            if "evo_level" in col_map:
                evo_lvl, _ = _parse_level_span(cells[col_map["evo_level"]].get_text(" "))

            game_raw = _clean_text(cells[col_map["game"]].get_text(" ")) if "game" in col_map else ""
            loc_raw = _clean_text(cells[col_map["location"]].get_text(" ")) if "location" in col_map else ""

            if not game_raw or is_excluded_source(game_raw, "", loc_raw):
                continue

            method = detect_method(loc_raw, heading_context=heading_context)
            raw_entries.append({
                "pokemon_id": pid,
                "form": form,
                "game_version": game_raw,
                "level": lvl,
                "level_max": lvl_max,
                "regular_evo_level": evo_lvl,
                "method": method,
                "category": method,
                "location": loc_raw,
                "notes": "",
            })

    grouped = group_underleveled_entries(raw_entries)
    if not grouped and fallback_path is not None:
        return load_underleveled_fallback(fallback_path)
    return grouped


def build_name_lookup_from_cursor(cursor: Any) -> dict[str, int]:
    """Builds a lowercase DE/EN Pokémon name -> id lookup map from SQLite cursor."""
    lookup: dict[str, int] = {}
    for row in cursor.execute("SELECT id, name_de, name_en FROM pokemon").fetchall():
        pid = int(row[0])
        for name in (row[1], row[2]):
            if name:
                lookup[str(name).strip().lower()] = pid
    return lookup
