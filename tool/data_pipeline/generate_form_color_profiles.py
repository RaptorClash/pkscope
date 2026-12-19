#!/usr/bin/env python3
"""
Generates compact 16-bin normalized HSV color profiles for multi-form Pokémon
and writes them to `assets/data/form_color_profiles.json`.

The 16-bin HSV histogram layout matches `VisualShinyColorDetector` and
`VisualFormColorMatcher`:
- Bins 0..11: 30-degree Hue bins for chromatic pixels (S >= 0.22, 0.18 <= V <= 0.96)
- Bins 12..15: 4 Value quartiles for achromatic/near-white/near-black pixels
"""

from __future__ import annotations

import concurrent.futures
import json
import math
import sqlite3
import urllib.error
import urllib.request
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from PIL import Image

ROOT_DIR = Path(__file__).resolve().parents[2]
DB_PATH = ROOT_DIR / "assets" / "db" / "pokedex.sqlite"
CACHE_DIR = ROOT_DIR / "tool" / "data_pipeline" / "cache" / "form_sprites"
OUTPUT_PATH = ROOT_DIR / "assets" / "data" / "form_color_profiles.json"

USE_HOME_SPRITE_IDS = {
    201, 412, 413, 414, 421, 422, 423, 493, 521, 585, 586, 592, 593, 649,
    664, 665, 666, 669, 670, 671, 676, 710, 711, 718, 741, 773, 774, 854,
    855, 869, 875, 876, 877, 888, 889, 890, 892, 893, 898, 901, 902, 905,
    924, 925, 931, 964, 977, 978, 999, 1011, 1012, 1017, 1024,
}

EXCLUDED_FORM_TOKENS = ("vc_glitch", "glitch", "totem", "starter", "cap")
MIN_PAIRWISE_DISTANCE = 0.14


def resolve_sprite_url(pokemon_id: int, form_name: str, image_id: int, is_base: bool) -> str:
    if pokemon_id == 172 and form_name == "spiky-eared":
        return (
            f"https://raw.githubusercontent.com/PokeAPI/sprites/master/"
            f"sprites/pokemon/other/official-artwork/{pokemon_id}-{form_name}.png"
        )
    if pokemon_id in USE_HOME_SPRITE_IDS and form_name != "normal":
        form_suffix = ""
        if not is_base:
            form_suffix = f"-{form_name}"
            if pokemon_id == 774 and "meteor" in form_name:
                form_suffix = "-meteor"
            elif pokemon_id == 718 and "10" in form_name:
                form_suffix = "-10"
            elif pokemon_id == 718 and "complete" in form_name:
                form_suffix = "-complete"
            elif pokemon_id == 201 and form_name == "a":
                form_suffix = ""
        elif form_name not in ("normal", "50"):
            form_suffix = f"-{form_name}"
        return (
            f"https://raw.githubusercontent.com/PokeAPI/sprites/master/"
            f"sprites/pokemon/other/home/{pokemon_id}{form_suffix}.png"
        )
    target_img_id = image_id if image_id > 0 else pokemon_id
    return (
        f"https://raw.githubusercontent.com/PokeAPI/sprites/master/"
        f"sprites/pokemon/other/official-artwork/{target_img_id}.png"
    )


def extract_hsv_histogram(image_path: Path) -> Optional[List[float]]:
    try:
        with Image.open(image_path) as img:
            rgba = img.convert("RGBA")
            # Resize large artworks down for fast deterministic sampling
            rgba.thumbnail((160, 160), Image.Resampling.BILINEAR)
            pixels = rgba.getdata()
            bins = [0.0] * 16
            total = 0
            for r_i, g_i, b_i, a_i in pixels:
                if a_i < 128:
                    continue
                r = r_i / 255.0
                g = g_i / 255.0
                b = b_i / 255.0
                max_c = max(r, g, b)
                min_c = min(r, g, b)
                delta = max_c - min_c
                val = max_c
                sat = (delta / max_c) if max_c > 0.0 else 0.0
                total += 1
                if sat >= 0.22 and 0.18 <= val <= 0.96 and delta > 0.001:
                    if max_c == r:
                        hue = 60.0 * (((g - b) / delta) % 6.0)
                    elif max_c == g:
                        hue = 60.0 * (((b - r) / delta) + 2.0)
                    else:
                        hue = 60.0 * (((r - g) / delta) + 4.0)
                    if hue < 0.0:
                        hue += 360.0
                    hue_bin = max(0, min(11, int(math.floor(hue / 30.0))))
                    bins[hue_bin] += 1.0
                else:
                    v_bin = max(0, min(3, int(math.floor(val * 4.0))))
                    bins[12 + v_bin] += 1.0
            if total < 20:
                return None
            return [round(v / total, 4) for v in bins]
    except Exception:
        return None


def download_and_extract(task: Tuple[int, str, str]) -> Tuple[int, str, Optional[List[float]]]:
    pid, form_name, url = task
    safe_name = form_name.replace("/", "_")
    cache_file = CACHE_DIR / f"{pid}_{safe_name}.png"
    if not cache_file.exists():
        try:
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "PKScope-FormProfileGen/1.0"},
            )
            with urllib.request.urlopen(req, timeout=15) as resp:
                data = resp.read()
            cache_file.write_bytes(data)
        except (urllib.error.URLError, TimeoutError, OSError):
            return pid, form_name, None
    hist = extract_hsv_histogram(cache_file)
    return pid, form_name, hist


def l1_distance(a: List[float], b: List[float]) -> float:
    return 0.5 * sum(abs(x - y) for x, y in zip(a, b))


def main() -> None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)

    conn = sqlite3.connect(DB_PATH)
    rows = conn.execute(
        "SELECT pokemon_id, name, form_type, image_id FROM forms ORDER BY pokemon_id, id"
    ).fetchall()
    conn.close()

    by_pokemon: Dict[int, List[Tuple[str, str, int]]] = {}
    for pid, name, form_type, image_id in rows:
        if any(tok in name for tok in EXCLUDED_FORM_TOKENS):
            continue
        if form_type in ("mega", "gmax"):
            # Mega & GMax are primarily handled via OCR/Dex context, but keep if distinct
            pass
        by_pokemon.setdefault(pid, []).append((name, form_type, image_id))

    tasks: List[Tuple[int, str, str]] = []
    for pid, forms in by_pokemon.items():
        if len(forms) < 2:
            continue
        # Skip Unown A-Z and identical monochrome text forms early
        if pid == 201:
            continue
        base_name = forms[0][0]
        for idx, (fname, _ftype, img_id) in enumerate(forms):
            is_base = fname == "normal" or idx == 0
            url = resolve_sprite_url(pid, fname, img_id, is_base)
            tasks.append((pid, fname, url))

    print(f"Processing {len(tasks)} form sprites across {len(by_pokemon)} Pokémon...")
    raw_profiles: Dict[int, Dict[str, List[float]]] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        for pid, fname, hist in pool.map(download_and_extract, tasks):
            if hist is not None:
                raw_profiles.setdefault(pid, {})[fname] = hist

    filtered_profiles: Dict[str, Dict[str, List[float]]] = {}
    for pid in sorted(raw_profiles.keys()):
        forms_map = raw_profiles[pid]
        if len(forms_map) < 2:
            continue
        hists = list(forms_map.values())
        max_dist = 0.0
        for i in range(len(hists)):
            for j in range(i + 1, len(hists)):
                d = l1_distance(hists[i], hists[j])
                if d > max_dist:
                    max_dist = d
        if max_dist >= MIN_PAIRWISE_DISTANCE:
            filtered_profiles[str(pid)] = forms_map

    OUTPUT_PATH.write_text(
        json.dumps(filtered_profiles, separators=(",", ":")),
        encoding="utf-8",
    )
    size_kb = OUTPUT_PATH.stat().st_size / 1024.0
    print(
        f"Wrote {len(filtered_profiles)} distinguishable multi-form Pokémon "
        f"to {OUTPUT_PATH} ({size_kb:.1f} KB)."
    )


if __name__ == "__main__":
    main()
