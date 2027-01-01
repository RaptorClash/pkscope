import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../utils/dex_logic_helper.dart';
import 'models/route_detection_event.dart';

typedef RouteEncounterLoader = Future<List<Map<String, dynamic>>> Function(
  String canonicalLocation, {
  List<String>? versions,
});

typedef RouteLocationsForVersionsLoader = Future<Set<String>> Function(
  List<String> versions,
);

/// Loads encounter rosters for a detected route and reconciles caught status against the active [UserDex].
class RouteEncounterService {
  final RouteEncounterLoader _encounterLoader;
  final RouteLocationsForVersionsLoader _locationsForVersionsLoader;
  final Map<String, List<Map<String, dynamic>>> _cache = {};
  final Map<String, Set<String>> _versionLocationsCache = {};

  RouteEncounterService({
    required this._encounterLoader,
    required this._locationsForVersionsLoader,
  });

  /// Clears cached SQLite query results (e.g. after an OTA DB update).
  void clearCache() {
    _cache.clear();
    _versionLocationsCache.clear();
  }

  /// Returns canonical encounter locations available in the given [versions].
  Future<Set<String>> getAllowedLocationsForVersions(
    List<String> versions,
  ) async {
    if (versions.isEmpty) return <String>{};
    final key = (List<String>.from(versions)..sort()).join(',');
    final cached = _versionLocationsCache[key];
    if (cached != null) return cached;
    final loaded = await _locationsForVersionsLoader(versions);
    _versionLocationsCache[key] = loaded;
    return loaded;
  }

  /// Checks whether [pokemonId] is considered caught in [dex].
  static bool isPokemonCaughtInDex(UserDex? dex, int pokemonId) {
    if (dex == null) return false;
    final baseKey = pokemonId.toString();
    final isCaught = dex.isShinyDex
        ? (String key) => DexLogicHelper.isPokemonShiny(dex, key)
        : (String key) => DexLogicHelper.isPokemonCaught(dex, key);

    if (isCaught(baseKey)) return true;
    if (dex.includeGenders &&
        isCaught('${baseKey}_m') &&
        isCaught('${baseKey}_f')) {
      return true;
    }
    return false;
  }

  /// Loads and aggregates encounters for [canonicalLocation] filtered by [selectedVersions].
  Future<ActiveRouteState> loadRouteState({
    required String canonicalLocation,
    required String displayName,
    required List<String> availableVersions,
    required List<String> selectedVersions,
    required UserDex? dex,
    required Map<int, Pokemon> pokemonById,
    bool isManualOverride = false,
  }) async {
    final activeVersions =
        selectedVersions.isNotEmpty ? selectedVersions : availableVersions;
    final versionKey = (List<String>.from(activeVersions)..sort()).join(',');
    final cacheKey = '${canonicalLocation.toLowerCase()}|$versionKey';

    List<Map<String, dynamic>> rawRows;
    if (_cache.containsKey(cacheKey)) {
      rawRows = _cache[cacheKey]!;
    } else {
      rawRows = await _encounterLoader(
        canonicalLocation,
        versions: activeVersions.isEmpty ? null : activeVersions,
      );
      _cache[cacheKey] = rawRows;
    }

    final methodsByPid = <int, Set<String>>{};
    final versionsByPid = <int, Set<String>>{};
    for (final row in rawRows) {
      final pid = (row['pokemon_id'] as num?)?.toInt() ?? 0;
      if (pid <= 0) continue;
      final method = row['method']?.toString().trim() ?? '';
      final version = row['version']?.toString().trim() ?? '';
      if (method.isNotEmpty) {
        methodsByPid.putIfAbsent(pid, () => <String>{}).add(method);
      } else {
        methodsByPid.putIfAbsent(pid, () => <String>{});
      }
      if (version.isNotEmpty) {
        versionsByPid.putIfAbsent(pid, () => <String>{}).add(version);
      } else {
        versionsByPid.putIfAbsent(pid, () => <String>{});
      }
    }

    final encounters = methodsByPid.keys.map((pid) {
      return RouteEncounterPokemon(
        pokemonId: pid,
        pokemon: pokemonById[pid],
        methods: (methodsByPid[pid]?.toList() ?? <String>[])..sort(),
        versions: (versionsByPid[pid]?.toList() ?? <String>[])..sort(),
        isCaughtInDex: isPokemonCaughtInDex(dex, pid),
      );
    }).toList();

    encounters.sort(_compareEncounters);

    return ActiveRouteState(
      canonicalLocation: canonicalLocation,
      displayName: displayName,
      detectedAt: DateTime.now(),
      availableVersions: List<String>.unmodifiable(availableVersions),
      selectedVersions: List<String>.unmodifiable(selectedVersions),
      encounters: List<RouteEncounterPokemon>.unmodifiable(encounters),
      isManualOverride: isManualOverride,
    );
  }

  /// Recomputes caught/missing status for an already-loaded [state] without hitting SQLite.
  ActiveRouteState recomputeDexStatus(
    ActiveRouteState state,
    UserDex? dex,
    Map<int, Pokemon> pokemonById,
  ) {
    final updated = state.encounters.map((enc) {
      return enc.copyWith(
        pokemon: enc.pokemon ?? pokemonById[enc.pokemonId],
        isCaughtInDex: isPokemonCaughtInDex(dex, enc.pokemonId),
      );
    }).toList()
      ..sort(_compareEncounters);

    return state.copyWith(
      encounters: List<RouteEncounterPokemon>.unmodifiable(updated),
    );
  }

  static int _compareEncounters(
    RouteEncounterPokemon a,
    RouteEncounterPokemon b,
  ) {
    // Missing Pokémon always appear before already caught ones
    if (a.isCaughtInDex != b.isCaughtInDex) {
      return a.isCaughtInDex ? 1 : -1;
    }
    return a.pokemonId.compareTo(b.pokemonId);
  }
}
