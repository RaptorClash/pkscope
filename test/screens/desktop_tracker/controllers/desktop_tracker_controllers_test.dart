import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_dex_controller.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_zones_controller.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/desktop_tracker/windows_desktop_bridge.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_form_sprite_helper.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _FakeUserDex extends Fake implements UserDex {}

class _RecordingHudBridge implements DesktopPlatformBridge {
  @override
  ValueChanged<NativeHudAction>? onHudAction;

  final List<NativeHudState> updatedHudStates = [];

  @override
  Future<List<DesktopWindowInfo>> enumerateWindowsAndMonitors() async =>
      const [];

  @override
  Future<ScreenRegionCaptureResult?> startDesktopSnipping({
    bool hideAppWindow = false,
    String? hintLabel,
    String? confirmLabel,
    String? cancelLabel,
  }) async =>
      null;

  @override
  Future<CapturedFrame?> captureRegion(ScreenRegion region) async => null;

  @override
  Future<CapturedFrame?> captureWindow(
    DesktopWindowInfo window, {
    Rect? cropRegion,
  }) async =>
      null;

  @override
  Future<OcrRecognitionResult> recognizeText(
    CapturedFrame frame, {
    String? languageTag,
    String? preprocessProfile,
  }) async =>
      const OcrRecognitionResult(lines: []);

  @override
  Future<NativeCaptureAnalyzeResult?> captureAndAnalyze(
    NativeCaptureAnalyzeRequest request,
  ) async =>
      null;

  @override
  Future<void> clearNativeScanCache() async {}

  @override
  Future<bool> showFloatingHud(NativeHudState state) async {
    updatedHudStates.add(state);
    return true;
  }

  @override
  Future<bool> updateFloatingHud(NativeHudState state) async {
    updatedHudStates.add(state);
    return true;
  }

  @override
  Future<void> hideFloatingHud() async {}

  @override
  Future<void> setScanRegionBorder(
    ScreenRegion? region, {
    bool active = true,
  }) async {}

  @override
  Future<void> setOverlayBorders(List<OverlayBorderSpec> borders) async {}
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeUserDex());
  });

  group('DesktopTrackerZonesController (TDD)', () {
    const emulatorWin = DesktopWindowInfo(
      id: 10,
      hwnd: 10,
      title: 'mGBA - Smaragd',
      processName: 'mGBA.exe',
      bounds: Rect.fromLTWH(100, 200, 800, 600),
    );

    const desktopScreen = DesktopWindowInfo(
      id: 1,
      hwnd: 0,
      title: 'Desktop / Screen',
      processName: 'explorer.exe',
      isDesktopScreen: true,
      bounds: Rect.fromLTWH(0, 0, 1920, 1080),
    );

    test('resolveAbsoluteZoneARegion prefers customScreenRegion and handles bounds', () {
      final custom = ScreenRegion(
        x: 50,
        y: 60,
        width: 300,
        height: 120,
        isAbsoluteScreen: true,
        label: 'Custom',
      );
      expect(
        DesktopTrackerZonesController.resolveAbsoluteZoneARegion(
          selectedWindow: emulatorWin,
          customScreenRegion: custom,
          cropRegion: const Rect.fromLTWH(10, 20, 400, 150),
        ),
        equals(custom),
      );

      final presetRegion =
          DesktopTrackerZonesController.resolveAbsoluteZoneARegion(
        selectedWindow: emulatorWin,
        customScreenRegion: null,
        cropRegion: const Rect.fromLTWH(10, 20, 400, 150),
      );
      expect(presetRegion, isNotNull);
      expect(presetRegion!.isAbsoluteScreen, isTrue);
      expect(presetRegion.x, 110);
      expect(presetRegion.y, 220);

      expect(
        DesktopTrackerZonesController.resolveAbsoluteZoneARegion(
          selectedWindow: desktopScreen,
          customScreenRegion: null,
          cropRegion: const Rect.fromLTWH(10, 20, 400, 150),
        ),
        isNull,
      );
    });

    test('resolveAbsoluteZoneBRegion resolves disabled, customRegion, and preset', () {
      expect(
        DesktopTrackerZonesController.resolveAbsoluteZoneBRegion(
          selectedWindow: emulatorWin,
          liveFocusPreset: LiveFocusPreset.disabled,
          liveFocusScreenRegion: null,
        ),
        isNull,
      );

      final customFocus = ScreenRegion(
        x: 400,
        y: 250,
        width: 240,
        height: 80,
        isAbsoluteScreen: true,
      );
      expect(
        DesktopTrackerZonesController.resolveAbsoluteZoneBRegion(
          selectedWindow: emulatorWin,
          liveFocusPreset: LiveFocusPreset.customRegion,
          liveFocusScreenRegion: customFocus,
        ),
        equals(customFocus),
      );

      final mapped = DesktopTrackerZonesController.resolveAbsoluteZoneBRegion(
        selectedWindow: emulatorWin,
        liveFocusPreset: LiveFocusPreset.topRight,
        liveFocusScreenRegion: null,
      );
      expect(mapped, isNotNull);
      expect(mapped!.x, greaterThanOrEqualTo(100));
    });

    test('computeOverlayBorderSpecs respects showScreenBorders and multi-instance slots', () {
      expect(
        DesktopTrackerZonesController.computeOverlayBorderSpecs(
          showScreenBorders: false,
          selectedWindow: emulatorWin,
          customScreenRegion: null,
          cropRegion: const Rect.fromLTWH(0, 400, 800, 200),
          isScanningActive: true,
          liveFocusPreset: LiveFocusPreset.topRight,
          liveFocusScreenRegion: null,
          multiInstanceSlots: const [],
          windows: const [emulatorWin],
        ),
        isEmpty,
      );

      final slotRegion = ScreenRegion(
        x: 20,
        y: 20,
        width: 200,
        height: 80,
        isAbsoluteScreen: true,
      );
      final specs = DesktopTrackerZonesController.computeOverlayBorderSpecs(
        showScreenBorders: true,
        selectedWindow: emulatorWin,
        customScreenRegion: null,
        cropRegion: const Rect.fromLTWH(0, 400, 800, 200),
        isScanningActive: true,
        liveFocusPreset: LiveFocusPreset.topRight,
        liveFocusScreenRegion: null,
        multiInstanceSlots: [
          MultiInstanceSlot(
            id: 1,
            label: 'Smaragd',
            colorHex: 0xFFA855F7,
            scanRegion: slotRegion,
          ),
        ],
        windows: const [emulatorWin],
      );
      expect(specs.any((s) => s.id == 'zone_a'), isTrue);
      expect(specs.any((s) => s.id == 'zone_b'), isTrue);
      expect(specs.any((s) => s.id == 'multi_1_scan'), isTrue);
    });

    test('multi-instance CRUD adds up to 4 slots, applies region, updates, removes, and clears', () {
      var slots = <MultiInstanceSlot>[];
      for (var i = 0; i < 6; i++) {
        slots = DesktopTrackerZonesController.addMultiInstanceSlot(
          slots,
          maxSlots: 4,
        );
      }
      expect(slots.length, 4);

      final region = ScreenRegion(
        x: 15,
        y: 25,
        width: 120,
        height: 45,
        isAbsoluteScreen: true,
      );
      slots = DesktopTrackerZonesController.applyMultiSlotRegion(
        slots,
        slots.first.id,
        region,
        isFocus: true,
      );
      expect(slots.first.focusPreset, LiveFocusPreset.customRegion);
      expect(slots.first.focusRegion?.width, 120);

      slots = DesktopTrackerZonesController.removeMultiInstanceSlot(
        slots,
        slots.first.id,
      );
      expect(slots.length, 3);
    });

    test('normalizeSpriteZoneForWindow clamps overhanging edges and falls back if disjoint', () {
      const winBounds = Rect.fromLTWH(100, 200, 800, 600);

      // Overhanging right & bottom edges
      final overhangRightBottom = ScreenRegion(
        x: 780,
        y: 700,
        width: 200,
        height: 150,
        isAbsoluteScreen: true,
        label: 'Sprite',
      );
      final clampedRB = DesktopTrackerZonesController.normalizeSpriteZoneForWindow(
        overhangRightBottom,
        winBounds,
      );
      expect(clampedRB.isAbsoluteScreen, isFalse);
      expect(clampedRB.x, 680);
      expect(clampedRB.y, 500);
      expect(clampedRB.width, 120);
      expect(clampedRB.height, 100);
      expect(clampedRB.label, 'Sprite');

      // Overhanging left & top edges
      final overhangLeftTop = ScreenRegion(
        x: 60,
        y: 170,
        width: 140,
        height: 130,
        isAbsoluteScreen: true,
      );
      final clampedLT = DesktopTrackerZonesController.normalizeSpriteZoneForWindow(
        overhangLeftTop,
        winBounds,
      );
      expect(clampedLT.isAbsoluteScreen, isFalse);
      expect(clampedLT.x, 0);
      expect(clampedLT.y, 0);
      expect(clampedLT.width, 100);
      expect(clampedLT.height, 100);

      // Completely outside window bounds -> keep absolute screen with original size
      final outside = ScreenRegion(
        x: 1200,
        y: 100,
        width: 120,
        height: 90,
        isAbsoluteScreen: true,
      );
      final fallback = DesktopTrackerZonesController.normalizeSpriteZoneForWindow(
        outside,
        winBounds,
      );
      expect(fallback.isAbsoluteScreen, isTrue);
      expect(fallback.x, 1200);
      expect(fallback.y, 100);
      expect(fallback.width, 120);
      expect(fallback.height, 90);
    });
  });

  group('DesktopTrackerDexController (TDD)', () {
    late _MockDexProvider mockDexProvider;
    late UserDex dexA;
    late UserDex dexB;

    setUp(() {
      mockDexProvider = _MockDexProvider();
      dexA = UserDex(
        id: 'dex_a',
        title: 'Kanto',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['1'],
        shinyIds: [],
        alphaIds: [],
      );
      dexB = UserDex(
        id: 'dex_b',
        title: 'Shiny Johto',
        region: 'johto',
        isShinyDex: true,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: [],
      );

      when(() => mockDexProvider.userDexes).thenReturn([dexA, dexB]);
      when(() => mockDexProvider.allPokemon).thenReturn(<Pokemon>[]);
      when(() => mockDexProvider.saveUserDexAndSync(any()))
          .thenAnswer((_) async {});
    });

    test('resolveTargetDex returns matching dex or falls back to first', () {
      expect(
        DesktopTrackerDexController.resolveTargetDex(mockDexProvider, 'dex_b')
            ?.id,
        'dex_b',
      );
      expect(
        DesktopTrackerDexController.resolveTargetDex(mockDexProvider, 'missing')
            ?.id,
        'dex_a',
      );
    });

    test('persistCaughtStatus records caught, shiny, alpha cleanly and avoids redundant saves', () async {
      final changed = await DesktopTrackerDexController.persistCaughtStatus(
        mockDexProvider,
        dexA,
        25,
        isShiny: true,
        isAlpha: true,
      );
      expect(changed, isTrue);
      expect(dexA.caughtIds, contains('25'));
      expect(dexA.shinyIds, contains('25'));
      expect(dexA.alphaIds, contains('25'));
      verify(() => mockDexProvider.saveUserDexAndSync(dexA)).called(1);

      final changedAgain = await DesktopTrackerDexController.persistCaughtStatus(
        mockDexProvider,
        dexA,
        25,
        isShiny: true,
        isAlpha: true,
        skipSaveIfUnchanged: true,
      );
      expect(changedAgain, isFalse);
      verifyNever(() => mockDexProvider.saveUserDexAndSync(dexA));
    });

    test('correctEventAt rolls back old pokemon if no other caught event exists', () async {
      dexA.caughtIds.add('25');
      final events = <ScannerEvent>[
        ScannerEvent(
          type: ScannerEventType.caught,
          matchedName: 'Pikachu',
          pokemonId: 25,
          rawText: 'Pikachu gefangen!',
          timestamp: DateTime.now(),
          autoAddedCaught: true,
        ),
      ];

      final corrected = await DesktopTrackerDexController.correctEventAt(
        events: events,
        index: 0,
        newPokemonId: 4,
        newPokemonName: 'Glumanda',
        dexProvider: mockDexProvider,
        targetDex: dexA,
        autoMarkCaught: true,
      );

      expect(corrected.matchedName, 'Glumanda');
      expect(corrected.pokemonId, 4);
      expect(dexA.caughtIds, isNot(contains('25')));
      expect(dexA.caughtIds, contains('4'));
    });

    test('deleteEventAt preserves caught flag if another caught event exists for same pokemon', () async {
      dexA.caughtIds.add('25');
      final events = <ScannerEvent>[
        ScannerEvent(
          type: ScannerEventType.caught,
          matchedName: 'Pikachu',
          pokemonId: 25,
          rawText: 'Pikachu #1',
          timestamp: DateTime.now(),
          autoAddedCaught: true,
        ),
        ScannerEvent(
          type: ScannerEventType.caught,
          matchedName: 'Pikachu',
          pokemonId: 25,
          rawText: 'Pikachu #2',
          timestamp: DateTime.now(),
          autoAddedCaught: true,
        ),
      ];

      await DesktopTrackerDexController.deleteEventAt(
        events: events,
        index: 0,
        dexProvider: mockDexProvider,
        targetDex: dexA,
      );

      expect(events.length, 1);
      expect(dexA.caughtIds, contains('25'));
    });

    test('prepareIncomingEvent computes autoAdded flags consistently for desktop and mobile', () {
      final newCatch = ScannerEvent(
        type: ScannerEventType.caught,
        matchedName: 'Pikachu',
        pokemonId: 25,
        isShiny: true,
        isAlpha: true,
        rawText: 'Pikachu wurde gefangen!',
        timestamp: DateTime.now(),
      );
      final preparedNew = DesktopTrackerDexController.prepareIncomingEvent(
        newCatch,
        targetDex: dexA,
        autoMarkCaught: true,
      );
      expect(preparedNew.autoAddedCaught, isTrue);
      expect(preparedNew.autoAddedShiny, isTrue);
      expect(preparedNew.autoAddedAlpha, isTrue);

      // Already caught in dexA ('1'), shiny/alpha not yet present
      final existingCatch = ScannerEvent(
        type: ScannerEventType.caught,
        matchedName: 'Bisasam',
        pokemonId: 1,
        isShiny: true,
        isAlpha: false,
        rawText: 'Bisasam wurde gefangen!',
        timestamp: DateTime.now(),
      );
      final preparedExisting = DesktopTrackerDexController.prepareIncomingEvent(
        existingCatch,
        targetDex: dexA,
        autoMarkCaught: true,
      );
      expect(preparedExisting.autoAddedCaught, isFalse);
      expect(preparedExisting.autoAddedShiny, isTrue);
      expect(preparedExisting.autoAddedAlpha, isFalse);

      // Disabled autoMark or encounter event leaves flags untouched
      final preparedDisabled = DesktopTrackerDexController.prepareIncomingEvent(
        newCatch,
        targetDex: dexA,
        autoMarkCaught: false,
      );
      expect(preparedDisabled.autoAddedCaught, isFalse);
      expect(preparedDisabled.autoAddedShiny, isFalse);
    });

    test('refreshEvolutionStatusFor routes updates through custom onSyncServiceStatus callback', () {
      final controller = DesktopTrackerDexController();
      final synced = <Object?>[];
      final statusChanges = <Object?>[];

      final bulba = Pokemon(
        id: 1,
        nameDe: 'Bisasam',
        nameEn: 'Bulbasaur',
        hasGenderDifferences: false,
        genderRate: 1,
        captureRate: 45,
        evolutionChainId: -1,
        eggGroups: const ['Monster'],
        weight: 6.9,
        speed: 45,
        forms: const [],
      );
      when(() => mockDexProvider.allPokemon).thenReturn([bulba]);

      controller.refreshEvolutionStatusFor(
        event: ScannerEvent(
          type: ScannerEventType.encounter,
          matchedName: 'Bisasam',
          pokemonId: 1,
          rawText: 'Bisasam',
          timestamp: DateTime.now(),
        ),
        activeDex: dexA,
        dexProvider: mockDexProvider,
        languageCode: 'de',
        isMounted: () => true,
        onStatusChanged: statusChanges.add,
        onSyncServiceStatus: synced.add,
      );

      expect(statusChanges, [null]);
      expect(synced, [null]);
    });
  });

  group('DesktopTrackerZonesController Extra Focus Boxes (TDD)', () {
    test('computeOverlayBorderSpecs emits cyan Focus B1, B2, B3 borders when extraFocusRegions are configured', () {
      const win = DesktopWindowInfo(
        id: 77,
        title: 'melonDS',
        bounds: Rect.fromLTWH(0, 0, 800, 600),
      );
      final b1 = ScreenRegion(x: 40, y: 40, width: 180, height: 60, isAbsoluteScreen: true);
      final b2 = ScreenRegion(x: 340, y: 40, width: 180, height: 60, isAbsoluteScreen: true);

      final specs = DesktopTrackerZonesController.computeOverlayBorderSpecs(
        showScreenBorders: true,
        selectedWindow: win,
        customScreenRegion: null,
        cropRegion: null,
        isScanningActive: true,
        liveFocusPreset: LiveFocusPreset.customRegion,
        liveFocusScreenRegion: b1,
        extraFocusRegions: [b2],
        multiInstanceSlots: const [],
        windows: const [win],
      );

      final focusBorders = specs.where((s) => s.id.startsWith('zone_b')).toList();
      expect(focusBorders, hasLength(2));
      expect(focusBorders[0].label, 'Fokus B1');
      expect(focusBorders[1].label, 'Fokus B2');
      expect(focusBorders[1].colorArgb, 0xFF06B6D4);
    });
  });

  group('DesktopTrackerDexController Exact-Form Persistence & Rollback (TDD)', () {
    late _MockDexProvider mockDexProvider;
    late Pokemon pikachu;
    late Pokemon vulpix;
    late Pokemon deerling;

    setUp(() {
      mockDexProvider = _MockDexProvider();
      pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: const ['field'],
        weight: 6.0,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 25,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      );
      vulpix = Pokemon(
        id: 37,
        nameDe: 'Vulpix',
        nameEn: 'Vulpix',
        hasGenderDifferences: false,
        genderRate: 6,
        captureRate: 190,
        evolutionChainId: 15,
        eggGroups: const ['field'],
        weight: 9.9,
        speed: 65,
        forms: [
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
        ],
      );
      deerling = Pokemon(
        id: 585,
        nameDe: 'Sesokitz',
        nameEn: 'Deerling',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 297,
        eggGroups: const ['field'],
        weight: 19.5,
        speed: 75,
        forms: [
          PokemonForm(
            name: 'spring',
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
        ],
      );
      when(() => mockDexProvider.allPokemon).thenReturn([pikachu, vulpix, deerling]);
      when(() => mockDexProvider.saveUserDexAndSync(any())).thenAnswer((_) async {});
    });

    test('resolveTargetUniqueId selects exact form when enabled in dex and falls back to base id when disabled', () {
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
      );
      final baseDex = UserDex(
        id: 'base_dex',
        title: 'Kanto Base Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      expect(
        DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: formDex,
          pokemon: pikachu,
          pokemonId: 25,
          formName: 'female',
        ),
        '25_f',
      );
      expect(
        DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: baseDex,
          pokemon: pikachu,
          pokemonId: 25,
          formName: 'female',
        ),
        '25',
      );

      expect(
        DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: formDex,
          pokemon: vulpix,
          pokemonId: 37,
          formName: 'alola',
        ),
        '37_alola',
      );
      expect(
        DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: baseDex,
          pokemon: vulpix,
          pokemonId: 37,
          formName: 'alola',
        ),
        '37',
      );

      expect(
        DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: formDex,
          pokemon: deerling,
          pokemonId: 585,
          formName: 'autumn',
        ),
        '585_autumn',
      );
      expect(
        DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: baseDex,
          pokemon: deerling,
          pokemonId: 585,
          formName: 'autumn',
        ),
        '585',
      );
    });

    test('prepareIncomingEvent, persistCaughtStatus, correctEventAt, and deleteEventAt handle exact forms and rollback', () async {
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
        caughtIds: ['585_winter'],
      );

      final incoming = ScannerEvent(
        type: ScannerEventType.caught,
        pokemonId: 585,
        rawText: 'Sesokitz wurde gefangen!',
        matchedName: 'Sesokitz',
        formName: 'spring',
        formImageId: 585,
        timestamp: DateTime(2026),
      );

      final prepared = DesktopTrackerDexController.prepareIncomingEvent(
        incoming,
        targetDex: formDex,
        autoMarkCaught: true,
        pokemon: deerling,
      );
      expect(prepared.autoAddedCaught, isTrue);
      expect(prepared.autoAddedTargetId, '585_spring');

      final targetId = DesktopTrackerDexController.resolveTargetUniqueId(
        targetDex: formDex,
        pokemon: deerling,
        pokemonId: 585,
        formName: 'spring',
      );
      await DesktopTrackerDexController.persistCaughtStatus(
        mockDexProvider,
        formDex,
        585,
        targetUniqueId: targetId,
      );
      expect(formDex.caughtIds, containsAll(['585_winter', '585_spring']));

      final events = <ScannerEvent>[prepared];
      // Switch form spring -> autumn: must roll back 585_spring, keep 585_winter, add 585_autumn!
      final updated = await DesktopTrackerDexController.correctEventAt(
        events: events,
        index: 0,
        newPokemonId: 585,
        newPokemonName: 'Sesokitz',
        newFormName: 'autumn',
        newFormImageId: 585,
        newPokemon: deerling,
        dexProvider: mockDexProvider,
        targetDex: formDex,
        autoMarkCaught: true,
      );

      expect(updated.formName, 'autumn');
      expect(updated.autoAddedTargetId, '585_autumn');
      expect(formDex.caughtIds, contains('585_winter'));
      expect(formDex.caughtIds, contains('585_autumn'));
      expect(formDex.caughtIds, isNot(contains('585_spring')));

      // Delete event: must roll back 585_autumn while keeping 585_winter intact!
      await DesktopTrackerDexController.deleteEventAt(
        events: events,
        index: 0,
        dexProvider: mockDexProvider,
        targetDex: formDex,
      );
      expect(events, isEmpty);
      expect(formDex.caughtIds, ['585_winter']);
    });
  });

  group('DesktopTrackerService form-aware NativeHudState (TDD)', () {
    late DesktopTrackerService service;
    late ScannerCoordinator coordinator;

    setUp(() {
      LocaleSettings.setLocaleSync(AppLocale.de);
      service = DesktopTrackerService();
      coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
      );
      service.startTracking(coordinator: coordinator, dexId: 'dex_forms');
    });

    tearDown(() async {
      await service.stopTracking();
      await coordinator.dispose();
    });

    test('uses isEventCaughtChecker and appends localized form label for primary & focus entries', () {
      final kantoVulpix = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 37,
        rawText: 'Vulpix',
        matchedName: 'Vulpix',
        timestamp: DateTime(2026),
      );
      final alolaVulpix = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 37,
        rawText: 'Alola-Vulpix',
        matchedName: 'Vulpix',
        formName: 'alola',
        formImageId: 10103,
        timestamp: DateTime(2026),
      );
      final expectedAlolaLabel = ScannerFormSpriteHelper.resolveFormDisplayLabel(
        alolaVulpix,
        languageCode: 'de',
      );

      service.configureNativeHudBridge(
        isCaughtChecker: (pid) => pid == 37,
        isEventCaughtChecker: (ev) => ev.pokemonId == 37 && ev.formName == null,
      );

      service.activeFocusEventsNotifier.value = [alolaVulpix, kantoVulpix];
      service.latestEventNotifier.value = alolaVulpix;

      final hud = service.buildNativeHudState();
      expect(hud.isCaught, isFalse);
      expect(hud.pokemonName, 'Vulpix ($expectedAlolaLabel)');
      expect(hud.focusEntries.length, 2);
      expect(hud.focusEntries[0].isCaught, isFalse);
      expect(hud.focusEntries[0].pokemonName, 'Vulpix ($expectedAlolaLabel)');
      expect(hud.focusEntries[1].isCaught, isTrue);
      expect(hud.focusEntries[1].pokemonName, 'Vulpix');
    });

    test('falls back to legacy isCaughtChecker when isEventCaughtChecker is not provided', () {
      final vulpix = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 37,
        rawText: 'Vulpix',
        matchedName: 'Vulpix',
        timestamp: DateTime(2026),
      );

      service.configureNativeHudBridge(
        isCaughtChecker: (pid) => pid == 37,
      );
      service.latestEventNotifier.value = vulpix;

      final hud = service.buildNativeHudState();
      expect(hud.isCaught, isTrue);
      expect(hud.pokemonName, 'Vulpix');
    });
  });

  group('DesktopTrackerDexController.persistUncaughtStatus (Issue #67 TDD)', () {
    late _MockDexProvider mockDexProvider;

    setUp(() {
      mockDexProvider = _MockDexProvider();
      when(() => mockDexProvider.saveUserDexAndSync(any()))
          .thenAnswer((_) async {});
    });

    test('removes caught, shiny, and alpha flags for base ID, _normal, and custom-box instances', () async {
      final dex = UserDex(
        id: 'dex_unmark_base',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25', '25_normal', '25__1', '26'],
        shinyIds: ['25', '25__1', '26'],
        alphaIds: ['25', '25_normal', '26'],
      );

      final mutated = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dex,
        25,
      );

      expect(mutated, isTrue);
      expect(dex.caughtIds, ['26']);
      expect(dex.shinyIds, ['26']);
      expect(dex.alphaIds, ['26']);
      verify(() => mockDexProvider.saveUserDexAndSync(dex)).called(1);
    });

    test('removes only the specified form ID without touching base species', () async {
      final dex = UserDex(
        id: 'dex_unmark_form',
        title: 'Nat Dex',
        region: 'national_overall',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['37', '37_alola'],
        shinyIds: ['37', '37_alola'],
        alphaIds: ['37_alola'],
      );

      final mutated = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dex,
        37,
        targetUniqueId: '37_alola',
      );

      expect(mutated, isTrue);
      expect(dex.caughtIds, ['37']);
      expect(dex.shinyIds, ['37']);
      expect(dex.alphaIds, isEmpty);
      verify(() => mockDexProvider.saveUserDexAndSync(dex)).called(1);
    });

    test('falls back to pokemonId when targetUniqueId is empty and skips save when unchanged if requested', () async {
      final dex = UserDex(
        id: 'dex_unmark_noop',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['4'],
        shinyIds: [],
        alphaIds: [],
      );

      final skipped = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dex,
        25,
        targetUniqueId: '',
        skipSaveIfUnchanged: true,
      );
      expect(skipped, isFalse);
      verifyNever(() => mockDexProvider.saveUserDexAndSync(any()));

      final removed = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dex,
        4,
        targetUniqueId: '',
      );
      expect(removed, isTrue);
      expect(dex.caughtIds, isEmpty);
      verify(() => mockDexProvider.saveUserDexAndSync(dex)).called(1);
    });

    test('removes _normal__<instance> when targetUniqueId is base ID', () async {
      final dex = UserDex(
        id: 'dex_unmark_normal_instance',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25_normal__1728412345_0', '26'],
        shinyIds: ['25_normal__1728412345_0'],
        alphaIds: ['25_normal__1728412345_0'],
      );

      final mutated = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dex,
        25,
        targetUniqueId: '25',
      );

      expect(mutated, isTrue);
      expect(dex.caughtIds, ['26']);
      expect(dex.shinyIds, isEmpty);
      expect(dex.alphaIds, isEmpty);
      verify(() => mockDexProvider.saveUserDexAndSync(dex)).called(1);
    });

    test('removes legacy base ID and base instance when targetUniqueId is _normal', () async {
      final dex = UserDex(
        id: 'dex_unmark_legacy_for_normal',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25', '25__12345', '26'],
        shinyIds: ['25'],
        alphaIds: ['25__12345'],
      );

      final mutated = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dex,
        25,
        targetUniqueId: '25_normal',
      );

      expect(mutated, isTrue);
      expect(dex.caughtIds, ['26']);
      expect(dex.shinyIds, isEmpty);
      expect(dex.alphaIds, isEmpty);
      verify(() => mockDexProvider.saveUserDexAndSync(dex)).called(1);
    });

    test('removes shiny: prefixed ID and handles base-dex form fallback safely', () async {
      final dexShinyPrefix = UserDex(
        id: 'dex_unmark_shiny_prefix',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['shiny:25', '26'],
        shinyIds: ['shiny:25'],
      );

      final mutatedPrefix =
          await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dexShinyPrefix,
        25,
        targetUniqueId: '25',
      );
      expect(mutatedPrefix, isTrue);
      expect(dexShinyPrefix.caughtIds, ['26']);
      expect(dexShinyPrefix.shinyIds, isEmpty);

      // Only form entry exists -> base-dex fallback removes it so button cannot freeze
      final dexFormOnly = UserDex(
        id: 'dex_unmark_form_only',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25_alola', '26'],
        shinyIds: ['25_alola'],
      );

      final mutatedFormOnly =
          await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dexFormOnly,
        25,
        targetUniqueId: '25',
      );
      expect(mutatedFormOnly, isTrue);
      expect(dexFormOnly.caughtIds, ['26']);
      expect(dexFormOnly.shinyIds, isEmpty);

      // Both base and form exist -> removes only base, preserves alternate form
      final dexBaseAndForm = UserDex(
        id: 'dex_unmark_base_and_form',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['25', '25_alola'],
        shinyIds: ['25_alola'],
      );

      final mutatedBaseOnly =
          await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        dexBaseAndForm,
        25,
        targetUniqueId: '25',
      );
      expect(mutatedBaseOnly, isTrue);
      expect(dexBaseAndForm.caughtIds, ['25_alola']);
      expect(dexBaseAndForm.shinyIds, ['25_alola']);
    });

    test('form-enabled dex keeps secondary form intact on repeated base unmark and updates isEventCaughtInDex immediately', () async {
      final formDex = UserDex(
        id: 'dex_form_double_unmark',
        title: 'Nat Form Dex',
        region: 'national_overall',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['37', '37_alola'],
        shinyIds: ['37_alola'],
      );
      final baseVulpix = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 37,
        matchedName: 'Vulpix',
        rawText: 'Vulpix',
        timestamp: DateTime(2026),
      );

      expect(
        DesktopTrackerDexController.isEventCaughtInDex(
          formDex,
          null,
          baseVulpix,
        ),
        isTrue,
      );

      final first = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        formDex,
        37,
        targetUniqueId: '37',
      );
      expect(first, isTrue);
      expect(formDex.caughtIds, ['37_alola']);
      expect(formDex.shinyIds, ['37_alola']);
      expect(
        DesktopTrackerDexController.isEventCaughtInDex(
          formDex,
          null,
          baseVulpix,
        ),
        isFalse,
      );

      final second = await DesktopTrackerDexController.persistUncaughtStatus(
        mockDexProvider,
        formDex,
        37,
        targetUniqueId: '37',
      );
      expect(second, isFalse);
      expect(formDex.caughtIds, ['37_alola']);
      expect(formDex.shinyIds, ['37_alola']);
    });
  });

  group('DesktopTrackerDexController.isEventCaughtInDex Shiny/Alpha upgrade (TDD)', () {
    test('returns false for shiny/alpha event when only normal is caught and true once upgraded', () {
      final dex = UserDex(
        id: 'dex_upgrade',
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
        alphaIds: [],
      );

      final normalEv = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      final shinyEv = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Shiny Pikachu',
        isShiny: true,
        timestamp: DateTime(2026),
      );
      final alphaEv = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Alpha Pikachu',
        isAlpha: true,
        timestamp: DateTime(2026),
      );

      expect(DesktopTrackerDexController.isEventCaughtInDex(dex, null, normalEv), isTrue);
      expect(DesktopTrackerDexController.isEventCaughtInDex(dex, null, shinyEv), isFalse);
      expect(DesktopTrackerDexController.isEventCaughtInDex(dex, null, alphaEv), isFalse);

      // Once shiny/alpha are recorded (even via _normal__<instance>), return true
      dex.shinyIds.add('25_normal__999');
      expect(DesktopTrackerDexController.isEventCaughtInDex(dex, null, shinyEv), isTrue);
      expect(DesktopTrackerDexController.isEventCaughtInDex(dex, null, alphaEv), isFalse);

      dex.alphaIds.add('25');
      expect(DesktopTrackerDexController.isEventCaughtInDex(dex, null, alphaEv), isTrue);
    });
  });

  group('DesktopTrackerService native HUD unmark & live-sync (TDD)', () {
    late DesktopTrackerService service;
    late ScannerCoordinator coordinator;
    late _RecordingHudBridge bridge;

    setUp(() {
      LocaleSettings.setLocaleSync(AppLocale.de);
      service = DesktopTrackerService();
      coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([]),
      );
      bridge = _RecordingHudBridge();
      service.startTracking(coordinator: coordinator, dexId: 'dex_hud');
    });

    tearDown(() async {
      await service.stopTracking();
      await coordinator.dispose();
    });

    test('handles NativeHudActionType.unmarkCaught for single & multi-encounter and syncs HUD', () async {
      final caughtIds = <int>{25, 4};
      final unmarked = <int>[];

      final pikachu = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      final charmander = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 4,
        matchedName: 'Glumanda',
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );

      service.configureNativeHudBridge(
        bridge: bridge,
        isEventCaughtChecker: (ev) =>
            ev.pokemonId != null && caughtIds.contains(ev.pokemonId),
        onUnmarkCaught: (ev) async {
          if (ev.pokemonId != null) {
            unmarked.add(ev.pokemonId!);
            caughtIds.remove(ev.pokemonId);
          }
        },
      );
      service.activeFocusEventsNotifier.value = [pikachu, charmander];
      service.latestEventNotifier.value = pikachu;
      await service.setFloatingHudVisible(true);

      // Single/default unmark (pokemonId null -> latestEventNotifier = 25)
      bridge.onHudAction?.call(
        const NativeHudAction(type: NativeHudActionType.unmarkCaught),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(unmarked, [25]);
      expect(bridge.updatedHudStates.last.isCaught, isFalse);
      expect(bridge.updatedHudStates.last.addDexLabel, t.scanner_hud_add_short);
      expect(
        bridge.updatedHudStates.last.removeDexLabel,
        t.scanner_hud_remove_short,
      );

      // Multi-encounter targeted unmark (pokemonId: 4)
      bridge.onHudAction?.call(
        const NativeHudAction(
          type: NativeHudActionType.unmarkCaught,
          pokemonId: 4,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(unmarked, [25, 4]);
      expect(bridge.updatedHudStates.last.focusEntries[1].isCaught, isFalse);

      // refreshNativeHud pushes updated state when HUD is visible
      caughtIds.add(25);
      final countBefore = bridge.updatedHudStates.length;
      service.refreshNativeHud();
      expect(bridge.updatedHudStates.length, countBefore + 1);
      expect(bridge.updatedHudStates.last.isCaught, isTrue);
    });

    test('ignores stale targeted NativeHudActionType.unmarkCaught when pokemonId does not match focus or latest', () async {
      final unmarked = <int>[];
      final pikachu = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      final charmander = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 4,
        matchedName: 'Glumanda',
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );

      service.configureNativeHudBridge(
        bridge: bridge,
        onUnmarkCaught: (ev) async {
          if (ev.pokemonId != null) {
            unmarked.add(ev.pokemonId!);
          }
        },
      );
      service.activeFocusEventsNotifier.value = [charmander];
      service.latestEventNotifier.value = pikachu;
      await service.setFloatingHudVisible(true);

      // Stale click for pokemon 999 must not fall back to latestEvent (25).
      bridge.onHudAction?.call(
        const NativeHudAction(
          type: NativeHudActionType.unmarkCaught,
          pokemonId: 999,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(unmarked, isEmpty);

      // Targeted click matching latestEventNotifier (25) still works when focus list moved on.
      bridge.onHudAction?.call(
        const NativeHudAction(
          type: NativeHudActionType.unmarkCaught,
          pokemonId: 25,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(unmarked, [25]);
    });

    test('single-focus NativeHudAction mark/unmark targets active primaryEv instead of stale latestEventNotifier', () async {
      final marked = <int>[];
      final unmarked = <int>[];
      final inactiveRaichu = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 26,
        matchedName: 'Raichu',
        rawText: 'Raichu',
        isInactive: true,
        timestamp: DateTime(2026),
      );
      final activePikachu = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 25,
        matchedName: 'Pikachu',
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      final charmander = ScannerEvent(
        type: ScannerEventType.encounter,
        pokemonId: 4,
        matchedName: 'Glumanda',
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );

      service.configureNativeHudBridge(
        bridge: bridge,
        onMarkCaught: (ev) async {
          if (ev.pokemonId != null) {
            marked.add(ev.pokemonId!);
          }
        },
        onUnmarkCaught: (ev) async {
          if (ev.pokemonId != null) {
            unmarked.add(ev.pokemonId!);
          }
        },
      );
      service.activeFocusEventsNotifier.value = [inactiveRaichu, activePikachu];
      service.latestEventNotifier.value = charmander;
      await service.setFloatingHudVisible(true);

      expect(service.buildNativeHudState().pokemonId, 25);

      bridge.onHudAction?.call(
        const NativeHudAction(type: NativeHudActionType.unmarkCaught),
      );
      bridge.onHudAction?.call(
        const NativeHudAction(type: NativeHudActionType.markCaught),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(unmarked, [25]);
      expect(marked, [25]);
    });
  });
}
