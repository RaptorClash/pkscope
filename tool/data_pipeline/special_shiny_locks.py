#!/usr/bin/env python3
"""Declarative shiny-lock, guaranteed-shiny, and form normalization rules for `special_obtainable`.

Single source of truth used by `build_database.py` for gifts (Gen 1–9),
in-game trades, N's Pokémon, and underleveled encounters.
"""

from __future__ import annotations

from typing import Any

from parse_underleveled import normalize_game_key

_GEN5_B2W2_LOCKED_GIFTS = {570, 133, 585}
_GEN5_B2W2_GUARANTEED_SHINIES = {443, 147}
_GEN6_XY_LOCKED_GIFTS = {448, 131}
_GEN7_ALOLA_LOCKED_GIFTS = {718, 789, 801, 658}
_GEN8_SWSH_HUNTABLE_FOSSILS = {880, 881, 882, 883}
_GEN8_BDSP_LOCKED_GIFTS = {151, 385}
_GEN9_SV_HUNTABLE_EGGS = {387, 390, 393}
_GEN9_PLZA_HUNTABLE_FOSSILS = {142, 696, 698}
_UNDERLEVELED_LOCKED_SPINOFF_KEYS = {
    "xd",
    "pokewalker",
    "dream_world",
    "my_pokemon_ranch",
}


def normalize_gift_entry(entry: dict[str, Any]) -> dict[str, Any]:
    """Fixes missing or misclassified `form` tags for known gift Pokémon across Gen 6–9."""
    if entry.get("obtain_type") != "gift":
        return entry

    pid = int(entry.get("pokemon_id") or -1)
    game_key = normalize_game_key(str(entry.get("game_version") or ""))
    notes_lower = str(entry.get("notes") or "").lower()
    loc_lower = str(entry.get("location") or "").lower()
    level = int(entry.get("level") or 0)
    form = str(entry.get("form") or "normal").strip().lower() or "normal"

    if game_key == "oras" and pid == 25:
        form = "cosplay"
    elif game_key == "lgpe" and pid in (25, 133) and ("partner" in notes_lower or form == "starter"):
        form = "starter"
    elif game_key in ("usum", "sm") and "totem sticker" in notes_lower:
        form = "totem"
    elif game_key == "la" and pid == 37 and ("whiteout valley" in loc_lower or "keaka" in notes_lower or "vulpix" in notes_lower):
        form = "alola"
    elif game_key == "sv" and pid == 52 and ("salvatore" in notes_lower or "academy" in loc_lower or form == "galar"):
        form = "galar"
    elif game_key == "sv" and pid == 58 and ("bloodmoon" in notes_lower or "mossui" in loc_lower or "perrin" in notes_lower or form == "hisui"):
        form = "hisui"
    elif game_key == "plza" and pid == 670 and (level >= 70 or "infinite z-a royale" in notes_lower or "eternal" in notes_lower):
        form = "eternal"

    updated = dict(entry)
    updated["form"] = form
    return updated


def classify_special_obtainable(entry: dict[str, Any]) -> tuple[int, int]:
    """Returns `(is_shiny_locked, is_guaranteed_shiny)` for a `special_obtainable` row."""
    if int(entry.get("is_n_pokemon") or 0) == 1:
        return (1, 0)

    obtain_type = str(entry.get("obtain_type") or "").strip().lower()
    game_key = normalize_game_key(str(entry.get("game_version") or ""))
    pid = int(entry.get("pokemon_id") or -1)
    form = str(entry.get("form") or "normal").strip().lower()
    notes_lower = str(entry.get("notes") or "").lower()
    method = str(entry.get("method") or "").strip().lower()

    if obtain_type == "trade":
        if game_key == "lgpe":
            return (0, 0)
        return (1, 0)

    if obtain_type == "underleveled":
        if method in ("trade", "event"):
            return (1, 0)
        if method == "spinoff" and game_key in _UNDERLEVELED_LOCKED_SPINOFF_KEYS:
            return (1, 0)
        return (0, 0)

    if obtain_type != "gift":
        return (0, 0)

    # Gen 1 (RBY): Starter Pikachu in Yellow (and Bulbapedia's rowspan-merged starter Pikachu entry)
    if game_key in ("rby", "yellow"):
        if pid == 25 and ("yellow" in notes_lower or "first partner" in notes_lower or game_key == "yellow"):
            return (1, 0)
        return (0, 0)

    # Gen 2 (GSC): Odd Egg has boosted odds, NOT guaranteed shiny
    if game_key in ("gsc", "crystal"):
        return (0, 0)

    # Gen 3 (RSE, FRLG, Colosseum, XD)
    if game_key == "colosseum":
        return (1, 0) if pid == 250 else (0, 0)
    if game_key in ("xd", "rse", "emerald", "frlg"):
        return (0, 0)

    # Gen 4 (DPPt, HGSS)
    if game_key in ("dppt", "platinum", "hgss"):
        return (0, 0)

    # Gen 5 (BW, B2W2)
    if game_key == "bw":
        return (1, 0) if pid == 570 else (0, 0)
    if game_key == "b2w2":
        if pid in _GEN5_B2W2_GUARANTEED_SHINIES:
            return (0, 1)
        if pid in _GEN5_B2W2_LOCKED_GIFTS:
            return (1, 0)
        return (0, 0)

    # Gen 6 (XY, ORAS)
    if game_key == "xy":
        return (1, 0) if pid in _GEN6_XY_LOCKED_GIFTS else (0, 0)
    if game_key == "oras":
        return (1, 0) if pid == 25 else (0, 0)

    # Gen 7 (SM, USUM, LGPE)
    if game_key in ("sm", "usum"):
        if pid in _GEN7_ALOLA_LOCKED_GIFTS:
            return (1, 0)
        if form == "totem" or "totem" in notes_lower:
            return (1, 0)
        return (0, 0)
    if game_key == "lgpe":
        if pid in (25, 133) and (form == "starter" or "partner" in notes_lower):
            return (1, 0)
        return (0, 0)

    # Gen 8 (SwSh, BDSP, PLA)
    if game_key == "swsh":
        if pid in _GEN8_SWSH_HUNTABLE_FOSSILS:
            return (0, 0)
        return (1, 0)
    if game_key == "bdsp":
        return (1, 0) if pid in _GEN8_BDSP_LOCKED_GIFTS else (0, 0)
    if game_key == "la":
        return (1, 0)

    # Gen 9 (SV, PLZA)
    if game_key == "sv":
        if pid == 446:
            return (0, 1)
        if pid in _GEN9_SV_HUNTABLE_EGGS:
            return (0, 0)
        return (1, 0)
    if game_key == "plza":
        if pid in _GEN9_PLZA_HUNTABLE_FOSSILS:
            return (0, 0)
        return (1, 0)

    return (0, 0)
