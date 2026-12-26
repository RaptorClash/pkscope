#!/usr/bin/env python3
"""Builds PKScope's `event_distributions` table in `pokedex.sqlite` and emits `events_updates.json`."""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import re
import sqlite3
import subprocess
import sys
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
DEFAULT_DB_PATH = REPO_ROOT / "assets" / "db" / "pokedex.sqlite"
DEFAULT_CUSTOM_EVENTS_PATH = BASE_DIR / "custom_events.json"
DEFAULT_MGDB_CACHE_PATH = BASE_DIR / "cache" / "events_mgdb.json"
EXPORTER_PROJECT_PATH = BASE_DIR / "mgdb_exporter" / "mgdb_exporter.csproj"

EVENT_COLUMNS: tuple[str, ...] = (
    "event_id",
    "pokemon_id",
    "form",
    "generation",
    "game_versions",
    "category",
    "region_code",
    "distribution_type",
    "title_en",
    "title_de",
    "ot_name",
    "trainer_id",
    "secret_id",
    "level",
    "pokeball",
    "ribbons_json",
    "moves_json",
    "ability",
    "nature",
    "ivs_json",
    "evs_json",
    "held_item",
    "tera_type",
    "gender",
    "shiny_type",
    "language_lock",
    "start_date",
    "end_date",
    "lifecycle_status",
    "redeem_instructions_de",
    "redeem_instructions_en",
    "serial_code",
    "qr_code_payload",
    "events_gallery_path",
)

CREATE_EVENT_DISTRIBUTIONS_SQL = """
CREATE TABLE IF NOT EXISTS event_distributions (
    event_id TEXT PRIMARY KEY,
    pokemon_id INTEGER NOT NULL,
    form TEXT NOT NULL DEFAULT 'normal',
    generation INTEGER NOT NULL,
    game_versions TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL,
    region_code TEXT NOT NULL DEFAULT 'GLOBAL',
    distribution_type TEXT NOT NULL DEFAULT 'WIFI',
    title_en TEXT NOT NULL DEFAULT '',
    title_de TEXT NOT NULL DEFAULT '',
    ot_name TEXT NOT NULL DEFAULT '',
    trainer_id TEXT NOT NULL DEFAULT '',
    secret_id TEXT NOT NULL DEFAULT '',
    level INTEGER NOT NULL DEFAULT 0,
    pokeball TEXT NOT NULL DEFAULT 'cherish',
    ribbons_json TEXT NOT NULL DEFAULT '[]',
    moves_json TEXT NOT NULL DEFAULT '{}',
    ability TEXT NOT NULL DEFAULT '',
    nature TEXT NOT NULL DEFAULT '',
    ivs_json TEXT NOT NULL DEFAULT '{}',
    evs_json TEXT NOT NULL DEFAULT '{}',
    held_item TEXT NOT NULL DEFAULT '',
    tera_type TEXT NOT NULL DEFAULT '',
    gender TEXT NOT NULL DEFAULT '',
    shiny_type TEXT NOT NULL DEFAULT 'shiny_locked',
    language_lock TEXT NOT NULL DEFAULT 'ANY_GAME_LANG',
    start_date TEXT NOT NULL DEFAULT '',
    end_date TEXT NOT NULL DEFAULT '',
    lifecycle_status TEXT NOT NULL DEFAULT 'expired',
    redeem_instructions_de TEXT NOT NULL DEFAULT '',
    redeem_instructions_en TEXT NOT NULL DEFAULT '',
    serial_code TEXT NOT NULL DEFAULT '',
    qr_code_payload TEXT NOT NULL DEFAULT '',
    events_gallery_path TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_event_dist_pokemon_id ON event_distributions (pokemon_id);
CREATE INDEX IF NOT EXISTS idx_event_dist_generation ON event_distributions (generation);
CREATE INDEX IF NOT EXISTS idx_event_dist_region ON event_distributions (region_code);
CREATE INDEX IF NOT EXISTS idx_event_dist_category ON event_distributions (category);
CREATE INDEX IF NOT EXISTS idx_event_dist_lifecycle ON event_distributions (lifecycle_status);
"""

VALID_LIFECYCLE = {"upcoming", "active", "permanent", "expired"}


def _parse_iso_date(value: str) -> dt.date | None:
    raw = (value or "").strip()
    if not raw:
        return None
    try:
        return dt.date.fromisoformat(raw[:10])
    except ValueError:
        return None


def compute_lifecycle_status(
    start_date: str,
    end_date: str,
    explicit_status: str = "",
    ref_date: dt.date | None = None,
) -> str:
    """Computes canonical lifecycle status (`upcoming` | `active` | `permanent` | `expired`)."""
    today = ref_date or dt.date.today()
    exp = (explicit_status or "").strip().lower()
    if exp == "permanent":
        return "permanent"

    start = _parse_iso_date(start_date)
    end = _parse_iso_date(end_date)

    if start and start > today:
        return "upcoming"
    if end and end < today:
        return "expired"
    if start and end and start <= today <= end:
        return "active"
    if exp in VALID_LIFECYCLE:
        return exp
    if not end:
        return "permanent"
    return "expired"


def _is_pokemon_go_record(record: dict[str, Any]) -> bool:
    category = str(record.get("category", "")).upper()
    games = str(record.get("game_versions", "")).lower()
    gallery = str(record.get("events_gallery_path", "")).lower()
    title = str(record.get("title_en", "")).lower()
    return (
        "GO" in category and "POKEMON" in category
        or "pokemon_go" in games
        or "pokemon go" in games
        or "/go/" in gallery
        or "pokémon go" in title
        or "pokemon go" in title
    )


def _normalize_record(raw: dict[str, Any], ref_date: dt.date) -> dict[str, Any]:
    start_date = str(raw.get("start_date") or "").strip()
    end_date = str(raw.get("end_date") or "").strip()
    explicit_status = str(raw.get("lifecycle_status") or "").strip()
    lifecycle = compute_lifecycle_status(start_date, end_date, explicit_status, ref_date)

    def _json_str(val: Any, fallback: str) -> str:
        if val is None or val == "":
            return fallback
        if isinstance(val, str):
            return val
        return json.dumps(val, ensure_ascii=False, separators=(",", ":"))

    return {
        "event_id": str(raw.get("event_id") or "").strip(),
        "pokemon_id": int(raw.get("pokemon_id") or 0),
        "form": str(raw.get("form") or "normal").strip() or "normal",
        "generation": int(raw.get("generation") or 0),
        "game_versions": str(raw.get("game_versions") or "").strip(),
        "category": str(raw.get("category") or "MAIN_GEN9").strip(),
        "region_code": str(raw.get("region_code") or "GLOBAL").strip(),
        "distribution_type": str(raw.get("distribution_type") or "WIFI").strip(),
        "title_en": str(raw.get("title_en") or "").strip(),
        "title_de": str(raw.get("title_de") or raw.get("title_en") or "").strip(),
        "ot_name": str(raw.get("ot_name") or "").strip(),
        "trainer_id": str(raw.get("trainer_id") or "").strip(),
        "secret_id": str(raw.get("secret_id") or "").strip(),
        "level": int(raw.get("level") or 0),
        "pokeball": str(raw.get("pokeball") or "cherish").strip() or "cherish",
        "ribbons_json": _json_str(raw.get("ribbons_json"), "[]"),
        "moves_json": _json_str(raw.get("moves_json"), '{"moves":[],"relearn_moves":[]}'),
        "ability": str(raw.get("ability") or "").strip(),
        "nature": str(raw.get("nature") or "").strip(),
        "ivs_json": _json_str(raw.get("ivs_json"), "{}"),
        "evs_json": _json_str(raw.get("evs_json"), "{}"),
        "held_item": str(raw.get("held_item") or "").strip(),
        "tera_type": str(raw.get("tera_type") or "").strip(),
        "gender": str(raw.get("gender") or "").strip(),
        "shiny_type": str(raw.get("shiny_type") or "shiny_locked").strip(),
        "language_lock": str(raw.get("language_lock") or "ANY_GAME_LANG").strip(),
        "start_date": start_date,
        "end_date": end_date,
        "lifecycle_status": lifecycle,
        "redeem_instructions_de": str(raw.get("redeem_instructions_de") or "").strip(),
        "redeem_instructions_en": str(raw.get("redeem_instructions_en") or "").strip(),
        "serial_code": str(raw.get("serial_code") or "").strip(),
        "qr_code_payload": str(raw.get("qr_code_payload") or "").strip(),
        "events_gallery_path": str(raw.get("events_gallery_path") or "").strip(),
    }


_POOL_INDEX_RE = re.compile(r"\(\s*\d+\s+of\s+\d+\s*\)", re.IGNORECASE)
_HEX_TAG_PAREN_RE = re.compile(r"\(\s*[0-9A-Fa-f]{4,12}\s*\)")
_HEX_TAG_DASH_RE = re.compile(r"\s*-\s*[0-9A-Fa-f]{8,12}\s*$")
_LANG_SUFFIX_RE = re.compile(
    r"\s*(?:\((?:ENG|GER|FRE|ITA|SPA|JPN|KOR|CHS|CHT|EUR|USA|PAL|NA|EU|JP|KR|TW|HK|DE|EN|FR|IT|ES)\)|"
    r"_(?:ENG|GER|FRE|ITA|SPA|JPN|KOR|CHS|CHT))\s*",
    re.IGNORECASE,
)


def _clean_ot(ot: str) -> str:
    return (ot or "").replace("\uffff", "").replace("\x00", "").strip()


def _is_debug_record(record: dict[str, Any]) -> bool:
    ot = _clean_ot(str(record.get("ot_name") or "")).lower()
    title = str(record.get("title_en") or "").lower()
    return "デバッグ" in ot or "デバッグ" in title or "debug event" in title


def _derive_title_from_gallery_path(gallery_path: str) -> str:
    if not gallery_path:
        return ""
    stem = Path(gallery_path).stem
    stem = _LANG_SUFFIX_RE.sub(" ", stem)
    stem = _POOL_INDEX_RE.sub(" ", stem)
    stem = _HEX_TAG_PAREN_RE.sub(" ", stem)
    stem = _HEX_TAG_DASH_RE.sub("", stem)
    stem = re.sub(r"^\d+\s*[-_]\s*", "", stem)
    return re.sub(r"\s+", " ", stem).strip()

_CANONICAL_GAME_TOKENS: list[tuple[str, str]] = [
    ("rby", "R/B/Y"),
    ("red", "R/B/Y"),
    ("blue", "R/B/Y"),
    ("yellow", "R/B/Y"),
    ("gsc", "G/S/C"),
    ("gold", "G/S/C"),
    ("silver", "G/S/C"),
    ("crystal", "G/S/C"),
    ("rse", "R/S/E"),
    ("frlg", "FR/LG"),
    ("dppt", "D/P/Pt"),
    ("dpp", "D/P/Pt"),
    ("dp", "D/P"),
    ("pt", "Pt"),
    ("hgss", "HG/SS"),
    ("b2w2", "B2/W2"),
    ("bw2", "B2/W2"),
    ("bw", "B/W"),
    ("xy", "X/Y"),
    ("oras", "OR/AS"),
    ("usum", "US/UM"),
    ("sm", "S/M"),
    ("lgpe", "LGPE"),
    ("swsh", "Sw/Sh"),
    ("bdsp", "BD/SP"),
    ("la", "LA"),
    ("pla", "LA"),
    ("sv", "S/V"),
    ("za", "Z-A"),
    ("home", "HOME"),
]

_GAME_ORDER: list[str] = [
    "R/B/Y",
    "G/S/C",
    "R/S/E",
    "FR/LG",
    "D/P",
    "Pt",
    "D/P/Pt",
    "HG/SS",
    "B/W",
    "B2/W2",
    "X/Y",
    "OR/AS",
    "S/M",
    "US/UM",
    "LGPE",
    "Sw/Sh",
    "BD/SP",
    "LA",
    "S/V",
    "Z-A",
    "HOME",
]

_REGION_ORDER: list[str] = ["EU", "NA", "JP", "KR", "TW_HK", "IN_LIFE"]


def _normalize_title_key(title: str) -> str:
    cleaned = _LANG_SUFFIX_RE.sub(" ", title or "")
    cleaned = _POOL_INDEX_RE.sub(" ", cleaned)
    cleaned = _HEX_TAG_PAREN_RE.sub(" ", cleaned)
    cleaned = _HEX_TAG_DASH_RE.sub("", cleaned)
    cleaned = re.sub(r"\s+", " ", cleaned).strip().lower()
    cleaned = re.sub(r"[^a-z0-9äöüßぁ-ゔァ-ヴー一-龥가-힣]+", " ", cleaned).strip()
    return cleaned


def _clean_display_title(title: str, gallery_path: str = "", ot_name: str = "") -> str:
    raw = (title or "").strip()
    if raw.lower() in {"", "mystery gift", "geheimgeschenk"}:
        from_path = _derive_title_from_gallery_path(gallery_path)
        if from_path:
            raw = from_path
        elif ot_name:
            raw = f"{ot_name} Event"
    cleaned = _LANG_SUFFIX_RE.sub(" ", raw)
    cleaned = _POOL_INDEX_RE.sub(" ", cleaned)
    cleaned = _HEX_TAG_PAREN_RE.sub(" ", cleaned)
    cleaned = _HEX_TAG_DASH_RE.sub("", cleaned)
    return re.sub(r"\s+", " ", cleaned).strip() or raw


def _parse_game_tokens(raw_games: str) -> list[str]:
    if not raw_games or not raw_games.strip():
        return []
    text = raw_games.strip()
    # Split on comma, semicolon, or slash (while preserving compound labels like X/Y, OR/AS)
    norm_lower = text.lower()
    tokens: list[str] = []

    def _add(label: str) -> None:
        if label not in tokens:
            tokens.append(label)

    # First check direct compound labels so "X/Y" or "OR/AS" stays clean
    compound_map = {
        "x/y": "X/Y",
        "xy": "X/Y",
        "or/as": "OR/AS",
        "oras": "OR/AS",
        "s/m": "S/M",
        "sm": "S/M",
        "us/um": "US/UM",
        "usum": "US/UM",
        "sw/sh": "Sw/Sh",
        "swsh": "Sw/Sh",
        "bd/sp": "BD/SP",
        "bdsp": "BD/SP",
        "s/v": "S/V",
        "sv": "S/V",
        "hg/ss": "HG/SS",
        "hgss": "HG/SS",
        "b/w": "B/W",
        "bw": "B/W",
        "b2/w2": "B2/W2",
        "b2w2": "B2/W2",
        "d/p/pt": "D/P/Pt",
        "d/p": "D/P",
        "dp": "D/P",
        "pt": "Pt",
        "fr/lg": "FR/LG",
        "frlg": "FR/LG",
        "r/s/e": "R/S/E",
        "rse": "R/S/E",
        "g/s/c": "G/S/C",
        "gsc": "G/S/C",
        "r/b/y": "R/B/Y",
        "rby": "R/B/Y",
        "lgpe": "LGPE",
        "la": "LA",
        "pla": "LA",
        "z-a": "Z-A",
        "za": "Z-A",
        "home": "HOME",
    }

    matched_any = False
    for part in re.split(r"[,;]+", norm_lower):
        p = part.strip()
        if not p:
            continue
        if p in compound_map:
            _add(compound_map[p])
            matched_any = True
            continue
        # Handle combined slash string like "X/Y/OR/AS"
        sub = p.replace(" ", "")
        if "x/y/or/as" in sub:
            _add("X/Y")
            _add("OR/AS")
            matched_any = True
            continue
        for key, label in _CANONICAL_GAME_TOKENS:
            if re.search(rf"(?<![a-z0-9]){re.escape(key)}(?![a-z0-9])", p):
                _add(label)
                matched_any = True

    if not matched_any:
        return [text]

    return sorted(tokens, key=lambda t: _GAME_ORDER.index(t) if t in _GAME_ORDER else 999)


def _merge_game_versions(a: str, b: str) -> str:
    merged: list[str] = []
    for tok in _parse_game_tokens(a) + _parse_game_tokens(b):
        if tok not in merged:
            merged.append(tok)
    merged.sort(key=lambda t: _GAME_ORDER.index(t) if t in _GAME_ORDER else 999)
    return "/".join(merged) if merged else (a or b)


def _merge_regions(a: str, b: str) -> str:
    parts: list[str] = []
    for raw in (a, b):
        for tok in re.split(r"[/,;]+", (raw or "").strip().upper()):
            t = tok.strip()
            if not t:
                continue
            if t == "GLOBAL":
                return "GLOBAL"
            if t not in parts:
                parts.append(t)
    if len(parts) >= 3:
        return "GLOBAL"
    parts.sort(key=lambda r: _REGION_ORDER.index(r) if r in _REGION_ORDER else 999)
    return "/".join(parts) if parts else "GLOBAL"


def _merge_json_list_str(a: str, b: str) -> str:
    def _load(val: str) -> list[Any]:
        try:
            parsed = json.loads(val or "[]")
            return parsed if isinstance(parsed, list) else []
        except ValueError:
            return []

    out: list[Any] = []
    for item in _load(a) + _load(b):
        if item not in out:
            out.append(item)
    return json.dumps(out, ensure_ascii=False, separators=(",", ":"))


def _merge_moves_json_str(a: str, b: str) -> str:
    def _load(val: str) -> dict[str, list[Any]]:
        try:
            parsed = json.loads(val or "{}")
            if isinstance(parsed, dict):
                return {
                    "moves": parsed.get("moves", []) if isinstance(parsed.get("moves"), list) else [],
                    "relearn_moves": parsed.get("relearn_moves", [])
                    if isinstance(parsed.get("relearn_moves"), list)
                    else [],
                }
        except ValueError:
            pass
        return {"moves": [], "relearn_moves": []}

    ma, mb = _load(a), _load(b)
    moves: list[Any] = []
    relearn: list[Any] = []
    for m in ma["moves"] + mb["moves"]:
        if m not in moves:
            moves.append(m)
    for m in ma["relearn_moves"] + mb["relearn_moves"]:
        if m not in relearn:
            relearn.append(m)
    return json.dumps({"moves": moves, "relearn_moves": relearn}, ensure_ascii=False, separators=(",", ":"))


def _dedupe_fingerprint(record: dict[str, Any]) -> tuple[Any, ...]:
    gen = int(record.get("generation") or 0)
    pid = int(record.get("pokemon_id") or 0)
    form = str(record.get("form") or "normal").strip().lower() or "normal"
    shiny = str(record.get("shiny_type") or "shiny_locked").strip().lower()
    level = int(record.get("level") or 0)
    ot = _clean_ot(str(record.get("ot_name") or "")).lower()
    tid = str(record.get("trainer_id") or "").strip()
    title_key = _normalize_title_key(str(record.get("title_en") or record.get("title_de") or ""))
    # Player-assigned / empty OT falls back to title + species + level + shiny
    if not ot or ot in {"-", "—", "player", "own", "eigen-ot", "yours"}:
        return (gen, pid, form, shiny, level, "", "", title_key)
    # Named event distributions with identical (gen, pid, form, shiny, level, ot, tid)
    # collapse localized WonderCards (e.g. Bullseye Charizard ENG/FRE/SPA) AND
    # multi-dump pools (e.g. 430x MYSTRY Mew) into one entry.
    if tid and tid != "00000":
        return (gen, pid, form, shiny, level, ot, tid, "")
    return (gen, pid, form, shiny, level, ot, tid, title_key)


def deduplicate_events(records: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Collapses 1:1 language/file duplicates and identical sister-game distributions.

    Merges `game_versions`, `region_code`, `moves_json`, `ribbons_json`, and date bounds
    while preserving genuinely distinct distributions (different level, shiny_type, OT/TID, or form).
    """
    grouped: dict[tuple[Any, ...], dict[str, Any]] = {}
    order: list[tuple[Any, ...]] = []

    for raw in records:
        if not isinstance(raw, dict) or _is_debug_record(raw):
            continue
        fp = _dedupe_fingerprint(raw)
        if fp not in grouped:
            entry = dict(raw)
            clean_ot = _clean_ot(str(entry.get("ot_name") or ""))
            entry["ot_name"] = clean_ot
            gpath = str(entry.get("events_gallery_path") or "")
            entry["game_versions"] = _merge_game_versions(str(entry.get("game_versions") or ""), "")
            entry["title_en"] = _clean_display_title(str(entry.get("title_en") or ""), gpath, clean_ot)
            entry["title_de"] = _clean_display_title(
                str(entry.get("title_de") or entry["title_en"]),
                gpath,
                clean_ot,
            )
            grouped[fp] = entry
            order.append(fp)
            continue

        cur = grouped[fp]
        # Prefer ASCII/English/German title when merging localized copies
        def _is_latin_title(s: str) -> bool:
            return bool(s) and s.lower() not in {"mystery gift", "geheimgeschenk"} and sum(
                1 for ch in s if ord(ch) < 0x0250
            ) >= max(1, int(len(s) * 0.7))

        cand_en = _clean_display_title(
            str(raw.get("title_en") or ""),
            str(raw.get("events_gallery_path") or ""),
            _clean_ot(str(raw.get("ot_name") or "")),
        )
        if not _is_latin_title(str(cur.get("title_en") or "")) and _is_latin_title(cand_en):
            cur["title_en"] = cand_en
            cur["title_de"] = _clean_display_title(
                str(raw.get("title_de") or cand_en),
                str(raw.get("events_gallery_path") or ""),
                _clean_ot(str(raw.get("ot_name") or "")),
            )
        cur["game_versions"] = _merge_game_versions(
            str(cur.get("game_versions") or ""),
            str(raw.get("game_versions") or ""),
        )
        cur["region_code"] = _merge_regions(
            str(cur.get("region_code") or ""),
            str(raw.get("region_code") or ""),
        )
        cur["ribbons_json"] = _merge_json_list_str(
            str(cur.get("ribbons_json") or "[]"),
            str(raw.get("ribbons_json") or "[]"),
        )
        cur["moves_json"] = _merge_moves_json_str(
            str(cur.get("moves_json") or "{}"),
            str(raw.get("moves_json") or "{}"),
        )

        # Keep earliest start_date and latest end_date
        cur_start = str(cur.get("start_date") or "").strip()
        new_start = str(raw.get("start_date") or "").strip()
        if new_start and (not cur_start or new_start < cur_start):
            cur["start_date"] = new_start

        cur_end = str(cur.get("end_date") or "").strip()
        new_end = str(raw.get("end_date") or "").strip()
        if new_end and (not cur_end or new_end > cur_end):
            cur["end_date"] = new_end

        # Prefer non-empty metadata fields
        for field in (
            "events_gallery_path",
            "redeem_instructions_de",
            "redeem_instructions_en",
            "serial_code",
            "qr_code_payload",
            "held_item",
            "tera_type",
            "ability",
            "nature",
            "secret_id",
        ):
            if not str(cur.get(field) or "").strip() and str(raw.get(field) or "").strip():
                cur[field] = raw[field]

        # Upgrade lifecycle conservatively if either is active/permanent/upcoming
        cur_lc = str(cur.get("lifecycle_status") or "").lower()
        new_lc = str(raw.get("lifecycle_status") or "").lower()
        priority = {"active": 4, "upcoming": 3, "permanent": 2, "expired": 1}
        if priority.get(new_lc, 0) > priority.get(cur_lc, 0):
            cur["lifecycle_status"] = new_lc

    result = [grouped[k] for k in order]
    result.sort(key=lambda r: (int(r.get("generation") or 0), int(r.get("pokemon_id") or 0), str(r.get("event_id") or "")))
    return result


def merge_event_records(
    mgdb_records: list[dict[str, Any]],
    override_records: list[dict[str, Any]],
    *,
    ref_date: dt.date | None = None,
) -> list[dict[str, Any]]:
    """Merges PKHeX MGDB records with curated JSON overrides, excluding Pokémon GO."""
    today = ref_date or dt.date.today()
    by_id: dict[str, dict[str, Any]] = {}

    for rec in mgdb_records:
        if not isinstance(rec, dict) or _is_pokemon_go_record(rec):
            continue
        eid = str(rec.get("event_id") or "").strip()
        if not eid:
            continue
        by_id[eid] = dict(rec)

    for ovr in override_records:
        if not isinstance(ovr, dict) or _is_pokemon_go_record(ovr):
            continue
        eid = str(ovr.get("event_id") or "").strip()
        if not eid:
            continue
        if eid in by_id:
            merged = dict(by_id[eid])
            for k, v in ovr.items():
                if v is not None:
                    merged[k] = v
            by_id[eid] = merged
        else:
            by_id[eid] = dict(ovr)

    normalized: list[dict[str, Any]] = []
    for raw in by_id.values():
        norm = _normalize_record(raw, today)
        if not norm["event_id"] or norm["pokemon_id"] <= 0:
            continue
        normalized.append(norm)

    normalized.sort(key=lambda r: (r["generation"], r["pokemon_id"], r["event_id"]))
    return deduplicate_events(normalized)


def run_mgdb_exporter(events_gallery_dir: Path, out_json_path: Path) -> bool:
    """Invokes the PKHeX.Core C# exporter to convert EventsGallery into JSON."""
    if not events_gallery_dir.exists() or not EXPORTER_PROJECT_PATH.exists():
        return False
    out_json_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "dotnet",
        "run",
        "--project",
        str(EXPORTER_PROJECT_PATH),
        "--configuration",
        "Release",
        "--",
        "--input",
        str(events_gallery_dir),
        "--output",
        str(out_json_path),
    ]
    res = subprocess.run(cmd, cwd=str(REPO_ROOT))
    return res.returncode == 0 and out_json_path.exists()


def write_events_updates_json(records: list[dict[str, Any]], out_path: Path) -> dict[str, Any]:
    """Writes the lightweight OTA live overlay containing upcoming, active, and permanent events."""
    live_events = [
        r
        for r in records
        if r["lifecycle_status"] in {"upcoming", "active", "permanent"}
    ]
    canonical = json.dumps(live_events, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    content_hash = hashlib.sha256(canonical.encode("utf-8")).hexdigest()
    payload = {
        "schema_version": 1,
        "generated_at": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "content_hash": content_hash,
        "event_count": len(live_events),
        "events": live_events,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return payload


def build_events_into_db(
    *,
    db_path: Path,
    custom_events_path: Path = DEFAULT_CUSTOM_EVENTS_PATH,
    mgdb_json_path: Path | None = DEFAULT_MGDB_CACHE_PATH,
    updates_out_path: Path | None = None,
    ref_date: dt.date | None = None,
) -> int:
    """Populates `event_distributions` in [db_path] deterministically and returns row count."""
    mgdb_records: list[dict[str, Any]] = []
    if mgdb_json_path and mgdb_json_path.exists():
        loaded = json.loads(mgdb_json_path.read_text(encoding="utf-8"))
        if isinstance(loaded, list):
            mgdb_records = loaded

    override_records: list[dict[str, Any]] = []
    if custom_events_path.exists():
        loaded_ovr = json.loads(custom_events_path.read_text(encoding="utf-8"))
        if isinstance(loaded_ovr, list):
            override_records = loaded_ovr

    records = merge_event_records(mgdb_records, override_records, ref_date=ref_date)

    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path))
    try:
        conn.executescript(CREATE_EVENT_DISTRIBUTIONS_SQL)
        conn.execute("DELETE FROM event_distributions")
        placeholders = ", ".join("?" for _ in EVENT_COLUMNS)
        col_list = ", ".join(EVENT_COLUMNS)
        sql = f"INSERT INTO event_distributions ({col_list}) VALUES ({placeholders})"
        conn.executemany(
            sql,
            [tuple(r[c] for c in EVENT_COLUMNS) for r in records],
        )
        conn.commit()
    finally:
        conn.close()

    if updates_out_path is not None:
        write_events_updates_json(records, updates_out_path)

    return len(records)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build event_distributions table in pokedex.sqlite and optional events_updates.json."
    )
    parser.add_argument("--db", type=Path, default=DEFAULT_DB_PATH)
    parser.add_argument("--custom-events", type=Path, default=DEFAULT_CUSTOM_EVENTS_PATH)
    parser.add_argument("--mgdb-json", type=Path, default=DEFAULT_MGDB_CACHE_PATH)
    parser.add_argument("--events-gallery", type=Path, default=None)
    parser.add_argument("--updates-out", type=Path, default=None)
    args = parser.parse_args()

    mgdb_path: Path | None = args.mgdb_json
    if args.events_gallery is not None:
        ok = run_mgdb_exporter(args.events_gallery, args.mgdb_json)
        if not ok:
            print("[warn] mgdb_exporter failed or EventsGallery unavailable; falling back to cache/overrides.", file=sys.stderr)

    count = build_events_into_db(
        db_path=args.db,
        custom_events_path=args.custom_events,
        mgdb_json_path=mgdb_path if mgdb_path and mgdb_path.exists() else None,
        updates_out_path=args.updates_out,
    )
    print(f"[+] Wrote {count} rows into event_distributions in {args.db}")
    if args.updates_out is not None:
        print(f"[+] Wrote OTA live overlay to {args.updates_out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
