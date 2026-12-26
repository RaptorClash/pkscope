import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_webcam_controller.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/mobile_scanner/camera_frame_pump.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';

class _DisposableMockOcrDriver implements DisposableOcrDriver {
  int disposeCalls = 0;

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async => const [];

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

void main() {
  group('DesktopTrackerWebcamController Lifecycle & Pause Coupling (TDD #110)', () {
    test('stopAndDisposeSource disposes DisposableOcrDriver once and is idempotent', () async {
      final driver = _DisposableMockOcrDriver();
      final controller = DesktopTrackerWebcamController(
        bridgeResolver: () => null,
        cameraOcrDriverOverride: driver,
        disableHardwareCamera: true,
      );

      controller.ensureCameraSource(
        ocrLanguageTag: 'de-DE',
        scanRegion: ScanRegionPreset.fullWindow,
      );
      expect(controller.cameraOcrDriver, same(driver));

      await controller.stopAndDisposeSource();
      expect(driver.disposeCalls, 1);
      expect(controller.cameraSource, isNull);
      expect(controller.cameraOcrDriver, isNull);

      // Calling again must not re-dispose or throw
      await controller.stopAndDisposeSource();
      expect(driver.disposeCalls, 1);
    });

    test('dispose() triggers stopAndDisposeSource, detaches isPausedListenable, and suppresses late notifications', () async {
      final pausedNotifier = ValueNotifier<bool>(false);
      final driver = _DisposableMockOcrDriver();
      final controller = DesktopTrackerWebcamController(
        bridgeResolver: () => null,
        cameraOcrDriverOverride: driver,
        disableHardwareCamera: true,
        isPausedListenable: pausedNotifier,
      );

      var notifyCount = 0;
      controller.addListener(() => notifyCount++);

      controller.ensureCameraSource(
        ocrLanguageTag: 'de-DE',
        scanRegion: ScanRegionPreset.fullWindow,
      );

      var pumpPaused = false;
      final pump = CameraFramePump(
        forcePollingFallback: true,
        startImageStream: () async {},
        stopImageStream: () async {},
        captureStillBytes: () async => null,
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
      );
      await pump.start();
      controller.cameraFramePump = pump;

      controller.dispose();
      await Future<void>.delayed(Duration.zero);

      expect(driver.disposeCalls, 1);
      expect(controller.cameraFramePump, isNull);
      expect(pump.isRunning, isFalse);

      // Toggling pausedNotifier after dispose must not throw or notify
      final countAfterDispose = notifyCount;
      expect(() => pausedNotifier.value = true, returnsNormally);
      expect(() => pausedNotifier.value = false, returnsNormally);
      expect(notifyCount, countAfterDispose);
      expect(pumpPaused, isFalse);

      // Calling dispose again is safe
      expect(() => controller.dispose(), returnsNormally);
      pausedNotifier.dispose();
    });

    test('isPausedListenable pauses and resumes active CameraFramePump', () async {
      final pausedNotifier = ValueNotifier<bool>(false);
      final controller = DesktopTrackerWebcamController(
        bridgeResolver: () => null,
        cameraOcrDriverOverride: _DisposableMockOcrDriver(),
        disableHardwareCamera: true,
        isPausedListenable: pausedNotifier,
      );
      addTearDown(() {
        controller.dispose();
        pausedNotifier.dispose();
      });

      final pump = CameraFramePump(
        forcePollingFallback: true,
        startImageStream: () async {},
        stopImageStream: () async {},
        captureStillBytes: () async => Uint8List(0),
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 200),
      );
      await pump.start();
      controller.cameraFramePump = pump;
      expect(pump.isRunning, isTrue);

      pausedNotifier.value = true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(pump.isRunning, isFalse);

      pausedNotifier.value = false;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(pump.isRunning, isTrue);
    });

    test('stopHardwareCamera disposes and clears cameraFramePump cleanly', () async {
      final controller = DesktopTrackerWebcamController(
        bridgeResolver: () => null,
        cameraOcrDriverOverride: _DisposableMockOcrDriver(),
        disableHardwareCamera: true,
      );
      addTearDown(controller.dispose);

      var streamStopped = false;
      final pump = CameraFramePump(
        startImageStream: () async {},
        stopImageStream: () async {
          streamStopped = true;
        },
        captureStillBytes: () async => null,
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
      );
      await pump.start();
      controller.cameraFramePump = pump;

      await controller.stopHardwareCamera();
      expect(streamStopped, isTrue);
      expect(pump.isRunning, isFalse);
      expect(controller.cameraFramePump, isNull);
    });

    test('stopAndDisposeSource disposes standalone DisposableOcrDriver even without cameraSource', () async {
      final driver = _DisposableMockOcrDriver();
      final controller = DesktopTrackerWebcamController(
        bridgeResolver: () => null,
        cameraOcrDriverOverride: driver,
        disableHardwareCamera: true,
      );

      controller.ensureCameraOcrDriver(ocrLanguageTag: 'de-DE');
      expect(controller.cameraSource, isNull);

      await controller.stopAndDisposeSource();
      expect(driver.disposeCalls, 1);
      expect(controller.cameraOcrDriver, isNull);
    });
  });
}
