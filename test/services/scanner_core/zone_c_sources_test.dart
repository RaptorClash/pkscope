import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/desktop_tracker/windows_desktop_bridge.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';

class _StubCaptureDriver implements DesktopCaptureDriver {
  int captureCount = 0;
  int pixelSeed = 10;
  final List<Rect?> captureCrops = [];

  @override
  Future<CapturedFrame?> captureWindow({
    required DesktopWindowInfo window,
    Rect? cropRegion,
    ScreenRegion? screenRegion,
  }) async {
    captureCount++;
    captureCrops.add(cropRegion);
    const w = 16;
    const h = 16;
    final bytes = Uint8List.fromList(List.filled(w * h * 4, pixelSeed));
    return CapturedFrame(
      bytes: bytes,
      width: w,
      height: h,
      pixelFormat: 'bgra8888',
    );
  }
}

class _StubOcrDriver implements DesktopOcrDriver {
  List<String> nextLines = const ['Route 201'];
  int ocrCallCount = 0;

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    ocrCallCount++;
    return nextLines;
  }
}

void main() {
  group('Zone C CameraZoneRole.route', () {
    test('CameraBrushTarget.zoneC has route role, zone_c id, and amber color', () {
      final brush = CameraBrushTarget.zoneC();
      expect(brush.role, CameraZoneRole.route);
      expect(brush.regionId, 'zone_c');
      expect(brush.colorHex, 0xFFF59E0B);
      expect(brush.encounterOnly, isFalse);

      final rect = NormalizedScanRect.fromPixelRect(
        id: brush.regionId,
        role: brush.role,
        pixelRect: const Rect.fromLTWH(0, 0, 200, 50),
        frameWidth: 800,
        frameHeight: 600,
        colorHex: brush.colorHex,
        label: brush.label,
      );
      final parsed = NormalizedScanRect.fromMap(rect.toMap());
      expect(parsed.role, CameraZoneRole.route);
      expect(parsed.id, 'zone_c');
      expect(parsed.colorHex, 0xFFF59E0B);
    });

    test('MobileCameraSource emits CameraZoneRole.route OCR strictly to routeTextStream', () async {
      final ocr = _StubOcrDriver()..nextLines = ['Vertania-Wald'];
      final source = MobileCameraSource(
        ocrDriver: ocr,
        scanMode: MobileCameraScanMode.customRegions,
        regions: [
          NormalizedScanRect(
            id: 'zone_c',
            role: CameraZoneRole.route,
            left: 0.0,
            top: 0.0,
            width: 0.5,
            height: 0.2,
            colorHex: 0xFFF59E0B,
            label: 'Zone C · Route',
          ),
        ],
      );

      expect(source, isA<RouteZoneScannerSource>());
      final routeEvents = <String>[];
      final textEvents = <String>[];
      final focusEvents = <String>[];
      source.routeTextStream.listen(routeEvents.add);
      source.textStream.listen(textEvents.add);
      source.focusTextStream.listen(focusEvents.add);

      const w = 100;
      const h = 100;
      final frame = CapturedFrame(
        bytes: Uint8List.fromList(List.filled(w * h * 4, 42)),
        width: w,
        height: h,
        pixelFormat: 'bgra8888',
      );
      await source.processPhotoFrame(frame);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(routeEvents, ['Vertania-Wald']);
      expect(textEvents, isEmpty);
      expect(focusEvents, isEmpty);

      await source.dispose();
    });
  });

  group('Zone C DesktopWindowSource', () {
    test('implements RouteZoneScannerSource and emits changed frames to routeTextStream', () async {
      final capture = _StubCaptureDriver();
      final ocr = _StubOcrDriver()..nextLines = ['Route 201'];
      final source = DesktopWindowSource(
        captureDriver: capture,
        ocrDriver: ocr,
      );
      expect(source, isA<RouteZoneScannerSource>());

      source.setSelectedWindow(
        const DesktopWindowInfo(
          id: 1,
          hwnd: 1,
          title: 'Emulator',
          processName: 'emu',
          width: 800,
          height: 600,
        ),
      );
      source.setRouteZonePreset(RouteZonePreset.topLeft);

      final routeEvents = <String>[];
      source.routeTextStream.listen(routeEvents.add);

      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(routeEvents, ['Route 201']);

      // Verify frame-diff cache skips repeated identical Zone C frame (no duplicate emission)
      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(routeEvents, ['Route 201']);

      // Changed frame triggers new OCR and emits updated route
      capture.pixelSeed = 99;
      ocr.nextLines = ['Fleetburg'];
      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(routeEvents, ['Route 201', 'Fleetburg']);

      await source.dispose();
    });

    test('forceOcr bypasses Zone C frame fingerprint cache and re-emits OCR', () async {
      final capture = _StubCaptureDriver();
      final ocr = _StubOcrDriver()..nextLines = ['Route 201'];
      final source = DesktopWindowSource(
        captureDriver: capture,
        ocrDriver: ocr,
      );
      source.setSelectedWindow(
        const DesktopWindowInfo(
          id: 1,
          hwnd: 1,
          title: 'Emulator',
          processName: 'emu',
          width: 800,
          height: 600,
        ),
      );
      source.setRouteZonePreset(RouteZonePreset.topLeft);

      final routeEvents = <String>[];
      source.routeTextStream.listen(routeEvents.add);

      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(routeEvents, ['Route 201']);
      final ocrAfterFirst = ocr.ocrCallCount;

      // Identical frame without forceOcr skips Zone C OCR via fingerprint cache
      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(routeEvents, ['Route 201']);

      // Identical frame with forceOcr: true must bypass fingerprint cache
      ocr.nextLines = ['Route 202'];
      await source.triggerSingleScan(forceOcr: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ocr.ocrCallCount, greaterThan(ocrAfterFirst));
      expect(routeEvents, ['Route 201', 'Route 202']);

      await source.dispose();
    });

    test('calculates distinct Zone C crop regions for presets', () {
      final tl = DesktopWindowSource.calculateRouteCropRegion(
        RouteZonePreset.topLeft,
        windowWidth: 800,
        windowHeight: 600,
      );
      final tc = DesktopWindowSource.calculateRouteCropRegion(
        RouteZonePreset.topCenter,
        windowWidth: 800,
        windowHeight: 600,
      );
      final tb = DesktopWindowSource.calculateRouteCropRegion(
        RouteZonePreset.topBanner,
        windowWidth: 800,
        windowHeight: 600,
      );
      final off = DesktopWindowSource.calculateRouteCropRegion(
        RouteZonePreset.disabled,
        windowWidth: 800,
        windowHeight: 600,
      );

      expect(tl, isNotNull);
      expect(tc, isNotNull);
      expect(tb, isNotNull);
      expect(off, isNull);
      expect(tl!.left, lessThan(tc!.left));
      expect(tb!.width, greaterThan(tl.width));
    });

    test('solo Zone C clears _forceNextNativeOcr after first capture when nativeBridge is attached', () async {
      final capture = _StubCaptureDriver();
      final ocr = _StubOcrDriver()..nextLines = ['Route 201'];
      final bridge = _NoopNativeBridge();
      final source = DesktopWindowSource(
        captureDriver: capture,
        ocrDriver: ocr,
        nativeBridge: bridge,
      );
      addTearDown(source.dispose);

      source.setRouteScreenRegion(
        ScreenRegion(x: 0, y: 0, width: 200, height: 60),
      );
      // Triggers _invalidateNativeScanCache() -> _forceNextNativeOcr = true
      source.setOcrLanguageTag('de');

      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ocr.ocrCallCount, 1);

      // Identical frame on second scan must skip OCR via fingerprint cache
      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ocr.ocrCallCount, 1);
    });

    test('customRegion without routeScreenRegion does not capture uncropped window or emit', () async {
      final capture = _StubCaptureDriver();
      final ocr = _StubOcrDriver()..nextLines = ['Route 201'];
      final source = DesktopWindowSource(
        captureDriver: capture,
        ocrDriver: ocr,
      );
      addTearDown(source.dispose);

      source.setSelectedWindow(
        const DesktopWindowInfo(
          id: 1,
          hwnd: 1,
          title: 'Emulator',
          processName: 'emu',
          width: 800,
          height: 600,
        ),
      );
      source.setRouteZonePreset(RouteZonePreset.customRegion);
      expect(source.routeScreenRegion, isNull);

      final routeEvents = <String>[];
      source.routeTextStream.listen(routeEvents.add);

      await source.triggerSingleScan();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Only Zone A (with its non-null default crop) should capture; Zone C must skip.
      expect(capture.captureCount, 1);
      expect(capture.captureCrops.where((c) => c == null), isEmpty);
      expect(routeEvents, isEmpty);
    });
  });
}

class _NoopNativeBridge implements DesktopPlatformBridge {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    switch (invocation.memberName) {
      case #clearNativeScanCache:
      case #hideFloatingHud:
      case #setOverlayBorders:
      case #setScanRegionBorder:
        return Future<void>.value();
      case #captureAndAnalyze:
        return Future<NativeCaptureAnalyzeResult?>.value(null);
      default:
        return super.noSuchMethod(invocation);
    }
  }
}
