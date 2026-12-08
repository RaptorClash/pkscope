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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 - 종 핵심 데이터, 기본 통계, 형태, 유형, 능력, 동작, 다국어 이름 및 진화 사슬에 대한 구조화된 JSON 파일입니다.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - 독일 이름, 리본 및 표시 설명, 성별 차이 및 반짝이는 메커니즘.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - 포괄적인 역사적 리본 목록, 게임 내 거래 및 세대 간 포켓몬 선물이 제공됩니다.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - Kanto에서 Paldea 및 Z-A.
5를 거쳐가는 게임별 선물 및 게임 내 거래. **커뮤니티 스프레드시트(`Legal_Matching_Pokeballs.xlsx`)**:
 - 에디션별로 잡을 수 있는 포켓몬 매트릭스와 어울리는 공의 미학.

---

## 4. 엔드투엔드 파이프라인 실행(올인원 러너)

단일 명령으로 전체 파이프라인을 순서대로 실행하려면 `run_pipeline.py`을 실행합니다.

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

러너는 자동으로 
1을 조정합니다. `update_data.py`(외부 자산 및 하위 모듈 동기화)
2. `build_database.py`(`assets/db/pokedex.sqlite` 생성)
3. `update_pokemon_languages.py`(모든 종에 대한 10개의 공식 프랜차이즈 언어를 모두 동기화합니다)
4. `update_evolutions_db.py`(진화 사슬을 강화함)
5. `update_cap_locks_and_trades.py`(거래 및 특수 양식 잠금 삽입)
6. `optimize_databases.py`(포함 인덱스 생성, `ANALYZE`, `PRAGMA optimize;`, `VACUUM` 실행)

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

### 3단계: 다국어 포켓몬 이름 동기화
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*`lib/i18n/languages.json`에서 프랜차이즈 언어를 동적으로 읽고 `pokedex.sqlite`를 누락된 언어 열(`name_fr`, `name_ja` 등)로 변경하고 PokeAPI에서 현지화된 이름을 채웁니다.*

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

## 6. 데이터베이스 스키마 개요(`pokedex.sqlite`)

| 테이블 | 설명 | 주요 지수 |
|---|---|---|
| `pokemon` | 10개의 프랜차이즈 언어 열(`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `PRIMARY KEY (id)` |
| `forms` | 대안, 지역, 메가, G-Max 형태 | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | 지역 Pokédex 주문 매핑 | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | 특수 그룹(Legendary, Ultra Beasts 등) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | 버전 그룹 전반에 걸쳐 완전한 학습 세트 | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | 능력과 숨겨진 능력 | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encounters` | 게임 내 만남 및 위치 유형 | `idx_encounters_poke (pokemon_id, version_group)` |
| `evolutions` | 재귀적 진화 사슬 | `PRIMARY KEY (species_id)` |
| `ribbons` | 모든 세대에 걸친 리본 | `PRIMARY KEY (id)` |
| `marks` | 모든 세대에 걸친 마크 | `PRIMARY KEY (id)` |
| `shiny_locks` | 게임 및 형태별 세부적인 빛나는 잠금 장치 | `PRIMARY KEY (pokemon_id, form_name, game_version)` |
| `legal_balls` | 세대별 법적 포켓볼 매트릭스 | `idx_legal_balls_poke (pokemon_id, gen)` |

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
을 통해 상대 경로 해석을 사용합니다.- 절대 시스템 경로를 하드코딩하지 마십시오.- 모든 정적 참조 데이터는 `assets/db/pokedex.sqlite`에 있어야 합니다.-