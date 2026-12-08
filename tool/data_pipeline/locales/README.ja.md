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
├── ribbons_guide/                  # Git submodule: Ribbons.Guide reference data
├── Legal_Matching_Pokeballs.xlsx   # Community-curated legal ball combinations
├── custom_encounters.json          # Manual encounter additions and overrides
├── custom_matching_balls.json      # Manual ball aesthetics overrides
└── *.html                          # Offline HTML caches (Bulbapedia, PokéWiki, Bisafans)
```

1. **[PokeAPI](https://pokeapi.co/) (`api-data/`)**:
 - 種のコアデータ、基本ステータス、フォーム、タイプ、能力、技、多言語名、進化チェーンの構造化 JSON ファイル。
2。 **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - ドイツ語の名前、リボンとマークの説明、性別の違い、光沢のあるメカニズム。
3。 **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 - 世代を超えた包括的な歴史的なリボン リスト、ゲーム内トレード、ギフト ポケモン。
4。 **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - カントーからパルデアおよび Z-A 経由でのゲーム固有のギフトとゲーム内トレード。
5。 **コミュニティ スプレッドシート (`Legal_Matching_Pokeballs.xlsx`)**:
 - エディションごとの捕まえられるポケモン マトリックスと一致するボールの美しさ。

---

## 4. エンドツーエンドのパイプライン実行 (オールインワン ランナー)

単一のコマンドでパイプライン全体を順番に実行するには、`run_pipeline.py` を実行します。

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

ランナーは自動的に:
1 を調整します。 `update_data.py` (外部アセットとサブモジュールの同期)
2。 `build_database.py` (`assets/db/pokedex.sqlite` を生成します)
3。 `update_pokemon_languages.py` (すべての種の 10 の公式フランチャイズ言語をすべて同期します)
4。 `update_evolutions_db.py` (進化チェーンを強化)
5。 `update_cap_locks_and_trades.py` (トレードおよび特殊なフォーム ロックを挿入します)
6。 `optimize_databases.py` (カバーインデックスを作成し、`ANALYZE`、`PRAGMA optimize;`、`VACUUM` を実行)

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

### ステップ 3: 多言語のポケモン名を同期する
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*`lib/i18n/languages.json` からフランチャイズ言語を動的に読み取り、欠落している言語列 (`name_fr`、`name_ja` など) を使用して `pokedex.sqlite` を変更します。 PokeAPI からローカライズされた名前を入力します。*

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

## 6. データベース スキーマの概要 (`pokedex.sqlite`)

| 表 | 説明 | 主要なインデックス |
|---|---|---|
| `pokemon` | 10 のフランチャイズ言語列 (`name_de`、`name_en`、`name_fr`、`name_es`、`name_it`、`name_ja`、`name_ko`、 `name_zh_hans`、`name_zh_hant`) | `PRIMARY KEY (id)` |
| `forms` | オルタナティブ、リージョナル、メガ、G-Max フォーム | `idx_forms_poke (pokemon_id)` |
| `dex_orders` | 地域のポケモン図鑑の順序付けマッピング | `idx_dex_orders_poke_dex (pokemon_id, dex_name, order_index)` |
| `special_dexes` | 特別なグループ (伝説、ウルトラビーストなど) | `idx_special_dexes_poke_dex (pokemon_id, dex_name)` |
| `pokemon_moves` | バージョン グループ全体で学習セットを完了する | `idx_pokemon_moves_poke (pokemon_id, version_group)` |
| `pokemon_abilities` | 能力と隠れた能力 | `idx_pokemon_abilities_poke (pokemon_id)` |
| `encounters` | ゲーム内のエンカウントと場所の種類 | `idx_encounters_poke (pokemon_id, version_group)` |
| `evolutions` | 再帰的な進化の連鎖 | `PRIMARY KEY (species_id)` |
| `ribbons` | 世代を超えたリボン | `PRIMARY KEY (id)` |
| `marks` | あらゆる世代のマーク | `PRIMARY KEY (id)` |
| `shiny_locks` | ゲームおよびフォームごとの粒度の高い光沢のあるロック | `PRIMARY KEY (pokemon_id, form_name, game_version)` |
| `legal_balls` | 世代ごとの合法的なモンスターボール マトリックス | `idx_legal_balls_poke (pokemon_id, gen)` |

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
 を介して相対パス解決を利用します。
- 絶対システムパスをハードコーディングしてはいけません。
- すべての静的参照データは `assets/db/pokedex.sqlite` に配置する必要があります。
