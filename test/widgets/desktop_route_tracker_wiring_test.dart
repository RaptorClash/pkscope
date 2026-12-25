import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/desktop_tracker/desktop_tracker_screen.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/desktop_tracker/windows_desktop_bridge.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/scanner_core/scanner_template_service.dart';
import 'package:pkscope/utils/tracker_platform_helper.dart';
import 'package:pkscope_core/pkscope_core.dart' show ScannerTemplateDao;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _FakeCaptureDriver implements DesktopCaptureDriver {
  @override
  Future<CapturedFrame?> captureWindow({
    required DesktopWindowInfo window,
    Rect? cropRegion,
    ScreenRegion? screenRegion,
  }) async =>
      const CapturedFrame(width: 80, height: 60, bytes: [1, 2, 3, 4]);
}

class _FakeOcrDriver implements DesktopOcrDriver {
  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async => const [];
}

class _InMemoryTemplateDao implements ScannerTemplateDao {
  final List<Map<String, dynamic>> rows;
  _InMemoryTemplateDao(this.rows);

  @override
  Future<List<Map<String, dynamic>>> getTemplates({
    String? kind,
    bool includeDeleted = false,
  }) async {
    return rows.where((r) {
      if (!includeDeleted && (r['deleted_at'] as int? ?? 0) != 0) return false;
      if (kind != null && r['kind'] != kind) return false;
      return true;
    }).toList();
  }

  @override
  Future<void> upsertTemplate(Map<String, dynamic> row) async {
    rows.removeWhere((r) => r['id'] == row['id']);
    rows.add(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> softDeleteTemplate(String id, {int? timestampMs}) async {
    for (final r in rows) {
      if (r['id'] == id) r['deleted_at'] = timestampMs ?? 1;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _MockDexProvider mockDexProvider;
  late UserDex kantoDex;

  setUp(() {
    LocaleSettings.setLocale(AppLocale.de);
    TrackerPlatformHelper.debugOverlaySupportedOverride = () => true;
    kantoDex = UserDex.fallback('kanto_1').copyWith(
      title: 'Kanto',
      region: 'kanto',
      caughtIds: const [],
    );
    mockDexProvider = _MockDexProvider();
    when(() => mockDexProvider.userDexes).thenReturn([kantoDex]);
    when(() => mockDexProvider.allPokemon).thenReturn(const <Pokemon>[]);
  });

  tearDown(() async {
    TrackerPlatformHelper.resetDebugOverrides();
    await DesktopTrackerService.instance.stopTracking();
  });

  Widget wrapScreen({
    required ScannerCoordinator coordinator,
    required DesktopWindowSource windowSource,
    ScannerTemplateService? templateService,
    Future<ScreenRegionCaptureResult?> Function()? desktopSnippingLauncher,
  }) {
    return TranslationProvider(
      child: ChangeNotifierProvider<DexProvider>.value(
        value: mockDexProvider,
        child: MaterialApp(
          home: DesktopTrackerScreen(
            coordinator: coordinator,
            initialDexId: 'kanto_1',
            windowSource: windowSource,
            templateService: templateService,
            desktopSnippingLauncher: desktopSnippingLauncher,
            detectedWindows: WindowDetector().getFallbackWindows(),
          ),
        ),
      ),
    );
  }

  testWidgets('restores persisted Zone C route settings when other settings are default', (tester) async {
    SharedPreferences.setMockInitialValues({
      'pokevault_scanner_settings_v1': jsonEncode(
        ScannerSettings.defaults()
            .copyWith(
              routeTrackerEnabled: true,
              routeZonePreset: RouteZonePreset.customRegion,
              routeCustomRegion: ScreenRegion(
                x: 12,
                y: 24,
                width: 300,
                height: 48,
                isAbsoluteScreen: true,
              ),
              routeSelectedGamesByDex: const {
                'kanto_1': ['red', 'blue'],
              },
            )
            .toMap(),
      ),
    });

    final coordinator = ScannerCoordinator(
      engine: OcrDetectionEngine(),
      matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
      settings: ScannerSettings.defaults(),
    );
    final source = DesktopWindowSource(
      captureDriver: _FakeCaptureDriver(),
      ocrDriver: _FakeOcrDriver(),
    );
    addTearDown(() async {
      await DesktopTrackerService.instance.stopTracking();
      await coordinator.dispose();
      await source.dispose();
    });

    await tester.pumpWidget(wrapScreen(coordinator: coordinator, windowSource: source));
    await tester.pumpAndSettle();

    expect(coordinator.settings.routeZonePreset, RouteZonePreset.customRegion);
    expect(coordinator.settings.routeCustomRegion?.width, 300);
    expect(coordinator.settings.routeSelectedGamesByDex['kanto_1'], ['red', 'blue']);
    expect(source.routeZonePreset, RouteZonePreset.customRegion);
    expect(source.routeScreenRegion?.width, 300);
  });

  testWidgets('initState syncs initial Zone C settings to DesktopWindowSource', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final initialRegion = ScreenRegion(
      x: 5,
      y: 10,
      width: 240,
      height: 40,
      isAbsoluteScreen: true,
    );
    final coordinator = ScannerCoordinator(
      engine: OcrDetectionEngine(),
      matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
      settings: ScannerSettings.defaults().copyWith(
        routeZonePreset: RouteZonePreset.customRegion,
        routeCustomRegion: initialRegion,
      ),
    );
    final source = DesktopWindowSource(
      captureDriver: _FakeCaptureDriver(),
      ocrDriver: _FakeOcrDriver(),
    );
    addTearDown(() async {
      await DesktopTrackerService.instance.stopTracking();
      await coordinator.dispose();
      await source.dispose();
    });

    await tester.pumpWidget(wrapScreen(coordinator: coordinator, windowSource: source));
    await tester.pumpAndSettle();

    expect(source.routeZonePreset, RouteZonePreset.customRegion);
    expect(source.routeScreenRegion?.width, 240);
  });

  testWidgets('customRegion chip launches snipping and applies Zone C region', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final coordinator = ScannerCoordinator(
      engine: OcrDetectionEngine(),
      matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
      settings: ScannerSettings.defaults(),
    );
    final source = DesktopWindowSource(
      captureDriver: _FakeCaptureDriver(),
      ocrDriver: _FakeOcrDriver(),
    );
    addTearDown(() async {
      await DesktopTrackerService.instance.stopTracking();
      await coordinator.dispose();
      await source.dispose();
    });
    bool launched = false;
    final snippedRegion = ScreenRegion(
      x: 20,
      y: 30,
      width: 260,
      height: 44,
      isAbsoluteScreen: true,
    );

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      wrapScreen(
        coordinator: coordinator,
        windowSource: source,
        desktopSnippingLauncher: () async {
          launched = true;
          return ScreenRegionCaptureResult(region: snippedRegion, previewBytes: null);
        },
      ),
    );
    await tester.pumpAndSettle();

    final customChip = find.byKey(const Key('chip_route_zone_customRegion'));
    expect(customChip, findsOneWidget);
    await tester.ensureVisible(customChip);
    await tester.tap(customChip);
    await tester.pumpAndSettle();

    expect(launched, isTrue);
    expect(coordinator.settings.routeZonePreset, RouteZonePreset.customRegion);
    expect(coordinator.settings.routeCustomRegion?.width, 260);
    expect(source.routeZonePreset, RouteZonePreset.customRegion);
    expect(source.routeScreenRegion?.width, 260);
  });

  testWidgets('applying desktop template restores Zone C preset, region, and games', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final tpl = ScannerTemplate(
      id: 'tpl_route',
      name: 'Route Template',
      kind: ScannerTemplateKind.desktop,
      createdAt: 1,
      updatedAt: 2,
      settings: ScannerSettings.defaults(),
      routeZonePreset: RouteZonePreset.customRegion,
      routeZoneRegion: AnchoredScreenRegion(
        anchorMode: RegionAnchorMode.absoluteScreen,
        region: ScreenRegion(
          x: 15,
          y: 25,
          width: 310,
          height: 50,
          isAbsoluteScreen: true,
        ),
      ),
      routeSelectedGames: const ['yellow'],
    );
    final dao = _InMemoryTemplateDao([tpl.toDbRow()]);
    final templateService = ScannerTemplateService(dao: dao);

    final coordinator = ScannerCoordinator(
      engine: OcrDetectionEngine(),
      matcher: PokemonFuzzyMatcher.fromPokemonData(const []),
      settings: ScannerSettings.defaults(),
    );
    final source = DesktopWindowSource(
      captureDriver: _FakeCaptureDriver(),
      ocrDriver: _FakeOcrDriver(),
    );
    addTearDown(() async {
      await DesktopTrackerService.instance.stopTracking();
      await coordinator.dispose();
      await source.dispose();
    });

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      wrapScreen(
        coordinator: coordinator,
        windowSource: source,
        templateService: templateService,
      ),
    );
    await tester.pumpAndSettle();

    final dropdown = find.byKey(const Key('dropdown_scanner_template'));
    expect(dropdown, findsOneWidget);
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();

    final tplItem = find.text('Route Template').last;
    await tester.tap(tplItem);
    await tester.pumpAndSettle();

    expect(coordinator.settings.routeZonePreset, RouteZonePreset.customRegion);
    expect(coordinator.settings.routeCustomRegion?.width, 310);
    expect(coordinator.settings.routeSelectedGamesByDex['kanto_1'], ['yellow']);
    expect(source.routeZonePreset, RouteZonePreset.customRegion);
    expect(source.routeScreenRegion?.width, 310);
  });
}
