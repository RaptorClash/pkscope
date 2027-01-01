import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/scanner_core/engine/location_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/route_detection_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';
import 'package:pkscope/services/scanner_core/route_encounter_service.dart';
import 'package:pkscope/services/scanner_core/route_tracker_session_controller.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';

class _FakeRouteSource implements RouteZoneScannerSource, DualZoneScannerSource {
  final StreamController<String> _text = StreamController<String>.broadcast();
  final StreamController<String> _focus = StreamController<String>.broadcast();
  final StreamController<String> _route = StreamController<String>.broadcast();
  bool _running = false;

  @override
  Stream<String> get textStream => _text.stream;

  @override
  Stream<String> get focusTextStream => _focus.stream;

  @override
  Stream<String> get routeTextStream => _route.stream;

  @override
  bool get isRunning => _running;

  @override
  Future<void> start() async => _running = true;

  @override
  Future<void> stop() async => _running = false;

  void emitText(String text) => _text.add(text);
  void emitFocus(String text) => _focus.add(text);
  void emitRoute(String text) => _route.add(text);

  @override
  Future<void> dispose() async {
    await _text.close();
    await _focus.close();
    await _route.close();
  }
}

void main() {
  group('ScannerCoordinator route tracking', () {
    late PokemonFuzzyMatcher pokeMatcher;
    late LocationFuzzyMatcher locMatcher;
    late ScannerCoordinator coordinator;
    late _FakeRouteSource source;

    setUp(() {
      pokeMatcher = PokemonFuzzyMatcher.fromPokemonData([
        {'id': 16, 'names': {'de': 'Taubsi', 'en': 'Pidgey'}},
        {'id': 19, 'names': {'de': 'Rattfratz', 'en': 'Rattata'}},
      ]);
      locMatcher = LocationFuzzyMatcher.fromLanguageMap({
        'Route 201': {'en': 'Route 201', 'de': 'Route 201'},
        'Viridian Forest': {'en': 'Viridian Forest', 'de': 'Vertania-Wald'},
        'Canalave City': {'en': 'Canalave City', 'de': 'Fleetburg'},
      });
      coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: pokeMatcher,
        locationMatcher: locMatcher,
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      source = _FakeRouteSource();
      coordinator.bindSource(source);
    });

    tearDown(() async {
      await coordinator.dispose();
      await source.dispose();
    });

    test('detects route from Zone C stream and deduplicates repeats', () async {
      final routes = <RouteMatchResult>[];
      final events = <ScannerEvent>[];
      coordinator.activeRouteStream.listen(routes.add);
      coordinator.events.listen(events.add);

      source.emitRoute('Vertania-Wald');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      source.emitRoute('Vertania-Wald');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      source.emitRoute('Fleetburg');
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(routes.length, 2);
      expect(routes[0].canonicalLocation, 'Viridian Forest');
      expect(routes[1].canonicalLocation, 'Canalave City');
      expect(coordinator.currentRoute?.canonicalLocation, 'Canalave City');

      final routeEvents =
          events.where((e) => e.type == ScannerEventType.routeEntered).toList();
      expect(routeEvents.length, 2);
      expect(routeEvents[0].locationKey, 'Viridian Forest');
      expect(routeEvents[1].locationKey, 'Canalave City');
    });

    test('passively detects route from Zone A and Zone B without battle cue', () async {
      final routes = <RouteMatchResult>[];
      coordinator.activeRouteStream.listen(routes.add);

      // Battle dialogue MUST NOT trigger a route change
      source.emitText('Ein wildes Taubsi erscheint!');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(routes, isEmpty);

      // Clean banner in Zone A triggers passive route detection
      source.emitText('Route 201');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(routes.length, 1);
      expect(routes.first.canonicalLocation, 'Route 201');

      // Clean banner in Zone B triggers passive route change
      source.emitFocus('Vertania-Wald');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(routes.length, 2);
      expect(routes.last.canonicalLocation, 'Viridian Forest');
    });

    test('respects routeTrackerEnabled = false', () async {
      coordinator.updateSettings(
        coordinator.settings.copyWith(routeTrackerEnabled: false),
      );
      final routes = <RouteMatchResult>[];
      coordinator.activeRouteStream.listen(routes.add);

      source.emitRoute('Route 201');
      source.emitText('Vertania-Wald');
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(routes, isEmpty);
      expect(coordinator.currentRoute, isNull);
    });

    test('supports setManualRoute and clearCurrentRoute', () async {
      const manual = RouteMatchResult(
        canonicalLocation: 'Route 201',
        displayName: 'Route 201',
        matchedLanguage: 'de',
        confidence: 1.0,
        rawText: 'Route 201',
      );
      coordinator.setManualRoute(manual);
      expect(coordinator.currentRoute?.canonicalLocation, 'Route 201');

      coordinator.clearCurrentRoute();
      expect(coordinator.currentRoute, isNull);
    });

    test('respects explicit settings.ocrLanguage override over effectiveOcrLanguage in route matching', () async {
      final frLocMatcher = LocationFuzzyMatcher.fromLanguageMap({
        'Viridian Forest': {
          'en': 'Viridian Forest',
          'de': 'Vertania-Wald',
          'fr': 'Foret de Jade',
        },
      });
      coordinator.setLocationMatcher(frLocMatcher);
      coordinator.setEffectiveOcrLanguage('de');
      coordinator.updateSettings(
        coordinator.settings.copyWith(ocrLanguage: 'fr'),
      );

      // 1-char OCR typo of French location name should match when ocrLanguage='fr' overrides 'de'
      final match = coordinator.processRouteText('Foret de Jabe');
      expect(match, isNotNull);
      expect(match!.canonicalLocation, 'Viridian Forest');
      expect(match.matchedLanguage, 'fr');
      expect(match.displayName, 'Foret de Jade');
    });
  });

  group('RouteEncounterService', () {
    test('aggregates encounters, computes caught/missing, and refreshes', () async {
      final rawRows = <String, List<Map<String, dynamic>>>{
        'Route 1': [
          {'pokemon_id': 16, 'version': 'red', 'method': 'walk', 'level': '2-5', 'chance': '50'},
          {'pokemon_id': 16, 'version': 'blue', 'method': 'walk', 'level': '2-5', 'chance': '50'},
          {'pokemon_id': 19, 'version': 'red', 'method': 'walk', 'level': '2-4', 'chance': '50'},
          {'pokemon_id': 129, 'version': 'red', 'method': 'old-rod', 'level': '5', 'chance': '100'},
        ],
      };

      final service = RouteEncounterService(
        encounterLoader: (loc, {versions}) async {
          final rows = rawRows[loc] ?? const [];
          if (versions == null || versions.isEmpty) return rows;
          return rows.where((r) => versions.contains(r['version'])).toList();
        },
        locationsForVersionsLoader: (versions) async => {'Route 1'},
      );

      final pokemonById = <int, Pokemon>{
        16: Pokemon(id: 16, nameDe: 'Taubsi', nameEn: 'Pidgey', hasGenderDifferences: false, genderRate: 4, captureRate: 255, evolutionChainId: 1, eggGroups: const [], weight: 1.8, speed: 56, forms: const []),
        19: Pokemon(id: 19, nameDe: 'Rattfratz', nameEn: 'Rattata', hasGenderDifferences: false, genderRate: 4, captureRate: 255, evolutionChainId: 2, eggGroups: const [], weight: 3.5, speed: 72, forms: const []),
        129: Pokemon(id: 129, nameDe: 'Karpador', nameEn: 'Magikarp', hasGenderDifferences: false, genderRate: 4, captureRate: 255, evolutionChainId: 3, eggGroups: const [], weight: 10.0, speed: 80, forms: const []),
      };

      final dex = UserDex.fallback('d1').copyWith(
        title: 'Kanto',
        region: 'Kanto',
        caughtIds: ['16'],
      );

      final state = await service.loadRouteState(
        canonicalLocation: 'Route 1',
        displayName: 'Route 1',
        availableVersions: const ['red', 'blue'],
        selectedVersions: const ['red'],
        dex: dex,
        pokemonById: pokemonById,
      );

      expect(state.totalCount, 3);
      expect(state.caughtCount, 1);
      expect(state.missingCount, 2);
      // Missing sorted first
      expect(state.encounters.first.isCaughtInDex, isFalse);

      // Update caught status and re-evaluate
      final updatedDex = dex.copyWith(caughtIds: ['16', '19']);
      final refreshed = service.recomputeDexStatus(state, updatedDex, pokemonById);
      expect(refreshed.caughtCount, 2);
      expect(refreshed.missingCount, 1);
    });

    test('isPokemonCaughtInDex handles normal, shiny dex, form safety, and gender dex', () {
      // Normal dex: base ID, canonical _normal form, custom-box instance ID
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          UserDex.fallback('d1').copyWith(caughtIds: ['37']),
          37,
        ),
        isTrue,
      );
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          UserDex.fallback('d1').copyWith(caughtIds: ['37_normal']),
          37,
        ),
        isTrue,
      );
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          UserDex.fallback('d1').copyWith(caughtIds: ['37_normal__12345_0']),
          37,
        ),
        isTrue,
      );

      // Form safety: Alola Vulpix must NOT mark base Vulpix as caught
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          UserDex.fallback('d1').copyWith(caughtIds: ['37_alola']),
          37,
        ),
        isFalse,
      );

      // Shiny dex checks shinyIds, NOT caughtIds
      final shinyDexOnlyCaught = UserDex.fallback('s1').copyWith(
        isShinyDex: true,
        caughtIds: ['37'],
        shinyIds: const [],
      );
      expect(RouteEncounterService.isPokemonCaughtInDex(shinyDexOnlyCaught, 37), isFalse);

      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          shinyDexOnlyCaught.copyWith(caughtIds: const [], shinyIds: ['37']),
          37,
        ),
        isTrue,
      );
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          shinyDexOnlyCaught.copyWith(caughtIds: const [], shinyIds: ['37_normal']),
          37,
        ),
        isTrue,
      );
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          shinyDexOnlyCaught.copyWith(caughtIds: const [], shinyIds: ['37_alola']),
          37,
        ),
        isFalse,
      );

      // Gender dex: requires BOTH _m and _f unless base ID is caught
      final genderDexOne = UserDex.fallback('g1').copyWith(
        includeGenders: true,
        caughtIds: ['25_m'],
      );
      expect(RouteEncounterService.isPokemonCaughtInDex(genderDexOne, 25), isFalse);
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          genderDexOne.copyWith(caughtIds: ['25_m', '25_f']),
          25,
        ),
        isTrue,
      );

      final shinyGenderDex = UserDex.fallback('sg1').copyWith(
        isShinyDex: true,
        includeGenders: true,
        shinyIds: ['25_m'],
      );
      expect(RouteEncounterService.isPokemonCaughtInDex(shinyGenderDex, 25), isFalse);
      expect(
        RouteEncounterService.isPokemonCaughtInDex(
          shinyGenderDex.copyWith(shinyIds: ['25_m', '25_f']),
          25,
        ),
        isTrue,
      );
    });
  });

  group('Settings & Template backward-compatible serialization', () {
    test('ScannerSettings roundtrips route fields and defaults old JSON', () {
      final legacy = ScannerSettings.fromMap({'autoMarkCaught': false});
      expect(legacy.routeTrackerEnabled, isTrue);
      expect(legacy.routeZonePreset, RouteZonePreset.disabled);
      expect(legacy.routeCustomRegion, isNull);
      expect(legacy.routeSelectedGamesByDex, isEmpty);

      final updated = ScannerSettings.defaults().copyWith(
        routeTrackerEnabled: false,
        routeZonePreset: RouteZonePreset.topLeft,
        routeCustomRegion: ScreenRegion(x: 10, y: 20, width: 200, height: 40),
        routeSelectedGamesByDex: const {
          'dex_kanto': ['red', 'blue'],
        },
      );

      final roundtrip = ScannerSettings.fromMap(updated.toMap());
      expect(roundtrip.routeTrackerEnabled, isFalse);
      expect(roundtrip.routeZonePreset, RouteZonePreset.topLeft);
      expect(roundtrip.routeCustomRegion?.width, 200);
      expect(roundtrip.routeSelectedGamesByDex['dex_kanto'], ['red', 'blue']);
    });

    test('ScannerTemplate roundtrips Zone C and handles legacy payloads', () {
      final legacyRow = {
        'id': 'tpl_old',
        'name': 'Old Template',
        'kind': 'desktop',
        'created_at': 1,
        'updated_at': 1,
        'deleted_at': 0,
        'payload_json': jsonEncode({
          'version': 1,
          'settings': {'autoMarkCaught': true},
          'scanRegionPreset': 'fullWindow',
        }),
      };
      final parsedLegacy = ScannerTemplate.fromDbRow(legacyRow);
      expect(parsedLegacy, isNotNull);
      expect(parsedLegacy!.routeZonePreset, RouteZonePreset.disabled);
      expect(parsedLegacy.routeZoneRegion, isNull);
      expect(parsedLegacy.routeSelectedGames, isEmpty);

      final modern = ScannerTemplate(
        id: 'tpl_new',
        name: 'Modern Template',
        kind: ScannerTemplateKind.desktop,
        createdAt: 10,
        updatedAt: 20,
        settings: ScannerSettings.defaults(),
        routeZonePreset: RouteZonePreset.customRegion,
        routeZoneRegion: AnchoredScreenRegion(
          anchorMode: RegionAnchorMode.absoluteScreen,
          region: ScreenRegion(x: 5, y: 5, width: 150, height: 35),
        ),
        routeSelectedGames: const ['platinum'],
      );
      final parsedModern = ScannerTemplate.fromDbRow(modern.toDbRow());
      expect(parsedModern, isNotNull);
      expect(parsedModern!.routeZonePreset, RouteZonePreset.customRegion);
      expect(parsedModern.routeZoneRegion?.region.width, 150);
      expect(parsedModern.routeSelectedGames, ['platinum']);
    });
  });

  group('RouteTrackerSessionController concurrency', () {
    test('discards stale encounter response when a newer route completes first', () async {
      final completerA = Completer<List<Map<String, dynamic>>>();
      final completerB = Completer<List<Map<String, dynamic>>>();

      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
          'Route 2': {'en': 'Route 2', 'de': 'Route 2'},
        },
        encounterLoader: (loc, {versions}) {
          if (loc == 'Route 1') return completerA.future;
          return completerB.future;
        },
        locationsForVersionsLoader: (_) async => {'Route 1', 'Route 2'},
      );

      final dex = UserDex.fallback('d1').copyWith(title: 'Kanto', region: 'Kanto');
      await controller.initialize(activeDex: dex, pokemonById: const {});

      controller.selectManualRoute(
        const RouteMatchResult(
          canonicalLocation: 'Route 1',
          displayName: 'Route 1',
          matchedLanguage: 'en',
          confidence: 1.0,
          rawText: 'Route 1',
        ),
      );
      controller.selectManualRoute(
        const RouteMatchResult(
          canonicalLocation: 'Route 2',
          displayName: 'Route 2',
          matchedLanguage: 'en',
          confidence: 1.0,
          rawText: 'Route 2',
        ),
      );

      // Route B finishes first
      completerB.complete([
        {'pokemon_id': 19, 'version': 'red', 'method': 'walk'},
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.activeRoute?.canonicalLocation, 'Route 2');

      // Stale Route A finishes later -> must be discarded
      completerA.complete([
        {'pokemon_id': 16, 'version': 'red', 'method': 'walk'},
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.activeRoute?.canonicalLocation, 'Route 2');
      expect(controller.isLoadingRoute, isFalse);

      controller.dispose();
      await coordinator.dispose();
    });

    test('clearRoute cancels an in-flight encounter load', () async {
      final completer = Completer<List<Map<String, dynamic>>>();
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        },
        encounterLoader: (_, {versions}) => completer.future,
        locationsForVersionsLoader: (_) async => {'Route 1'},
      );

      final dex = UserDex.fallback('d1').copyWith(title: 'Kanto', region: 'Kanto');
      await controller.initialize(activeDex: dex, pokemonById: const {});

      controller.selectManualRoute(
        const RouteMatchResult(
          canonicalLocation: 'Route 1',
          displayName: 'Route 1',
          matchedLanguage: 'en',
          confidence: 1.0,
          rawText: 'Route 1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(controller.isLoadingRoute, isTrue);

      controller.clearRoute();
      expect(controller.activeRoute, isNull);
      expect(controller.isLoadingRoute, isFalse);

      completer.complete([
        {'pokemon_id': 16, 'version': 'red', 'method': 'walk'},
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.activeRoute, isNull);
      expect(controller.isLoadingRoute, isFalse);

      controller.dispose();
      await coordinator.dispose();
    });

    test('syncTargetDex reloads active route versions, selectedGames, and encounters when dex changes', () async {
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(
          routeTrackerEnabled: true,
          routeSelectedGamesByDex: const {
            'd_johto': ['crystal'],
          },
        ),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        },
        encounterLoader: (loc, {versions}) async {
          final rows = <Map<String, dynamic>>[
            {'pokemon_id': 16, 'version': 'red', 'method': 'walk'},
            {'pokemon_id': 161, 'version': 'crystal', 'method': 'walk'},
          ];
          if (versions == null || versions.isEmpty) return rows;
          return rows.where((r) => versions.contains(r['version'])).toList();
        },
        locationsForVersionsLoader: (_) async => {'Route 1'},
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');
      final johtoDex =
          UserDex.fallback('d_johto').copyWith(title: 'Johto', region: 'Johto');

      await controller.initialize(activeDex: kantoDex, pokemonById: const {});
      controller.selectManualRoute(
        const RouteMatchResult(
          canonicalLocation: 'Route 1',
          displayName: 'Route 1',
          matchedLanguage: 'en',
          confidence: 1.0,
          rawText: 'Route 1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.activeRoute?.availableVersions, contains('red'));
      expect(controller.activeRoute?.encounters.map((e) => e.pokemonId), [16]);

      await controller.syncTargetDex(activeDex: johtoDex, pokemonById: const {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.activeRoute?.availableVersions, contains('crystal'));
      expect(controller.activeRoute?.availableVersions, isNot(contains('red')));
      expect(controller.activeRoute?.selectedVersions, ['crystal']);
      expect(controller.activeRoute?.encounters.map((e) => e.pokemonId), [161]);

      controller.dispose();
      await coordinator.dispose();
    });

    test('syncTargetDex ignores stale out-of-order allowed-locations response', () async {
      final kantoCompleter = Completer<Set<String>>();
      final johtoCompleter = Completer<Set<String>>();
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Kanto Only': {'en': 'Kanto Only', 'de': 'Kanto Only'},
          'Johto Only': {'en': 'Johto Only', 'de': 'Johto Only'},
        },
        encounterLoader: (_, {versions}) async => const [],
        locationsForVersionsLoader: (versions) {
          if (versions.contains('red')) return kantoCompleter.future;
          return johtoCompleter.future;
        },
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');
      final johtoDex =
          UserDex.fallback('d_johto').copyWith(title: 'Johto', region: 'Johto');

      await controller.initialize(activeDex: null, pokemonById: const {});
      final f1 = controller.syncTargetDex(activeDex: kantoDex, pokemonById: const {});
      final f2 = controller.syncTargetDex(activeDex: johtoDex, pokemonById: const {});

      // Newer Johto finishes first
      johtoCompleter.complete({'Johto Only'});
      await f2;
      expect(
        controller.searchLocations('Only').map((e) => e.canonicalLocation),
        ['Johto Only'],
      );

      // Stale Kanto finishes later -> must NOT overwrite Johto's allowed locations
      kantoCompleter.complete({'Kanto Only'});
      await f1;
      expect(
        controller.searchLocations('Only').map((e) => e.canonicalLocation),
        ['Johto Only'],
      );

      controller.dispose();
      await coordinator.dispose();
    });

    test('syncTargetDex called while initialize is still loading still syncs allowed locations afterwards', () async {
      final locationsCompleter = Completer<Map<String, Map<String, String>>>();
      int allowedLoaderCalls = 0;
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () => locationsCompleter.future,
        encounterLoader: (_, {versions}) async => const [],
        locationsForVersionsLoader: (versions) async {
          allowedLoaderCalls++;
          if (versions.contains('red')) {
            return {'Kanto Route 1'};
          }
          return {'Unova Route 1'};
        },
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');

      final initFuture =
          controller.initialize(activeDex: kantoDex, pokemonById: const {});
      // Simulate DexProvider firing before locationNamesLoader completes
      await controller.syncTargetDex(activeDex: kantoDex, pokemonById: const {});
      expect(allowedLoaderCalls, 0);

      locationsCompleter.complete({
        'Unova Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        'Kanto Route 1': {'en': 'Route 1', 'de': 'Route 1'},
      });
      await initFuture;

      expect(allowedLoaderCalls, greaterThanOrEqualTo(1));
      final matched = coordinator.processRouteText('Route 1');
      expect(matched?.canonicalLocation, 'Kanto Route 1');

      controller.dispose();
      await coordinator.dispose();
    });

    test('toggleGameVersion is a no-op when tapping the only remaining selected game', () async {
      int persistCalls = 0;
      int encounterCalls = 0;
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(
          routeTrackerEnabled: true,
          routeSelectedGamesByDex: const {
            'd_kanto': ['red'],
          },
        ),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        },
        encounterLoader: (_, {versions}) async {
          encounterCalls++;
          return [
            {
              'pokemon_id': 16,
              'version': 'red',
              'gen': 'gen_1',
              'location': 'Route 1',
              'method': 'walk',
              'level': '2-5',
              'chance': '50',
            },
          ];
        },
        locationsForVersionsLoader: (_) async => {'Route 1'},
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');

      await controller.initialize(activeDex: kantoDex, pokemonById: const {});
      coordinator.processRouteText('Route 1');
      await Future<void>.delayed(Duration.zero);

      expect(controller.activeRoute?.selectedVersions, ['red']);
      final callsBefore = encounterCalls;

      await controller.toggleGameVersion(
        'red',
        activeDex: kantoDex,
        pokemonById: const {},
        onPersistGames: (_) async {
          persistCalls++;
        },
      );

      expect(persistCalls, 0);
      expect(encounterCalls, callsBefore);
      expect(controller.activeRoute?.selectedVersions, ['red']);

      controller.dispose();
      await coordinator.dispose();
    });

    test('syncTargetDex(null) during initialize is not overwritten by stale initial activeDex', () async {
      final locationsCompleter = Completer<Map<String, Map<String, String>>>();
      int allowedLoaderCalls = 0;
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () => locationsCompleter.future,
        encounterLoader: (_, {versions}) async => const [],
        locationsForVersionsLoader: (versions) async {
          allowedLoaderCalls++;
          return {'Kanto Route 1'};
        },
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');

      final initFuture =
          controller.initialize(activeDex: kantoDex, pokemonById: const {});
      // Active dex cleared while locationNamesLoader is still pending
      await controller.syncTargetDex(activeDex: null, pokemonById: const {});

      locationsCompleter.complete({
        'Unova Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        'Kanto Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        'Goldenrod City': {'en': 'Goldenrod City', 'de': 'Dukatia City'},
      });
      await initFuture;

      expect(allowedLoaderCalls, 0);
      expect(
        controller.searchLocations('Goldenrod').map((e) => e.canonicalLocation),
        ['Goldenrod City'],
      );

      controller.dispose();
      await coordinator.dispose();
    });

    test('rapid consecutive toggleGameVersion calls preserve both toggles optimistically and serialize persistence', () async {
      final persistedHistory = <List<String>>[];
      final persistGates = <Completer<void>>[];
      final loadedVersions = <List<String>>[];
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(
          routeTrackerEnabled: true,
          routeSelectedGamesByDex: const {
            'd_kanto': ['red', 'blue', 'yellow'],
          },
        ),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        },
        encounterLoader: (_, {versions}) async {
          loadedVersions.add(List<String>.from(versions ?? const []));
          return [
            {
              'pokemon_id': 16,
              'version': 'yellow',
              'gen': 'gen_1',
              'location': 'Route 1',
              'method': 'walk',
              'level': '2-5',
              'chance': '50',
            },
          ];
        },
        locationsForVersionsLoader: (_) async => {'Route 1'},
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');

      await controller.initialize(activeDex: kantoDex, pokemonById: const {});
      coordinator.processRouteText('Route 1');
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeRoute?.selectedVersions, ['red', 'blue', 'yellow']);

      final f1 = controller.toggleGameVersion(
        'red',
        activeDex: kantoDex,
        pokemonById: const {},
        onPersistGames: (games) async {
          final gate = Completer<void>();
          persistGates.add(gate);
          await gate.future;
          persistedHistory.add(List<String>.from(games));
        },
      );
      final f2 = controller.toggleGameVersion(
        'blue',
        activeDex: kantoDex,
        pokemonById: const {},
        onPersistGames: (games) async {
          final gate = Completer<void>();
          persistGates.add(gate);
          await gate.future;
          persistedHistory.add(List<String>.from(games));
        },
      );

      // Optimistic state MUST already contain only ['yellow']
      expect(controller.activeRoute?.selectedVersions, ['yellow']);

      // Complete serialized persistence gates in order
      while (persistGates.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      persistGates[0].complete();
      await Future<void>.delayed(Duration.zero);
      while (persistGates.length < 2) {
        await Future<void>.delayed(Duration.zero);
      }
      persistGates[1].complete();

      await Future.wait([f1, f2]);
      expect(persistedHistory.first, ['blue', 'yellow']);
      expect(persistedHistory.last, ['yellow']);
      expect(controller.activeRoute?.selectedVersions, ['yellow']);
      expect(loadedVersions.last, ['yellow']);

      controller.dispose();
      await coordinator.dispose();
    });

    test('syncTargetDex refreshes activeRoute displayName when locale changes', () async {
      final previousLocale = LocaleSettings.currentLocale;
      addTearDown(() => LocaleSettings.setLocale(previousLocale));
      await LocaleSettings.setLocale(AppLocale.en);

      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(routeTrackerEnabled: true),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Viridian Forest': {
            'en': 'Viridian Forest',
            'de': 'Vertania-Wald',
          },
        },
        encounterLoader: (_, {versions}) async => const [],
        locationsForVersionsLoader: (_) async => {'Viridian Forest'},
      );

      final dex1 = UserDex.fallback('d1').copyWith(title: 'Kanto', region: 'Kanto');
      final dex2 = UserDex.fallback('d2').copyWith(title: 'Kanto 2', region: 'Kanto');

      await controller.initialize(activeDex: dex1, pokemonById: const {});
      coordinator.processRouteText('Viridian Forest');
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeRoute?.displayName, 'Viridian Forest');

      // Same dex (dexChanged == false)
      await LocaleSettings.setLocale(AppLocale.de);
      await controller.syncTargetDex(activeDex: dex1, pokemonById: const {});
      expect(controller.activeRoute?.displayName, 'Vertania-Wald');

      // Different dex (dexChanged == true)
      await LocaleSettings.setLocale(AppLocale.en);
      await controller.syncTargetDex(activeDex: dex2, pokemonById: const {});
      expect(controller.activeRoute?.displayName, 'Viridian Forest');

      controller.dispose();
      await coordinator.dispose();
    });

    test('toggleGameVersion clears isLoadingRoute when onPersistGames throws', () async {
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
        settings: ScannerSettings.defaults().copyWith(
          routeTrackerEnabled: true,
          routeSelectedGamesByDex: const {
            'd_kanto': ['red', 'blue'],
          },
        ),
      );
      final controller = RouteTrackerSessionController(
        coordinator: coordinator,
        onStateChanged: () {},
        locationNamesLoader: () async => {
          'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        },
        encounterLoader: (_, {versions}) async => const [],
        locationsForVersionsLoader: (_) async => {'Route 1'},
      );

      final kantoDex =
          UserDex.fallback('d_kanto').copyWith(title: 'Kanto', region: 'Kanto');

      await controller.initialize(activeDex: kantoDex, pokemonById: const {});
      coordinator.processRouteText('Route 1');
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeRoute?.selectedVersions, ['red', 'blue']);

      await expectLater(
        controller.toggleGameVersion(
          'red',
          activeDex: kantoDex,
          pokemonById: const {},
          onPersistGames: (_) async {
            throw StateError('persist failed');
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(controller.isLoadingRoute, isFalse);

      controller.dispose();
      await coordinator.dispose();
    });
  });
}
