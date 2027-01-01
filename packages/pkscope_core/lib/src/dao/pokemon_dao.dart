import 'dart:convert';
import 'package:sqflite_common/sqlite_api.dart';
import '../models/pokemon.dart';
import '../models/special_dex_models.dart';
import '../models/ribbon.dart';

/// Data Access Object providing read-only query operations and in-memory caching
/// for reference Pokédex data (`pokedex.sqlite`).
class PokemonDao {
  final Future<Database> Function() _getDatabase;
  final void Function(String message)? onLog;

  PokemonDao(this._getDatabase, {this.onLog});

  // In-memory caches for static pokedex reference data to eliminate repeated SQLite querying
  List<Ribbon>? _cachedRibbons;
  final Map<int, List<String>> _versionGroupsCache = {};
  final Map<int, Map<String, dynamic>?> _evolutionChainCache = {};
  final Map<String, Map<String, dynamic>?> _matchingBallsCache = {};
  final Map<int, Map<String, Map<String, List<String>>>?> _encountersCache = {};
  final Map<int, int> _defaultLevelsCache = {};
  final Map<int, List<String>> _shinyCategoriesCache = {};
  final Map<int, int> _basePokemonIdCache = {};
  List<Map<String, dynamic>>? _cachedShinyLocks;
  Map<String, Map<String, String>>? _cachedLocationNames;
  static final RegExp _floorSuffixRegex = RegExp(r'\s*\(.*\)');

  /// Clears in-memory caches of static reference data.
  void clearMemoryCache() {
    _cachedRibbons = null;
    _cachedShinyLocks = null;
    _cachedLocationNames = null;
    _versionGroupsCache.clear();
    _evolutionChainCache.clear();
    _matchingBallsCache.clear();
    _encountersCache.clear();
    _defaultLevelsCache.clear();
    _shinyCategoriesCache.clear();
    _basePokemonIdCache.clear();
  }

  /// Returns all shiny locks defined for [pokemonId] from reference SQLite database.
  Future<List<Map<String, dynamic>>> getShinyLocks(int pokemonId) async {
    final allLocks = await getAllShinyLocks();
    return allLocks
        .where((lock) => (lock['pokemon_id'] as num?)?.toInt() == pokemonId)
        .toList();
  }

  /// Returns all shiny locks recorded in the reference database.
  Future<List<Map<String, dynamic>>> getAllShinyLocks() async {
    if (_cachedShinyLocks != null) return _cachedShinyLocks!;

    try {
      final db = await _getDatabase();
      final results = await db.query('shiny_locks');
      _cachedShinyLocks = results;
      return _cachedShinyLocks!;
    } catch (e) {
      onLog?.call('Database query for shiny_locks failed: $e');
      return const [];
    }
  }

  /// Returns all Pokémon from the reference database including their forms.
  Future<List<Pokemon>> getAllPokemon() async {
    final db = await _getDatabase();
    final pokeMaps = await db.query('pokemon');
    final formMaps = await db.query('forms');

    Map<int, List<PokemonForm>> formsByPoke = {};
    for (var f in formMaps) {
      int pId = (f['pokemon_id'] as num?)?.toInt() ?? 0;
      formsByPoke.putIfAbsent(pId, () => []).add(PokemonForm.fromMap(f));
    }

    return pokeMaps
        .map(
          (p) => Pokemon.fromMap(
            p,
            formsByPoke[(p['id'] as num?)?.toInt() ?? 0] ?? [],
          ),
        )
        .toList();
  }

  /// Returns an index mapping of all regional and special Pokédex names to ordered lists of Pokémon IDs.
  Future<Map<String, List<int>>> getAllDexOrders() async {
    final db = await _getDatabase();
    final maps = await db.query(
      'dex_orders',
      orderBy: 'dex_name ASC, order_index ASC',
    );

    Map<String, List<int>> result = {};
    for (var m in maps) {
      String dexName = m['dex_name']?.toString() ?? '';
      int pId = (m['pokemon_id'] as num?)?.toInt() ?? 0;
      result.putIfAbsent(dexName, () => []).add(pId);
    }

    final specialMaps = await db.query('special_dexes');
    for (var m in specialMaps) {
      String dexName = m['dex_name']?.toString().replaceAll('-', '_') ?? '';
      int pId = (m['pokemon_id'] as num?)?.toInt() ?? 0;
      result.putIfAbsent(dexName, () => []).add(pId);
    }

    result['national_overall'] = result['paldea_national'] ?? [];
    return result;
  }

  /// Returns a map associating Pokéball identifiers with their icon URLs.
  Future<Map<String, String>> getBallUrls() async {
    final db = await _getDatabase();
    final maps = await db.query('ball_urls');
    Map<String, String> result = {};
    for (var m in maps) {
      result[m['ball_name']?.toString() ?? ''] =
          m['image_url']?.toString() ?? '';
    }
    return result;
  }

  /// Returns wild encounter locations and methods for [pokemonId] grouped by generation and version.
  Future<Map<String, Map<String, List<String>>>?> getEncounters(
    int pokemonId,
  ) async {
    if (_encountersCache.containsKey(pokemonId)) {
      return _encountersCache[pokemonId];
    }
    final db = await _getDatabase();
    final maps = await db.query(
      'encounters',
      where: 'pokemon_id = ?',
      whereArgs: [pokemonId],
    );

    if (maps.isEmpty) {
      _encountersCache[pokemonId] = null;
      return null;
    }

    Map<String, Map<String, List<String>>> result = {};
    for (var map in maps) {
      String gen = map['gen']?.toString() ?? '';
      String version = map['version']?.toString() ?? '';
      String locData = map['location_data']?.toString() ?? '';

      result.putIfAbsent(gen, () => {});
      result[gen]![version] = locData.split('|||||');
    }
    _encountersCache[pokemonId] = result;
    return result;
  }

  /// Returns the parsed JSON evolution chain for [chainId], or `null` if not found.
  Future<Map<String, dynamic>?> getEvolutionChain(int chainId) async {
    if (chainId == -1) return null;
    if (_evolutionChainCache.containsKey(chainId)) {
      return _evolutionChainCache[chainId];
    }
    final db = await _getDatabase();
    final maps = await db.query(
      'evolutions',
      where: 'chain_id = ?',
      whereArgs: [chainId],
    );
    if (maps.isNotEmpty) {
      final res = jsonDecode(maps.first['chain_json']?.toString() ?? '{}');
      _evolutionChainCache[chainId] = res;
      return res;
    }
    _evolutionChainCache[chainId] = null;
    return null;
  }

  /// Builds the ordered, deduplicated list of `matching_balls.unique_id`
  /// lookup candidates for [uniqueId].
  ///
  /// Resolution order:
  /// 1. Exact trimmed [uniqueId]
  /// 2. Instance suffix stripped (`__.*`, e.g. `638_normal__1` -> `638_normal`)
  /// 3. Special (`_special_`) skips directly to `<id>_normal`; gender suffixes
  ///    (`_normal_m`/`_f`, `_m`/`_f`, `_male`/`_female`) resolve across short
  ///    and long variants and their base form
  /// 4. `<pokemonId>_normal` when a numeric species prefix is present
  ///
  /// Intentionally does not fall back to `<pokemonId>_%`.
  static List<String> buildMatchingBallLookupCandidates(String uniqueId) {
    final trimmed = uniqueId.trim();
    if (trimmed.isEmpty) return const [];

    final candidates = <String>[];
    void addCandidate(String value) {
      if (value.isNotEmpty && !candidates.contains(value)) {
        candidates.add(value);
      }
    }

    addCandidate(trimmed);

    final instanceIdx = trimmed.indexOf('__');
    final base = instanceIdx >= 0 ? trimmed.substring(0, instanceIdx) : trimmed;
    addCandidate(base);

    String? pid;
    if (RegExp(r'^\d+$').hasMatch(base)) {
      pid = base;
    } else {
      final pidMatch = RegExp(r'^(\d+)_').firstMatch(base);
      pid = pidMatch?.group(1);
    }

    if (!base.contains('_special_')) {
      if (base.endsWith('_normal_m') || base.endsWith('_normal_f')) {
        final isMale = base.endsWith('_m');
        if (pid != null) {
          addCandidate('${pid}_${isMale ? 'm' : 'f'}');
          addCandidate('${pid}_${isMale ? 'male' : 'female'}');
          addCandidate('${pid}_normal');
        }
      } else if (base.endsWith('_m') || base.endsWith('_f')) {
        final isMale = base.endsWith('_m');
        final stem = base.substring(0, base.length - 2);
        if (stem.isNotEmpty) {
          addCandidate('${stem}_${isMale ? 'male' : 'female'}');
          if (stem.contains('_')) {
            addCandidate(stem);
          }
        }
      } else if (base.endsWith('_male') || base.endsWith('_female')) {
        final isMale = base.endsWith('_male');
        final stem = base.substring(0, base.length - (isMale ? 5 : 7));
        if (stem.isNotEmpty) {
          addCandidate('${stem}_${isMale ? 'm' : 'f'}');
          if (stem.contains('_')) {
            addCandidate(stem);
          }
        }
      }
    }

    if (pid != null) {
      addCandidate('${pid}_normal');
    }

    return candidates;
  }

  /// Returns legal and recommended Pokéball lists for [uniqueId] in normal and shiny variations.
  Future<Map<String, dynamic>?> getMatchingBalls(String uniqueId) async {
    if (_matchingBallsCache.containsKey(uniqueId)) {
      return _matchingBallsCache[uniqueId];
    }
    final candidates = buildMatchingBallLookupCandidates(uniqueId);
    if (candidates.isEmpty) {
      _matchingBallsCache[uniqueId] = null;
      return null;
    }

    final db = await _getDatabase();
    final placeholders = List.filled(candidates.length, '?').join(',');
    final maps = await db.query(
      'matching_balls',
      where: 'unique_id IN ($placeholders)',
      whereArgs: candidates,
    );
    if (maps.isNotEmpty) {
      final byId = <String, Map<String, Object?>>{
        for (final row in maps)
          if (row['unique_id'] != null) row['unique_id'].toString(): row,
      };
      Map<String, Object?>? bestRow;
      for (final candidate in candidates) {
        final match = byId[candidate];
        if (match != null) {
          bestRow = match;
          break;
        }
      }
      if (bestRow != null) {
        String nb = bestRow['normal_balls']?.toString() ?? 'any_ball';
        String sb = bestRow['shiny_balls']?.toString() ?? 'any_ball';
        final res = {
          'normal': nb == 'any_ball' ? [] : nb.split(','),
          'shiny': sb == 'any_ball' ? [] : sb.split(','),
        };
        _matchingBallsCache[uniqueId] = res;
        return res;
      }
    }
    _matchingBallsCache[uniqueId] = null;
    return null;
  }

  Future<List<int>?> getGen1BaseStats(int pokemonId) async {
    final db = await _getDatabase();
    final maps = await db.query(
      'gen1_base_stats',
      where: 'id = ?',
      whereArgs: [pokemonId],
    );
    if (maps.isNotEmpty) {
      final m = maps.first;
      return [
        (m['hp'] as num).toInt(),
        (m['atk'] as num).toInt(),
        (m['def'] as num).toInt(),
        (m['spc'] as num).toInt(),
        (m['spe'] as num).toInt(),
      ];
    }
    return null;
  }

  Future<Map<int, Map<String, dynamic>>> getGen12PreEvolutions() async {
    final db = await _getDatabase();
    final maps = await db.query('gen12_pre_evolutions');
    Map<int, Map<String, dynamic>> result = {};
    for (var m in maps) {
      result[(m['id'] as num).toInt()] = {
        'pre': (m['pre_id'] as num).toInt(),
        'req': m['req'].toString(),
      };
    }
    return result;
  }

  Future<int> getDefaultLevel(int pokemonId) async {
    if (_defaultLevelsCache.containsKey(pokemonId)) {
      return _defaultLevelsCache[pokemonId]!;
    }
    final db = await _getDatabase();
    final maps = await db.query(
      'default_levels',
      where: 'pokemon_id = ?',
      whereArgs: [pokemonId],
    );
    final res = maps.isNotEmpty ? (maps.first['default_level'] as num).toInt() : 15;
    _defaultLevelsCache[pokemonId] = res;
    return res;
  }

  Future<List<String>> getShinyCategories(int pokemonId) async {
    if (_shinyCategoriesCache.containsKey(pokemonId)) {
      return _shinyCategoriesCache[pokemonId]!;
    }
    final db = await _getDatabase();
    final maps = await db.query(
      'shiny_categories',
      where: 'pokemon_id = ?',
      whereArgs: [pokemonId],
    );
    final res = maps.map((m) => m['category'] as String).toList();
    _shinyCategoriesCache[pokemonId] = res;
    return res;
  }

  /// Returns the total number of moves stored in the `moves` table using `SELECT COUNT(*)`.
  Future<int> getMovesCount() async {
    final db = await _getDatabase();
    final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM moves');
    return (res.first['cnt'] as num?)?.toInt() ?? 0;
  }

  /// Returns the total number of abilities stored in the `abilities` table using `SELECT COUNT(*)`.
  Future<int> getAbilitiesCount() async {
    final db = await _getDatabase();
    final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM abilities');
    return (res.first['cnt'] as num?)?.toInt() ?? 0;
  }

  Future<List<PokeAbility>> getAllAbilities() async {
    final db = await _getDatabase();
    final maps = await db.query('abilities', orderBy: 'id ASC');
    return maps
        .map(
          (m) => PokeAbility(
            id: m['id'] as int,
            nameDe: m['name_de'] as String,
            nameEn: m['name_en'] as String,
            descDe: m['desc_de'] as String,
            descEn: m['desc_en'] as String,
          ),
        )
        .toList();
  }

  Future<List<PokeMove>> getAllMoves() async {
    final db = await _getDatabase();
    final maps = await db.query('moves', orderBy: 'id ASC');
    return maps
        .map(
          (m) => PokeMove(
            id: m['id'] as int,
            nameDe: m['name_de'] as String,
            nameEn: m['name_en'] as String,
            type: m['type'] as String,
            power: m['power'] as int? ?? 0,
            accuracy: m['accuracy'] as int? ?? 0,
            pp: m['pp'] as int? ?? 0,
            damageClass: m['damage_class'] as String,
            descDe: m['desc_de'] as String,
            descEn: m['desc_en'] as String,
          ),
        )
        .toList();
  }

  Future<List<PokemonLearnset>> getPokemonForMove(int moveId) async {
    final db = await _getDatabase();
    final maps = await db.query(
      'pokemon_moves',
      where: 'move_id = ?',
      whereArgs: [moveId],
    );
    return maps
        .map(
          (m) => PokemonLearnset(
            pokemonId: m['pokemon_id'] as int,
            learnMethod: m['learn_method'] as String,
            levelLearned: m['level_learned'] as int,
            versionGroup: m['version_group'] as String,
          ),
        )
        .toList();
  }

  Future<List<PokemonLearnset>> getPokemonForAbility(int abilityId) async {
    final db = await _getDatabase();
    final maps = await db.query(
      'pokemon_abilities',
      where: 'ability_id = ?',
      whereArgs: [abilityId],
    );
    return maps
        .map(
          (m) => PokemonLearnset(
            pokemonId: m['pokemon_id'] as int,
            learnMethod: 'ability',
            levelLearned: 0,
            versionGroup: 'all',
            isHiddenAbility: (m['is_hidden'] as int) == 1,
          ),
        )
        .toList();
  }

  Future<List<Ribbon>> getAllRibbons() async {
    if (_cachedRibbons != null) {
      return _cachedRibbons!;
    }
    final db = await _getDatabase();
    final maps = await db.query('ribbons');
    _cachedRibbons = maps.map((m) => Ribbon.fromMap(m)).toList();
    return _cachedRibbons!;
  }

  Future<List<String>> getAvailableVersionGroups(int pokemonId) async {
    if (_versionGroupsCache.containsKey(pokemonId)) {
      return _versionGroupsCache[pokemonId]!;
    }
    final db = await _getDatabase();
    final maps = await db.query(
      'pokemon_moves',
      columns: ['version_group'],
      where: 'pokemon_id = ?',
      whereArgs: [pokemonId],
      distinct: true,
    );
    final res = maps.map((m) => m['version_group'] as String).toList();
    _versionGroupsCache[pokemonId] = res;
    return res;
  }

  Future<int> getBasePokemonId(int chainId) async {
    if (chainId == -1) return -1;
    if (_basePokemonIdCache.containsKey(chainId)) {
      return _basePokemonIdCache[chainId]!;
    }
    final db = await _getDatabase();
    final maps = await db.query(
      'evolutions',
      where: 'chain_id = ?',
      whereArgs: [chainId],
    );
    int baseId = -1;
    if (maps.isNotEmpty) {
      final data = jsonDecode(maps.first['chain_json']?.toString() ?? '{}');
      if (data['species_id'] != null) {
        baseId = (data['species_id'] as num).toInt();
      }
    }
    _basePokemonIdCache[chainId] = baseId;
    return baseId;
  }

  Future<List<Map<String, dynamic>>> getSpecialObtainables() async {
    final db = await _getDatabase();
    return await db.query('special_obtainable');
  }

  /// Retrieves localized gender difference descriptions for a given [pokemonId],
  /// or `null` if the Pokémon species does not exhibit gender differences.
  Future<Map<String, String>?> getGenderDifference(int pokemonId) async {
    if (pokemonId <= 0) return null;
    final db = await _getDatabase();
    final res = await db.query(
      'gender_differences',
      where: 'pokemon_id = ?',
      whereArgs: [pokemonId],
      limit: 1,
    );
    if (res.isNotEmpty) {
      return {
        'de': res.first['difference_de']?.toString() ?? '',
        'en': res.first['difference_en']?.toString() ?? '',
      };
    }
    return null;
  }

  /// Extracts the canonical location key from a raw encounter location entry.
  static String extractCanonicalLocation(String rawEntry) {
    final head = rawEntry.split('|||').first;
    return head.replaceAll(_floorSuffixRegex, '').trim();
  }

  /// Returns `canonicalKey -> {langCode: displayName}` for all known encounter locations.
  ///
  /// Uses the `location_names` table when present and gracefully falls back to
  /// distinct canonical keys parsed from `encounters` on older databases.
  Future<Map<String, Map<String, String>>> getAllLocationNames({
    List<String>? languages,
  }) async {
    if (_cachedLocationNames == null) {
      final db = await _getDatabase();
      final result = <String, Map<String, String>>{};
      final tableCheck = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='location_names'",
      );

      if (tableCheck.isNotEmpty) {
        final rows = await db.query('location_names');
        for (final row in rows) {
          final key = row['canonical_key']?.toString().trim() ?? '';
          final lang = row['lang_code']?.toString().trim() ?? '';
          final display = row['display_name']?.toString().trim() ?? '';
          if (key.isEmpty || lang.isEmpty || display.isEmpty) continue;
          result.putIfAbsent(key, () => {})[lang] = display;
        }
      }

      if (result.isEmpty) {
        final rows = await db.query('encounters', columns: ['location_data']);
        for (final row in rows) {
          final locData = row['location_data']?.toString() ?? '';
          if (locData.isEmpty) continue;
          for (final entry in locData.split('|||||')) {
            final baseLoc = extractCanonicalLocation(entry);
            if (baseLoc.isNotEmpty) {
              result.putIfAbsent(baseLoc, () => {'en': baseLoc});
            }
          }
        }
      }
      _cachedLocationNames = result;
    }

    if (languages == null || languages.isEmpty) {
      return _cachedLocationNames!;
    }
    final allowed = languages.toSet();
    final filtered = <String, Map<String, String>>{};
    _cachedLocationNames!.forEach((key, langMap) {
      final sub = <String, String>{};
      langMap.forEach((lang, val) {
        if (allowed.contains(lang)) sub[lang] = val;
      });
      if (sub.isNotEmpty) filtered[key] = sub;
    });
    return filtered;
  }

  /// Returns encounter records matching [canonicalLocation], optionally filtered by [versions].
  ///
  /// Each entry contains `pokemon_id` (int), `version` (String), `gen` (String),
  /// `location` (String), `method` (String), `level` (String), and `chance` (String).
  Future<List<Map<String, dynamic>>> getEncountersForLocation(
    String canonicalLocation, {
    List<String>? versions,
  }) async {
    final target = canonicalLocation.trim().toLowerCase();
    if (target.isEmpty) return const [];

    final escapedTarget = target
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');

    final db = await _getDatabase();
    List<Map<String, Object?>> rows;
    if (versions != null && versions.isNotEmpty) {
      final placeholders = List.filled(versions.length, '?').join(',');
      rows = await db.query(
        'encounters',
        where:
            "version IN ($placeholders) AND LOWER(location_data) LIKE ? ESCAPE '\\'",
        whereArgs: [...versions, '%$escapedTarget%'],
      );
    } else {
      rows = await db.query(
        'encounters',
        where: "LOWER(location_data) LIKE ? ESCAPE '\\'",
        whereArgs: ['%$escapedTarget%'],
      );
    }

    final results = <Map<String, dynamic>>[];
    for (final row in rows) {
      final pokemonId = (row['pokemon_id'] as num?)?.toInt() ?? 0;
      if (pokemonId <= 0) continue;
      final version = row['version']?.toString() ?? '';
      final gen = row['gen']?.toString() ?? '';
      final locData = row['location_data']?.toString() ?? '';

      for (final rawEntry in locData.split('|||||')) {
        if (rawEntry.trim().isEmpty) continue;
        final parts = rawEntry.split('|||');
        final baseLoc = extractCanonicalLocation(rawEntry);
        if (baseLoc.toLowerCase() != target) continue;

        final method = parts.length > 1 ? parts[1].trim() : '';
        final level = parts.length > 2 ? parts[2].trim() : '';
        final chance = parts.length > 3 ? parts[3].trim() : '';

        results.add({
          'pokemon_id': pokemonId,
          'version': version,
          'gen': gen,
          'location': baseLoc,
          'method': method,
          'level': level,
          'chance': chance,
        });
      }
    }
    return results;
  }

  /// Returns all canonical encounter location keys present in the given [versions].
  Future<Set<String>> getAvailableLocationsForVersions(
    List<String> versions,
  ) async {
    if (versions.isEmpty) return <String>{};
    final db = await _getDatabase();
    final placeholders = List.filled(versions.length, '?').join(',');
    final rows = await db.query(
      'encounters',
      columns: ['location_data'],
      where: 'version IN ($placeholders)',
      whereArgs: versions,
    );

    final locations = <String>{};
    for (final row in rows) {
      final locData = row['location_data']?.toString() ?? '';
      if (locData.isEmpty) continue;
      for (final entry in locData.split('|||||')) {
        final baseLoc = extractCanonicalLocation(entry);
        if (baseLoc.isNotEmpty) {
          locations.add(baseLoc);
        }
      }
    }
    return locations;
  }
}
