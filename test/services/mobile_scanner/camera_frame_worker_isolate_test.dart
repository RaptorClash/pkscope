import 'dart:isolate';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/mobile_scanner/camera_frame_worker_isolate.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';

void main() {
  group('CameraFrameWorkerIsolate Tests (TDD & Adversarial)', () {
    tearDown(() async {
      await CameraFrameWorkerIsolate.instance.dispose();
    });

    test('convertToUprightNv21 converts 3-plane YUV420 and 2-plane NV21 via worker isolate', () async {
      final yPlane = Uint8List.fromList([
        10, 11, 12, 20,
        30, 31, 32, 40,
      ]);
      final uPlane = Uint8List.fromList([100, 105]);
      final vPlane = Uint8List.fromList([200, 205]);

      final f3 = await CameraFrameWorkerIsolate.instance.convertToUprightNv21(
        width: 4,
        height: 2,
        formatGroupIndex: ImageFormatGroup.yuv420.index,
        transferablePlanes: [
          TransferableTypedData.fromList([yPlane]),
          TransferableTypedData.fromList([uPlane]),
          TransferableTypedData.fromList([vPlane]),
        ],
        rowStrides: const [4, 2, 2],
        pixelStrides: const [1, 1, 1],
        effectiveRotation: 90,
      );

      expect(f3, isNotNull);
      expect(f3!.pixelFormat, 'nv21');
      expect(f3.width, 2);
      expect(f3.height, 4);
      expect(f3.bytes[0], 30);
      expect(f3.bytes[1], 10);
      expect(f3.bytes[6], 40);
      expect(f3.bytes[7], 20);

      final y2 = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      final vu2 = Uint8List.fromList([210, 110, 220, 120]);
      final f2 = await CameraFrameWorkerIsolate.instance.convertToUprightNv21(
        width: 4,
        height: 2,
        formatGroupIndex: ImageFormatGroup.nv21.index,
        transferablePlanes: [
          TransferableTypedData.fromList([y2]),
          TransferableTypedData.fromList([vu2]),
        ],
        rowStrides: const [4, 4],
        pixelStrides: const [1, 2],
        effectiveRotation: 0,
      );

      expect(f2, isNotNull);
      expect(f2!.pixelFormat, 'nv21');
      expect(f2.width, 4);
      expect(f2.height, 2);
      expect(f2.bytes.sublist(0, 8), y2);
      expect(f2.bytes.sublist(8, 12), vu2);
    });

    test('preprocessNv21Luma boosts Y contrast on worker isolate while keeping UV intact', () async {
      const w = 4;
      const h = 4;
      final bytes = Uint8List(w * h + (w * h ~/ 2));
      for (int i = 0; i < w * h; i++) {
        bytes[i] = i < 8 ? 90 : 140;
      }
      for (int i = w * h; i < bytes.length; i++) {
        bytes[i] = i.isEven ? 201 : 77;
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'nv21',
      );

      final processed = await CameraFrameWorkerIsolate.instance.preprocessNv21Luma(
        frame,
        OcrPreprocessProfile.cameraDisplay,
      );
      expect(processed.pixelFormat, 'nv21');
      expect(processed.bytes[0], lessThan(90));
      expect(processed.bytes[15], greaterThan(140));
      for (int i = w * h; i < bytes.length; i++) {
        expect(processed.bytes[i], bytes[i]);
      }
    });

    test('convertRawPlanesToNv21 respects padded rowStride in 1-plane NV21 frames', () {
      // 4x2 frame stored with rowStride = 6 (2 bytes padding per row)
      // Y plane occupies 6 * 2 = 12 bytes, UV plane occupies 6 * 1 = 6 bytes.
      final p0 = Uint8List.fromList([
        // Y row 0 (4 pixels + 2 padding bytes)
        11, 12, 13, 14, 255, 255,
        // Y row 1 (4 pixels + 2 padding bytes)
        21, 22, 23, 24, 255, 255,
        // UV row 0 (4 bytes VU + 2 padding bytes)
        200, 100, 205, 105, 99, 99,
      ]);

      final frame = CameraFrameWorkerIsolate.convertRawPlanesToNv21(
        width: 4,
        height: 2,
        formatGroup: ImageFormatGroup.nv21,
        planeBytes: [p0],
        rowStrides: const [6],
        pixelStrides: const [1],
        effectiveRotation: 0,
      );

      expect(frame, isNotNull);
      expect(frame!.pixelFormat, 'nv21');
      expect(frame.width, 4);
      expect(frame.height, 2);
      expect(frame.bytes.sublist(0, 8), [11, 12, 13, 14, 21, 22, 23, 24]);
      expect(frame.bytes.sublist(8, 12), [200, 100, 205, 105]);
    });

    test('adversarial: concurrent dispose during spawn/convert never hangs and cleanly respawns afterwards', () async {
      final y = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      final uv = Uint8List.fromList([200, 100, 205, 105]);

      // Start conversion while worker has not spawned yet, and immediately dispose concurrently.
      final pendingConvert = CameraFrameWorkerIsolate.instance.convertToUprightNv21(
        width: 4,
        height: 2,
        formatGroupIndex: ImageFormatGroup.nv21.index,
        transferablePlanes: [
          TransferableTypedData.fromList([y]),
          TransferableTypedData.fromList([uv]),
        ],
        rowStrides: const [4, 4],
        pixelStrides: const [1, 2],
        effectiveRotation: 0,
      );
      final pendingDispose = CameraFrameWorkerIsolate.instance.dispose();

      // Neither may hang or throw.
      await Future.wait([pendingConvert, pendingDispose]).timeout(
        const Duration(seconds: 5),
      );

      // Subsequent call after dispose must respawn a fresh worker and succeed.
      final afterRespawn = await CameraFrameWorkerIsolate.instance
          .convertToUprightNv21(
            width: 4,
            height: 2,
            formatGroupIndex: ImageFormatGroup.nv21.index,
            transferablePlanes: [
              TransferableTypedData.fromList([y]),
              TransferableTypedData.fromList([uv]),
            ],
            rowStrides: const [4, 4],
            pixelStrides: const [1, 2],
            effectiveRotation: 0,
          )
          .timeout(const Duration(seconds: 5));

      expect(afterRespawn, isNotNull);
      expect(afterRespawn!.bytes.sublist(0, 8), y);
    });

    test('adversarial: unexpected worker isolate crash (onExit) resolves cleanly and respawns', () async {
      final y = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      final uv = Uint8List.fromList([200, 100, 205, 105]);

      // Spawn the persistent worker isolate
      final initial = await CameraFrameWorkerIsolate.instance
          .convertToUprightNv21(
            width: 4,
            height: 2,
            formatGroupIndex: ImageFormatGroup.nv21.index,
            transferablePlanes: [
              TransferableTypedData.fromList([y]),
              TransferableTypedData.fromList([uv]),
            ],
            rowStrides: const [4, 4],
            pixelStrides: const [1, 2],
            effectiveRotation: 0,
          )
          .timeout(const Duration(seconds: 5));
      expect(initial, isNotNull);

      // Simulate unexpected isolate termination (e.g. OOM kill) while a request is in flight
      final inFlight = CameraFrameWorkerIsolate.instance.convertToUprightNv21(
        width: 4,
        height: 2,
        formatGroupIndex: ImageFormatGroup.nv21.index,
        transferablePlanes: [
          TransferableTypedData.fromList([y]),
          TransferableTypedData.fromList([uv]),
        ],
        rowStrides: const [4, 4],
        pixelStrides: const [1, 2],
        effectiveRotation: 0,
      );
      CameraFrameWorkerIsolate.instance.killWorkerForTesting();

      // Must never hang (either completes with result before kill or null via onExit/timeout)
      await inFlight.timeout(const Duration(seconds: 5));

      // Allow onExit handler microtask/event-loop delivery before next request
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Subsequent request must respawn a fresh worker isolate and succeed
      final afterCrash = await CameraFrameWorkerIsolate.instance
          .convertToUprightNv21(
            width: 4,
            height: 2,
            formatGroupIndex: ImageFormatGroup.nv21.index,
            transferablePlanes: [
              TransferableTypedData.fromList([y]),
              TransferableTypedData.fromList([uv]),
            ],
            rowStrides: const [4, 4],
            pixelStrides: const [1, 2],
            effectiveRotation: 0,
          )
          .timeout(const Duration(seconds: 5));
      expect(afterCrash, isNotNull);
      expect(afterCrash!.bytes.sublist(0, 8), y);
    });

    test('adversarial: convertRawPlanesToNv21 returns null on short or empty stride lists', () {
      final y = Uint8List(8);
      final u = Uint8List(2);
      final v = Uint8List(2);

      // 3-plane with short rowStrides / pixelStrides
      expect(
        CameraFrameWorkerIsolate.convertRawPlanesToNv21(
          width: 4,
          height: 2,
          formatGroup: ImageFormatGroup.yuv420,
          planeBytes: [y, u, v],
          rowStrides: const [4],
          pixelStrides: const [1],
          effectiveRotation: 0,
        ),
        isNull,
      );

      // 2-plane with short rowStrides
      expect(
        CameraFrameWorkerIsolate.convertRawPlanesToNv21(
          width: 4,
          height: 2,
          formatGroup: ImageFormatGroup.nv21,
          planeBytes: [y, Uint8List(4)],
          rowStrides: const [4],
          pixelStrides: const [1],
          effectiveRotation: 0,
        ),
        isNull,
      );

      // 1-plane BGRA fallback with empty rowStrides
      expect(
        CameraFrameWorkerIsolate.convertRawPlanesToNv21(
          width: 4,
          height: 2,
          formatGroup: ImageFormatGroup.bgra8888,
          planeBytes: [Uint8List(32)],
          rowStrides: const [],
          pixelStrides: const [],
          effectiveRotation: 0,
        ),
        isNull,
      );
    });
  });
}
