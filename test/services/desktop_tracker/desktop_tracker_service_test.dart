import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/desktop_tracker/windows_desktop_bridge.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';
import 'package:pkscope/services/shiny_auto_counter/shiny_auto_counter_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeBridge implements DesktopPlatformBridge {
  bool hudVisible = false;
  int clearedBordersCount = 0;
  List<OverlayBorderSpec> lastBorders = const [];
  @override
  ValueChanged<NativeHudAction>? onHudAction;
  @override
  Future<CapturedFrame?> captureRegion(ScreenRegion region) async => null;
  @override
  Future<CapturedFrame?> captureWindow(
    DesktopWindowInfo window, {
    Rect? cropRegion,
  }) async =>
      null;
  @override
  Future<List<DesktopWindowInfo>> enumerateWindowsAndMonitors() async =>
      const [];
  @override
  Future<void> hideFloatingHud() async {
    hudVisible = false;
  }
  @override
  Future<OcrRecognitionResult> recognizeText(
    CapturedFrame frame, {
    String? languageTag,
    String? preprocessProfile,
  }) async =>
      const OcrRecognitionResult(lines: []);
  @override
  Future<void> setOverlayBorders(List<OverlayBorderSpec> borders) async {
    lastBorders = borders;
    if (borders.isEmpty) clearedBordersCount++;
  }
  @override
  Future<void> setScanRegionBorder(ScreenRegion? region, {bool active = true}) async {
    if (region == null) clearedBordersCount++;
  }
  @override
  Future<NativeCaptureAnalyzeResult?> captureAndAnalyze(
    NativeCaptureAnalyzeRequest request,
  ) async =>
      null;
  @override
  Future<void> clearNativeScanCache() async {}
  @override
  Future<bool> showFloatingHud(NativeHudState state) async {
    hudVisible = true;
    return true;
  }
  @override
  Future<ScreenRegionCaptureResult?> startDesktopSnipping({
    bool hideAppWindow = false,
    String? hintLabel,
    String? confirmLabel,
    String? cancelLabel,
  }) async =>
      null;
  @override
  Future<bool> updateFloatingHud(NativeHudState state) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('DesktopTrackerService Tests (TDD)', () {
    late DesktopTrackerService service;

    setUp(() {
      service = DesktopTrackerService();
    });

    tearDown(() async {
      await service.stopTracking();
    });

    test('Initial state is inactive with no active tracking', () {
      expect(service.isTrackingActive, isFalse);
      expect(service.latestEvent, isNull);
      expect(service.showFloatingHud, isFalse);
    });

    test('Starting tracking activates service and updates coordinator', () {
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );

      service.startTracking(coordinator: coordinator, dexId: 'dex_kanto');

      expect(service.isTrackingActive, isTrue);
      expect(service.activeDexId, 'dex_kanto');
      expect(service.coordinator, equals(coordinator));
    });

    test('Stopping tracking cleans up and resets state', () async {
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );

      service.startTracking(coordinator: coordinator);
      expect(service.isTrackingActive, isTrue);

      await service.stopTracking();
      expect(service.isTrackingActive, isFalse);
      expect(service.latestEvent, isNull);
    });

    test('Processes events and notifies listeners', () {
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );

      service.startTracking(coordinator: coordinator);

      ScannerEvent? notifiedEvent;
      service.latestEventNotifier.addListener(() {
        notifiedEvent = service.latestEventNotifier.value;
      });

      final testEvent = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Pikachu',
        pokemonId: 25,
        rawText: 'Ein wildes Pikachu erscheint!',
        timestamp: DateTime.now(),
      );

      service.handleScannerEvent(testEvent);

      expect(notifiedEvent, isNotNull);
      expect(notifiedEvent!.matchedName, 'Pikachu');
      expect(service.latestEvent, equals(testEvent));
    });

    test('Toggles pause and floating HUD visibility correctly', () {
      expect(service.showFloatingHud, isFalse);
      service.toggleFloatingHud();
      expect(service.showFloatingHud, isTrue);
      service.toggleFloatingHud();
      expect(service.showFloatingHud, isFalse);

      service.isPaused = false;
      service.togglePause();
      expect(service.isPaused, isTrue);
      service.togglePause();
      expect(service.isPaused, isFalse);
    });

    test('stopTracking clears native borders, hides HUD, and disposes owned windowSource', () async {
      final fakeBridge = _FakeBridge();
      final source = DesktopWindowSource(
        captureDriver: const DefaultDesktopCaptureDriver(),
        ocrDriver: DefaultDesktopOcrDriver(),
      );
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );
      coordinator.bindSource(source);

      service.configureNativeHudBridge(bridge: fakeBridge);
      service.startTracking(
        coordinator: coordinator,
        windowSource: source,
        ownsWindowSource: true,
      );
      await service.setFloatingHudVisible(true);
      expect(fakeBridge.hudVisible, isTrue);

      await service.stopTracking();
      expect(fakeBridge.hudVisible, isFalse);
      expect(fakeBridge.clearedBordersCount, greaterThanOrEqualTo(2));
      expect(source.isDisposed, isTrue);
      await coordinator.dispose();
    });

    test('recentEvents caches emitted events across Setup screen reopens', () {
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );
      service.startTracking(coordinator: coordinator);
      final ev = ScannerEvent(
        type: ScannerEventType.caught,
        matchedName: 'Glumanda',
        pokemonId: 4,
        rawText: 'Glumanda gefangen!',
        timestamp: DateTime.now(),
      );
      service.recordUiEvent(ev);
      expect(service.recentEvents.length, 1);
      expect(service.recentEvents.first.matchedName, 'Glumanda');
    });

    test('togglePause updates overlay borders to amber paused state and restores on resume; repeated stopTracking is safe', () async {
      final fakeBridge = _FakeBridge();
      final source = DesktopWindowSource(
        captureDriver: const DefaultDesktopCaptureDriver(),
        ocrDriver: DefaultDesktopOcrDriver(),
      );
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );
      coordinator.bindSource(source);

      service.configureNativeHudBridge(bridge: fakeBridge);
      service.startTracking(
        coordinator: coordinator,
        windowSource: source,
        ownsWindowSource: true,
      );
      service.updateOverlayBorders([
        OverlayBorderSpec(
          id: 'zone_a',
          region: ScreenRegion(x: 10, y: 20, width: 300, height: 100, isAbsoluteScreen: true),
          colorArgb: 0xFF10B981,
          label: 'Scan',
        ),
      ]);

      service.togglePause();
      expect(service.isTrackingActive, isTrue);
      expect(service.isPaused, isTrue);
      expect(fakeBridge.lastBorders, isNotEmpty);
      expect(fakeBridge.lastBorders.first.colorArgb, 0xFFF59E0B);

      service.togglePause();
      expect(service.isPaused, isFalse);
      expect(fakeBridge.lastBorders.first.colorArgb, 0xFF10B981);

      // Concurrent/repeated stopTracking must not throw or double-dispose
      await Future.wait([service.stopTracking(), service.stopTracking()]);
      expect(service.isTrackingActive, isFalse);
      expect(source.isDisposed, isTrue);
      await coordinator.dispose();
    });

    test('Tracks activeFocusStream into activeFocusEventsNotifier, builds multi-enemy NativeHudState, and supports per-event catch action', () async {
      final fakeBridge = _FakeBridge();
      final markedIds = <int>[];
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await coordinator.dispose());

      service.configureNativeHudBridge(
        bridge: fakeBridge,
        isCaughtChecker: (id) => id == 88,
        onMarkCaught: (ev) async {
          if (ev.pokemonId != null) markedIds.add(ev.pokemonId!);
        },
      );
      service.startTracking(coordinator: coordinator);

      await coordinator.processFrameText(
        'Sleima ♀ Lv.17\nZubat ♂ Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));

      expect(service.activeFocusEventsNotifier.value, hasLength(2));
      final hudState = service.buildNativeHudState();
      expect(hudState.focusEntries, hasLength(2));
      expect(hudState.focusEntries[0].pokemonId, 88);
      expect(hudState.focusEntries[0].isCaught, isTrue);
      expect(hudState.focusEntries[1].pokemonId, 41);
      expect(hudState.focusEntries[1].isCaught, isFalse);

      // Native HUD click on Zubat's + Dex button passes pokemonId: 41
      fakeBridge.onHudAction?.call(
        const NativeHudAction(
          type: NativeHudActionType.markCaught,
          pokemonId: 41,
        ),
      );
      await Future.delayed(Duration.zero);
      expect(markedIds, [41]);
    });

    test('exposes activeSource for non-window sources and syncs togglePause with ShinyAutoCounterService', () async {
      final source = DesktopWindowSource(
        captureDriver: const DefaultDesktopCaptureDriver(),
        ocrDriver: DefaultDesktopOcrDriver(),
      );
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await coordinator.dispose());

      service.startTracking(
        coordinator: coordinator,
        windowSource: source,
        ownsWindowSource: true,
      );
      expect(service.activeSource, equals(source));

      final customSource = _StubScannerSource();
      service.setActiveSource(customSource);
      expect(service.activeSource, equals(customSource));

      // When ShinyAutoCounterService is running on this coordinator, togglePause syncs global pause
      final fakeBridge = _FakeBridge();
      service.configureNativeHudBridge(bridge: fakeBridge);
      expect(service.isPaused, isFalse);
      service.togglePause();
      expect(service.isPaused, isTrue);
      service.togglePause();
      expect(service.isPaused, isFalse);

      await service.stopTracking();
      expect(fakeBridge.onHudAction, isNull);
    });

    test('startTracking calls ShinyAutoCounterService.onSourceStopped when replacing coordinator', () async {
      SharedPreferences.setMockInitialValues({});
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
      );
      await provider.initialized;
      final now = DateTime.now();
      await provider.createHunt(
        ShinyHunt(
          id: 'desk-swap-hunt',
          title: 'Pikachu',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: 'Violet',
          generation: 9.0,
          method: 'Wild',
          baseOdds: 4096.0,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final coord1 = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );
      final coord2 = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async {
        await ShinyAutoCounterService.instance.stopSession();
        await coord1.dispose();
        await coord2.dispose();
        provider.dispose();
      });

      service.startTracking(coordinator: coord1);
      ShinyAutoCounterService.instance.startSession(
        huntProvider: provider,
        coordinator: coord1,
        defaultHuntId: 'desk-swap-hunt',
        slotIds: const [1],
      );
      expect(ShinyAutoCounterService.instance.isRunning, isTrue);

      service.startTracking(coordinator: coord2);
      expect(ShinyAutoCounterService.instance.isRunning, isFalse);
    });

    test('Catching last active enemy in multi-battle clears activeFocusEventsNotifier and latestEventNotifier while keeping UI feed event', () async {
      var fakeElapsed = Duration.zero;
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(coord.dispose);

      service.startTracking(coordinator: coord);

      // 1) Multi-battle: Sleima + Zubat
      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(service.activeFocusEventsNotifier.value, hasLength(2));
      expect(service.latestEventNotifier.value, isNotNull);

      // 2) Sleima faints
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Wildes Sleima wurde besiegt!');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(service.activeFocusEventsNotifier.value[0].isInactive, isTrue);
      expect(service.activeFocusEventsNotifier.value[1].isInactive, isFalse);

      // 3) Catch last active enemy (Zubat) -> focus & latestEventNotifier clear, feed keeps caught event
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Zubat wurde gefangen!');
      await Future.delayed(const Duration(milliseconds: 10));

      expect(service.activeFocusEventsNotifier.value, isEmpty);
      expect(service.latestEventNotifier.value, isNull);
      expect(
        service.recentEvents.any(
          (e) => e.type == ScannerEventType.caught && e.pokemonId == 41,
        ),
        isTrue,
      );
    });

    test('latestEventNotifier and buildNativeHudState prefer active entry over grayed-out first slot in multi-battle', () async {
      var fakeElapsed = Duration.zero;
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(coord.dispose);

      service.startTracking(coordinator: coord);

      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));

      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Wildes Sleima wurde besiegt!');
      await Future.delayed(const Duration(milliseconds: 10));

      expect(service.activeFocusEventsNotifier.value[0].isInactive, isTrue);
      expect(service.activeFocusEventsNotifier.value[1].isInactive, isFalse);
      expect(service.latestEventNotifier.value?.pokemonId, 41);
      expect(service.buildNativeHudState().pokemonId, 41);
    });

    test('buildNativeHudState forwards isInactive and applyExternalFocus updates & clears focus cleanly', () async {
      final fakeBridge = _FakeBridge();
      service.configureNativeHudBridge(bridge: fakeBridge);
      final now = DateTime.now();

      final events = [
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 227,
          matchedName: 'Panzaeron',
          rawText: 'lua_tracker:rotation',
          isInactive: true,
          timestamp: now,
        ),
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 523,
          matchedName: 'Zebritz',
          rawText: 'lua_tracker:rotation',
          isInactive: false,
          timestamp: now,
        ),
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 114,
          matchedName: 'Tangela',
          rawText: 'lua_tracker:rotation',
          isInactive: false,
          timestamp: now,
        ),
      ];

      service.applyExternalFocus(events: events);

      expect(service.activeFocusEventsNotifier.value, hasLength(3));
      expect(service.latestEventNotifier.value?.pokemonId, 523);

      final hudState = service.buildNativeHudState();
      expect(hudState.focusEntries, hasLength(3));
      expect(hudState.focusEntries[0].isInactive, isTrue);
      expect(hudState.focusEntries[1].isInactive, isFalse);
      expect(hudState.focusEntries[2].isInactive, isFalse);

      // Clear focus with empty list
      service.applyExternalFocus(events: const []);
      expect(service.activeFocusEventsNotifier.value, isEmpty);
      expect(service.latestEventNotifier.value, isNull);
    });

    test('Issue #77: attachBackgroundDexListener refreshes Native HUD on notifyListeners and detaches cleanly', () async {
      final fakeBridge = _RecordingUpdateBridge();
      final dexNotifier = _SimpleChangeNotifier();
      var caught = false;

      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(coord.dispose);

      service.startTracking(coordinator: coord, dexId: 'dex_bg');
      service.configureNativeHudBridge(
        bridge: fakeBridge,
        isEventCaughtChecker: (_) => caught,
      );
      service.latestEventNotifier.value = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 592,
        matchedName: 'Quabbel',
        rawText: 'Quabbel',
        timestamp: DateTime(2026),
      );
      await service.setFloatingHudVisible(true);

      service.attachBackgroundDexListener(dexNotifier);
      final before = fakeBridge.updateCalls.length;

      caught = true;
      dexNotifier.ping();
      expect(fakeBridge.updateCalls.length, before + 1);
      expect(fakeBridge.updateCalls.last.isCaught, isTrue);

      // Detaching via null stops updates
      service.attachBackgroundDexListener(null);
      caught = false;
      dexNotifier.ping();
      expect(fakeBridge.updateCalls.length, before + 1);

      // Re-attach and verify stopTracking detaches cleanly
      service.attachBackgroundDexListener(dexNotifier);
      await service.stopTracking();
      expect(() => dexNotifier.ping(), returnsNormally);
      expect(fakeBridge.updateCalls.length, before + 1);
    });

    test('Issue #91: updateFloatingHud deduplicates identical payloads and resets cache on hide/show/close', () async {
      final fakeBridge = _RecordingUpdateBridge();
      final dexNotifier = _SimpleChangeNotifier();
      var caughtIds = <int>{};

      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(coord.dispose);

      service.startTracking(coordinator: coord, dexId: 'dex_dedup');
      service.configureNativeHudBridge(
        bridge: fakeBridge,
        isEventCaughtChecker: (ev) =>
            ev.pokemonId != null && caughtIds.contains(ev.pokemonId),
      );
      service.attachBackgroundDexListener(dexNotifier);
      await service.setFloatingHudVisible(true);

      final event = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 638,
        matchedName: 'Kobalium',
        rawText: 'Kobalium',
        timestamp: DateTime(2026),
      );

      // First external focus pushes an update
      service.applyExternalFocus(events: [event]);
      expect(fakeBridge.updateCalls, hasLength(1));

      // Repeated identical Lua polls must NOT fire redundant IPC updates
      service.applyExternalFocus(events: [event]);
      service.applyExternalFocus(events: [event]);
      expect(fakeBridge.updateCalls, hasLength(1));

      // Unrelated Dex toggle (different pokemon caught) must NOT fire redundant IPC update
      caughtIds.add(1);
      dexNotifier.ping();
      expect(fakeBridge.updateCalls, hasLength(1));

      // Catching the focused pokemon MUST fire immediately
      caughtIds.add(638);
      dexNotifier.ping();
      expect(fakeBridge.updateCalls, hasLength(2));
      expect(fakeBridge.updateCalls.last.isCaught, isTrue);

      // Repeating notification with no change does NOT fire again
      dexNotifier.ping();
      expect(fakeBridge.updateCalls, hasLength(2));

      // Hide -> show resets cache so next refresh or show always syncs
      await service.setFloatingHudVisible(false);
      await service.setFloatingHudVisible(true);
      expect(fakeBridge.showCalls, hasLength(2));

      // Even with same state after show, redundant update is suppressed
      service.applyExternalFocus(events: [event]);
      expect(fakeBridge.updateCalls, hasLength(2));

      // Native close action also resets cache
      fakeBridge.onHudAction?.call(
        const NativeHudAction(type: NativeHudActionType.close),
      );
      await service.setFloatingHudVisible(true);
      expect(fakeBridge.showCalls, hasLength(3));
    });

    test('NativeHudState and NativeHudFocusEntry implement value equality', () {
      // Non-const instances ensure operator== and hashCode are actually exercised.
      final name = String.fromCharCodes('Pikachu'.codeUnits);
      final e1 = NativeHudFocusEntry(
        pokemonId: 25,
        pokemonName: name,
        isShiny: true,
        isCaught: false,
        encounterCount: 3,
      );
      final e2 = NativeHudFocusEntry(
        pokemonId: 25,
        pokemonName: name,
        isShiny: true,
        isCaught: false,
        encounterCount: 3,
      );
      final e3 = NativeHudFocusEntry(
        pokemonId: 25,
        pokemonName: name,
        isShiny: true,
        isCaught: true,
        encounterCount: 3,
      );
      expect(e1, equals(e2));
      expect(e1.hashCode, equals(e2.hashCode));
      expect(e1, isNot(equals(e3)));

      final s1 = NativeHudState(
        pokemonName: name,
        pokemonId: 25,
        focusEntries: [e1],
      );
      final s2 = NativeHudState(
        pokemonName: name,
        pokemonId: 25,
        focusEntries: [e2],
      );
      final s3 = NativeHudState(
        pokemonName: name,
        pokemonId: 25,
        focusEntries: [e3],
      );
      expect(s1, equals(s2));
      expect(s1.hashCode, equals(s2.hashCode));
      expect(s1, isNot(equals(s3)));
    });

    test('setFloatingHudVisible does not overwrite newer HUD state sent while showFloatingHud awaits', () async {
      final showCompleter = Completer<bool>();
      final fakeBridge = _DeferredShowBridge(showCompleter.future);

      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(coord.dispose);

      service.startTracking(coordinator: coord, dexId: 'dex_race');
      service.configureNativeHudBridge(
        bridge: fakeBridge,
        isEventCaughtChecker: (_) => false,
      );

      final showFuture = service.setFloatingHudVisible(true);

      final event = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      service.applyExternalFocus(events: [event]);
      expect(fakeBridge.updateCalls, hasLength(1));
      expect(fakeBridge.updateCalls.last.pokemonId, 25);

      showCompleter.complete(true);
      await showFuture;

      service.applyExternalFocus(events: const []);
      expect(fakeBridge.updateCalls, hasLength(2));
      expect(fakeBridge.updateCalls.last.hasEvent, isFalse);
    });

    test('Issue #110: rapid togglePause calls serialize and invoke backgroundPauseHandler without inverting state', () async {
      final source = _SlowToggleScannerSource(
        delay: const Duration(milliseconds: 25),
      );
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      coordinator.bindSource(source);
      addTearDown(coordinator.dispose);

      final pauseHandlerCalls = <bool>[];
      service.startTracking(coordinator: coordinator);
      service.setBackgroundPauseHandler((paused) async {
        pauseHandlerCalls.add(paused);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      });

      // Odd number of rapid toggles -> final state MUST be paused
      final oddFutures = List.generate(5, (_) => service.togglePause());
      await Future.wait(oddFutures);
      expect(service.isPaused, isTrue);
      expect(source.isRunning, isFalse);
      expect(pauseHandlerCalls.last, isTrue);

      // Even number of rapid toggles -> stays paused
      final evenFutures = List.generate(6, (_) => service.togglePause());
      await Future.wait(evenFutures);
      expect(service.isPaused, isTrue);
      expect(source.isRunning, isFalse);
      expect(pauseHandlerCalls.last, isTrue);

      // One more toggle -> resumed
      await service.togglePause();
      expect(service.isPaused, isFalse);
      expect(source.isRunning, isTrue);
      expect(pauseHandlerCalls.last, isFalse);
    });

    test('Issue #110: stopTracking and runAndClearBackgroundCleanup clear backgroundPauseHandler and abort pending pause ops', () async {
      final gate = Completer<void>();
      final source = _GatedScannerSource(stopGate: gate);
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      coordinator.bindSource(source);
      addTearDown(coordinator.dispose);

      final pauseHandlerCalls = <bool>[];
      service.startTracking(coordinator: coordinator);
      service.setBackgroundPauseHandler((paused) async {
        pauseHandlerCalls.add(paused);
      });

      // Queue pause (blocks inside coordinator.stop), then immediately stopTracking
      final pendingPause = service.togglePause();
      final stopFuture = service.stopTracking();
      gate.complete();
      await Future.wait([pendingPause, stopFuture]);

      // Background pause handler must have been cleared by stopTracking
      // and must not fire after session ended
      expect(pauseHandlerCalls, isEmpty);

      // Verify runAndClearBackgroundCleanup also clears backgroundPauseHandler
      final cleanupCalls = <String>[];
      service.startTracking(coordinator: coordinator);
      service.setBackgroundPauseHandler((paused) async {
        cleanupCalls.add('pause:$paused');
      });
      service.setBackgroundCleanup(() async {
        cleanupCalls.add('cleanup');
      });

      await service.runAndClearBackgroundCleanup();
      expect(cleanupCalls, ['cleanup']);

      await service.togglePause();
      expect(cleanupCalls, ['cleanup']);
    });

    test('Issue #138: startTracking runs and clears previous background cleanup on source switch', () async {
      final coord1 = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      final coord2 = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      final cam1 = _StubScannerSource();
      final cam2 = _StubScannerSource();
      final winSource = DesktopWindowSource(
        captureDriver: const DefaultDesktopCaptureDriver(),
        ocrDriver: DefaultDesktopOcrDriver(),
      );
      addTearDown(() async {
        await coord1.dispose();
        await coord2.dispose();
        await cam1.dispose();
        await cam2.dispose();
        await winSource.dispose();
      });

      // 1) Webcam -> Window switch
      int cleanupCount = 0;
      service.startTracking(coordinator: coord1, activeSource: cam1);
      service.setBackgroundCleanup(() async {
        cleanupCount++;
      });

      service.startTracking(coordinator: coord2, windowSource: winSource);
      await Future<void>.delayed(Duration.zero);
      expect(cleanupCount, 1);

      // 2) Webcam A -> Webcam B switch (both have windowSource == null)
      int cam1CleanupCount = 0;
      service.startTracking(coordinator: coord1, activeSource: cam1);
      service.setBackgroundCleanup(() async {
        cam1CleanupCount++;
      });

      service.startTracking(coordinator: coord2, activeSource: cam2);
      await Future<void>.delayed(Duration.zero);
      expect(cam1CleanupCount, 1);

      // 3) Same source restart preserves cleanup callback
      int sameSourceCleanupCount = 0;
      service.setBackgroundCleanup(() async {
        sameSourceCleanupCount++;
      });
      service.startTracking(coordinator: coord2, activeSource: cam2);
      await Future<void>.delayed(Duration.zero);
      expect(sameSourceCleanupCount, 0);

      // 4) Exception in previous cleanup does not crash startTracking
      service.setBackgroundCleanup(() async {
        throw StateError('camera release failed');
      });
      expect(
        () => service.startTracking(coordinator: coord1, activeSource: cam1),
        returnsNormally,
      );
      await Future<void>.delayed(Duration.zero);
    });
  });
}

class _SimpleChangeNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _RecordingUpdateBridge extends _FakeBridge {
  final List<NativeHudState> showCalls = [];
  final List<NativeHudState> updateCalls = [];
  @override
  Future<bool> showFloatingHud(NativeHudState state) async {
    showCalls.add(state);
    return super.showFloatingHud(state);
  }
  @override
  Future<bool> updateFloatingHud(NativeHudState state) async {
    updateCalls.add(state);
    return true;
  }
}

class _DeferredShowBridge extends _RecordingUpdateBridge {
  final Future<bool> showResult;
  _DeferredShowBridge(this.showResult);

  @override
  Future<bool> showFloatingHud(NativeHudState state) async {
    showCalls.add(state);
    hudVisible = true;
    return showResult;
  }
}

class _StubScannerSource implements ScannerSource {
  final _ctrl = StreamController<String>.broadcast();
  @override
  Stream<String> get textStream => _ctrl.stream;
  @override
  bool get isRunning => false;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async => _ctrl.close();
}

class _SlowToggleScannerSource implements ScannerSource {
  final Duration delay;
  final _ctrl = StreamController<String>.broadcast();
  bool _running = true;
  _SlowToggleScannerSource({required this.delay});

  @override
  Stream<String> get textStream => _ctrl.stream;
  @override
  bool get isRunning => _running;
  @override
  Future<void> start() async {
    await Future<void>.delayed(delay);
    _running = true;
  }
  @override
  Future<void> stop() async {
    await Future<void>.delayed(delay);
    _running = false;
  }
  @override
  Future<void> dispose() async => _ctrl.close();
}

class _GatedScannerSource implements ScannerSource {
  final Completer<void> stopGate;
  final _ctrl = StreamController<String>.broadcast();
  bool _running = true;
  _GatedScannerSource({required this.stopGate});

  @override
  Stream<String> get textStream => _ctrl.stream;
  @override
  bool get isRunning => _running;
  @override
  Future<void> start() async {
    _running = true;
  }
  @override
  Future<void> stop() async {
    await stopGate.future;
    _running = false;
  }
  @override
  Future<void> dispose() async => _ctrl.close();
}
