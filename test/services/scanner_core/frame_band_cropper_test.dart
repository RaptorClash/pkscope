import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/scanner_core/media/frame_band_cropper.dart';

void main() {
  group('FrameBandCropper Tests (TDD)', () {
    test('crops BGRA8888 frame into overlapping vertical top/bottom bands', () {
      const w = 100;
      const h = 80;
      final bytes = Uint8List(w * h * 4);
      // Mark top half blue=10, bottom half blue=220
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = y < 40 ? 10 : 220;
          bytes[off + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );
      final bands = FrameBandCropper.splitZoneBBands(frame);

      expect(bands.length, greaterThanOrEqualTo(2));
      expect(bands[0].width, w);
      expect(bands[0].height, greaterThan(40));
      // Top band starts at y=0 (pixel 0 == 10)
      expect(bands[0].bytes[0], 10);
      // Bottom band ends at y=h-1 (last row == 220)
      final lastBand = bands[1];
      final lastPixelOff = (lastBand.height - 1) * lastBand.width * 4;
      expect(lastBand.bytes[lastPixelOff], 220);
    });

    test('adds horizontal left/right bands when frame aspect ratio is wide', () {
      const w = 240;
      const h = 80;
      final bytes = Uint8List(w * h * 4);
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      final bands = FrameBandCropper.splitZoneBBands(frame);
      // Expect vertical (2) + horizontal (2) = 4 bands
      expect(bands, hasLength(4));
      expect(bands[2].width, greaterThan(120));
      expect(bands[2].height, h);
    });

    test('invertLuminanceBgra inverts light-on-dark HUD frames and skips invalid buffers safely', () {
      final frame = CapturedFrame(
        width: 2,
        height: 2,
        pixelFormat: 'bgra8888',
        bytes: Uint8List.fromList([
          10, 20, 30, 255,
          200, 210, 220, 255,
          0, 0, 0, 255,
          255, 255, 255, 255,
        ]),
      );
      final inverted = FrameBandCropper.invertLuminanceBgra(frame);
      expect(inverted, isNotNull);
      expect(inverted!.bytes[0], 245);
      expect(inverted.bytes[1], 235);
      expect(inverted.bytes[2], 225);
      expect(inverted.bytes[3], 255);
      expect(inverted.bytes[4], 55);

      const tiny = CapturedFrame(width: 10, height: 10, bytes: [1, 2, 3]);
      expect(FrameBandCropper.splitZoneBBands(tiny), isEmpty);
      expect(FrameBandCropper.invertLuminanceBgra(tiny), isNull);
    });

    test('cropRectBgra extracts exact sub-rectangle and clamps out-of-bounds cleanly', () {
      const w = 6;
      const h = 4;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = x * 10 + y; // B encodes (x, y)
          bytes[off + 1] = y * 20;
          bytes[off + 2] = x * 30;
          bytes[off + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
        captureMethod: 'printwindow_pw2',
      );

      final cropped = FrameBandCropper.cropRectBgra(
        frame,
        x: 2,
        y: 1,
        width: 3,
        height: 2,
      );
      expect(cropped, isNotNull);
      expect(cropped!.width, 3);
      expect(cropped.height, 2);
      expect(cropped.captureMethod, 'printwindow_pw2');
      // Top-left pixel (2, 1) -> B = 21
      expect(cropped.bytes[0], 21);
      // Bottom-right pixel (4, 2) -> B = 42
      const lastOff = ((2 - 1) * 3 + (3 - 1)) * 4;
      expect(cropped.bytes[lastOff], 42);

      // Boundary clamping: negative/oversized rect clamps safely inside source frame
      final clamped = FrameBandCropper.cropRectBgra(
        frame,
        x: 4,
        y: 2,
        width: 10,
        height: 10,
      );
      expect(clamped, isNotNull);
      expect(clamped!.width, 2);
      expect(clamped.height, 2);
      expect(clamped.bytes[0], 42);

      // Invalid / empty dimensions or non-bgra format return null
      expect(FrameBandCropper.cropRectBgra(frame, x: 0, y: 0, width: 0, height: 2), isNull);
      expect(FrameBandCropper.cropRectBgra(frame, x: 0, y: 0, width: 2, height: 0), isNull);
      expect(
        FrameBandCropper.cropRectBgra(
          const CapturedFrame(width: 4, height: 4, bytes: [1, 2], pixelFormat: 'bgra8888'),
          x: 0,
          y: 0,
          width: 2,
          height: 2,
        ),
        isNull,
      );
    });

    test('extractDimmedHudBgra isolates neutral-grey dimmed glyph fills onto white background', () async {
      const w = 64;
      const h = 48;
      final bytes = Uint8List(w * h * 4);
      // Fill top half with sky RGB(60, 160, 220), bottom half with grass RGB(40, 150, 50)
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          if (y < h ~/ 2) {
            bytes[off] = 220; // B
            bytes[off + 1] = 160; // G
            bytes[off + 2] = 60; // R
          } else {
            bytes[off] = 50; // B
            bytes[off + 1] = 150; // G
            bytes[off + 2] = 40; // R
          }
          bytes[off + 3] = 255;
        }
      }
      // Black outline block RGB(10, 10, 10)
      for (int y = 8; y < 14; y++) {
        for (int x = 10; x < 30; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 10;
          bytes[off + 1] = 10;
          bytes[off + 2] = 10;
        }
      }
      // Dimmed neutral-grey text pixels RGB(95, 95, 95) (~10% of frame)
      for (int y = 16; y < 24; y++) {
        for (int x = 8; x < 48; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = 95;
          bytes[off + 1] = 95;
          bytes[off + 2] = 95;
        }
      }

      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
        captureMethod: 'test',
      );
      final extracted = FrameBandCropper.extractDimmedHudBgra(frame);
      expect(extracted, isNotNull);
      expect(extracted!.width, w);
      expect(extracted.height, h);
      expect(extracted.pixelFormat, 'bgra8888');
      expect(extracted.captureMethod, 'test');

      // Sky pixel -> pure white
      expect(extracted.bytes[0], 255);
      expect(extracted.bytes[1], 255);
      expect(extracted.bytes[2], 255);
      expect(extracted.bytes[3], 255);

      // Black outline pixel (12, 10) -> pure white
      const outlineOff = (10 * w + 12) * 4;
      expect(extracted.bytes[outlineOff], 255);
      expect(extracted.bytes[outlineOff + 1], 255);
      expect(extracted.bytes[outlineOff + 2], 255);

      // Dimmed grey glyph pixel (16, 20) -> pure black
      const glyphOff = (20 * w + 16) * 4;
      expect(extracted.bytes[glyphOff], 0);
      expect(extracted.bytes[glyphOff + 1], 0);
      expect(extracted.bytes[glyphOff + 2], 0);
      expect(extracted.bytes[glyphOff + 3], 255);

      // Async variant matches sync output
      final extractedAsync = await FrameBandCropper.extractDimmedHudBgraAsync(frame);
      expect(extractedAsync, isNotNull);
      expect(extractedAsync!.bytes, extracted.bytes);
    });

    test('extractDimmedHudBgra returns null for invalid, empty, or uniform frames', () {
      expect(
        FrameBandCropper.extractDimmedHudBgra(
          const CapturedFrame(width: 0, height: 0, bytes: [], pixelFormat: 'bgra8888'),
        ),
        isNull,
      );
      expect(
        FrameBandCropper.extractDimmedHudBgra(
          CapturedFrame(width: 10, height: 10, bytes: Uint8List(20), pixelFormat: 'bgra8888'),
        ),
        isNull,
      );
      expect(
        FrameBandCropper.extractDimmedHudBgra(
          CapturedFrame(width: 10, height: 10, bytes: Uint8List(400), pixelFormat: 'nv21'),
        ),
        isNull,
      );

      // All-white uniform frame (< 0.5% matching)
      final allWhite = Uint8List.fromList(List.filled(20 * 20 * 4, 255));
      expect(
        FrameBandCropper.extractDimmedHudBgra(
          CapturedFrame(width: 20, height: 20, bytes: allWhite, pixelFormat: 'bgra8888'),
        ),
        isNull,
      );

      // All-black uniform frame (< 0.5% matching)
      final allBlack = Uint8List(20 * 20 * 4);
      for (int i = 3; i < allBlack.length; i += 4) {
        allBlack[i] = 255;
      }
      expect(
        FrameBandCropper.extractDimmedHudBgra(
          CapturedFrame(width: 20, height: 20, bytes: allBlack, pixelFormat: 'bgra8888'),
        ),
        isNull,
      );

      // All-neutral-grey uniform frame (> 85% matching)
      final allGrey = Uint8List(20 * 20 * 4);
      for (int i = 0; i < allGrey.length; i += 4) {
        allGrey[i] = 100;
        allGrey[i + 1] = 100;
        allGrey[i + 2] = 100;
        allGrey[i + 3] = 255;
      }
      expect(
        FrameBandCropper.extractDimmedHudBgra(
          CapturedFrame(width: 20, height: 20, bytes: allGrey, pixelFormat: 'bgra8888'),
        ),
        isNull,
      );
    });

    test('splitZoneBHorizontalThirds creates 3 overlapping bands for stacked nameplates', () async {
      const w = 100;
      const h = 120;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          bytes[off] = y; // Encode row in B channel
          bytes[off + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: w,
        height: h,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      final thirds = FrameBandCropper.splitZoneBHorizontalThirds(frame);
      expect(thirds, hasLength(3));
      for (final band in thirds) {
        expect(band.width, w);
        expect(band.height, (h * 0.42).round());
      }
      // Band 0 starts at row 0
      expect(thirds[0].bytes[0], 0);
      // Band 1 starts at ~29%
      expect(thirds[1].bytes[0], (h * 0.29).round());
      // Band 2 ends at last row (119)
      final b2 = thirds[2];
      final b2LastRowOff = (b2.height - 1) * b2.width * 4;
      expect(b2.bytes[b2LastRowOff], h - 1);

      // Async variant matches
      final thirdsAsync = await FrameBandCropper.splitZoneBHorizontalThirdsAsync(frame);
      expect(thirdsAsync, hasLength(3));
      expect(thirdsAsync[1].bytes[0], thirds[1].bytes[0]);

      // Adversarial: too short, too narrow, wrong format, truncated buffer
      expect(
        FrameBandCropper.splitZoneBHorizontalThirds(
          CapturedFrame(width: 100, height: 47, bytes: Uint8List(100 * 47 * 4), pixelFormat: 'bgra8888'),
        ),
        isEmpty,
      );
      expect(
        FrameBandCropper.splitZoneBHorizontalThirds(
          CapturedFrame(width: 23, height: 60, bytes: Uint8List(23 * 60 * 4), pixelFormat: 'bgra8888'),
        ),
        isEmpty,
      );
      expect(
        FrameBandCropper.splitZoneBHorizontalThirds(
          CapturedFrame(width: 100, height: 60, bytes: Uint8List(100 * 60 * 4), pixelFormat: 'nv21'),
        ),
        isEmpty,
      );
      expect(
        FrameBandCropper.splitZoneBHorizontalThirds(
          CapturedFrame(width: 100, height: 60, bytes: Uint8List(10), pixelFormat: 'bgra8888'),
        ),
        isEmpty,
      );
    });
  });
}
