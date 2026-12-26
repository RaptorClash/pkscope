import 'package:sqflite_common/sqlite_api.dart';
import '../models/event_distribution.dart';

/// Read-only Data Access Object for `event_distributions` in `pokedex.sqlite`,
/// with an optional in-memory live overlay from `events_updates.json`.
class EventDistributionDao {
  final Future<Database> Function() _getDatabase;

  List<EventDistribution>? _baseCache;
  Map<String, EventDistribution> _liveOverlay = const {};

  EventDistributionDao(this._getDatabase);

  /// Clears cached base rows (e.g. after an OTA `pokedex.sqlite` reload/downgrade).
  void clearMemoryCache() {
    _baseCache = null;
  }

  /// Applies an in-memory live feed overlay without mutating read-only `pokedex.sqlite`.
  void applyLiveOverlay(List<EventDistribution> events) {
    final map = <String, EventDistribution>{};
    for (final ev in events) {
      if (ev.eventId.isNotEmpty) {
        map[ev.eventId] = ev;
      }
    }
    _liveOverlay = map;
  }

  /// Removes any applied live feed overlay (e.g. on reset or OTA downgrade).
  void clearLiveOverlay() {
    _liveOverlay = const {};
  }

  bool get hasLiveOverlay => _liveOverlay.isNotEmpty;

  Future<List<EventDistribution>> _loadBaseEvents() async {
    final cached = _baseCache;
    if (cached != null) return cached;

    final db = await _getDatabase();
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='event_distributions'",
    );
    if (tables.isEmpty) {
      _baseCache = const [];
      return const [];
    }
    final rows = await db.query(
      'event_distributions',
      orderBy: 'generation ASC, pokemon_id ASC, event_id ASC',
    );
    final parsed = rows.map(EventDistribution.fromMap).toList(growable: false);
    _baseCache = parsed;
    return parsed;
  }

  /// Returns all official event distributions merged with the active live overlay.
  Future<List<EventDistribution>> getAllEvents({
    bool forceRefresh = false,
  }) async {
    if (forceRefresh) _baseCache = null;
    final base = await _loadBaseEvents();
    if (_liveOverlay.isEmpty) return base;

    final byId = <String, EventDistribution>{
      for (final ev in base) ev.eventId: ev,
      ..._liveOverlay,
    };
    final merged = byId.values.toList()
      ..sort((a, b) {
        final g = a.generation.compareTo(b.generation);
        if (g != 0) return g;
        final p = a.pokemonId.compareTo(b.pokemonId);
        if (p != 0) return p;
        return a.eventId.compareTo(b.eventId);
      });
    return merged;
  }

  /// Returns a single [EventDistribution] by [eventId], or `null`.
  Future<EventDistribution?> getEventById(String eventId) async {
    final all = await getAllEvents();
    for (final ev in all) {
      if (ev.eventId == eventId) return ev;
    }
    return null;
  }

  /// Queries event distributions with optional filter criteria.
  Future<List<EventDistribution>> queryEvents({
    List<String>? regions,
    List<String>? categories,
    List<String>? types,
    List<String>? lifecycles,
    int? generation,
    int? pokemonId,
    String? searchQuery,
    DateTime? now,
  }) async {
    final all = await getAllEvents();
    return all
        .where(
          (ev) => ev.matchesFilters(
            regions: regions,
            categories: categories,
            types: types,
            lifecycles: lifecycles,
            generationFilter: generation,
            pokemonIdFilter: pokemonId,
            searchQuery: searchQuery,
            now: now,
          ),
        )
        .toList(growable: false);
  }
}
