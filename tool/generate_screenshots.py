#!/usr/bin/env python3
"""
Automated Multi-Language Screenshot Pipeline for PKScope & PKScope TUI.

Generates up-to-date Dark Mode screenshots (auto Pokémon game language) in
all 13 supported UI languages under `docs/screenshots/<lang>/*.webp`, renders
the Terminal UI (`tui.webp`) directly from `packages/pkscope_tui` frame data,
and updates the screenshot galleries in `README.md` and `locales/README.*.md`.

Usage:
    python tool/generate_screenshots.py
    python tool/generate_screenshots.py --langs en,ja
    python tool/generate_screenshots.py --skip-tui --langs de,en
    python tool/generate_screenshots.py --update-readmes-only
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
SPRITE_CACHE_DIR = REPO_ROOT / "build" / "screenshot_cache" / "sprites"
RAW_OUTPUT_DIR = REPO_ROOT / "build" / "screenshot_raw"
DOCS_SCREENSHOTS_DIR = REPO_ROOT / "docs" / "screenshots"

POKEAPI_SPRITE_BASE = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/"

ALL_LANGUAGES = [
    "de",
    "en",
    "fr",
    "es",
    "it",
    "ja",
    "ko",
    "zh-Hans",
    "zh-Hant",
    "pt",
    "nl",
    "pl",
    "ru",
]

SCREENSHOT_MARKER_START = "<!-- PKSCOPE:SCREENSHOTS:START -->"
SCREENSHOT_MARKER_END = "<!-- PKSCOPE:SCREENSHOTS:END -->"

# Demo Pokémon IDs visible across Home collages, Nationaldex Box 1, List, Detail, Hunts, OCR
ARTWORK_IDS = sorted(
    set(range(1, 35))
    | {
        42, 68, 133, 144, 145, 146, 149, 150, 151, 152, 155, 158,
        249, 250, 252, 255, 258, 384, 387, 390, 393, 448,
        480, 483, 484, 491, 492, 495, 498, 501, 595,
        650, 653, 656, 700, 722, 725, 728,
        810, 813, 816, 887, 906, 909, 912, 1007,
    }
)
SHINY_ARTWORK_IDS = [6, 25, 34, 150, 384, 448, 480, 483, 484, 491, 492, 650, 653, 656, 700]
ICON_SPRITE_IDS = sorted(
    set(range(1, 31))
    | {42, 68, 133, 150, 151, 249, 384, 448, 480, 483, 484, 491, 492, 595, 700}
)
HOME_SPRITE_IDS = [3, 6, 25, 133, 150, 384, 448, 480, 483, 484, 491, 492, 650, 653, 656, 700]
ITEM_BALL_SLUGS = [
    "poke-ball", "great-ball", "ultra-ball", "master-ball",
    "premier-ball", "luxury-ball", "timer-ball", "quick-ball",
    "dusk-ball", "repeat-ball", "net-ball", "nest-ball",
    "dive-ball", "heal-ball", "moon-ball", "love-ball",
    "friend-ball", "heavy-ball", "fast-ball", "level-ball",
    "lure-ball", "dream-ball", "beast-ball", "safari-ball",
    "sport-ball",
]

GALLERY_TITLES: dict[str, dict[str, str]] = {
    "en": {
        "home": "Home & Nested Folders",
        "dex_box": "PC Box View (30 Slots)",
        "pokemon_detail": "Pokémon Details & Matching Balls",
        "shiny_hunts_overview": "Shiny Hunt Tracker",
        "ocr_desktop": "Desktop OCR Tracker (Windows / Linux)",
        "ocr_scanner": "Mobile Camera OCR Scanner (Android)",
        "tui": "Terminal UI (pkscope-tui)",
        "more": "More views (Box Edit, Box Management, List View, Dex Creation, New Shiny Hunt, Multi-Hunt, Terminal UI, Settings)",
        "dex_edit": "Box Edit & Batch Selection",
        "box_manage": "Box Management & Grid Size",
        "dex_list": "List View",
        "dex_creation": "Dex Creation & Filters",
        "shiny_hunt_create": "Start New Shiny Hunt",
        "shiny_hunts_active": "Multi-Hunt Dashboard",
        "settings": "Settings & Sync",
    },
    "de": {
        "home": "Startseite & Ordner",
        "dex_box": "PC-Box-Ansicht (30 Slots)",
        "pokemon_detail": "Pokémon-Details & Matching Balls",
        "shiny_hunts_overview": "Shiny Hunt Tracker",
        "ocr_desktop": "Desktop-OCR-Tracker (Windows / Linux)",
        "ocr_scanner": "Mobiler Kamera-OCR-Scanner (Android)",
        "tui": "Terminal UI (pkscope-tui)",
        "more": "Weitere Ansichten (Box-Bearbeitung, Boxen verwalten, Listenansicht, Dex-Erstellung, Neuer Hunt, Multi-Hunt, Terminal UI, Einstellungen)",
        "dex_edit": "Box-Bearbeitung & Auswahl",
        "box_manage": "Boxen bearbeiten & Rastergröße",
        "dex_list": "Listenansicht",
        "dex_creation": "Dex-Erstellung & Filter",
        "shiny_hunt_create": "Neuen Shiny Hunt starten",
        "shiny_hunts_active": "Multi-Hunt-Dashboard",
        "settings": "Einstellungen & Sync",
    },
    "ja": {
        "home": "ホーム＆フォルダ",
        "dex_box": "PCボックス表示 (30枠)",
        "pokemon_detail": "ポケモン詳細＆オシャボ",
        "shiny_hunts_overview": "色違いハント・トラッカー",
        "ocr_desktop": "デスクトップ OCR トラッカー (Windows / Linux)",
        "ocr_scanner": "モバイルカメラ OCR スキャナー (Android)",
        "tui": "ターミナルUI (pkscope-tui)",
        "more": "その他の画面 (ボックス編集・ボックス設定・リスト・図鑑作成・ハント作成・マルチハント・ターミナルUI・設定)",
        "dex_edit": "ボックス編集＆一括選択",
        "box_manage": "ボックス管理＆グリッドサイズ",
        "dex_list": "リスト表示",
        "dex_creation": "図鑑作成＆フィルター",
        "shiny_hunt_create": "新規色違いハント作成",
        "shiny_hunts_active": "マルチハント・ダッシュボード",
        "settings": "設定＆同期",
    },
    "fr": {
        "home": "Accueil & Dossiers",
        "dex_box": "Vue Boîtes PC (30 emplacements)",
        "pokemon_detail": "Détails & Poké Balls adaptées",
        "shiny_hunts_overview": "Suivi des Chasses Shiny",
        "ocr_desktop": "Tracker OCR Bureau (Windows / Linux)",
        "ocr_scanner": "Scanner OCR Caméra Mobile (Android)",
        "tui": "Interface Terminal (pkscope-tui)",
        "more": "Plus de vues (Édition Boîte, Gestion Boîtes, Liste, Création Dex, Nouvelle Chasse, Multi-Chasses, Terminal UI, Paramètres)",
        "dex_edit": "Édition & Sélection par lot",
        "box_manage": "Gestion des Boîtes & Grille",
        "dex_list": "Vue Liste",
        "dex_creation": "Création de Dex & Filtres",
        "shiny_hunt_create": "Nouvelle Chasse Shiny",
        "shiny_hunts_active": "Tableau Multi-Chasses",
        "settings": "Paramètres & Sync",
    },
    "es": {
        "home": "Inicio y Carpetas",
        "dex_box": "Vista de Cajas PC (30 ranuras)",
        "pokemon_detail": "Detalles y Poké Balls ideales",
        "shiny_hunts_overview": "Rastreador de Cazas Shiny",
        "ocr_desktop": "Rastreador OCR de Escritorio (Windows / Linux)",
        "ocr_scanner": "Escáner OCR de Cámara Móvil (Android)",
        "tui": "Interfaz Terminal (pkscope-tui)",
        "more": "Más vistas (Edición de Caja, Gestión de Cajas, Lista, Crear Dex, Nueva Caza, Multicaza, Terminal UI, Ajustes)",
        "dex_edit": "Edición y Selección por lote",
        "box_manage": "Gestión de Cajas y Cuadrícula",
        "dex_list": "Vista de Lista",
        "dex_creation": "Creación de Dex y Filtros",
        "shiny_hunt_create": "Nueva Caza Shiny",
        "shiny_hunts_active": "Panel Multicaza",
        "settings": "Ajustes y Sincronización",
    },
    "it": {
        "home": "Home e Cartelle",
        "dex_box": "Vista Box PC (30 slot)",
        "pokemon_detail": "Dettagli & Poké Ball abbinate",
        "shiny_hunts_overview": "Tracker Caccia Shiny",
        "ocr_desktop": "Tracker OCR Desktop (Windows / Linux)",
        "ocr_scanner": "Scanner OCR Fotocamera Mobile (Android)",
        "tui": "Interfaccia Terminale (pkscope-tui)",
        "more": "Altre viste (Modifica Box, Gestione Box, Lista, Crea Dex, Nuova Caccia, Multi-Caccia, Terminal UI, Impostazioni)",
        "dex_edit": "Modifica Box & Selezione",
        "box_manage": "Gestione Box & Griglia",
        "dex_list": "Vista Lista",
        "dex_creation": "Creazione Dex e Filtri",
        "shiny_hunt_create": "Nuova Caccia Shiny",
        "shiny_hunts_active": "Dashboard Multi-Caccia",
        "settings": "Impostazioni e Sincronizzazione",
    },
    "ko": {
        "home": "홈 & 폴더",
        "dex_box": "PC 박스 보기 (30슬롯)",
        "pokemon_detail": "포켓몬 상세 & 매칭 볼",
        "shiny_hunts_overview": "이로치 헌트 트래커",
        "ocr_desktop": "데스크톱 OCR 트래커 (Windows / Linux)",
        "ocr_scanner": "모바일 카메라 OCR 스캐너 (Android)",
        "tui": "터미널 UI (pkscope-tui)",
        "more": "더 많은 화면 (박스 편집, 박스 관리, 목록 보기, 도감 생성, 새 헌트, 멀티 헌트, 터미널 UI, 설정)",
        "dex_edit": "박스 편집 & 일괄 선택",
        "box_manage": "박스 관리 & 그리드 크기",
        "dex_list": "목록 보기",
        "dex_creation": "도감 생성 및 필터",
        "shiny_hunt_create": "새 이로치 헌트 시작",
        "shiny_hunts_active": "멀티 헌트 대시보드",
        "settings": "설정 및 동기화",
    },
    "zh-hans": {
        "home": "主页与文件夹",
        "dex_box": "PC 盒视图 (30 格)",
        "pokemon_detail": "宝可梦详情与匹配球",
        "shiny_hunts_overview": "闪光狩猎追踪器",
        "ocr_desktop": "桌面端 OCR 追踪器 (Windows / Linux)",
        "ocr_scanner": "移动端相机 OCR 扫描器 (Android)",
        "tui": "终端界面 (pkscope-tui)",
        "more": "更多视图（箱子编辑、箱子管理、列表视图、图鉴创建、新建狩猎、多开面板、终端 UI、设置）",
        "dex_edit": "箱子编辑与批量选择",
        "box_manage": "箱子管理与网格大小",
        "dex_list": "列表视图",
        "dex_creation": "图鉴创建与筛选",
        "shiny_hunt_create": "新建闪光狩猎",
        "shiny_hunts_active": "多开闪光狩猎面板",
        "settings": "设置与云同步",
    },
    "zh-hant": {
        "home": "主頁與資料夾",
        "dex_box": "PC 盒檢視 (30 格)",
        "pokemon_detail": "寶可夢詳情與配對球",
        "shiny_hunts_overview": "閃光狩獵追蹤器",
        "ocr_desktop": "桌面端 OCR 追蹤器 (Windows / Linux)",
        "ocr_scanner": "行動端相機 OCR 掃描器 (Android)",
        "tui": "終端機介面 (pkscope-tui)",
        "more": "更多檢視（盒子編輯、盒子管理、清單檢視、圖鑑建立、新增狩獵、多開面板、終端機 UI、設定）",
        "dex_edit": "盒子編輯與批次選取",
        "box_manage": "盒子管理與網格大小",
        "dex_list": "清單檢視",
        "dex_creation": "圖鑑建立與篩選",
        "shiny_hunt_create": "新增閃光狩獵",
        "shiny_hunts_active": "多開閃光狩獵面板",
        "settings": "設定與雲端同步",
    },
    "pt": {
        "home": "Início e Pastas",
        "dex_box": "Visão de Caixas PC (30 slots)",
        "pokemon_detail": "Detalhes & Poké Bolas combinando",
        "shiny_hunts_overview": "Rastreador de Caças Shiny",
        "ocr_desktop": "Rastreador OCR Desktop (Windows / Linux)",
        "ocr_scanner": "Scanner OCR Câmera Mobile (Android)",
        "tui": "Interface de Terminal (pkscope-tui)",
        "more": "Mais telas (Edição de Caixa, Gerenciar Caixas, Lista, Criar Dex, Nova Caça, Multi-Caça, Terminal UI, Configurações)",
        "dex_edit": "Edição e Seleção em Lote",
        "box_manage": "Gerenciar Caixas & Grade",
        "dex_list": "Visão em Lista",
        "dex_creation": "Criação de Dex e Filtros",
        "shiny_hunt_create": "Iniciar Nova Caça Shiny",
        "shiny_hunts_active": "Painel Multi-Caça",
        "settings": "Configurações e Sync",
    },
    "nl": {
        "home": "Home & Mappen",
        "dex_box": "PC-Boxweergave (30 vakken)",
        "pokemon_detail": "Pokémon-details & Matching Balls",
        "shiny_hunts_overview": "Shiny Hunt Tracker",
        "ocr_desktop": "Desktop OCR-tracker (Windows / Linux)",
        "ocr_scanner": "Mobiele Camera OCR-scanner (Android)",
        "tui": "Terminal-UI (pkscope-tui)",
        "more": "Meer weergaven (Box bewerken, Boxbeheer, Lijst, Dex maken, Nieuwe Hunt, Multi-Hunt, Terminal UI, Instellingen)",
        "dex_edit": "Box bewerken & selectie",
        "box_manage": "Boxbeheer & rastergrootte",
        "dex_list": "Lijstweergave",
        "dex_creation": "Dex maken & filters",
        "shiny_hunt_create": "Nieuwe Shiny Hunt starten",
        "shiny_hunts_active": "Multi-Hunt-dashboard",
        "settings": "Instellingen & Sync",
    },
    "pl": {
        "home": "Ekran główny i foldery",
        "dex_box": "Widok boksów PC (30 miejsc)",
        "pokemon_detail": "Szczegóły i pasujące Poké Balle",
        "shiny_hunts_overview": "Tracker polowań Shiny",
        "ocr_desktop": "Desktopowy Tracker OCR (Windows / Linux)",
        "ocr_scanner": "Mobilny Skaner OCR z Kamery (Android)",
        "tui": "Interfejs terminala (pkscope-tui)",
        "more": "Więcej widoków (Edycja boksu, Zarządzanie boksami, Lista, Tworzenie Dexa, Nowe polowanie, Multi-Hunt, Terminal UI, Ustawienia)",
        "dex_edit": "Edycja boksu i zaznaczanie",
        "box_manage": "Zarządzanie boksami i siatka",
        "dex_list": "Widok listy",
        "dex_creation": "Tworzenie Dexa i filtry",
        "shiny_hunt_create": "Rozpocznij nowe polowanie Shiny",
        "shiny_hunts_active": "Panel wielu polowań",
        "settings": "Ustawienia i synchronizacja",
    },
    "ru": {
        "home": "Главная и папки",
        "dex_box": "ПК-боксы (30 ячеек)",
        "pokemon_detail": "Детали Покемона и подбор болов",
        "shiny_hunts_overview": "Трекер шайни-охоты",
        "ocr_desktop": "Десктопный OCR-трекер (Windows / Linux)",
        "ocr_scanner": "Мобильный OCR-сканер камеры (Android)",
        "tui": "Терминальный интерфейс (pkscope-tui)",
        "more": "Ещё экраны (Редактирование бокса, Настройка боксов, Список, Создание декса, Новая охота, Мульти-хант, Терминальный UI, Настройки)",
        "dex_edit": "Редактирование и выделение бокса",
        "box_manage": "Управление боксами и сетка",
        "dex_list": "Список",
        "dex_creation": "Создание декса и фильтры",
        "shiny_hunt_create": "Начать новую шайни-охоту",
        "shiny_hunts_active": "Мульти-хант панель",
        "settings": "Настройки и синхронизация",
    },
}


def build_sprite_rel_paths() -> list[str]:
    paths: list[str] = []
    for pid in ARTWORK_IDS:
        paths.append(f"pokemon/other/official-artwork/{pid}.png")
    for pid in SHINY_ARTWORK_IDS:
        paths.append(f"pokemon/other/official-artwork/shiny/{pid}.png")
    for pid in ICON_SPRITE_IDS:
        paths.append(f"pokemon/{pid}.png")
        paths.append(f"pokemon/shiny/{pid}.png")
    for pid in HOME_SPRITE_IDS:
        paths.append(f"pokemon/other/home/{pid}.png")
        paths.append(f"pokemon/other/home/shiny/{pid}.png")
    for slug in ITEM_BALL_SLUGS:
        paths.append(f"items/{slug}.png")
    return paths


def _download_one_sprite(rel_path: str) -> tuple[str, bool]:
    dest = SPRITE_CACHE_DIR / rel_path
    if dest.exists() and dest.stat().st_size > 0:
        return rel_path, True
    dest.parent.mkdir(parents=True, exist_ok=True)
    url = POKEAPI_SPRITE_BASE + rel_path
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "PKScope-Screenshot-Generator/1.0"},
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = resp.read()
        dest.write_bytes(data)
        return rel_path, True
    except (urllib.error.URLError, TimeoutError, OSError):
        return rel_path, False


def ensure_sprite_cache() -> None:
    SPRITE_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    rel_paths = build_sprite_rel_paths()
    missing = [
        p for p in rel_paths
        if not (SPRITE_CACHE_DIR / p).exists() or (SPRITE_CACHE_DIR / p).stat().st_size == 0
    ]
    if not missing:
        print(f"[cache] All {len(rel_paths)} demo sprites already cached.")
        return

    print(f"[cache] Downloading {len(missing)} missing demo sprites (of {len(rel_paths)})...")
    ok = 0
    with ThreadPoolExecutor(max_workers=12) as pool:
        futures = [pool.submit(_download_one_sprite, rel) for rel in missing]
        for fut in as_completed(futures):
            _, success = fut.result()
            if success:
                ok += 1
    print(f"[cache] Downloaded {ok}/{len(missing)} sprites.")


def _find_font(candidates: list[str], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def _hex_to_rgb(hex_str: str, fallback: tuple[int, int, int]) -> tuple[int, int, int]:
    s = hex_str.lstrip("#")
    if len(s) != 6:
        return fallback
    try:
        return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))
    except ValueError:
        return fallback


def _is_cjk_char(ch: str) -> bool:
    cp = ord(ch)
    return (
        0x3000 <= cp <= 0x30FF
        or 0x4E00 <= cp <= 0x9FFF
        or 0x3400 <= cp <= 0x4DBF
        or 0xAC00 <= cp <= 0xD7AF
        or 0x1100 <= cp <= 0x11FF
        or 0xFF00 <= cp <= 0xFFEF
    )


def render_tui_json_to_webp(json_path: Path, out_webp: Path, lang_slug: str) -> None:
    data = json.loads(json_path.read_text(encoding="utf-8"))
    cols = int(data["width"])
    rows_count = int(data["height"])
    default_bg = _hex_to_rgb(data.get("defaultBg", "#121212"), (18, 18, 18))
    default_fg = _hex_to_rgb(data.get("defaultFg", "#e6e6e6"), (230, 230, 230))
    rows = data["rows"]

    cell_w = 11
    cell_h = 22
    pad_x = 18
    pad_y = 14
    title_bar_h = 34

    img_w = cols * cell_w + pad_x * 2
    img_h = rows_count * cell_h + pad_y * 2 + title_bar_h

    img = Image.new("RGB", (img_w, img_h), default_bg)
    draw = ImageDraw.Draw(img)

    # Terminal window header bar
    draw.rectangle([0, 0, img_w, title_bar_h], fill=(28, 32, 42))
    draw.line([(0, title_bar_h), (img_w, title_bar_h)], fill=(48, 56, 72), width=1)
    for idx, dot_col in enumerate([(255, 95, 86), (255, 189, 46), (39, 201, 63)]):
        cx = 18 + idx * 18
        cy = title_bar_h // 2
        draw.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill=dot_col)

    font_mono = _find_font(
        [r"C:\Windows\Fonts\CascadiaMono.ttf", r"C:\Windows\Fonts\consola.ttf"],
        size=16,
    )
    font_mono_bold = _find_font(
        [r"C:\Windows\Fonts\CascadiaCode.ttf", r"C:\Windows\Fonts\consolab.ttf"],
        size=16,
    )
    font_sym = _find_font([r"C:\Windows\Fonts\seguisym.ttf", r"C:\Windows\Fonts\CascadiaMono.ttf"], size=16)
    font_title = _find_font([r"C:\Windows\Fonts\CascadiaMono.ttf", r"C:\Windows\Fonts\segoeui.ttf"], size=13)

    if lang_slug == "ja":
        cjk_candidates = [r"C:\Windows\Fonts\YuGothM.ttc", r"C:\Windows\Fonts\YuGothR.ttc", r"C:\Windows\Fonts\msyh.ttc"]
    elif lang_slug == "ko":
        cjk_candidates = [r"C:\Windows\Fonts\malgun.ttf", r"C:\Windows\Fonts\YuGothM.ttc"]
    elif lang_slug == "zh-hant":
        cjk_candidates = [r"C:\Windows\Fonts\msjh.ttc", r"C:\Windows\Fonts\msyh.ttc"]
    else:
        cjk_candidates = [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\YuGothM.ttc"]
    font_cjk = _find_font(cjk_candidates, size=16)

    draw.text((84, 9), f"pkscope-tui  •  lang: {lang_slug}", font=font_title, fill=(176, 186, 204))

    for r_idx, row in enumerate(rows):
        y0 = title_bar_h + pad_y + r_idx * cell_h
        y1 = y0 + cell_h
        # Pass 1: paint cell backgrounds first so wide CJK glyphs in pass 2 are never clipped
        for c_idx, cell in enumerate(row):
            bg = _hex_to_rgb(cell.get("bg", ""), default_bg)
            if bg != default_bg:
                x0 = pad_x + c_idx * cell_w
                draw.rectangle([x0, y0, x0 + cell_w, y1], fill=bg)

        # Pass 2: draw block elements and text glyphs
        for c_idx, cell in enumerate(row):
            if cell.get("cont", False):
                continue
            x0 = pad_x + c_idx * cell_w
            fg = _hex_to_rgb(cell.get("fg", ""), default_fg)
            if cell.get("d"):
                fg = tuple(max(40, int(v * 0.65)) for v in fg)

            ch = cell.get("c", " ")
            if not ch or ch == " ":
                continue

            # Crisp geometric block drawing for Pokémon pixel art & progress bars
            if ch == "█":
                draw.rectangle([x0, y0, x0 + cell_w, y1], fill=fg)
                continue
            if ch == "▀":
                draw.rectangle([x0, y0, x0 + cell_w, y0 + cell_h // 2], fill=fg)
                continue
            if ch == "▄":
                draw.rectangle([x0, y0 + cell_h // 2, x0 + cell_w, y1], fill=fg)
                continue
            if ch == "▌":
                draw.rectangle([x0, y0, x0 + cell_w // 2, y1], fill=fg)
                continue
            if ch == "▐":
                draw.rectangle([x0 + cell_w // 2, y0, x0 + cell_w, y1], fill=fg)
                continue

            # Choose glyph font
            cp = ord(ch[0])
            if _is_cjk_char(ch[0]):
                fnt = font_cjk
                ty = y0 + 2
            elif 0x2500 <= cp <= 0x257F:
                fnt = font_mono
                ty = y0 + 2
            elif cp > 0x2600:
                fnt = font_sym
                ty = y0 + 2
            else:
                fnt = font_mono_bold if cell.get("b") else font_mono
                ty = y0 + 2

            draw.text((x0, ty), ch, font=fnt, fill=fg)

    out_webp.parent.mkdir(parents=True, exist_ok=True)
    _save_webp_atomic(img, out_webp, quality=88)


def _save_webp_atomic(img: Image.Image, dest_path: Path, quality: int = 85) -> None:
    """Save a WebP image via a temporary sibling file + replace to avoid Windows lock errors."""
    dest_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = dest_path.with_name(f".{dest_path.stem}.{os.getpid()}.tmp.webp")
    for attempt in range(5):
        try:
            with open(tmp_path, "wb") as f:
                img.save(f, format="WEBP", quality=quality, method=6)
            os.replace(tmp_path, dest_path)
            return
        except OSError:
            if tmp_path.exists():
                try:
                    tmp_path.unlink()
                except OSError:
                    pass
            if attempt == 4:
                raise
            time.sleep(0.15)


def run_tui_screenshot_frames(langs: list[str]) -> None:
    tui_dir = REPO_ROOT / "packages" / "pkscope_tui"
    env = os.environ.copy()
    env["RENDER_TUI_FRAMES"] = "true"
    env["SCREENSHOT_LANGS"] = ",".join(langs)
    dart_exe = shutil.which("dart.bat") or shutil.which("dart") or "dart"
    cmd = [dart_exe, "test", "test/tui_screenshot_frames_test.dart"]
    print(f"[tui] Running {' '.join(cmd)} for {len(langs)} language(s)...")
    res = subprocess.run(cmd, cwd=tui_dir, env=env, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"TUI screenshot frame generation failed (exit {res.returncode}).")


def run_flutter_screenshots(langs: list[str]) -> None:
    env = os.environ.copy()
    env["GENERATE_SCREENSHOTS"] = "true"
    env["SCREENSHOT_LANGS"] = ",".join(langs)
    flutter_exe = shutil.which("flutter.bat") or shutil.which("flutter") or "flutter"
    cmd = [flutter_exe, "test", "test/screenshots/generate_screenshots_test.dart"]
    print(f"[flutter] Running {' '.join(cmd)} for {len(langs)} language(s)...")
    res = subprocess.run(cmd, cwd=REPO_ROOT, env=env, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"Flutter screenshot generation failed (exit {res.returncode}).")


def convert_outputs_to_webp(langs: list[str]) -> None:
    for lang in langs:
        slug = lang.lower()
        raw_dir = RAW_OUTPUT_DIR / slug
        dest_dir = DOCS_SCREENSHOTS_DIR / slug
        if not raw_dir.exists():
            continue
        dest_dir.mkdir(parents=True, exist_ok=True)

        for png_path in sorted(raw_dir.glob("*.png")):
            webp_path = dest_dir / f"{png_path.stem}.webp"
            with Image.open(png_path) as im:
                _save_webp_atomic(im, webp_path, quality=85)

        tui_json = raw_dir / "tui.json"
        if tui_json.exists():
            render_tui_json_to_webp(tui_json, dest_dir / "tui.webp", slug)

    print(f"[webp] Converted screenshots into {DOCS_SCREENSHOTS_DIR.relative_to(REPO_ROOT)}/<lang>/")


def _render_gallery_block(slug: str, base_rel: str) -> str:
    labels = GALLERY_TITLES.get(slug, GALLERY_TITLES["en"])

    lines: list[str] = [SCREENSHOT_MARKER_START]
    lines.append("")
    # 2-column GitHub markdown table for primary views
    lines.append(f"| {labels['home']} | {labels['dex_box']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['home']}]({base_rel}/home.webp) | ![{labels['dex_box']}]({base_rel}/dex_box.webp) |"
    )
    lines.append("")
    lines.append(f"| {labels['pokemon_detail']} | {labels['shiny_hunts_overview']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['pokemon_detail']}]({base_rel}/pokemon_detail.webp) | ![{labels['shiny_hunts_overview']}]({base_rel}/shiny_hunts_overview.webp) |"
    )
    lines.append("")
    lines.append(f"| {labels['ocr_desktop']} | {labels['ocr_scanner']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['ocr_desktop']}]({base_rel}/ocr_desktop.webp) | ![{labels['ocr_scanner']}]({base_rel}/ocr_scanner.webp) |"
    )
    lines.append("")
    lines.append("<details>")
    lines.append(f"<summary>{labels['more']}</summary>")
    lines.append("")
    lines.append(f"| {labels['dex_edit']} | {labels['box_manage']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['dex_edit']}]({base_rel}/dex_edit.webp) | ![{labels['box_manage']}]({base_rel}/box_manage.webp) |"
    )
    lines.append("")
    lines.append(f"| {labels['dex_list']} | {labels['dex_creation']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['dex_list']}]({base_rel}/dex_list.webp) | ![{labels['dex_creation']}]({base_rel}/dex_creation.webp) |"
    )
    lines.append("")
    lines.append(f"| {labels['shiny_hunt_create']} | {labels['shiny_hunts_active']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['shiny_hunt_create']}]({base_rel}/shiny_hunt_create.webp) | ![{labels['shiny_hunts_active']}]({base_rel}/shiny_hunts_active.webp) |"
    )
    lines.append("")
    lines.append(f"| {labels['tui']} | {labels['settings']} |")
    lines.append("| :---: | :---: |")
    lines.append(
        f"| ![{labels['tui']}]({base_rel}/tui.webp) | ![{labels['settings']}]({base_rel}/settings.webp) |"
    )
    lines.append("")
    lines.append("</details>")
    lines.append("")
    lines.append(SCREENSHOT_MARKER_END)
    return "\n".join(lines)


def _inject_gallery(file_path: Path, gallery_block: str) -> bool:
    if not file_path.exists():
        return False
    text = file_path.read_text(encoding="utf-8")
    pattern = re.compile(
        rf"{re.escape(SCREENSHOT_MARKER_START)}.*?{re.escape(SCREENSHOT_MARKER_END)}",
        flags=re.DOTALL,
    )
    if pattern.search(text):
        new_text = pattern.sub(lambda _m: gallery_block, text, count=1)
    else:
        # Append before the next top-level heading after a Screenshots heading, or at end
        return False
    if new_text != text:
        file_path.write_text(new_text, encoding="utf-8")
    return True


def update_all_readmes() -> None:
    updated = 0
    root_readme = REPO_ROOT / "README.md"
    if _inject_gallery(root_readme, _render_gallery_block("en", "docs/screenshots/en")):
        updated += 1

    for lang in ALL_LANGUAGES:
        slug = lang.lower()
        if slug == "en":
            continue
        loc_readme = REPO_ROOT / "locales" / f"README.{slug}.md"
        if _inject_gallery(
            loc_readme,
            _render_gallery_block(slug, f"../docs/screenshots/{slug}"),
        ):
            updated += 1

    print(f"[readme] Updated screenshot gallery blocks in {updated} README file(s).")


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate 13-language PKScope + TUI WebP screenshots and update README galleries."
    )
    parser.add_argument(
        "--langs",
        default=",".join(ALL_LANGUAGES),
        help="Comma-separated language codes (default: all 13).",
    )
    parser.add_argument(
        "--skip-flutter",
        action="store_true",
        help="Skip running Flutter widget screenshot capture.",
    )
    parser.add_argument(
        "--skip-tui",
        action="store_true",
        help="Skip running TUI frame screenshot capture.",
    )
    parser.add_argument(
        "--skip-cache",
        action="store_true",
        help="Skip sprite cache download and OCR encounter generation.",
    )
    parser.add_argument(
        "--update-readmes-only",
        action="store_true",
        help="Only refresh screenshot gallery blocks in README.md and locales/README.*.md.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv or sys.argv[1:])

    if args.update_readmes_only:
        update_all_readmes()
        return 0

    langs = [s.strip() for s in args.langs.split(",") if s.strip()]
    invalid = [l for l in langs if l not in ALL_LANGUAGES]
    if invalid:
        print(f"Unsupported language code(s): {', '.join(invalid)}", file=sys.stderr)
        return 2

    if not args.skip_cache:
        ensure_sprite_cache()

    if not args.skip_tui:
        run_tui_screenshot_frames(langs)

    if not args.skip_flutter:
        run_flutter_screenshots(langs)

    convert_outputs_to_webp(langs)
    update_all_readmes()
    print("[done] Screenshot generation completed cleanly.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
