import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:universal_io/io.dart' as io;

import '../../i18n/strings.g.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../utils/location_translator.dart';
import '../../utils/region_game_helper.dart';
import '../database_service.dart';
import 'engine/location_fuzzy_matcher.dart';
import 'models/route_detection_event.dart';
import 'route_encounter_service.dart';
import 'scanner_coordinator.dart';

/// Coordinates live route detection state, SQLite encounter loading,
/// per-Dex game version filtering, and Dex caught-status synchronization
/// across Desktop and Mobile OCR tracker screens.
class RouteTrackerSessionController {
  final ScannerCoordinator coordinator;
  final void Function() onStateChanged;
  final Future<Map<String, Map<String, String>>> Function()?
      _locationNamesLoader;
  final RouteEncounterLoader? _encounterLoader;
  final RouteLocationsForVersionsLoader? _locationsForVersionsLoader;

  LocationFuzzyMatcher? _matcher;
  RouteEncounterService? _encounterService;
  StreamSubscription<RouteMatchResult?>? _routeSub;

  ActiveRouteState? _activeRoute;
  bool _isLoadingRoute = false;
  bool _initialized = false;
  bool _disposed = false;
  int _loadToken = 0;
  int _dexSyncToken = 0;
  Future<void> _persistChain = Future<void>.value();
  String? _lastDexId;
  bool _hasSyncedDex = false;
  bool _allowedLocationsSynced = false;
  List<String> _availableRegionGames = const [];
  Set<String> _allowedLocationKeys = const {};

  RouteTrackerSessionController({
    required this.coordinator,
    required this.onStateChanged,
    this._locationNamesLoader,
    this._encounterLoader,
    this._locationsForVersionsLoader,
  });

  ActiveRouteState? get activeRoute => _activeRoute;
  bool get isLoadingRoute => _isLoadingRoute;

  /// Initializes the matcher and encounter service from [DatabaseService]
  /// (or injected loaders). Safe to call in widget tests without opening SQLite FFI.
  Future<void> initialize({
    required UserDex? activeDex,
    required Map<int, Pokemon> pokemonById,
  }) async {
    if (_initialized || _disposed) return;
    _initialized = true;

    _routeSub = coordinator.activeRouteChanges.listen((match) {
      if (_disposed) return;
      if (match == null) {
        _loadToken++;
        _activeRoute = null;
        _isLoadingRoute = false;
        onStateChanged();
        return;
      }
      unawaited(
        _loadForMatch(
          match,
          activeDex: _latestDex,
          pokemonById: _latestPokemonById,
        ),
      );
    });

    // Avoid opening real SQLite FFI on DatabaseService.instance inside FakeAsync widget tests
    // when no explicit loader has been injected.
    if (_locationNamesLoader == null &&
        !kIsWeb &&
        io.Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      final rawNames = await (_locationNamesLoader?.call() ??
          DatabaseService.instance.getAllLocationNames());
      if (_disposed) return;
      final enriched = <String, Map<String, String>>{};
      rawNames.forEach((key, langMap) {
        final copy = Map<String, String>.from(langMap);
        copy.putIfAbsent('en', () => key);
        if (!copy.containsKey('de')) {
          final de = LocationTranslator.translate(key, language: 'de');
          if (de.isNotEmpty && de != key) {
            copy['de'] = de;
          }
        }
        enriched[key] = copy;
      });

      _matcher = LocationFuzzyMatcher.fromLanguageMap(enriched);
      _encounterService = RouteEncounterService(
        encounterLoader: _encounterLoader ??
            ((loc, {versions}) =>
                DatabaseService.instance.getEncountersForLocation(
                  loc,
                  versions: versions,
                )),
        locationsForVersionsLoader: _locationsForVersionsLoader ??
            ((versions) => DatabaseService.instance
                .getAvailableLocationsForVersions(versions)),
      );
      coordinator.setLocationMatcher(_matcher);

      if (!_hasSyncedDex) {
        _latestDex = activeDex;
        _latestPokemonById = pokemonById;
      }
      await syncTargetDex(
        activeDex: _latestDex,
        pokemonById: _latestPokemonById,
      );
      final existing = coordinator.currentRoute;
      if (existing != null) {
        await _loadForMatch(
          existing,
          activeDex: _latestDex,
          pokemonById: _latestPokemonById,
        );
      }
    } catch (_) {
      // Non-fatal in widget tests or when pokedex.sqlite is not yet ready.
    }
  }

  UserDex? _latestDex;
  Map<int, Pokemon> _latestPokemonById = const {};

  /// Updates regional game filters and allowed route locations when Target Dex changes.
  Future<void> syncTargetDex({
    required UserDex? activeDex,
    required Map<int, Pokemon> pokemonById,
  }) async {
    _latestDex = activeDex;
    _latestPokemonById = pokemonById;
    _hasSyncedDex = true;

    final dexId = activeDex?.id;
    final dexChanged = dexId != _lastDexId;
    final service = _encounterService;
    final needsAllowedSync =
        dexChanged || (service != null && !_allowedLocationsSynced);
    _lastDexId = dexId;

    if (needsAllowedSync) {
      final syncToken = ++_dexSyncToken;
      _allowedLocationsSynced = false;
      final region = activeDex?.region ?? '';
      _availableRegionGames = RegionGameHelper.getGamesForRegion(region);
      if (service != null && _availableRegionGames.isNotEmpty) {
        try {
          final allowed = await service.getAllowedLocationsForVersions(
            _availableRegionGames,
          );
          if (_disposed || syncToken != _dexSyncToken) return;
          _allowedLocationKeys = allowed;
          _allowedLocationsSynced = true;
          coordinator.setAllowedRouteLocations(
            _allowedLocationKeys.isEmpty ? null : _allowedLocationKeys,
          );
        } catch (_) {
          if (_disposed || syncToken != _dexSyncToken) return;
          _allowedLocationKeys = const {};
          _allowedLocationsSynced = false;
        }
      } else if (service != null) {
        _allowedLocationKeys = const {};
        _allowedLocationsSynced = true;
        coordinator.setAllowedRouteLocations(null);
      } else {
        _allowedLocationKeys = const {};
        _allowedLocationsSynced = false;
        coordinator.setAllowedRouteLocations(null);
      }
    }

    // Refresh route encounters/versions when Target Dex changes, or just caught status otherwise
    final current = _activeRoute;
    if (current != null && service != null && !_disposed) {
      final localeCode = LocaleSettings.currentLocale.languageCode;
      final resolvedDisplayName = _matcher?.resolveDisplayName(
            current.canonicalLocation,
            languageCode: localeCode,
          ) ??
          current.displayName;
      if (dexChanged) {
        await _loadForMatch(
          RouteMatchResult(
            canonicalLocation: current.canonicalLocation,
            displayName: resolvedDisplayName,
            matchedLanguage: localeCode,
            confidence: 1.0,
            rawText: resolvedDisplayName,
            isManualOverride: current.isManualOverride,
          ),
          activeDex: activeDex,
          pokemonById: pokemonById,
        );
      } else {
        _activeRoute = service
            .recomputeDexStatus(
              current,
              activeDex,
              pokemonById,
            )
            .copyWith(displayName: resolvedDisplayName);
        onStateChanged();
      }
    }
  }

  List<String> _resolveSelectedVersions(UserDex? dex, List<String> available) {
    final dexId = dex?.id ?? '';
    final saved = coordinator.settings.routeSelectedGamesByDex[dexId];
    if (saved != null && saved.isNotEmpty) {
      final valid = saved.where((g) => available.contains(g)).toList();
      if (valid.isNotEmpty) return valid;
    }
    return available;
  }

  Future<void> _loadForMatch(
    RouteMatchResult match, {
    required UserDex? activeDex,
    required Map<int, Pokemon> pokemonById,
  }) async {
    final service = _encounterService;
    if (service == null) return;

    final token = ++_loadToken;
    _isLoadingRoute = true;
    onStateChanged();

    try {
      final available = _availableRegionGames.isNotEmpty
          ? _availableRegionGames
          : RegionGameHelper.allGames;
      final selected = _resolveSelectedVersions(activeDex, available);
      final state = await service.loadRouteState(
        canonicalLocation: match.canonicalLocation,
        displayName: match.displayName,
        availableVersions: available,
        selectedVersions: selected,
        dex: activeDex,
        pokemonById: pokemonById,
        isManualOverride: match.isManualOverride,
      );
      if (_disposed || token != _loadToken) return;
      _activeRoute = state;
    } catch (_) {
      // Keep previous route state on transient DB read errors.
    } finally {
      if (!_disposed && token == _loadToken) {
        _isLoadingRoute = false;
        onStateChanged();
      }
    }
  }

  /// Toggles a single game [version] chip and persists selection per Dex in [ScannerSettings].
  Future<void> toggleGameVersion(
    String version, {
    required UserDex? activeDex,
    required Map<int, Pokemon> pokemonById,
    required Future<void> Function(List<String> updatedGames) onPersistGames,
  }) async {
    final current = _activeRoute;
    if (current == null) return;

    final next = List<String>.from(current.selectedVersions);
    if (next.contains(version)) {
      if (next.length <= 1) return;
      next.remove(version);
    } else {
      next.add(version);
    }

    final token = ++_loadToken;
    // Optimistically apply toggle immediately so rapid double-taps accumulate cleanly
    _activeRoute = current.copyWith(
      selectedVersions: List<String>.unmodifiable(next),
    );
    _isLoadingRoute = _encounterService != null;
    onStateChanged();

    final persistFuture = _persistChain.then((_) => onPersistGames(next));
    _persistChain = persistFuture.catchError((_) {});

    try {
      await persistFuture;

      if (_disposed || token != _loadToken) return;
      final service = _encounterService;
      if (service == null) return;

      final resolvedDisplayName = _matcher?.resolveDisplayName(
            current.canonicalLocation,
            languageCode: LocaleSettings.currentLocale.languageCode,
          ) ??
          current.displayName;
      final reloaded = await service.loadRouteState(
        canonicalLocation: current.canonicalLocation,
        displayName: resolvedDisplayName,
        availableVersions: current.availableVersions,
        selectedVersions: next,
        dex: activeDex,
        pokemonById: pokemonById,
        isManualOverride: current.isManualOverride,
      );
      if (!_disposed && token == _loadToken) {
        _activeRoute = reloaded;
      }
    } finally {
      if (!_disposed && token == _loadToken) {
        _isLoadingRoute = false;
        onStateChanged();
      }
    }
  }

  /// Searches known locations for the manual route picker dialog.
  List<RouteMatchResult> searchLocations(String query) {
    final matcher = _matcher;
    if (matcher == null || matcher.isEmpty) return const [];
    final displayLang = LocaleSettings.currentLocale.languageCode;
    return matcher.searchLocations(
      query,
      displayLanguage: displayLang,
      allowedCanonicalKeys:
          _allowedLocationKeys.isEmpty ? null : _allowedLocationKeys,
    );
  }

  void selectManualRoute(RouteMatchResult route) {
    coordinator.setManualRoute(route);
  }

  void clearRoute() {
    _loadToken++;
    _isLoadingRoute = false;
    _activeRoute = null;
    coordinator.clearCurrentRoute();
    onStateChanged();
  }

  void dispose() {
    _disposed = true;
    _routeSub?.cancel();
    _routeSub = null;
  }
}
