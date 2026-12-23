import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';

void main() {
  group('AnchoredScreenRegion smart anchoring', () {
    test('captures windowRelative when fully inside window bounds and scales on resolve', () {
      const originalWindow = Rect.fromLTWH(100, 50, 800, 600);
      final rawZone = ScreenRegion(
        x: 180,
        y: 470,
        width: 640,
        height: 150,
        isAbsoluteScreen: true,
        label: 'Zone A',
      );

      final anchored = AnchoredScreenRegion.capture(
        rawZone,
        windowBounds: originalWindow,
      );

      expect(anchored.anchorMode, RegionAnchorMode.windowRelative);
      expect(anchored.region.x, closeTo(0.10, 0.0001));
      expect(anchored.region.y, closeTo(0.70, 0.0001));
      expect(anchored.region.width, closeTo(0.80, 0.0001));
      expect(anchored.region.height, closeTo(0.25, 0.0001));
      expect(anchored.fallbackAbsolute, isNotNull);
      expect(anchored.fallbackAbsolute!.x, closeTo(180, 0.001));

      // Move and resize window -> resolves scaled
      const movedWindow = Rect.fromLTWH(300, 120, 1200, 900);
      final resolved = anchored.resolve(windowBounds: movedWindow);
      expect(resolved.isAbsoluteScreen, isTrue);
      expect(resolved.x, closeTo(420, 0.5));
      expect(resolved.y, closeTo(750, 0.5));
      expect(resolved.width, closeTo(960, 0.5));
      expect(resolved.height, closeTo(225, 0.5));

      // Without window bounds -> falls back to absolute
      final fallback = anchored.resolve(windowBounds: null);
      expect(fallback.x, closeTo(180, 0.5));
      expect(fallback.y, closeTo(470, 0.5));
      expect(fallback.width, closeTo(640, 0.5));
      expect(fallback.height, closeTo(150, 0.5));
    });

    test('captures windowRelative when >= 50% overlaps window and clamps to 0..1', () {
      const window = Rect.fromLTWH(100, 100, 400, 400);
      // 60% inside window horizontally (x=40..240 => 140px inside window x=100..240)
      final rawZone = ScreenRegion(
        x: 20,
        y: 200,
        width: 200,
        height: 100,
        isAbsoluteScreen: true,
      );

      final anchored = AnchoredScreenRegion.capture(rawZone, windowBounds: window);
      expect(anchored.anchorMode, RegionAnchorMode.windowRelative);
      expect(anchored.region.x, greaterThanOrEqualTo(0.0));
      expect(anchored.region.width, lessThanOrEqualTo(1.0));
    });

    test('captures absoluteScreen when < 50% overlaps window or windowBounds is null/invalid', () {
      const window = Rect.fromLTWH(100, 100, 400, 400);
      final outsideZone = ScreenRegion(
        x: 450,
        y: 120,
        width: 200,
        height: 100,
        isAbsoluteScreen: true,
      );

      final a1 = AnchoredScreenRegion.capture(outsideZone, windowBounds: window);
      expect(a1.anchorMode, RegionAnchorMode.absoluteScreen);
      expect(a1.resolve(windowBounds: const Rect.fromLTWH(0, 0, 1920, 1080)).x, 450);

      final a2 = AnchoredScreenRegion.capture(outsideZone, windowBounds: null);
      expect(a2.anchorMode, RegionAnchorMode.absoluteScreen);

      final a3 = AnchoredScreenRegion.capture(
        outsideZone,
        windowBounds: const Rect.fromLTWH(0, 0, 0, 0),
      );
      expect(a3.anchorMode, RegionAnchorMode.absoluteScreen);
    });
  });

  group('AnchoredMultiInstanceSlot', () {
    test('strips transient windowHwnd and windowId and anchors scan/focus regions', () {
      const window = Rect.fromLTWH(0, 0, 1000, 800);
      final slot = MultiInstanceSlot(
        id: 2,
        label: '#2',
        colorHex: 0xFFEC4899,
        enabled: true,
        scanEnabled: true,
        scanPreset: ScanRegionPreset.dsBottomScreen,
        focusPreset: LiveFocusPreset.customRegion,
        scanRegion: ScreenRegion(
          x: 100,
          y: 400,
          width: 400,
          height: 200,
          isAbsoluteScreen: true,
          label: 'Scan #2',
        ),
        focusRegion: ScreenRegion(
          x: 100,
          y: 100,
          width: 300,
          height: 120,
          isAbsoluteScreen: true,
          label: 'Focus #2',
        ),
        windowHwnd: 999999,
        windowId: 42,
        windowTitle: 'MelonDS #2',
      );

      final anchored = AnchoredMultiInstanceSlot.capture(slot, windowBounds: window);
      final json = anchored.toMap();
      expect(json.containsKey('windowHwnd'), isFalse);
      expect(json.containsKey('windowId'), isFalse);
      expect(json['windowTitle'], 'MelonDS #2');

      final restored = AnchoredMultiInstanceSlot.fromMap(json).resolve(
        windowBounds: const Rect.fromLTWH(100, 50, 2000, 1600),
      );
      expect(restored.windowHwnd, isNull);
      expect(restored.windowId, isNull);
      expect(restored.windowTitle, 'MelonDS #2');
      expect(restored.scanRegion!.x, closeTo(300, 0.5));
      expect(restored.scanRegion!.width, closeTo(800, 0.5));
      expect(restored.focusRegion!.y, closeTo(250, 0.5));
    });
  });

  group('ScannerTemplate serialization', () {
    test('roundtrips full desktop profile and all ScannerSettings fields without selectedDexId', () {
      const window = Rect.fromLTWH(0, 0, 1000, 800);
      const settings = ScannerSettings(
        autoMarkCaught: false,
        trackEvolutions: true,
        livingDexEvolutionAction: LivingDexEvolutionAction.autoRemovePreEvolution,
        detectShinies: true,
        detectAlphas: false,
        playAudioFeedback: false,
        playHapticFeedback: true,
        desktopOverlayMode: DesktopOverlayMode.clickThroughOverlay,
        ocrLanguage: 'en',
        preprocessProfile: OcrPreprocessProfile.pixelArtDs,
        scanIntervalMs: 650,
        customPatterns: [
          CustomOcrPattern(
            id: 'p1',
            template: 'Caught {pokemon}!',
            eventType: ScannerEventType.caught,
            enabled: true,
          ),
        ],
        liveFocusPreset: LiveFocusPreset.customRegion,
        ignoredPokemonIds: [129, 130],
        showScreenBorders: false,
        maskSelfWindow: true,
        suppressSelfScanWarning: true,
        enableVisualFormDetection: false,
      );

      final tpl = ScannerTemplate(
        id: 'tpl_desktop_1',
        name: 'MelonDS Platin',
        kind: ScannerTemplateKind.desktop,
        createdAt: 1000,
        updatedAt: 2000,
        settings: settings,
        scanRegionPreset: ScanRegionPreset.dsBottomScreen,
        customZoneA: AnchoredScreenRegion.capture(
          ScreenRegion(x: 100, y: 500, width: 800, height: 200, isAbsoluteScreen: true),
          windowBounds: window,
        ),
        customZoneB: AnchoredScreenRegion.capture(
          ScreenRegion(x: 50, y: 50, width: 300, height: 120, isAbsoluteScreen: true),
          windowBounds: window,
        ),
        extraFocusRegions: [
          AnchoredScreenRegion.capture(
            ScreenRegion(x: 500, y: 50, width: 300, height: 120, isAbsoluteScreen: true),
            windowBounds: window,
          ),
        ],
        spriteZoneRegion: AnchoredScreenRegion.capture(
          ScreenRegion(x: 200, y: 150, width: 200, height: 200, isAbsoluteScreen: true),
          windowBounds: window,
        ),
      );

      final dbRow = tpl.toDbRow();
      expect(dbRow['payload_json'].toString().contains('selectedDexId'), isFalse);

      final decoded = ScannerTemplate.fromDbRow(dbRow);
      expect(decoded, isNotNull);
      expect(decoded!.id, 'tpl_desktop_1');
      expect(decoded.name, 'MelonDS Platin');
      expect(decoded.kind, ScannerTemplateKind.desktop);
      expect(decoded.scanRegionPreset, ScanRegionPreset.dsBottomScreen);
      expect(decoded.settings.autoMarkCaught, isFalse);
      expect(decoded.settings.livingDexEvolutionAction, LivingDexEvolutionAction.autoRemovePreEvolution);
      expect(decoded.settings.detectAlphas, isFalse);
      expect(decoded.settings.playAudioFeedback, isFalse);
      expect(decoded.settings.desktopOverlayMode, DesktopOverlayMode.clickThroughOverlay);
      expect(decoded.settings.ocrLanguage, 'en');
      expect(decoded.settings.preprocessProfile, OcrPreprocessProfile.pixelArtDs);
      expect(decoded.settings.scanIntervalMs, 650);
      expect(decoded.settings.customPatterns.length, 1);
      expect(decoded.settings.ignoredPokemonIds, [129, 130]);
      expect(decoded.settings.showScreenBorders, isFalse);
      expect(decoded.settings.maskSelfWindow, isTrue);
      expect(decoded.settings.suppressSelfScanWarning, isTrue);
      expect(decoded.settings.enableVisualFormDetection, isFalse);
      expect(decoded.customZoneA!.anchorMode, RegionAnchorMode.windowRelative);
      expect(decoded.customZoneB, isNotNull);
      expect(decoded.extraFocusRegions.length, 1);
      expect(decoded.spriteZoneRegion, isNotNull);
    });

    test('roundtrips camera template and tolerates corrupt DB row JSON', () {
      final camTpl = ScannerTemplate(
        id: 'tpl_cam_1',
        name: '3DS Tripod',
        kind: ScannerTemplateKind.camera,
        createdAt: 1000,
        updatedAt: 1500,
        settings: ScannerSettings.defaults().copyWith(
          preprocessProfile: OcrPreprocessProfile.cameraDisplay,
          ocrLanguage: 'de',
        ),
        cameraScanMode: MobileCameraScanMode.customRegions,
        cameraAutoPreset: ScanRegionPreset.bottomDialogue,
        cameraRegions: [
          NormalizedScanRect(
            id: 'zone_a',
            role: CameraZoneRole.scan,
            left: 0.1,
            top: 0.65,
            width: 0.8,
            height: 0.25,
            colorHex: 0xFF10B981,
            label: 'Zone A',
          ),
        ],
        cameraMultiSlotIds: const [2, 3],
      );

      final roundtripped = ScannerTemplate.fromExportMap(camTpl.toExportMap());
      expect(roundtripped, isNotNull);
      expect(roundtripped!.kind, ScannerTemplateKind.camera);
      expect(roundtripped.cameraScanMode, MobileCameraScanMode.customRegions);
      expect(roundtripped.cameraAutoPreset, ScanRegionPreset.bottomDialogue);
      expect(roundtripped.cameraRegions.length, 1);
      expect(roundtripped.cameraMultiSlotIds, [2, 3]);

      final corrupt = ScannerTemplate.fromDbRow({
        'id': 'bad',
        'name': 'Corrupt',
        'kind': 'desktop',
        'payload_json': '{not valid json',
      });
      expect(corrupt, isNull);
    });
  });
}
