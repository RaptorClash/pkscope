"""Updates the evolution chains in pokedex.sqlite from PokeAPI JSON dumps.

Parses JSON data files from `tool/data_pipeline/api-data/data/api/v2/evolution-chain/*/index.json`,
extracts triggers, conditions, items, happiness, and relative stats into a structured
tree, and inserts/replaces the serialized JSON in the `evolutions` SQLite table.
"""

import os
import sys
import json
import sqlite3
import glob
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
ASSETS_DB_PATH = REPO_ROOT / 'assets' / 'db' / 'pokedex.sqlite'
DEV_DB_PATH = REPO_ROOT / 'database' / 'pokedex.sqlite'
DEFAULT_CHAIN_DIR = BASE_DIR / 'api-data' / 'data' / 'api' / 'v2' / 'evolution-chain'

def parse_chain(node):
    """Recursively parses an evolution chain node from the PokeAPI schema.

    Args:
        node: A dictionary representing an evolution chain node with 'species',
              'evolution_details', and 'evolves_to'.

    Returns:
        A dictionary containing 'species_id', 'is_baby', 'details', and recursive 'evolves_to'.
    """
    species_url = node['species']['url']
    species_id = int(species_url.strip('/').split('/')[-1])
    evolves_to = [parse_chain(n) for n in node.get('evolves_to', [])]
    details = []
    for ed in node.get('evolution_details', []):
        d = {}
        if ed.get('trigger'):
            tr = ed['trigger']['name']
            if tr == 'in-battle-level-up':
                tr = 'other'
            d['trigger'] = tr
        if ed.get('min_level') is not None: d['min_level'] = ed['min_level']
        if ed.get('item'): d['item'] = ed['item']['name']
        if ed.get('held_item'): d['held_item'] = ed['held_item']['name']
        if ed.get('min_happiness') is not None: d['min_happiness'] = ed['min_happiness']
        if ed.get('min_affection') is not None: d['min_affection'] = ed['min_affection']
        if ed.get('min_beauty') is not None: d['min_beauty'] = ed['min_beauty']
        if ed.get('time_of_day'): d['time_of_day'] = ed['time_of_day']
        if ed.get('known_move'): d['known_move'] = ed['known_move']['name']
        if ed.get('known_move_type'): d['known_move_type'] = ed['known_move_type']['name']
        if ed.get('location'): d['location'] = ed['location']['name']
        if ed.get('gender') is not None: d['gender'] = ed['gender']
        if ed.get('relative_physical_stats') is not None: d['relative_physical_stats'] = ed['relative_physical_stats']
        if ed.get('needs_overworld_rain'): d['needs_overworld_rain'] = ed['needs_overworld_rain']
        if ed.get('turn_upside_down'): d['turn_upside_down'] = ed['turn_upside_down']
        if ed.get('party_species'): d['party_species'] = ed['party_species']['name']
        if ed.get('party_type'): d['party_type'] = ed['party_type']['name']
        if ed.get('trade_species'): d['trade_species'] = ed['trade_species']['name']
        if ed.get('used_move'): d['used_move'] = ed['used_move']['name']
        if ed.get('min_move_count') is not None: d['min_move_count'] = ed['min_move_count']
        if ed.get('min_steps') is not None: d['min_steps'] = ed['min_steps']
        if ed.get('min_damage_taken') is not None: d['min_damage_taken'] = ed['min_damage_taken']
        if ed.get('needs_multiplayer'): d['needs_multiplayer'] = ed['needs_multiplayer']
        if ed.get('near_special_rock'): d['near_special_rock'] = ed['near_special_rock']
        base_form_val = ed.get('base_form') or ed.get('required_pokemon_form')
        if base_form_val:
            d['base_form'] = base_form_val['name'] if isinstance(base_form_val, dict) else str(base_form_val)
        evolved_form_val = ed.get('evolved_form') or ed.get('evolved_pokemon_form')
        if evolved_form_val:
            d['evolved_form'] = evolved_form_val['name'] if isinstance(evolved_form_val, dict) else str(evolved_form_val)
        if ed.get('region'): d['region'] = ed['region']['name']
        if d not in details:
            details.append(d)
    return {
        'species_id': species_id,
        'is_baby': node.get('is_baby', False),
        'details': details,
        'evolves_to': evolves_to
    }

def load_evolution_chains(chain_dir: Path = DEFAULT_CHAIN_DIR) -> list[tuple[int, str]]:
    """Loads and parses all PokeAPI evolution chain JSON files from chain_dir."""
    chain_files = sorted(glob.glob(str(chain_dir / '*' / 'index.json')))
    print(f"Gefundene Ketten-Dateien: {len(chain_files)}")

    if not chain_files:
        raise FileNotFoundError(
            f"Keine Evolutionsketten-Dateien gefunden unter: {chain_dir} (api-data Submodul initialisiert?)"
        )

    chains: list[tuple[int, str]] = []
    for file_path in chain_files:
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                data = json.load(f)

            chain_id = data.get('id')
            if not chain_id:
                parts = os.path.normpath(file_path).split(os.sep)
                chain_id = int(parts[-2])

            if 'chain' in data and data['chain']:
                parsed = parse_chain(data['chain'])
                chains.append((chain_id, json.dumps(parsed)))
        except Exception as e:
            print(f"Fehler bei {file_path}: {e}", file=sys.stderr)

    if not chains:
        raise RuntimeError(
            f"0 gültige Evolutionsketten aus {len(chain_files)} Dateien geparst."
        )

    return chains


def update_database(db_path: Path, chains: list[tuple[int, str]]) -> int:
    """Writes parsed evolution chains into the given pokedex.sqlite database."""
    conn = sqlite3.connect(str(db_path))
    try:
        c = conn.cursor()
        c.executemany(
            'INSERT OR REPLACE INTO evolutions (chain_id, chain_json) VALUES (?, ?)',
            chains,
        )
        conn.commit()
    finally:
        conn.close()
    print(f"Erfolgreich {len(chains)} Evolutionsketten in {db_path} aktualisiert!")
    return len(chains)


def main(db_paths: list[Path] | None = None, chain_dir: Path = DEFAULT_CHAIN_DIR) -> int:
    """Scans evolution chain files and updates pokedex.sqlite evolutions table."""
    try:
        chains = load_evolution_chains(chain_dir)
    except (FileNotFoundError, RuntimeError) as exc:
        print(f"[!] FEHLER: {exc}", file=sys.stderr)
        return 1

    if db_paths is None:
        if not ASSETS_DB_PATH.exists():
            print(f"[!] FEHLER: Datenbank nicht gefunden unter {ASSETS_DB_PATH}", file=sys.stderr)
            return 1
        targets = [p for p in (ASSETS_DB_PATH, DEV_DB_PATH) if p.exists()]
    else:
        targets = [Path(p) for p in db_paths if Path(p).exists()]
        if not targets:
            print("[!] FEHLER: Keine Ziel-Datenbank gefunden.", file=sys.stderr)
            return 1

    for db_path in targets:
        update_database(db_path, chains)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
