# Third-Party Licenses & Data Attribution

> **Note:** This document transparently separates PKScope's own source code license from third-party libraries, Git submodules, and external data references.

---

## 1. PKScope Source Code (`GPL-3.0`)

All original source code in this repository (`lib/`, `packages/`, `tool/`, and tests) is licensed under the **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)**.

---

## 2. Git Submodules & Third-Party Code

| Component | Upstream Repository | License | Usage in PKScope |
| :--- | :--- | :--- | :--- |
| **`tool/data_pipeline/api-data`** | [PokeAPI/api-data](https://github.com/PokeAPI/api-data) | **BSD-3-Clause** | Static Pokémon species, moves, abilities, forms, and encounters JSON dump |
| **`tool/data_pipeline/ribbons_guide`** | [SlyAceZeta/Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) | **GPL-3.0** | Primary source for Ribbon & Mark names, descriptions, and titles (multi-language) |
| **`PKHeX.Core`** (NuGet package in `tool/data_pipeline/mgdb_exporter`) | [kwsch/PKHeX](https://github.com/kwsch/PKHeX) | **GPL-3.0** | Event distribution metadata exporter |
| **Dart & Flutter Packages** | `pubspec.yaml` & `packages/*/pubspec.yaml` | Permissive (**MIT**, **BSD-3-Clause**, **Apache-2.0**) | Runtime & tooling dependencies. Full license texts are viewable in-app under **Settings → Credits → Open-Source Licenses**. |

---

## 3. Database (`assets/db/pokedex.sqlite`) & External Data References

PKScope strictly separates its `GPL-3.0` source code from third-party reference content. Where third-party wiki text or fallback descriptions are compiled into `assets/db/pokedex.sqlite`, those entries remain subject to their respective upstream licenses rather than `GPL-3.0`:

### Creative Commons Attribution-NonCommercial-ShareAlike Sources

* **[PokéWiki](https://www.pokewiki.de/)** — **[CC BY-NC-SA 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/de/)**
  * Used as fallback source for German ribbon locations (`location_de`), mark/ribbon gap-filling where `Ribbons.Guide` has missing fields, in-game trades, N's Pokémon, gender differences, and shiny-lock references.
  * Raw HTML dumps are **not** redistributed in this repository; they are downloaded locally or into an internal CI build cache (`tool/data_pipeline/cache/web/`).
* **[Bulbapedia](https://bulbapedia.bulbagarden.net/)** — **[CC BY-NC-SA 2.5](https://creativecommons.org/licenses/by-nc-sa/2.5/)**
  * Used for gift Pokémon, in-game trades, gender differences, and catch rate / breeding mechanic formulas.
  * Raw HTML dumps are **not** redistributed in this repository.

> Because `CC BY-NC-SA` restricts commercial use, any portion of `pokedex.sqlite` containing attributed text from PokéWiki or Bulbapedia must **not** be treated as `GPL-3.0`-licensed content.

### Factual & Community References

* **[Bisafans](https://www.bisafans.de/)** — Factual reference for game-specific guides and gift Pokémon verification (no Bisafans HTML files are stored or downloaded by the pipeline).
* **[Blue Moon Falls](https://bluemoonfalls.com/pages/shinies/gen-1-shiny-hunting)** — Generation 1 DV Shiny Hunting mechanics reference.
* **[Glitch City Wiki](https://glitchcity.wiki/wiki/Guides:Mail_Writer_Codes)** — Generation 2 Mail Writer / ACE reference.
* **[Matching Balls Guide (Community Spreadsheet)](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit)** — Curated legal & aesthetic Poké Ball recommendations (downloaded on demand into `tool/data_pipeline/cache/web/`, not committed to Git).
* **[Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v)** — Regional Living Dex ordering inspiration.

---

## 4. Trademarks & Runtime Assets Disclaimer

* **Pokémon**, **Pokémon** character names, and all related trademarks are trademarks and copyrights of **Nintendo**, **Creatures Inc.**, and **GAME FREAK inc.**
* **PKScope** is an independent, non-commercial, open-source fan project and is **not** affiliated with, endorsed by, or sponsored by Nintendo, Creatures Inc., or GAME FREAK inc.
* Pokémon sprites and artworks are fetched at runtime from external PokéAPI/GitHub sources (and Ribbon images from `Ribbons.Guide`) and are not bundled inside the repository source tree.
