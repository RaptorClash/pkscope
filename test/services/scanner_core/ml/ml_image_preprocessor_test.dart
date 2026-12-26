import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_manifest.dart';
import 'package:pkscope/services/scanner_core/ml/ml_image_preprocessor.dart';

void main() {
  const validHash =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  MlFormManifest makeManifest({
    int width = 2,
    int height = 2,
    MlInputLayout layout = MlInputLayout.nchw,
    List<double> mean = const [0.0, 0.0, 0.0],
    List<double> std = const [1.0, 1.0, 1.0],
  }) =>
      MlFormManifest(
        schemaVersion: 1,
        modelVersion: '1.0.0',
        mode: MlModelMode.embedding,
        displayName: 'Test',
        modelFile: 'm.onnx',
        modelSha256: validHash,
        modelBytes: 100,
        embeddingsFile: 'e.bin',
        embeddingsSha256: validHash,
        embeddingsBytes: 100,
        inputWidth: width,
        inputHeight: height,
        inputLayout: layout,
        mean: mean,
        std: std,
        embeddingDim: 4,
      );

  group('MlImagePreprocessor', () {
    test('produces exact NCHW normalized tensor from bgra8888 frame', () {
      // 2x2 solid pixels: R=255, G=128, B=0, A=255 -> BGRA = [0, 128, 255, 255]
      final bytes = Uint8List.fromList([
        0, 128, 255, 255, // (0,0)
        0, 128, 255, 255, // (1,0)
        0, 128, 255, 255, // (0,1)
        0, 128, 255, 255, // (1,1)
      ]);
      final frame = CapturedFrame(
        width: 2,
        height: 2,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );
      final manifest = makeManifest(
        mean: const [0.5, 0.5, 0.5],
        std: const [0.5, 0.5, 0.5],
      );

      final tensor = MlImagePreprocessor.preprocess(
        frame,
        manifest,
        isPreCropped: true,
      );

      expect(tensor, isNotNull);
      expect(tensor!.length, 12); // 3 * 2 * 2
      // R channel (indices 0..3): (1.0 - 0.5) / 0.5 = 1.0
      expect(tensor[0], closeTo(1.0, 1e-4));
      expect(tensor[3], closeTo(1.0, 1e-4));
      // G channel (indices 4..7): ((128/255) - 0.5) / 0.5 ~= 0.0039
      expect(tensor[4], closeTo(((128.0 / 255.0) - 0.5) / 0.5, 1e-4));
      // B channel (indices 8..11): (0.0 - 0.5) / 0.5 = -1.0
      expect(tensor[8], closeTo(-1.0, 1e-4));
    });

    test('produces exact NHWC tensor from rgba8888 frame', () {
      // 1x1 pixel: R=255, G=0, B=127, A=255
      final frame = CapturedFrame(
        width: 1,
        height: 1,
        bytes: Uint8List.fromList([255, 0, 127, 255]),
        pixelFormat: 'rgba8888',
      );
      final tensor = MlImagePreprocessor.preprocess(
        frame,
        makeManifest(width: 2, height: 2, layout: MlInputLayout.nhwc),
        isPreCropped: true,
      );

      expect(tensor, isNotNull);
      expect(tensor!.length, 12);
      // Pixel 0: [R, G, B]
      expect(tensor[0], closeTo(1.0, 1e-4));
      expect(tensor[1], closeTo(0.0, 1e-4));
      expect(tensor[2], closeTo(127.0 / 255.0, 1e-4));
    });

    test('returns null for empty, corrupt, or unsupported pixelFormat frames',
        () {
      final manifest = makeManifest();
      expect(
        MlImagePreprocessor.preprocess(
          const CapturedFrame(
            width: 0,
            height: 2,
            bytes: [],
            pixelFormat: 'bgra8888',
          ),
          manifest,
        ),
        isNull,
      );
      expect(
        MlImagePreprocessor.preprocess(
          const CapturedFrame(
            width: 2,
            height: 2,
            bytes: [0, 0, 0],
            pixelFormat: 'bgra8888',
          ),
          manifest,
        ),
        isNull,
      );
      expect(
        MlImagePreprocessor.preprocess(
          const CapturedFrame(
            width: 2,
            height: 2,
            bytes: [0, 0, 0, 0],
            pixelFormat: 'png',
          ),
          manifest,
        ),
        isNull,
      );
    });
  });
}
