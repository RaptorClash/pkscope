# PKScope 데이터베이스 생성 파이프라인(`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | **[🇰🇷 한국어](README.ko.md)** | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

이 디렉터리에는 PKScope용 SQLite 참조 데이터베이스 `assets/db/pokedex.sqlite`을 생성하고 최적화하기 위한 완전한 오프라인 데이터 파이프라인이 포함되어 있습니다.

---

## 1. 개요 및 목표

PKScope는 **오프라인 우선(Offline-First)** 철학으로 운영됩니다. 모든 정적 프랜차이즈 데이터(기본 능력치, 대체 형태, 포획률, 리본, 기술 배움표, 출현 정보, 반짝이 제한, 다국어 종 이름, 매칭 볼)는 빌드 시 최적화된 SQLite 데이터베이스에 미리 집계되어 앱과 함께 제공됩니다.

이것은 런타임 네트워크 지연을 제거하고, API 다운타임이나 상위 변경으로 인한 문제로부터 보호하며, 인터넷 연결 없이도 앱의 모든 기능을 사용할 수 있게 합니다.

---

## 2. 요구사항 및 설정

- **Python 3.10+**
- **하위 모듈을 지원하는 Git** 
- 필수 Python 패키지 설치:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Git 하위 모듈 초기화 및 동기화:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. 데이터 소스 및 디렉터리 구조

파이프라인은 신뢰할 수 있는 여러 커뮤니티 및 공식 소스의 데이터를 종합합니다.

```text
tool/data_pipeline/
├── run_pipeline.py                 # All-in-One Runner: Executes all scripts sequentially
├── build_database.py               # Core database compiler script
├── database_constants.py           # Types, generation mappings & ID constants
├── update_pokemon_languages.py     # Synchronizes multi-lingual species names from PokeAPI
├── update_evolutions_db.py         # Evolution tree resolution script
├── update_cap_locks_and_trades.py  # In-game trades and cap/cosplay shiny locks
├── optimize_databases.py           # Index creation, PRAGMA ANALYZE & VACUUM
├── api-data/                       # Git submodule: Official PokeAPI JSON dump
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data (GPL-3.0)
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── cache/web/                      # Gitignored download cache (HTML dumps & Legal_Matching_Pokeballs.xlsx)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
   - 종별 핵심 데이터, 기본 스탯, 형태, 타입, 특성, 기술, 다국어 이름, 진화 체인을 위한 구조화된 JSON 파일.
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - 다국어 리본 및 마크 이름, 설명, 타이틀의 주요 출처.
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - 리본 위치, 마크, 게임 내 교환, 성별 차이, 색이 다른 포켓몬 제한 참고용 독일어 대체 데이터.
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - 세대별 게임 내 교환, 선물 포켓몬, 성별 차이.
5. **커뮤니티 스프레드시트 (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - 각 버전별 잡을 수 있는 포켓몬 매트릭스 및 매칭 볼 미학.

> 다운로드된 HTML 덤프와 `Legal_Matching_Pokeballs.xlsx`는 Git에 **커밋되지 않습니다**; `update_data.py`는 필요할 때 git에서 무시된 `tool/data_pipeline/cache/web/` 디렉토리로 가져옵니다(CI 내에서 `actions/cache`을 통해 내부적으로 캐시됨). 라이선스 범위는 [`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md)를 참조하세요.

---

## 4. 엔드투엔드 파이프라인 실행(올인원 러너)

한 번의 명령으로 전체 파이프라인을 순서대로 실행하려면 `run_pipeline.py`를 실행하세요:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

러너는 자동으로 다음을 조정합니다:
1. `update_data.py` (외부 자산 및 서브모듈 동기화)
2. `build_database.py` (`assets/db/pokedex.sqlite` 생성)
3. `update_pokemon_languages.py` (모든 종에 대해 10개 공식 프랜차이즈 언어를 동기화)
4. `update_evolutions_db.py` (진화 사슬 강화)
5. `update_cap_locks_and_trades.py` (거래 및 특별 형태 잠금 주입)
6. `optimize_databases.py` (커버링 인덱스 생성, `ANALYZE`, `PRAGMA optimize;`, `VACUUM` 실행)

---

## 5. 수동 실행 단계

개별 파이프라인 단계를 실행해야 하는 경우:

### 1단계: 원시 외부 데이터 및 하위 모듈 동기화
```bash
python update_data.py
```

### 2단계: 핵심 데이터베이스 컴파일
```bash
python tool/data_pipeline/build_database.py
```

### 단계 3: 다국어 포켓몬 이름 동기화
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*`lib/i18n/languages.json`에서 프랜차이즈 언어를 동적으로 읽고, 누락된 언어 열(`name_fr`, `name_ja` 등)로 `pokedex.sqlite`를 변경하며, PokeAPI에서 현지화된 이름을 채웁니다.*

### 4단계: 진화 사슬 강화
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### 5단계: 잠금 및 거래 삽입
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### 6단계: 포함 인덱스 생성 및 최적화
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. 데이터베이스 스키마 개요 (`pokedex.sqlite`)

| Table | Description | Key Indexes |
|---|---|---|
| `pokemon` | Core species data for 1,025+ Pokémon including 10 franchise language columns (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `PRIMARY KEY (id)` |
| `forms` | Alternative, Regional, Mega, G-Max forms | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | Regional Pokédex ordering mappings | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | Special groupings (Legendary, Ultra Beasts, etc.) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | Complete learnsets across version groups | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | Abilities and hidden abilities | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encounters` | In-game encounters and location types | `idx_encounters_poke (pokemon_id, version_group)` |
| `evolutions` | Recursive evolution chains | `PRIMARY KEY (species_id)` |
| `ribbons` | Ribbons across all generations | `PRIMARY KEY (id)` |
| `marks` | Marks across all generations | `PRIMARY KEY (id)` |
| `shiny_locks` | Granular shiny locks per game and form | `PRIMARY KEY (pokemon_id, form_name, game_version)` |
| `legal_balls` | Legal Pokéball matrix per generation | `idx_legal_balls_poke (pokemon_id, gen)` |

---

## 7. 검증 및 품질 보증

파이프라인을 실행한 후 생성된 데이터베이스가 모든 테스트 불변성을 충족하는지 확인하세요.

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. 경로 및 코딩 관습

모든 파이프라인 스크립트는 `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
을 통해 상대 경로 해석을 사용합니다.- 절대 시스템 경로를 하드코딩하지 마십시오.
- 모든 정적 참조 데이터는 `assets/db/pokedex.sqlite`에 있어야 합니다.

---

## 9. 선택적 로컬 ML 폼-감지 모델 팩 (`#88`)

`generate_form_ml_model.py`는 선택적으로 다운로드 가능한 ONNX 모델 팩 (`form_mobilenetv3_small.onnx`, `form_embeddings.bin`를 `PKML` v1 형식으로, 2D 스프라이트, 3D HOME 렌더, 공식 아트워크에 걸친 일반 및 반짝이는 다중 프로토타입 임베딩과 함께 `ml_form_manifest.json`)을 구축합니다:

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **로컬 가져오기 테스트:** *로컬 팩(.zip)*를 통해 Scanner 설정 UI에서 직접 `dist_ml/pkscope_form_ml_pack.zip`을 가져오기.
- **OTA 게시 (`data-latest`):** 기존 연속 `data-latest` GitHub 릴리스에 `ml_form_manifest.json`, `form_mobilenetv3_small.onnx`, `form_embeddings.bin` 업로드(이 파일 이름들은 `pokedex-*.sqlite.gz` 또는 `manifest.json`과 충돌하지 않음).
- **단위 테스트 (torch 불필요):**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ```
