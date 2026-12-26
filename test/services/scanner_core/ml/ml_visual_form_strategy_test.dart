import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/scanner_core/engine/form_detection_strategy.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/media/visual_form_color_matcher.dart';
import 'package:pkscope/services/scanner_core/ml/form_embedding_index.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_inference_backend.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_manifest.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_model_manager.dart';
import 'package:pkscope/services/scanner_core/ml/ml_visual_form_strategy.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_persistence_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubBackend implements MlFormInferenceBackend {
  @override
  bool isSupported = true;
  @override
  bool isLoaded = false;

  Float32List? output;
  bool throwOnInference = false;
  int inferenceCalls = 0;

  @override
  Future<void> loadModel(String modelPath, MlFormManifest manifest) async {
    isLoaded = true;
  }

  @override
  Future<Float32List?> runInference(
    Float32List inputTensor,
    List<int> shape,
  ) async {
    inferenceCalls++;
    if (throwOnInference) {
      throw StateError('ONNX runtime error');
    }
    return output;
  }

  @override
  Future<void> dispose() async {
    isLoaded = false;
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('pkscope_ml_strat_');
    MlFormModelManager.overrideRootDir = tempDir;
  });

  tearDown(() async {
    MlFormModelManager.overrideRootDir = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<MlFormModelManager> createReadyManager(_StubBackend backend) async {
    final modelBytes = Uint8List.fromList(utf8.encode('onnx-model'));
    final embBytes = FormEmbeddingIndex(
      embeddingDim: 2,
      prototypes: [
        FormEmbeddingPrototype(
          pokemonId: 25,
          imageId: 25,
          formName: 'normal',
          isShiny: false,
          styleTag: FormPrototypeStyle.sprite2d,
          vector: Float32List.fromList([1.0, 0.0]),
        ),
        FormEmbeddingPrototype(
          pokemonId: 25,
          imageId: 10094,
          formName: 'original-cap',
          isShiny: false,
          styleTag: FormPrototypeStyle.sprite2d,
          vector: Float32List.fromList([0.0, 1.0]),
        ),
      ],
    ).toBytes();
    final manifest = {
      'schemaVersion': 1,
      'modelVersion': '1.0.0',
      'mode': 'embedding',
      'displayName': 'TestNet',
      'modelFile': 'm.onnx',
      'modelSha256': sha256.convert(modelBytes).toString(),
      'modelBytes': modelBytes.length,
      'embeddingsFile': 'e.bin',
      'embeddingsSha256': sha256.convert(embBytes).toString(),
      'embeddingsBytes': embBytes.length,
      'inputWidth': 2,
      'inputHeight': 2,
      'embeddingDim': 2,
    };
    final archive = Archive()
      ..addFile(ArchiveFile.string('ml_form_manifest.json', jsonEncode(manifest)))
      ..addFile(ArchiveFile.bytes('m.onnx', modelBytes))
      ..addFile(ArchiveFile.bytes('e.bin', embBytes));
    final manager = MlFormModelManager(backend: backend);
    await manager.initialize();
    await manager.importFromZipBytes(
      Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    return manager;
  }

  Pokemon pikachu() => Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: const ['field', 'fairy'],
        weight: 60,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            imageId: 25,
            formType: 'default',
            minGen: 1,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'original-cap',
            imageId: 10094,
            formType: 'other',
            minGen: 7,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      );

  CapturedFrame redFrame() {
    // 2x2 saturated red in bgra8888 (val <= 0.96 for HSV chromatic bin 0).
    return CapturedFrame(
      width: 2,
      height: 2,
      bytes: Uint8List.fromList([
        0, 0, 220, 255,
        0, 0, 220, 255,
        0, 0, 220, 255,
        0, 0, 220, 255,
      ]),
      pixelFormat: 'bgra8888',
    );
  }

  VisualFormColorMatcher redNormalMatcher() {
    // Bin 0 is red hue [0..30). Set 'normal' pure red, 'original-cap' pure blue (bin 8).
    final normalHist = List<double>.filled(16, 0.0)..[0] = 1.0;
    final capHist = List<double>.filled(16, 0.0)..[8] = 1.0;
    return VisualFormColorMatcher.fromProfiles({
      25: {
        'normal': normalHist,
        'original-cap': capHist,
      },
    });
  }

  group('MlVisualFormStrategy & ScannerFormResolver priority', () {
    test('defaults to HSV first when preferMlOverColor is false', () async {
      final backend = _StubBackend()
        ..output = Float32List.fromList([0.0, 1.0]); // ML predicts original-cap
      final manager = await createReadyManager(backend);
      final resolver = ScannerFormResolver(
        visualMatcher: redNormalMatcher(),
        mlStrategy: MlVisualFormStrategy(manager),
      );

      final result = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: pikachu(),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
          ),
          frame: redFrame(),
          frameIsPreCropped: true,
          settings: const ScannerSettings(
            enableVisualFormDetection: true,
            enableMlFormDetection: true,
            preferMlOverColor: false,
          ),
        ),
      );

      expect(result, isNotNull);
      expect(result!.source, FormDetectionSource.visualColor);
      expect(backend.inferenceCalls, 0);
    });

    test('runs ML before HSV when preferMlOverColor is true', () async {
      final backend = _StubBackend()
        ..output = Float32List.fromList([0.0, 1.0]); // ML predicts original-cap
      final manager = await createReadyManager(backend);
      final resolver = ScannerFormResolver(
        visualMatcher: redNormalMatcher(),
        mlStrategy: MlVisualFormStrategy(manager),
      );

      final result = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: pikachu(),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
          ),
          frame: redFrame(),
          frameIsPreCropped: true,
          settings: const ScannerSettings(
            enableVisualFormDetection: true,
            enableMlFormDetection: true,
            preferMlOverColor: true,
            mlFormConfidenceThreshold: 0.72,
          ),
        ),
      );

      expect(result, isNotNull);
      expect(result!.source, FormDetectionSource.visualMl);
      expect(result.formName, 'original-cap');
      expect(result.imageId, 10094);
      expect(backend.inferenceCalls, 1);
    });

    test('falls back to HSV when ML is below confidence threshold', () async {
      final backend = _StubBackend()
        ..output = Float32List.fromList([0.70, 0.71]); // ambiguous
      final manager = await createReadyManager(backend);
      final resolver = ScannerFormResolver(
        visualMatcher: redNormalMatcher(),
        mlStrategy: MlVisualFormStrategy(manager),
      );

      final result = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: pikachu(),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
          ),
          frame: redFrame(),
          frameIsPreCropped: true,
          settings: const ScannerSettings(
            enableVisualFormDetection: true,
            enableMlFormDetection: true,
            preferMlOverColor: true,
            mlFormConfidenceThreshold: 0.85,
          ),
        ),
      );

      expect(result, isNotNull);
      expect(result!.source, FormDetectionSource.visualColor);
      expect(backend.inferenceCalls, 1);
    });

    test('prefers synthetic gender when ML resolves base normal form', () async {
      final backend = _StubBackend()
        ..output = Float32List.fromList([1.0, 0.0]); // normal
      final manager = await createReadyManager(backend);
      final resolver = ScannerFormResolver(
        mlStrategy: MlVisualFormStrategy(manager),
      );

      final result = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: pikachu(),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
            gender: 'female',
          ),
          frame: redFrame(),
          frameIsPreCropped: true,
          settings: const ScannerSettings(
            enableMlFormDetection: true,
            preferMlOverColor: true,
          ),
        ),
      );

      expect(result, isNotNull);
      expect(result!.source, FormDetectionSource.ocrGender);
      expect(result.formName, 'female');
    });

    test('skips frame capture when disabled or species not in index', () async {
      final backend = _StubBackend();
      final manager = await createReadyManager(backend);
      final strategy = MlVisualFormStrategy(manager);
      int captureCalls = 0;

      // Disabled
      final resDisabled = await strategy.detectAsync(
        FormDetectionContext(
          pokemon: pikachu(),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
          ),
          captureFrameOnDemand: () async {
            captureCalls++;
            return redFrame();
          },
          settings: const ScannerSettings(enableMlFormDetection: false),
        ),
      );
      expect(resDisabled, isNull);
      expect(captureCalls, 0);

      // Species 666 not in embedding index
      final resUnknown = await strategy.detectAsync(
        FormDetectionContext(
          pokemon: Pokemon(
            id: 666,
            nameDe: 'Vivillon',
            nameEn: 'Vivillon',
            hasGenderDifferences: false,
            genderRate: 4,
            captureRate: 45,
            evolutionChainId: 342,
            eggGroups: const ['bug'],
            weight: 170,
            speed: 89,
            forms: [
              PokemonForm(
                name: 'meadow',
                imageId: 666,
                formType: 'default',
                minGen: 6,
                types: const ['bug', 'flying'],
                exclusiveRegions: const [],
              ),
              PokemonForm(
                name: 'polar',
                imageId: 666,
                formType: 'other',
                minGen: 6,
                types: const ['bug', 'flying'],
                exclusiveRegions: const [],
              ),
            ],
          ),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Vivillon',
          ),
          captureFrameOnDemand: () async {
            captureCalls++;
            return redFrame();
          },
          settings: const ScannerSettings(enableMlFormDetection: true),
        ),
      );
      expect(resUnknown, isNull);
      expect(captureCalls, 0);
    });

    test('persists ML scanner settings with backward-compatible defaults',
        () async {
      final service = ScannerPersistenceService();

      // Legacy map without ML keys
      final fromLegacy = ScannerSettings.fromMap({'autoMarkCaught': true});
      expect(fromLegacy.enableMlFormDetection, isFalse);
      expect(fromLegacy.mlFormConfidenceThreshold, 0.72);
      expect(fromLegacy.preferMlOverColor, isFalse);

      // Clamping out-of-range confidence
      final clamped = ScannerSettings.fromMap({
        'enableMlFormDetection': true,
        'mlFormConfidenceThreshold': 1.5,
        'preferMlOverColor': true,
      });
      expect(clamped.mlFormConfidenceThreshold, 0.95);

      await service.saveScannerSettings(
        const ScannerSettings(
          enableMlFormDetection: true,
          mlFormConfidenceThreshold: 0.81,
          preferMlOverColor: true,
        ),
      );
      final loaded = await service.loadScannerSettings();
      expect(loaded.enableMlFormDetection, isTrue);
      expect(loaded.mlFormConfidenceThreshold, closeTo(0.81, 1e-6));
      expect(loaded.preferMlOverColor, isTrue);
    });

    test('falls back to HSV when ML inference throws with preferMlOverColor true',
        () async {
      final backend = _StubBackend()..throwOnInference = true;
      final manager = await createReadyManager(backend);
      final resolver = ScannerFormResolver(
        visualMatcher: redNormalMatcher(),
        mlStrategy: MlVisualFormStrategy(manager),
      );

      final result = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: pikachu(),
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
          ),
          frame: redFrame(),
          frameIsPreCropped: true,
          settings: const ScannerSettings(
            enableVisualFormDetection: true,
            enableMlFormDetection: true,
            preferMlOverColor: true,
            mlFormConfidenceThreshold: 0.72,
          ),
        ),
      );

      expect(result, isNotNull);
      expect(result!.source, FormDetectionSource.visualColor);
      expect(result.formName, 'normal');
      expect(backend.inferenceCalls, 1);
    });
  });
}
