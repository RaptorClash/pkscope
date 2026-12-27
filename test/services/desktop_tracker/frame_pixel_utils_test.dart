import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/frame_pixel_utils.dart';

CapturedFrame _bgra(int w, int h, List<int> bytes) => CapturedFrame(
      bytes: Uint8List.fromList(bytes),
      width: w,
      height: h,
      pixelFormat: 'bgra8888',
    );

void main() {
  group('computeFrameBrightnessSummary', () {
    test('handles empty dimensions, unknown format, and short buffers', () {
      expect(computeFrameBrightnessSummary(_bgra(0, 10, [])), 'empty-dims');
      expect(
        computeFrameBrightnessSummary(
          CapturedFrame(bytes: Uint8List(4), width: 2, height: 2, pixelFormat: 'rgba'),
        ),
        'fmt=rgba (4B)',
      );
      expect(
        computeFrameBrightnessSummary(_bgra(2, 2, [0, 0, 0, 255])),
        'short-buf (4/16 B)',
      );
    });

    test('detects ALL_BLACK BGRA8888 frames and summarizes bright frames', () {
      expect(
        computeFrameBrightnessSummary(_bgra(2, 1, [0, 0, 0, 255, 1, 1, 1, 255])),
        contains('ALL_BLACK'),
      );
      final bright = computeFrameBrightnessSummary(
        _bgra(2, 1, [200, 200, 200, 255, 100, 100, 100, 255]),
      );
      expect(bright, contains('avg=150'));
      expect(bright, contains('nonBlack=100%'));
    });

    test('supports NV21 luminance plane', () {
      final nv21 = CapturedFrame(
        bytes: Uint8List.fromList([120, 120, 120, 120, 128, 128]),
        width: 2,
        height: 2,
        pixelFormat: 'nv21',
      );
      final summary = computeFrameBrightnessSummary(nv21);
      expect(summary, contains('avg=120'));
      expect(summary, contains('nonBlack=100%'));
    });
  });

  group('computeFrameFingerprint', () {
    test('is deterministic and sensitive to dimensions and pixel changes', () {
      final a1 = _bgra(2, 1, [10, 20, 30, 255, 40, 50, 60, 255]);
      final a2 = _bgra(2, 1, [10, 20, 30, 255, 40, 50, 60, 255]);
      final b = _bgra(2, 1, [10, 20, 30, 255, 40, 50, 61, 255]);
      final c = _bgra(1, 2, [10, 20, 30, 255, 40, 50, 60, 255]);

      expect(computeFrameFingerprint(a1), computeFrameFingerprint(a2));
      expect(computeFrameFingerprint(a1), isNot(computeFrameFingerprint(b)));
      expect(computeFrameFingerprint(a1), isNot(computeFrameFingerprint(c)));
    });

    test('handles empty and sub-4-byte buffers safely', () {
      expect(computeFrameFingerprint(_bgra(0, 0, [])), isA<int>());
      expect(
        computeFrameFingerprint(_bgra(1, 1, [1, 2, 3])),
        isNot(computeFrameFingerprint(_bgra(1, 1, [1, 2, 4]))),
      );
    });
  });
}
