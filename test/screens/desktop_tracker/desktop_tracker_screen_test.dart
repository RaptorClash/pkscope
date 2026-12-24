import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/screens/desktop_tracker/desktop_tracker_screen.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/custom_pattern_studio_dialog.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_event_feed_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_target_dex_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_target_focus_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_tracker_dialogs.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/dex_selection_modal.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/floating_overlay_hud.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/live_frame_thumbnail.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/screen_snipping_overlay.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/tracker_settings_dialog.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_system_snipping_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/desktop_tracker/evolution_chain_helper.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/tracker_alert_service.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/desktop_tracker/windows_desktop_bridge.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';
import 'package:pkscope/services/shiny_auto_counter/shiny_auto_counter_service.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/tracker_platform_helper.dart';

class MockCaptureDriver implements DesktopCaptureDriver {
  int captureCount = 0;
  Rect? lastCrop;
  ScreenRegion? lastScreenRegion;
  DesktopWindowInfo? lastWindow;

  @override
  Future<CapturedFrame?> captureWindow({
    required DesktopWindowInfo window,
    Rect? cropRegion,
    ScreenRegion? screenRegion,
  }) async {
    captureCount++;
    lastWindow = window;
    lastCrop = cropRegion;
    lastScreenRegion = screenRegion;
    return const CapturedFrame(
      width: 800,
      height: 600,
      bytes: [1, 2, 3],
    );
  }
}

class MockOcrDriver implements DesktopOcrDriver {
  String textToReturn = 'Glumanda wurde gefangen!';
  int ocrCount = 0;

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    ocrCount++;
    if (textToReturn.isEmpty) return [];
    return [textToReturn];
  }
}

class MockDexProvider extends Mock implements DexProvider {}

class _ReactiveMockDexProvider extends Mock
    with ChangeNotifier
    implements DexProvider {}

class MockSettingsProvider extends ChangeNotifier implements SettingsProvider {
  @override
  String currentLanguage = 'de';

  @override
  String pokemonLanguage = 'de';

  @override
  String get effectivePokemonLanguage => pokemonLanguage == 'auto' ? currentLanguage : pokemonLanguage;

  @override
  void setPokemonLanguage(String lang) {
    pokemonLanguage = lang;
    notifyListeners();
  }

  @override
  void setLanguage(String lang) {
    currentLanguage = lang;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserDex extends Fake implements UserDex {}

class FakeWindowsDesktopBridge implements DesktopPlatformBridge {
  final Future<bool> Function(NativeHudState state)? onShowHud;
  final Future<void> Function()? onHideHud;
  final List<({ScreenRegion? region, bool active})> borderCalls = [];
  final List<List<OverlayBorderSpec>> overlayBorderCalls = [];
  final List<NativeHudState> updateHudCalls = [];

  FakeWindowsDesktopBridge({this.onShowHud, this.onHideHud});

  @override
  ValueChanged<NativeHudAction>? onHudAction;

  @override
  Future<void> setScanRegionBorder(
    ScreenRegion? region, {
    bool active = true,
  }) async {
    borderCalls.add((region: region, active: active));
  }

  @override
  Future<void> setOverlayBorders(List<OverlayBorderSpec> borders) async {
    overlayBorderCalls.add(borders);
    if (borders.isEmpty) {
      borderCalls.add((region: null, active: false));
    } else {
      for (final b in borders) {
        borderCalls.add((region: b.region, active: true));
      }
    }
  }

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
    await onHideHud?.call();
  }

  @override
  Future<OcrRecognitionResult> recognizeText(
    CapturedFrame frame, {
    String? languageTag,
    String? preprocessProfile,
  }) async =>
      const OcrRecognitionResult();

  @override
  Future<NativeCaptureAnalyzeResult?> captureAndAnalyze(
    NativeCaptureAnalyzeRequest request,
  ) async =>
      null;

  @override
  Future<void> clearNativeScanCache() async {}

  @override
  Future<bool> showFloatingHud(NativeHudState state) async {
    return (await onShowHud?.call(state)) ?? true;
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
  Future<bool> updateFloatingHud(NativeHudState state) async {
    updateHudCalls.add(state);
    return true;
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeUserDex());
  });

  group('DesktopTrackerScreen Widget Tests (TDD)', () {
    late ScannerCoordinator coordinator;
    late MockScannerSource mockSource;
    late MockDexProvider mockDexProvider;

    final kantoDex = UserDex(
      id: 'dex_kanto',
      title: 'Kanto Living Dex',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['1'],
    );

    final johtoDex = UserDex(
      id: 'dex_johto',
      title: 'Johto Living Dex',
      region: 'johto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['152'],
    );

    setUp(() {
      TrackerPlatformHelper.debugOverlaySupportedOverride = () => true;
      mockSource = MockScannerSource();
      mockDexProvider = MockDexProvider();

      when(() => mockDexProvider.userDexes).thenReturn([kantoDex, johtoDex]);
      when(() => mockDexProvider.allPokemon).thenReturn(<Pokemon>[]);
      when(() => mockDexProvider.saveUserDexAndSync(any()))
          .thenAnswer((_) async {});

      coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([
          const PokemonMatcherEntry(id: 4, name: 'Glumanda', language: 'de'),
          const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      coordinator.bindSource(mockSource);
    });

    tearDown(() async {
      TrackerPlatformHelper.resetDebugOverrides();
      await DesktopTrackerService.instance.stopTracking();
      await coordinator.dispose();
      await mockSource.dispose();
    });

    Widget createWidgetUnderTest({
      String? initialDexId,
      List<DesktopWindowInfo>? detectedWindows,
      DesktopWindowSource? windowSource,
      DesktopSystemSnippingService? snippingService,
    }) {
      return ChangeNotifierProvider<DexProvider>.value(
        value: mockDexProvider,
        child: MaterialApp(
          home: DesktopTrackerScreen(
            coordinator: coordinator,
            initialDexId: initialDexId,
            windowSource: windowSource,
            snippingService: snippingService,
            detectedWindows: detectedWindows ?? WindowDetector().getFallbackWindows(),
          ),
        ),
      );
    }

    testWidgets('Renders DesktopTrackerScreen with clean AppBar (NO redundant Nationaldex)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.text('Desktop Tracker & Overlay'), findsOneWidget);
      // Redundant top-right AppBar Dex pill MUST be gone:
      expect(find.byKey(const Key('target_dex_pill')), findsNothing);

      // Window dropdown & controls should be present
      expect(find.byKey(const Key('emulator_dropdown')), findsOneWidget);
      expect(find.byKey(const Key('card_active_target_dex')), findsOneWidget);
      expect(find.byKey(const Key('btn_open_floating_hud')), findsOneWidget);
      expect(find.byKey(const Key('btn_alert_settings')), findsOneWidget);
    });

    testWidgets('Pre-selects target dex from initialDexId and displays Dex Preview Card', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_johto'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Johto Living Dex'), findsWidgets);
    });

    testWidgets('Displays live scanner event and marks caught in target dex', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_kanto'));
      await tester.pumpAndSettle();

      // Process catch text through coordinator (auto-marks Glumanda as caught)
      await coordinator.processText('Glumanda wurde gefangen!');
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.textContaining('Glumanda'), findsWidgets);
      expect(kantoDex.caughtIds, contains('4'));

      // Issue #67: Since Glumanda is already caught, the button shows "Austragen"
      final unmarkBtn = find.byKey(const Key('btn_unmark_caught_in_dex'));
      expect(unmarkBtn, findsOneWidget);
      await tester.scrollUntilVisible(unmarkBtn, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(unmarkBtn);
      await tester.pumpAndSettle();

      expect(kantoDex.caughtIds, isNot(contains('4')));
      expect(find.byType(SnackBar), findsNothing);

      // Now "In Ziel-Dex eintragen" button is visible and tapping it marks caught again
      final markBtn = find.byKey(const Key('btn_mark_caught_in_dex'));
      expect(markBtn, findsOneWidget);
      await tester.tap(markBtn);
      await tester.pumpAndSettle();

      expect(kantoDex.caughtIds, contains('4'));
      verify(() => mockDexProvider.saveUserDexAndSync(kantoDex)).called(3);
    });

    testWidgets('Tapping Dex Preview Card opens DexSelectionModal and switches dex', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_kanto'));
      await tester.pumpAndSettle();

      // Tap on Dex preview card
      await tester.tap(find.byKey(const Key('card_active_target_dex')));
      await tester.pumpAndSettle();

      expect(find.byType(DexSelectionModal), findsOneWidget);

      // Tap Johto Dex
      await tester.tap(find.text('Johto Living Dex'));
      await tester.pumpAndSettle();

      // Modal closed, Johto Dex is selected
      expect(find.byType(DexSelectionModal), findsNothing);
      expect(find.textContaining('Johto Living Dex'), findsWidgets);
    });

    testWidgets('Tapping Floating HUD button displays floating overlay HUD', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.byType(FloatingOverlayHud), findsNothing);

      // Tap Floating HUD button in AppBar
      await tester.tap(find.byKey(const Key('btn_open_floating_hud')));
      await tester.pumpAndSettle();

      expect(find.byType(FloatingOverlayHud), findsOneWidget);
    });

    testWidgets('Tapping Snipping button opens ScreenSnippingOverlay and saves crop', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      final snippingBtn = find.byKey(const Key('btn_start_snipping'));
      expect(snippingBtn, findsOneWidget);
      await tester.tap(snippingBtn);
      await tester.pump();

      expect(find.byType(ScreenSnippingOverlay), findsOneWidget);

      // Drag to select rect (below AppBar and instruction bar)
      final gesture = await tester.startGesture(const Offset(100, 150));
      await tester.pump();
      await gesture.moveTo(const Offset(500, 300));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_confirm_snipping')));
      await tester.pumpAndSettle();

      // Snipping overlay closed and active mode label + snippet preview card updated
      expect(find.byType(ScreenSnippingOverlay), findsNothing);
      expect(find.textContaining('400×150'), findsWidgets);
      expect(
        tester.widget<Text>(find.byKey(const Key('label_active_scan_mode'))).data,
        contains('400×150'),
      );
    });

    testWidgets('Tapping Alert Settings opens Alert Settings Dialog', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      // Tap alert settings button
      await tester.tap(find.byKey(const Key('btn_alert_settings')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Alarm- & Signal-Einstellungen'), findsOneWidget);
      expect(find.byKey(const Key('switch_sound_shiny')), findsOneWidget);
      expect(find.byKey(const Key('switch_sound_alpha')), findsOneWidget);
      expect(find.byKey(const Key('switch_sound_normal')), findsOneWidget);
    });

    testWidgets('Refresh with changing window title does not crash dropdown assertion', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const initialWindows = [
        DesktopWindowInfo(
          id: 16404,
          title: '[92/60] melonDS 1.1',
          processName: 'melonDS.exe',
          emulatorType: EmulatorType.melonds,
        ),
      ];

      await tester.pumpWidget(createWidgetUnderTest(detectedWindows: initialWindows));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('emulator_dropdown')), findsOneWidget);
      expect(find.text('[92/60] melonDS 1.1'), findsOneWidget);
    });

    testWidgets('Target Dex Card calculates accurate progress and NEVER displays caught > total', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Dex with 1452 items in caughtIds (all base 1025 + extra forms/trades)
      final largeCaughtDex = UserDex(
        id: 'dex_national_large',
        title: 'Nationaldex',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: false,
        includeGifts: false,
        isShinyDex: false,
        caughtIds: List.generate(1452, (i) => '${i + 1}'),
      );

      when(() => mockDexProvider.userDexes).thenReturn([largeCaughtDex]);

      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_national_large'));
      await tester.pumpAndSettle();

      // Must NEVER display "1452 von 1025 gefangen"
      expect(find.text('1452 von 1025 gefangen'), findsNothing);
      expect(find.textContaining('1025 von 1025 gefangen'), findsOneWidget);
      expect(find.text('100.0%'), findsOneWidget);
    });

    testWidgets('Scan Presets buttons for DS Top and Bottom screens update active scan mode', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      // DS Top screen preset button
      final btnDsTop = find.byKey(const Key('btn_scan_mode_ds_top'));
      expect(btnDsTop, findsOneWidget);
      await tester.tap(btnDsTop);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('label_active_scan_mode')), findsOneWidget);
      expect(find.textContaining('DS Oben'), findsWidgets);

      // DS Bottom screen preset button
      final btnDsBottom = find.byKey(const Key('btn_scan_mode_ds_bottom'));
      expect(btnDsBottom, findsOneWidget);
      await tester.tap(btnDsBottom);
      await tester.pumpAndSettle();

      expect(find.textContaining('DS Unten'), findsWidgets);
    });

    testWidgets('Tapping "Jetzt scannen" triggers single scan and processes recognized text', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockCapture = MockCaptureDriver();
      final mockOcr = MockOcrDriver()..textToReturn = 'Ein wildes Pikachu erscheint!';
      final testSource = DesktopWindowSource(
        captureDriver: mockCapture,
        ocrDriver: mockOcr,
      );
      addTearDown(() async {
        await testSource.dispose();
      });

      await tester.pumpWidget(createWidgetUnderTest(windowSource: testSource));
      await tester.pumpAndSettle();

      final btnScanNow = find.byKey(const Key('btn_scan_now'));
      expect(btnScanNow, findsOneWidget);
      await tester.ensureVisible(btnScanNow);
      await tester.tap(btnScanNow);
      await tester.pumpAndSettle();

      expect(mockCapture.captureCount, greaterThanOrEqualTo(1));
      expect(mockOcr.ocrCount, greaterThanOrEqualTo(1));
      expect(find.text('Pikachu'), findsWidgets);
    });

    testWidgets('Dropdown contains Desktop / Primary Screen option and can be selected', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      final dropdown = find.byKey(const Key('emulator_dropdown'));
      expect(dropdown, findsOneWidget);

      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      expect(find.textContaining('Desktop').last, findsOneWidget);
    });

    testWidgets('Removed Einzelbild (Win+Shift+S / Zwischenablage) and Schnelltest (OCR-Simulator) controls are absent', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_desktop_system_snipping')), findsNothing);
      expect(find.byKey(const Key('btn_paste_clipboard_screenshot')), findsNothing);
      expect(find.textContaining('Einzelbild:'), findsNothing);
      expect(find.textContaining('Schnelltest'), findsNothing);
      expect(find.textContaining('OCR-Simulator'), findsNothing);
    });

    testWidgets('Native desktopSnippingLauncher sets global multi-monitor ScreenRegion and shows coordinates preview', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final samplePng = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82
      ]);

      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(() async => await activeSource.dispose());

      int launchCount = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
              desktopSnippingLauncher: () async {
                launchCount++;
                return ScreenRegionCaptureResult(
                  region: ScreenRegion(
                    x: -1200,
                    y: 300,
                    width: 480,
                    height: 150,
                    isAbsoluteScreen: true,
                    label: 'Desktop-Snipping',
                  ),
                  previewBytes: samplePng,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_start_snipping')));
      await tester.pumpAndSettle();

      expect(launchCount, 1);
      expect(find.byType(ScreenSnippingOverlay), findsNothing);
      expect(activeSource.screenRegion, isNotNull);
      expect(activeSource.screenRegion!.x, -1200.0);
      expect(activeSource.screenRegion!.y, 300.0);
      expect(activeSource.screenRegion!.width, 480.0);
      expect(activeSource.screenRegion!.height, 150.0);
      expect(find.byKey(const Key('desktop_snippet_preview_card')), findsOneWidget);
      expect(find.textContaining('480×150'), findsWidgets);
    });

    testWidgets('Cancelling native desktopSnippingLauncher preserves existing scan region', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
              desktopSnippingLauncher: () async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_start_snipping')));
      await tester.pumpAndSettle();

      expect(activeSource.screenRegion, isNull);
      expect(find.byKey(const Key('desktop_snippet_preview_card')), findsNothing);
    });

    testWidgets('Uses SettingsProvider effectivePokemonLanguage for OCR and updates dynamically on language change', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final settingsProvider = MockSettingsProvider()..pokemonLanguage = 'de';
      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(activeSource.ocrLanguageTag, 'de-DE');
      expect(find.byKey(const Key('badge_ocr_language')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('badge_ocr_language')),
          matching: find.textContaining('de-DE'),
        ),
        findsOneWidget,
      );

      settingsProvider.setPokemonLanguage('ja');
      await tester.pumpAndSettle();

      expect(activeSource.ocrLanguageTag, 'ja-JP');
      expect(
        find.descendant(
          of: find.byKey(const Key('badge_ocr_language')),
          matching: find.textContaining('ja-JP'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Native HUD bridge receives anchorRect from selected screenRegion or window bounds', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final shownStates = <NativeHudState>[];
      bool hidHud = false;

      final fakeBridge = FakeWindowsDesktopBridge(
        onShowHud: (s) async {
          shownStates.add(s);
          return true;
        },
        onHideHud: () async {
          hidHud = true;
        },
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              nativeBridge: fakeBridge,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 100,
                  hwnd: 555,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  bounds: Rect.fromLTWH(200, 120, 1024, 768),
                  width: 1024,
                  height: 768,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_open_floating_hud')));
      await tester.pumpAndSettle();

      expect(shownStates, isNotEmpty);
      expect(shownStates.last.anchorRect, const Rect.fromLTWH(200, 120, 1024, 768));

      await tester.tap(find.byKey(const Key('btn_open_floating_hud')));
      await tester.pumpAndSettle();
      expect(hidHud, isTrue);
    });

    testWidgets('Does not auto-scan full desktop monitor on open when no emulator or custom region is active', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: MockOcrDriver(),
        pollInterval: const Duration(milliseconds: 50),
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: [DesktopWindowInfo.primaryScreen()],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('Pausiert'), findsOneWidget);
      expect(captureDriver.captureCount, 0);
    });

    testWidgets('Selecting desktop scan region auto-starts continuous OCR, updates live preview text, and sets native border', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final ocrDriver = MockOcrDriver()..textToReturn = 'Route 2 · Hohes Gras';
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: ocrDriver,
      );
      addTearDown(() async => await activeSource.dispose());

      final fakeBridge = FakeWindowsDesktopBridge();

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              nativeBridge: fakeBridge,
              detectedWindows: [DesktopWindowInfo.primaryScreen()],
              desktopSnippingLauncher: () async => ScreenRegionCaptureResult(
                region: ScreenRegion(
                  x: 120,
                  y: 420,
                  width: 500,
                  height: 140,
                  isAbsoluteScreen: true,
                  label: 'Live-OCR',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially paused on Desktop-only fallback
      expect(find.text('Pausiert'), findsOneWidget);

      final startSnippingBtn = find.byKey(const Key('btn_start_snipping'));
      await tester.ensureVisible(startSnippingBtn);
      await tester.tap(startSnippingBtn);
      await tester.pumpAndSettle();

      // Now live continuous OCR must be active + live recognized text shown + native border notified
      expect(find.text('OCR Aktiv'), findsOneWidget);
      expect(captureDriver.captureCount, greaterThanOrEqualTo(1));
      expect(
        find.descendant(
          of: find.byKey(const Key('desktop_snippet_preview_card')),
          matching: find.textContaining('Route 2 · Hohes Gras'),
        ),
        findsOneWidget,
      );
      expect(fakeBridge.borderCalls.any((b) => b.region != null && b.active), isTrue);
    });

    testWidgets('Target Dex avatar strips punctuation so Alola (US/UM Akala) renders AU instead of A(', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final alolaDex = UserDex(
        id: 'dex_alola_akala',
        title: 'Alola (US/UM Akala)',
        region: 'alola',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: const [],
      );
      when(() => mockDexProvider.userDexes).thenReturn([alolaDex]);

      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_alola_akala'));
      await tester.pumpAndSettle();

      expect(find.text('A('), findsNothing);
      expect(find.text('AU'), findsOneWidget);
    });

    testWidgets('Window mode displays active scan preview card with window info and triggers live frame capture', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final ocrDriver = MockOcrDriver()..textToReturn = 'Route 201';
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: ocrDriver,
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  width: 960,
                  height: 1040,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('active_scan_preview_card')), findsOneWidget);
      expect(captureDriver.captureCount, greaterThanOrEqualTo(1));
      expect(find.textContaining('Route 201'), findsWidgets);
    });

    testWidgets('Custom desktop region shows clear source banner and allows switching back to window mode', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeBridge = FakeWindowsDesktopBridge();
      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              nativeBridge: fakeBridge,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  width: 960,
                  height: 1040,
                ),
              ],
              desktopSnippingLauncher: () async => ScreenRegionCaptureResult(
                region: ScreenRegion(
                  x: 200,
                  y: 300,
                  width: 500,
                  height: 180,
                  isAbsoluteScreen: true,
                  label: 'Desktop-Snipping',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_region_source_banner')), findsNothing);

      await tester.tap(find.byKey(const Key('btn_start_snipping')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_region_source_banner')), findsOneWidget);
      expect(find.byKey(const Key('btn_exit_custom_region')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_exit_custom_region')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_region_source_banner')), findsNothing);
      expect(find.byKey(const Key('active_scan_preview_card')), findsOneWidget);
      expect(fakeBridge.borderCalls.last.region, isNull);
    });

    testWidgets('Temporary OCR diagnostic logs panel is removed from DesktopTrackerScreen', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final ocrDriver = MockOcrDriver()..textToReturn = 'Ein wildes Pikachu erscheint!';
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: ocrDriver,
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  width: 960,
                  height: 1040,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ocr_debug_logs_panel')), findsNothing);
      expect(find.byKey(const Key('btn_copy_ocr_logs')), findsNothing);
      expect(find.byKey(const Key('btn_clear_ocr_logs')), findsNothing);
    });

    testWidgets('Variable OCR refresh rate chips update activeSource.pollInterval and coordinator settings', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final ocrDriver = MockOcrDriver()..textToReturn = '';
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: ocrDriver,
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  width: 960,
                  height: 1040,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default 400ms
      expect(activeSource.pollInterval, const Duration(milliseconds: 400));
      expect(coordinator.settings.scanIntervalMs, 400);

      await tester.ensureVisible(find.byKey(const Key('refresh_rate_250')));
      await tester.tap(find.byKey(const Key('refresh_rate_250')));
      await tester.pumpAndSettle();

      expect(activeSource.pollInterval, const Duration(milliseconds: 250));
      expect(coordinator.settings.scanIntervalMs, 250);

      await tester.ensureVisible(find.byKey(const Key('refresh_rate_1200')));
      await tester.tap(find.byKey(const Key('refresh_rate_1200')));
      await tester.pumpAndSettle();

      expect(activeSource.pollInterval, const Duration(milliseconds: 1200));
      expect(coordinator.settings.scanIntervalMs, 1200);
    });

    testWidgets('Custom OCR patterns button opens dialog and adds new custom pattern to coordinator', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('btn_custom_patterns')));
      await tester.tap(find.byKey(const Key('btn_custom_patterns')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_patterns_dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('custom_pattern_input')),
        'Klasse! {pokemon}',
      );
      await tester.tap(find.byKey(const Key('btn_add_custom_pattern')));
      await tester.pumpAndSettle();

      expect(coordinator.settings.customPatterns, hasLength(1));
      expect(coordinator.settings.customPatterns.first.template, 'Klasse! {pokemon}');
      expect(coordinator.settings.customPatterns.first.eventType, ScannerEventType.caught);
    });

    testWidgets('Selecting a Monitor shows safe Monitor preview card without auto-scanning OCR', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final ocrDriver = MockOcrDriver()..textToReturn = 'Should not run OCR';
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: ocrDriver,
      );
      addTearDown(() async => await activeSource.dispose());

      final monitor1 = DesktopWindowInfo.primaryScreen();
      const melon = DesktopWindowInfo(
        id: 101,
        hwnd: 777,
        title: 'melonDS 1.1',
        processName: 'melonDS.exe',
        emulatorType: EmulatorType.melonds,
        width: 960,
        height: 1040,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: [melon, monitor1],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch dropdown from melonDS to Monitor 1
      await tester.tap(find.byKey(const Key('emulator_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bildschirm 1').last);
      await tester.pumpAndSettle();

      final ocrAfterSwitch = ocrDriver.ocrCount;
      final capturesAfterSwitch = captureDriver.captureCount;

      expect(find.text('Pausiert'), findsOneWidget);
      expect(find.byKey(const Key('active_scan_preview_card')), findsOneWidget);
      expect(find.byKey(const Key('btn_refresh_monitor_preview')), findsOneWidget);

      // Even after waiting longer than scanIntervalMs, OCR must remain idle on Monitor
      await tester.pump(const Duration(milliseconds: 900));
      expect(ocrDriver.ocrCount, ocrAfterSwitch);

      // Tapping Monitor preview refresh captures visual frame without running OCR
      await tester.tap(find.byKey(const Key('btn_refresh_monitor_preview')));
      await tester.pumpAndSettle();
      expect(captureDriver.captureCount, greaterThan(capturesAfterSwitch));
      expect(ocrDriver.ocrCount, ocrAfterSwitch);
    });

    testWidgets('Preprocess profile pills update coordinator settings and active source driver', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(coordinator.settings.preprocessProfile, OcrPreprocessProfile.standard);

      await tester.ensureVisible(find.byKey(const Key('profile_pixelArtDs')));
      await tester.tap(find.byKey(const Key('profile_pixelArtDs')));
      await tester.pumpAndSettle();

      expect(coordinator.settings.preprocessProfile, OcrPreprocessProfile.pixelArtDs);

      await tester.ensureVisible(find.byKey(const Key('profile_cameraDisplay')));
      await tester.tap(find.byKey(const Key('profile_cameraDisplay')));
      await tester.pumpAndSettle();

      expect(coordinator.settings.preprocessProfile, OcrPreprocessProfile.cameraDisplay);
    });

    testWidgets('Pattern Studio dedupes quick templates and evaluates text + photo sandbox', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final smartCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
          PokemonMatcherEntry(id: 560, name: 'Irokex', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await smartCoord.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: smartCoord,
              detectedWindows: const [],
              sandboxImagePicker: () async => const CapturedFrame(
                width: 100,
                height: 40,
                bytes: [1, 2, 3, 4],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('btn_custom_patterns')));
      await tester.tap(find.byKey(const Key('btn_custom_patterns')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_patterns_dialog')), findsOneWidget);

      // Select encounter pill + add quick template without duplicates
      await tester.tap(find.byKey(const Key('type_pill_encounter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_pat_wild')));
      await tester.pumpAndSettle();
      expect(smartCoord.settings.customPatterns, hasLength(1));

      // Tapping same quick preset again must NOT add duplicate
      await tester.tap(find.byKey(const Key('quick_pat_wild')));
      await tester.pumpAndSettle();
      expect(smartCoord.settings.customPatterns, hasLength(1));

      // Live Text Sandbox evaluates Black log against Smart-Search
      await tester.enterText(
        find.byKey(const Key('sandbox_text_input')),
        'Klasse!\nZr-rrokex wrde aefar«t!',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('sandbox_result_card')),
          matching: find.textContaining('Zurrokex'),
        ),
        findsOneWidget,
      );

      // Switch to Photo Sandbox tab & load photo frame
      await tester.tap(find.byKey(const Key('sandbox_tab_photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_sandbox_load_photo')));
      await tester.pumpAndSettle();
      expect(find.textContaining('100×40'), findsOneWidget);
    });

    testWidgets('Safe Event Correction preserves pre-existing & duplicate Dex entries and cleans up single-owner additions', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mutableDex = UserDex(
        id: 'dex_black',
        title: 'Einall Living Dex',
        region: 'unova',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: <String>['559'], // Zurrokex ALREADY in Dex before session!
        shinyIds: <String>['559'],
        alphaIds: <String>[],
      );
      when(() => mockDexProvider.userDexes).thenReturn([mutableDex]);
      when(() => mockDexProvider.allPokemon).thenReturn([
        Pokemon(
          id: 559,
          nameDe: 'Zurrokex',
          nameEn: 'Scraggy',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 180,
          evolutionChainId: 1,
          eggGroups: const [],
          weight: 11.8,
          speed: 48,
          forms: const [],
        ),
        Pokemon(
          id: 560,
          nameDe: 'Irokex',
          nameEn: 'Scrafty',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 90,
          evolutionChainId: 1,
          eggGroups: const [],
          weight: 30.0,
          speed: 58,
          forms: const [],
        ),
        Pokemon(
          id: 554,
          nameDe: 'Flampion',
          nameEn: 'Darumaka',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 120,
          evolutionChainId: 2,
          eggGroups: const [],
          weight: 37.5,
          speed: 50,
          forms: const [],
        ),
      ]);

      final smartCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
          PokemonMatcherEntry(id: 560, name: 'Irokex', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await smartCoord.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: smartCoord,
              initialDexId: 'dex_black',
              detectedWindows: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Case A: Pre-existing 559 event arrives, then user corrects it to 560 -> 559 MUST remain!
      await smartCoord.processText('Zurrokex wurde gefangen!');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_edit_event_0')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('correction_search_field')), 'Irokex');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_pick_pokemon_560')));
      await tester.pumpAndSettle();

      expect(mutableDex.caughtIds, contains('560'));
      expect(mutableDex.caughtIds, contains('559'));
      expect(mutableDex.shinyIds, contains('559'));

      // Case B: Brand-new 554 (Flampion) event arrives (auto-added 554), then corrected to 560 -> 554 IS cleaned up!
      await smartCoord.processText('✨ Flampion wurde gefangen!');
      await tester.pumpAndSettle();
      expect(mutableDex.caughtIds, contains('554'));
      expect(mutableDex.shinyIds, contains('554'));

      await tester.tap(find.byKey(const Key('btn_edit_event_0')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('correction_search_field')), 'Irokex');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_pick_pokemon_560')));
      await tester.pumpAndSettle();

      expect(mutableDex.caughtIds, isNot(contains('554')));
      expect(mutableDex.shinyIds, isNot(contains('554')));
      expect(mutableDex.caughtIds, contains('560'));
      expect(mutableDex.shinyIds, contains('560'));
    });

    testWidgets('Dual-Zone Live-Fokus preset pills & free snipping update activeSource Zone B without adding catches', (tester) async {
      tester.view.physicalSize = const Size(1400, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final captureDriver = MockCaptureDriver();
      final ocrDriver = MockOcrDriver()..textToReturn = '';
      final activeSource = DesktopWindowSource(
        captureDriver: captureDriver,
        ocrDriver: ocrDriver,
      );
      addTearDown(() async => await activeSource.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  width: 960,
                  height: 1040,
                ),
              ],
              desktopSnippingLauncher: () async => ScreenRegionCaptureResult(
                region: ScreenRegion(
                  x: 1120,
                  y: 90,
                  width: 340,
                  height: 95,
                  isAbsoluteScreen: true,
                  label: 'Gegner-HUD',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('focus_preset_disabled')), findsOneWidget);
      expect(find.byKey(const Key('focus_preset_topLeft')), findsOneWidget);
      expect(find.byKey(const Key('focus_preset_topRight')), findsOneWidget);
      expect(find.byKey(const Key('focus_preset_topBanner')), findsOneWidget);
      expect(find.byKey(const Key('btn_live_focus_snipping')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('focus_preset_topRight')));
      await tester.tap(find.byKey(const Key('focus_preset_topRight')));
      await tester.pumpAndSettle();

      expect(activeSource.liveFocusPreset, LiveFocusPreset.topRight);
      expect(coordinator.settings.liveFocusPreset, LiveFocusPreset.topRight);

      await tester.ensureVisible(find.byKey(const Key('btn_live_focus_snipping')));
      await tester.tap(find.byKey(const Key('btn_live_focus_snipping')));
      await tester.pumpAndSettle();

      expect(activeSource.liveFocusPreset, LiveFocusPreset.customRegion);
      expect(activeSource.liveFocusScreenRegion, isNotNull);
      expect(activeSource.liveFocusScreenRegion!.x, 1120);
    });

    testWidgets('Multi-Encounter focus cards render side-by-side and Starter-Schutz blocks & unblocks ignored Pokemon', (tester) async {
      tester.view.physicalSize = const Size(1400, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mutableDex = UserDex(
        id: 'dex_black',
        title: 'Pokémon Schwarz',
        region: 'unova',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: <String>[],
        shinyIds: <String>[],
        alphaIds: <String>[],
      );
      when(() => mockDexProvider.userDexes).thenReturn([mutableDex]);
      when(() => mockDexProvider.allPokemon).thenReturn([
        Pokemon(
          id: 497,
          nameDe: 'Serpiroyal',
          nameEn: 'Serperior',
          hasGenderDifferences: false,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: 1,
          eggGroups: const [],
          weight: 63.0,
          speed: 113,
          forms: const [],
        ),
        Pokemon(
          id: 551,
          nameDe: 'Ganovil',
          nameEn: 'Sandile',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 180,
          evolutionChainId: 2,
          eggGroups: const [],
          weight: 15.2,
          speed: 65,
          forms: const [],
        ),
        Pokemon(
          id: 559,
          nameDe: 'Zurrokex',
          nameEn: 'Scraggy',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 180,
          evolutionChainId: 3,
          eggGroups: const [],
          weight: 11.8,
          speed: 48,
          forms: const [],
        ),
      ]);

      final multiCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 497, name: 'Serpiroyal', language: 'de'),
          PokemonMatcherEntry(id: 551, name: 'Ganovil', language: 'de'),
          PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await multiCoord.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: multiCoord,
              initialDexId: 'dex_black',
              detectedWindows: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Multi-Encounter from Zone B -> renders both enemies in Aktueller Live-Fokus
      await multiCoord.processFrameText(
        'Zurrokex Lv.16   Ganovil Lv.17',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('focus_enemy_card_559')), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_551')), findsOneWidget);
      expect(mutableDex.caughtIds, isEmpty);

      // Starter/Team-Schutz via Event Correction dialog
      await multiCoord.processText('Serpiroyal wurde gefangen!');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_edit_event_0')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_ignore_team_pokemon_497')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_ignore_team_pokemon_497')));
      await tester.pumpAndSettle();

      expect(multiCoord.settings.ignoredPokemonIds, contains(497));
      expect(find.byKey(const Key('ignored_pokemon_chip_497')), findsOneWidget);
    });

    testWidgets('Unified Zone A/B cards, border visibility switch, multi-instance controls, and Top-10% sprite correction dialog', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mockDexProvider = MockDexProvider();
      final testDex = UserDex(
        id: 'dex_black',
        title: 'Nationaldex',
        region: 'national',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: const [],
      );
      when(() => mockDexProvider.userDexes).thenReturn([testDex]);
      when(() => mockDexProvider.allPokemon).thenReturn([
        Pokemon(id: 554, nameDe: 'Flampion', nameEn: 'Darumaka', hasGenderDifferences: false, genderRate: 4, captureRate: 120, evolutionChainId: 282, eggGroups: const [], weight: 37.5, speed: 50, forms: const []),
        Pokemon(id: 555, nameDe: 'Flampivian', nameEn: 'Darmanitan', hasGenderDifferences: false, genderRate: 4, captureRate: 60, evolutionChainId: 282, eggGroups: const [], weight: 92.9, speed: 95, forms: const []),
        Pokemon(id: 136, nameDe: 'Flamara', nameEn: 'Flareon', hasGenderDifferences: false, genderRate: 1, captureRate: 45, evolutionChainId: 67, eggGroups: const [], weight: 25.0, speed: 65, forms: const []),
        Pokemon(id: 25, nameDe: 'Pikachu', nameEn: 'Pikachu', hasGenderDifferences: true, genderRate: 4, captureRate: 190, evolutionChainId: 10, eggGroups: const [], weight: 6.0, speed: 90, forms: const []),
      ]);

      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 555, name: 'Flampivian', language: 'de'),
          PokemonMatcherEntry(id: 136, name: 'Flamara', language: 'de'),
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        ]),
        settings: ScannerSettings.defaults().copyWith(
          liveFocusPreset: LiveFocusPreset.topBanner,
          showScreenBorders: true,
        ),
      );
      addTearDown(() async => await coord.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coord,
              initialDexId: 'dex_black',
              detectedWindows: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Identical Zone A & Zone B cards present
      expect(find.byKey(const Key('scan_zone_a_card')), findsOneWidget);
      expect(find.byKey(const Key('scan_zone_b_card')), findsOneWidget);

      // Border visibility switch toggles showScreenBorders
      final borderSwitch = find.byKey(const Key('switch_screen_borders'));
      expect(borderSwitch, findsOneWidget);
      await tester.ensureVisible(borderSwitch);
      await tester.tap(borderSwitch);
      await tester.pumpAndSettle();
      expect(coord.settings.showScreenBorders, isFalse);

      // Multi-Instance section & 2x2 quick split button
      expect(find.byKey(const Key('multi_instance_card')), findsOneWidget);

      // Process encounter -> open redesigned Event Correction Dialog with descending % + sprites + demoted ignore button
      await coord.processText('Ein wildes Fdlanp,io.n erscheint!');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_edit_event_0')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('correction_top_candidates_header')), findsOneWidget);
      expect(find.byKey(const Key('correction_pct_badge_554')), findsOneWidget);
      expect(find.byKey(const Key('btn_ignore_team_pokemon_554')), findsOneWidget);

      // Extra Pokémon outside Top-10 (#25 Pikachu) must NOT appear when search is empty, ONLY when searched!
      expect(find.byKey(const Key('edit_pick_pokemon_25')), findsNothing);
      await tester.enterText(find.byKey(const Key('correction_search_field')), 'Pikachu');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('edit_pick_pokemon_25')), findsOneWidget);
    });

    testWidgets('Coupled X-Instance cards support drawing Scan/Fokus independently, binding windows, and multi-border overlays', (tester) async {
      tester.view.physicalSize = const Size(1400, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeBridge = FakeWindowsDesktopBridge();
      final mockDexProvider = MockDexProvider();
      when(() => mockDexProvider.userDexes).thenReturn(const []);
      when(() => mockDexProvider.allPokemon).thenReturn(const []);

      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await coord.dispose());

      int snipCount = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coord,
              nativeBridge: fakeBridge,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 1001,
                  title: 'melonDS #1',
                  processName: 'melonDS.exe',
                  width: 960,
                  height: 1040,
                  bounds: Rect.fromLTWH(0, 0, 960, 1040),
                ),
                DesktopWindowInfo(
                  id: 202,
                  hwnd: 2002,
                  title: 'melonDS #2',
                  processName: 'melonDS.exe',
                  width: 960,
                  height: 1040,
                  bounds: Rect.fromLTWH(960, 0, 960, 1040),
                ),
              ],
              desktopSnippingLauncher: () async {
                snipCount++;
                return ScreenRegionCaptureResult(
                  region: ScreenRegion(
                    x: 100.0 * snipCount,
                    y: 200,
                    width: 300,
                    height: 90,
                    isAbsoluteScreen: true,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Legacy strip splitter buttons replaced by coupled "+ Instanz hinzufügen"
      expect(find.byKey(const Key('btn_multi_grid_1x2')), findsNothing);
      final addInstBtn = find.byKey(const Key('btn_multi_add_instance'));
      expect(addInstBtn, findsOneWidget);

      // Add Instanz #2 and Instanz #3
      await tester.ensureVisible(addInstBtn);
      await tester.tap(addInstBtn);
      await tester.pumpAndSettle();
      await tester.tap(addInstBtn);
      await tester.pumpAndSettle();

      expect(coord.settings.multiInstanceSlots, hasLength(2));
      expect(coord.settings.multiInstanceSlots[0].id, 2);
      expect(coord.settings.multiInstanceSlots[1].id, 3);
      expect(find.byKey(const Key('multi_instance_card_2')), findsOneWidget);
      expect(find.byKey(const Key('multi_instance_card_3')), findsOneWidget);

      // Draw Scan #2 and Fokus #2 independently -> coupled slot #2 gets both regions!
      final drawScan2 = find.byKey(const Key('btn_multi_draw_scan_2'));
      await tester.ensureVisible(drawScan2);
      await tester.tap(drawScan2);
      await tester.pumpAndSettle();

      final drawFocus2 = find.byKey(const Key('btn_multi_draw_focus_2'));
      await tester.ensureVisible(drawFocus2);
      await tester.tap(drawFocus2);
      await tester.pumpAndSettle();

      final slot2 = coord.settings.multiInstanceSlots.firstWhere((s) => s.id == 2);
      expect(slot2.scanRegion, isNotNull);
      expect(slot2.focusRegion, isNotNull);
      expect(slot2.hasScan, isTrue);
      expect(slot2.hasFocus, isTrue);

      // Toggle Scan #2 off -> Instanz #2 works as Fokus-only!
      final scanSwitch2 = find.byKey(const Key('switch_multi_scan_2'));
      await tester.ensureVisible(scanSwitch2);
      await tester.tap(scanSwitch2);
      await tester.pumpAndSettle();
      final updatedSlot2 = coord.settings.multiInstanceSlots.firstWhere((s) => s.id == 2);
      expect(updatedSlot2.scanEnabled, isFalse);
      expect(updatedSlot2.hasScan, isFalse);
      expect(updatedSlot2.hasFocus, isTrue);

      // Bind Instanz #3 to open program "melonDS #2" via dropdown
      final winDrop3 = find.byKey(const Key('dropdown_multi_window_3'));
      await tester.ensureVisible(winDrop3);
      await tester.tap(winDrop3);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('melonDS #2').last);
      await tester.pumpAndSettle();

      final slot3 = coord.settings.multiInstanceSlots.firstWhere((s) => s.id == 3);
      expect(slot3.windowHwnd, 2002);
      expect(slot3.windowTitle, 'melonDS #2');
      expect(slot3.hasScan, isTrue);
    });

    testWidgets('Clean headers (MULTI-INSTANZEN, SCAN-PROFIL), interactive (i) info boxes, and uncluttered Custom Scan Region UI', (tester) async {
      tester.view.physicalSize = const Size(1400, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockDexProvider = MockDexProvider();
      when(() => mockDexProvider.userDexes).thenReturn(const []);
      when(() => mockDexProvider.allPokemon).thenReturn(const []);

      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await coord.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coord,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 101,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  width: 960,
                  height: 1040,
                ),
              ],
              desktopSnippingLauncher: () async => ScreenRegionCaptureResult(
                region: ScreenRegion(
                  x: 1574,
                  y: 249,
                  width: 271,
                  height: 315,
                  isAbsoluteScreen: true,
                  label: 'Desktop-Snipping',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Cleaned headings without parenthetical clutter
      expect(find.text('MULTI-INSTANZEN'), findsOneWidget);
      expect(find.text('MULTI-INSTANZEN (SHINY HUNTING)'), findsNothing);
      expect(find.text('SCAN-PROFIL'), findsOneWidget);
      expect(find.text('SCAN-PROFIL (BILD-OPTIMIERUNG)'), findsNothing);

      // 2. Interactive (i) info buttons toggle clear explanations for Zone A, Zone B, and Scan-Profil
      expect(find.byKey(const Key('info_box_zone_a')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('btn_info_zone_a')));
      await tester.tap(find.byKey(const Key('btn_info_zone_a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('info_box_zone_a')), findsOneWidget);

      expect(find.byKey(const Key('info_box_zone_b')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('btn_info_zone_b')));
      await tester.tap(find.byKey(const Key('btn_info_zone_b')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('info_box_zone_b')), findsOneWidget);

      expect(find.byKey(const Key('info_box_scan_profile')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('btn_info_scan_profile')));
      await tester.tap(find.byKey(const Key('btn_info_scan_profile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('info_box_scan_profile')), findsOneWidget);

      // 3. Switching to custom scan region hides dimmed window dropdown & window preset grid cleanly
      await tester.ensureVisible(find.byKey(const Key('btn_start_snipping')));
      await tester.tap(find.byKey(const Key('btn_start_snipping')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_region_source_banner')), findsOneWidget);
      expect(find.text('Eigener Desktop-Bereich'), findsOneWidget);
      expect(find.byKey(const Key('emulator_dropdown')), findsNothing);
      expect(find.byKey(const Key('btn_scan_mode_full')), findsNothing);
      expect(find.byKey(const Key('btn_scan_mode_dialogue')), findsNothing);

      final modeText = tester.widget<Text>(find.byKey(const Key('label_active_scan_mode'))).data!;
      expect(modeText, '271×315 px');
      expect(find.text('Scan-Bereich neu zeichnen'), findsOneWidget);

      // Exiting custom region restores dropdown and preset buttons cleanly
      await tester.ensureVisible(find.byKey(const Key('btn_exit_custom_region')));
      await tester.tap(find.byKey(const Key('btn_exit_custom_region')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom_region_source_banner')), findsNothing);
      expect(find.byKey(const Key('emulator_dropdown')), findsOneWidget);
      expect(find.byKey(const Key('btn_scan_mode_full')), findsOneWidget);
    });

    testWidgets('Zone B supports adding/removing extra focus boxes (B2) and renders encounterCount badge in Live Focus', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      int snipCount = 0;
      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(() async => await activeSource.dispose());

      final fakeBridge = FakeWindowsDesktopBridge();

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              nativeBridge: fakeBridge,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 77,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  bounds: Rect.fromLTWH(0, 0, 960, 1040),
                  width: 960,
                  height: 1040,
                ),
              ],
              desktopSnippingLauncher: () async {
                snipCount++;
                return ScreenRegionCaptureResult(
                  region: ScreenRegion(
                    x: snipCount == 1 ? 100 : 400,
                    y: 60,
                    width: 220,
                    height: 80,
                    isAbsoluteScreen: true,
                    label: 'Box $snipCount',
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Draw primary Zone B
      await tester.ensureVisible(find.byKey(const Key('btn_live_focus_snipping')));
      await tester.tap(find.byKey(const Key('btn_live_focus_snipping')));
      await tester.pumpAndSettle();

      // Add extra focus box B2
      await tester.ensureVisible(find.byKey(const Key('btn_add_extra_focus_box')));
      await tester.tap(find.byKey(const Key('btn_add_extra_focus_box')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('extra_focus_chip_B2')), findsOneWidget);
      expect(coordinator.settings.extraFocusRegions, hasLength(1));
      expect(activeSource.extraFocusRegions, hasLength(1));
      expect(
        fakeBridge.overlayBorderCalls.last
            .where((b) => b.id.startsWith('zone_b'))
            .length,
        2,
      );

      // Clear any previous focus emitted by B1+B2 MockOcrDriver before testing 3x Pikachu + 1x Glumanda
      coordinator.clearBattleState(null, true);
      await tester.pumpAndSettle();

      // Emit a multi-encounter with 3x Pikachu + 1x Glumanda in Live Focus (Issue #76: separate cards per instance)
      await coordinator.processFrameText(
        'Pikachu Lv.7\nPikachu Lv.7\nPikachu Lv.7\nGlumanda Lv.17',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('MEHRFACHBEGEGNUNG (4)'), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_25')), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_25_dup_1')), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_25_dup_2')), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_4')), findsOneWidget);
      expect(find.text('×3'), findsNothing);

      // Remove B2 via chip delete icon
      await tester.ensureVisible(find.byKey(const Key('extra_focus_chip_B2')));
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('extra_focus_chip_B2')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('extra_focus_chip_B2')), findsNothing);
      expect(coordinator.settings.extraFocusRegions, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dragging FloatingOverlayHud isolates position updates via ValueListenableBuilder without full screen rebuild', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_open_floating_hud')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('hud_position_listener')), findsOneWidget);
      final initialTopLeft = tester.getTopLeft(find.byType(FloatingOverlayHud));

      await tester.drag(find.byType(FloatingOverlayHud), const Offset(80, 60));
      await tester.pump();

      final movedTopLeft = tester.getTopLeft(find.byType(FloatingOverlayHud));
      expect(movedTopLeft.dx, greaterThan(initialTopLeft.dx));
      expect(movedTopLeft.dy, greaterThan(initialTopLeft.dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Syncs default game language from SettingsProvider and allows inline game language switch', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final settingsProv = MockSettingsProvider()..pokemonLanguage = 'de';
      final multiLangCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 862, name: 'Barrikadax', language: 'de'),
          PokemonMatcherEntry(id: 862, name: 'Obstagoon', language: 'en'),
          PokemonMatcherEntry(id: 862, name: 'Ixon', language: 'fr'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(multiLangCoord.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProv),
          ],
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: multiLangCoord,
              detectedWindows: WindowDetector().getFallbackWindows(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default 'auto' syncs from SettingsProvider.effectivePokemonLanguage ('de')
      expect(multiLangCoord.effectiveOcrLanguage, 'de');
      expect(multiLangCoord.matcher.activeLanguage, 'de');
      expect(find.byKey(const Key('badge_ocr_language')), findsOneWidget);

      final inlineDropdown = find.byKey(const Key('dropdown_inline_ocr_language'));
      expect(inlineDropdown, findsOneWidget);

      await tester.ensureVisible(inlineDropdown);
      await tester.tap(inlineDropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('English (EN)').last);
      await tester.pumpAndSettle();

      expect(multiLangCoord.settings.ocrLanguage, 'en');
      expect(multiLangCoord.matcher.activeLanguage, 'en');
      expect(find.textContaining('OCR: en-US'), findsOneWidget);
    });

    testWidgets('Zone B renders rich Zone-A-style live preview card and enlarged modal updates live', (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver()..textToReturn = '',
      );
      addTearDown(activeSource.dispose);

      final fakeBridge = FakeWindowsDesktopBridge();
      final focusCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 541, name: 'Folikon', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(focusCoord.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: focusCoord,
              windowSource: activeSource,
              nativeBridge: fakeBridge,
              detectedWindows: const [
                DesktopWindowInfo(
                  id: 77,
                  hwnd: 777,
                  title: 'melonDS 1.1',
                  processName: 'melonDS.exe',
                  emulatorType: EmulatorType.melonds,
                  bounds: Rect.fromLTWH(0, 0, 960, 1040),
                  width: 960,
                  height: 1040,
                ),
              ],
              desktopSnippingLauncher: () async => ScreenRegionCaptureResult(
                region: ScreenRegion(
                  x: 1120,
                  y: 90,
                  width: 340,
                  height: 95,
                  isAbsoluteScreen: true,
                  label: 'Gegner-HUD',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Draw Zone B region
      await tester.ensureVisible(find.byKey(const Key('btn_live_focus_snipping')));
      await tester.tap(find.byKey(const Key('btn_live_focus_snipping')));
      await tester.pumpAndSettle();

      // Header displays dimensions like Zone A
      expect(find.byKey(const Key('label_active_focus_mode')), findsOneWidget);
      final modeLabel = tester.widget<Text>(find.byKey(const Key('label_active_focus_mode'))).data;
      expect(modeLabel, '340×95 px');

      // Rich Zone B live preview card exists with status, coordinates, OCR preview, and clickable thumbnail
      expect(find.byKey(const Key('desktop_focus_preview_card')), findsOneWidget);
      expect(find.textContaining('LIVE-FOKUS AKTIV'), findsOneWidget);
      expect(find.textContaining('(1120, 90) · 340×95 px'), findsOneWidget);

      // Push first live Zone B status frame & OCR line
      activeSource.liveFocusStatusNotifier.value = LiveOcrScanStatus(
        scanCount: 5,
        lastScanAt: DateTime.now(),
        recognizedLines: const ['Folikon Lv.22'],
        latestFrame: CapturedFrame(
          width: 4,
          height: 4,
          bytes: List<int>.filled(4 * 4 * 4, 128),
          pixelFormat: 'bgra8888',
        ),
      );
      await tester.pump();
      expect(find.textContaining('LIVE-FOKUS AKTIV · #5'), findsOneWidget);
      expect(find.textContaining('OCR: Folikon Lv.22'), findsOneWidget);

      // Tap preview thumbnail to open enlarged live view
      final enlargeBtn = find.byKey(const Key('btn_enlarge_zone_b_preview'));
      expect(enlargeBtn, findsOneWidget);
      await tester.ensureVisible(enlargeBtn);
      await tester.tap(enlargeBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('enlarged_preview_dialog')), findsOneWidget);
      expect(find.byKey(const Key('enlarged_preview_ocr_text')), findsOneWidget);
      expect(find.textContaining('Folikon Lv.22'), findsWidgets);

      // Update Zone B live status while modal is open -> enlarged dialog must update live!
      activeSource.liveFocusStatusNotifier.value = LiveOcrScanStatus(
        scanCount: 6,
        lastScanAt: DateTime.now(),
        recognizedLines: const ['Lithomith Lv.24'],
        latestFrame: CapturedFrame(
          width: 4,
          height: 4,
          bytes: List<int>.filled(4 * 4 * 4, 210),
          pixelFormat: 'bgra8888',
        ),
      );
      await tester.pump();

      expect(
        tester.widget<Text>(find.byKey(const Key('enlarged_preview_ocr_text'))).data,
        contains('Lithomith Lv.24'),
      );
      expect(find.textContaining('#6'), findsWidgets);
    });

    testWidgets('Self-scan overlap triggers warning dialog once and updates maskSelfWindow + suppressSelfScanWarning', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver()..textToReturn = '',
      );
      addTearDown(activeSource.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: [DesktopWindowInfo.primaryScreen()],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      activeSource.selfWindowOverlapNotifier.value = true;
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dialog_self_scan_overlap')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chk_suppress_self_scan_warning')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('btn_mask_self_window_confirm')));
      await tester.pumpAndSettle();

      expect(coordinator.settings.maskSelfWindow, isTrue);
      expect(coordinator.settings.suppressSelfScanWarning, isTrue);
      expect(activeSource.maskSelfWindow, isTrue);
    });

    testWidgets('TrackerSettingsDialog exposes switch_mask_self_window toggle', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_tracker_settings')));
      await tester.pumpAndSettle();

      final sw = find.byKey(const Key('switch_mask_self_window'));
      expect(sw, findsOneWidget);
      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await tester.pumpAndSettle();

      expect(coordinator.settings.maskSelfWindow, isTrue);
    });

    testWidgets('LiveFrameThumbnail clears stale decoded image when liveFrame becomes null without synchronous dispose crash', (tester) async {
      final frame1 = CapturedFrame(
        width: 16,
        height: 16,
        bytes: Uint8List.fromList(List<int>.filled(16 * 16 * 4, 200)),
        pixelFormat: 'bgra8888',
      );
      final frame2 = CapturedFrame(
        width: 16,
        height: 16,
        bytes: Uint8List.fromList(List<int>.filled(16 * 16 * 4, 90)),
        pixelFormat: 'bgra8888',
      );

      final notifier = ValueNotifier<CapturedFrame?>(frame1);
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 120,
              height: 90,
              child: ValueListenableBuilder<CapturedFrame?>(
                valueListenable: notifier,
                builder: (_, f, _) => LiveFrameThumbnail(
                  liveFrame: f,
                  fallbackPngBytes: null,
                  fallbackIcon: Icons.videocam_off,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Rapidly swap frame1 -> frame2 -> null
      notifier.value = frame2;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      notifier.value = null;
      await tester.pumpAndSettle();

      expect(find.byType(RawImage), findsNothing);
      expect(find.byIcon(Icons.videocam_off), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Changing tracker settings with English SettingsProvider keeps OCR language en-US (does not revert to de-DE)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settingsProvider = MockSettingsProvider()
        ..currentLanguage = 'en'
        ..pokemonLanguage = 'en';
      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver()..textToReturn = '',
      );
      addTearDown(activeSource.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(activeSource.ocrLanguageTag, equals('en-US'));

      // Toggle a setting (mask_self_window) -> OCR language MUST stay en-US!
      await tester.tap(find.byKey(const Key('btn_tracker_settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('switch_mask_self_window')));
      await tester.tap(find.byKey(const Key('switch_mask_self_window')));
      await tester.pumpAndSettle();

      expect(activeSource.ocrLanguageTag, equals('en-US'));
      expect(coordinator.effectiveOcrLanguage, equals('en'));
    });

    testWidgets('DesktopTrackerScreen syncs external DesktopTrackerService.isPausedNotifier changes and handles constrained dialog viewports', (tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 460));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      // External pause from dock/service updates screen badge
      DesktopTrackerService.instance.togglePause();
      await tester.pump();
      expect(DesktopTrackerService.instance.isPaused, isTrue);

      // Enlarged preview & alert settings dialogs do not overflow on 640x460
      unawaited(
        DesktopTrackerDialogs.showEnlargedPreview(
          tester.element(find.byType(DesktopTrackerScreen)),
          liveFrame: CapturedFrame(
            width: 32,
            height: 24,
            bytes: Uint8List(32 * 24 * 4),
            pixelFormat: 'bgra8888',
          ),
          fallbackPng: null,
          title: 'Preview',
          statusListenable: ValueNotifier(const LiveOcrScanStatus()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(
        tester.element(find.byKey(const Key('enlarged_preview_dialog'))),
      ).pop();
      await tester.pumpAndSettle();

      DesktopTrackerDialogs.showAlertSettings(
        tester.element(find.byType(DesktopTrackerScreen)),
        alertService: TrackerAlertService(),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('LiveFrameThumbnail still renders decoded BGRA image when newer frame arrives mid-decode', (tester) async {
      final frame1 = CapturedFrame(
        width: 16,
        height: 16,
        bytes: Uint8List.fromList(List<int>.filled(16 * 16 * 4, 200)),
        pixelFormat: 'bgra8888',
      );
      final frame2 = CapturedFrame(
        width: 16,
        height: 16,
        bytes: Uint8List.fromList(List<int>.filled(16 * 16 * 4, 150)),
        pixelFormat: 'bgra8888',
      );
      final notifier = ValueNotifier<CapturedFrame?>(frame1);
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 120,
              height: 90,
              child: ValueListenableBuilder<CapturedFrame?>(
                valueListenable: notifier,
                builder: (_, f, _) => LiveFrameThumbnail(
                  liveFrame: f,
                  fallbackPngBytes: null,
                  fallbackIcon: Icons.videocam_off,
                ),
              ),
            ),
          ),
        ),
      );

      // Immediately swap to frame2 on first pump before frame1's decode completes
      await tester.pump();
      notifier.value = frame2;
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();

      expect(find.byType(RawImage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DesktopTrackerScreen syncs pause to ShinyAutoCounterService, clears isPaused on zone start, and rebinds source on Window <-> Webcam switch', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final huntProvider = ShinyHuntProvider(
        databaseService: _FakeTrackerHuntDb(),
        enableTimer: false,
      );
      await huntProvider.initialized;
      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'ui-rebind-hunt',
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

      final activeSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver()..textToReturn = '',
      );
      addTearDown(() async {
        await ShinyAutoCounterService.instance.stopSession();
        await activeSource.dispose();
        huntProvider.dispose();
      });

      final wins = [
        const DesktopWindowInfo(id: 1, hwnd: 10, title: 'mGBA', width: 800, height: 600),
        DesktopWindowInfo.webcam(index: 0, name: 'Test Webcam'),
      ];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
          ],
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: activeSource,
              detectedWindows: wins,
              disableHardwareCamera: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bind ShinyAutoCounterService.instance (used by DesktopTrackerScreen)
      ShinyAutoCounterService.instance.startSession(
        huntProvider: huntProvider,
        coordinator: coordinator,
        source: activeSource,
        defaultHuntId: 'ui-rebind-hunt',
        slotIds: const [1],
      );

      // Pausing via screen button must sync ShinyAutoCounterService.setGlobalPause(true)
      final pauseBtn = find.byIcon(Icons.pause);
      expect(pauseBtn, findsOneWidget);
      await tester.ensureVisible(pauseBtn);
      await tester.tap(pauseBtn);
      await tester.pump();
      expect(ShinyAutoCounterService.instance.isPaused, isTrue);

      final resumeBtn = find.byIcon(Icons.play_arrow);
      expect(resumeBtn, findsOneWidget);
      await tester.tap(resumeBtn);
      await tester.pump();
      expect(ShinyAutoCounterService.instance.isPaused, isFalse);

      // Switching dropdown from mGBA -> Test Webcam must rebind ShinyAutoCounterService.source
      final dropdown = find.byType(DropdownButton<DesktopWindowInfo>);
      expect(dropdown, findsOneWidget);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Test Webcam').last);
      await tester.pumpAndSettle();
      expect(
        identical(ShinyAutoCounterService.instance.source, activeSource),
        isFalse,
      );
    });

    testWidgets('DesktopTargetFocusCard grays out inactive multi-encounter card cleanly at narrow 320x480 viewport', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final sleima = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Sleima',
        pokemonId: 88,
        isInactive: true,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime.now(),
      );
      final zubat = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Zubat',
        pokemonId: 41,
        isInactive: false,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime.now(),
      );

      final sampleDex = UserDex(
        id: 'dex_focus_gray',
        title: 'Test Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: false,
        includeGifts: false,
        isShinyDex: false,
        caughtIds: const ['41'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: zubat,
                activeFocusEvents: [sleima, zubat],
                activeEvolutionStatus: null,
                activeDex: sampleDex,
                isDark: true,
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final card88 = find.byKey(const Key('focus_enemy_card_88'));
      expect(card88, findsOneWidget);
      final opacity88 = tester.widget<Opacity>(
        find.ancestor(of: card88, matching: find.byType(Opacity)).first,
      );
      expect(opacity88.opacity, closeTo(0.45, 0.01));
      expect(
        find.descendant(of: card88, matching: find.byType(ColorFiltered)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Clearing activeFocusStream empties Aktueller Live-Fokus to waiting state while preserving Live-Ereignisse feed', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final localSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(localSource.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: localSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Trigger an encounter
      await coordinator.processFrameText(
        'Ein wildes Pikachu erscheint!',
        encounterOnly: false,
      );
      await tester.pumpAndSettle();

      expect(find.text('Pikachu'), findsWidgets);
      expect(find.text('Warte auf Spiel...'), findsNothing);

      // End battle -> activeFocusStream emits []
      await coordinator.processFrameText('Du bist erfolgreich geflohen!');
      await tester.pumpAndSettle();

      // Live-Fokus shows waiting state again, while Live-Ereignisse feed still contains Pikachu
      expect(find.text('Warte auf Spiel...'), findsOneWidget);
      expect(find.text('Pikachu'), findsOneWidget);
    });

    testWidgets('Catching last active Pokemon in multi-battle clears Aktueller Live-Fokus and softReset does not resurrect old focus', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final localSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver(),
      );
      addTearDown(localSource.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: localSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1) Multi-encounter: Glumanda + Pikachu
      await coordinator.processFrameText(
        'Glumanda Lv.5\nPikachu Lv.5',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('Warte auf Spiel...'), findsNothing);

      // 2) Glumanda faints, only Pikachu active
      await coordinator.processFrameText('Wildes Glumanda wurde besiegt!');
      await tester.pumpAndSettle();
      expect(find.text('Warte auf Spiel...'), findsNothing);

      // 3) Catch last active enemy (Pikachu) -> Live-Fokus clears, Live-Ereignisse keeps Pikachu
      await coordinator.processFrameText('Pikachu wurde gefangen!');
      await tester.pumpAndSettle();
      expect(find.text('Warte auf Spiel...'), findsOneWidget);
      expect(find.text('Pikachu'), findsWidgets);

      // 4) Soft reset while focus is cleared must NOT resurrect Live-Fokus with the reset event
      await coordinator.processFrameText('Soft-Reset erkannt');
      await tester.pumpAndSettle();
      expect(find.text('Warte auf Spiel...'), findsOneWidget);
    });

    testWidgets('Reopening DesktopTrackerScreen with reusedExistingSession restores cleared focus as waiting state and preserves active multi-battle cards', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final localSource = DesktopWindowSource(
        captureDriver: MockCaptureDriver(),
        ocrDriver: MockOcrDriver()..textToReturn = '',
      );
      addTearDown(localSource.dispose);

      final service = DesktopTrackerService.instance;
      service.startTracking(
        coordinator: coordinator,
        windowSource: localSource,
        initiallyPaused: true,
      );

      // 1) Battle occurred in background and already ended -> recentEvents has Pikachu, focus is cleared
      await coordinator.processFrameText('Ein wildes Pikachu erscheint!');
      await tester.pump(const Duration(milliseconds: 20));
      await coordinator.processFrameText('Du bist erfolgreich geflohen!');
      await tester.pump(const Duration(milliseconds: 20));
      expect(service.recentEvents, isNotEmpty);
      expect(service.activeFocusEventsNotifier.value, isEmpty);
      expect(service.latestEventNotifier.value, isNull);

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: localSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
              keepTrackingInBackground: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Must show waiting state in Live-Fokus, not resurrect stale recentEvents.first
      expect(find.text('Warte auf Spiel...'), findsOneWidget);
      expect(find.text('Pikachu'), findsOneWidget); // Only in Live-Ereignisse feed

      // 2) Unmount, start an active multi-battle in background, and reopen screen
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      await coordinator.processFrameText(
        'Glumanda Lv.5\nPikachu Lv.5',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await tester.pump(const Duration(milliseconds: 20));
      expect(service.activeFocusEventsNotifier.value, hasLength(2));

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              windowSource: localSource,
              detectedWindows: WindowDetector().getFallbackWindows(),
              keepTrackingInBackground: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Warte auf Spiel...'), findsNothing);
      expect(find.byKey(const Key('focus_enemy_card_4')), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_25')), findsOneWidget);
    });

    testWidgets('Issue #67: toggles caught pokemon to Austragen without SnackBar on DesktopTrackerScreen, EventFeed, and Multi-Encounter', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_kanto'));
      await tester.pumpAndSettle();

      await coordinator.processText('Schillerndes Glumanda wurde gefangen!');
      await tester.pump();
      await tester.pumpAndSettle();

      // Auto-marked or manually marked? Ensure it is caught with shiny/alpha
      kantoDex.caughtIds
        ..clear()
        ..add('4');
      kantoDex.shinyIds
        ..clear()
        ..add('4');
      kantoDex.alphaIds
        ..clear()
        ..add('4');
      await tester.pumpWidget(createWidgetUnderTest(initialDexId: 'dex_kanto'));
      await tester.pumpAndSettle();

      // Trigger a fresh encounter so it is in focus + feed
      await coordinator.processText('Ein wildes Glumanda erscheint!');
      await tester.pump();
      await tester.pumpAndSettle();

      // Focus button should be "Austragen"
      final unmarkFocusBtn = find.byKey(const Key('btn_unmark_caught_in_dex'));
      expect(unmarkFocusBtn, findsOneWidget);
      expect(find.textContaining('austragen'), findsWidgets);

      // Feed button should also be clickable "- Austragen"
      final unmarkFeedBtn = find.byKey(const Key('btn_unmark_event_0'));
      expect(unmarkFeedBtn, findsOneWidget);

      // Tap unmark on Focus Card: clears caught/shiny/alpha, NO SnackBar, event remains in feed
      await tester.ensureVisible(unmarkFocusBtn);
      await tester.tap(unmarkFocusBtn);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(kantoDex.caughtIds, isNot(contains('4')));
      expect(kantoDex.shinyIds, isNot(contains('4')));
      expect(kantoDex.alphaIds, isNot(contains('4')));
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const Key('btn_unmark_caught_in_dex')), findsNothing);
      expect(find.byKey(const Key('btn_mark_caught_in_dex')), findsOneWidget);
      expect(find.byKey(const Key('btn_unmark_event_0')), findsNothing);
      expect(find.text('+ Eintragen'), findsWidgets);

      // Standalone multi-encounter DesktopTargetFocusCard & DesktopEventFeedCard test
      final unmarkedIds = <int>[];
      final evCaught = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      final evMissing = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 4,
        matchedName: 'Glumanda',
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );
      final testDex = UserDex(
        id: 'dex_multi_unmark',
        title: 'Multi Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DesktopTargetFocusCard(
                  latestEvent: evCaught,
                  activeFocusEvents: [evCaught, evMissing],
                  activeEvolutionStatus: null,
                  activeDex: testDex,
                  isDark: true,
                  onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                  onUnmarkEventCaught: (ev) async {
                    if (ev.pokemonId != null) unmarkedIds.add(ev.pokemonId!);
                  },
                  onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                ),
                Expanded(
                  child: DesktopEventFeedCard(
                    tutorialKey: GlobalKey(),
                    events: [evCaught],
                    activeDex: testDex,
                    isDark: true,
                    onClearEvents: () {},
                    onEditEvent: (_) {},
                    onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                    onUnmarkEventCaught: (ev) async {
                      if (ev.pokemonId != null) unmarkedIds.add(ev.pokemonId!);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_unmark_focus_caught_25')));
      await tester.pump();
      expect(unmarkedIds, [25]);
      expect(find.byKey(const Key('btn_mark_focus_caught_4')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_unmark_event_0')));
      await tester.pump();
      expect(unmarkedIds, [25, 25]);
    });

    testWidgets('Shiny/Alpha upgrade shows Mark until upgraded and labels follow DE <-> EN locale switch', (tester) async {
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final upgradeDex = UserDex(
        id: 'dex_shiny_upgrade',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25'],
        shinyIds: [],
      );
      final shinyPika = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Shiny Pikachu',
        isShiny: true,
        timestamp: DateTime(2026),
      );
      final normalChar = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 4,
        matchedName: 'Glumanda',
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );

      // 1) German locale: normal caught + shiny encounter -> shows Mark button
      LocaleSettings.setLocaleSync(AppLocale.de);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DesktopTargetFocusCard(
                  latestEvent: shinyPika,
                  activeFocusEvents: [shinyPika],
                  activeEvolutionStatus: null,
                  activeDex: upgradeDex,
                  isDark: true,
                  onMarkCaught: (id, {required isShiny, required isAlpha}) async {
                    if (isShiny) upgradeDex.shinyIds.add(id.toString());
                  },
                  onUnmarkEventCaught: (_) async {},
                  onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                ),
                Expanded(
                  child: DesktopEventFeedCard(
                    tutorialKey: GlobalKey(),
                    events: [shinyPika, normalChar],
                    activeDex: upgradeDex,
                    isDark: true,
                    onClearEvents: () {},
                    onEditEvent: (_) {},
                    onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_mark_caught_in_dex')), findsOneWidget);
      expect(find.byKey(const Key('btn_unmark_caught_in_dex')), findsNothing);
      expect(find.text('In "Kanto Dex" eintragen'), findsOneWidget);

      // 2) English locale: no hardcoded German strings remain in Focus Card / Event Feed
      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DesktopTargetFocusCard(
                  latestEvent: shinyPika,
                  activeFocusEvents: [shinyPika],
                  activeEvolutionStatus: null,
                  activeDex: upgradeDex,
                  isDark: true,
                  onMarkCaught: (id, {required isShiny, required isAlpha}) async {
                    if (isShiny) upgradeDex.shinyIds.add(id.toString());
                  },
                  onUnmarkEventCaught: (_) async {},
                  onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                ),
                Expanded(
                  child: DesktopEventFeedCard(
                    tutorialKey: GlobalKey(),
                    events: [shinyPika, normalChar],
                    activeDex: upgradeDex,
                    isDark: true,
                    onClearEvents: () {},
                    onEditEvent: (_) {},
                    onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In "Kanto Dex" eintragen'), findsNothing);
      expect(find.text('+ Eintragen'), findsNothing);
      expect(find.text('✓ Im Dex'), findsNothing);

      // 3) Once shiny is recorded, Focus Card flips to Unmark button
      upgradeDex.shinyIds.add('25');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DesktopTargetFocusCard(
                  latestEvent: shinyPika,
                  activeFocusEvents: [shinyPika],
                  activeEvolutionStatus: null,
                  activeDex: upgradeDex,
                  isDark: true,
                  onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                  onUnmarkEventCaught: (_) async {},
                  onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_unmark_caught_in_dex')), findsOneWidget);
      expect(find.byKey(const Key('btn_mark_caught_in_dex')), findsNothing);
    });

    testWidgets('TrackerSettingsDialog updates dexFilterMode without reverting sibling toggles and DesktopTargetDexCard badge adapts to narrow 320x480 viewport and DE/EN locale switch', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() async {
        LocaleSettings.setLocaleSync(AppLocale.de);
        await tester.binding.setSurfaceSize(null);
      });

      LocaleSettings.setLocaleSync(AppLocale.de);
      var latestSettings = ScannerSettings.defaults();
      final unovaDex = UserDex(
        id: 'unova_1',
        title: 'Einall Dex',
        region: 'unova',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final mockDexProvider = MockDexProvider();
      when(() => mockDexProvider.userDexes).thenReturn([unovaDex]);
      when(() => mockDexProvider.allPokemon).thenReturn(const []);

      // 1) TrackerSettingsDialog preserves autoMarkCaught toggle when changing dexFilterMode
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: TrackerSettingsDialog(
                currentPreset: ScanRegionPreset.fullWindow,
                settings: latestSettings,
                onPresetChanged: (_) {},
                onSettingsChanged: (next) => latestSettings = next,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final autoMarkSwitch = find.byKey(const Key('switch_auto_mark_caught'));
      await tester.ensureVisible(autoMarkSwitch);
      await tester.tap(autoMarkSwitch);
      await tester.pumpAndSettle();
      expect(latestSettings.autoMarkCaught, isFalse);

      final dropdown = find.byKey(const Key('dropdown_desktop_dex_filter_mode'));
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bis Ziel-Generation').last);
      await tester.pumpAndSettle();

      expect(latestSettings.dexFilterMode, ScannerDexFilterMode.upToTargetGeneration);
      expect(latestSettings.autoMarkCaught, isFalse);
      expect(tester.takeException(), isNull);

      // 2) DesktopTargetDexCard badge renders cleanly on 320x480 and switches DE <-> EN
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  child: DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.targetDexOnly,
                    allowedPokemonCount: 156,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('badge_desktop_dex_filter')), findsOneWidget);
      expect(find.text('Filter: Ziel-Dex (156)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  child: DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.targetDexOnly,
                    allowedPokemonCount: 156,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Filter: Dex (156)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 3) Off & Gen modes render expected badges
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.upToTargetGeneration,
                    allowedPokemonCount: 649,
                  ),
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.off,
                    allowedPokemonCount: null,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Filter: ≤ Gen 5'), findsOneWidget);
      expect(find.text('Filter: Off'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DesktopTargetDexCard badge uses high-contrast Light and Dark Mode colors', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      final unovaDex = UserDex(
        id: 'unova_contrast',
        title: 'Unova Dex',
        region: 'unova',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final mockDexProvider = MockDexProvider();
      when(() => mockDexProvider.userDexes).thenReturn([unovaDex]);
      when(() => mockDexProvider.allPokemon).thenReturn(const []);

      Color badgeTextColor(String text) {
        final widget = tester.widget<Text>(find.text(text));
        return widget.style!.color!;
      }

      // Light Mode colors
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: Column(
                children: [
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: false,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.targetDexOnly,
                    allowedPokemonCount: 156,
                  ),
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: false,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.upToTargetGeneration,
                    allowedPokemonCount: 649,
                  ),
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: false,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.off,
                    allowedPokemonCount: null,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(badgeTextColor('Filter: Dex (156)'), Colors.teal.shade700);
      expect(badgeTextColor('Filter: ≤ Gen 5'), Colors.amber.shade800);
      expect(badgeTextColor('Filter: Off'), Colors.black54);

      // Dark Mode colors
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: Column(
                children: [
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.targetDexOnly,
                    allowedPokemonCount: 156,
                  ),
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.upToTargetGeneration,
                    allowedPokemonCount: 649,
                  ),
                  DesktopTargetDexCard(
                    activeDex: unovaDex,
                    dexProvider: mockDexProvider,
                    isDark: true,
                    onChangeDex: () {},
                    dexFilterMode: ScannerDexFilterMode.off,
                    allowedPokemonCount: null,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(badgeTextColor('Filter: Dex (156)'), Colors.tealAccent.shade400);
      expect(badgeTextColor('Filter: ≤ Gen 5'), Colors.amber);
      expect(badgeTextColor('Filter: Off'), Colors.white54);
    });

    testWidgets('CustomPatternStudioDialog sandbox matches out-of-dex Pokemon despite active allowedPokemonIds', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final filteredMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        PokemonMatcherEntry(id: 903, name: 'Snieboss', language: 'de'),
      ])
        ..setAllowedPokemonIds({25});

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: CustomPatternStudioDialog(
                initialPatterns: const [
                  CustomOcrPattern(
                    id: 'pat_test',
                    template: 'Gefangen: {pokemon}',
                    eventType: ScannerEventType.caught,
                  ),
                ],
                matcher: filteredMatcher,
                initialProfile: OcrPreprocessProfile.pixelArtDs,
                onPatternsChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sandboxInput = find.byKey(const Key('sandbox_text_input'));
      await tester.ensureVisible(sandboxInput);
      await tester.enterText(sandboxInput, 'Gefangen: Snieboss');
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('sandbox_result_card')),
          matching: find.textContaining('Snieboss'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('sandbox_result_card')),
          matching: find.textContaining('#903'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('DesktopTrackerDialogs.showEventCorrection keeps Top-10 filtered but allows fuzzy out-of-dex manual search', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      LocaleSettings.setLocaleSync(AppLocale.de);

      final filteredMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 215, name: 'Sniebel', language: 'de'),
        PokemonMatcherEntry(id: 903, name: 'Snieboss', language: 'de'),
      ])
        ..setAllowedPokemonIds({215});

      final dexProvider = MockDexProvider();
      when(() => dexProvider.allPokemon).thenReturn([
        Pokemon(
          id: 215,
          nameDe: 'Sniebel',
          nameEn: 'Sneasel',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 60,
          evolutionChainId: 109,
          eggGroups: const [],
          weight: 28.0,
          speed: 115,
          forms: const [],
        ),
        Pokemon(
          id: 903,
          nameDe: 'Snieboss',
          nameEn: 'Sneasler',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 45,
          evolutionChainId: 109,
          eggGroups: const [],
          weight: 43.0,
          speed: 120,
          forms: const [],
        ),
      ]);

      final sampleEvent = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 215,
        rawText: 'Snieboss',
        matchedName: 'Sniebel',
        confidence: 0.78,
        timestamp: DateTime(2026, 1, 1),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: dexProvider,
          child: TranslationProvider(
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    key: const Key('open_correction'),
                    onPressed: () {
                      DesktopTrackerDialogs.showEventCorrection(
                        context,
                        event: sampleEvent,
                        matcher: filteredMatcher,
                        onCorrect: ({
                          required int newPokemonId,
                          required String newPokemonName,
                          ScannerEventType? newType,
                          required bool isShiny,
                          required bool isAlpha,
                        }) async {},
                        onDelete: () async {},
                        onIgnoreTeam: (_, _) {},
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_correction')));
      await tester.pumpAndSettle();

      // Top-10 OCR hits remain filtered: #215 visible, #903 hidden when search is empty
      expect(find.byKey(const Key('edit_pick_pokemon_215')), findsOneWidget);
      expect(find.byKey(const Key('edit_pick_pokemon_903')), findsNothing);

      // Manual search with a typo ('Sniebosz') uses fuzzy unfiltered matching -> finds #903 Snieboss
      await tester.enterText(
        find.byKey(const Key('correction_search_field')),
        'Sniebosz',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('edit_pick_pokemon_903')), findsOneWidget);
    });

    testWidgets('re-syncs desktop dex filter when DexProvider notifies asynchronously and detaches on dispose', (tester) async {
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));
      LocaleSettings.setLocaleSync(AppLocale.de);
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final reactiveDexProvider = _ReactiveMockDexProvider();
      var currentPokemon = <Pokemon>[];
      when(() => reactiveDexProvider.userDexes).thenReturn([kantoDex]);
      when(() => reactiveDexProvider.allPokemon)
          .thenAnswer((_) => currentPokemon);
      when(() => reactiveDexProvider.getPokemonListForDex(any()))
          .thenAnswer((_) => currentPokemon);
      when(() => reactiveDexProvider.saveUserDexAndSync(any()))
          .thenAnswer((_) async {});

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: reactiveDexProvider,
          child: TranslationProvider(
            child: MaterialApp(
              home: DesktopTrackerScreen(
                coordinator: coordinator,
                initialDexId: kantoDex.id,
                detectedWindows: WindowDetector().getFallbackWindows(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially empty Pokémon list -> unfiltered fallback (null)
      expect(coordinator.activeAllowedPokemonIds, isNull);
      expect(find.byKey(const Key('badge_desktop_dex_filter')), findsNothing);

      // Populate DexProvider asynchronously and fire notifyListeners()
      currentPokemon = [
        Pokemon(
          id: 4,
          nameDe: 'Glumanda',
          nameEn: 'Charmander',
          hasGenderDifferences: false,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: 2,
          eggGroups: const [],
          weight: 8.5,
          speed: 65,
          forms: const [],
        ),
        Pokemon(
          id: 25,
          nameDe: 'Pikachu',
          nameEn: 'Pikachu',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 190,
          evolutionChainId: 10,
          eggGroups: const [],
          weight: 6.0,
          speed: 90,
          forms: const [],
        ),
      ];
      reactiveDexProvider.notifyListeners();
      await tester.pumpAndSettle();

      expect(coordinator.activeAllowedPokemonIds, {4, 25});
      expect(find.byKey(const Key('badge_desktop_dex_filter')), findsOneWidget);
      expect(find.text('Filter: Ziel-Dex (2)'), findsOneWidget);

      // Unmount must cleanly detach listener
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(() => reactiveDexProvider.notifyListeners(), returnsNormally);
    });

    testWidgets('TrackerSettingsDialog dex filter labels react to DE <-> EN locale switch', (tester) async {
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));
      LocaleSettings.setLocaleSync(AppLocale.de);

      Widget buildDialog() => TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: TrackerSettingsDialog(
                  currentPreset: ScanRegionPreset.fullWindow,
                  settings: ScannerSettings.defaults(),
                  onPresetChanged: (_) {},
                  onSettingsChanged: (_) {},
                ),
              ),
            ),
          );

      await tester.pumpWidget(buildDialog());
      await tester.pumpAndSettle();
      expect(find.text('Pokédex-Erkennungsfilter'), findsOneWidget);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpWidget(buildDialog());
      await tester.pumpAndSettle();
      expect(find.text('Pokédex Recognition Filter'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Issue #76: DesktopTargetFocusCard renders duplicate Roselia cards with unique keys and inactive opacity', (tester) async {
      final dex = UserDex(
        id: 'dex_focus_dup',
        title: 'Hoenn Dex',
        region: 'hoenn',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: [],
      );
      final r1 = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Roselia',
        pokemonId: 315,
        rawText: 'Roselia\nRoselia',
        timestamp: DateTime(2026),
      );
      final r2 = r1.copyWith(isInactive: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopTargetFocusCard(
              latestEvent: r1,
              activeFocusEvents: [r1, r2],
              activeEvolutionStatus: null,
              activeDex: dex,
              isDark: true,
              onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('MEHRFACHBEGEGNUNG (2)'), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_315')), findsOneWidget);
      expect(find.byKey(const Key('focus_enemy_card_315_dup_1')), findsOneWidget);
      expect(find.byKey(const Key('btn_mark_focus_caught_315')), findsOneWidget);
      expect(find.byKey(const Key('btn_mark_focus_caught_315_dup_1')), findsOneWidget);
      final dupOpacity = tester.widget<Opacity>(
        find.ancestor(
          of: find.byKey(const Key('focus_enemy_card_315_dup_1')),
          matching: find.byType(Opacity),
        ).first,
      );
      expect(dupOpacity.opacity, 0.45);
    });

    testWidgets('Issue #77: Quabbel partial badge (1/2), Smart-Fill catch (592_f), unmark both, and external DexProvider live HUD refresh', (tester) async {
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));
      LocaleSettings.setLocaleSync(AppLocale.de);
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final frillish = Pokemon(
        id: 592,
        nameDe: 'Quabbel',
        nameEn: 'Frillish',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 301,
        eggGroups: const [],
        weight: 33.0,
        speed: 40,
        forms: [
          PokemonForm(
            name: 'normal',
            imageId: 592,
            types: const ['Water', 'Ghost'],
            formType: 'normal',
            minGen: 5,
            exclusiveRegions: const [],
          ),
        ],
      );
      final genderDex = UserDex(
        id: 'dex_issue77',
        title: 'Nationaldex',
        region: 'national_overall',
        isShinyDex: false,
        includeGenders: true,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: <String>['592_m'],
      );
      final reactiveDex = _ReactiveMockDexProvider();
      when(() => reactiveDex.userDexes).thenReturn([genderDex]);
      when(() => reactiveDex.allPokemon).thenReturn([frillish]);
      when(() => reactiveDex.getPokemonListForDex(any())).thenReturn([frillish]);
      when(() => reactiveDex.saveUserDexAndSync(any())).thenAnswer((_) async {});

      final fakeBridge = FakeWindowsDesktopBridge();
      final issueCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 592, name: 'Quabbel', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await issueCoord.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: reactiveDex,
          child: TranslationProvider(
            child: MaterialApp(
              home: DesktopTrackerScreen(
                coordinator: issueCoord,
                nativeBridge: fakeBridge,
                initialDexId: 'dex_issue77',
                detectedWindows: WindowDetector().getFallbackWindows(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open floating HUD so native HUD updates are recorded
      await tester.tap(find.byKey(const Key('btn_open_floating_hud')));
      await tester.pumpAndSettle();

      // Emit ungendered Quabbel encounter -> 1/2 partial badge & add button shown
      await issueCoord.processFrameText(
        'Quabbel',
        encounterOnly: true,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('focus_partial_forms_badge')), findsOneWidget);
      expect(find.text('1/2 Formen im Dex'), findsOneWidget);
      expect(find.byKey(const Key('btn_mark_caught_in_dex')), findsOneWidget);

      // Tap add -> Smart-Fill marks 592_f, now 2/2 caught -> unmark button shown, partial badge gone
      await tester.ensureVisible(find.byKey(const Key('btn_mark_caught_in_dex')));
      await tester.tap(find.byKey(const Key('btn_mark_caught_in_dex')));
      await tester.pumpAndSettle();

      expect(genderDex.caughtIds, containsAll(['592_m', '592_f']));
      expect(find.byKey(const Key('focus_partial_forms_badge')), findsNothing);
      expect(find.text('✓ Im Ziel-Dex gefangen'), findsOneWidget);
      expect(find.byKey(const Key('btn_unmark_caught_in_dex')), findsOneWidget);

      // Dismiss the confirmation SnackBar so it does not cover the unmark button
      ScaffoldMessenger.of(
        tester.element(find.byKey(const Key('btn_unmark_caught_in_dex'))),
      ).clearSnackBars();
      await tester.pumpAndSettle();

      // Tap unmark -> removes both 592_m and 592_f
      await tester.ensureVisible(find.byKey(const Key('btn_unmark_caught_in_dex')));
      await tester.tap(find.byKey(const Key('btn_unmark_caught_in_dex')));
      await tester.pumpAndSettle();

      expect(genderDex.caughtIds, isEmpty);
      expect(find.byKey(const Key('btn_mark_caught_in_dex')), findsOneWidget);

      // External DexProvider update -> native HUD receives updated isCaught: true
      genderDex.caughtIds.addAll(['592_m', '592_f']);
      final hudUpdatesBefore = fakeBridge.updateHudCalls.length;
      reactiveDex.notifyListeners();
      await tester.pumpAndSettle();

      expect(fakeBridge.updateHudCalls.length, greaterThan(hudUpdatesBefore));
      expect(fakeBridge.updateHudCalls.last.isCaught, isTrue);
    });

    testWidgets('Issue #77: DesktopTargetFocusCard narrow viewport (320x480) & DE<->EN locale switch for partial badge', (tester) async {
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));
      LocaleSettings.setLocaleSync(AppLocale.de);
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final frillish = Pokemon(
        id: 592,
        nameDe: 'Quabbel',
        nameEn: 'Frillish',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 301,
        eggGroups: const [],
        weight: 33.0,
        speed: 40,
        forms: [
          PokemonForm(
            name: 'normal',
            imageId: 592,
            types: const ['Water', 'Ghost'],
            formType: 'normal',
            minGen: 5,
            exclusiveRegions: const [],
          ),
        ],
      );
      final dex = UserDex(
        id: 'dex_narrow_77',
        title: 'Nationaldex',
        region: 'national_overall',
        isShinyDex: false,
        includeGenders: true,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['592_m'],
      );
      final ev = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 592,
        matchedName: 'Quabbel',
        rawText: 'Quabbel',
        timestamp: DateTime(2026),
      );

      Widget buildCard() => TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DesktopTargetFocusCard(
                    latestEvent: ev,
                    activeFocusEvents: [ev],
                    activeEvolutionStatus: const EvolutionCheckStatus(
                      pokemonId: 592,
                      totalFutureCount: 1,
                      missingIds: [593],
                      missingNames: ['Apoquallyp'],
                    ),
                    activeDex: dex,
                    isDark: true,
                    pokemonLookup: (id) => id == 592 ? frillish : null,
                    onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                    onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                  ),
                ),
              ),
            ),
          );

      await tester.pumpWidget(buildCard());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('focus_partial_forms_badge')), findsOneWidget);
      expect(find.text('1/2 Formen im Dex'), findsOneWidget);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpWidget(buildCard());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('1/2 forms in Dex'), findsOneWidget);
    });
  });
}

class _FakeTrackerHuntDb extends Fake implements DatabaseService {
  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async =>
      const [];

  @override
  Future<void> saveShinyHunt(ShinyHunt hunt) async {}
}
