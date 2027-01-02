#!/usr/bin/env python3
"""Validates and packages PKScope's reference SQLite database for OTA distribution."""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import gzip
import hashlib
import json
import sqlite3
import sys
from pathlib import Path
from typing import Any


class ValidationError(RuntimeError):
    """Raised when the compiled Pokédex SQLite database fails integrity or sanity gates."""


REQUIRED_TABLES: dict[str, list[str]] = {
    "pokemon": ["id", "name_de", "name_en"],
    "forms": ["id", "pokemon_id", "name"],
    "dex_orders": ["dex_name", "pokemon_id", "order_index"],
    "special_dexes": ["dex_name", "pokemon_id"],
    "pokemon_moves": ["pokemon_id", "move_id", "learn_method", "level_learned", "version_group"],
    "pokemon_abilities": ["pokemon_id", "ability_id", "is_hidden"],
    "encounters": ["pokemon_id", "gen", "version", "location_data"],
    "evolutions": ["chain_id", "chain_json"],
    "ribbons": ["id", "name_en", "name_de", "is_mark", "names_json", "descs_json"],
    "shiny_locks": ["id", "pokemon_id", "form_name", "game_version", "lock_type"],
    "matching_balls": ["unique_id", "normal_balls", "shiny_balls"],
    "abilities": ["id", "name_de", "name_en"],
    "moves": ["id", "name_de", "name_en"],
    "event_distributions": [
        "event_id",
        "pokemon_id",
        "generation",
        "category",
        "region_code",
        "distribution_type",
        "lifecycle_status",
    ],
}

MIN_ROW_THRESHOLDS: dict[str, int] = {
    "pokemon": 1025,
    "forms": 1000,
    "dex_orders": 5000,
    "special_dexes": 500,
    "pokemon_moves": 100000,
    "pokemon_abilities": 1000,
    "encounters": 5000,
    "evolutions": 400,
    "ribbons": 100,
    "shiny_locks": 200,
    "matching_balls": 1000,
    "abilities": 200,
    "moves": 500,
    "event_distributions": 25,
}

DIFF_LABELS_EN: dict[str, str] = {
    "pokemon": "Pokémon",
    "forms": "Forms",
    "dex_orders": "Dex orders",
    "special_dexes": "Special dexes",
    "ribbons": "Ribbons/Marks",
    "encounters": "Encounters",
    "pokemon_moves": "Move entries",
    "pokemon_abilities": "Pokémon abilities",
    "shiny_locks": "Shiny locks",
    "matching_balls": "Legal balls",
    "abilities": "Abilities",
    "moves": "Moves",
    "evolutions": "Evolution chains",
    "event_distributions": "Events",
}

MAX_HISTORY_VERSIONS = 995


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def _json_default(value: Any) -> Any:
    if isinstance(value, (bytes, bytearray, memoryview)):
        return {"__blob_b64__": base64.b64encode(bytes(value)).decode("ascii")}
    raise TypeError(f"Object of type {type(value).__name__} is not JSON serializable")


def compute_deterministic_content_hash(conn: sqlite3.Connection) -> str:
    """Computes a SHA-256 hash over sorted table names, columns, and sorted row payloads."""
    tables = [
        r[0]
        for r in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
        ).fetchall()
    ]
    h = hashlib.sha256()
    for table in tables:
        cols = [r[1] for r in conn.execute(f'PRAGMA table_info("{table}")').fetchall()]
        h.update(f"TABLE:{table}:{','.join(cols)}\n".encode("utf-8"))
        order_cols = ", ".join(f'"{c}"' for c in cols)
        cursor = conn.execute(f'SELECT * FROM "{table}" ORDER BY {order_cols}')
        for row in cursor:
            serialized = json.dumps(
                list(row),
                ensure_ascii=False,
                separators=(",", ":"),
                default=_json_default,
            )
            h.update(serialized.encode("utf-8"))
            h.update(b"\n")
    return h.hexdigest()


def _resolve_unique_version(base_version: str, existing_versions: set[str]) -> str:
    if base_version not in existing_versions:
        return base_version
    suffix = 2
    while f"{base_version}.{suffix}" in existing_versions:
        suffix += 1
    return f"{base_version}.{suffix}"


def _build_diff_metadata(
    current_counts: dict[str, int],
    previous_counts: dict[str, int] | None,
) -> tuple[str, dict[str, int], str]:
    if not previous_counts:
        return ("initial", {}, "Initial OTA snapshot")

    parts: list[str] = []
    diff_counts: dict[str, int] = {}
    for table, label in DIFF_LABELS_EN.items():
        curr = current_counts.get(table, 0)
        prev = previous_counts.get(table, 0)
        delta = curr - prev
        if delta != 0:
            diff_counts[table] = delta
        if delta > 0:
            parts.append(f"+{delta} {label}")
        elif delta < 0:
            parts.append(f"{delta} {label}")
    if not parts:
        return ("corrections", {}, "Data corrections (row counts unchanged)")
    return ("changes", diff_counts, " · ".join(parts[:4]))


def _validate_matching_balls(
    conn: sqlite3.Connection,
    *,
    skip_min_thresholds: bool = False,
) -> None:
    """Validates `matching_balls` referential integrity, form parity, and sentinel coverage."""
    existing_tables = {
        r[0]
        for r in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table'"
        ).fetchall()
    }
    if "matching_balls" not in existing_tables:
        return

    rows = conn.execute(
        "SELECT unique_id, normal_balls, shiny_balls FROM matching_balls"
    ).fetchall()

    if "ball_urls" in existing_tables:
        valid_balls = {
            str(r[0]).strip()
            for r in conn.execute("SELECT ball_name FROM ball_urls").fetchall()
            if r[0] is not None
        }
        unknown_balls: list[str] = []
        for uid, nb, sb in rows:
            for col_name, raw in (("normal_balls", nb), ("shiny_balls", sb)):
                val = str(raw or "").strip()
                if not val or val == "any_ball":
                    continue
                for key in val.split(","):
                    k = key.strip()
                    if k and k != "any_ball" and k not in valid_balls:
                        unknown_balls.append(f"{uid}.{col_name}={k}")
        if unknown_balls:
            raise ValidationError(
                f"matching_balls contains unknown ball key(s) missing from ball_urls: {unknown_balls[:10]}"
            )

    if skip_min_thresholds:
        return

    any_normal = [
        str(uid)
        for uid, nb, _ in rows
        if not str(nb or "").strip() or str(nb or "").strip() == "any_ball"
    ]
    if any_normal:
        raise ValidationError(
            f"matching_balls contains {len(any_normal)} row(s) with empty/any_ball normal_balls: {any_normal[:10]}"
        )

    forms_set = {
        f"{int(pid)}_{name}"
        for pid, name in conn.execute("SELECT pokemon_id, name FROM forms").fetchall()
    }
    pokemon_ids = {
        int(r[0]) for r in conn.execute("SELECT id FROM pokemon").fetchall()
    }

    mb_map = {str(uid): (str(nb or "").strip(), str(sb or "").strip()) for uid, nb, sb in rows}

    orphans: list[str] = []
    for uid in sorted(mb_map.keys()):
        if uid in forms_set:
            continue
        if "_" in uid:
            pid_str, suffix = uid.split("_", 1)
            if pid_str.isdigit() and int(pid_str) in pokemon_ids and suffix in ("m", "f"):
                continue
        orphans.append(uid)
    if orphans:
        raise ValidationError(
            f"matching_balls contains {len(orphans)} orphan unique_id(s) not present in forms: {orphans[:10]}"
        )

    missing_forms = sorted(forms_set - set(mb_map.keys()))
    if missing_forms:
        raise ValidationError(
            f"forms has {len(missing_forms)} entry/entries missing from matching_balls: {missing_forms[:10]}"
        )

    for sentinel in ("2_normal", "10_normal", "50_normal", "78_normal", "638_normal"):
        entry = mb_map.get(sentinel)
        if not entry or not entry[0] or entry[0] == "any_ball":
            raise ValidationError(
                f"Sentinel matching_balls entry '{sentinel}' is missing or has any_ball normal_balls."
            )

    vivillon = {uid: vals for uid, vals in mb_map.items() if uid.startswith("666_")}
    if len(vivillon) < 20:
        raise ValidationError(
            f"Expected at least 20 Vivillon matching_balls entries (666_*), found {len(vivillon)}."
        )
    bad_vivillon = [
        uid for uid, (nb, sb) in vivillon.items() if nb == "any_ball" or sb == "any_ball" or not nb or not sb
    ]
    if bad_vivillon:
        raise ValidationError(
            f"Vivillon matching_balls has incomplete entries: {bad_vivillon[:10]}"
        )

    alcremie = {
        uid: vals
        for uid, vals in mb_map.items()
        if uid.startswith("869_") and uid != "869_gmax"
    }
    if len(alcremie) < 63:
        raise ValidationError(
            f"Expected at least 63 Alcremie matching_balls entries (869_*), found {len(alcremie)}."
        )
    bad_alcremie = [
        uid for uid, (nb, sb) in alcremie.items() if nb == "any_ball" or sb == "any_ball" or not nb or not sb
    ]
    if bad_alcremie:
        raise ValidationError(
            f"Alcremie matching_balls has incomplete entries: {bad_alcremie[:10]}"
        )


def _validate_shiny_locks(conn: sqlite3.Connection) -> None:
    """Validates `shiny_locks` has no NULL key columns and no duplicate (pokemon_id, form_name, game_version) rows."""
    null_count = int(
        conn.execute(
            "SELECT COUNT(*) FROM shiny_locks "
            "WHERE pokemon_id IS NULL OR form_name IS NULL OR game_version IS NULL"
        ).fetchone()[0]
    )
    if null_count > 0:
        raise ValidationError(
            f"Table 'shiny_locks' contains {null_count} row(s) with NULL pokemon_id, form_name, or game_version."
        )

    dups = conn.execute(
        "SELECT pokemon_id, form_name, game_version, COUNT(*) AS cnt "
        "FROM shiny_locks "
        "GROUP BY pokemon_id, form_name, game_version "
        "HAVING cnt > 1 "
        "ORDER BY pokemon_id, form_name, game_version"
    ).fetchall()
    if dups:
        sample = [f"({pid}, {form!r}, {ver!r}) x{cnt}" for pid, form, ver, cnt in dups[:10]]
        raise ValidationError(
            f"Table 'shiny_locks' contains {len(dups)} duplicate (pokemon_id, form_name, game_version) group(s): {sample}"
        )


def _validate_special_obtainables(conn: sqlite3.Connection) -> None:
    """Validates `is_shiny_locked` and `is_guaranteed_shiny` integrity on `special_obtainable` when present."""
    existing_tables = {
        r[0]
        for r in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table'"
        ).fetchall()
    }
    if "special_obtainable" not in existing_tables:
        return

    cols = {
        r[1].lower()
        for r in conn.execute('PRAGMA table_info("special_obtainable")').fetchall()
    }
    if "is_shiny_locked" not in cols and "is_guaranteed_shiny" not in cols:
        return

    missing = [c for c in ("is_shiny_locked", "is_guaranteed_shiny") if c not in cols]
    if missing:
        raise ValidationError(
            f"Table 'special_obtainable' missing required columns: {missing}"
        )

    bad_rows = conn.execute(
        "SELECT COUNT(*) FROM special_obtainable "
        "WHERE is_shiny_locked IS NULL OR is_guaranteed_shiny IS NULL "
        "OR is_shiny_locked NOT IN (0, 1) OR is_guaranteed_shiny NOT IN (0, 1)"
    ).fetchone()[0]
    if bad_rows > 0:
        raise ValidationError(
            f"Table 'special_obtainable' has {bad_rows} row(s) with NULL or invalid shiny flag values."
        )

    conflict_rows = conn.execute(
        "SELECT COUNT(*) FROM special_obtainable "
        "WHERE is_shiny_locked = 1 AND is_guaranteed_shiny = 1"
    ).fetchone()[0]
    if conflict_rows > 0:
        raise ValidationError(
            f"Table 'special_obtainable' has {conflict_rows} row(s) with both is_shiny_locked=1 and is_guaranteed_shiny=1."
        )

    sanity_locked = [
        (906, "Pokémon Scarlet and Violet", "SV Sprigatito"),
        (810, "Pokémon Sword and Shield", "SwSh Grookey"),
        (152, "Pokémon Legends: Z-A", "PLZA Chikorita"),
    ]
    for pid, gv, label in sanity_locked:
        row = conn.execute(
            "SELECT is_shiny_locked FROM special_obtainable "
            "WHERE obtain_type = 'gift' AND pokemon_id = ? AND game_version = ?",
            (pid, gv),
        ).fetchone()
        if row is not None and int(row[0]) != 1:
            raise ValidationError(f"Expected {label} (pid={pid}) to have is_shiny_locked=1.")

    sanity_unlocked = [
        (880, "Pokémon Sword and Shield", "SwSh Dracozolt fossil"),
        (142, "Pokémon Legends: Z-A", "PLZA Aerodactyl fossil"),
        (696, "Pokémon Legends: Z-A", "PLZA Tyrunt fossil"),
        (698, "Pokémon Legends: Z-A", "PLZA Amaura fossil"),
    ]
    for pid, gv, label in sanity_unlocked:
        row = conn.execute(
            "SELECT is_shiny_locked, is_guaranteed_shiny FROM special_obtainable "
            "WHERE obtain_type = 'gift' AND pokemon_id = ? AND game_version = ?",
            (pid, gv),
        ).fetchone()
        if row is not None and (int(row[0]) != 0 or int(row[1]) != 0):
            raise ValidationError(
                f"Expected {label} (pid={pid}) to have is_shiny_locked=0 and is_guaranteed_shiny=0, got {row}."
            )


def _validate_underleveled(
    conn: sqlite3.Connection,
    *,
    skip_min_thresholds: bool = False,
    min_rows: int = 30,
) -> None:
    """Validates `obtain_type = 'underleveled'` rows in `special_obtainable` when present."""
    existing_tables = {
        r[0]
        for r in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table'"
        ).fetchall()
    }
    if "special_obtainable" not in existing_tables:
        return

    cols = {
        r[1].lower()
        for r in conn.execute('PRAGMA table_info("special_obtainable")').fetchall()
    }
    has_evo_col = "regular_evo_level" in cols
    select_evo = "regular_evo_level" if has_evo_col else "0"
    rows = conn.execute(
        f"SELECT pokemon_id, game_version, location, notes, level, {select_evo} "
        "FROM special_obtainable WHERE obtain_type = 'underleveled'"
    ).fetchall()

    if not rows:
        if not skip_min_thresholds and has_evo_col:
            raise ValidationError(
                f"Expected at least {min_rows} underleveled entries in special_obtainable, found 0."
            )
        return

    if not skip_min_thresholds and len(rows) < min_rows:
        raise ValidationError(
            f"Expected at least {min_rows} underleveled entries in special_obtainable, found {len(rows)}."
        )

    valid_pokemon_ids = {
        int(r[0]) for r in conn.execute("SELECT id FROM pokemon").fetchall()
    }

    banned_tokens = (
        "pokémon go",
        "pokemon go",
        "ranger",
        "mystery dungeon",
        "shuffle",
        "masters ex",
        "unite",
    )

    for pid, game_version, location, notes, level, evo_level in rows:
        pid_int = int(pid or -1)
        if pid_int not in valid_pokemon_ids:
            raise ValidationError(
                f"Underleveled entry references unknown pokemon_id={pid_int} ({game_version!r})."
            )
        lvl_int = int(level or 0)
        evo_int = int(evo_level or 0)
        if lvl_int <= 0:
            raise ValidationError(
                f"Underleveled entry for pokemon_id={pid_int} has invalid level={lvl_int}."
            )
        if evo_int > 0 and lvl_int >= evo_int:
            raise ValidationError(
                f"Underleveled entry for pokemon_id={pid_int} ({game_version!r}) has level={lvl_int} >= regular_evo_level={evo_int}."
            )
        haystack = f"{game_version or ''} {location or ''} {notes or ''}".lower()
        for token in banned_tokens:
            if token in haystack:
                raise ValidationError(
                    f"Underleveled entry for pokemon_id={pid_int} contains excluded source {token!r}: {game_version!r}."
                )


def validate_and_package(
    *,
    db_path: Path,
    out_dir: Path,
    previous_manifest_path: Path | None = None,
    version: str | None = None,
    schema_version: int = 1,
    repo: str = "RaptorClash/pkscope",
    release_tag: str = "data-latest",
    skip_min_thresholds: bool = False,
    force: bool = False,
) -> dict[str, Any]:
    """Validates [db_path], computes deterministic content hash, packages `.sqlite.gz`, and writes `manifest.json`."""
    if not db_path.exists():
        raise ValidationError(f"Database file does not exist: {db_path}")

    wal_sidecar = Path(f"{db_path}-wal")
    if wal_sidecar.exists() and wal_sidecar.stat().st_size > 0:
        raise ValidationError(
            f"Database has a non-empty WAL sidecar ({wal_sidecar}); checkpoint and switch to DELETE mode before packaging."
        )

    try:
        conn = sqlite3.connect(f"{db_path.resolve().as_uri()}?mode=ro", uri=True)
    except sqlite3.Error as exc:
        raise ValidationError(f"Unable to open SQLite database: {exc}") from exc

    try:
        try:
            journal_mode_row = conn.execute("PRAGMA journal_mode;").fetchone()
            if journal_mode_row and str(journal_mode_row[0]).lower() == "wal":
                raise ValidationError(
                    "Database is in WAL journal_mode; switch to PRAGMA journal_mode=DELETE before packaging."
                )
            integrity = conn.execute("PRAGMA integrity_check;").fetchone()
        except sqlite3.DatabaseError as exc:
            raise ValidationError(f"SQLite integrity_check failed: {exc}") from exc
        if not integrity or str(integrity[0]).lower() != "ok":
            raise ValidationError(f"SQLite integrity_check failed: {integrity}")

        existing_tables = {
            r[0]
            for r in conn.execute(
                "SELECT name FROM sqlite_master WHERE type='table'"
            ).fetchall()
        }

        row_counts: dict[str, int] = {}
        for table, req_cols in REQUIRED_TABLES.items():
            if table not in existing_tables:
                raise ValidationError(f"Missing required table '{table}'")
            actual_cols = {
                r[1].lower()
                for r in conn.execute(f'PRAGMA table_info("{table}")').fetchall()
            }
            missing_cols = [c for c in req_cols if c.lower() not in actual_cols]
            if missing_cols:
                raise ValidationError(
                    f"Table '{table}' missing required columns: {missing_cols}"
                )
            count = int(conn.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0])
            row_counts[table] = count

            if not skip_min_thresholds:
                min_rows = MIN_ROW_THRESHOLDS.get(table, 1)
                if count < min_rows:
                    raise ValidationError(
                        f"Table '{table}' has {count} rows, below minimum threshold {min_rows}"
                    )

        # Optional multilingual location_names check (backward-compatible with older snapshots)
        if "location_names" in existing_tables:
            loc_cols = {
                r[1].lower()
                for r in conn.execute('PRAGMA table_info("location_names")').fetchall()
            }
            missing_loc_cols = [
                c
                for c in ("canonical_key", "lang_code", "display_name")
                if c not in loc_cols
            ]
            if missing_loc_cols:
                raise ValidationError(
                    f"Table 'location_names' missing required columns: {missing_loc_cols}"
                )
            loc_count = int(
                conn.execute('SELECT COUNT(*) FROM "location_names"').fetchone()[0]
            )
            if loc_count <= 0:
                raise ValidationError(
                    "Table 'location_names' exists but contains 0 rows."
                )
            row_counts["location_names"] = loc_count

        _validate_matching_balls(conn, skip_min_thresholds=skip_min_thresholds)
        _validate_shiny_locks(conn)
        _validate_special_obtainables(conn)
        _validate_underleveled(conn, skip_min_thresholds=skip_min_thresholds)

        prev_manifest: dict[str, Any] | None = None
        if previous_manifest_path and previous_manifest_path.exists():
            try:
                parsed_manifest = json.loads(
                    previous_manifest_path.read_text(encoding="utf-8")
                )
            except Exception as exc:
                raise ValidationError(
                    f"Failed to parse previous manifest {previous_manifest_path}: {exc}"
                ) from exc
            if not isinstance(parsed_manifest, dict):
                raise ValidationError(
                    f"Previous manifest {previous_manifest_path} must be a JSON object."
                )
            raw_versions = parsed_manifest.get("versions", [])
            if not isinstance(raw_versions, list):
                raise ValidationError(
                    f"Previous manifest {previous_manifest_path} 'versions' must be a list."
                )
            for idx, entry in enumerate(raw_versions):
                if not isinstance(entry, dict) or not isinstance(entry.get("version"), str) or not entry["version"].strip():
                    raise ValidationError(
                        f"Previous manifest entry at index {idx} is missing a valid string 'version'."
                    )
            prev_manifest = parsed_manifest

        prev_versions: list[dict[str, Any]] = (
            list(prev_manifest.get("versions", [])) if prev_manifest else []
        )
        prev_latest = prev_versions[0] if prev_versions else None
        raw_prev_counts = prev_latest.get("row_counts") if prev_latest else None
        if raw_prev_counts is not None and not isinstance(raw_prev_counts, dict):
            raise ValidationError("Previous manifest latest entry 'row_counts' must be an object.")
        prev_counts: dict[str, int] | None = raw_prev_counts

        if prev_counts:
            for table, prev_count in prev_counts.items():
                if prev_count > 0 and table in row_counts:
                    curr_count = row_counts[table]
                    drop_ratio = (prev_count - curr_count) / prev_count
                    if drop_ratio > 0.10:
                        if (
                            table == "matching_balls"
                            and not skip_min_thresholds
                            and curr_count >= row_counts.get("forms", 0)
                        ):
                            continue
                        raise ValidationError(
                            f"Regression guard triggered on '{table}': dropped from {prev_count} to {curr_count} ({drop_ratio:.1%} loss > 10%)"
                        )

        content_hash = compute_deterministic_content_hash(conn)
    finally:
        conn.close()

    prev_content_hash = prev_latest.get("content_hash") if prev_latest else None
    changed = content_hash != prev_content_hash

    now_iso = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    base_version = version or dt.datetime.now(dt.timezone.utc).strftime("%Y.%m.%d")
    existing_version_names = {str(v.get("version", "")) for v in prev_versions}

    out_dir.mkdir(parents=True, exist_ok=True)

    if not changed and not force and prev_manifest is not None and prev_latest is not None:
        updated_manifest = dict(prev_manifest)
        updated_manifest["checked_at"] = now_iso
        (out_dir / "manifest.json").write_text(
            json.dumps(updated_manifest, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        return {
            "changed": False,
            "version": prev_latest["version"],
            "content_hash": content_hash,
            "manifest_path": str(out_dir / "manifest.json"),
            "archive_path": None,
            "pruned_assets": [],
        }

    resolved_version = _resolve_unique_version(base_version, existing_version_names)
    asset_name = f"pokedex-{resolved_version}.sqlite.gz"
    archive_path = out_dir / asset_name

    sha256_sqlite = _sha256_file(db_path)
    size_bytes_sqlite = db_path.stat().st_size

    with (
        db_path.open("rb") as src,
        archive_path.open("wb") as raw_dst,
        gzip.GzipFile(filename="", mode="wb", compresslevel=9, mtime=0, fileobj=raw_dst) as dst,
    ):
        while chunk := src.read(1024 * 1024):
            dst.write(chunk)

    sha256_gzip = _sha256_file(archive_path)
    size_bytes_gzip = archive_path.stat().st_size

    diff_kind, diff_counts, diff_summary = _build_diff_metadata(row_counts, prev_counts)

    new_entry: dict[str, Any] = {
        "version": resolved_version,
        "published_at": now_iso,
        "schema_version": schema_version,
        "asset_name": asset_name,
        "download_url": f"https://github.com/{repo}/releases/download/{release_tag}/{asset_name}",
        "sha256_gzip": sha256_gzip,
        "sha256_sqlite": sha256_sqlite,
        "content_hash": content_hash,
        "size_bytes_gzip": size_bytes_gzip,
        "size_bytes_sqlite": size_bytes_sqlite,
        "diff_summary": diff_summary,
        "diff_kind": diff_kind,
        "diff_counts": diff_counts,
        "row_counts": row_counts,
    }

    all_versions = [new_entry, *prev_versions]
    combined_versions = all_versions[:MAX_HISTORY_VERSIONS]
    dropped_versions = all_versions[MAX_HISTORY_VERSIONS:]
    retained_assets = {str(v.get("asset_name", "")) for v in combined_versions}
    pruned_assets = [
        str(v["asset_name"])
        for v in dropped_versions
        if isinstance(v.get("asset_name"), str)
        and v["asset_name"]
        and v["asset_name"] not in retained_assets
    ]
    manifest = {
        "manifest_version": 1,
        "schema_version": schema_version,
        "latest_version": resolved_version,
        "checked_at": now_iso,
        "versions": combined_versions,
    }

    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    return {
        "changed": True,
        "version": resolved_version,
        "content_hash": content_hash,
        "manifest_path": str(manifest_path),
        "archive_path": str(archive_path),
        "diff_summary": diff_summary,
        "pruned_assets": pruned_assets,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Validates assets/db/pokedex.sqlite and packages OTA release artifacts."
    )
    parser.add_argument("--db", default="assets/db/pokedex.sqlite", type=Path)
    parser.add_argument("--previous-manifest", default=None, type=Path)
    parser.add_argument("--out-dir", default="dist_db", type=Path)
    parser.add_argument("--version", default=None)
    parser.add_argument("--schema-version", default=1, type=int)
    parser.add_argument("--repo", default="RaptorClash/pkscope")
    parser.add_argument("--release-tag", default="data-latest")
    parser.add_argument("--skip-min-thresholds", action="store_true")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--github-output", default=None, type=Path)
    args = parser.parse_args()

    try:
        result = validate_and_package(
            db_path=args.db,
            out_dir=args.out_dir,
            previous_manifest_path=args.previous_manifest,
            version=args.version,
            schema_version=args.schema_version,
            repo=args.repo,
            release_tag=args.release_tag,
            skip_min_thresholds=args.skip_min_thresholds,
            force=args.force,
        )
    except ValidationError as exc:
        print(f"[ERROR] Database validation failed: {exc}", file=sys.stderr)
        return 1

    print(
        f"[OK] Version={result['version']} changed={result['changed']} content_hash={result['content_hash']}"
    )
    if args.github_output:
        with args.github_output.open("a", encoding="utf-8") as gh_out:
            gh_out.write(f"changed={'true' if result['changed'] else 'false'}\n")
            gh_out.write(f"version={result['version']}\n")
            gh_out.write(f"content_hash={result['content_hash']}\n")
            gh_out.write(f"pruned_assets={' '.join(result.get('pruned_assets', []))}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
