import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/scanner_core/ml/form_embedding_index.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_inference_backend.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_manifest.dart';
import 'package:pkscope/services/scanner_core/ml/ml_form_model_manager.dart';

class _FakeBackend implements MlFormInferenceBackend {
  @override
  bool isSupported;
  @override
  bool isLoaded = false;

  String? loadedPath;
  Float32List? nextOutput;
  int disposeCalls = 0;
  bool throwOnInference = false;
  Completer<void>? inferenceBlocker;
  bool _inferring = false;
  bool disposeCalledWhileInferring = false;
  bool Function(String modelPath, MlFormManifest manifest)? shouldFailLoad;

  _FakeBackend({
    this.isSupported = true,
    this.nextOutput,
    this.shouldFailLoad,
  });

  @override
  Future<void> loadModel(String modelPath, MlFormManifest manifest) async {
    if (shouldFailLoad?.call(modelPath, manifest) ?? false) {
      throw StateError('Simulated ONNX loadModel failure for ${manifest.modelVersion}');
    }
    loadedPath = modelPath;
    isLoaded = true;
  }

  @override
  Future<Float32List?> runInference(
    Float32List inputTensor,
    List<int> shape,
  ) async {
    if (!isLoaded) return null;
    if (throwOnInference) {
      throw StateError('Simulated ONNX runtime inference error');
    }
    _inferring = true;
    try {
      final blocker = inferenceBlocker;
      if (blocker != null) {
        await blocker.future;
      }
      return nextOutput;
    } finally {
      _inferring = false;
    }
  }

  @override
  Future<void> dispose() async {
    if (_inferring) {
      disposeCalledWhileInferring = true;
    }
    disposeCalls++;
    isLoaded = false;
    loadedPath = null;
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_ml_mgr_test_');
    MlFormModelManager.overrideRootDir = tempDir;
  });

  tearDown(() async {
    MlFormModelManager.overrideRootDir = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  ({
    Uint8List modelBytes,
    Uint8List embBytes,
    Map<String, dynamic> manifestJson,
  }) buildValidEmbeddingPack({String version = '2026.12.1'}) {
    final modelBytes = Uint8List.fromList(utf8.encode('fake-onnx-model-$version'));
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
    final manifestJson = <String, dynamic>{
      'schemaVersion': 1,
      'modelVersion': version,
      'mode': 'embedding',
      'displayName': 'MobileNetV3-Small',
      'modelFile': 'form_mobilenetv3_small.onnx',
      'modelSha256': sha256Hex(modelBytes),
      'modelBytes': modelBytes.length,
      'embeddingsFile': 'form_embeddings.bin',
      'embeddingsSha256': sha256Hex(embBytes),
      'embeddingsBytes': embBytes.length,
      'inputWidth': 2,
      'inputHeight': 2,
      'inputLayout': 'nchw',
      'mean': [0.5, 0.5, 0.5],
      'std': [0.5, 0.5, 0.5],
      'embeddingDim': 2,
    };
    return (
      modelBytes: modelBytes,
      embBytes: embBytes,
      manifestJson: manifestJson,
    );
  }

  CapturedFrame solidFrame() => CapturedFrame(
        width: 2,
        height: 2,
        bytes: Uint8List.fromList(List.filled(16, 128)),
        pixelFormat: 'bgra8888',
      );

  group('MlFormModelManager', () {
    test('reports unsupported cleanly on Web-like backend', () async {
      final manager = MlFormModelManager(
        backend: _FakeBackend(isSupported: false),
      );
      await manager.initialize();

      expect(manager.status.value.state, MlModelLifecycleState.unsupported);
      expect(manager.isReady, isFalse);
    });

    test('downloads OTA pack from data-latest, verifies SHA-256, and classifies',
        () async {
      final pack = buildValidEmbeddingPack();
      final client = MockClient((req) async {
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(pack.manifestJson), 200);
        }
        if (name == 'form_mobilenetv3_small.onnx') {
          return http.Response.bytes(pack.modelBytes, 200);
        }
        if (name == 'form_embeddings.bin') {
          return http.Response.bytes(pack.embBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend(
        nextOutput: Float32List.fromList([0.05, 0.99]),
      );
      final manager = MlFormModelManager(
        backend: backend,
        httpClient: client,
      );

      await manager.initialize();
      expect(manager.status.value.state, MlModelLifecycleState.notInstalled);

      await manager.downloadFromOta();
      expect(manager.status.value.state, MlModelLifecycleState.ready);
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '2026.12.1');
      expect(manager.hasSpecies(25), isTrue);

      final match = await manager.classifySprite(
        pokemonId: 25,
        frame: solidFrame(),
        candidateForms: const ['normal', 'original-cap'],
        minConfidence: 0.72,
        isPreCropped: true,
      );
      expect(match?.formName, 'original-cap');
      expect(match?.imageId, 10094);
    });

    test('preserves active model when OTA download fails SHA-256 check',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');
      bool serveCorrupt = false;

      final client = MockClient((req) async {
        final name = req.url.pathSegments.last;
        final current = serveCorrupt ? v2 : v1;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(current.manifestJson), 200);
        }
        if (name == 'form_mobilenetv3_small.onnx') {
          final bytes = serveCorrupt
              ? Uint8List.fromList(utf8.encode('corrupt-bytes'))
              : current.modelBytes;
          return http.Response.bytes(bytes, 200);
        }
        if (name == 'form_embeddings.bin') {
          return http.Response.bytes(current.embBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend();
      final manager = MlFormModelManager(
        backend: backend,
        httpClient: client,
      );

      await manager.initialize();
      await manager.downloadFromOta();
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');

      serveCorrupt = true;
      final update = await manager.checkForUpdate();
      expect(update?.modelVersion, '2.0.0');

      await expectLater(manager.downloadFromOta(), throwsA(isA<Exception>()));
      // Old active model remains intact and ready!
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');
    });

    test('imports valid local zip pack and rejects Zip-Slip attacks', () async {
      final pack = buildValidEmbeddingPack(version: 'local-1');
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(pack.manifestJson),
        ))
        ..addFile(ArchiveFile.bytes(
          'form_mobilenetv3_small.onnx',
          pack.modelBytes,
        ))
        ..addFile(ArchiveFile.bytes(
          'form_embeddings.bin',
          pack.embBytes,
        ));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend);
      await manager.initialize();

      await manager.importFromZipBytes(zipBytes);
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, 'local-1');

      // Now craft a Zip-Slip attack archive
      final evilArchive = Archive()
        ..addFile(ArchiveFile.string('../../escaped.txt', 'pwned'))
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(pack.manifestJson),
        ));
      final evilZip = Uint8List.fromList(ZipEncoder().encode(evilArchive));

      await expectLater(
        manager.importFromZipBytes(evilZip),
        throwsA(isA<FormatException>()),
      );
      expect(
        File(p.join(tempDir.path, 'escaped.txt')).existsSync(),
        isFalse,
      );
    });

    test('supports classifier mode with labels.json and softmax', () async {
      final modelBytes = Uint8List.fromList(utf8.encode('classifier-onnx'));
      final labelsBytes = Uint8List.fromList(utf8.encode(jsonEncode({
        '25': ['normal', 'original-cap', 'hoenn-cap'],
      })));
      final manifestJson = <String, dynamic>{
        'schemaVersion': 1,
        'modelVersion': 'cls-1.0',
        'mode': 'classifier',
        'displayName': 'Custom Classifier',
        'modelFile': 'cls.onnx',
        'modelSha256': sha256Hex(modelBytes),
        'modelBytes': modelBytes.length,
        'labelsFile': 'labels.json',
        'labelsSha256': sha256Hex(labelsBytes),
        'inputWidth': 2,
        'inputHeight': 2,
      };
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(manifestJson),
        ))
        ..addFile(ArchiveFile.bytes('cls.onnx', modelBytes))
        ..addFile(ArchiveFile.bytes('labels.json', labelsBytes));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final backend = _FakeBackend(
        nextOutput: Float32List.fromList([0.1, 0.2, 5.0]),
      );
      final manager = MlFormModelManager(backend: backend);
      await manager.initialize();
      await manager.importFromZipBytes(zipBytes);

      final match = await manager.classifySprite(
        pokemonId: 25,
        frame: solidFrame(),
        candidateForms: const ['normal', 'original-cap', 'hoenn-cap'],
        minConfidence: 0.72,
        isPreCropped: true,
      );
      expect(match?.formName, 'hoenn-cap');
      expect(match!.confidence, greaterThan(0.9));
    });

    test('deleteModel disposes backend and cleans active directory', () async {
      final pack = buildValidEmbeddingPack();
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(pack.manifestJson),
        ))
        ..addFile(ArchiveFile.bytes(
          'form_mobilenetv3_small.onnx',
          pack.modelBytes,
        ))
        ..addFile(ArchiveFile.bytes(
          'form_embeddings.bin',
          pack.embBytes,
        ));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend);
      await manager.initialize();
      await manager.importFromZipBytes(zipBytes);
      expect(manager.isReady, isTrue);

      await manager.deleteModel();
      expect(manager.isReady, isFalse);
      expect(manager.status.value.state, MlModelLifecycleState.notInstalled);
      expect(backend.disposeCalls, greaterThanOrEqualTo(1));
      expect(
        Directory(p.join(tempDir.path, 'active')).existsSync(),
        isFalse,
      );
      expect(
        Directory(p.join(tempDir.path, 'versions')).existsSync(),
        isFalse,
      );
      expect(
        Directory(p.join(tempDir.path, '.backup')).existsSync(),
        isFalse,
      );
      expect(manager.status.value.installedVersions, isEmpty);
    });

    test('rolls back active model and reloads previous backend on loadModel failure (OTA & ZIP)',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');
      var currentPack = v1;

      final client = MockClient((req) async {
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(currentPack.manifestJson), 200);
        }
        if (name == 'form_mobilenetv3_small.onnx') {
          return http.Response.bytes(currentPack.modelBytes, 200);
        }
        if (name == 'form_embeddings.bin') {
          return http.Response.bytes(currentPack.embBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend(
        shouldFailLoad: (_, manifest) => manifest.modelVersion == '2.0.0',
      );
      final manager = MlFormModelManager(backend: backend, httpClient: client);
      await manager.initialize();
      await manager.downloadFromOta();
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');

      // OTA update fails in loadModel
      currentPack = v2;
      await expectLater(manager.downloadFromOta(), throwsA(isA<StateError>()));
      expect(manager.isReady, isTrue);
      expect(backend.isLoaded, isTrue);
      expect(manager.status.value.state, MlModelLifecycleState.ready);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');
      expect(manager.status.value.errorMessage, isNotNull);
      expect(manager.status.value.errorMessage, isNotEmpty);

      // Local ZIP import fails in loadModel
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(v2.manifestJson),
        ))
        ..addFile(ArchiveFile.bytes(
          'form_mobilenetv3_small.onnx',
          v2.modelBytes,
        ))
        ..addFile(ArchiveFile.bytes(
          'form_embeddings.bin',
          v2.embBytes,
        ));
      final v2Zip = Uint8List.fromList(ZipEncoder().encode(archive));
      await expectLater(
        manager.importFromZipBytes(v2Zip),
        throwsA(isA<StateError>()),
      );
      expect(manager.isReady, isTrue);
      expect(backend.isLoaded, isTrue);
      expect(manager.status.value.state, MlModelLifecycleState.ready);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');
      expect(manager.status.value.errorMessage, isNotEmpty);
      expect(Directory(p.join(tempDir.path, '.backup')).existsSync(), isFalse);
    });

    test('caches installed versions and switches locally without network calls',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');
      var currentPack = v1;
      int httpCalls = 0;

      final client = MockClient((req) async {
        httpCalls++;
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(currentPack.manifestJson), 200);
        }
        if (name == 'form_mobilenetv3_small.onnx') {
          return http.Response.bytes(currentPack.modelBytes, 200);
        }
        if (name == 'form_embeddings.bin') {
          return http.Response.bytes(currentPack.embBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend, httpClient: client);
      await manager.initialize();
      await manager.downloadFromOta();

      currentPack = v2;
      await manager.downloadFromOta();

      expect(manager.status.value.installedManifest?.modelVersion, '2.0.0');
      expect(
        manager.status.value.installedVersions.map((v) => v.modelVersion).toSet(),
        {'1.0.0', '2.0.0'},
      );
      expect(manager.status.value.isVersionCached('1.0.0'), isTrue);
      expect(manager.status.value.isVersionCached('2.0.0'), isTrue);

      final callsBeforeSwitch = httpCalls;
      await manager.switchToLocalVersion('1.0.0');
      expect(httpCalls, callsBeforeSwitch);
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');

      // Also switchToVersion with a cached manifest should make 0 HTTP calls
      final v2Manifest = MlFormManifest.fromJson(v2.manifestJson);
      await manager.switchToVersion(v2Manifest);
      expect(httpCalls, callsBeforeSwitch);
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '2.0.0');
    });

    test('fetches remote OTA version history and switches to older version via downloadBaseUrl',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');
      const v1BaseUrl =
          'https://github.com/RaptorClash/pkscope/releases/download/ml-v1.0.0';
      final v1Entry = Map<String, dynamic>.from(v1.manifestJson)
        ..['downloadBaseUrl'] = v1BaseUrl
        ..['publishedAt'] = '2026-11-01';
      final v2Entry = Map<String, dynamic>.from(v2.manifestJson)
        ..['publishedAt'] = '2026-12-26';
      final remoteManifestJson = Map<String, dynamic>.from(v2Entry)
        ..['versions'] = [v2Entry, v1Entry];

      final requestedUrls = <String>[];
      final client = MockClient((req) async {
        requestedUrls.add(req.url.toString());
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(remoteManifestJson), 200);
        }
        if (req.url.toString().startsWith(v1BaseUrl)) {
          if (name == 'form_mobilenetv3_small.onnx') {
            return http.Response.bytes(v1.modelBytes, 200);
          }
          if (name == 'form_embeddings.bin') {
            return http.Response.bytes(v1.embBytes, 200);
          }
        }
        if (name == 'form_mobilenetv3_small.onnx') {
          return http.Response.bytes(v2.modelBytes, 200);
        }
        if (name == 'form_embeddings.bin') {
          return http.Response.bytes(v2.embBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend, httpClient: client);
      await manager.initialize();

      final versions = await manager.fetchAvailableVersions();
      expect(versions.map((v) => v.modelVersion), ['2.0.0', '1.0.0']);
      expect(
        manager.status.value.remoteVersions.map((v) => v.modelVersion),
        ['2.0.0', '1.0.0'],
      );

      requestedUrls.clear();
      await manager.switchToVersion(versions[1]);
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');
      expect(manager.status.value.isVersionCached('1.0.0'), isTrue);
      expect(
        requestedUrls.every((u) => u.startsWith(v1BaseUrl)),
        isTrue,
        reason: 'Expected download from version downloadBaseUrl, got $requestedUrls',
      );
    });

    test('sanitizes unsafe modelVersion directory names and clears/reports errors',
        () async {
      final pack = buildValidEmbeddingPack(version: '../../escape');
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(pack.manifestJson),
        ))
        ..addFile(ArchiveFile.bytes(
          'form_mobilenetv3_small.onnx',
          pack.modelBytes,
        ))
        ..addFile(ArchiveFile.bytes(
          'form_embeddings.bin',
          pack.embBytes,
        ));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend);
      await manager.initialize();
      await manager.importFromZipBytes(zipBytes);

      expect(manager.isReady, isTrue);
      expect(File(p.join(tempDir.path, 'escape')).existsSync(), isFalse);
      final versionsDir = Directory(p.join(tempDir.path, 'versions'));
      expect(versionsDir.existsSync(), isTrue);
      final entries = versionsDir.listSync().whereType<Directory>().toList();
      expect(entries, hasLength(1));
      expect(p.isWithin(versionsDir.path, entries.first.path), isTrue);

      manager.reportError('Offline');
      expect(manager.status.value.errorMessage, 'Offline');
      expect(manager.status.value.state, MlModelLifecycleState.ready);
      manager.clearError();
      expect(manager.status.value.errorMessage, isNull);
    });

    test('classifySprite returns null instead of throwing when backend runInference throws',
        () async {
      final pack = buildValidEmbeddingPack(version: '1.0.0');
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(pack.manifestJson),
        ))
        ..addFile(ArchiveFile.bytes(
          'form_mobilenetv3_small.onnx',
          pack.modelBytes,
        ))
        ..addFile(ArchiveFile.bytes(
          'form_embeddings.bin',
          pack.embBytes,
        ));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend);
      await manager.initialize();
      await manager.importFromZipBytes(zipBytes);

      backend.throwOnInference = true;
      final frame = CapturedFrame(
        width: 2,
        height: 2,
        bytes: Uint8List(2 * 2 * 4),
        pixelFormat: 'bgra8888',
      );
      final match = await manager.classifySprite(
        pokemonId: 25,
        frame: frame,
        candidateForms: const ['normal', 'original-cap'],
        minConfidence: 0.72,
        isPreCropped: true,
      );

      expect(match, isNull);
      expect(manager.isReady, isTrue);
    });

    test('deleteModel updates status before dispose and waits for in-flight inference to complete',
        () async {
      final pack = buildValidEmbeddingPack(version: '1.0.0');
      final archive = Archive()
        ..addFile(ArchiveFile.string(
          'ml_form_manifest.json',
          jsonEncode(pack.manifestJson),
        ))
        ..addFile(ArchiveFile.bytes(
          'form_mobilenetv3_small.onnx',
          pack.modelBytes,
        ))
        ..addFile(ArchiveFile.bytes(
          'form_embeddings.bin',
          pack.embBytes,
        ));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final blocker = Completer<void>();
      final backend = _FakeBackend(
        nextOutput: Float32List.fromList([0.0, 1.0]),
      )..inferenceBlocker = blocker;
      final manager = MlFormModelManager(backend: backend);
      await manager.initialize();
      await manager.importFromZipBytes(zipBytes);

      final frame = CapturedFrame(
        width: 2,
        height: 2,
        bytes: Uint8List(2 * 2 * 4),
        pixelFormat: 'bgra8888',
      );

      final inferFuture = manager.classifySprite(
        pokemonId: 25,
        frame: frame,
        candidateForms: const ['normal', 'original-cap'],
        minConfidence: 0.72,
        isPreCropped: true,
      );
      await Future<void>.delayed(Duration.zero);

      final deleteFuture = manager.deleteModel();
      await Future<void>.delayed(Duration.zero);

      expect(manager.status.value.state, MlModelLifecycleState.notInstalled);
      expect(backend.disposeCalledWhileInferring, isFalse);

      blocker.complete();
      await Future.wait([inferFuture, deleteFuture]);

      expect(backend.disposeCalledWhileInferring, isFalse);
      expect(backend.isLoaded, isFalse);
      expect(manager.status.value.state, MlModelLifecycleState.notInstalled);
    });

    test('downloadFromOta uses manifest downloadBaseUrl and refreshes stale remoteVersions',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');
      const v2BaseUrl = 'https://cdn.example.com/ml-v2/';
      const v2BaseNormalized = 'https://cdn.example.com/ml-v2';

      final v1ManifestJson = Map<String, dynamic>.from(v1.manifestJson);
      final v2Entry = Map<String, dynamic>.from(v2.manifestJson)
        ..['downloadBaseUrl'] = v2BaseUrl;
      final v2ManifestJson = Map<String, dynamic>.from(v2Entry)
        ..['versions'] = [v2Entry, v1.manifestJson];

      bool serveV2 = false;
      final requestedUrls = <String>[];
      final client = MockClient((req) async {
        requestedUrls.add(req.url.toString());
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(
            jsonEncode(serveV2 ? v2ManifestJson : v1ManifestJson),
            200,
          );
        }
        if (req.url.toString().startsWith('$v2BaseNormalized/')) {
          if (name == 'form_mobilenetv3_small.onnx') {
            return http.Response.bytes(v2.modelBytes, 200);
          }
          if (name == 'form_embeddings.bin') {
            return http.Response.bytes(v2.embBytes, 200);
          }
        }
        return http.Response('Not found: ${req.url}', 404);
      });

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend, httpClient: client);
      await manager.initialize();

      // Seed stale remoteVersions with only 1.0.0.
      final initialVersions = await manager.fetchAvailableVersions();
      expect(initialVersions.map((v) => v.modelVersion), ['1.0.0']);

      // Now manifest points to v2.0.0 hosted on custom downloadBaseUrl.
      serveV2 = true;
      requestedUrls.clear();
      await manager.downloadFromOta();

      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '2.0.0');
      expect(
        manager.status.value.remoteVersions.map((v) => v.modelVersion),
        ['2.0.0', '1.0.0'],
      );
      expect(
        requestedUrls.where((u) => !u.endsWith('ml_form_manifest.json')),
        [
          '$v2BaseNormalized/form_mobilenetv3_small.onnx',
          '$v2BaseNormalized/form_embeddings.bin',
        ],
      );
    });

    test('switchToVersion acquires _busy synchronously before async cache check',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');
      final v1Manifest = MlFormManifest.fromJson(v1.manifestJson);

      Uint8List zipFor(
        ({
          Uint8List modelBytes,
          Uint8List embBytes,
          Map<String, dynamic> manifestJson,
        }) pack,
      ) {
        final archive = Archive()
          ..addFile(ArchiveFile.string(
            'ml_form_manifest.json',
            jsonEncode(pack.manifestJson),
          ))
          ..addFile(ArchiveFile.bytes(
            'form_mobilenetv3_small.onnx',
            pack.modelBytes,
          ))
          ..addFile(ArchiveFile.bytes(
            'form_embeddings.bin',
            pack.embBytes,
          ));
        return Uint8List.fromList(ZipEncoder().encode(archive));
      }

      int httpRequests = 0;
      final client = MockClient((req) async {
        httpRequests++;
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(v2.manifestJson), 200);
        }
        if (name == 'form_mobilenetv3_small.onnx') {
          return http.Response.bytes(v2.modelBytes, 200);
        }
        if (name == 'form_embeddings.bin') {
          return http.Response.bytes(v2.embBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend, httpClient: client);
      await manager.initialize();

      // Install v1 (cached) then v2 (active while v1 remains cached).
      await manager.importFromZipBytes(zipFor(v1));
      await manager.importFromZipBytes(zipFor(v2));
      expect(manager.status.value.installedManifest?.modelVersion, '2.0.0');

      httpRequests = 0;
      final switchFuture = manager.switchToVersion(v1Manifest);
      final otaFuture = manager.downloadFromOta();
      await Future.wait([switchFuture, otaFuture]);

      expect(httpRequests, 0);
      expect(manager.isReady, isTrue);
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');
    });

    test('importFromZipBytes preserves availableUpdate when remoteVersions has newer version',
        () async {
      final v1 = buildValidEmbeddingPack(version: '1.0.0');
      final v2 = buildValidEmbeddingPack(version: '2.0.0');

      Uint8List zipFor(
        ({
          Uint8List modelBytes,
          Uint8List embBytes,
          Map<String, dynamic> manifestJson,
        }) pack,
      ) {
        final archive = Archive()
          ..addFile(ArchiveFile.string(
            'ml_form_manifest.json',
            jsonEncode(pack.manifestJson),
          ))
          ..addFile(ArchiveFile.bytes(
            'form_mobilenetv3_small.onnx',
            pack.modelBytes,
          ))
          ..addFile(ArchiveFile.bytes(
            'form_embeddings.bin',
            pack.embBytes,
          ));
        return Uint8List.fromList(ZipEncoder().encode(archive));
      }

      final client = MockClient((req) async {
        final name = req.url.pathSegments.last;
        if (name == 'ml_form_manifest.json') {
          return http.Response(jsonEncode(v2.manifestJson), 200);
        }
        return http.Response('Not found', 404);
      });

      final backend = _FakeBackend();
      final manager = MlFormModelManager(backend: backend, httpClient: client);
      await manager.initialize();

      await manager.fetchAvailableVersions();
      expect(
        manager.status.value.remoteVersions.map((v) => v.modelVersion),
        ['2.0.0'],
      );

      await manager.importFromZipBytes(zipFor(v1));
      expect(manager.status.value.installedManifest?.modelVersion, '1.0.0');
      expect(manager.status.value.hasUpdate, isTrue);
      expect(manager.status.value.availableUpdate?.modelVersion, '2.0.0');

      await manager.importFromZipBytes(zipFor(v2));
      expect(manager.status.value.installedManifest?.modelVersion, '2.0.0');
      expect(manager.status.value.hasUpdate, isFalse);
      expect(manager.status.value.availableUpdate, isNull);
    });
  });
}
