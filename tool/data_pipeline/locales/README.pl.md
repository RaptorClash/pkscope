# Potok Generowania Bazy Danych PKScope (`tool/data_pipeline/`)

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | **[🇵🇱 Polski](README.pl.md)** | [🇷🇺 Русский](README.ru.md)

Ten katalog zawiera kompletny offline'owy pipeline danych do generowania i optymalizacji referencyjnej bazy danych SQLite `assets/db/pokedex.sqlite` dla PKScope.

---

## 1. Przegląd i cele

PKScope działa w filozofii **Offline-First**. Wszystkie statyczne dane franczyzy (bazowe statystyki, alternatywne formy, wskaźniki złapania, wstążki, zestawy nauki ruchów, spotkania, blokady shiny, wielojęzyczne nazwy gatunków i dopasowane kule) są wstępnie zebrane w zoptymalizowanej bazie danych SQLite w czasie kompilacji i dołączone do aplikacji.

To eliminuje opóźnienia sieciowe podczas działania, chroni przed przestojami API lub awariami zmian w górnym strumieniu i pozwala na pełną funkcjonalność aplikacji bez połączenia z internetem.

---

## 2. Wymagania i konfiguracja

- **Python 3.10+**
- **Git** z obsługą podmodułów
- Zainstaluj wymagane pakiety Pythona:
 ```bash
  pip install beautifulsoup4 openpyxl requests translators deep-translator
  ```
- Inicjuj i synchronizuj podmoduły git:
 ```bash
  git submodule update --init --recursive
  ```

---

## 3. Źródła danych i struktura katalogów

Potok syntetyzuje dane z wielu zaufanych społeczności i oficjalnych źródeł:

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
 - Ustrukturyzowane pliki JSON zawierające podstawowe dane gatunku, podstawowe statystyki, formy, typy, zdolności, ruchy, wielojęzyczne nazwy i łańcuchy ewolucji.
2. **[PokéWiki](https://www.pokewiki.de/) (`*.html`)**:
 - Niemieckie nazwy, opisy wstążek i znaków, różnice płci i mechanika świecenia.
3. **[Bulbapedia](https://bulbapedia.bulbagarden.net/) (`*.html`)**:
 — Obszerne historyczne listy wstążek, transakcje w grze i Pokémony będące prezentami dla pokoleń.
4. **[Bisafans](https://www.bisafans.de/) (`*.html`)**:
 - Prezenty i transakcje w grze od Kanto do Paldea i Z-A.
5. **Arkusz kalkulacyjny społeczności (`Legal_Matching_Pokeballs.xlsx`)**:
 - Matryca Pokémonów do złapania według edycji i pasująca estetyka piłki.

---

## 4. Kompleksowe wykonanie rurociągu (wszystko w jednym)

Aby uruchomić cały potok po kolei za pomocą jednego polecenia, uruchom `run_pipeline.py`:

```bash
# Full pipeline (Scrapers + Submodules + DB Build + Multi-Language + Optimization):
python tool/data_pipeline/run_pipeline.py

# Offline compilation only (skip web downloads / re-scraping):
python tool/data_pipeline/run_pipeline.py --skip-download
```

Biegacz automatycznie koordynuje:
1. `update_data.py` (synchronizacja zasobów zewnętrznych i podmodułów) 
2. `build_database.py` (generuje `assets/db/pokedex.sqlite`) 
3. `update_pokemon_languages.py` (synchronizuje wszystkie 10 oficjalnych języków franczyzowych dla wszystkich gatunków) 
4. `update_evolutions_db.py` (wzbogaca łańcuchy ewolucji)
5. `update_cap_locks_and_trades.py` (wstawia blokady handlowe i specjalne) 
6. `optimize_databases.py` (tworzy indeksy pokrywające, uruchamia `ANALYZE`, `PRAGMA optymalizacji;`, `VACUUM`)

---

## 5. Kroki wykonania ręcznego

Jeśli chcesz uruchomić poszczególne etapy potoku:

### Krok 1: Synchronizuj surowe dane zewnętrzne i moduły podrzędne
```bash
python update_data.py
```

### Krok 2: Skompiluj podstawową bazę danych
```bash
python tool/data_pipeline/build_database.py
```

### Krok 3: Synchronizuj wielojęzyczne nazwy Pokémon
```bash
python tool/data_pipeline/update_pokemon_languages.py
```
*Dynamicznie odczytuje języki franczyzowe z `lib/i18n/languages.json`, zmienia `pokedex.sqlite` z brakującymi kolumnami językowymi (`name_fr`, `name_ja` itp.) i wypełnia zlokalizowane nazwy z PokeAPI.*

### Krok 4: Wzbogać łańcuchy ewolucji
```bash
python tool/data_pipeline/update_evolutions_db.py
```

### Krok 5: Wstrzykiwanie blokad i transakcji
```bash
python tool/data_pipeline/update_cap_locks_and_trades.py
```

### Krok 6: Utwórz indeksy pokrywające i optymalizuj
```bash
python tool/data_pipeline/optimize_databases.py
```

---

## 6. Przegląd schematu bazy danych (`pokedex.sqlite`)

| Tabela | Opis | Kluczowe indeksy |
|---|---|---|
| `pokemony` | Podstawowe dane o gatunkach dla ponad 1025 Pokémonów, w tym 10 kolumn w języku franczyzowym (`name_de`, `name_en`, `name_fr`, `name_es`, `name_it`, `name_ja`, `name_ko`, `name_zh_hans`, `name_zh_hant`) | `KLUCZ PODSTAWOWY (id)` |
| „formy” | Formy alternatywne, regionalne, mega, G-Max | `idx_forms_poke (pokemon_id)` |
| `zamówienia_dex` | Regionalne zamawianie map Pokédexu | `idx_dex_orders_poke_dex (pokemon_id, nazwa_dexu, indeks_zamówienia)` |
| `specjalne_deksy` | Grupy specjalne (Legendarne, Ultra Bestie itp.) | `idx_special_dexes_poke_dex (idx_special_dexes_poke_dex (idx_pokemon, nazwa_dex)` |
| `pokemon_ruchy` | Kompletne zestawy uczenia się dla grup wersji | `idx_pokemon_moves_poke (pokemon_id, grupa_wersji)` |
| `umiejętności_pokemonów` | Zdolności i ukryte zdolności | `idx_pokemon_abilities_poke (pokemon_id)` |
| „spotkania” | Spotkania w grze i typy lokalizacji | `idx_encounters_poke (pokemon_id, grupa_wersji)` |
| „ewolucje” | Rekurencyjne łańcuchy ewolucji | `KLUCZ PODSTAWOWY (id_gatunku)` |
| „wstążki” | Wstążki wszystkich pokoleń | `KLUCZ PODSTAWOWY (id)` |
| `znaki` | Znaki we wszystkich pokoleniach | `KLUCZ PODSTAWOWY (id)` |
| `błyszczące_loki` | Granulowane błyszczące zamki na grę i formę | `KLUCZ PODSTAWOWY (id_pokemona, nazwa_formy, wersja_gry)` |
| `kulki_legalne` | Legalna matryca Pokéballa na pokolenie | `idx_legal_balls_poke (pokemon_id, gen)` |

---

## 7. Weryfikacja i zapewnienie jakości

Po uruchomieniu potoku upewnij się, że wygenerowana baza danych spełnia wszystkie niezmienniki testowe:

```powershell
flutter test test/database/
flutter test test/db/
flutter test test/services/shiny_lock_service_test.dart
flutter test test/screens/pokemon_info/catch_rate_calculator_test.dart
```

---

## 8. Konwencje dotyczące ścieżek i kodowania

Wszystkie skrypty pipeline wykorzystują rozwiązywanie ścieżek względnych za pomocą `pathlib.Path`:
```python
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent
```
- Nigdy nie stosuj twardego kodowania absolutnych ścieżek systemowych.
- Wszystkie statyczne dane odniesienia muszą znajdować się w `assets/db/pokedex.sqlite`.
