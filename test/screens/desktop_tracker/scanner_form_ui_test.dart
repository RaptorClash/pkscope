import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/desktop_tracker/desktop_tracker_screen.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_event_feed_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_scan_region_section.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_target_focus_card.dart';
import 'package:pkscope/screens/mobile_scanner/mobile_camera_tracker_screen.dart';
import 'package:pkscope/screens/mobile_scanner/widgets/mobile_scanner_bottom_panel.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_tracker_service.dart';
import 'package:pkscope/services/scanner_core/engine/form_detection_strategy.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/media/visual_form_color_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _FakeSettingsProvider extends ChangeNotifier implements SettingsProvider {
  @override
  String currentLanguage = 'de';

  @override
  String pokemonLanguage = 'de';

  @override
  String get effectivePokemonLanguage =>
      pokemonLanguage == 'auto' ? currentLanguage : pokemonLanguage;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCameraOcrDriver implements LanguageAwareOcrDriver {
  String? _tag;

  @override
  String? get languageTag => _tag;

  @override
  void setLanguageTag(String? tag) => _tag = tag;

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async =>
      const ['Ein wildes Felino erscheint!'];
}

Pokemon _poke(
  int id,
  String nameDe,
  String nameEn, {
  bool hasGender = false,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: hasGender,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10,
    speed: 60,
    forms: forms,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final charmander = _poke(4, 'Glumanda', 'Charmander', forms: [
    PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 1,
      imageId: 4,
      types: const ['fire'],
      exclusiveRegions: const [],
    ),
  ]);

  final deerling = _poke(585, 'Sesokitz', 'Deerling', forms: [
    PokemonForm(
      name: 'spring',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
    PokemonForm(
      name: 'summer',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
    PokemonForm(
      name: 'autumn',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
    PokemonForm(
      name: 'winter',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
  ]);

  final formDex = UserDex(
    id: 'form_dex',
    title: 'Living Form Dex',
    region: 'national_overall',
    includeGenders: true,
    includeRegional: true,
    includeMega: true,
    includeGMax: true,
    includeOther: true,
    isShinyDex: false,
    caughtIds: ['585_spring'],
  );

  final lookupMap = {4: charmander, 585: deerling};

  tearDown(() {
    LocaleSettings.setLocale(AppLocale.de);
  });

  group('Scanner Form UI & Adversarial Layout Tests', () {
    testWidgets('hides form switcher for single-form Pokemon and shows 1-click switcher for multi-form Pokemon', (tester) async {
      LocaleSettings.setLocale(AppLocale.de);

      // 1. Single-form Pokemon (Glumanda): NO form switcher chip
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: ScannerEvent(
                  type: ScannerEventType.encounter,
                  pokemonId: 4,
                  rawText: 'Ein wildes Glumanda erscheint!',
                  matchedName: 'Glumanda',
                  timestamp: DateTime(2026),
                ),
                activeFocusEvents: const [],
                activeEvolutionStatus: null,
                activeDex: formDex,
                isDark: true,
                pokemonLookup: (id) => lookupMap[id],
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                onSelectForm: (_, _, _) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_focus_form_switcher')), findsNothing);

      // 2. Multi-form Pokemon (Sesokitz): shows form switcher chip + updates on 1-click pick
      String? pickedForm;
      int? pickedImgId;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: ScannerEvent(
                  type: ScannerEventType.encounter,
                  pokemonId: 585,
                  rawText: 'Ein wildes Sesokitz erscheint!',
                  matchedName: 'Sesokitz',
                  formName: 'spring',
                  formImageId: 585,
                  timestamp: DateTime(2026),
                ),
                activeFocusEvents: const [],
                activeEvolutionStatus: null,
                activeDex: formDex,
                isDark: true,
                pokemonLookup: (id) => lookupMap[id],
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                onSelectForm: (_, newForm, newImgId) async {
                  pickedForm = newForm;
                  pickedImgId = newImgId;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_focus_form_switcher')), findsOneWidget);
      expect(find.text('✓ Im Ziel-Dex gefangen'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_focus_form_switcher')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('menu_form_option_autumn')));
      await tester.pumpAndSettle();

      expect(pickedForm, 'autumn');
      expect(pickedImgId, 585);
    });

    testWidgets('shows missing badge when another form is caught in Living Form Dex', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: ScannerEvent(
                  type: ScannerEventType.encounter,
                  pokemonId: 585,
                  rawText: 'Ein wildes Sesokitz erscheint!',
                  matchedName: 'Sesokitz',
                  formName: 'autumn',
                  formImageId: 585,
                  timestamp: DateTime(2026),
                ),
                activeFocusEvents: const [],
                activeEvolutionStatus: null,
                activeDex: formDex,
                isDark: true,
                pokemonLookup: (id) => lookupMap[id],
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('★ Fehlt im Ziel-Dex!'), findsOneWidget);
    });

    testWidgets('adversarial: 320x480 narrow, 480x320 landscape, and DE <-> EN locale switch render with 0 overflows', (tester) async {
      final originalOnError = FlutterError.onError;
      final errors = <FlutterErrorDetails>[];
      FlutterError.onError = errors.add;
      try {
        for (final size in const [Size(320, 480), Size(480, 320)]) {
          await tester.binding.setSurfaceSize(size);
          for (final locale in const [AppLocale.de, AppLocale.en]) {
            LocaleSettings.setLocale(locale);
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: DesktopEventFeedCard(
                          tutorialKey: GlobalKey(),
                          events: [
                            ScannerEvent(
                              type: ScannerEventType.caught,
                              pokemonId: 585,
                              rawText: 'Sesokitz wurde gefangen!',
                              matchedName: 'Sesokitz',
                              formName: 'autumn',
                              formImageId: 585,
                              timestamp: DateTime(2026),
                            ),
                          ],
                          activeDex: formDex,
                          isDark: true,
                          pokemonLookup: (id) => lookupMap[id],
                          onClearEvents: () {},
                          onEditEvent: (_) {},
                          onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: MobileCompactFocusPill(
                          event: ScannerEvent(
                            type: ScannerEventType.encounter,
                            pokemonId: 585,
                            rawText: 'Sesokitz',
                            matchedName: 'Sesokitz',
                            formName: 'autumn',
                            formImageId: 585,
                            timestamp: DateTime(2026),
                          ),
                          pokemon: deerling,
                          isCaught: false,
                          evolutionStatus: null,
                          onMarkCaught: () {},
                          onSelectForm: (_, _, _) async {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump();
          }
        }
      } finally {
        FlutterError.onError = originalOnError;
        await tester.binding.setSurfaceSize(null);
      }

      expect(errors, isEmpty);
      expect(find.byKey(const Key('btn_mobile_pill_form_switcher')), findsOneWidget);
    });

    testWidgets('DesktopTrackerScreen webcam mode syncs visualFormDetection and resolves Stage 4 from latestUprightFrame', (tester) async {
      SharedPreferences.setMockInitialValues({});
      LocaleSettings.setLocaleSync(AppLocale.de);

      final wooper = _poke(
        194,
        'Felino',
        'Wooper',
        hasGender: true,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 2,
            imageId: 194,
            types: const ['water', 'ground'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'paldea',
            formType: 'regional',
            minGen: 9,
            imageId: 10253,
            types: const ['poison', 'ground'],
            exclusiveRegions: const [],
          ),
        ],
      );
      final mockDexProvider = _MockDexProvider();
      final settingsProvider = _FakeSettingsProvider();
      final natDex = UserDex(
        id: 'nat_dex',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      when(() => mockDexProvider.userDexes).thenReturn([natDex]);
      when(() => mockDexProvider.allPokemon).thenReturn([wooper]);

      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([
          const PokemonMatcherEntry(id: 194, name: 'Felino', language: 'de'),
        ]),
        settings: const ScannerSettings(enableVisualFormDetection: true),
      );
      final emittedEvents = <ScannerEvent>[];
      final sub = coordinator.events.listen(emittedEvents.add);
      addTearDown(() async {
        await sub.cancel();
        await DesktopTrackerService.instance.stopTracking();
        await coordinator.dispose();
      });

      final camWindow = DesktopWindowInfo.webcam(
        index: -1,
        name: 'Foto-Scan',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              detectedWindows: [camWindow],
              initialDexId: natDex.id,
              disableHardwareCamera: true,
              cameraOcrDriverOverride: _FakeCameraOcrDriver(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final activeSource = DesktopTrackerService.instance.activeSource;
      expect(activeSource, isA<MobileCameraSource>());
      final cameraSource = activeSource! as MobileCameraSource;
      expect(cameraSource.needsVisualColorFrame, isTrue);

      // Attach deterministic color profiles while preserving DesktopTrackerScreen's
      // wired latestFrameProvider, onDemandFrameProvider, pokemonLookup, and activeDexProvider.
      final normalHist = List<double>.filled(16, 0.0)..[6] = 1.0;
      final paldeaHist = List<double>.filled(16, 0.0)..[14] = 1.0;
      coordinator.configureFormContext(
        formResolver: ScannerFormResolver(
          visualMatcher: VisualFormColorMatcher.fromProfiles({
            194: {
              'normal': normalHist,
              'paldea': paldeaHist,
            },
          }),
        ),
      );

      // Build a BGRA8888 frame with sprite color rgb(140, 139, 138) (achromatic V ~ 0.55 -> bin 14).
      const w = 160;
      const h = 120;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final idx = (y * w + x) * 4;
          final inOpp = x >= 88 && x <= 136 && y >= 18 && y <= 66;
          bytes[idx] = inOpp ? 138 : 245;
          bytes[idx + 1] = inOpp ? 139 : 245;
          bytes[idx + 2] = inOpp ? 140 : 245;
          bytes[idx + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      await cameraSource.processPhotoFrame(frame);
      await tester.pump(const Duration(milliseconds: 50));

      expect(emittedEvents, isNotEmpty);
      expect(emittedEvents.first.pokemonId, 194);
      expect(emittedEvents.first.formName, 'paldea');
      expect(emittedEvents.first.formDetectionSource, FormDetectionSource.visualColor);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DesktopTrackerScreen restores persisted enableVisualFormDetection=false and custom spriteZoneScreenRegion', (tester) async {
      final persistedSettings = ScannerSettings(
        enableVisualFormDetection: false,
        spriteZoneScreenRegion: ScreenRegion(
          x: 10,
          y: 20,
          width: 120,
          height: 140,
          isAbsoluteScreen: false,
          label: 'Sprite',
        ),
      );
      SharedPreferences.setMockInitialValues({
        'pokevault_scanner_settings_v1': jsonEncode(persistedSettings.toMap()),
      });

      final mockDexProvider = _MockDexProvider();
      final settingsProvider = _FakeSettingsProvider();
      final natDex = UserDex(
        id: 'nat_dex',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      when(() => mockDexProvider.userDexes).thenReturn([natDex]);
      when(() => mockDexProvider.allPokemon).thenReturn(const []);

      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const []),
      );
      addTearDown(() async {
        await DesktopTrackerService.instance.stopTracking();
        await coordinator.dispose();
      });

      final camWindow = DesktopWindowInfo.webcam(index: -1, name: 'Foto-Scan');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            home: DesktopTrackerScreen(
              coordinator: coordinator,
              detectedWindows: [camWindow],
              initialDexId: natDex.id,
              disableHardwareCamera: true,
              cameraOcrDriverOverride: _FakeCameraOcrDriver(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(coordinator.settings.enableVisualFormDetection, isFalse);
      expect(coordinator.settings.spriteZoneScreenRegion, isNotNull);
      expect(coordinator.settings.spriteZoneScreenRegion!.width, 120);
      expect(coordinator.settings.spriteZoneScreenRegion!.height, 140);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MobileCameraTrackerScreen keeps Stage 1 & Stage 3 form detection active after minimizing to PiP', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final vulpix = _poke(37, 'Vulpix', 'Vulpix', forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 37,
          types: const ['fire'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'alola',
          formType: 'regional',
          minGen: 7,
          imageId: 10103,
          types: const ['ice'],
          exclusiveRegions: const [],
        ),
      ]);
      final alolaDex = UserDex(
        id: 'alola_dex',
        title: 'Alola',
        region: 'alola',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final mockDexProvider = _MockDexProvider();
      final settingsProvider = _FakeSettingsProvider();
      when(() => mockDexProvider.userDexes).thenReturn([alolaDex]);
      when(() => mockDexProvider.allPokemon).thenReturn([vulpix]);

      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 37, name: 'Vulpix', language: 'de'),
        ]),
      );
      final cameraSource = MobileCameraSource(ocrDriver: _FakeCameraOcrDriver());
      addTearDown(() async {
        await MobileCameraTrackerService.instance.stopSession();
        await cameraSource.dispose();
        await coordinator.dispose();
      });

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            navigatorKey: navKey,
            home: const Scaffold(body: Text('Home')),
          ),
        ),
      );
      navKey.currentState!.push(
        MaterialPageRoute(
          builder: (_) => MobileCameraTrackerScreen(
            coordinator: coordinator,
            cameraSource: cameraSource,
            initialDexId: alolaDex.id,
            disableHardwareCamera: true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('btn_minimize_to_pip')));
      await tester.pumpAndSettle();

      // Screen is now unmounted in PiP mode
      expect(find.byType(MobileCameraTrackerScreen), findsNothing);

      final stage1 = await coordinator.processText('Ein wildes Alola-Vulpix erscheint!');
      expect(stage1, isNotNull);
      expect(stage1!.formName, 'alola');
      expect(stage1.formDetectionSource, FormDetectionSource.ocrText);

      coordinator.clearBattleState();

      final stage3 = await coordinator.processText('Ein wildes Vulpix erscheint!');
      expect(stage3, isNotNull);
      expect(stage3!.formName, 'alola');
      expect(stage3.formDetectionSource, FormDetectionSource.dexContext);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DesktopScanRegionSection auto sprite-zone chip invokes atomic onSelectAutoSpriteZone once', (tester) async {
      int atomicCalls = 0;
      int clearCalls = 0;
      int toggleCalls = 0;

      final dummyWindowSource = DesktopWindowSource(
        captureDriver: _FakeNoopCaptureDriver(),
        ocrDriver: _FakeCameraOcrDriver(),
      );
      addTearDown(dummyWindowSource.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopScanRegionSection(
                bordersToggleKey: GlobalKey(),
                zoneASectionKey: GlobalKey(),
                zoneBSectionKey: GlobalKey(),
                multiSectionKey: GlobalKey(),
                showOverlayControls: true,
                isDark: false,
                settings: ScannerSettings(
                  enableVisualFormDetection: false,
                  spriteZoneScreenRegion: ScreenRegion(
                    x: 10,
                    y: 20,
                    width: 100,
                    height: 100,
                    isAbsoluteScreen: false,
                  ),
                ),
                customScreenRegion: null,
                snippetPreviewBytes: null,
                scanRegion: ScanRegionPreset.bottomDialogue,
                selectedWindow: null,
                isScanningActive: false,
                showZoneAInfo: false,
                windowSource: dummyWindowSource,
                liveFocusZoneBar: const SizedBox.shrink(),
                multiInstanceCard: const SizedBox.shrink(),
                refreshRateAndPatternsBar: const SizedBox.shrink(),
                onToggleScreenBorders: (_) {},
                onToggleZoneAInfo: () {},
                onSelectPresetMode: (_) {},
                onStartSnipping: () {},
                onShowEnlargedPreview: ({
                  liveFrame,
                  fallbackPng,
                  title = '',
                  statusListenable,
                  frameListenable,
                  boxFramesListenable,
                  boxPreviewsListenable,
                  boxKey,
                }) {},
                onToggleVisualFormDetection: (_) => toggleCalls++,
                onClearSpriteZone: () => clearCalls++,
                onSelectAutoSpriteZone: () => atomicCalls++,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('chip_sprite_zone_auto')));
      await tester.pump();

      expect(atomicCalls, 1);
      expect(clearCalls, 0);
      expect(toggleCalls, 0);
    });
  });
}

class _FakeNoopCaptureDriver implements DesktopCaptureDriver {
  @override
  Future<CapturedFrame?> captureWindow({
    required DesktopWindowInfo window,
    Rect? cropRegion,
    ScreenRegion? screenRegion,
  }) async =>
      null;
}
