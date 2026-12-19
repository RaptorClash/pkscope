import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_persistence_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ScannerPersistenceService TDD', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('roundtrips all ScannerSettings fields including ocrLanguage and toggles', () async {
      final service = ScannerPersistenceService();
      final saved = ScannerSettings(
        autoMarkCaught: false,
        trackEvolutions: false,
        livingDexEvolutionAction: LivingDexEvolutionAction.autoRemovePreEvolution,
        detectShinies: false,
        detectAlphas: false,
        playAudioFeedback: false,
        playHapticFeedback: false,
        desktopOverlayMode: DesktopOverlayMode.floatingHud,
        ocrLanguage: 'ja',
        preprocessProfile: OcrPreprocessProfile.cameraDisplay,
        scanIntervalMs: 650,
        customPatterns: const [
          CustomOcrPattern(
            id: 'p1',
            template: 'Wild {pokemon}!',
            eventType: ScannerEventType.encounter,
          ),
        ],
        liveFocusPreset: LiveFocusPreset.topLeft,
        ignoredPokemonIds: const [25, 133],
        showScreenBorders: false,
        multiInstanceSlots: const [],
        maskSelfWindow: true,
        suppressSelfScanWarning: true,
        enableVisualFormDetection: false,
        spriteZoneScreenRegion: ScreenRegion(
          x: 120,
          y: 40,
          width: 240,
          height: 180,
          isAbsoluteScreen: true,
          label: 'Sprite',
        ),
      );

      await service.saveScannerSettings(saved);
      final loaded = await service.loadScannerSettings(
        base: ScannerSettings.defaults(),
      );

      expect(loaded.ocrLanguage, 'ja');
      expect(loaded.autoMarkCaught, isFalse);
      expect(loaded.trackEvolutions, isFalse);
      expect(loaded.livingDexEvolutionAction, LivingDexEvolutionAction.autoRemovePreEvolution);
      expect(loaded.detectShinies, isFalse);
      expect(loaded.detectAlphas, isFalse);
      expect(loaded.playAudioFeedback, isFalse);
      expect(loaded.playHapticFeedback, isFalse);
      expect(loaded.desktopOverlayMode, DesktopOverlayMode.floatingHud);
      expect(loaded.preprocessProfile, OcrPreprocessProfile.cameraDisplay);
      expect(loaded.scanIntervalMs, 650);
      expect(loaded.customPatterns, hasLength(1));
      expect(loaded.liveFocusPreset, LiveFocusPreset.topLeft);
      expect(loaded.ignoredPokemonIds, [25, 133]);
      expect(loaded.showScreenBorders, isFalse);
      expect(loaded.maskSelfWindow, isTrue);
      expect(loaded.suppressSelfScanWarning, isTrue);
      expect(loaded.enableVisualFormDetection, isFalse);
      expect(loaded.spriteZoneScreenRegion, saved.spriteZoneScreenRegion);

      final cleared = loaded.copyWith(clearSpriteZone: true);
      expect(cleared.spriteZoneScreenRegion, isNull);
    });

    test('ScannerEvent copyWith supports form fields and clearForm/clearAutoAddedTargetId', () {
      final event = ScannerEvent(
        type: ScannerEventType.caught,
        pokemonId: 37,
        rawText: 'Alola-Vulpix gefangen!',
        matchedName: 'Vulpix',
        timestamp: DateTime(2026, 1, 1),
        formName: 'alola',
        formImageId: 10103,
        formDetectionSource: FormDetectionSource.ocrText,
        autoAddedTargetId: '37_alola',
      );

      expect(event.formName, 'alola');
      expect(event.formImageId, 10103);
      expect(event.formDetectionSource, FormDetectionSource.ocrText);
      expect(event.autoAddedTargetId, '37_alola');

      final cleared = event.copyWith(clearForm: true, clearAutoAddedTargetId: true);
      expect(cleared.formName, isNull);
      expect(cleared.formImageId, isNull);
      expect(cleared.formDetectionSource, isNull);
      expect(cleared.autoAddedTargetId, isNull);
    });
  });
}
