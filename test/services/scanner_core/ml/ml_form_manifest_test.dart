import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_manifest.dart';

void main() {
  const validModelHash =
      'a3f1b2c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f80';
  const validEmbHash =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  const validLabelsHash =
      'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

  Map<String, dynamic> validEmbeddingJson() => {
        'schemaVersion': 1,
        'modelVersion': '2026.12.1',
        'mode': 'embedding',
        'displayName': 'MobileNetV3-Small',
        'modelFile': 'form_mobilenetv3_small.onnx',
        'modelSha256': validModelHash,
        'modelBytes': 3200000,
        'embeddingsFile': 'form_embeddings.bin',
        'embeddingsSha256': validEmbHash,
        'embeddingsBytes': 1800000,
        'inputWidth': 224,
        'inputHeight': 224,
        'inputLayout': 'nchw',
        'mean': [0.485, 0.456, 0.406],
        'std': [0.229, 0.224, 0.225],
        'embeddingDim': 576,
      };

  Map<String, dynamic> validClassifierJson() => {
        'schemaVersion': 1,
        'modelVersion': '2027.01.0',
        'mode': 'classifier',
        'displayName': 'Custom Pokémon Classifier',
        'modelFile': 'custom_classifier.onnx',
        'modelSha256': validModelHash,
        'modelBytes': 12000000,
        'labelsFile': 'labels.json',
        'labelsSha256': validLabelsHash,
        'inputWidth': 160,
        'inputHeight': 160,
        'inputLayout': 'nhwc',
        'mean': [0.5, 0.5, 0.5],
        'std': [0.5, 0.5, 0.5],
      };

  group('MlFormManifest', () {
    test('parses and round-trips valid embedding manifest', () {
      final manifest = MlFormManifest.fromJson(validEmbeddingJson());

      expect(manifest.schemaVersion, 1);
      expect(manifest.modelVersion, '2026.12.1');
      expect(manifest.mode, MlModelMode.embedding);
      expect(manifest.modelFile, 'form_mobilenetv3_small.onnx');
      expect(manifest.embeddingsFile, 'form_embeddings.bin');
      expect(manifest.inputLayout, MlInputLayout.nchw);
      expect(manifest.embeddingDim, 576);
      expect(manifest.totalBytes, 5000000);

      final roundTripped = MlFormManifest.fromJson(manifest.toJson());
      expect(roundTripped.modelVersion, manifest.modelVersion);
      expect(roundTripped.mode, manifest.mode);
      expect(roundTripped.modelSha256, manifest.modelSha256);
      expect(roundTripped.embeddingsSha256, manifest.embeddingsSha256);
    });

    test('parses valid classifier manifest', () {
      final manifest = MlFormManifest.fromJson(validClassifierJson());

      expect(manifest.mode, MlModelMode.classifier);
      expect(manifest.labelsFile, 'labels.json');
      expect(manifest.labelsSha256, validLabelsHash);
      expect(manifest.inputLayout, MlInputLayout.nhwc);
      expect(manifest.inputWidth, 160);
      expect(manifest.inputHeight, 160);
      expect(manifest.totalBytes, 12000000);
    });

    test('rejects unsupported schemaVersion', () {
      final json = validEmbeddingJson()..['schemaVersion'] = 2;
      expect(() => MlFormManifest.fromJson(json), throwsFormatException);
    });

    test('rejects missing mode-specific files', () {
      final missingEmb = validEmbeddingJson()..remove('embeddingsFile');
      expect(() => MlFormManifest.fromJson(missingEmb), throwsFormatException);

      final missingLabels = validClassifierJson()..remove('labelsFile');
      expect(
        () => MlFormManifest.fromJson(missingLabels),
        throwsFormatException,
      );
    });

    test('rejects path traversal and absolute file paths', () {
      for (final badPath in [
        '../evil.onnx',
        'sub/model.onnx',
        r'sub\model.onnx',
        '/etc/passwd',
        r'C:\Windows\system32\cmd.exe',
        '',
        '  ',
      ]) {
        final json = validEmbeddingJson()..['modelFile'] = badPath;
        expect(
          () => MlFormManifest.fromJson(json),
          throwsFormatException,
          reason: 'Expected rejection for "$badPath"',
        );
      }

      final badEmb = validEmbeddingJson()..['embeddingsFile'] = '../emb.bin';
      expect(() => MlFormManifest.fromJson(badEmb), throwsFormatException);

      final badLabels = validClassifierJson()..['labelsFile'] = 'a/labels.json';
      expect(() => MlFormManifest.fromJson(badLabels), throwsFormatException);
    });

    test('rejects invalid SHA-256 hex strings', () {
      for (final badHash in [
        '',
        'abc123',
        '${validModelHash.substring(0, 63)}z',
        '${validModelHash}aa',
      ]) {
        final json = validEmbeddingJson()..['modelSha256'] = badHash;
        expect(
          () => MlFormManifest.fromJson(json),
          throwsFormatException,
          reason: 'Expected rejection for SHA-256 "$badHash"',
        );
      }
    });

    test('rejects invalid dimensions, bytes, mean, and std', () {
      expect(
        () => MlFormManifest.fromJson(validEmbeddingJson()..['modelBytes'] = 0),
        throwsFormatException,
      );
      expect(
        () =>
            MlFormManifest.fromJson(validEmbeddingJson()..['inputWidth'] = -1),
        throwsFormatException,
      );
      expect(
        () =>
            MlFormManifest.fromJson(validEmbeddingJson()..['mean'] = [0.5, 0.5]),
        throwsFormatException,
      );
      expect(
        () => MlFormManifest.fromJson(
          validEmbeddingJson()..['std'] = [0.2, 0.0, 0.2],
        ),
        throwsFormatException,
      );
      expect(
        () =>
            MlFormManifest.fromJson(validEmbeddingJson()..['embeddingDim'] = 0),
        throwsFormatException,
      );
    });
  });
}
