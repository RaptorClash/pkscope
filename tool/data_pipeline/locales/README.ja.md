# PKScope データベース生成パイプライン (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | **[🇯🇵 日本語](README.ja.md)** | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

このディレクトリには、PKScope 用の SQLite 参照データベース `assets/db/pokedex.sqlite` を生成および最適化するための完全なオフライン データ パイプラインが含まれています。

---

## 1. 概要と目的

PKScope は **オフラインファースト** の理念で運用されます。すべての静的フランチャイズデータ（基本ステータス、別フォーム、捕獲率、リボン、技習得リスト、出現情報、色違いロック、多言語種族名、および対応ボール）は、ビルド時に最適化された SQLite データベースに事前集約され、アプリとともに配布されます。

これにより、実行時のネットワーク遅延を排除し、API のダウンタイムや上流変更による問題から保護し、インターネット接続なしでもアプリの全機能を利用可能にします。

---

## 2. 必要条件とセットアップ

- **Python 3.10+**
- サブモジュールサポート付き **Git**
- 必要な Python パッケージをインストールします:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- git サブモジュールを初期化して同期します:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. データソースとディレクトリ構造

パイプラインは、複数の信頼できるコミュニティおよび公式ソースからのデータを合成します。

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
   - 種族の基本データ、基礎ステータス、フォルム、タイプ、特性、技、多言語名、進化チェーンの構造化されたJSONファイル。
2. **[Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`ribbons_guide/`, GPL-3.0)**:
   - 多言語のリボン＆マークの名前、説明、タイトルの主要な情報源。
3. **[PokéWiki](https://www.pokewiki.de/) (`cache/web/*.html`, CC BY-NC-SA 3.0)**:
   - リボンの場所、マーク、ゲーム内交換、性別の違い、色違いロック参照に関するドイツ語の補足データ。
4. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`cache/web/*.html`, CC BY-NC-SA 2.5)**:
   - ゲーム内交換、プレゼントポケモン、および世代を通じた性別差。
5. **Community Spreadsheet (`cache/web/Legal_Matching_Pokeballs.xlsx`)**:
   - エディションごとの捕まえられるポケモンのマトリックスと対応するボールのデザイン。

> ダウンロードされたHTMLダンプと`Legal_Matching_Pokeballs.xlsx`は**Gitにコミットされません**；`update_data.py`は必要に応じてgitignoreされた`tool/data_pipeline/cache/web/`ディレクトリにそれらを取得します（`actions/cache`を通じてCI内で内部的にキャッシュされます）。ライセンスの範囲については[`THIRD_PARTY_LICENSES.md`](../../../THIRD_PARTY_LICENSES.md)を参照してください。

---

## 4. エンドツーエンドのパイプライン実行 (オールインワン ランナー)

単一のコマンドでパイプライン全体を順番に実行するには、`run_pipeline.py` を実行します:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

ランナーは自動的に以下を調整します:
1. `update_data.py` (外部アセットおよびサブモジュールの同期)
2. `build_database.py` (`assets/db/pokedex.sqlite` を生成)
3. `update_pokemon_languages.py` (全10公式フランチャイズ言語を全種族で同期)
4. `update_evolutions_db.py` (進化チェーンを充実)
5. `update_cap_locks_and_trades.py` (トレードおよび特殊フォームのロックを注入)
6. `optimize_databases.py` (カバリングインデックスを作成し、`ANALYZE`, `PRAGMA optimize;`, `VACUUM` を実行)

---

## 5. 手動実行手順

個別のパイプライン ステップを実行する必要がある場合:

### ステップ 1: 未加工の外部データとサブモジュールを同期する
```bash
python update_data.py
```

### ステップ 2: コア データベースをコンパイルする
```bash
python tool/data_pipeline/build_database.py
```

### ステップ3：多言語ポケモン名を同期
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*フランチャイズの言語を`lib/i18n/languages.json`から動的に読み取り、欠落している言語列（`name_fr`、`name_ja`など）で`pokedex.sqlite`を変更し、PokeAPIからローカライズされた名前を入力します。*

### ステップ 4: 進化チェーンを強化する
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### ステップ 5: ロックとトレードの挿入
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### ステップ 6: カバリングインデックスの作成と
```bash
python tool/data_pipeline/optimize_databases.py
``` の最適化

---

## 6. データベーススキーマの概要 (`pokedex.sqlite`)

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

## 7. 検証と品質保証

パイプラインを実行した後、生成されたデータベースがすべてのテストの不変条件を満たしていることを確認します。

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. パスとコーディング規約

すべてのパイプラインスクリプトは、`pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
 を介して相対パス解決を使用します。- 絶対システムパスをハードコーディングしないでください。- すべての静的参照データは `assets/db/pokedex.sqlite` に配置する必要があります。

---

## 9. オプションのローカルMLフォーム検出モデルパック (`#88`)

`generate_form_ml_model.py` は、オプションのダウンロード可能なONNXモデルパックを構築します (`form_mobilenetv3_small.onnx`, `form_embeddings.bin` が `PKML` v1形式で、2Dスプライト、3D HOMEレンダリング、公式アートワークにわたる通常 & シャイニーマルチプロトタイプ埋め込み、および `ml_form_manifest.json`)。

```bash
pip install torch torchvision onnx onnxruntime pillow numpy requests
python tool/data_pipeline/generate_form_ml_model.py --model-version 2026.12.1 --create-zip
```

- **ローカルインポートテスト:** スキャナー設定UIで *Local Pack (.zip)* を通じて `dist_ml/pkscope_form_ml_pack.zip` を直接インポートします。

- **OTA公開 (`data-latest`):** 既存のローリング `data-latest` GitHubリリースに `ml_form_manifest.json`, `form_mobilenetv3_small.onnx`, `form_embeddings.bin` をアップロードします（これらのファイル名は `pokedex-*.sqlite.gz` や `manifest.json` と衝突しません）。

- **ユニットテスト（torch不要）:**
  ```bash
  python -m unittest tool/data_pipeline/test_generate_form_ml_model.py
  ``` 
