"""Idempotent SQLite metadata fixer for the `forms` table in pokedex.sqlite.

Applies:
1. Updated `FORM_WHITELIST` -> `exclusive_regions` (fixes Spiky-eared Pichu,
   all 6 Cosplay Pikachus including `rock-star`/`pop-star`, Starter Pikachu/Eevee
   for `letsgo_kanto_regional`, Eternal Floette, Totem forms, Bloodmoon Ursaluna).
2. `form_type` corrections (`25_alola-cap` and `20_totem-alola` -> `'other'`).
3. Canonical `min_gen` introduction floors for regional, Mega, Gigantamax,
   Cap, Cosplay, Starter, Totem, Spiky-eared, Ash-Greninja, Zygarde, and Bloodmoon forms.

Updates both `assets/db/pokedex.sqlite` and `database/pokedex.sqlite`.
"""

import sqlite3
from pathlib import Path
from database_constants import FORM_WHITELIST, REPO_ROOT

COSPLAY_FORMS = {"cosplay", "rock-star", "belle", "pop-star", "phd", "libre"}


def compute_updates(row):
    """Returns (new_form_type, new_min_gen, new_exclusive_regions) for a forms row."""
    form_id, pokemon_id, name, form_type, min_gen, image_id, exclusive_regions = row
    new_form_type = form_type
    new_min_gen = min_gen or 1
    new_exclusive = exclusive_regions or ""

    if pokemon_id == 25 and name == "alola-cap":
        new_form_type = "other"
    elif "totem" in name:
        new_form_type = "other"

    if f"{pokemon_id}_{name}" in FORM_WHITELIST:
        new_exclusive = ",".join(FORM_WHITELIST[f"{pokemon_id}_{name}"])

    if "alola" in name and name != "alola-cap":
        new_min_gen = max(new_min_gen, 7)
    elif "galar" in name or "hisui" in name:
        new_min_gen = max(new_min_gen, 8)
    elif "paldea" in name:
        new_min_gen = max(new_min_gen, 9)

    if new_form_type == "mega":
        new_min_gen = max(new_min_gen, 9 if (image_id or 0) >= 10278 else 6)
    elif new_form_type == "gmax":
        new_min_gen = max(new_min_gen, 8)

    if pokemon_id == 172 and name == "spiky-eared":
        new_min_gen = max(new_min_gen, 4)
    elif pokemon_id == 25 and name in COSPLAY_FORMS:
        new_min_gen = max(new_min_gen, 6)
    elif pokemon_id == 25 and "cap" in name:
        new_min_gen = max(new_min_gen, 8 if name == "world-cap" else 7)
    elif pokemon_id in {25, 133} and name == "starter":
        new_min_gen = max(new_min_gen, 7)
    elif "totem" in name:
        new_min_gen = max(new_min_gen, 7)
    elif pokemon_id == 658 and name in {"ash", "battle-bond"}:
        new_min_gen = max(new_min_gen, 7)
    elif pokemon_id == 718 and name in {"10", "10-power-construct", "50-power-construct", "complete"}:
        new_min_gen = max(new_min_gen, 7)
    elif pokemon_id == 901 and name == "bloodmoon":
        new_min_gen = max(new_min_gen, 9)

    return new_form_type, new_min_gen, new_exclusive


def patch_database(db_path: Path) -> int:
    if not db_path.exists():
        print(f"Skipping missing database: {db_path}")
        return 0

    conn = sqlite3.connect(str(db_path))
    c = conn.cursor()
    rows = c.execute(
        "SELECT id, pokemon_id, name, form_type, min_gen, image_id, exclusive_regions FROM forms"
    ).fetchall()

    updated = 0
    for row in rows:
        form_id, pokemon_id, name, form_type, min_gen, image_id, exclusive_regions = row
        new_form_type, new_min_gen, new_exclusive = compute_updates(row)
        if (
            new_form_type != form_type
            or new_min_gen != min_gen
            or new_exclusive != (exclusive_regions or "")
        ):
            c.execute(
                "UPDATE forms SET form_type = ?, min_gen = ?, exclusive_regions = ? WHERE id = ?",
                (new_form_type, new_min_gen, new_exclusive, form_id),
            )
            updated += 1

    conn.commit()
    conn.close()
    print(f"Patched {updated} rows in {db_path}")
    return updated


def main():
    for db_path in [
        REPO_ROOT / "assets" / "db" / "pokedex.sqlite",
        REPO_ROOT / "database" / "pokedex.sqlite",
    ]:
        patch_database(db_path)


if __name__ == "__main__":
    main()
