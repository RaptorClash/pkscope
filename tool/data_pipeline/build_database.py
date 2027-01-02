"""Compiles the offline pokedex.sqlite SQLite database for PKScope.

Aggregates data from multiple sources:
- Local PokeAPI JSON dumps (`tool/data_pipeline/api-data/`).
- External HTML reference scrapers (Bulbapedia ribbons/trades, PokéWiki marks/ribbons).
- Legal matching Pokéballs spreadsheet (`tool/data_pipeline/cache/web/Legal_Matching_Pokeballs.xlsx`).
- Regional dex orders, encounters, evolution trees, abilities, and moves.

Outputs the unified `assets/db/pokedex.sqlite` database bundle.
"""

import urllib.request
import urllib.error
import json
import sqlite3
import os
import re
import time
from pathlib import Path
try:
    import openpyxl
except ImportError:
    openpyxl = None
try:
    from bs4 import BeautifulSoup
except ImportError:
    BeautifulSoup = None
from database_constants import *

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
API_DATA_DIR = BASE_DIR / "api-data" / "data" / "api" / "v2"
DB_ASSETS_PATH = REPO_ROOT / "assets" / "db" / "pokedex.sqlite"

POKEMON_NAME_TO_ID = {}

def normalize_name(name):
    """Normalizes Pokémon names for alphanumeric dictionary lookups."""
    n = name.lower().replace('♀', 'f').replace('♂', 'm')
    return re.sub(r'[^a-z0-9]', '', n)

def get_id_by_name(name):
    """Resolves national Pokédex ID by normalized Pokémon name."""
    n = normalize_name(name)
    if not n: return -1 
    return POKEMON_NAME_TO_ID.get(n, -1)

API_CACHE = {}

def fetch_json(url_or_path):
    """Fetches PokeAPI JSON data, preferring local submodule cache files over network requests."""
    if url_or_path.startswith("/api/v2/"):
        url_or_path = "https://pokeapi.co" + url_or_path

    if url_or_path in API_CACHE:
        return API_CACHE[url_or_path]

    if url_or_path.startswith("https://pokeapi.co/api/v2/"):
        rel_url = url_or_path.replace("https://pokeapi.co/api/v2/", "").strip("/")
        local_path = API_DATA_DIR / rel_url / "index.json"
        
        if local_path.exists():
            try:
                with open(local_path, 'r', encoding='utf-8') as f:
                    data = json.load(f)
                    API_CACHE[url_or_path] = data
                    return data
            except Exception:
                pass

    time.sleep(0.05)
    for _ in range(3):
        try:
            req = urllib.request.Request(url_or_path, headers={'User-Agent': PIPELINE_USER_AGENT})
            with urllib.request.urlopen(req) as response:
                data = json.loads(response.read().decode())
                API_CACHE[url_or_path] = data
                return data
        except urllib.error.HTTPError as e:
            if e.code == 404: 
                API_CACHE[url_or_path] = None
                return None
            time.sleep(1)
        except Exception:
            time.sleep(1)
            
    return None

def clean_location(raw_loc):
    loc = raw_loc.lower()
    loc = re.sub(r'-?area$', '', loc)
    loc = re.sub(r'-?(south|north|east|west)-towards.*$', '', loc)
    loc = re.sub(r'-?(before|after)-galactic-intervention$', '', loc)
    loc = re.sub(r'^(kanto|johto|hoenn|sinnoh|unova|kalos|alola|galar|paldea|hisui)-', '', loc)
    loc = loc.replace('sea-route-', 'Sea Route ').replace('route-', 'Route ')
    if '-' in loc or ' ' in loc:
        loc = ' '.join([w.capitalize() for w in re.split(r'[- ]', loc) if w])
    else:
        if loc: loc = loc.capitalize()
    return loc.strip()

def parse_chain(node):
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

def get_gen_by_id(pid):
    if pid <= 151: return 1
    if pid <= 251: return 2
    if pid <= 386: return 3
    if pid <= 493: return 4
    if pid <= 649: return 5
    if pid <= 721: return 6
    if pid <= 809: return 7
    if pid <= 905: return 8
    return 9

def get_url(cell_value):
    if not isinstance(cell_value, str):
        return None
    match = re.search(r'(https?://[^\s"<>&\u0027\)]+)', cell_value)
    return match.group(1) if match else None

def get_form(name, is_direct=False):
    name = str(name).lower().replace('é', 'e').replace('è', 'e').strip()
    
    if is_direct:
        return re.sub(r'\s+', '-', name).replace("'", "")
        
    if 'alola' in name: return 'alola'
    if 'galar' in name: return 'galar'
    if 'hisui' in name: return 'hisui'
    if 'paldea' in name: return 'paldea'
    
    name_check = name.replace('*', '').strip()
    words = name_check.replace('(', ' ').replace(')', ' ').split()
    if 'mega' in words:
        if 'x' in words or 'x)' in name_check: return 'mega-x'
        if 'y' in words or 'y)' in name_check: return 'mega-y'
        return 'mega'
        
    if 'primal' in name: return 'primal'
    if 'gmax' in name or 'gigantamax' in name: return 'gmax'
    
    if '(' in name:
        form_part = name.split('(')[1].replace(')', '').strip()
        form_part = form_part.lower().replace('é', 'e').replace('è', 'e')
        
        base_forms = [
            'no plate', 'altered', 'land', 'incarnate', 'aria', 'ordinary',
            'shield', '50%', 'confined', 'baile', 'midday', 'solo', 'red core',
            'disguised', 'amped', 'ice face', 'full belly', 'single strike',
            'hero', 'chest', 'family of four', 'green plumage', 'curly', 'plant', 'west',
            'spring', 'normal', 'base', 'standard', 'red-striped', 'red meteor', 'red',
            'natural'
        ]
        if form_part in base_forms:
            return 'normal'
            
        return re.sub(r'\s+', '-', form_part).replace("'", "")
        
    return 'normal'

def to_key(name):
    return name.lower().replace('é', 'e').replace('è', 'e').replace(' ', '_').strip()

def _normalize_sheet_slug(name):
    cleaned = str(name).lower().replace('é', 'e').replace('è', 'e').replace("'", '').strip()
    return re.sub(r'[^a-z0-9]+', '-', cleaned).strip('-')

def _dedupe_preserve_order(items):
    seen = set()
    out = []
    for item in items:
        if item and item not in seen:
            seen.add(item)
            out.append(item)
    return out

MATCHING_BALL_FORM_ALIASES = {
    (128, 'combat-breed'): ['paldea-combat-breed'],
    (128, 'blaze-breed'): ['paldea-blaze-breed'],
    (128, 'aqua-breed'): ['paldea-aqua-breed'],
    (521, 'male'): ['m'],
    (521, 'female'): ['f'],
    (555, 'galar'): ['galar-standard', 'galar-zen'],
    (676, 'pharoah'): ['pharaoh'],
    (718, '10%'): ['10', '10-power-construct'],
    (800, 'dusk-mane'): ['dusk'],
    (800, 'dawn-wings'): ['dawn'],
    (898, 'ice-rider'): ['ice'],
    (898, 'shadow-rider'): ['shadow'],
    (931, 'green'): ['green-plumage'],
    (931, 'blue'): ['blue-plumage'],
    (931, 'yellow'): ['yellow-plumage'],
    (931, 'white'): ['white-plumage'],
    (1017, 'teal-mask'): ['normal'],
    (1017, 'wellspring'): ['wellspring-mask'],
    (1017, 'hearthflame'): ['hearthflame-mask'],
    (1017, 'cornerstone'): ['cornerstone-mask'],
}

MULTI_FORM_EXPANSION_KEYS = {'all', 'both', 'all-drives'}

def load_ball_url_maps(wb):
    """Extracts ball URL <-> ball key mappings from the workbook's Intro sheet."""
    url_to_key = {}
    key_to_url = {}
    intro_sheet = wb['Intro']
    for row in intro_sheet.iter_rows(min_row=1, max_row=100, values_only=True):
        for col in range(len(row) - 1):
            url = get_url(row[col])
            if url:
                name = str(row[col + 1]).replace('"', '').strip()
                if 'ball' in name.lower():
                    key = to_key(name)
                    url_to_key[url] = key
                    key_to_url[key] = url

    url_to_key['https://i.imgur.com/eru43o1.png'] = 'strange_ball'
    key_to_url['strange_ball'] = 'https://i.imgur.com/eru43o1.png'
    url_to_key['https://i.imgur.com/aeqHLEh.png'] = 'cherish_ball'
    key_to_url['cherish_ball'] = 'https://i.imgur.com/aeqHLEh.png'
    return url_to_key, key_to_url

def parse_gen_sheets(wb, url_to_key):
    """Parses all standard generation sheets using strict 3-4 digit Dex ID matching."""
    balls_database = {}
    for sheet_name in wb.sheetnames:
        if sheet_name in ['Intro', 'Vivillon', 'Alcremie']:
            continue
        sheet = wb[sheet_name]
        rows = list(sheet.iter_rows(values_only=True))

        for r in range(0, len(rows), 7):
            if r >= len(rows):
                break
            row_0 = rows[r]
            for col in range(len(row_0) - 1):
                id_val = str(row_0[col] or '').strip()
                if not re.fullmatch(r'\d{3,4}', id_val):
                    continue

                poke_id = int(id_val)
                name_str = str(row_0[col + 1] or '').replace('*', '').strip()
                form = get_form(name_str)
                unique_id = f"{poke_id}_{form}".replace("'", "")

                normal_balls, shiny_balls = [], []
                for offset in [1, 2, 3]:
                    if r + offset < len(rows) and col < len(rows[r + offset]):
                        url = get_url(rows[r + offset][col])
                        if url and url in url_to_key and url_to_key[url] not in normal_balls:
                            normal_balls.append(url_to_key[url])

                for offset in [4, 5, 6]:
                    if r + offset < len(rows) and col < len(rows[r + offset]):
                        url = get_url(rows[r + offset][col])
                        if url and url in url_to_key and url_to_key[url] not in shiny_balls:
                            shiny_balls.append(url_to_key[url])

                if not normal_balls and (
                    (poke_id == 493 and form == 'plates')
                    or (poke_id in (666, 869) and form == 'normal')
                ):
                    continue

                norm_str = ",".join(normal_balls) if normal_balls else "any_ball"
                shin_str = ",".join(shiny_balls) if shiny_balls else "any_ball"
                balls_database[unique_id] = {'normal': norm_str, 'shiny': shin_str}
    return balls_database

def parse_vivillon_sheet(wb, url_to_key):
    """Parses all 20 Vivillon pattern entries; shiny balls mirror normal balls per sheet note."""
    if 'Vivillon' not in wb.sheetnames:
        return {}
    ws = wb['Vivillon']
    rows = list(ws.iter_rows(min_row=1, max_row=min(ws.max_row, 50), values_only=True))
    result = {}
    for r_idx, row in enumerate(rows):
        # Skip title/note rows and image formula rows
        if r_idx == 0 or not row:
            continue
        has_pattern_label = False
        for c_idx in range(1, len(row), 2):
            val = row[c_idx]
            if not isinstance(val, str):
                continue
            text = val.strip()
            if not text or text.startswith('=') or text.upper().startswith('NOTE:'):
                continue
            if '★' in text:
                continue
            has_pattern_label = True
            balls = []
            for offset in (1, 2, 3):
                if r_idx + offset < len(rows) and c_idx < len(rows[r_idx + offset]):
                    url = get_url(rows[r_idx + offset][c_idx])
                    if url and url in url_to_key and url_to_key[url] not in balls:
                        balls.append(url_to_key[url])
            if balls:
                slug = _normalize_sheet_slug(text)
                joined = ",".join(balls)
                result[f"666_{slug}"] = {'normal': joined, 'shiny': joined}
        if has_pattern_label:
            continue
    return result

def parse_alcremie_sheet(wb, url_to_key):
    """Parses all 63 Alcremie (9 creams x 7 sweets) entries plus the ★ Shiny row."""
    if 'Alcremie' not in wb.sheetnames:
        return {}
    ws = wb['Alcremie']
    rows = list(ws.iter_rows(min_row=1, max_row=min(ws.max_row, 60), values_only=True))
    if len(rows) < 4:
        return {}

    sweet_cols = []
    header_row = rows[1]
    for c_idx in range(2, len(header_row)):
        val = header_row[c_idx]
        if isinstance(val, str):
            text = val.strip()
            if text and not text.startswith('='):
                sweet_cols.append((c_idx, _normalize_sheet_slug(text)))

    if not sweet_cols:
        return {}

    shiny_by_sweet = {}
    flavor_rows = []
    for r_idx in range(2, len(rows)):
        row = rows[r_idx]
        if not row or not isinstance(row[0], str):
            continue
        label = row[0].strip()
        if not label or label.startswith('='):
            continue
        if '★' in label or 'shiny' in label.lower():
            for sweet_col, sweet_slug in sweet_cols:
                ball_col = sweet_col - 1
                balls = []
                for offset in (0, 1):
                    if r_idx + offset < len(rows) and ball_col < len(rows[r_idx + offset]):
                        url = get_url(rows[r_idx + offset][ball_col])
                        if url and url in url_to_key:
                            balls.append(url_to_key[url])
                deduped = _dedupe_preserve_order(balls)
                if deduped:
                    shiny_by_sweet[sweet_slug] = ",".join(deduped)
        else:
            flavor_rows.append((r_idx, _normalize_sheet_slug(label)))

    result = {}
    for r_idx, flavor_slug in flavor_rows:
        for sweet_col, sweet_slug in sweet_cols:
            ball_col = sweet_col - 1
            balls = []
            for offset in (0, 1):
                if r_idx + offset < len(rows) and ball_col < len(rows[r_idx + offset]):
                    url = get_url(rows[r_idx + offset][ball_col])
                    if url and url in url_to_key:
                        balls.append(url_to_key[url])
            deduped = _dedupe_preserve_order(balls)
            norm_str = ",".join(deduped) if deduped else "any_ball"
            shin_str = shiny_by_sweet.get(sweet_slug, norm_str)
            result[f"869_{flavor_slug}-{sweet_slug}"] = {
                'normal': norm_str,
                'shiny': shin_str,
            }
    return result

def parse_matching_balls_workbook(excel_path):
    """Loads and parses all matching Pokéball sheets (Gen 1–9, Vivillon, Alcremie)."""
    wb = openpyxl.load_workbook(excel_path, data_only=False)
    url_to_key, key_to_url = load_ball_url_maps(wb)
    balls_database = parse_gen_sheets(wb, url_to_key)
    balls_database.update(parse_vivillon_sheet(wb, url_to_key))
    balls_database.update(parse_alcremie_sheet(wb, url_to_key))
    return balls_database, key_to_url

def normalize_and_expand_matching_balls(raw_balls, forms_by_pid, type_ball_mapping=None):
    """Aligns parsed matching ball keys to `forms.name`, expands multi-form entries, and prunes orphans."""
    if type_ball_mapping is None:
        type_ball_mapping = TYPE_BALL_MAPPING

    normalized = {}
    multi_defaults = {}
    normal_sources = {}
    gender_overrides = {}

    # 1. Apply aliases, capture multi-form defaults & base normal sources
    for uid, data in raw_balls.items():
        if '_' not in uid:
            continue
        pid_str, form_key = uid.split('_', 1)
        if not pid_str.isdigit():
            continue
        pid = int(pid_str)
        norm_val = data.get('normal') or 'any_ball'
        shin_val = data.get('shiny') or 'any_ball'
        entry = {'normal': norm_val, 'shiny': shin_val}

        if form_key == 'normal' and norm_val != 'any_ball':
            normal_sources[pid] = entry

        if form_key in MULTI_FORM_EXPANSION_KEYS:
            if norm_val != 'any_ball':
                multi_defaults[pid] = entry
            continue

        target_forms = MATCHING_BALL_FORM_ALIASES.get((pid, form_key), [form_key])
        valid_forms = forms_by_pid.get(pid, set())
        for target_form in target_forms:
            target_uid = f"{pid}_{target_form}"
            if target_form in valid_forms:
                normalized[target_uid] = dict(entry)
            elif (pid, form_key) in MATCHING_BALL_FORM_ALIASES and target_form in ('m', 'f') and norm_val != 'any_ball':
                gender_overrides[target_uid] = dict(entry)

    # 2. Hardcoded type-based ball mappings for Arceus (#493) and Silvally (#773)
    for poke_id in (493, 773):
        valid_forms = forms_by_pid.get(poke_id, set())
        if not valid_forms:
            continue
        for type_name, ball_key in type_ball_mapping.items():
            entry = {'normal': ball_key, 'shiny': ball_key}
            if type_name in valid_forms:
                normalized[f"{poke_id}_{type_name}"] = dict(entry)
            if type_name == 'normal':
                normal_sources[poke_id] = dict(entry)

    # 3. Ensure every known form has a valid entry (handling base/non-normal, power-construct, gmax, vc_glitch)
    first_valid_by_pid = {}
    for uid in sorted(normalized.keys()):
        pid = int(uid.split('_', 1)[0])
        if pid not in first_valid_by_pid and normalized[uid]['normal'] != 'any_ball':
            first_valid_by_pid[pid] = normalized[uid]
    for uid in sorted(gender_overrides.keys()):
        pid = int(uid.split('_', 1)[0])
        if pid not in first_valid_by_pid and gender_overrides[uid]['normal'] != 'any_ball':
            first_valid_by_pid[pid] = gender_overrides[uid]

    for pid, form_names in forms_by_pid.items():
        for form_name in form_names:
            uid = f"{pid}_{form_name}"
            if uid in normalized and normalized[uid]['normal'] != 'any_ball':
                continue
            fallback = (
                multi_defaults.get(pid)
                or normal_sources.get(pid)
                or first_valid_by_pid.get(pid)
            )
            if fallback:
                normalized[uid] = dict(fallback)
            else:
                normalized[uid] = {'normal': 'any_ball', 'shiny': 'any_ball'}

    # 4. Keep genuine Excel gender overrides (e.g. 521_m / 521_f)
    for uid, entry in gender_overrides.items():
        normalized[uid] = dict(entry)

    return normalized

def scrape_pokewiki_marks(html_path):
    if not os.path.exists(html_path): return {}
    with open(html_path, 'r', encoding='utf-8') as f:
        soup = BeautifulSoup(f, 'html.parser')

    pw_marks = {}
    tables = soup.find_all('table', class_=re.compile('jquery-tablesorter'))
    for table in tables:
        tbody = table.find('tbody')
        if not tbody: continue
        for tr in tbody.find_all('tr'):
            tds = tr.find_all('td')
            if len(tds) < 5: continue
            
            name_de = tds[1].get_text(separator=' ').strip()
            title_de = tds[2].get_text(separator=' ').strip()
            desc_de = tds[3].get_text(separator='\n').strip()
            location_de = tds[4].get_text(separator='\n').strip()
            location_de = re.sub(r'\n+', '\n', location_de)

            en_id = MARK_DE_TO_EN_ID.get(name_de)
            if en_id:
                pw_marks[en_id] = {
                    "name_de": name_de,
                    "desc_de": desc_de,
                    "title_de": title_de,
                    "location_de": location_de
                }
    return pw_marks

def extract_original_image_url(srcset):
    if not srcset: return ""
    try:
        first_url = srcset.split(' ')[0]
        original_url = first_url.replace('/thumb', '')
        original_url = '/'.join(original_url.split('/')[:-1])
        return original_url
    except:
        return ""

def scrape_pokewiki_ribbons(html_path):
    if not os.path.exists(html_path): return {}
    with open(html_path, 'r', encoding='utf-8') as f:
        soup = BeautifulSoup(f, 'html.parser')

    pw_db = {}
    for band_div in soup.find_all('div', class_='band'):
        try:
            name_en_tag = band_div.find('span', lang='en')
            if not name_en_tag: continue
            name_en = name_en_tag.text.strip()
            r_id = name_en.lower().replace(' ', '-').replace('_', '-').replace("'", "")

            name_de_tag = band_div.find('div', class_='name')
            name_de = name_de_tag.text.strip() if name_de_tag else name_en
            img_url_pw = ""
            if name_de_tag:
                img_tag = name_de_tag.find('img')
                if img_tag:
                    img_url_pw = extract_original_image_url(img_tag.get('srcset', ''))
                    if not img_url_pw: img_url_pw = img_tag.get('src', '')
                    if img_url_pw.startswith('/'): img_url_pw = 'https://www.pokewiki.de' + img_url_pw

            desc_tags = band_div.find_all('div', class_=re.compile(r'desc text'))
            desc_de = desc_tags[-1].get_text(separator='\n').strip() if desc_tags else "Keine Beschreibung verfügbar."
            title_tag = band_div.find('div', class_=re.compile(r'title-text title'))
            title_de = title_tag.text.strip() if title_tag else ""

            places = []
            for place_div in band_div.find_all('div', class_=re.compile(r'place text')):
                place_text = place_div.get_text(separator=' | ').strip()
                if place_text and place_text not in places:
                    places.append(place_text)
            location_de = "\n".join(places)

            pw_db[r_id] = {
                "name_de": name_de,
                "desc_de": desc_de,
                "title_de": title_de,
                "location_de": location_de,
                "image_url": img_url_pw
            }
        except Exception: pass
    return pw_db

def _normalize_ribbon_i18n_map(raw_map):
    """Normalize a ribbons.json names/descs dict to lowercase BCP-47 keys."""
    normalized = {}
    if not isinstance(raw_map, dict):
        return normalized
    for key, val in raw_map.items():
        if not isinstance(val, str):
            continue
        cleaned = val.strip()
        if not cleaned:
            continue
        norm_key = str(key).strip().lower().replace("_", "-")
        if norm_key:
            normalized[norm_key] = cleaned
    if "es" not in normalized:
        if "es-es" in normalized:
            normalized["es"] = normalized["es-es"]
        elif "es-419" in normalized:
            normalized["es"] = normalized["es-419"]
    return normalized


def parse_ribbons_json(json_path):
    """Parses a Ribbons.Guide ribbons.json file into normalized SQLite-ready dicts."""
    with open(json_path, 'r', encoding='utf-8') as f:
        ribbons_data = json.load(f)

    formatted_ribbons = {}
    for r_id, r_info in ribbons_data.items():
        avail = r_info.get('available', [])
        if not isinstance(avail, list):
            avail = []
        names_map = _normalize_ribbon_i18n_map(r_info.get('names'))
        descs_map = _normalize_ribbon_i18n_map(r_info.get('descs'))
        titles_map = _normalize_ribbon_i18n_map(r_info.get('titles'))

        name_en = names_map.get('en') or r_info.get('name') or r_id.replace('-', ' ').title()
        name_de = names_map.get('de') or ""
        desc_en = descs_map.get('en') or r_info.get('description') or ""
        desc_de = descs_map.get('de') or ""
        title_de = titles_map.get('de') or ""

        if name_en and 'en' not in names_map:
            names_map['en'] = name_en
        if name_de and 'de' not in names_map:
            names_map['de'] = name_de
        if desc_en and 'en' not in descs_map:
            descs_map['en'] = desc_en
        if desc_de and 'de' not in descs_map:
            descs_map['de'] = desc_de

        formatted_ribbons[r_id] = {
            "is_mark": 1 if r_info.get('isMark') else 0,
            "min_gen": r_info.get('gen', r_info.get('generation', 3)),
            "name_en": name_en,
            "name_de": name_de,
            "desc_en": desc_en,
            "desc_de": desc_de,
            "title_de": title_de,
            "names_json": json.dumps(names_map, ensure_ascii=False, sort_keys=True),
            "descs_json": json.dumps(descs_map, ensure_ascii=False, sort_keys=True),
            "available_games": ",".join([str(x) for x in avail])
        }
    return formatted_ribbons


def merge_ribbon_metadata(rg_info, pw_info):
    """Merges Ribbons.Guide (GPL-3.0) metadata with PokéWiki fallbacks.

    Prioritizes Ribbons.Guide for name_de, desc_de, and title_de, falling back
    to PokéWiki only for missing fields and location_de.
    """
    pw_info = pw_info or {}
    name_en = rg_info['name_en']
    name_de = rg_info.get("name_de") or pw_info.get("name_de") or name_en
    desc_en = rg_info['desc_en']
    desc_de = rg_info.get("desc_de") or pw_info.get("desc_de") or desc_en
    title_de = rg_info.get("title_de") or pw_info.get("title_de") or ""
    location_de = pw_info.get("location_de", "")

    names_map = json.loads(rg_info.get("names_json") or "{}")
    descs_map = json.loads(rg_info.get("descs_json") or "{}")
    if name_en:
        names_map.setdefault("en", name_en)
    if name_de:
        names_map.setdefault("de", name_de)
    if desc_en:
        descs_map.setdefault("en", desc_en)
    if desc_de:
        descs_map.setdefault("de", desc_de)

    return {
        "name_en": name_en,
        "name_de": name_de,
        "desc_en": desc_en,
        "desc_de": desc_de,
        "title_de": title_de,
        "location_de": location_de,
        "names_json": json.dumps(names_map, ensure_ascii=False, sort_keys=True),
        "descs_json": json.dumps(descs_map, ensure_ascii=False, sort_keys=True),
    }


def get_ribbons_from_submodule():
    submodule_json = BASE_DIR / "ribbons_guide" / "data" / "ribbons.json"
    if not submodule_json.exists():
        return {}
    try:
        return parse_ribbons_json(submodule_json)
    except Exception as e:
        print(f"Warnung: ribbons.json konnte nicht geladen werden: {e}")
        return {}


def load_gifts_fallback(path=None):
    """Loads factual gift Pokémon fallback entries (no third-party wiki prose)."""
    target = Path(path) if path else Path(CUSTOM_GIFTS_FALLBACK_PATH)
    if not target.exists():
        return []
    try:
        with open(target, 'r', encoding='utf-8') as f:
            data = json.load(f)
        return data if isinstance(data, list) else []
    except Exception as e:
        print(f"Warnung: Fallback-Geschenke konnten nicht geladen werden ({target}): {e}")
        return []


def load_trades_fallback(path=None):
    """Loads factual in-game trade fallback entries (no third-party wiki prose)."""
    target = Path(path) if path else Path(CUSTOM_TRADES_FALLBACK_PATH)
    if not target.exists():
        return []
    try:
        with open(target, 'r', encoding='utf-8') as f:
            data = json.load(f)
        return data if isinstance(data, list) else []
    except Exception as e:
        print(f"Warnung: Fallback-Tausche konnten nicht geladen werden ({target}): {e}")
        return []


def _clean_bulbapedia_cell(cell):
    return re.sub(r'\s+', ' ', cell.get_text(separator=' ', strip=True)).strip()


def _resolve_bulbapedia_gift_pokemon_id(raw_name):
    cleaned = re.sub(r'\s+', ' ', raw_name).strip()
    pid = get_id_by_name(cleaned)
    if pid != -1:
        return pid, ''
    lower = cleaned.lower()
    for prefix, inferred_form in (
        ('partner ', 'starter'),
        ('alolan ', 'alola'),
        ('galarian ', 'galar'),
        ('hisuian ', 'hisui'),
        ('paldean ', 'paldea'),
    ):
        if lower.startswith(prefix):
            stripped = cleaned[len(prefix):].strip()
            pid = get_id_by_name(stripped)
            if pid != -1:
                return pid, inferred_form
    return -1, ''


def scrape_bulbapedia_gifts(html_path):
    print(f"-> Scrape Bulbapedia Geschenke aus: {html_path}")
    if not os.path.exists(html_path): return []

    from special_shiny_locks import normalize_gift_entry

    with open(html_path, 'r', encoding='utf-8') as f:
        soup = BeautifulSoup(f, 'html.parser')

    gifts = []
    current_game = "Unknown"

    for tag in soup.find_all(['h2', 'h3', 'h4', 'table']):
        if tag.name in ['h2', 'h3', 'h4']:
            headline = tag.find('span', class_='mw-headline')
            if headline:
                text = re.sub(r'\s+', ' ', headline.text).strip()
                if text in ["In animation", "In the manga", "Related articles", "In the anime", "In the TCG"]:
                    break

                if text.startswith("In Pokémon Stadium"):
                    current_game = "Unknown"
                    continue

                if "Generation I" in text and "II" not in text and "III" not in text:
                    current_game = "Rot/Blau/Gelb"
                elif "Generation II" in text and "III" not in text:
                    current_game = "Gold/Silber/Kristall"
                elif "Generation" in text:
                    current_game = "Unknown"
                else:
                    current_game = text
                    
        elif tag.name == 'table' and 'roundy' in tag.get('class', []):
            if "Unknown" in current_game: continue
            
            last_loc = "Unbekannt"
            last_level = 5
            last_notes = ""
            
            for row in tag.find_all('tr'):
                tds = row.find_all(['td', 'th'])
                if not tds or len(tds) < 2: continue
                
                try:
                    poke_a = None
                    pid = -1
                    inferred_form = ''
                    for cell in tds[:3]:
                        links = cell.find_all('a')
                        for a in links:
                            cand_pid, cand_form = _resolve_bulbapedia_gift_pokemon_id(a.get_text(separator=' ', strip=True))
                            if cand_pid != -1:
                                poke_a = a
                                pid = cand_pid
                                inferred_form = cand_form
                                break
                        if poke_a: break
                        
                    if not poke_a or pid == -1: continue

                    level_cell_text = _clean_bulbapedia_cell(tds[-2]) if len(tds) >= 2 else ''
                    if len(tds) >= 5 and re.search(r'\d', level_cell_text):
                        last_loc = _clean_bulbapedia_cell(tds[-3])
                        level_match = re.search(r'\d+', level_cell_text)
                        last_level = int(level_match.group()) if level_match else 5
                        last_notes = _clean_bulbapedia_cell(tds[-1])
                    elif len(tds) >= 3:
                        note_candidate = _clean_bulbapedia_cell(tds[-1])
                        if note_candidate and note_candidate.lower() != poke_a.get_text(separator=' ', strip=True).lower():
                            last_notes = note_candidate

                    form = inferred_form or 'normal'
                    n_lower = last_notes.lower()
                    if not inferred_form:
                        if 'alolan' in n_lower: form = 'alola'
                        elif 'galarian' in n_lower: form = 'galar'
                        elif 'hisuian' in n_lower: form = 'hisui'
                        elif 'paldean' in n_lower: form = 'paldea'
                        elif 'totem-like' in n_lower or 'totem sticker' in n_lower: form = 'totem'

                    entry = {
                        "pokemon_id": pid,
                        "given_pokemon_id": -1,
                        "obtain_type": "gift",
                        "game_version": current_game,
                        "location": last_loc,
                        "npc_name": "",
                        "nickname": "",
                        "ot_name": "Spieler",
                        "level": last_level,
                        "nature": "Zufall",
                        "ability": "Standard",
                        "item": "",
                        "is_n_pokemon": 0,
                        "notes": last_notes,
                        "form": form
                    }
                    gifts.append(normalize_gift_entry(entry))
                except Exception:
                    pass
                    
    print(f"-> {len(gifts)} Geschenke von Bulbapedia geladen.")
    return gifts

def scrape_wikis_trades_and_gifts(html_path, obtain_type="trade"):
    print(f"-> Scrape Wiki Daten ({obtain_type}): {html_path}")
    if not os.path.exists(html_path): return []

    with open(html_path, 'r', encoding='utf-8') as f:
        soup = BeautifulSoup(f, 'html.parser')

    results = []
    tables = soup.find_all('table', class_=re.compile(r'roundtable|lastisroundtable|roundy'))
    
    for table in tables:
        header = table.find_previous(['h2', 'h3', 'h4'])
        game_version = header.text.strip().replace('[edit]', '') if header else "Unknown"
        
        gv_lower = game_version.lower()
        if "unused" in gv_lower or "debug" in gv_lower or "test" in gv_lower or game_version in ["In animation", "In the manga", "Related articles", "In the anime"]:
            continue

        if "generation i" in gv_lower or "1. generation" in gv_lower:
            game_version = "Rot/Blau/Gelb"
        elif "generation ii" in gv_lower or "2. generation" in gv_lower:
            game_version = "Gold/Silber/Kristall"
            
        last_loc = "Unknown"
        for row in table.find_all('tr'):
            tds = row.find_all('td')
            if not tds: continue
            
            row_text = row.get_text(separator=' | ', strip=True)
            rt_lower = row_text.lower()
            
            if "unused" in rt_lower or "debug" in rt_lower or "beta" in rt_lower or "test trade" in rt_lower:
                continue

            try:
                poke_ids_in_row = []
                for td in tds:
                    for a in td.find_all('a'):
                        txt = a.text.strip()
                        pid = get_id_by_name(txt)
                        if pid == -1 and a.get('title'): pid = get_id_by_name(a['title'].strip())
                        if pid != -1 and pid not in poke_ids_in_row:
                            poke_ids_in_row.append(pid)
                
                if not poke_ids_in_row: continue
                
                loc = tds[0].text.strip()[:50] if len(tds) >= 3 else last_loc
                last_loc = loc
                
                given_id = -1
                received_id = poke_ids_in_row[0]
                
                if obtain_type == "trade" and len(poke_ids_in_row) >= 2:
                    given_id = poke_ids_in_row[0]
                    received_id = poke_ids_in_row[1]
                
                is_n = 1 if " N " in row_text or "N's" in row_text else 0
                form = 'normal'
                if 'alola' in rt_lower or 'alolan' in rt_lower: form = 'alola'
                elif 'galar' in rt_lower or 'galarian' in rt_lower: form = 'galar'
                elif 'hisui' in rt_lower or 'hisuian' in rt_lower: form = 'hisui'
                elif 'paldea' in rt_lower or 'paldean' in rt_lower: form = 'paldea'
                
                gv_norm = gv_lower.replace("’", "'")
                if obtain_type == "trade" and ("let's go" in gv_norm or "lets go" in gv_norm): form = 'alola'

                results.append({
                    "pokemon_id": received_id,
                    "given_pokemon_id": given_id,
                    "obtain_type": obtain_type,
                    "game_version": game_version,
                    "location": loc,
                    "npc_name": "", 
                    "nickname": "",
                    "ot_name": "N" if is_n else "",
                    "level": 0,
                    "nature": "Festgelegt",
                    "ability": "Standard",
                    "item": "",
                    "is_n_pokemon": is_n,
                    "notes": row_text[:200],
                    "form": form
                })
            except Exception: pass
    return results

def scrape_pokewiki_ns_pokemon(html_path):
    print(f"-> Scrape N's Pokémon aus: {html_path}")
    if not os.path.exists(html_path): return []

    with open(html_path, 'r', encoding='utf-8') as f:
        soup = BeautifulSoup(f, 'html.parser')

    results = []
    for event_div in soup.find_all('div', class_='event-pokemon'):
        try:
            name_tag = event_div.find('div', class_='name').find('a')
            if not name_tag: continue
            
            poke_id = get_id_by_name(name_tag.text.strip())
            if poke_id == -1: continue

            general_data = event_div.find('div', class_=re.compile(r'general data'))
            level = 0
            nature = "Unbekannt"
            ability = "Unbekannt"
            location = "Unbekannt"

            if general_data:
                divs = general_data.find_all('div')
                for i in range(len(divs)):
                    text = divs[i].text.strip()
                    if text == 'Level:':
                        level_str = divs[i+1].text.strip()
                        level_match = re.search(r'\d+', level_str)
                        level = int(level_match.group()) if level_match else 0
                    elif text == 'Wesen:':
                        nature = divs[i+1].text.strip()
                    elif text == 'Fähigkeit:':
                        ability = divs[i+1].text.strip()
                    elif text == 'Begegnung:':
                        location = divs[i+1].text.strip()

            results.append({
                "pokemon_id": poke_id,
                "given_pokemon_id": -1,
                "obtain_type": "gift", 
                "game_version": "Schwarz 2 / Weiß 2",
                "location": location,
                "npc_name": "N",
                "nickname": "",
                "ot_name": "N",
                "level": level,
                "nature": nature,
                "ability": ability,
                "item": "",
                "is_n_pokemon": 1,
                "notes": "Schimmert beim Kampfeinsatz grün auf.",
                "form": "normal"
            })
        except Exception:
            pass
            
    return results

def scrape_shiny_locks(html_path, cur=None):
    """Parses local PokéWiki reference HTML and extracts global locks, edition locks, and trade locks.

    Populates the SQLite `shiny_locks` table.
    """
    print(f"-> Scrape detaillierte Shiny-Sperren aus: {html_path}")
    if not os.path.exists(html_path):
        print(f"WARNUNG: HTML-Datei für Shiny-Sperren nicht gefunden: {html_path}")
        return []

    with open(html_path, 'r', encoding='utf-8') as f:
        soup = BeautifulSoup(f, 'html.parser')

    heading = soup.find(
        id=re.compile(
            r'Pok\.C3\.A9mon\.2C_die_niemals_schillernd_sind|niemals_schillernd|Shiny-Sperre',
            re.IGNORECASE,
        )
    )
    if not heading:
        for h in soup.find_all(['h2', 'h3', 'span']):
            if 'niemals schillernd' in h.text.lower():
                heading = h
                break

    if not heading:
        print("WARNUNG: Überschrift für Shiny-Locks nicht gefunden.")
        return []

    parent = heading.find_parent(['h2', 'h3']) or heading
    if parent.parent and 'mw-heading' in (parent.parent.get('class') or []):
        parent = parent.parent
    curr = parent.next_sibling
    tables = []
    while curr:
        curr_name = getattr(curr, 'name', None)
        if curr_name in ('h2', 'h3') or (
            curr_name == 'div' and 'mw-heading' in (curr.get('class') or [])
        ):
            break
        if curr_name == 'table':
            tables.append(curr)
        elif hasattr(curr, 'find_all'):
            tables.extend(curr.find_all('table'))
        curr = curr.next_sibling

    locks = []

    name_map = {}
    target_cur = cur
    db_conn = None
    if target_cur is None and DB_ASSETS_PATH.exists():
        try:
            db_conn = sqlite3.connect(str(DB_ASSETS_PATH))
            target_cur = db_conn.cursor()
        except Exception:
            pass

    if target_cur:
        try:
            for pid, nde, nen in target_cur.execute("SELECT id, name_de, name_en FROM pokemon").fetchall():
                if nde: name_map[nde.lower().strip()] = pid
                if nen: name_map[nen.lower().strip()] = pid
        except Exception as e:
            print(f"Hinweis beim Laden der Pokémon-Namen für Shiny-Locks: {e}")

    def get_id_by_name(name):
        if not name: return -1
        clean = name.strip().lower()
        if clean in name_map: return name_map[clean]
        for part in [clean.split(' ')[0], clean.split('-')[-1], clean.split('(')[0].strip()]:
            if part in name_map: return name_map[part]
        return -1

    # Table 1: Global Locks (PokéWiki Tabelle der Pokémon, die generell niemals schillernd sind)
    if len(tables) > 1:
        for row in tables[1].find_all('tr'):
            for a in row.find_all('a'):
                t = a.get('title')
                if t and not a.find('img'):
                    pid = get_id_by_name(t)
                    text = a.text.strip()
                    form = 'normal'
                    if 'Ash' in text: form = 'ash'
                    elif 'Blutmond' in text: form = 'bloodmoon'
                    elif 'Ewigblütler' in text: form = 'eternal'
                    if pid != -1:
                        locks.append({
                            'pokemon_id': pid,
                            'pokemon_name': t,
                            'form_name': form,
                            'game_version': 'all',
                            'lock_type': 'global',
                            'notes': f'Globaler Shiny-Lock: {text} ist niemals schillernd erhältlich.'
                        })

        for cap_f in ['original-cap', 'hoenn-cap', 'sinnoh-cap', 'unova-cap', 'kalos-cap', 'alola-cap', 'world-cap']:
            locks.append({
                'pokemon_id': 25,
                'pokemon_name': 'Pikachu',
                'form_name': cap_f,
                'game_version': 'all',
                'lock_type': 'global',
                'notes': f'Globaler Shiny-Lock: Pikachu mit Kappe ({cap_f}) ist niemals schillernd erhältlich.'
            })
        locks.append({
            'pokemon_id': 25,
            'pokemon_name': 'Pikachu',
            'form_name': 'partner-cap',
            'game_version': 'Schwert / Schild',
            'lock_type': 'edition',
            'notes': 'Partner-Kappe Pikachu ist in Schwert/Schild schillernd gesperrt (nur in USUM schillernd erhältlich).'
        })

    # Table 0: Edition Locks (Editionsabhängige Sperren)
    if len(tables) > 0:
        for row in tables[0].find_all('tr')[1:]:
            cols = row.find_all('td')
            if len(cols) < 2: continue
            ed_text = cols[-2].text.strip()
            poke_col = cols[-1]
            for a in poke_col.find_all('a'):
                t = a.get('title')
                if t and not a.find('img'):
                    pid = get_id_by_name(t)
                    text = a.text.strip()
                    form = 'normal'
                    if 'Cosplay' in text:
                        for cform in ['cosplay', 'rock-star', 'belle', 'pop-star', 'phd', 'libre']:
                            locks.append({
                                'pokemon_id': 25,
                                'pokemon_name': 'Pikachu',
                                'form_name': cform,
                                'game_version': 'all',
                                'lock_type': 'global',
                                'notes': f'Globaler Shiny-Lock: Cosplay-Pikachu ({cform}) ist niemals schillernd erhältlich.'
                            })
                        continue
                    elif 'Strubbelohr' in text: form = 'spiky-eared'
                    elif 'Blutmond' in text: form = 'bloodmoon'
                    if pid != -1:
                        if 'LGPLGE' in ed_text and pid in (25, 133):
                            locks.append({
                                'pokemon_id': pid,
                                'pokemon_name': t,
                                'form_name': 'starter',
                                'game_version': 'all',
                                'lock_type': 'global',
                                'notes': f"Globaler Shiny-Lock: Starter-{t} (Let's Go) ist niemals schillernd erhältlich."
                            })
                        locks.append({
                            'pokemon_id': pid,
                            'pokemon_name': t,
                            'form_name': form,
                            'game_version': ed_text,
                            'lock_type': 'edition',
                            'notes': f'Editions-Lock in {ed_text}.'
                        })

    # In-Game Trades aus special_obtainable
    if cur:
        try:
            trade_rows = cur.execute("SELECT id, pokemon_id, game_version, form, location, npc_name FROM special_obtainable WHERE obtain_type = 'trade'").fetchall()
            for s_id, pid, gv, form, loc, npc in trade_rows:
                gv_str = gv or 'all'
                if "let's go" not in gv_str.lower():
                    locks.append({
                        'pokemon_id': pid,
                        'pokemon_name': '',
                        'form_name': form or 'normal',
                        'game_version': gv_str,
                        'lock_type': 'trade',
                        'notes': f'In-Game Tausch mit festen DVs ({gv_str}, {loc}, NPC: {npc})'
                    })
        except Exception as e:
            print(f"Hinweis beim Auslesen von Tausch-Locks: {e}")

    # Deduplizieren und in SQLite speichern
    if cur:
        cur.execute("DELETE FROM shiny_locks")
        seen_keys = set()
        for lock in locks:
            key = (lock['pokemon_id'], lock['form_name'], lock['game_version'])
            if key in seen_keys: continue
            seen_keys.add(key)
            cur.execute('''INSERT INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes)
                           VALUES (?, ?, ?, ?, ?)''',
                        (lock['pokemon_id'], lock['form_name'], lock['game_version'], lock['lock_type'], lock['notes']))

    if cur:
        print(f"-> {len(seen_keys)} Shiny-Sperren in SQLite gespeichert.")

    if db_conn:
        try:
            db_conn.close()
        except Exception:
            pass

    return locks
        
def scrape_gender_differences(pokewiki_path, bulbapedia_path, cur):
    print("-> Scrape Geschlechtsunterschiede aus PokéWiki & Bulbapedia...")
    has_pokewiki = bool(pokewiki_path) and os.path.exists(pokewiki_path)
    has_bulbapedia = bool(bulbapedia_path) and os.path.exists(bulbapedia_path)
    if not has_pokewiki and not has_bulbapedia:
        print(f"WARNUNG: HTML-Dateien für Geschlechtsunterschiede nicht gefunden: {pokewiki_path}, {bulbapedia_path}")
        return []

    de_to_id = {
        row[0].lower(): row[1]
        for row in cur.execute("SELECT name_de, id FROM pokemon").fetchall()
    }

    # 1. Bulbapedia (Englisch, optional falls in CI nicht erreichbar)
    bulba = {}
    if has_bulbapedia:
        with open(bulbapedia_path, "r", encoding="utf-8") as f:
            soup_b = BeautifulSoup(f.read(), "html.parser")

        for t in soup_b.find_all("table"):
            rows = t.find_all("tr")
            for i, r in enumerate(rows):
                cells = r.find_all(["td", "th"])
                if len(cells) >= 2:
                    txt0 = cells[0].get_text(strip=True)
                    # 4-stellige Pokédex-Nummer filtert Hauptspiele und schließt Anime-Tabellen aus
                    if re.match(r"^\d{4}$", txt0):
                        pid = int(txt0)
                        desc = ""
                        if i + 1 < len(rows):
                            next_cells = rows[i + 1].find_all(["td", "th"])
                            if len(next_cells) == 1 or (
                                len(next_cells) >= 1 and "colspan" in next_cells[0].attrs
                            ):
                                desc = next_cells[0].get_text(separator=" ", strip=True)
                        bulba[pid] = desc
    else:
        print("-> Hinweis: Bulbapedia-HTML für Geschlechtsunterschiede fehlt; nutze PokéWiki allein.")

    # 2. PokéWiki (Deutsch)
    wiki = {}
    if has_pokewiki:
        with open(pokewiki_path, "r", encoding="utf-8") as f:
            soup_p = BeautifulSoup(f.read(), "html.parser")

        for t in soup_p.find_all("table"):
            for r in t.find_all("tr")[1:]:
                cells = r.find_all(["td", "th"])
                if len(cells) >= 4:
                    name_raw = cells[0].get_text(strip=True)
                    norm_name = name_raw.lower()
                    if norm_name in de_to_id:
                        pid = de_to_id[norm_name]
                        desc_de = cells[3].get_text(separator=" ", strip=True)
                        if len(cells) >= 5:
                            note = cells[4].get_text(separator=" ", strip=True)
                            if note:
                                desc_de += f"\n\nHinweis: {note}"
                        wiki[pid] = desc_de

    all_pids = sorted(set(bulba.keys()) | set(wiki.keys()))
    results = []
    for pid in all_pids:
        desc_de = wiki.get(pid, "")
        desc_en = bulba.get(pid, "")
        results.append((pid, desc_de, desc_en))

    print(f"-> {len(results)} Pokémon mit Geschlechtsunterschieden erfolgreich eingelesen.")
    return results

def main():
    """Compiles the complete pokedex.sqlite SQLite database from raw sources.

    Creates schemas, runs HTML scrapers, parses Excel legal Pokéballs,
    inserts Pokémon entities, forms, ribbons, marks, moves, abilities,
    and builds required indexes.
    """
    DB_ASSETS_PATH.parent.mkdir(parents=True, exist_ok=True)

    if DB_ASSETS_PATH.exists():
        DB_ASSETS_PATH.unlink()

    conn = sqlite3.connect(str(DB_ASSETS_PATH))
    c = conn.cursor()

    print("Erstelle Tabellen...")
    c.executescript('''
        CREATE TABLE IF NOT EXISTS pokemon (
            id INTEGER PRIMARY KEY,
            name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT,
            name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT,
            has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER,
            evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER,
            catch_rate_tags TEXT
        );
        CREATE TABLE IF NOT EXISTS forms (
            id INTEGER PRIMARY KEY AUTOINCREMENT, pokemon_id INTEGER, name TEXT,
            form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT,
            forced_tera_type TEXT, past_types TEXT
        );
        CREATE TABLE IF NOT EXISTS ribbons (
            id TEXT PRIMARY KEY, name_en TEXT, name_de TEXT, desc_en TEXT, desc_de TEXT,
            title_de TEXT, location_de TEXT, image_url TEXT, is_mark INTEGER, min_gen INTEGER,
            available_games TEXT, names_json TEXT, descs_json TEXT
        );
        CREATE TABLE IF NOT EXISTS encounters (
            pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT
        );
        CREATE TABLE IF NOT EXISTS evolutions (
            chain_id INTEGER PRIMARY KEY, chain_json TEXT
        );
        CREATE TABLE IF NOT EXISTS dex_orders (
            dex_name TEXT, pokemon_id INTEGER, order_index INTEGER
        );
        CREATE TABLE IF NOT EXISTS special_dexes (
            dex_name TEXT, pokemon_id INTEGER
        );
        CREATE TABLE IF NOT EXISTS ball_urls (
            ball_name TEXT PRIMARY KEY, image_url TEXT
        );
        CREATE TABLE IF NOT EXISTS matching_balls (
            unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT
        );
        CREATE TABLE IF NOT EXISTS gen1_base_stats (
            id INTEGER PRIMARY KEY, hp INTEGER, atk INTEGER, def INTEGER, spc INTEGER, spe INTEGER
        );
        CREATE TABLE IF NOT EXISTS gen12_pre_evolutions (
            id INTEGER PRIMARY KEY, pre_id INTEGER, req TEXT
        );
        CREATE TABLE IF NOT EXISTS default_levels (
            pokemon_id INTEGER PRIMARY KEY, default_level INTEGER
        );
        CREATE TABLE IF NOT EXISTS shiny_categories (
            pokemon_id INTEGER, category TEXT
        );
        CREATE TABLE IF NOT EXISTS abilities (
            id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, desc_de TEXT, desc_en TEXT
        );
        CREATE TABLE IF NOT EXISTS pokemon_abilities (
            pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER
        );
        CREATE TABLE IF NOT EXISTS moves (
            id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, type TEXT, power INTEGER, 
            accuracy INTEGER, pp INTEGER, damage_class TEXT, desc_de TEXT, desc_en TEXT
        );
        CREATE TABLE IF NOT EXISTS pokemon_moves (
            pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT
        );
                CREATE TABLE IF NOT EXISTS gender_differences (
            pokemon_id INTEGER PRIMARY KEY,
            difference_de TEXT,
            difference_en TEXT
        );
        CREATE TABLE IF NOT EXISTS special_obtainable (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            pokemon_id INTEGER,
            given_pokemon_id INTEGER,
            obtain_type TEXT,
            game_version TEXT,
            location TEXT,
            npc_name TEXT,
            nickname TEXT,
            ot_name TEXT,
            level INTEGER,
            level_max INTEGER DEFAULT 0,
            regular_evo_level INTEGER DEFAULT 0,
            method TEXT DEFAULT '',
            category TEXT DEFAULT '',
            nature TEXT,
            ability TEXT,
            item TEXT,
            is_n_pokemon INTEGER DEFAULT 0,
            is_shiny_locked INTEGER DEFAULT 0,
            is_guaranteed_shiny INTEGER DEFAULT 0,
            notes TEXT,
            form TEXT DEFAULT 'normal'
        );
        CREATE TABLE IF NOT EXISTS shiny_locks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            pokemon_id INTEGER NOT NULL,
            form_name TEXT NOT NULL DEFAULT 'normal',
            game_version TEXT NOT NULL DEFAULT 'all',
            lock_type TEXT,
            notes TEXT,
            UNIQUE(pokemon_id, form_name, game_version)
        );
    ''')

    print("\nSchreibe Gen 1 Base Stats und Gen 1/2 Pre-Evolutions in die DB...")
    for poke_id, stats in GEN1_BASE_STATS.items():
        c.execute('INSERT INTO gen1_base_stats VALUES (?, ?, ?, ?, ?, ?)', (poke_id, stats[0], stats[1], stats[2], stats[3], stats[4]))

    for poke_id, data in GEN12_PRE_EVOLUTIONS.items():
        c.execute('INSERT INTO gen12_pre_evolutions VALUES (?, ?, ?)', (poke_id, data['pre'], data['req']))

    for pid, lvl in DEFAULT_LEVELS.items():
        c.execute('INSERT INTO default_levels VALUES (?, ?)', (pid, lvl))

    for cat, pids in SHINY_CATEGORIES.items():
        for pid in pids:
            c.execute('INSERT INTO shiny_categories VALUES (?, ?)', (pid, cat))

    print("\n--- Bänder Zusammenführung ---")
    rg_ribbons = get_ribbons_from_submodule()
    de_ribbons = scrape_pokewiki_ribbons(LOCAL_POKEWIKI_PATH)
    de_marks = scrape_pokewiki_marks(LOCAL_MARKS_PATH)
    de_ribbons.update(de_marks)

    for r_id, r_info in rg_ribbons.items():
        merged = merge_ribbon_metadata(r_info, de_ribbons.get(r_id, {}))
        image_url = f"https://raw.githubusercontent.com/SlyAceZeta/Ribbons.Guide/main/img/ribbons-and-marks/{r_id}.png"

        c.execute('''INSERT INTO ribbons 
                     (id, name_en, name_de, desc_en, desc_de, title_de, location_de, image_url, is_mark, min_gen, available_games, names_json, descs_json)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
                  (r_id, merged['name_en'], merged['name_de'], merged['desc_en'], merged['desc_de'],
                   merged['title_de'], merged['location_de'], image_url, r_info['is_mark'],
                   r_info['min_gen'], r_info['available_games'],
                   merged['names_json'], merged['descs_json']))

    print("\n1. Verarbeite Matching Pokeballs...")
    actual_path = EXCEL_PATH
    if not os.path.exists(actual_path):
        for search_dir in (WEB_CACHE_DIR, BASE_DIR, Path('.')):
            if search_dir.exists():
                for file in os.listdir(str(search_dir)):
                    if 'Legal_Matching' in file and file.endswith('.xlsx'):
                        actual_path = str(search_dir / file)
                        break
            if os.path.exists(actual_path):
                break
    
    url_to_key = {}
    key_to_url = {}
    balls_database = {}

    if os.path.exists(actual_path):
        try:
            balls_database, key_to_url = parse_matching_balls_workbook(actual_path)
        except Exception as e:
            print(f"Fehler beim Laden/Parsen der Excel-Datei: {e}")

    if os.path.exists(CUSTOM_JSON_PATH):
        try:
            with open(CUSTOM_JSON_PATH, 'r', encoding='utf-8') as f:
                custom_data = json.load(f)
                for unique_id, data in custom_data.items():
                    norm_str = ",".join(data.get('normal', [])) if data.get('normal') else "any_ball"
                    shin_str = ",".join(data.get('shiny', [])) if data.get('shiny') else "any_ball"
                    balls_database[unique_id] = {'normal': norm_str, 'shiny': shin_str}
        except Exception as e: pass

    print("\n2. Hole Pokemon Daten (Basis, Formen, Encounters, Speed/Weight)...")
    custom_enc = {}
    if os.path.exists(CUSTOM_ENCOUNTERS_PATH):
        try:
            with open(CUSTOM_ENCOUNTERS_PATH, 'r', encoding='utf-8') as f:
                custom_enc = json.load(f)
        except Exception as e: pass

    forms_by_pid = {}
    processed_abilities = set()
    processed_moves = set()
    
    for i in range(1, 1026):
        try:
            species = fetch_json(f"https://pokeapi.co/api/v2/pokemon-species/{i}")
            poke = fetch_json(f"https://pokeapi.co/api/v2/pokemon/{i}")
            if not species or not poke: continue

            has_gender_diff = species.get('has_gender_differences', False)

            name_de = name_en = name_fr = name_es = name_it = "Unknown"
            name_ja = name_ko = name_zh_hans = name_zh_hant = "Unknown"

            for n in species.get('names', []):
                lang_name = n['language']['name']
                poke_name_val = n['name']

                if lang_name == 'de': name_de = poke_name_val
                elif lang_name == 'en': name_en = poke_name_val
                elif lang_name == 'fr': name_fr = poke_name_val
                elif lang_name == 'es': name_es = poke_name_val
                elif lang_name == 'it': name_it = poke_name_val
                elif lang_name in ('ja', 'ja-hrkt'):
                    if name_ja == "Unknown" or lang_name == 'ja':
                        name_ja = poke_name_val
                elif lang_name == 'ko': name_ko = poke_name_val
                elif lang_name == 'zh-hans': name_zh_hans = poke_name_val
                elif lang_name == 'zh-hant': name_zh_hant = poke_name_val

                norm = normalize_name(poke_name_val)
                if norm: POKEMON_NAME_TO_ID[norm] = i

            weight = poke.get('weight', 0) / 10.0
            speed = next((s['base_stat'] for s in poke.get('stats', []) if s['stat']['name'] == 'speed'), 0)
            egg_groups = ",".join([eg['name'] for eg in species.get('egg_groups', [])])
            evo_chain_id = int(species['evolution_chain']['url'].strip('/').split('/')[-1]) if species.get('evolution_chain') else -1

            tags = []
            if i in [793, 794, 795, 796, 797, 798, 799, 803, 804, 805, 806]: tags.append('ultra_beast')
            if i in [81, 82, 88, 89, 114]: tags.append('fast_ball_gen2')
            if i in [29, 30, 31, 32, 33, 34, 35, 36, 39, 40, 300, 301, 517, 518]: tags.append('moon_ball')
            catch_rate_tags = ",".join(tags)

            c.execute('''INSERT INTO pokemon
                (id, name_de, name_en, name_fr, name_es, name_it, name_ja, name_ko, name_zh_hans, name_zh_hant,
                 has_gender_differences, gender_rate, capture_rate, evolution_chain_id, egg_groups, weight, speed, catch_rate_tags)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
                (i, name_de, name_en, name_fr, name_es, name_it, name_ja, name_ko, name_zh_hans, name_zh_hant,
                 1 if has_gender_diff else 0,
                 species.get('gender_rate', -1), species.get('capture_rate', 255), evo_chain_id, egg_groups, weight, speed, catch_rate_tags))

            for ab in poke.get('abilities', []):
                ab_url = ab['ability']['url']
                ab_id = int(ab_url.strip('/').split('/')[-1])
                is_hidden = 1 if ab.get('is_hidden') else 0
                c.execute('INSERT INTO pokemon_abilities (pokemon_id, ability_id, is_hidden) VALUES (?, ?, ?)', (i, ab_id, is_hidden))
                
                if ab_id not in processed_abilities:
                    processed_abilities.add(ab_id)
                    ab_data = fetch_json(ab_url)
                    if ab_data:
                        name_de = name_en = "Unknown"
                        for n in ab_data.get('names', []):
                            if n['language']['name'] == 'de': name_de = n['name']
                            if n['language']['name'] == 'en': name_en = n['name']
                        
                        desc_de = desc_en = ""
                        for f in ab_data.get('flavor_text_entries', []):
                            if f['language']['name'] == 'de' and not desc_de: desc_de = f['flavor_text'].replace('\n', ' ')
                            if f['language']['name'] == 'en' and not desc_en: desc_en = f['flavor_text'].replace('\n', ' ')
                                
                        c.execute('''INSERT INTO abilities (id, name_de, name_en, desc_de, desc_en) 
                                    VALUES (?, ?, ?, ?, ?)''', (ab_id, name_de, name_en, desc_de, desc_en))

            for m in poke.get('moves', []):
                move_url = m['move']['url']
                move_id = int(move_url.strip('/').split('/')[-1])
                for vgd in m.get('version_group_details', []):
                    c.execute('''INSERT INTO pokemon_moves (pokemon_id, move_id, learn_method, level_learned, version_group) 
                                VALUES (?, ?, ?, ?, ?)''',
                            (i, move_id, vgd['move_learn_method']['name'], vgd['level_learned_at'], vgd['version_group']['name']))
                
                if move_id not in processed_moves:
                    processed_moves.add(move_id)
                    move_data = fetch_json(move_url)
                    if move_data:
                        name_de = name_en = "Unknown"
                        for n in move_data.get('names', []):
                            if n['language']['name'] == 'de': name_de = n['name']
                            if n['language']['name'] == 'en': name_en = n['name']
                        
                        desc_de = desc_en = ""
                        for f in move_data.get('flavor_text_entries', []):
                            if f['language']['name'] == 'de' and not desc_de: desc_de = f['flavor_text'].replace('\n', ' ')
                            if f['language']['name'] == 'en' and not desc_en: desc_en = f['flavor_text'].replace('\n', ' ')
                                
                        c.execute('''INSERT INTO moves (id, name_de, name_en, type, power, accuracy, pp, damage_class, desc_de, desc_en) 
                                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''', 
                                (move_id, name_de, name_en, move_data['type']['name'] if move_data.get('type') else 'unknown', 
                                move_data.get('power') or 0, move_data.get('accuracy') or 0, move_data.get('pp') or 0, 
                                move_data['damage_class']['name'] if move_data.get('damage_class') else 'unknown', desc_de, desc_en))

            varieties = species.get('varieties', [])

            for variety in varieties:
                v_poke = fetch_json(variety['pokemon']['url'])
                if not v_poke: continue
                v_id = v_poke.get('id', i)
                
                raw_past_types = v_poke.get('past_types', [])
                gen_roman_to_int = {
                    'generation-i': 1, 'generation-ii': 2, 'generation-iii': 3,
                    'generation-iv': 4, 'generation-v': 5, 'generation-vi': 6,
                    'generation-vii': 7, 'generation-viii': 8, 'generation-ix': 9,
                }
                parsed_past_types = []
                for pt in raw_past_types:
                    gen_name = (pt.get('generation') or {}).get('name', '')
                    max_gen = gen_roman_to_int.get(gen_name)
                    if max_gen is None:
                        continue
                    pt_types = [
                        t['type']['name']
                        for t in sorted(pt.get('types', []), key=lambda x: x.get('slot', 0))
                        if t.get('type') and t['type'].get('name')
                    ]
                    if pt_types:
                        parsed_past_types.append({'max_gen': max_gen, 'types': pt_types})
                parsed_past_types.sort(key=lambda x: x['max_gen'])
                past_types_json = json.dumps(parsed_past_types, separators=(',', ':')) if parsed_past_types else None

                forms_list = v_poke.get('forms', [])

                for form_obj in forms_list:
                    f_data = fetch_json(form_obj['url'])
                    if not f_data: continue
                    
                    types = ",".join([t['type']['name'] for t in f_data.get('types', [])] if f_data.get('types') else [t['type']['name'] for t in v_poke.get('types', [])])
                    raw_name = f_data.get('name', '')
                    clean_form = raw_name.replace(species['name'], '').lstrip('-').strip() or 'normal'
                    forms_by_pid.setdefault(i, set()).add(clean_form)
                    
                    form_type = 'other'
                    min_gen = get_gen_by_id(i)

                    if f_data.get('version_group'):
                        vg_name = f_data['version_group']['name']
                        if vg_name in VERSION_GROUP_TO_GEN:
                            min_gen = VERSION_GROUP_TO_GEN[vg_name]
                        else:
                            gen_str = VERSION_TO_GEN.get(vg_name, '').split('_')[-1]
                            if gen_str.isdigit(): min_gen = int(gen_str)

                    if clean_form == 'normal': form_type = 'normal'
                    elif clean_form == 'alola-cap' or 'totem' in clean_form: form_type = 'other'
                    elif any(x in clean_form for x in ['alola', 'galar', 'hisui', 'paldea']): form_type = 'regional'
                    elif 'mega' in clean_form or 'primal' in clean_form: form_type = 'mega'
                    elif 'gmax' in clean_form: form_type = 'gmax'

                    # Enforce canonical introduction generation floors
                    if 'alola' in clean_form and clean_form != 'alola-cap':
                        min_gen = max(min_gen, 7)
                    elif 'galar' in clean_form or 'hisui' in clean_form:
                        min_gen = max(min_gen, 8)
                    elif 'paldea' in clean_form:
                        min_gen = max(min_gen, 9)
                    if form_type == 'mega':
                        min_gen = max(min_gen, 9 if v_id >= 10278 else 6)
                    elif form_type == 'gmax':
                        min_gen = max(min_gen, 8)
                    if i == 172 and clean_form == 'spiky-eared':
                        min_gen = max(min_gen, 4)
                    elif i == 25 and clean_form in {'cosplay', 'rock-star', 'belle', 'pop-star', 'phd', 'libre'}:
                        min_gen = max(min_gen, 6)
                    elif i == 25 and 'cap' in clean_form:
                        min_gen = max(min_gen, 8 if clean_form == 'world-cap' else 7)
                    elif clean_form == 'starter' and i in {25, 133}:
                        min_gen = max(min_gen, 7)
                    elif 'totem' in clean_form:
                        min_gen = max(min_gen, 7)
                    elif i == 658 and clean_form in {'ash', 'battle-bond'}:
                        min_gen = max(min_gen, 7)
                    elif i == 718 and clean_form in {'10', '10-power-construct', '50-power-construct', 'complete'}:
                        min_gen = max(min_gen, 7)
                    elif i == 901 and clean_form == 'bloodmoon':
                        min_gen = max(min_gen, 9)
                    
                    forced_tera = None
                    if i == 1017:
                        if 'teal-mask' in clean_form or clean_form == 'normal': forced_tera = 'grass'
                        elif 'wellspring' in clean_form: forced_tera = 'water'
                        elif 'hearthflame' in clean_form: forced_tera = 'fire'
                        elif 'cornerstone' in clean_form: forced_tera = 'rock'
                    elif i == 1024: forced_tera = 'stellar'
                    
                    exclusives = ",".join(FORM_WHITELIST.get(f"{i}_{clean_form}", []))
                    c.execute('''INSERT INTO forms (pokemon_id, name, form_type, min_gen, image_id, types, exclusive_regions, forced_tera_type, past_types)
                                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)''',
                              (i, clean_form, form_type, min_gen, v_id, types, exclusives, forced_tera, past_types_json))

            encounters = fetch_json(f"https://pokeapi.co/api/v2/pokemon/{i}/encounters") or []
            enc_data = {}
            if str(i) in custom_enc:
                for gen, vmap in custom_enc[str(i)].items(): enc_data[gen] = vmap
                
            for enc in encounters:
                raw_loc = enc['location_area']['name']
                clean_loc = clean_location(raw_loc)
                
                for v_detail in enc.get('version_details', []):
                    version = v_detail['version']['name']
                    if '-japan' in version: continue
                    gen = VERSION_TO_GEN.get(version, 'gen_unknown')
                    
                    chance_agg = {}
                    for detail in v_detail.get('encounter_details', []):
                        method = detail['method']['name']
                        min_l, max_l = detail['min_level'], detail['max_level']
                        lvl_str = str(min_l) if min_l == max_l else f"{min_l}-{max_l}"
                        key = f"{method}|||{lvl_str}"
                        chance_agg[key] = chance_agg.get(key, 0) + detail['chance']
                        
                    for key, total_chance in chance_agg.items():
                        method, lvl_str = key.split('|||')
                        final_loc = f"{clean_loc}|||{method}|||{lvl_str}|||{total_chance}"
                        
                        if gen not in enc_data: enc_data[gen] = {}
                        if version not in enc_data[gen]: enc_data[gen][version] = []
                        if final_loc not in enc_data[gen][version]: enc_data[gen][version].append(final_loc)

            for gen, vmap in enc_data.items():
                for version, locs in vmap.items():
                    locs_str = "|||||".join(locs)
                    c.execute('INSERT INTO encounters (pokemon_id, gen, version, location_data) VALUES (?, ?, ?, ?)', (i, gen, version, locs_str))

            if species.get('is_legendary'): c.execute('INSERT INTO special_dexes (dex_name, pokemon_id) VALUES (?, ?)', ('legendary-dex', i))
            if species.get('is_mythical'): c.execute('INSERT INTO special_dexes (dex_name, pokemon_id) VALUES (?, ?)', ('mythical-dex', i))
            for eg in species.get('egg_groups', []): c.execute('INSERT INTO special_dexes (dex_name, pokemon_id) VALUES (?, ?)', (f"egg-{eg['name']}", i))
            
            if i % 50 == 0:
                print(f"  ... {i}/1025 bearbeitet")
                conn.commit()
                
        except Exception as e:
            print(f"Fehler bei Pokemon ID {i}: {e}")
            
    conn.commit()

    print("\n3. Erstelle Glitch-Starter Formen und Glitch-Dex...")
    glitch_forms = [
        (252, 'vc_glitch', 'other', 2, 252, 'grass'),
        (253, 'vc_glitch', 'other', 2, 253, 'grass'),
        (254, 'vc_glitch', 'other', 2, 254, 'grass'),
        (255, 'vc_glitch', 'other', 2, 255, 'fire'),
        (256, 'vc_glitch', 'other', 2, 256, 'fire,fighting'),
        (257, 'vc_glitch', 'other', 2, 257, 'fire,fighting'),
    ]
    for g_pid, g_name, g_type, g_gen, g_img, g_types in glitch_forms:
        forms_by_pid.setdefault(g_pid, set()).add(g_name)
        c.execute('''INSERT INTO forms (pokemon_id, name, form_type, min_gen, image_id, types, exclusive_regions, forced_tera_type, past_types)
                     VALUES (?, ?, ?, ?, ?, ?, '', NULL, NULL)''',
                  (g_pid, g_name, g_type, g_gen, g_img, g_types))

    glitch_dex_pokes = [151, 252, 253, 254, 255, 256, 257]
    for idx, pid in enumerate(glitch_dex_pokes):
        c.execute('INSERT INTO special_dexes (dex_name, pokemon_id) VALUES (?, ?)', ('glitch_dex', pid))
        c.execute('INSERT INTO dex_orders (dex_name, pokemon_id, order_index) VALUES (?, ?, ?)', ('glitch_dex', pid, idx))
    conn.commit()

    print("\n3b. Normalisiere und expandiere Matching Balls gegen forms-Tabelle...")
    balls_database = normalize_and_expand_matching_balls(
        balls_database,
        forms_by_pid,
        TYPE_BALL_MAPPING,
    )

    print("Schreibe Matching Balls in die Datenbank...")
    for key, url in key_to_url.items():
        c.execute("INSERT OR IGNORE INTO ball_urls (ball_name, image_url) VALUES (?, ?)", (key, url))

    for uid, data in balls_database.items():
        c.execute("INSERT OR REPLACE INTO matching_balls (unique_id, normal_balls, shiny_balls) VALUES (?, ?, ?)", (uid, data['normal'], data['shiny']))
    conn.commit()

    print("\n4. Hole Evolutionsketten (1-550)...")
    for i in range(1, 551):
        try:
            chain_data = fetch_json(f"https://pokeapi.co/api/v2/evolution-chain/{i}")
            if chain_data and chain_data.get('chain'):
                parsed_chain = parse_chain(chain_data['chain'])
                c.execute('INSERT INTO evolutions (chain_id, chain_json) VALUES (?, ?)', (i, json.dumps(parsed_chain)))
        except Exception as e: pass
    conn.commit()


    print("\n5. Lade Pokedex-Reihenfolgen...")
    try:
        for dex_name, map_key in REGIONAL_ENDPOINTS.items():
            if dex_name in HARDCODED_ORDERS:
                for idx, pid in enumerate(HARDCODED_ORDERS[dex_name]):
                    c.execute('INSERT INTO dex_orders (dex_name, pokemon_id, order_index) VALUES (?, ?, ?)', (map_key, pid, idx))
            else:
                dex_data = fetch_json(f"https://pokeapi.co/api/v2/pokedex/{dex_name}")
                if dex_data and dex_data.get('pokemon_entries'):
                    for idx, entry in enumerate(dex_data['pokemon_entries']):
                        url_parts = entry['pokemon_species']['url'].strip('/').split('/')
                        pid = int(url_parts[-1])
                        c.execute('INSERT INTO dex_orders (dex_name, pokemon_id, order_index) VALUES (?, ?, ?)', (map_key, pid, idx))
                        
        national_max = {'kanto': 151, 'johto': 251, 'hoenn': 386, 'sinnoh': 493, 'unova': 649, 'kalos': 721, 'alola': 809, 'galar': 905, 'paldea': 1025}
        for region, mx in national_max.items():
            for i in range(1, mx + 1):
                c.execute('INSERT INTO dex_orders (dex_name, pokemon_id, order_index) VALUES (?, ?, ?)', (f"{region}_national", i, i-1))
    except Exception as e: pass

    print("\n6. Verarbeite Geschenke und Tausche (Dynamisches Mapping)...")
    try:
        special_data = []
        
        bulba_gifts = scrape_bulbapedia_gifts(str(resolve_cached_web_file('Gift Pokémon - Bulbapedia.html')))
        if not bulba_gifts:
            bulba_gifts = load_gifts_fallback()
            if bulba_gifts:
                print(f"-> Hinweis: Nutze {len(bulba_gifts)} Fakten-Fallbacks aus custom_gifts_fallback.json.")
        special_data.extend(bulba_gifts)

        bulba_trades = scrape_wikis_trades_and_gifts(str(resolve_cached_web_file('In-game trade - Bulbapedia.html')), obtain_type='trade')
        if not bulba_trades:
            bulba_trades = load_trades_fallback()
            if bulba_trades:
                print(f"-> Hinweis: Nutze {len(bulba_trades)} Fakten-Fallbacks aus custom_trades_fallback.json.")
        special_data.extend(bulba_trades)
        pw_trades = scrape_wikis_trades_and_gifts(str(resolve_cached_web_file('Tausch – PokéWiki.html')), obtain_type='trade')
        special_data.extend(pw_trades)
        
        ns_pokemon = scrape_pokewiki_ns_pokemon(str(resolve_cached_web_file('Ns Pokémon – PokéWiki.html')))
        special_data.extend(ns_pokemon)
        
        from parse_underleveled import normalize_game_key
        from special_shiny_locks import classify_special_obtainable, normalize_gift_entry

        unique_entries = {}
        for raw_entry in special_data:
            entry = normalize_gift_entry(raw_entry)
            game_key = normalize_game_key(entry.get('game_version', ''))
            loc_short = str(entry.get('location', ''))[:8].lower()
            is_n = int(entry.get('is_n_pokemon', 0) or 0)
            key = f"{entry['pokemon_id']}_{entry['obtain_type']}_{is_n}_{game_key}_{loc_short}_{entry['form']}"
            if key not in unique_entries:
                unique_entries[key] = entry
                
        for entry in unique_entries.values():
            is_locked, is_guaranteed = classify_special_obtainable(entry)
            c.execute('''INSERT INTO special_obtainable 
                        (pokemon_id, given_pokemon_id, obtain_type, game_version, location, npc_name, nickname, ot_name, level, level_max, regular_evo_level, method, category, nature, ability, item, is_n_pokemon, is_shiny_locked, is_guaranteed_shiny, notes, form)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
                    (entry['pokemon_id'], entry['given_pokemon_id'], entry['obtain_type'], entry['game_version'], 
                    entry['location'], entry['npc_name'], entry['nickname'], entry['ot_name'], 
                    entry['level'], entry.get('level_max', 0), entry.get('regular_evo_level', 0),
                    entry.get('method', ''), entry.get('category', ''), entry['nature'], entry['ability'],
                    entry['item'], entry['is_n_pokemon'], is_locked, is_guaranteed, entry['notes'], entry['form']))

        print("\n6b. Verarbeite unterlevelte Pokémon (PokéWiki + Fallback)...")
        try:
            from parse_underleveled import (
                build_name_lookup_from_cursor,
                parse_pokewiki_underleveled,
            )
            name_lookup = build_name_lookup_from_cursor(c)
            underleveled_entries = parse_pokewiki_underleveled(
                resolve_cached_web_file('Unterlevelung – PokéWiki.html'),
                name_lookup=name_lookup,
            )
            for entry in underleveled_entries:
                entry_with_type = dict(entry)
                entry_with_type['obtain_type'] = 'underleveled'
                is_locked, is_guaranteed = classify_special_obtainable(entry_with_type)
                c.execute(
                    '''INSERT INTO special_obtainable
                       (pokemon_id, given_pokemon_id, obtain_type, game_version, location, npc_name, nickname, ot_name,
                        level, level_max, regular_evo_level, method, category, nature, ability, item, is_n_pokemon, is_shiny_locked, is_guaranteed_shiny, notes, form)
                       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
                    (
                        entry['pokemon_id'],
                        entry.get('given_pokemon_id', -1),
                        'underleveled',
                        entry['game_version'],
                        entry.get('location', ''),
                        entry.get('npc_name', ''),
                        entry.get('nickname', ''),
                        entry.get('ot_name', ''),
                        entry['level'],
                        entry.get('level_max', 0),
                        entry.get('regular_evo_level', 0),
                        entry.get('method', ''),
                        entry.get('category', ''),
                        entry.get('nature', ''),
                        entry.get('ability', ''),
                        entry.get('item', ''),
                        entry.get('is_n_pokemon', 0),
                        is_locked,
                        is_guaranteed,
                        entry.get('notes', ''),
                        entry.get('form', 'normal'),
                    ),
                )
            print(f" -> {len(underleveled_entries)} unterlevelte Pokémon-Einträge eingefügt.")
        except Exception as ul_err:
            print(f"Fehler beim Verarbeiten unterlevelter Pokémon: {ul_err}")
    except Exception as e:
        print(f"Fehler beim verarbeiten der Spezialerhaltung: {e}")

    print("\n6.5. Verarbeite Geschlechtsunterschiede...")
    try:
        gender_diffs = scrape_gender_differences(
            str(resolve_cached_web_file('Geschlechtsunterschiede – PokéWiki.html')),
            str(resolve_cached_web_file('List of Pokémon with gender differences - Bulbapedia, the community-driven Pokémon encyclopedia.html')),
            c
        )
        for g_pid, g_de, g_en in gender_diffs:
            c.execute('INSERT INTO gender_differences (pokemon_id, difference_de, difference_en) VALUES (?, ?, ?)', (g_pid, g_de, g_en))
    except Exception as e:
        print(f"Fehler beim Verarbeiten der Geschlechtsunterschiede: {e}")

    print("\n6.6. Lese und erstelle Shiny-Locks (Global, Edition, Tausche)...")
    try:
        LOCAL_SHINY_HTML = str(resolve_cached_web_file('Schillernde Pokémon – PokéWiki.html'))
        shiny_locks = scrape_shiny_locks(LOCAL_SHINY_HTML, c)
        for lock in shiny_locks:
            if lock.get('lock_type') == 'global':
                c.execute('INSERT OR IGNORE INTO shiny_categories VALUES (?, ?)', (lock['pokemon_id'], 'never_shiny'))
        conn.commit()
    except Exception as e:
        print(f"Fehler beim Erstellen der Shiny-Locks: {e}")

    print("\n7. Erstelle Performance-Indizes und optimiere Datenbank...")
    indices = [
        "CREATE INDEX IF NOT EXISTS idx_pokemon_moves_move_id ON pokemon_moves (move_id);",
        "CREATE INDEX IF NOT EXISTS idx_pokemon_moves_poke_vg ON pokemon_moves (pokemon_id, version_group);",
        "CREATE INDEX IF NOT EXISTS idx_pokemon_abilities_ability_id ON pokemon_abilities (ability_id);",
        "CREATE INDEX IF NOT EXISTS idx_pokemon_abilities_poke_id ON pokemon_abilities (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_encounters_poke_id ON encounters (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_encounters_version ON encounters (version);",
        "CREATE INDEX IF NOT EXISTS idx_forms_poke_id ON forms (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_dex_orders_name_order ON dex_orders (dex_name, order_index);",
        "CREATE INDEX IF NOT EXISTS idx_dex_orders_poke_dex ON dex_orders (pokemon_id, dex_name, order_index);",
        "CREATE INDEX IF NOT EXISTS idx_special_dexes_name ON special_dexes (dex_name);",
        "CREATE INDEX IF NOT EXISTS idx_special_dexes_poke_dex ON special_dexes (pokemon_id, dex_name);",
        "CREATE INDEX IF NOT EXISTS idx_shiny_categories_poke_id ON shiny_categories (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_special_obtainable_poke_id ON special_obtainable (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_special_obtainable_type_poke ON special_obtainable (obtain_type, pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_gender_differences_pokemon_id ON gender_differences (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_shiny_locks_poke ON shiny_locks (pokemon_id);",
        "CREATE INDEX IF NOT EXISTS idx_shiny_locks_poke_ver ON shiny_locks (pokemon_id, game_version);",
    ]
    for idx_sql in indices:
        c.execute(idx_sql)
    c.execute("ANALYZE;")
    c.execute("PRAGMA optimize;")

    conn.commit()
    conn.close()
    print("\nDatenbank erfolgreich aktualisiert!")

if __name__ == "__main__":
    main()