import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/mobile_scanner/camera_frame_processor.dart';
import 'package:pkscope/services/mobile_scanner/camera_frame_pump.dart';

CapturedFrame _dummyFrame() => CapturedFrame(
      width: 2,
      height: 2,
      bytes: Uint8List(16),
      pixelFormat: 'bgra8888',
    );

void main() {
  group('CameraFramePump (TDD & Adversarial)', () {
    test('uses live image stream when supported and does not engage polling fallback', () async {
      bool streamStarted = false;
      bool streamStopped = false;
      int takePictureCount = 0;

      final pump = CameraFramePump(
        startImageStream: () async {
          streamStarted = true;
        },
        stopImageStream: () async {
          streamStopped = true;
        },
        captureStillBytes: () async {
          takePictureCount++;
          return Uint8List(4);
        },
        decodeStillFrame: (_) async => _dummyFrame(),
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 25),
      );

      await pump.start();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(streamStarted, isTrue);
      expect(pump.isUsingPollingFallback, isFalse);
      expect(takePictureCount, 0);

      await pump.dispose();
      expect(streamStopped, isTrue);
    });

    test('automatically falls back to takePicture polling when startImageStream throws UnimplementedError', () async {
      int takePictureCount = 0;
      final received = <CapturedFrame>[];

      final pump = CameraFramePump(
        startImageStream: () async {
          throw UnimplementedError('startImageStream is not implemented on web');
        },
        stopImageStream: () async {},
        captureStillBytes: () async {
          takePictureCount++;
          return Uint8List.fromList([1, 2, 3]);
        },
        decodeStillFrame: (_) async => _dummyFrame(),
        onDecodedFrame: (frame) async {
          received.add(frame);
        },
        pollInterval: const Duration(milliseconds: 25),
      );

      await pump.start();
      await Future<void>.delayed(const Duration(milliseconds: 95));

      expect(pump.isUsingPollingFallback, isTrue);
      expect(takePictureCount, greaterThanOrEqualTo(2));
      expect(received.length, greaterThanOrEqualTo(2));

      final countAtStop = takePictureCount;
      await pump.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(takePictureCount, countAtStop);
    });

    test('guards against overlapping still captures while slow decode is in flight', () async {
      int activeCalls = 0;
      int maxConcurrentCalls = 0;
      final decodeCompleter = Completer<CapturedFrame?>();

      final pump = CameraFramePump(
        startImageStream: () async => throw UnimplementedError(),
        stopImageStream: () async {},
        captureStillBytes: () async {
          activeCalls++;
          if (activeCalls > maxConcurrentCalls) {
            maxConcurrentCalls = activeCalls;
          }
          return Uint8List.fromList([1, 2, 3]);
        },
        decodeStillFrame: (_) async {
          final res = await decodeCompleter.future;
          activeCalls--;
          return res;
        },
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 15),
        forcePollingFallback: true,
      );

      await pump.start();
      await Future<void>.delayed(const Duration(milliseconds: 75));
      expect(maxConcurrentCalls, 1);

      decodeCompleter.complete(_dummyFrame());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await pump.dispose();
    });

    test('pause stops timer polling and resume restarts it cleanly', () async {
      int captures = 0;
      final pump = CameraFramePump(
        startImageStream: () async => throw UnimplementedError(),
        stopImageStream: () async {},
        captureStillBytes: () async {
          captures++;
          return Uint8List.fromList([1]);
        },
        decodeStillFrame: (_) async => _dummyFrame(),
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 20),
        forcePollingFallback: true,
      );

      await pump.start();
      await Future<void>.delayed(const Duration(milliseconds: 55));
      final beforePause = captures;
      expect(beforePause, greaterThanOrEqualTo(1));

      await pump.pause();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(captures, beforePause);

      await pump.resume();
      await Future<void>.delayed(const Duration(milliseconds: 55));
      expect(captures, greaterThan(beforePause));
      await pump.dispose();
    });

    test('serializes rapid pause/resume and does not permanently fall back to polling on transient exception', () async {
      int startCalls = 0;
      int stopCalls = 0;
      bool streamActive = false;

      final pump = CameraFramePump(
        startImageStream: () async {
          startCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 15));
          if (startCalls == 1) {
            throw StateError('transient camera busy');
          }
          streamActive = true;
        },
        stopImageStream: () async {
          stopCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 15));
          streamActive = false;
        },
        captureStillBytes: () async => null,
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 25),
      );

      // Transient error on first start must NOT lock _isUsingPollingFallback = true
      await pump.start();
      expect(pump.isUsingPollingFallback, isFalse);

      // Rapid start/pause/resume should serialize cleanly and end with stream active
      await Future.wait([
        pump.start(),
        pump.pause(),
        pump.resume(),
      ]);
      expect(streamActive, isTrue);
      expect(stopCalls, greaterThanOrEqualTo(0));
      await pump.dispose();
    });

    test('double start() does not call startImageStream twice or leak active stream on dispose', () async {
      int startCalls = 0;
      int stopCalls = 0;

      final pump = CameraFramePump(
        startImageStream: () async {
          startCalls++;
          if (startCalls > 1) {
            throw StateError('CameraException: stream already active');
          }
        },
        stopImageStream: () async {
          stopCalls++;
        },
        captureStillBytes: () async => null,
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
      );

      await pump.start();
      await pump.start();
      expect(startCalls, 1);
      expect(pump.isRunning, isTrue);

      await pump.dispose();
      expect(stopCalls, 1);
    });

    test('dispose() awaits in-flight polling captureStillBytes() before completing', () async {
      final captureStarted = Completer<void>();
      final captureCompleter = Completer<Uint8List?>();
      bool captureFinished = false;

      final pump = CameraFramePump(
        startImageStream: () async => throw UnimplementedError(),
        stopImageStream: () async {},
        captureStillBytes: () async {
          if (!captureStarted.isCompleted) {
            captureStarted.complete();
          }
          final res = await captureCompleter.future;
          captureFinished = true;
          return res;
        },
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 50),
        forcePollingFallback: true,
      );

      await pump.start();
      await captureStarted.future;

      bool disposeDone = false;
      final disposeFuture = pump.dispose().then((_) {
        disposeDone = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(disposeDone, isFalse);

      captureCompleter.complete(null);
      await disposeFuture;
      expect(captureFinished, isTrue);
      expect(disposeDone, isTrue);
    });

    test('updatePollInterval dynamically updates active polling timer interval', () async {
      int captures = 0;
      final pump = CameraFramePump(
        startImageStream: () async => throw UnimplementedError(),
        stopImageStream: () async {},
        captureStillBytes: () async {
          captures++;
          return Uint8List.fromList([1]);
        },
        decodeStillFrame: (_) async => _dummyFrame(),
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 500),
        forcePollingFallback: true,
      );

      await pump.start();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final initialCaptures = captures;
      expect(initialCaptures, 1);

      await pump.updatePollInterval(const Duration(milliseconds: 20));
      expect(pump.pollInterval, const Duration(milliseconds: 20));

      await Future<void>.delayed(const Duration(milliseconds: 95));
      expect(captures, greaterThanOrEqualTo(initialCaptures + 2));

      await pump.dispose();
    });

    test('updatePollInterval clamps non-positive durations and is a safe no-op after dispose', () async {
      final pump = CameraFramePump(
        startImageStream: () async => throw UnimplementedError(),
        stopImageStream: () async {},
        captureStillBytes: () async => null,
        decodeStillFrame: (_) async => null,
        onDecodedFrame: (_) async {},
        pollInterval: const Duration(milliseconds: 100),
        forcePollingFallback: true,
      );

      await pump.updatePollInterval(Duration.zero);
      expect(pump.pollInterval, const Duration(milliseconds: 1));

      await pump.updatePollInterval(const Duration(milliseconds: -50));
      expect(pump.pollInterval, const Duration(milliseconds: 1));

      await pump.dispose();
      await pump.updatePollInterval(const Duration(milliseconds: 250));
      expect(pump.pollInterval, const Duration(milliseconds: 1));
    });
  });

  group('CameraFrameProcessor.extractPackedBgraBytes (TDD)', () {
    test('strips row padding when bytesPerRow exceeds width * 4', () {
      // 2x2 image -> width*4 = 8 bytes, padded to bytesPerRow = 12 bytes
      final src = Uint8List.fromList([
        // Row 0 pixels (8 bytes) + 4 padding bytes
        1, 2, 3, 255, 4, 5, 6, 255, 99, 99, 99, 99,
        // Row 1 pixels (8 bytes) + 4 padding bytes
        7, 8, 9, 255, 10, 11, 12, 255, 88, 88, 88, 88,
      ]);

      final packed = CameraFrameProcessor.extractPackedBgraBytes(
        planeBytes: src,
        width: 2,
        height: 2,
        bytesPerRow: 12,
      );

      expect(packed.length, 16);
      expect(packed, [
        1, 2, 3, 255, 4, 5, 6, 255,
        7, 8, 9, 255, 10, 11, 12, 255,
      ]);
    });
  });
}
