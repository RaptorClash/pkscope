import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';

import '../../database_path_helper.dart';
import '../../desktop_tracker/desktop_capture_driver.dart';
import '../../desktop_tracker/screen_region.dart';
import 'form_embedding_index.dart';
import 'ml_form_inference_backend.dart';
import 'ml_form_manifest.dart';
import 'ml_image_preprocessor.dart';

/// Lifecycle states for the optional downloadable local ML form-detection pack.
enum MlModelLifecycleState {
  notInstalled,
  downloading,
  verifying,
  ready,
  error,
  unsupported,
}

/// Immutable UI-facing status snapshot exposed by [MlFormModelManager].
class MlModelStatus {
  final MlModelLifecycleState state;
  final double progress;
  final MlFormManifest? installedManifest;
  final MlFormManifest? availableUpdate;
  final List<MlFormManifest> installedVersions;
  final List<MlFormManifest> remoteVersions;
  final String? errorMessage;

  const MlModelStatus({
    required this.state,
    this.progress = 0.0,
    this.installedManifest,
    this.availableUpdate,
    this.installedVersions = const [],
    this.remoteVersions = const [],
    this.errorMessage,
  });

  bool get isReady =>
      state == MlModelLifecycleState.ready && installedManifest != null;

  bool get hasUpdate =>
      availableUpdate != null &&
      availableUpdate!.modelVersion != installedManifest?.modelVersion;

  bool isVersionCached(String modelVersion) =>
      installedVersions.any((v) => v.modelVersion == modelVersion);

  /// Deduplicated list of selectable model versions (remote history first,
  /// followed by any extra locally cached versions and the active manifest).
  List<MlFormManifest> get availableVersions {
    final seen = <String>{};
    final result = <MlFormManifest>[];
    void addAll(Iterable<MlFormManifest> items) {
      for (final item in items) {
        if (seen.add(item.modelVersion)) {
          result.add(item);
        }
      }
    }

    addAll(remoteVersions);
    addAll(installedVersions);
    if (installedManifest != null) {
      addAll([installedManifest!]);
    }
    return List<MlFormManifest>.unmodifiable(result);
  }

  MlModelStatus copyWith({
    MlModelLifecycleState? state,
    double? progress,
    MlFormManifest? installedManifest,
    bool clearInstalledManifest = false,
    MlFormManifest? availableUpdate,
    bool clearAvailableUpdate = false,
    List<MlFormManifest>? installedVersions,
    List<MlFormManifest>? remoteVersions,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return MlModelStatus(
      state: state ?? this.state,
      progress: progress ?? this.progress,
      installedManifest: clearInstalledManifest
          ? null
          : (installedManifest ?? this.installedManifest),
      availableUpdate: clearAvailableUpdate
          ? null
          : (availableUpdate ?? this.availableUpdate),
      installedVersions: installedVersions ?? this.installedVersions,
      remoteVersions: remoteVersions ?? this.remoteVersions,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages optional downloadable/importable ONNX visual form-detection models
/// inside `<database_dir>/ml_models/`.
///
/// Supports:
/// - **Rolling OTA downloads** from GitHub Releases `data-latest` with SHA-256
///   verification and atomic `.staging/` → `active/` swap (preserving any
///   existing model on failure).
/// - **Local `.zip` imports** with strict Zip-Slip path-traversal protection.
/// - **Both `embedding` (MobileNetV3-Small + `PKML`) and `classifier`
///   (`labels.json` + softmax)** model modes via [MlFormManifest].
class MlFormModelManager {
  static final MlFormModelManager instance = MlFormModelManager();

  static const String defaultOtaBaseUrl =
      'https://github.com/RaptorClash/pkscope/releases/download/data-latest';
  static const String manifestFileName = 'ml_form_manifest.json';

  @visibleForTesting
  static Directory? overrideRootDir;

  final MlFormInferenceBackend _backend;
  final http.Client? _httpClient;
  final String otaBaseUrl;

  final ValueNotifier<MlModelStatus> status = ValueNotifier(
    const MlModelStatus(state: MlModelLifecycleState.notInstalled),
  );

  FormEmbeddingIndex? _embeddingIndex;
  Map<int, List<String>>? _labelsBySpecies;
  List<String>? _flatLabels;
  bool _initialized = false;
  bool _busy = false;
  int _inFlightInferences = 0;
  Completer<void>? _idleCompleter;

  Future<void> _waitForInFlightInferences() async {
    if (_inFlightInferences <= 0) return;
    _idleCompleter ??= Completer<void>();
    await _idleCompleter!.future;
  }

  MlFormModelManager({
    MlFormInferenceBackend? backend,
    this._httpClient,
    this.otaBaseUrl = defaultOtaBaseUrl,
  }) : _backend = backend ?? createDefaultMlFormInferenceBackend();

  bool get isReady =>
      status.value.isReady && _backend.isSupported && _backend.isLoaded;

  MlModelMode? get mode => status.value.installedManifest?.mode;

  /// Whether the loaded model can evaluate [pokemonId].
  ///
  /// Always `true` in `classifier` mode when labels cover [pokemonId] or flat
  /// labels are provided; in `embedding` mode checks [FormEmbeddingIndex].
  bool hasSpecies(int pokemonId) {
    final manifest = status.value.installedManifest;
    if (manifest == null || !isReady) return false;
    if (manifest.mode == MlModelMode.embedding) {
      return _embeddingIndex?.hasSpecies(pokemonId) ?? false;
    }
    if (_labelsBySpecies != null && _labelsBySpecies!.containsKey(pokemonId)) {
      return true;
    }
    return _flatLabels != null && _flatLabels!.isNotEmpty;
  }

  Future<Directory> _resolveRootDir() async {
    final override = overrideRootDir;
    if (override != null) {
      if (!await override.exists()) {
        await override.create(recursive: true);
      }
      return override;
    }
    final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
    final mlDir = Directory(p.join(dbDir, 'ml_models'));
    if (!await mlDir.exists()) {
      await mlDir.create(recursive: true);
    }
    return mlDir;
  }

  /// Checks platform support and loads an already-installed `active/` model.
  Future<void> initialize({bool forceReload = false}) async {
    if (_initialized && !forceReload) return;
    _initialized = true;

    if (!_backend.isSupported) {
      status.value = const MlModelStatus(
        state: MlModelLifecycleState.unsupported,
      );
      return;
    }

    final root = await _resolveRootDir();
    final activeDir = Directory(p.join(root.path, 'active'));
    final manifestFile = File(p.join(activeDir.path, manifestFileName));
    if (!await manifestFile.exists()) {
      final cachedVersions = await _scanInstalledVersions(root);
      status.value = MlModelStatus(
        state: MlModelLifecycleState.notInstalled,
        installedVersions: cachedVersions,
      );
      return;
    }

    try {
      final loaded = await _loadFromDirectory(activeDir);
      await _cacheVersionDirectory(root, activeDir, loaded);
      final cachedVersions = await _scanInstalledVersions(root);
      status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: loaded,
        installedVersions: cachedVersions,
      );
    } catch (e) {
      final cachedVersions = await _scanInstalledVersions(root);
      status.value = MlModelStatus(
        state: MlModelLifecycleState.error,
        installedVersions: cachedVersions,
        errorMessage: 'Failed to load installed ML model: $e',
      );
    }
  }

  /// Clears any transient error message while keeping the active state intact.
  void clearError() {
    if (status.value.errorMessage == null) return;
    status.value = status.value.copyWith(clearErrorMessage: true);
  }

  /// Surfaces a non-fatal error message in [status] without disturbing the
  /// active loaded model.
  void reportError(String message) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    status.value = status.value.copyWith(errorMessage: trimmed);
  }

  /// Fetches `ml_form_manifest.json` from `data-latest`, updates
  /// [MlModelStatus.remoteVersions], and returns all listed versions.
  Future<List<MlFormManifest>> fetchAvailableVersions() async {
    if (!_backend.isSupported) return const [];
    final client = _httpClient ?? http.Client();
    final shouldClose = _httpClient == null;
    try {
      final normalizedOtaUrl = otaBaseUrl.replaceFirst(RegExp(r'/+$'), '');
      final uri = Uri.parse('$normalizedOtaUrl/$manifestFileName');
      final response = await client.get(uri).timeout(
            const Duration(seconds: 15),
          );
      if (response.statusCode != 200) {
        throw HttpException(
          'HTTP ${response.statusCode} while checking ML manifest',
          uri: uri,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('ML manifest root must be a JSON object');
      }
      final remote = MlFormManifest.fromJson(decoded);
      final versions = remote.allVersions;
      final currentVersion = status.value.installedManifest?.modelVersion;
      status.value = status.value.copyWith(
        remoteVersions: versions,
        availableUpdate: currentVersion != remote.modelVersion ? remote : null,
        clearAvailableUpdate: currentVersion == remote.modelVersion,
        clearErrorMessage: !_busy,
      );
      return versions;
    } finally {
      if (shouldClose) {
        client.close();
      }
    }
  }

  /// Fetches `ml_form_manifest.json` from `data-latest` and reports whether a
  /// newer `modelVersion` is available.
  Future<MlFormManifest?> checkForUpdate() async {
    if (!_backend.isSupported) return null;
    final versions = await fetchAvailableVersions();
    if (versions.isEmpty) return null;
    final remote = versions.first;
    final currentVersion = status.value.installedManifest?.modelVersion;
    if (currentVersion != remote.modelVersion) {
      return remote;
    }
    return null;
  }

  /// Downloads the model pack from `data-latest`, verifies SHA-256 checksums,
  /// validates the index/labels, and swaps atomically into `active/`.
  Future<void> downloadFromOta() async {
    if (!_backend.isSupported || _busy) return;
    _busy = true;
    final previousStatus = status.value;
    final client = _httpClient ?? http.Client();
    final shouldClose = _httpClient == null;
    Directory? stagingDir;

    try {
      status.value = previousStatus.copyWith(
        state: MlModelLifecycleState.downloading,
        progress: 0.02,
        clearErrorMessage: true,
      );

      final normalizedOtaUrl = otaBaseUrl.replaceFirst(RegExp(r'/+$'), '');
      final manifestUri = Uri.parse('$normalizedOtaUrl/$manifestFileName');
      final manifestResp = await client.get(manifestUri).timeout(
            const Duration(seconds: 20),
          );
      if (manifestResp.statusCode != 200) {
        throw HttpException(
          'HTTP ${manifestResp.statusCode} downloading $manifestFileName',
          uri: manifestUri,
        );
      }
      final decoded = jsonDecode(manifestResp.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('ML manifest root must be a JSON object');
      }
      final manifest = MlFormManifest.fromJson(decoded);
      final assetBaseUrl = (manifest.downloadBaseUrl ?? normalizedOtaUrl)
          .replaceFirst(RegExp(r'/+$'), '');

      final root = await _resolveRootDir();
      stagingDir = Directory(p.join(root.path, '.staging'));
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
      await stagingDir.create(recursive: true);

      await File(p.join(stagingDir.path, manifestFileName))
          .writeAsBytes(manifestResp.bodyBytes, flush: true);

      final filesToFetch = <({String name, String expectedSha256})>[
        (name: manifest.modelFile, expectedSha256: manifest.modelSha256),
        if (manifest.mode == MlModelMode.embedding)
          (
            name: manifest.embeddingsFile!,
            expectedSha256: manifest.embeddingsSha256!,
          )
        else
          (
            name: manifest.labelsFile!,
            expectedSha256: manifest.labelsSha256!,
          ),
      ];

      for (int i = 0; i < filesToFetch.length; i++) {
        final item = filesToFetch[i];
        final uri = Uri.parse('$assetBaseUrl/${item.name}');
        final resp = await client.get(uri).timeout(
              const Duration(seconds: 90),
            );
        if (resp.statusCode != 200) {
          throw HttpException(
            'HTTP ${resp.statusCode} downloading ${item.name}',
            uri: uri,
          );
        }
        final target = File(p.join(stagingDir.path, item.name));
        await target.writeAsBytes(resp.bodyBytes, flush: true);
        status.value = status.value.copyWith(
          progress: 0.10 + (0.75 * (i + 1) / filesToFetch.length),
        );
      }

      status.value = status.value.copyWith(
        state: MlModelLifecycleState.verifying,
        progress: 0.90,
      );

      for (final item in filesToFetch) {
        final file = File(p.join(stagingDir.path, item.name));
        final actualHash = await _computeFileSha256(file);
        if (actualHash != item.expectedSha256) {
          throw FormatException(
            'SHA-256 mismatch for ${item.name}: '
            'expected ${item.expectedSha256}, got $actualHash',
          );
        }
      }

      // Validate index / labels before touching active/.
      await _validateDataAssets(stagingDir, manifest);
      final loaded = await _activateStagingDirectory(root, stagingDir, manifest);
      final cachedVersions = await _scanInstalledVersions(root);
      status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: loaded,
        installedVersions: cachedVersions,
        remoteVersions: manifest.allVersions,
      );
    } catch (e) {
      await _safeDeleteDir(stagingDir);
      // Restore previous ready state if an existing model was already active.
      if (previousStatus.installedManifest != null && _backend.isLoaded) {
        status.value = previousStatus.copyWith(
          state: MlModelLifecycleState.ready,
          errorMessage: '$e',
        );
      } else {
        status.value = MlModelStatus(
          state: MlModelLifecycleState.error,
          installedVersions: previousStatus.installedVersions,
          remoteVersions: previousStatus.remoteVersions,
          errorMessage: '$e',
        );
      }
      rethrow;
    } finally {
      _busy = false;
      if (shouldClose) {
        client.close();
      }
    }
  }

  /// Switches to [targetManifest], using the local version cache for instant
  /// offline switching when checksums match or downloading from
  /// [MlFormManifest.downloadBaseUrl] / [otaBaseUrl] otherwise.
  Future<void> switchToVersion(MlFormManifest targetManifest) async {
    if (!_backend.isSupported || _busy) return;
    _busy = true;
    final previousStatus = status.value;
    http.Client? client;
    bool shouldClose = false;
    Directory? stagingDir;

    try {
      final root = await _resolveRootDir();
      final cachedDir = await _findVerifiedCachedVersionDir(root, targetManifest);
      if (cachedDir != null) {
        await _switchToLocalVersionLocked(targetManifest.modelVersion);
        return;
      }

      client = _httpClient ?? http.Client();
      shouldClose = _httpClient == null;
      final baseUrl = (targetManifest.downloadBaseUrl ?? otaBaseUrl)
          .replaceFirst(RegExp(r'/+$'), '');

      status.value = previousStatus.copyWith(
        state: MlModelLifecycleState.downloading,
        progress: 0.05,
        clearErrorMessage: true,
      );

      stagingDir = Directory(p.join(root.path, '.staging'));
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
      await stagingDir.create(recursive: true);

      final manifestJson = jsonEncode(
        targetManifest.toJson(includeVersions: false),
      );
      await File(p.join(stagingDir.path, manifestFileName))
          .writeAsString(manifestJson, flush: true);

      final filesToFetch = <({String name, String expectedSha256})>[
        (
          name: targetManifest.modelFile,
          expectedSha256: targetManifest.modelSha256,
        ),
        if (targetManifest.mode == MlModelMode.embedding)
          (
            name: targetManifest.embeddingsFile!,
            expectedSha256: targetManifest.embeddingsSha256!,
          )
        else
          (
            name: targetManifest.labelsFile!,
            expectedSha256: targetManifest.labelsSha256!,
          ),
      ];

      for (int i = 0; i < filesToFetch.length; i++) {
        final item = filesToFetch[i];
        final uri = Uri.parse('$baseUrl/${item.name}');
        final resp = await client.get(uri).timeout(
              const Duration(seconds: 90),
            );
        if (resp.statusCode != 200) {
          throw HttpException(
            'HTTP ${resp.statusCode} downloading ${item.name}',
            uri: uri,
          );
        }
        final target = File(p.join(stagingDir.path, item.name));
        await target.writeAsBytes(resp.bodyBytes, flush: true);
        status.value = status.value.copyWith(
          progress: 0.15 + (0.70 * (i + 1) / filesToFetch.length),
        );
      }

      status.value = status.value.copyWith(
        state: MlModelLifecycleState.verifying,
        progress: 0.90,
      );

      await _verifyManifestFilesInDir(stagingDir, targetManifest);
      await _validateDataAssets(stagingDir, targetManifest);
      final loaded =
          await _activateStagingDirectory(root, stagingDir, targetManifest);
      final cachedVersions = await _scanInstalledVersions(root);
      final latestRemote = previousStatus.remoteVersions.isNotEmpty
          ? previousStatus.remoteVersions.first
          : null;
      status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: loaded,
        availableUpdate:
            latestRemote != null && latestRemote.modelVersion != loaded.modelVersion
                ? latestRemote
                : null,
        installedVersions: cachedVersions,
        remoteVersions: previousStatus.remoteVersions,
      );
    } catch (e) {
      await _safeDeleteDir(stagingDir);
      if (previousStatus.installedManifest != null && _backend.isLoaded) {
        status.value = previousStatus.copyWith(
          state: MlModelLifecycleState.ready,
          errorMessage: '$e',
        );
      } else {
        status.value = MlModelStatus(
          state: MlModelLifecycleState.error,
          installedVersions: previousStatus.installedVersions,
          remoteVersions: previousStatus.remoteVersions,
          errorMessage: '$e',
        );
      }
      rethrow;
    } finally {
      _busy = false;
      if (shouldClose && client != null) {
        client.close();
      }
    }
  }

  /// Activates a previously cached local model version without any network calls.
  Future<void> switchToLocalVersion(String modelVersion) async {
    if (!_backend.isSupported || _busy) return;
    _busy = true;
    try {
      await _switchToLocalVersionLocked(modelVersion);
    } finally {
      _busy = false;
    }
  }

  Future<void> _switchToLocalVersionLocked(String modelVersion) async {
    final previousStatus = status.value;
    Directory? stagingDir;

    try {
      status.value = previousStatus.copyWith(
        state: MlModelLifecycleState.verifying,
        progress: 0.35,
        clearErrorMessage: true,
      );

      final root = await _resolveRootDir();
      final sourceDir = await _resolveVersionDir(root, modelVersion);
      if (sourceDir == null || !await sourceDir.exists()) {
        throw FormatException('Cached ML model version not found: $modelVersion');
      }

      stagingDir = Directory(p.join(root.path, '.staging'));
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
      await _copyDirectoryContents(sourceDir, stagingDir);

      final manifestFile = File(p.join(stagingDir.path, manifestFileName));
      if (!await manifestFile.exists()) {
        throw FormatException(
          'Cached ML version $modelVersion is missing $manifestFileName',
        );
      }
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('ML manifest root must be a JSON object');
      }
      final manifest = MlFormManifest.fromJson(decoded);

      await _verifyManifestFilesInDir(stagingDir, manifest);
      await _validateDataAssets(stagingDir, manifest);
      final loaded =
          await _activateStagingDirectory(root, stagingDir, manifest);
      final cachedVersions = await _scanInstalledVersions(root);
      final latestRemote = previousStatus.remoteVersions.isNotEmpty
          ? previousStatus.remoteVersions.first
          : null;
      status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: loaded,
        availableUpdate:
            latestRemote != null && latestRemote.modelVersion != loaded.modelVersion
                ? latestRemote
                : null,
        installedVersions: cachedVersions,
        remoteVersions: previousStatus.remoteVersions,
      );
    } catch (e) {
      await _safeDeleteDir(stagingDir);
      if (previousStatus.installedManifest != null && _backend.isLoaded) {
        status.value = previousStatus.copyWith(
          state: MlModelLifecycleState.ready,
          errorMessage: '$e',
        );
      } else {
        status.value = MlModelStatus(
          state: MlModelLifecycleState.error,
          installedVersions: previousStatus.installedVersions,
          remoteVersions: previousStatus.remoteVersions,
          errorMessage: '$e',
        );
      }
      rethrow;
    }
  }

  /// Imports a local model pack `.zip` from disk path [filePath].
  Future<void> importFromZipFile(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    await importFromZipBytes(bytes);
  }

  /// Unpacks, validates (including Zip-Slip & SHA-256 checks), and atomically
  /// activates a local `.zip` model pack.
  Future<void> importFromZipBytes(Uint8List zipBytes) async {
    if (!_backend.isSupported || _busy) return;
    _busy = true;
    final previousStatus = status.value;
    Directory? stagingDir;

    try {
      status.value = previousStatus.copyWith(
        state: MlModelLifecycleState.verifying,
        progress: 0.25,
        clearErrorMessage: true,
      );

      final root = await _resolveRootDir();
      stagingDir = Directory(p.join(root.path, '.staging'));
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
      await stagingDir.create(recursive: true);

      final archive = ZipDecoder().decodeBytes(zipBytes);
      final normalizedStaging = p.normalize(p.absolute(stagingDir.path));

      for (final entry in archive.files) {
        final rawName = entry.name.replaceAll(r'\', '/');
        if (rawName.isEmpty ||
            rawName.startsWith('/') ||
            rawName.contains('\x00') ||
            rawName.split('/').any((seg) => seg == '..')) {
          throw FormatException('Blocked unsafe archive entry: ${entry.name}');
        }
        final resolved = p.normalize(p.join(normalizedStaging, rawName));
        if (!p.isWithin(normalizedStaging, resolved)) {
          throw FormatException('Zip-Slip path rejected: ${entry.name}');
        }
        if (entry.isFile) {
          final outFile = File(resolved);
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(entry.content as List<int>, flush: true);
        }
      }

      final manifestFile = File(p.join(stagingDir.path, manifestFileName));
      if (!await manifestFile.exists()) {
        throw const FormatException(
          'ZIP archive is missing ml_form_manifest.json',
        );
      }
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('ML manifest root must be a JSON object');
      }
      final manifest = MlFormManifest.fromJson(decoded);

      await _verifyManifestFilesInDir(stagingDir, manifest);
      await _validateDataAssets(stagingDir, manifest);
      final loaded =
          await _activateStagingDirectory(root, stagingDir, manifest);
      final cachedVersions = await _scanInstalledVersions(root);
      final latestRemote = previousStatus.remoteVersions.isNotEmpty
          ? previousStatus.remoteVersions.first
          : null;
      status.value = MlModelStatus(
        state: MlModelLifecycleState.ready,
        progress: 1.0,
        installedManifest: loaded,
        availableUpdate:
            latestRemote != null && latestRemote.modelVersion != loaded.modelVersion
                ? latestRemote
                : null,
        installedVersions: cachedVersions,
        remoteVersions: previousStatus.remoteVersions,
      );
    } catch (e) {
      await _safeDeleteDir(stagingDir);
      if (previousStatus.installedManifest != null && _backend.isLoaded) {
        status.value = previousStatus.copyWith(
          state: MlModelLifecycleState.ready,
          errorMessage: '$e',
        );
      } else {
        status.value = MlModelStatus(
          state: MlModelLifecycleState.error,
          installedVersions: previousStatus.installedVersions,
          remoteVersions: previousStatus.remoteVersions,
          errorMessage: '$e',
        );
      }
      rethrow;
    } finally {
      _busy = false;
    }
  }

  /// Disposes the active ONNX session and removes all local model files.
  Future<void> deleteModel() async {
    if (_busy) return;
    _busy = true;
    try {
      status.value = MlModelStatus(
        state: _backend.isSupported
            ? MlModelLifecycleState.notInstalled
            : MlModelLifecycleState.unsupported,
        remoteVersions: status.value.remoteVersions,
      );
      await _waitForInFlightInferences();
      await _backend.dispose();
      _embeddingIndex = null;
      _labelsBySpecies = null;
      _flatLabels = null;

      final root = await _resolveRootDir();
      await _safeDeleteDir(Directory(p.join(root.path, 'active')));
      await _safeDeleteDir(Directory(p.join(root.path, '.staging')));
      await _safeDeleteDir(Directory(p.join(root.path, '.backup')));
      await _safeDeleteDir(Directory(p.join(root.path, 'versions')));
    } finally {
      _busy = false;
    }
  }

  /// Runs local inference on [frame] for [pokemonId] and matches against
  /// [candidateForms].
  Future<MlFormMatch?> classifySprite({
    required int pokemonId,
    required CapturedFrame frame,
    required List<String> candidateForms,
    required double minConfidence,
    ScreenRegion? spriteRegion,
    bool isPreCropped = false,
  }) async {
    final manifest = status.value.installedManifest;
    if (_busy || manifest == null || !isReady || candidateForms.length < 2) {
      return null;
    }

    final tensor = MlImagePreprocessor.preprocess(
      frame,
      manifest,
      spriteRegion: spriteRegion,
      isPreCropped: isPreCropped,
    );
    if (tensor == null) return null;

    final shape = manifest.inputLayout == MlInputLayout.nchw
        ? [1, 3, manifest.inputHeight, manifest.inputWidth]
        : [1, manifest.inputHeight, manifest.inputWidth, 3];

    Float32List? output;
    _inFlightInferences++;
    try {
      output = await _backend.runInference(tensor, shape);
    } catch (_) {
      return null;
    } finally {
      _inFlightInferences--;
      if (_inFlightInferences == 0) {
        final completer = _idleCompleter;
        _idleCompleter = null;
        if (completer != null && !completer.isCompleted) {
          completer.complete();
        }
      }
    }
    if (output == null || output.isEmpty) return null;

    if (manifest.mode == MlModelMode.embedding) {
      final index = _embeddingIndex;
      if (index == null) return null;
      return index.matchSpecies(
        pokemonId: pokemonId,
        queryVector: output,
        candidateForms: candidateForms,
        minConfidence: minConfidence,
      );
    }

    return _matchClassifierLogits(
      pokemonId: pokemonId,
      logits: output,
      candidateForms: candidateForms,
      minConfidence: minConfidence,
    );
  }

  MlFormMatch? _matchClassifierLogits({
    required int pokemonId,
    required Float32List logits,
    required List<String> candidateForms,
    required double minConfidence,
  }) {
    final labels = _labelsBySpecies?[pokemonId] ?? _flatLabels;
    if (labels == null || labels.isEmpty) return null;
    final count = math.min(logits.length, labels.length);
    if (count == 0) return null;

    final candidateSet = candidateForms.toSet();
    double maxLogit = double.negativeInfinity;
    for (int i = 0; i < count; i++) {
      if (candidateSet.contains(labels[i]) && logits[i] > maxLogit) {
        maxLogit = logits[i];
      }
    }
    if (maxLogit.isInfinite) return null;

    double expSum = 0.0;
    String? bestLabel;
    double bestExp = 0.0;
    for (int i = 0; i < count; i++) {
      if (!candidateSet.contains(labels[i])) continue;
      final e = math.exp(logits[i] - maxLogit);
      expSum += e;
      if (e > bestExp) {
        bestExp = e;
        bestLabel = labels[i];
      }
    }
    if (bestLabel == null || expSum <= 0.0) return null;
    final prob = bestExp / expSum;
    if (prob < minConfidence) return null;
    return MlFormMatch(formName: bestLabel, confidence: prob);
  }

  Future<void> _validateDataAssets(
    Directory dir,
    MlFormManifest manifest,
  ) async {
    if (manifest.mode == MlModelMode.embedding) {
      final bytes = await File(p.join(dir.path, manifest.embeddingsFile!))
          .readAsBytes();
      final index = FormEmbeddingIndex.fromBytes(bytes);
      if (index.embeddingDim != manifest.embeddingDim) {
        throw FormatException(
          'Embedding dimension mismatch: manifest=${manifest.embeddingDim}, '
          'index=${index.embeddingDim}',
        );
      }
    } else {
      final raw = await File(p.join(dir.path, manifest.labelsFile!))
          .readAsString();
      _parseLabelsJson(raw);
    }
  }

  Future<MlFormManifest> _loadFromDirectory(Directory dir) async {
    final manifestFile = File(p.join(dir.path, manifestFileName));
    final decoded = jsonDecode(await manifestFile.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ML manifest root must be a JSON object');
    }
    final manifest = MlFormManifest.fromJson(decoded);
    final modelPath = p.join(dir.path, manifest.modelFile);

    if (manifest.mode == MlModelMode.embedding) {
      final bytes =
          await File(p.join(dir.path, manifest.embeddingsFile!)).readAsBytes();
      final index = FormEmbeddingIndex.fromBytes(bytes);
      await _backend.loadModel(modelPath, manifest);
      _embeddingIndex = index;
      _labelsBySpecies = null;
      _flatLabels = null;
    } else {
      final raw =
          await File(p.join(dir.path, manifest.labelsFile!)).readAsString();
      final parsed = _parseLabelsJson(raw);
      await _backend.loadModel(modelPath, manifest);
      _embeddingIndex = null;
      _labelsBySpecies = parsed.bySpecies;
      _flatLabels = parsed.flat;
    }
    return manifest;
  }

  static ({Map<int, List<String>>? bySpecies, List<String>? flat})
      _parseLabelsJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return (
        bySpecies: null,
        flat: decoded.map((e) => e.toString()).toList(growable: false),
      );
    }
    if (decoded is Map) {
      final bySpecies = <int, List<String>>{};
      decoded.forEach((key, val) {
        final pid = int.tryParse(key.toString());
        if (pid != null && val is List) {
          bySpecies[pid] = val.map((e) => e.toString()).toList(growable: false);
        }
      });
      if (bySpecies.isEmpty) {
        throw const FormatException('labels.json map contains no valid species');
      }
      return (bySpecies: bySpecies, flat: null);
    }
    throw const FormatException('labels.json must be a JSON list or map');
  }

  Future<void> _verifyManifestFilesInDir(
    Directory dir,
    MlFormManifest manifest,
  ) async {
    final modelFile = File(p.join(dir.path, manifest.modelFile));
    if (!await modelFile.exists()) {
      throw FormatException('Missing ${manifest.modelFile}');
    }
    final actualModelHash = await _computeFileSha256(modelFile);
    if (actualModelHash != manifest.modelSha256) {
      throw FormatException('SHA-256 mismatch for ${manifest.modelFile}');
    }

    if (manifest.mode == MlModelMode.embedding) {
      final embFile = File(p.join(dir.path, manifest.embeddingsFile!));
      if (!await embFile.exists()) {
        throw FormatException('Missing ${manifest.embeddingsFile}');
      }
      final actualEmbHash = await _computeFileSha256(embFile);
      if (actualEmbHash != manifest.embeddingsSha256) {
        throw FormatException('SHA-256 mismatch for ${manifest.embeddingsFile}');
      }
    } else {
      final labelsFile = File(p.join(dir.path, manifest.labelsFile!));
      if (!await labelsFile.exists()) {
        throw FormatException('Missing ${manifest.labelsFile}');
      }
      final actualLabelsHash = await _computeFileSha256(labelsFile);
      if (actualLabelsHash != manifest.labelsSha256) {
        throw FormatException('SHA-256 mismatch for ${manifest.labelsFile}');
      }
    }
  }

  /// Atomically swaps [staging] into `active/`, loads it via the backend, and
  /// rolls back to `.backup/` (reloading the previous model) if loading fails.
  Future<MlFormManifest> _activateStagingDirectory(
    Directory root,
    Directory staging,
    MlFormManifest expectedManifest,
  ) async {
    final active = Directory(p.join(root.path, 'active'));
    final backup = Directory(p.join(root.path, '.backup'));
    await _safeDeleteDir(backup);

    final hadActive = await active.exists();
    bool swappedToActive = false;
    try {
      await _waitForInFlightInferences();
      await _backend.dispose();
      if (hadActive) {
        await active.rename(backup.path);
      }
      await staging.rename(active.path);
      swappedToActive = true;

      final loaded = await _loadFromDirectory(active);
      await _safeDeleteDir(backup);
      await _cacheVersionDirectory(root, active, loaded);
      return loaded;
    } catch (_) {
      if (swappedToActive) {
        await _safeDeleteDir(active);
      }
      if (hadActive && await backup.exists()) {
        try {
          await backup.rename(active.path);
          await _loadFromDirectory(active);
        } catch (_) {}
      }
      rethrow;
    }
  }

  String _safeVersionDirName(String version) {
    final sanitized = version
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')
        .replaceAll('..', '_');
    if (sanitized.isEmpty || sanitized == '.' || sanitized == '..') {
      final digest = sha256.convert(utf8.encode(version)).toString();
      return 'v_${digest.substring(0, 12)}';
    }
    return sanitized;
  }

  Future<Directory?> _resolveVersionDir(
    Directory root,
    String modelVersion,
  ) async {
    final versionsRoot = Directory(p.join(root.path, 'versions'));
    final normalizedRoot = p.normalize(p.absolute(versionsRoot.path));
    final dirName = _safeVersionDirName(modelVersion);
    final candidatePath = p.normalize(p.join(normalizedRoot, dirName));
    if (!p.isWithin(normalizedRoot, candidatePath)) return null;
    return Directory(candidatePath);
  }

  Future<void> _cacheVersionDirectory(
    Directory root,
    Directory sourceDir,
    MlFormManifest manifest,
  ) async {
    try {
      final targetDir = await _resolveVersionDir(root, manifest.modelVersion);
      if (targetDir == null) return;
      final tmpDir = Directory('${targetDir.path}.tmp');
      await _safeDeleteDir(tmpDir);
      await _copyDirectoryContents(sourceDir, tmpDir);
      await _safeDeleteDir(targetDir);
      await tmpDir.rename(targetDir.path);
    } catch (_) {
      // Best-effort version caching must not fail an otherwise valid activation.
    }
  }

  Future<Directory?> _findVerifiedCachedVersionDir(
    Directory root,
    MlFormManifest expected,
  ) async {
    final dir = await _resolveVersionDir(root, expected.modelVersion);
    if (dir == null || !await dir.exists()) return null;
    try {
      await _verifyManifestFilesInDir(dir, expected);
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<List<MlFormManifest>> _scanInstalledVersions(Directory root) async {
    final versionsRoot = Directory(p.join(root.path, 'versions'));
    if (!await versionsRoot.exists()) return const [];
    final results = <MlFormManifest>[];
    final seen = <String>{};
    await for (final entity in versionsRoot.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final manifestFile = File(p.join(entity.path, manifestFileName));
      if (!await manifestFile.exists()) continue;
      try {
        final decoded = jsonDecode(await manifestFile.readAsString());
        if (decoded is! Map<String, dynamic>) continue;
        final manifest = MlFormManifest.fromJson(decoded);
        if (seen.add(manifest.modelVersion)) {
          results.add(manifest);
        }
      } catch (_) {
        // Ignore corrupt/incomplete cached version directories.
      }
    }
    results.sort((a, b) => b.modelVersion.compareTo(a.modelVersion));
    return List<MlFormManifest>.unmodifiable(results);
  }

  Future<void> _copyDirectoryContents(Directory src, Directory dst) async {
    await dst.create(recursive: true);
    await for (final entity in src.list(followLinks: false)) {
      final name = p.basename(entity.path);
      final targetPath = p.join(dst.path, name);
      if (entity is File) {
        await entity.copy(targetPath);
      } else if (entity is Directory) {
        await _copyDirectoryContents(entity, Directory(targetPath));
      }
    }
  }

  static Future<String> _computeFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  }

  static Future<void> _safeDeleteDir(Directory? dir) async {
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
