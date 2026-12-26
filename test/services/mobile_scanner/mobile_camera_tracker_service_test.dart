import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/mobile_scanner/camera_frame_pump.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_hardware_controller.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_tracker_service.dart';
import 'package:pkscope/services/mobile_scanner/mobile_ocr_driver.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/shiny_auto_counter/shiny_auto_counter_service.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _AsyncDelayCoordinator extends ScannerCoordinator {
  bool running = false;
  final List<String> ops = [];
  int startDelayMs;
  int stopDelayMs;

  _AsyncDelayCoordinator({
    this.startDelayMs = 20,
    this.stopDelayMs = 20,
  }) : super(
          engine: OcrDetectionEngine(),
          matcher: PokemonFuzzyMatcher.withEntries(const []),
        );

  @override
  Future<void> start() async {
    ops.add('start_begin');
    await Future<void>.delayed(Duration(milliseconds: startDelayMs));
    running = true;
    ops.add('start_end');
  }

  @override
  Future<void> stop() async {
    ops.add('stop_begin');
    await Future<void>.delayed(Duration(milliseconds: stopDelayMs));
    running = false;
    ops.add('stop_end');
  }
}

class _TrackingMobileCameraSource extends MobileCameraSource {
  int disposeCalls = 0;

  _TrackingMobileCameraSource({required super.ocrDriver});

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await super.dispose();
  }
}

class _SpyHardwareController extends MobileCameraHardwareController {
  final int disposeDelayMs;
  int disposeHardwareCalls = 0;
  int initCalls = 0;
  final List<AppLifecycleState> lifecycleStates = [];
  final List<String> ops = [];

  _SpyHardwareController({
    required super.trackerService,
    required super.cameraSource,
    this.disposeDelayMs = 0,
  }) : super(disableHardwareCamera: true);

  @override
  Future<void> initHardwareCamera() async {
    ops.add('init_begin');
    initCalls++;
    ops.add('init_end');
  }

  @override
  Future<void> disposeHardwareCamera() async {
    ops.add('dispose_begin');
    disposeHardwareCalls++;
    if (disposeDelayMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: disposeDelayMs));
    }
    await super.disposeHardwareCamera();
    ops.add('dispose_end');
  }

  @override
  Future<void> handleAppLifecycleChange(AppLifecycleState state) async {
    lifecycleStates.add(state);
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      await disposeHardwareCamera();
    } else if (state == AppLifecycleState.resumed) {
      await initHardwareCamera();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('MobileCameraTrackerService Tests (TDD)', () {
    late MobileCameraTrackerService service;
    late ScannerCoordinator coordinator;
    late MobileCameraSource source;

    setUp(() async {
      service = MobileCameraTrackerService.instance;
      await service.stopSession();
      coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 4, name: 'Glumanda', language: 'de'),
        ]),
      );
      source = MobileCameraSource(
        ocrDriver: MobileOcrDriver(customRecognizer: (_, _) async => const []),
      );
    });

    tearDown(() async {
      await service.stopSession();
      await coordinator.dispose();
      await source.dispose();
    });

    test('manages session lifecycle, PiP transitions, and clamped drag position', () async {
      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );

      expect(service.isTrackingActive, isTrue);
      expect(service.activeDexId, 'dex_kanto');
      expect(service.isPipVisible, isFalse);

      service.enterPipMode();
      expect(service.isPipVisible, isTrue);
      expect(service.viewMode, MobileScannerViewMode.pip);

      // Extreme out-of-bounds drag should clamp safely inside screen bounds
      service.updatePipPosition(
        const Offset(-500, 5000),
        screenSize: const Size(390, 844),
        safePadding: const EdgeInsets.only(top: 44, bottom: 34),
        pipSize: const Size(164, 140),
      );
      final clamped = service.pipPosition;
      expect(clamped.dx, greaterThanOrEqualTo(8));
      expect(clamped.dy, lessThanOrEqualTo(844 - 34 - 140));

      service.exitPipMode(targetMode: MobileScannerViewMode.split);
      expect(service.isPipVisible, isFalse);
      expect(service.viewMode, MobileScannerViewMode.split);
    });

    test('toggles pause, scan mode, regions, and stores latest events cleanly', () async {
      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );

      service.setScanMode(MobileCameraScanMode.customRegions);
      expect(service.scanMode, MobileCameraScanMode.customRegions);
      expect(source.scanMode, MobileCameraScanMode.customRegions);

      final rect = NormalizedScanRect(
        id: 'zone_a',
        role: CameraZoneRole.scan,
        left: 0.1,
        top: 0.7,
        width: 0.8,
        height: 0.2,
        colorHex: 0xFF10B981,
        label: 'Zone A',
      );
      service.addOrUpdateRegion(rect);
      expect(service.regions, [rect]);
      expect(source.regions, [rect]);

      final ev = ScannerEvent(
        type: ScannerEventType.caught,
        pokemonId: 4,
        rawText: 'Glumanda wurde gefangen!',
        matchedName: 'Glumanda',
        isShiny: true,
        timestamp: DateTime(2026),
      );
      service.handleScannerEvent(ev);
      expect(service.latestEvent?.pokemonId, 4);

      service.togglePause();
      expect(service.isPaused, isTrue);
      service.togglePause();
      expect(service.isPaused, isFalse);

      await service.stopSession();
      expect(service.isTrackingActive, isFalse);
      expect(service.isPipVisible, isFalse);
      expect(service.latestEvent, isNull);
    });

    test('stopSession invokes onDisableWakelock callback exactly once when PiP closes', () async {
      int wakelockDisableCount = 0;
      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.attachPipCallbacks(
        onDisableWakelock: () async {
          wakelockDisableCount++;
        },
      );
      service.enterPipMode();

      await service.stopSession();
      expect(wakelockDisableCount, 1);

      // Stopping again must not invoke stale callback
      await service.stopSession();
      expect(wakelockDisableCount, 1);
    });

    test('setRegions & setScanMode sync slot additions/removals live to ShinyAutoCounterService', () async {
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
          id: 'mob-hunt',
          title: 'Glumanda',
          pokemonId: 4,
          pokemonName: 'Glumanda',
          game: 'Violet',
          generation: 9.0,
          method: 'Wild',
          baseOdds: 4096.0,
          createdAt: now,
          updatedAt: now,
        ),
      );

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      final autoCounter = ShinyAutoCounterService.instance;
      autoCounter.startSession(
        huntProvider: provider,
        coordinator: coordinator,
        source: source,
        defaultHuntId: 'mob-hunt',
        slotIds: const [1],
      );

      service.setScanMode(MobileCameraScanMode.customRegions);
      service.setRegions([
        NormalizedScanRect(
          id: 'multi_2_scan',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.0,
          top: 0.5,
          width: 0.5,
          height: 0.5,
          colorHex: 0xFFA855F7,
          label: '#2',
        ),
      ]);
      expect(autoCounter.slotStatesNotifier.value.map((s) => s.slotId), equals([2]));

      service.togglePause();
      expect(autoCounter.isPaused, isTrue);
      service.togglePause();
      expect(autoCounter.isPaused, isFalse);

      await autoCounter.stopSession();
      provider.dispose();
    });

    test('stopSession async teardown race does not tear down a newly started session', () async {
      final disposeCamCompleter = Completer<void>();
      final coord2 = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
      );
      final source2 = MobileCameraSource(
        ocrDriver: MobileOcrDriver(customRecognizer: (_, _) async => const []),
      );
      addTearDown(() async {
        await coord2.dispose();
        await source2.dispose();
      });

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_1',
      );
      service.attachPipCallbacks(
        onDisposeCamera: () => disposeCamCompleter.future,
      );

      // Begin async stopSession (simulates screen dispose)
      final oldStopFuture = service.stopSession();
      await Future<void>.delayed(Duration.zero);

      // Quickly reopen screen and start new session BEFORE old camera dispose finishes
      service.startSession(
        coordinator: coord2,
        cameraSource: source2,
        dexId: 'dex_2',
      );

      // Complete old camera disposal
      disposeCamCompleter.complete();
      await oldStopFuture;

      expect(service.isTrackingActive, isTrue);
      expect(service.coordinator, same(coord2));
      expect(service.cameraSource, same(source2));
      expect(service.activeDexId, 'dex_2');
    });

    test('primary focus region + multiInstance slot includes Slot 1 in auto-counter routing', () async {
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
          id: 'mob-focus-hunt',
          title: 'Glumanda',
          pokemonId: 4,
          pokemonName: 'Glumanda',
          game: 'Violet',
          generation: 9.0,
          method: 'Wild',
          baseOdds: 4096.0,
          createdAt: now,
          updatedAt: now,
        ),
      );

      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'focus_1',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.0,
          width: 0.5,
          height: 0.5,
          colorHex: 0xFF06B6D4,
          label: 'Focus #1',
          encounterOnly: true,
        ),
        NormalizedScanRect(
          id: 'multi_2',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.5,
          top: 0.0,
          width: 0.5,
          height: 0.5,
          colorHex: 0xFFA855F7,
          label: '#2',
        ),
      ]);

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      final autoCounter = ShinyAutoCounterService.instance;
      autoCounter.startSession(
        huntProvider: provider,
        coordinator: coordinator,
        source: source,
        defaultHuntId: 'mob-focus-hunt',
        slotIds: const [1],
      );
      service.setRegions(source.regions);

      expect(
        autoCounter.slotStatesNotifier.value.map((s) => s.slotId).toList(),
        equals([1, 2]),
      );

      await autoCounter.stopSession();
      provider.dispose();
    });

    test('updatePipPosition handles Size.zero and tight split-screen sizes without ArgumentError', () {
      service.updatePipPosition(
        const Offset(50, 50),
        screenSize: Size.zero,
        safePadding: const EdgeInsets.all(16),
        pipSize: const Size(168, 144),
      );
      expect(service.pipPosition, equals(const Offset(24, 24)));

      service.updatePipPosition(
        const Offset(100, 100),
        screenSize: const Size(120, 100),
        safePadding: const EdgeInsets.all(8),
        pipSize: const Size(168, 144),
      );
      expect(service.pipPosition, equals(const Offset(16, 16)));
    });

    test('rapid togglePause calls serialize and coalesce without inverting coordinator or pump state', () async {
      final delayedCoord = _AsyncDelayCoordinator(startDelayMs: 25, stopDelayMs: 10);
      addTearDown(delayedCoord.dispose);
      final pump = CameraFramePump(
        startImageStream: () async {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        },
        stopImageStream: () async {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        },
        captureStillBytes: () async => null,
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
      );
      await pump.start();
      delayedCoord.running = true;

      service.startSession(
        coordinator: delayedCoord,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.activeFramePump = pump;

      // Odd number (5) of rapid taps -> final state MUST be paused
      final oddFutures = List.generate(5, (_) => service.togglePause());
      await Future.wait(oddFutures);
      expect(service.isPaused, isTrue);
      expect(delayedCoord.running, isFalse);
      expect(pump.isRunning, isFalse);

      // Even number (6) of rapid taps -> final state MUST stay paused
      final evenFutures = List.generate(6, (_) => service.togglePause());
      await Future.wait(evenFutures);
      expect(service.isPaused, isTrue);
      expect(delayedCoord.running, isFalse);
      expect(pump.isRunning, isFalse);

      // Single tap -> resumes cleanly
      await service.togglePause();
      expect(service.isPaused, isFalse);
      expect(delayedCoord.running, isTrue);
      expect(pump.isRunning, isTrue);
    });

    test('central lifecycle observer handles Fullscreen and PiP background/resume and respects manual pause', () async {
      final delayedCoord = _AsyncDelayCoordinator(startDelayMs: 5, stopDelayMs: 5);
      addTearDown(delayedCoord.dispose);
      final hw = _SpyHardwareController(
        trackerService: service,
        cameraSource: source,
      );
      final binding = TestWidgetsFlutterBinding.ensureInitialized();

      delayedCoord.running = true;
      service.startSession(
        coordinator: delayedCoord,
        cameraSource: source,
        dexId: 'dex_kanto',
        hardwareController: hw,
      );

      // Fullscreen backgrounding -> releases hardware and stops coordinator
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(hw.lifecycleStates, contains(AppLifecycleState.paused));
      expect(hw.disposeHardwareCalls, 1);
      expect(delayedCoord.running, isFalse);

      // Fullscreen resume when NOT manually paused -> re-inits hardware and restarts coordinator
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(hw.initCalls, 1);
      expect(delayedCoord.running, isTrue);

      // Enter PiP and test hidden state
      service.enterPipMode();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(hw.lifecycleStates, contains(AppLifecycleState.hidden));
      expect(hw.disposeHardwareCalls, 2);
      expect(delayedCoord.running, isFalse);

      // Resume in PiP when NOT manually paused -> restarts coordinator
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(hw.initCalls, 2);
      expect(delayedCoord.running, isTrue);

      // Manual pause in PiP -> background -> resume must re-init camera preview but NOT restart coordinator
      await service.togglePause();
      expect(service.isPaused, isTrue);
      expect(delayedCoord.running, isFalse);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(hw.disposeHardwareCalls, 3);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(hw.initCalls, 3);
      expect(service.isPaused, isTrue);
      expect(delayedCoord.running, isFalse);
    });

    test('startSession owns hardwareController, preserves pause on reattach, and stopSession disposes it once', () async {
      final hw = _SpyHardwareController(
        trackerService: service,
        cameraSource: source,
      );

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
        hardwareController: hw,
      );
      expect(service.activeHardwareController, same(hw));

      await service.togglePause();
      expect(service.isPaused, isTrue);

      // Reattach same session (simulating reopening from PiP)
      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
        hardwareController: hw,
      );
      expect(service.isPaused, isTrue);
      expect(hw.isDisposed, isFalse);
      expect(hw.disposeHardwareCalls, 0);

      await service.stopSession();
      expect(service.activeHardwareController, isNull);
      expect(hw.isDisposed, isTrue);
      expect(hw.disposeHardwareCalls, 1);

      // Subsequent stopSession must not dispose again
      await service.stopSession();
      expect(hw.disposeHardwareCalls, 1);
    });

    test('reattach without hardwareController preserves activeHardwareController and cameraSource ownership', () async {
      final trackedSource = _TrackingMobileCameraSource(
        ocrDriver: MobileOcrDriver(customRecognizer: (_, _) async => const []),
      );
      final hw = _SpyHardwareController(
        trackerService: service,
        cameraSource: trackedSource,
      );

      service.startSession(
        coordinator: coordinator,
        cameraSource: trackedSource,
        dexId: 'dex_kanto',
        hardwareController: hw,
        ownsCameraSource: true,
      );

      // Reattach omitting hardwareController and with ownsCameraSource: false (PiP reopen)
      service.startSession(
        coordinator: coordinator,
        cameraSource: trackedSource,
        dexId: 'dex_kanto',
        ownsCameraSource: false,
      );

      // Allow any accidental unawaited disposal microtasks to run
      await Future<void>.delayed(Duration.zero);

      expect(service.activeHardwareController, same(hw));
      expect(hw.isDisposed, isFalse);
      expect(hw.disposeHardwareCalls, 0);

      await service.stopSession();
      expect(hw.isDisposed, isTrue);
      expect(hw.disposeHardwareCalls, 1);
      expect(trackedSource.disposeCalls, 1);
    });

    test('rapid inactive -> resumed lifecycle serializes hardware dispose before init', () async {
      final delayedCoord = _AsyncDelayCoordinator(startDelayMs: 5, stopDelayMs: 5);
      addTearDown(delayedCoord.dispose);
      final hw = _SpyHardwareController(
        trackerService: service,
        cameraSource: source,
        disposeDelayMs: 25,
      );
      final binding = TestWidgetsFlutterBinding.ensureInitialized();

      delayedCoord.running = true;
      service.startSession(
        coordinator: delayedCoord,
        cameraSource: source,
        dexId: 'dex_kanto',
        hardwareController: hw,
      );

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(hw.ops, ['dispose_begin', 'dispose_end', 'init_begin', 'init_end']);
    });

    testWidgets('pipCameraPreviewBuilder renders ColoredBox safely if activeHardwareController is already disposed', (tester) async {
      final hw = _SpyHardwareController(
        trackerService: service,
        cameraSource: source,
      );

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
        hardwareController: hw,
      );

      final builder = service.pipCameraPreviewBuilder;
      expect(builder, isNotNull);

      hw.dispose();

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(builder: builder!),
        ),
      );
      expect(find.byType(ColoredBox), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
