import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';

class _FakeRegionOcrDriver implements DisposableOcrDriver {
  final List<CapturedFrame> seenFrames = [];
  String Function(CapturedFrame frame) handler;
  bool disposed = false;

  _FakeRegionOcrDriver(this.handler);

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    seenFrames.add(frame);
    final out = handler(frame);
    return out.isEmpty ? const [] : [out];
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

CapturedFrame _makeTwoToneFrame({
  int width = 20,
  int height = 20,
  int topVal = 20,
  int bottomVal = 240,
}) {
  final bytes = Uint8List(width * height * 4);
  for (int y = 0; y < height; y++) {
    final val = y < height ~/ 2 ? topVal : bottomVal;
    for (int x = 0; x < width; x++) {
      final off = (y * width + x) * 4;
      bytes[off] = val;
      bytes[off + 1] = val;
      bytes[off + 2] = val;
      bytes[off + 3] = 255;
    }
  }
  return CapturedFrame(
    width: width,
    height: height,
    bytes: bytes,
    pixelFormat: 'bgra8888',
    captureMethod: 'test_cam',
  );
}

void main() {
  group('MobileCameraSource Tests (TDD)', () {
    test('autoFull mode scans entire frame and skips duplicate unchanged frames', () async {
      final ocr = _FakeRegionOcrDriver((_) => 'Glumanda wurde gefangen!');
      final source = MobileCameraSource(
        ocrDriver: ocr,
        pollInterval: const Duration(milliseconds: 50),
      );
      final emitted = <String>[];
      final sub = source.textStream.listen(emitted.add);

      await source.start();
      expect(source.isRunning, isTrue);

      final frame1 = _makeTwoToneFrame();
      await source.submitCameraFrame(frame1, bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);

      expect(emitted, ['Glumanda wurde gefangen!']);
      expect(ocr.seenFrames.length, 1);
      expect(ocr.seenFrames.first.width, 20);
      expect(ocr.seenFrames.first.height, 20);

      // Submitting exact same frame again should be skipped by fingerprint deduplication
      await source.submitCameraFrame(frame1, bypassThrottle: true);
      expect(ocr.seenFrames.length, 1);

      await sub.cancel();
      await source.dispose();
    });

    test('customRegions mode strictly crops and routes Zone A, Zone B, and Multi-Instance slots', () async {
      final ocr = _FakeRegionOcrDriver((frame) {
        // Top half has pixel value 20 -> enemy HUD; bottom half has pixel value 240 -> catch box
        final firstBlue = frame.bytes.isNotEmpty ? frame.bytes[0] : 0;
        if (firstBlue < 100) return 'Wildes Pikachu';
        return 'Klasse! Glumanda wurde gefangen!';
      });

      final source = MobileCameraSource(ocrDriver: ocr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'zone_a',
          role: CameraZoneRole.scan,
          left: 0.0,
          top: 0.5,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFF10B981,
          label: 'Zone A',
        ),
        NormalizedScanRect(
          id: 'zone_b',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFF06B6D4,
          label: 'Zone B',
          encounterOnly: true,
        ),
        NormalizedScanRect(
          id: 'multi_2',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.0,
          top: 0.0,
          width: 0.5,
          height: 0.5,
          colorHex: 0xFFEC4899,
          label: 'Instanz #2',
          encounterOnly: true,
        ),
      ]);

      final scanTexts = <String>[];
      final focusTexts = <String>[];
      final multiEmissions = <MultiInstanceTextEmission>[];
      final s1 = source.textStream.listen(scanTexts.add);
      final s2 = source.focusTextStream.listen(focusTexts.add);
      final s3 = source.multiInstanceTextStream.listen(multiEmissions.add);

      await source.start();
      await source.submitCameraFrame(_makeTwoToneFrame(), bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);

      expect(scanTexts, ['Klasse! Glumanda wurde gefangen!']);
      expect(focusTexts, ['Wildes Pikachu']);
      expect(multiEmissions.length, 1);
      expect(multiEmissions.first.slotId, 2);
      expect(multiEmissions.first.encounterOnly, isTrue);
      expect(multiEmissions.first.rawText, 'Wildes Pikachu');

      // Cropped frames must match region heights (half of 20 = 10)
      expect(ocr.seenFrames.every((f) => f.height == 10), isTrue);
      expect(source.scanLogsNotifier.value, isNotEmpty);

      await s1.cancel();
      await s2.cancel();
      await s3.cancel();
      await source.dispose();
    });

    test('throttles rapid camera frames according to pollInterval unless bypassThrottle is true', () async {
      final ocr = _FakeRegionOcrDriver((_) => 'Pikachu wurde gefangen!');
      final source = MobileCameraSource(
        ocrDriver: ocr,
        pollInterval: const Duration(milliseconds: 500),
      );
      await source.start();

      await source.submitCameraFrame(_makeTwoToneFrame(bottomVal: 200));
      await source.submitCameraFrame(_makeTwoToneFrame(bottomVal: 210)); // throttled
      expect(ocr.seenFrames.length, 1);

      await source.processPhotoFrame(_makeTwoToneFrame(bottomVal: 220)); // immediate photo scan
      expect(ocr.seenFrames.length, 2);

      await source.dispose();
    });

    test('multiInstance paired Zone A (scan) and Zone B (focus) emit matching slotId and separate status notifiers', () async {
      final ocr = _FakeRegionOcrDriver((frame) {
        final firstBlue = frame.bytes.isNotEmpty ? frame.bytes[0] : 0;
        return firstBlue < 100 ? 'Wildes Pikachu' : 'Glumanda wurde gefangen!';
      });

      final source = MobileCameraSource(ocrDriver: ocr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'multi_2_scan',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.0,
          top: 0.5,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFFA855F7,
          label: '#2 Zone A · Scan',
          encounterOnly: false,
        ),
        NormalizedScanRect(
          id: 'multi_2_focus',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFFA855F7,
          label: '#2 Zone B · Fokus',
          encounterOnly: true,
        ),
      ]);

      final emissions = <MultiInstanceTextEmission>[];
      final sub = source.multiInstanceTextStream.listen(emissions.add);
      await source.start();
      await source.submitCameraFrame(_makeTwoToneFrame(), bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);

      expect(emissions.length, 2);
      expect(emissions[0].slotId, 2);
      expect(emissions[0].encounterOnly, isFalse);
      expect(emissions[0].rawText, 'Glumanda wurde gefangen!');
      expect(emissions[1].slotId, 2);
      expect(emissions[1].encounterOnly, isTrue);
      expect(emissions[1].rawText, 'Wildes Pikachu');

      expect(source.liveScanStatusNotifier.value.recognizedLines, ['Glumanda wurde gefangen!']);
      expect(source.liveFocusStatusNotifier.value.recognizedLines, ['Wildes Pikachu']);

      await sub.cancel();
      await source.dispose();
    });

    test('shouldProcessFrameNow respects running state and pollInterval before frame conversion', () async {
      final ocr = _FakeRegionOcrDriver((_) => 'Pikachu');
      final source = MobileCameraSource(
        ocrDriver: ocr,
        pollInterval: const Duration(milliseconds: 500),
      );

      expect(source.shouldProcessFrameNow(), isFalse);
      await source.start();
      expect(source.shouldProcessFrameNow(), isTrue);

      await source.submitCameraFrame(_makeTwoToneFrame(bottomVal: 200));
      // Immediately after processing, shouldProcessFrameNow returns false until pollInterval elapses
      expect(source.shouldProcessFrameNow(), isFalse);

      await source.dispose();
    });

    test('customRegions focus-only mode still tracks transitions and emits full upright frame for visual shiny color check', () async {
      final ocr = _FakeRegionOcrDriver((_) => 'Wildes Pikachu');
      final source = MobileCameraSource(
        ocrDriver: ocr,
        pollInterval: const Duration(milliseconds: 50),
      );
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'focus_only',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.5,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFF3B82F6,
          label: 'Enemy HUD',
          encounterOnly: true,
        ),
      ]);

      final visualFrames = <SlotVisualFrame>[];
      final visSub = source.visualFrameStream.listen(visualFrames.add);

      await source.start();
      // Full upright frame is 20x20, cropped focus region is 20x10
      await source.submitCameraFrame(_makeTwoToneFrame(width: 20, height: 20), bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);

      expect(visualFrames, isNotEmpty);
      expect(visualFrames.first.frame?.height, equals(20));

      // stop() resets transition detector and drops in-flight stopped OCR emissions
      await source.stop();
      await visSub.cancel();
      await source.dispose();
      expect(ocr.disposed, isTrue);
    });

    test('dispose cancels in-flight processPhotoFrame updates without FlutterError and disposes ocrDriver', () async {
      final ocrCompleter = Completer<List<String>>();
      final slowOcr = _CompleterOcrDriver(ocrCompleter.future);
      final source = MobileCameraSource(ocrDriver: slowOcr);
      await source.start();

      final scanFuture = source.processPhotoFrame(_makeTwoToneFrame());
      await Future<void>.delayed(Duration.zero);

      await source.dispose();
      expect(slowOcr.disposed, isTrue);

      // Resolving OCR after dispose must NOT mutate disposed ValueNotifiers
      ocrCompleter.complete(const ['Pikachu']);
      await scanFuture;
    });

    test('multiInstance paired scan+focus regions emit single visual frame (cropped) and single transition check per slot', () async {
      final ocr = _FakeRegionOcrDriver((_) => 'Wildes Pikachu');
      final source = MobileCameraSource(ocrDriver: ocr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'multi_2_scan',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.0,
          top: 0.5,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFFA855F7,
          label: '#2 Scan',
          encounterOnly: false,
        ),
        NormalizedScanRect(
          id: 'multi_2_focus',
          role: CameraZoneRole.multiInstance,
          slotId: 2,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFFA855F7,
          label: '#2 Focus',
          encounterOnly: true,
        ),
      ]);

      final visualFrames = <SlotVisualFrame>[];
      final visSub = source.visualFrameStream.listen(visualFrames.add);

      await source.start();
      await source.submitCameraFrame(
        _makeTwoToneFrame(width: 20, height: 20),
        bypassThrottle: true,
      );
      await Future<void>.delayed(Duration.zero);

      // Must emit only 1 visual frame for slot 2 (from scan region) using the cropped 20x10 frame, NOT 20x20 full frame
      expect(visualFrames, hasLength(1));
      expect(visualFrames.single.slotId, 2);
      expect(visualFrames.single.frame?.height, 10);

      await visSub.cancel();
      await source.dispose();
    });

    test('dispose mid-multi-region scan prevents OCR calls on subsequent regions and after dispose', () async {
      final firstCallStarted = Completer<void>();
      final firstCallRelease = Completer<List<String>>();
      int ocrCalls = 0;
      bool disposedWhenCalled = false;

      final gatedOcr = _GatedOcrDriver(
        onRecognize: (_) async {
          ocrCalls++;
          if (ocrCalls == 1) {
            firstCallStarted.complete();
            return firstCallRelease.future;
          }
          disposedWhenCalled = true;
          return const ['Pikachu'];
        },
      );

      final source = MobileCameraSource(ocrDriver: gatedOcr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'reg_1',
          role: CameraZoneRole.scan,
          left: 0.0,
          top: 0.0,
          width: 0.5,
          height: 1.0,
          colorHex: 0xFF10B981,
          label: 'R1',
        ),
        NormalizedScanRect(
          id: 'reg_2',
          role: CameraZoneRole.focus,
          left: 0.5,
          top: 0.0,
          width: 0.5,
          height: 1.0,
          colorHex: 0xFF3B82F6,
          label: 'R2',
          encounterOnly: true,
        ),
      ]);

      await source.start();
      final submitFuture = source.submitCameraFrame(
        _makeTwoToneFrame(width: 20, height: 20),
        bypassThrottle: true,
      );
      await firstCallStarted.future;

      await source.dispose();
      firstCallRelease.complete(const ['Glumanda']);
      await submitFuture;

      expect(ocrCalls, 1);
      expect(disposedWhenCalled, isFalse);

      // Post-dispose calls must be safe no-ops
      await source.submitCameraFrame(
        _makeTwoToneFrame(width: 20, height: 20, bottomVal: 180),
        bypassThrottle: true,
      );
      await source.triggerSingleScan();
      expect(ocrCalls, 1);
    });

    test('OCR exception in one custom region does not abort remaining regions or poison fingerprint', () async {
      bool failRegion1 = true;
      int region1Calls = 0;
      int region2Calls = 0;

      final flakyOcr = _GatedOcrDriver(
        onRecognize: (frame) async {
          // Left half vs right half: use pixel difference or call order
          final isRegion1 = frame.bytes[0] < 100;
          if (isRegion1) {
            region1Calls++;
            if (failRegion1) throw StateError('MLKit transient error');
            return const ['Glumanda wurde gefangen!'];
          }
          region2Calls++;
          return const ['Wildes Pikachu'];
        },
      );

      final source = MobileCameraSource(ocrDriver: flakyOcr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'r1',
          role: CameraZoneRole.scan,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFF10B981,
          label: 'Top',
        ),
        NormalizedScanRect(
          id: 'r2',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.5,
          width: 1.0,
          height: 0.5,
          colorHex: 0xFF3B82F6,
          label: 'Bottom',
          encounterOnly: true,
        ),
      ]);

      final focusTexts = <String>[];
      final scanTexts = <String>[];
      final s1 = source.focusTextStream.listen(focusTexts.add);
      final s2 = source.textStream.listen(scanTexts.add);

      await source.start();
      final frame = _makeTwoToneFrame(width: 20, height: 20);
      await source.submitCameraFrame(frame, bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);

      expect(region1Calls, 1);
      expect(region2Calls, 1);
      expect(focusTexts, ['Wildes Pikachu']);

      // Retry exact same frame once region1 recovers -> must NOT be skipped by poisoned fingerprint
      failRegion1 = false;
      await source.submitCameraFrame(frame, bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);

      expect(region1Calls, 2);
      expect(scanTexts, ['Glumanda wurde gefangen!']);

      await s1.cancel();
      await s2.cancel();
      await source.dispose();
    });

    test('exposes latestUprightFrame and gates needsVisualColorFrame by visual form detection toggle', () async {
      final ocr = _FakeRegionOcrDriver((_) => '');
      final source = MobileCameraSource(ocrDriver: ocr);
      expect(source.latestUprightFrame, isNull);
      expect(source.needsVisualColorFrame, isFalse);

      source.setVisualFormDetectionEnabled(true);
      expect(source.needsVisualColorFrame, isTrue);

      source.setVisualFormDetectionEnabled(false);
      expect(source.needsVisualColorFrame, isFalse);

      final camFrame = _makeTwoToneFrame(width: 24, height: 18);
      await source.submitCameraFrame(camFrame, bypassThrottle: true);
      expect(source.latestUprightFrame, same(camFrame));

      final photoFrame = _makeTwoToneFrame(width: 32, height: 24);
      await source.processPhotoFrame(photoFrame);
      expect(source.latestUprightFrame, same(photoFrame));

      await source.dispose();
    });

    test('focus region automatically runs dimmed-HUD and 3-strip fallback for Rotation Battles', () async {
      const w = 100;
      const h = 90;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 200; // B
          bytes[off + 1] = 140; // G
          bytes[off + 2] = 50; // R
          bytes[off + 3] = 255;
        }
      }
      // Dimmed neutral-grey text pixels (~15%)
      for (int y = 10; y < 22; y++) {
        for (int x = 10; x < 80; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 95;
          bytes[off + 1] = 95;
          bytes[off + 2] = 95;
        }
      }
      for (int y = 62; y < 74; y++) {
        for (int x = 10; x < 80; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 95;
          bytes[off + 1] = 95;
          bytes[off + 2] = 95;
        }
      }

      final ocr = _RotationCameraOcrDriver(fullWidth: w, fullHeight: h);
      final source = MobileCameraSource(ocrDriver: ocr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'focus_rot',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 1.0,
          colorHex: 0xFF06B6D4,
          label: 'Zone B',
          encounterOnly: true,
        ),
      ]);

      final focusTexts = <String>[];
      final sub = source.focusTextStream.listen(focusTexts.add);

      await source.start();
      await source.submitCameraFrame(
        CapturedFrame(
          width: w,
          height: h,
          bytes: bytes,
          pixelFormat: 'bgra8888',
        ),
        bypassThrottle: true,
      );
      await Future<void>.delayed(Duration.zero);

      expect(ocr.sawDimmedFrame, isTrue);
      expect(ocr.sawThirdsBand, isTrue);
      expect(focusTexts, isNotEmpty);
      expect(focusTexts.last, contains('Zebritz'));
      expect(focusTexts.last, contains('Panzaeron'));
      expect(focusTexts.last, contains('Tangela'));

      await sub.cancel();
      await source.dispose();
    });

    test('customRegions focus zone still runs 3-strip dimmed split when base + full dimmed yield exactly 2 candidates', () async {
      const w = 120;
      const h = 90;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 200;
          bytes[off + 1] = 140;
          bytes[off + 2] = 50;
          bytes[off + 3] = 255;
        }
      }
      for (int y = 10; y < 25; y++) {
        for (int x = 10; x < 90; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 95;
          bytes[off + 1] = 95;
          bytes[off + 2] = 95;
        }
      }
      for (int y = 60; y < 75; y++) {
        for (int x = 10; x < 90; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 95;
          bytes[off + 1] = 95;
          bytes[off + 2] = 95;
        }
      }

      final ocr = _RotationCameraOcrDriver(
        fullWidth: w,
        fullHeight: h,
        fullDimmedLines: const ['Panzaeron'],
      );
      final source = MobileCameraSource(ocrDriver: ocr);
      source.setScanMode(MobileCameraScanMode.customRegions);
      source.setRegions([
        NormalizedScanRect(
          id: 'zone_b',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 1.0,
          colorHex: 0xFF06B6D4,
          label: 'Zone B',
          encounterOnly: true,
        ),
      ]);
      final focusTexts = <String>[];
      final sub = source.focusTextStream.listen(focusTexts.add);

      await source.start();
      await source.submitCameraFrame(
        CapturedFrame(
          width: w,
          height: h,
          bytes: bytes,
          pixelFormat: 'bgra8888',
        ),
        bypassThrottle: true,
      );
      await Future<void>.delayed(Duration.zero);

      expect(ocr.sawDimmedFrame, isTrue);
      expect(ocr.sawThirdsBand, isTrue);
      expect(focusTexts, isNotEmpty);
      expect(focusTexts.last, contains('Zebritz'));
      expect(focusTexts.last, contains('Panzaeron'));
      expect(focusTexts.last, contains('Tangela'));

      await sub.cancel();
      await source.dispose();
    });

    test('Issue #76: focus frame preserves duplicate identical lines without falsely duplicating single line across fallback passes', () async {
      const w = 80;
      const h = 80;
      final bytes = List<int>.filled(w * h * 4, 180);
      for (int off = 3; off < bytes.length; off += 4) {
        bytes[off] = 255;
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      // Case 1: Full-frame OCR returns 2 identical Roselia lines -> both preserved
      final dupOcr = _GatedOcrDriver(
        onRecognize: (f) async => const ['Roselia Lv. 14', 'Roselia Lv. 14'],
      );
      final dupSource = MobileCameraSource(ocrDriver: dupOcr);
      dupSource.setScanMode(MobileCameraScanMode.customRegions);
      dupSource.setRegions([
        NormalizedScanRect(
          id: 'zone_b_dup',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 1.0,
          colorHex: 0xFF06B6D4,
          label: 'Zone B',
          encounterOnly: true,
        ),
      ]);
      final dupTexts = <String>[];
      final dupSub = dupSource.focusTextStream.listen(dupTexts.add);
      await dupSource.start();
      await dupSource.submitCameraFrame(frame, bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);
      expect(dupTexts.last, 'Roselia Lv. 14\nRoselia Lv. 14');
      await dupSub.cancel();
      await dupSource.dispose();

      // Case 2: Every fallback pass sees only 1 Roselia -> stays 1 line
      final singleOcr = _GatedOcrDriver(
        onRecognize: (f) async => const ['Roselia Lv. 14'],
      );
      final singleSource = MobileCameraSource(ocrDriver: singleOcr);
      singleSource.setScanMode(MobileCameraScanMode.customRegions);
      singleSource.setRegions([
        NormalizedScanRect(
          id: 'zone_b_single',
          role: CameraZoneRole.focus,
          left: 0.0,
          top: 0.0,
          width: 1.0,
          height: 1.0,
          colorHex: 0xFF06B6D4,
          label: 'Zone B',
          encounterOnly: true,
        ),
      ]);
      final singleTexts = <String>[];
      final singleSub = singleSource.focusTextStream.listen(singleTexts.add);
      await singleSource.start();
      await singleSource.submitCameraFrame(frame, bypassThrottle: true);
      await Future<void>.delayed(Duration.zero);
      expect(singleTexts.last, 'Roselia Lv. 14');
      await singleSub.cancel();
      await singleSource.dispose();
    });
  });
}

class _CompleterOcrDriver implements DisposableOcrDriver {
  final Future<List<String>> future;
  bool disposed = false;
  _CompleterOcrDriver(this.future);

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) => future;

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _GatedOcrDriver implements DisposableOcrDriver {
  final Future<List<String>> Function(CapturedFrame frame) onRecognize;
  bool disposed = false;
  _GatedOcrDriver({required this.onRecognize});

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) => onRecognize(frame);

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _RotationCameraOcrDriver implements DesktopOcrDriver {
  final int fullWidth;
  final int fullHeight;
  final List<String> fullDimmedLines;
  bool sawDimmedFrame = false;
  bool sawThirdsBand = false;

  _RotationCameraOcrDriver({
    required this.fullWidth,
    required this.fullHeight,
    this.fullDimmedLines = const [],
  });

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    final isDimmed = frame.bytes.length >= 4 &&
        frame.bytes[0] == 255 &&
        frame.bytes[1] == 255 &&
        frame.bytes[2] == 255;
    if (isDimmed) {
      if (frame.height == fullHeight) {
        sawDimmedFrame = true;
        return fullDimmedLines;
      }
      sawThirdsBand = true;
      if (frame.bytes.length >= (12 * frame.width + 20) * 4 &&
          frame.bytes[(12 * frame.width + 20) * 4] == 0) {
        return const ['Panzaeron'];
      }
      return const ['Tangela'];
    }
    if (frame.width == fullWidth && frame.height == fullHeight) {
      return const ['Zebritz'];
    }
    return const [];
  }
}
