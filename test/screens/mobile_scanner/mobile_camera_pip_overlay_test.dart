import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/screens/mobile_scanner/widgets/mobile_camera_pip_overlay.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_tracker_service.dart';
import 'package:pkscope/services/mobile_scanner/mobile_ocr_driver.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';

void main() {
  group('MobileCameraPipOverlay Widget Tests (TDD)', () {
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

    testWidgets('is draggable, shows latest encounter, and keeps background app interactive', (tester) async {
      int backgroundClicks = 0;
      int expandClicks = 0;

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.setRegions([
        NormalizedScanRect(
          id: 'zone_a',
          role: CameraZoneRole.scan,
          left: 0.1,
          top: 0.7,
          width: 0.8,
          height: 0.2,
          colorHex: 0xFF10B981,
          label: 'Zone A',
        ),
      ]);
      service.handleScannerEvent(
        ScannerEvent(
          type: ScannerEventType.caught,
          pokemonId: 4,
          rawText: 'Glumanda wurde gefangen!',
          matchedName: 'Glumanda',
          isShiny: true,
          timestamp: DateTime(2026),
        ),
      );
      service.enterPipMode();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Center(
                  child: ElevatedButton(
                    key: const Key('bg_app_button'),
                    onPressed: () => backgroundClicks++,
                    child: const Text('Dex-Box öffnen'),
                  ),
                ),
                MobileCameraPipOverlay(
                  service: service,
                  onExpand: () => expandClicks++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      // Background button remains clickable while PiP is floating
      await tester.tap(find.byKey(const Key('bg_app_button')));
      expect(backgroundClicks, 1);

      expect(find.byKey(const Key('mobile_pip_window')), findsOneWidget);
      expect(find.textContaining('Glumanda'), findsOneWidget);

      // Drag PiP window
      final beforePos = service.pipPosition;
      await tester.drag(find.byKey(const Key('mobile_pip_drag_area')), const Offset(-60, -80));
      await tester.pumpAndSettle();
      expect(service.pipPosition, isNot(equals(beforePos)));

      // Pause/Resume inside PiP
      await tester.tap(find.byKey(const Key('btn_pip_toggle_pause')));
      await tester.pump();
      expect(service.isPaused, isTrue);

      // Expand back to full scanner
      await tester.tap(find.byKey(const Key('btn_pip_expand')));
      await tester.pump();
      expect(expandClicks, 1);

      // Close stops tracking & hides PiP
      await tester.tap(find.byKey(const Key('btn_pip_close')));
      await tester.pump();
      expect(service.isPipVisible, isFalse);
      expect(find.byKey(const Key('mobile_pip_window')), findsNothing);
    });

    testWidgets('renders inside MaterialApp.builder without Overlay ancestor or overflow errors', (tester) async {
      int expandClicks = 0;

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.enterPipMode();

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => Stack(
            children: [
              child ?? const SizedBox(),
              MobileCameraPipOverlay(
                service: service,
                onExpand: () => expandClicks++,
              ),
            ],
          ),
          home: const Scaffold(
            body: Center(child: Text('Home')),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('mobile_pip_window')), findsOneWidget);
      expect(find.byKey(const Key('btn_pip_expand')), findsOneWidget);
      expect(find.byKey(const Key('btn_pip_close')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_pip_expand')));
      await tester.pump();
      expect(expandClicks, 1);

      await tester.tap(find.byKey(const Key('btn_pip_close')));
      await tester.pump();
      expect(service.isPipVisible, isFalse);
    });

    testWidgets('entire PiP window including localized draggable footer bar works in DE and EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.enterPipMode();

      await tester.pumpWidget(
        TranslationProvider(
          child: Builder(
            builder: (context) => MaterialApp(
              locale: TranslationProvider.of(context).flutterLocale,
              builder: (context, child) => Stack(
                children: [
                  child ?? const SizedBox(),
                  MobileCameraPipOverlay(service: service),
                ],
              ),
              home: const Scaffold(body: SizedBox()),
            ),
          ),
        ),
      );
      await tester.pump();

      final beforePos = service.pipPosition;
      final footerFinder = find.byKey(const Key('mobile_pip_footer_bar'));
      expect(footerFinder, findsOneWidget);
      expect(find.text('Bewegbar'), findsOneWidget);

      await tester.drag(find.text('Bewegbar'), const Offset(40, 50));
      await tester.pump();
      expect(service.pipPosition, isNot(equals(beforePos)));

      // Runtime switch to English updates footer label without overflow
      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Draggable'), findsOneWidget);
    });

    testWidgets('double-tap on preview expands PiP while rapid footer taps do not', (tester) async {
      int expandClicks = 0;

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.enterPipMode();

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => Stack(
            children: [
              child ?? const SizedBox(),
              MobileCameraPipOverlay(
                service: service,
                onExpand: () => expandClicks++,
              ),
            ],
          ),
          home: const Scaffold(body: SizedBox()),
        ),
      );
      await tester.pump();

      // Rapid taps on footer buttons must NOT trigger expand
      await tester.tap(find.byKey(const Key('btn_pip_toggle_pause')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const Key('btn_pip_toggle_pause')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(expandClicks, 0);

      // Double-tap on preview area expands PiP
      final tapArea = find.byKey(const Key('mobile_pip_preview_tap_area'));
      expect(tapArea, findsOneWidget);
      await tester.tap(tapArea);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(tapArea);
      await tester.pumpAndSettle();
      expect(expandClicks, 1);
    });

    testWidgets('clamps safely inside 320x480 portrait and 800x360 landscape without overflow', (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;

      service.startSession(
        coordinator: coordinator,
        cameraSource: source,
        dexId: 'dex_kanto',
      );
      service.enterPipMode();

      // 320x480 small portrait
      tester.view.physicalSize = const Size(320, 480);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => Stack(
            children: [
              child ?? const SizedBox(),
              MobileCameraPipOverlay(service: service),
            ],
          ),
          home: const Scaffold(body: SizedBox()),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.drag(find.byKey(const Key('mobile_pip_drag_area')), const Offset(500, 600));
      await tester.pumpAndSettle();
      expect(service.pipPosition.dx, lessThanOrEqualTo(320 - MobileCameraPipOverlay.defaultPipSize.width));
      expect(service.pipPosition.dy, lessThanOrEqualTo(480 - MobileCameraPipOverlay.defaultPipSize.height));

      // 800x360 landscape
      tester.view.physicalSize = const Size(800, 360);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('footer torch and pause buttons expose localized Semantics labels in DE and EN', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        LocaleSettings.setLocaleSync(AppLocale.de);
        addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

        service.startSession(
          coordinator: coordinator,
          cameraSource: source,
          dexId: 'dex_kanto',
        );
        service.enterPipMode();

        await tester.pumpWidget(
          TranslationProvider(
            child: Builder(
              builder: (context) => MaterialApp(
                locale: TranslationProvider.of(context).flutterLocale,
                builder: (context, child) => Stack(
                  children: [
                    child ?? const SizedBox(),
                    MobileCameraPipOverlay(service: service),
                  ],
                ),
                home: const Scaffold(body: SizedBox()),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.bySemanticsLabel(t.scanner_mob_torch), findsOneWidget);
        expect(find.bySemanticsLabel(t.scanner_dock_pause_tooltip), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_pip_toggle_pause')));
        await tester.pump();
        expect(find.bySemanticsLabel(t.scanner_dock_resume_tooltip), findsOneWidget);

        LocaleSettings.setLocaleSync(AppLocale.en);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(t.scanner_mob_torch), findsOneWidget);
        expect(find.bySemanticsLabel(t.scanner_dock_resume_tooltip), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });
  });
}
