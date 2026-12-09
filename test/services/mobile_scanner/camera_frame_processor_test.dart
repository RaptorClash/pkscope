import 'dart:typed_data';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/mobile_scanner/camera_frame_processor.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/scanner_core/media/frame_transition_detector.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';

void main() {
  group('CameraFrameProcessor Tests (TDD & Adversarial)', () {
    test('strict ROI crop excludes all pixels outside NormalizedScanRect', () {
      // Create a 10x10 BGRA frame where left half is pure black (0) and right half is white (255)
      const w = 10;
      const h = 10;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          final val = x >= 5 ? 255 : 0;
          bytes[off] = val;
          bytes[off + 1] = val;
          bytes[off + 2] = val;
          bytes[off + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      final rightOnly = NormalizedScanRect(
        id: 'right',
        role: CameraZoneRole.scan,
        left: 0.5,
        top: 0.0,
        width: 0.5,
        height: 1.0,
        colorHex: 0xFF10B981,
        label: 'Right',
      );

      final cropped = CameraFrameProcessor.cropFrameToNormalizedRect(frame, rightOnly);
      expect(cropped, isNotNull);
      expect(cropped!.width, 5);
      expect(cropped.height, 10);
      // Every cropped pixel must be white (255), zero black pixels leaked from outside
      for (int i = 0; i < cropped.bytes.length; i += 4) {
        expect(cropped.bytes[i], 255);
        expect(cropped.bytes[i + 1], 255);
        expect(cropped.bytes[i + 2], 255);
      }
    });

    test('converts YUV420 planes to BGRA8888 and rotates 90 degrees accurately', () {
      // 4x2 frame in YUV420: top row bright (Y=235), bottom row dark (Y=16)
      const width = 4;
      const height = 2;
      final yPlane = Uint8List.fromList([
        235, 235, 235, 235,
        16, 16, 16, 16,
      ]);
      final uPlane = Uint8List.fromList([128, 128]);
      final vPlane = Uint8List.fromList([128, 128]);

      final frame = CameraFrameProcessor.convertYuv420ToBgraFrame(
        width: width,
        height: height,
        yBytes: yPlane,
        uBytes: uPlane,
        vBytes: vPlane,
        yRowStride: 4,
        uvRowStride: 2,
        uvPixelStride: 1,
        sensorOrientation: 90,
      );

      expect(frame, isNotNull);
      // 90 deg rotation swaps 4x2 -> 2x4
      expect(frame!.width, 2);
      expect(frame.height, 4);
      expect(frame.pixelFormat, 'bgra8888');
      expect(frame.bytes.length, 2 * 4 * 4);
    });

    test('maps widget rect to normalized frame coordinates under BoxFit.cover', () {
      // Frame is 1600x900 (16:9 landscape), Widget preview is 400x400 (1:1 square)
      // Under BoxFit.cover, height fits 400 -> scaled width = 400 * (16/9) = 711.11
      // Center of widget (0..400, 0..400) corresponds to middle horizontal slice of frame
      final mapped = CameraFrameProcessor.mapWidgetRectToNormalized(
        widgetRect: const Rect.fromLTWH(0, 0, 400, 400),
        widgetSize: const Size(400, 400),
        frameSize: const Size(1600, 900),
        fit: BoxFit.cover,
      );

      expect(mapped.top, closeTo(0.0, 0.01));
      expect(mapped.height, closeTo(1.0, 0.01));
      expect(mapped.left, greaterThan(0.2));
      expect(mapped.width, closeTo(900 / 1600, 0.02));
    });

    test('applyPreprocessProfile enhances low-contrast cameraDisplay frames safely', () {
      final bytes = Uint8List(4 * 4 * 4);
      for (int i = 0; i < 16; i++) {
        final v = i < 8 ? 90 : 140;
        bytes[i * 4] = v;
        bytes[i * 4 + 1] = v;
        bytes[i * 4 + 2] = v;
        bytes[i * 4 + 3] = 255;
      }
      final frame = CapturedFrame(
        width: 4,
        height: 4,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      final enhanced = CameraFrameProcessor.applyPreprocessProfile(
        frame,
        OcrPreprocessProfile.cameraDisplay,
      );
      expect(enhanced.width, 4);
      expect(enhanced.height, 4);
      // Contrast stretch should separate darks (<90) and brights (>140)
      expect(enhanced.bytes[0], lessThan(90));
      expect(enhanced.bytes[15 * 4], greaterThan(140));
    });

    test('handles zero/empty frames gracefully without throwing', () {
      final empty = CapturedFrame(
        width: 0,
        height: 0,
        bytes: Uint8List(0),
        pixelFormat: 'bgra8888',
      );
      final rect = NormalizedScanRect(
        id: 'a',
        role: CameraZoneRole.scan,
        left: 0,
        top: 0,
        width: 1,
        height: 1,
        colorHex: 0xFF10B981,
        label: 'A',
      );
      expect(CameraFrameProcessor.cropFrameToNormalizedRect(empty, rect), isNull);
      expect(
        CameraFrameProcessor.applyPreprocessProfile(
          empty,
          OcrPreprocessProfile.cameraDisplay,
        ).bytes,
        isEmpty,
      );
    });

    test('bgraToEvenAlignedNv21 safely aligns odd dimensions without truncating chroma', () {
      const w = 101;
      const h = 51;
      final bgra = Uint8List(w * h * 4);
      for (int i = 0; i < bgra.length; i += 4) {
        bgra[i] = 80;
        bgra[i + 1] = 160;
        bgra[i + 2] = 220;
        bgra[i + 3] = 255;
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bgra,
        pixelFormat: 'bgra8888',
      );

      final aligned = CameraFrameProcessor.bgraToEvenAlignedNv21(frame);
      expect(aligned.width.isEven, isTrue);
      expect(aligned.height.isEven, isTrue);
      expect(aligned.width, greaterThanOrEqualTo(100));
      expect(aligned.height, greaterThanOrEqualTo(50));
      expect(
        aligned.bytes.length,
        aligned.width * aligned.height + (aligned.width * aligned.height ~/ 2),
      );
    });

    test('convertTwoPlaneYuvToBgraFrame decodes 2-plane NV21/NV12 frames and rotates accurately', () {
      const width = 4;
      const height = 2;
      final yPlane = Uint8List.fromList([
        235, 235, 235, 235,
        16, 16, 16, 16,
      ]);
      // Interleaved VU (NV21) for 2x1 chroma blocks -> 4 bytes
      final vuPlane = Uint8List.fromList([128, 128, 128, 128]);

      final frame = CameraFrameProcessor.convertTwoPlaneYuvToBgraFrame(
        width: width,
        height: height,
        yBytes: yPlane,
        uvBytes: vuPlane,
        yRowStride: 4,
        uvRowStride: 4,
        isNv21Order: true,
        sensorOrientation: 90,
      );

      expect(frame, isNotNull);
      expect(frame!.width, 2);
      expect(frame.height, 4);
      expect(frame.pixelFormat, 'bgra8888');
      expect(frame.bytes.length, 2 * 4 * 4);
    });

    test('resolveEffectiveRotationDegrees accounts for device orientation and lens direction', () {
      // Back camera with sensorOrientation 90:
      // PortraitUp (0 deg) -> 90 deg rotation needed
      expect(
        CameraFrameProcessor.resolveEffectiveRotationDegrees(
          sensorOrientation: 90,
          deviceRotationDegrees: 0,
          isFrontCamera: false,
        ),
        90,
      );
      // LandscapeLeft (90 deg CCW / deviceOrientation.landscapeLeft) -> 0 deg rotation needed
      expect(
        CameraFrameProcessor.resolveEffectiveRotationDegrees(
          sensorOrientation: 90,
          deviceRotationDegrees: 90,
          isFrontCamera: false,
        ),
        0,
      );
      // LandscapeRight (270 deg) -> 180 deg rotation needed
      expect(
        CameraFrameProcessor.resolveEffectiveRotationDegrees(
          sensorOrientation: 90,
          deviceRotationDegrees: 270,
          isFrontCamera: false,
        ),
        180,
      );
      // Front camera sensorOrientation 270 in PortraitUp -> 270 deg
      expect(
        CameraFrameProcessor.resolveEffectiveRotationDegrees(
          sensorOrientation: 270,
          deviceRotationDegrees: 0,
          isFrontCamera: true,
        ),
        270,
      );
    });

    test('convertYuv420ToUprightNv21Frame rotates 0/90/180/270 accurately without BGRA conversion', () {
      // 4x2 YUV420 frame with distinct corner Y values:
      // top-left=10, top-right=20, bottom-left=30, bottom-right=40
      const width = 4;
      const height = 2;
      final yPlane = Uint8List.fromList([
        10, 11, 12, 20,
        30, 31, 32, 40,
      ]);
      final uPlane = Uint8List.fromList([100, 105]);
      final vPlane = Uint8List.fromList([200, 205]);

      // 0 degrees
      final f0 = CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
        width: width,
        height: height,
        yBytes: yPlane,
        uBytes: uPlane,
        vBytes: vPlane,
        yRowStride: 4,
        uvRowStride: 2,
        uvPixelStride: 1,
        sensorOrientation: 0,
      );
      expect(f0, isNotNull);
      expect(f0!.width, 4);
      expect(f0.height, 2);
      expect(f0.pixelFormat, 'nv21');
      expect(f0.bytes.length, 4 * 2 + 4);
      expect(f0.bytes[0], 10);
      expect(f0.bytes[3], 20);
      expect(f0.bytes[4], 30);
      expect(f0.bytes[7], 40);
      // VU order check in UV plane
      expect(f0.bytes[8], 200);
      expect(f0.bytes[9], 100);

      // 90 degrees CW (4x2 -> 2x4):
      // dx = srcH - 1 - sy, dy = sx =>
      // (0,0) gets src (sx=0, sy=1) = 30; (1,0) gets src (0,0) = 10;
      // (0,3) gets src (3,1) = 40; (1,3) gets src (3,0) = 20
      final f90 = CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
        width: width,
        height: height,
        yBytes: yPlane,
        uBytes: uPlane,
        vBytes: vPlane,
        yRowStride: 4,
        uvRowStride: 2,
        uvPixelStride: 1,
        sensorOrientation: 90,
      );
      expect(f90, isNotNull);
      expect(f90!.width, 2);
      expect(f90.height, 4);
      expect(f90.pixelFormat, 'nv21');
      expect(f90.bytes.length, 2 * 4 + 4);
      expect(f90.bytes[0], 30);
      expect(f90.bytes[1], 10);
      expect(f90.bytes[3 * 2 + 0], 40);
      expect(f90.bytes[3 * 2 + 1], 20);

      // 180 degrees (4x2 -> 4x2): (0,0) gets 40, (3,1) gets 10
      final f180 = CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
        width: width,
        height: height,
        yBytes: yPlane,
        uBytes: uPlane,
        vBytes: vPlane,
        yRowStride: 4,
        uvRowStride: 2,
        uvPixelStride: 1,
        sensorOrientation: 180,
      );
      expect(f180, isNotNull);
      expect(f180!.bytes[0], 40);
      expect(f180.bytes[7], 10);

      // 270 degrees CW (4x2 -> 2x4):
      // dx = sy, dy = srcW - 1 - sx =>
      // (0,0) gets src (3,0) = 20; (1,0) gets src (3,1) = 40;
      // (0,3) gets src (0,0) = 10; (1,3) gets src (0,1) = 30
      final f270 = CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
        width: width,
        height: height,
        yBytes: yPlane,
        uBytes: uPlane,
        vBytes: vPlane,
        yRowStride: 4,
        uvRowStride: 2,
        uvPixelStride: 1,
        sensorOrientation: 270,
      );
      expect(f270, isNotNull);
      expect(f270!.width, 2);
      expect(f270.height, 4);
      expect(f270.bytes[0], 20);
      expect(f270.bytes[1], 40);
      expect(f270.bytes[3 * 2 + 0], 10);
      expect(f270.bytes[3 * 2 + 1], 30);
    });

    test('convertYuv420ToUprightNv21Frame handles odd dimensions and empty inputs safely', () {
      expect(
        CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
          width: 0,
          height: 4,
          yBytes: Uint8List(0),
          uBytes: Uint8List(0),
          vBytes: Uint8List(0),
          yRowStride: 0,
          uvRowStride: 0,
          uvPixelStride: 1,
        ),
        isNull,
      );

      final odd = CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
        width: 5,
        height: 3,
        yBytes: Uint8List(15),
        uBytes: Uint8List(6),
        vBytes: Uint8List(6),
        yRowStride: 5,
        uvRowStride: 3,
        uvPixelStride: 1,
        sensorOrientation: 90,
      );
      expect(odd, isNotNull);
      expect(odd!.width.isEven, isTrue);
      expect(odd.height.isEven, isTrue);
      expect(odd.bytes.length, odd.width * odd.height + (odd.width * odd.height ~/ 2));
    });

    test('convertTwoPlaneYuvToUprightNv21Frame preserves NV21 order and converts NV12 to NV21', () {
      const w = 4;
      const h = 2;
      final y = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      // Input in NV12 order: [U0, V0, U1, V1]
      final uvNv12 = Uint8List.fromList([110, 210, 120, 220]);

      final f0 = CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
        width: w,
        height: h,
        yBytes: y,
        uvBytes: uvNv12,
        yRowStride: 4,
        uvRowStride: 4,
        isNv21Order: false,
        sensorOrientation: 0,
      );
      expect(f0, isNotNull);
      expect(f0!.pixelFormat, 'nv21');
      expect(f0.bytes[8], 210); // V0
      expect(f0.bytes[9], 110); // U0
      expect(f0.bytes[10], 220); // V1
      expect(f0.bytes[11], 120); // U1

      // NV21 0-deg fast path
      final vuNv21 = Uint8List.fromList([210, 110, 220, 120]);
      final fast = CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
        width: w,
        height: h,
        yBytes: y,
        uvBytes: vuNv21,
        yRowStride: 4,
        uvRowStride: 4,
        isNv21Order: true,
        sensorOrientation: 0,
      );
      expect(fast, isNotNull);
      expect(fast!.bytes.sublist(0, 8), y);
      expect(fast.bytes.sublist(8, 12), vuNv21);

      // 90 deg rotation swaps 4x2 -> 2x4
      final rot90 = CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
        width: w,
        height: h,
        yBytes: y,
        uvBytes: vuNv21,
        yRowStride: 4,
        uvRowStride: 4,
        isNv21Order: true,
        sensorOrientation: 90,
      );
      expect(rot90, isNotNull);
      expect(rot90!.width, 2);
      expect(rot90.height, 4);
      expect(rot90.bytes[0], 50);
      expect(rot90.bytes[1], 10);
    });

    test('cropFrameToNormalizedRect crops nv21 frames on even boundaries without leaks', () {
      const w = 8;
      const h = 8;
      final bytes = Uint8List(w * h + (w * h ~/ 2));
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          bytes[y * w + x] = x >= 4 ? 220 : 20;
        }
      }
      for (int i = w * h; i < bytes.length; i++) {
        bytes[i] = 128;
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'nv21',
      );

      final rightHalf = NormalizedScanRect(
        id: 'right_nv21',
        role: CameraZoneRole.scan,
        left: 0.5,
        top: 0.0,
        width: 0.5,
        height: 1.0,
        colorHex: 0xFF10B981,
        label: 'Right',
      );
      final cropped = CameraFrameProcessor.cropFrameToNormalizedRect(frame, rightHalf);
      expect(cropped, isNotNull);
      expect(cropped!.pixelFormat, 'nv21');
      expect(cropped.width, 4);
      expect(cropped.height, 8);
      expect(cropped.width.isEven, isTrue);
      expect(cropped.height.isEven, isTrue);
      expect(cropped.bytes.length, 4 * 8 + 16);
      for (int i = 0; i < 4 * 8; i++) {
        expect(cropped.bytes[i], 220);
      }

      // Edge/tiny ROI clamps cleanly to >= 2x2
      final tinyEdge = NormalizedScanRect(
        id: 'tiny',
        role: CameraZoneRole.scan,
        left: 0.99,
        top: 0.99,
        width: 0.01,
        height: 0.01,
        colorHex: 0xFF10B981,
        label: 'Tiny',
      );
      final tinyCropped = CameraFrameProcessor.cropFrameToNormalizedRect(frame, tinyEdge);
      expect(tinyCropped, isNotNull);
      expect(tinyCropped!.width, 2);
      expect(tinyCropped.height, 2);
      expect(tinyCropped.bytes.length, 6);
    });

    test('applyPreprocessProfile stretches nv21 Y-plane contrast while keeping UV untouched', () {
      const w = 4;
      const h = 4;
      final bytes = Uint8List(w * h + (w * h ~/ 2));
      for (int i = 0; i < w * h; i++) {
        bytes[i] = i < 8 ? 90 : 140;
      }
      for (int i = w * h; i < bytes.length; i++) {
        bytes[i] = (i.isEven) ? 201 : 77;
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'nv21',
      );

      // Standard returns unchanged
      final std = CameraFrameProcessor.applyPreprocessProfile(
        frame,
        OcrPreprocessProfile.standard,
      );
      expect(std.bytes[0], 90);

      // cameraDisplay stretches Y and preserves UV
      final cam = CameraFrameProcessor.applyPreprocessProfile(
        frame,
        OcrPreprocessProfile.cameraDisplay,
      );
      expect(cam.pixelFormat, 'nv21');
      expect(cam.bytes[0], lessThan(90));
      expect(cam.bytes[15], greaterThan(140));
      for (int i = w * h; i < bytes.length; i++) {
        expect(cam.bytes[i], bytes[i]);
      }

      // Flat Y frame is a safe no-op
      final flatBytes = Uint8List(w * h + (w * h ~/ 2))..fillRange(0, w * h, 128);
      final flatFrame = CapturedFrame(
        width: w,
        height: h,
        bytes: flatBytes,
        pixelFormat: 'nv21',
      );
      final flatRes = CameraFrameProcessor.applyPreprocessProfile(
        flatFrame,
        OcrPreprocessProfile.pixelArtDs,
      );
      expect(flatRes.bytes[0], 128);
    });

    test('FrameTransitionDetector and computeFrameBrightnessSummary support nv21 frames', () {
      const w = 8;
      const h = 8;
      final blackNv21 = Uint8List(w * h + (w * h ~/ 2));
      for (int i = w * h; i < blackNv21.length; i++) {
        blackNv21[i] = 128;
      }
      final blackFrame = CapturedFrame(
        width: w,
        height: h,
        bytes: blackNv21,
        pixelFormat: 'nv21',
      );
      final blackLuma = FrameTransitionDetector.sampleFrameLuminance(blackFrame);
      expect(blackLuma, isNotNull);
      expect(blackLuma!.avgLuma, 0.0);
      expect(blackLuma.stdDev, 0.0);
      expect(computeFrameBrightnessSummary(blackFrame), contains('ALL_BLACK'));

      final brightNv21 = Uint8List(w * h + (w * h ~/ 2));
      brightNv21.fillRange(0, w * h, 128);
      final brightFrame = CapturedFrame(
        width: w,
        height: h,
        bytes: brightNv21,
        pixelFormat: 'nv21',
      );
      final brightLuma = FrameTransitionDetector.sampleFrameLuminance(brightFrame);
      expect(brightLuma, isNotNull);
      expect(brightLuma!.avgLuma, 128.0);
      expect(computeFrameBrightnessSummary(brightFrame), contains('avg=128'));
    });

    test('adversarial: cropFrameToNormalizedRect returns null for odd nv21 dimensions', () {
      final scanRect = NormalizedScanRect(
        id: 'scan',
        role: CameraZoneRole.scan,
        left: 0.0,
        top: 0.0,
        width: 1.0,
        height: 1.0,
        colorHex: 0xFF10B981,
        label: 'Full',
      );

      final oddWidth = CapturedFrame(
        width: 5,
        height: 4,
        bytes: Uint8List(5 * 4 + 10),
        pixelFormat: 'nv21',
      );
      expect(
        CameraFrameProcessor.cropFrameToNormalizedRect(oddWidth, scanRect),
        isNull,
      );

      final oddHeight = CapturedFrame(
        width: 4,
        height: 5,
        bytes: Uint8List(4 * 5 + 10),
        pixelFormat: 'nv21',
      );
      expect(
        CameraFrameProcessor.cropFrameToNormalizedRect(oddHeight, scanRect),
        isNull,
      );
    });

    test('adversarial: nv21 converters reject non-positive row/pixel strides safely', () {
      final y = Uint8List(8);
      final u = Uint8List(2);
      final v = Uint8List(2);
      final uv = Uint8List(4);

      expect(
        CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
          width: 4,
          height: 2,
          yBytes: y,
          uBytes: u,
          vBytes: v,
          yRowStride: 0,
          uvRowStride: 2,
          uvPixelStride: 1,
        ),
        isNull,
      );
      expect(
        CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
          width: 4,
          height: 2,
          yBytes: y,
          uBytes: u,
          vBytes: v,
          yRowStride: 4,
          uvRowStride: -1,
          uvPixelStride: 1,
        ),
        isNull,
      );
      expect(
        CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
          width: 4,
          height: 2,
          yBytes: y,
          uBytes: u,
          vBytes: v,
          yRowStride: 4,
          uvRowStride: 2,
          uvPixelStride: 0,
        ),
        isNull,
      );

      expect(
        CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
          width: 4,
          height: 2,
          yBytes: y,
          uvBytes: uv,
          yRowStride: 0,
          uvRowStride: 4,
        ),
        isNull,
      );
      expect(
        CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
          width: 4,
          height: 2,
          yBytes: y,
          uvBytes: uv,
          yRowStride: 4,
          uvRowStride: -2,
        ),
        isNull,
      );
    });
  });
}
