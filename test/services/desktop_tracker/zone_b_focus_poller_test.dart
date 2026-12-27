import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/frame_pixel_utils.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/desktop_tracker/zone_b_focus_poller.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';

class _FakeCaptureDriver implements DesktopCaptureDriver {
  final Map<String, CapturedFrame?> framesByRegionLabel = {};
  CapturedFrame? defaultFrame;
  int captureCount = 0;

  @override
  Future<CapturedFrame?> captureWindow({
    required DesktopWindowInfo window,
    Rect? cropRegion,
    ScreenRegion? screenRegion,
  }) async {
    captureCount++;
    if (screenRegion?.label != null &&
        framesByRegionLabel.containsKey(screenRegion!.label)) {
      return framesByRegionLabel[screenRegion.label];
    }
    return defaultFrame;
  }
}

class _FakeOcrDriver implements DesktopOcrDriver {
  List<List<String>> responses;
  int callCount = 0;

  _FakeOcrDriver(this.responses);

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    final idx = callCount < responses.length ? callCount : responses.length - 1;
    callCount++;
    return responses[idx];
  }
}

CapturedFrame _solidFrame(int r, int g, int b, {int w = 4, int h = 4}) {
  final bytes = Uint8List(w * h * 4);
  for (int i = 0; i < w * h; i++) {
    bytes[i * 4] = b;
    bytes[i * 4 + 1] = g;
    bytes[i * 4 + 2] = r;
    bytes[i * 4 + 3] = 255;
  }
  return CapturedFrame(bytes: bytes, width: w, height: h, pixelFormat: 'bgra8888');
}

void main() {
  group('ZoneBFocusPoller', () {
    test('skips OCR on identical frame fingerprint and emits cached lines', () async {
      final capture = _FakeCaptureDriver()..defaultFrame = _solidFrame(10, 20, 30);
      final ocr = _FakeOcrDriver([
        ['Pikachu Lv.5'],
      ]);
      final emitted = <String>[];
      final previews = <Map<String, String>>[];

      final poller = ZoneBFocusPoller(
        captureDriver: capture,
        ocrDriver: ocr,
        buildNativeRequest: ({
          required DesktopWindowInfo window,
          required Rect? cropRegion,
          required ScreenRegion? screenRegion,
          required String slotKey,
          required bool forceOcr,
          required bool computeColorHistogram,
          required bool includeThumbnail,
          bool multiBandFallback = false,
          bool skipOcr = false,
        }) =>
            null,
        shouldRequestThumbnail: () => false,
        shouldAbortScan: (_) => false,
        isDisposed: () => false,
        onPreviewsUpdated: previews.add,
        onFramesUpdated: (_) {},
        onStatusUpdated: (_) {},
        getCurrentStatus: () => const LiveOcrScanStatus(),
        onTextEmitted: emitted.add,
      );

      final region = ScreenRegion(
        x: 0,
        y: 0,
        width: 100,
        height: 60,
        isAbsoluteScreen: true,
        label: 'B1',
      );
      final window = DesktopWindowInfo.primaryScreen();

      final r1 = await poller.poll(
        primaryWindow: window,
        liveFocusPreset: LiveFocusPreset.customRegion,
        liveFocusScreenRegion: region,
        extraFocusRegions: const [],
      );
      final r2 = await poller.poll(
        primaryWindow: window,
        liveFocusPreset: LiveFocusPreset.customRegion,
        liveFocusScreenRegion: region,
        extraFocusRegions: const [],
      );

      expect(r1.anyCaptured, isFalse); // fallback path leaves anyCaptured false unless native
      expect(r2.anyCaptured, isFalse);
      expect(ocr.callCount, 1);
      expect(emitted.first, 'Pikachu Lv.5');
      expect(previews.single['B1'], 'Pikachu Lv.5');
    });

    test('aborts immediately when disabled or shouldAbortScan returns true', () async {
      final capture = _FakeCaptureDriver()..defaultFrame = _solidFrame(1, 2, 3);
      final ocr = _FakeOcrDriver([
        ['Glumanda'],
      ]);

      final poller = ZoneBFocusPoller(
        captureDriver: capture,
        ocrDriver: ocr,
        buildNativeRequest: ({
          required DesktopWindowInfo window,
          required Rect? cropRegion,
          required ScreenRegion? screenRegion,
          required String slotKey,
          required bool forceOcr,
          required bool computeColorHistogram,
          required bool includeThumbnail,
          bool multiBandFallback = false,
          bool skipOcr = false,
        }) =>
            null,
        shouldRequestThumbnail: () => false,
        shouldAbortScan: (_) => true,
        isDisposed: () => false,
        onPreviewsUpdated: (_) {},
        onFramesUpdated: (_) {},
        onStatusUpdated: (_) {},
        getCurrentStatus: () => const LiveOcrScanStatus(),
        onTextEmitted: (_) {},
      );

      await poller.poll(
        primaryWindow: DesktopWindowInfo.primaryScreen(),
        liveFocusPreset: LiveFocusPreset.topLeft,
        liveFocusScreenRegion: null,
        extraFocusRegions: const [],
      );

      expect(capture.captureCount, 0);
      expect(ocr.callCount, 0);
    });

    test('processes extra focus boxes and merges ordered lines', () async {
      final capture = _FakeCaptureDriver()
        ..framesByRegionLabel['B2'] = _solidFrame(100, 100, 100)
        ..framesByRegionLabel['B3'] = _solidFrame(200, 200, 200);
      final ocr = _FakeOcrDriver([
        ['Bisasam'],
        ['Schiggy'],
      ]);
      final emitted = <String>[];

      final poller = ZoneBFocusPoller(
        captureDriver: capture,
        ocrDriver: ocr,
        buildNativeRequest: ({
          required DesktopWindowInfo window,
          required Rect? cropRegion,
          required ScreenRegion? screenRegion,
          required String slotKey,
          required bool forceOcr,
          required bool computeColorHistogram,
          required bool includeThumbnail,
          bool multiBandFallback = false,
          bool skipOcr = false,
        }) =>
            null,
        shouldRequestThumbnail: () => false,
        shouldAbortScan: (_) => false,
        isDisposed: () => false,
        onPreviewsUpdated: (_) {},
        onFramesUpdated: (_) {},
        onStatusUpdated: (_) {},
        getCurrentStatus: () => const LiveOcrScanStatus(),
        onTextEmitted: emitted.add,
      );

      await poller.poll(
        primaryWindow: DesktopWindowInfo.primaryScreen(),
        liveFocusPreset: LiveFocusPreset.disabled,
        liveFocusScreenRegion: null,
        extraFocusRegions: [
          ScreenRegion(x: 0, y: 0, width: 50, height: 30, isAbsoluteScreen: true, label: 'B2'),
          ScreenRegion(x: 60, y: 0, width: 50, height: 30, isAbsoluteScreen: true, label: 'B3'),
        ],
      );

      expect(emitted.single, 'Bisasam\nSchiggy');
    });

    test('escalates recognizeFocusFrameWithMultiBand when initial pass has few candidates', () async {
      final capture = _FakeCaptureDriver();
      final ocr = _FakeOcrDriver([
        ['noise'],
        ['Pikachu'],
        ['Glumanda'],
      ]);

      final poller = ZoneBFocusPoller(
        captureDriver: capture,
        ocrDriver: ocr,
        buildNativeRequest: ({
          required DesktopWindowInfo window,
          required Rect? cropRegion,
          required ScreenRegion? screenRegion,
          required String slotKey,
          required bool forceOcr,
          required bool computeColorHistogram,
          required bool includeThumbnail,
          bool multiBandFallback = false,
          bool skipOcr = false,
        }) =>
            null,
        shouldRequestThumbnail: () => false,
        shouldAbortScan: (_) => false,
        isDisposed: () => false,
        onPreviewsUpdated: (_) {},
        onFramesUpdated: (_) {},
        onStatusUpdated: (_) {},
        getCurrentStatus: () => const LiveOcrScanStatus(),
        onTextEmitted: (_) {},
      );

      // Use a realistic 80x40 BGRA frame so multi-band cropping can run
      final lines = await poller.recognizeFocusFrameWithMultiBand(
        _solidFrame(120, 120, 120, w: 80, h: 40),
      );
      expect(ocr.callCount, greaterThan(1));
      expect(lines, contains('Pikachu'));
    });
  });
}
