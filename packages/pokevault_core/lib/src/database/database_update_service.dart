import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:universal_io/io.dart';
import 'db_update_manifest.dart';

/// Exception thrown when an OTA database update fails verification or staging.
class DbUpdateException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetworkError;

  DbUpdateException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  @override
  String toString() => 'DbUpdateException: $message';
}

/// Result of checking remote `manifest.json` against local database state.
class DbUpdateCheckResult {
  final DbUpdateManifest manifest;
  final DbUpdateLocalState localState;
  final DbVersionEntry? availableVersion;
  final bool isPinned;

  const DbUpdateCheckResult({
    required this.manifest,
    required this.localState,
    required this.availableVersion,
    required this.isPinned,
  });

  bool get hasUpdate => availableVersion != null;
}

/// Pure-Dart service managing Over-the-Air (OTA) `pokedex.sqlite` updates,
/// cryptographic verification, atomic swaps, rollbacks, and Cloud-Sync pins.
class DatabaseUpdateService {
  static const int minSupportedSchemaVersion = 1;
  static const int supportedSchemaVersion = 1;
  @visibleForTesting
  static int? supportedSchemaVersionOverride;
  static int get effectiveSupportedSchemaVersion =>
      supportedSchemaVersionOverride ?? supportedSchemaVersion;
  static const int maxGzipDownloadBytes = 256 * 1024 * 1024;
  static const int maxSqliteDecompressedBytes = 512 * 1024 * 1024;
  static const int _sinkFlushIntervalBytes = 256 * 1024;
  static const String defaultManifestUrl =
      'https://github.com/RaptorClash/pokevault/releases/download/data-latest/manifest.json';

  static final Map<String, Future<void>> _stateLocks = {};
  static final Map<String, Future<void>> _downloadLocks = {};
  static int _tmpNonce = 0;

  static String _nextUniqueSuffix() {
    _tmpNonce = (_tmpNonce + 1) & 0x7fffffff;
    return '$pid.${DateTime.now().microsecondsSinceEpoch}.$_tmpNonce.tmp';
  }

  static void _validateDownloadUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return;
    final host = uri.host.toLowerCase();
    if (scheme == 'http' &&
        (host == 'localhost' || host == '127.0.0.1' || host == '::1')) {
      return;
    }
    throw DbUpdateException(
      'Insecure or unsupported download URL scheme: ${uri.toString()}',
    );
  }

  static bool isSchemaCompatible(int schemaVersion) =>
      schemaVersion >= minSupportedSchemaVersion &&
      schemaVersion <= effectiveSupportedSchemaVersion;

  static const String stateFileName = 'db_update_state.json';
  static const String activeDbFileName = 'pokedex.sqlite';
  static const String pendingDbFileName = 'pokedex.sqlite.pending';
  static const String backupDbFileName = 'pokedex.sqlite.bak';
  static const String tempGzFileName = 'pokedex.sqlite.gz.tmp';

  final String databaseDirectory;
  http.Client? _httpClient;
  final bool _ownsHttpClient;
  final DatabaseFactory _databaseFactory;
  final String manifestUrl;
  final void Function(String message)? onLog;
  @visibleForTesting
  int? maxDownloadBytesOverride;
  @visibleForTesting
  int? maxDecompressedBytesOverride;

  DatabaseUpdateService({
    required this.databaseDirectory,
    http.Client? httpClient,
    DatabaseFactory? databaseFactory,
    this.manifestUrl = defaultManifestUrl,
    this.onLog,
    this.maxDownloadBytesOverride,
    this.maxDecompressedBytesOverride,
  }) : _httpClient = httpClient,
       _ownsHttpClient = httpClient == null,
       _databaseFactory = databaseFactory ?? _defaultFfiFactory();

  http.Client get _client => _httpClient ??= http.Client();

  static DatabaseFactory _defaultFfiFactory() {
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }

  String get stateFilePath => p.join(databaseDirectory, stateFileName);
  String get activeDbPath => p.join(databaseDirectory, activeDbFileName);
  String get pendingDbPath => p.join(databaseDirectory, pendingDbFileName);
  String get backupDbPath => p.join(databaseDirectory, backupDbFileName);
  String get tempGzPath => p.join(databaseDirectory, tempGzFileName);

  void dispose() {
    if (_ownsHttpClient && _httpClient != null) {
      try {
        _httpClient!.close();
      } catch (_) {}
      _httpClient = null;
    }
  }

  String get _lockKey =>
      databaseDirectory.isEmpty ? '' : p.normalize(databaseDirectory).toLowerCase();

  Future<T> _runWithLock<T>(
    Map<String, Future<void>> lockMap,
    Future<T> Function() action,
  ) {
    final key = _lockKey;
    final previous = lockMap[key] ?? Future<void>.value();
    final done = Completer<void>();
    lockMap[key] = previous.whenComplete(() => done.future);
    return previous.then((_) => action()).whenComplete(() {
      if (!done.isCompleted) done.complete();
    });
  }

  Future<T> _runStateLocked<T>(Future<T> Function() action) =>
      _runWithLock(_stateLocks, action);

  Future<T> _runDownloadLocked<T>(Future<T> Function() action) =>
      _runWithLock(_downloadLocks, action);

  Future<DbUpdateLocalState> _loadLocalStateUnlocked() async {
    if (databaseDirectory.isEmpty) return const DbUpdateLocalState();
    final file = File(stateFilePath);
    if (!await file.exists()) return const DbUpdateLocalState();
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return DbUpdateLocalState.fromJson(decoded);
      }
    } catch (e) {
      onLog?.call('Failed to read $stateFileName: $e');
    }
    return const DbUpdateLocalState();
  }

  Future<void> _saveLocalStateUnlocked(DbUpdateLocalState state) async {
    if (databaseDirectory.isEmpty) return;
    final dir = Directory(databaseDirectory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final tmp = File('$stateFilePath.${_nextUniqueSuffix()}');
    try {
      await tmp.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(state.toJson())}\n',
      );
      await tmp.rename(stateFilePath);
    } finally {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
    }
  }

  Future<DbUpdateLocalState> loadLocalState() =>
      _runStateLocked(_loadLocalStateUnlocked);

  Future<void> saveLocalState(DbUpdateLocalState state) =>
      _runStateLocked(() => _saveLocalStateUnlocked(state));

  /// Fetches and parses remote `manifest.json` with a 15-second timeout.
  Future<DbUpdateManifest> fetchManifest() async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 15));
    } on SocketException catch (e) {
      throw DbUpdateException('Network error: $e', isNetworkError: true);
    } on TimeoutException catch (e) {
      throw DbUpdateException('Request timed out: $e', isNetworkError: true);
    } on http.ClientException catch (e) {
      throw DbUpdateException('HTTP client error: $e', isNetworkError: true);
    }

    if (response.statusCode != 200) {
      throw DbUpdateException(
        'Manifest download failed with HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw DbUpdateException('Invalid manifest JSON root');
    }
    return DbUpdateManifest.fromJson(decoded);
  }

  /// Checks remote `manifest.json` against local active/pinned state.
  ///
  /// When [ignorePin] is true (or [localState.pinnedVersion] is null), evaluates
  /// the latest compatible snapshot. When pinned to a specific remote version
  /// that is not yet active, returns that target version so devices syncing a
  /// pin automatically fetch it.
  Future<DbUpdateCheckResult> checkForUpdate({
    bool ignorePin = false,
    bool skipFailedVersion = false,
  }) async {
    final manifest = await fetchManifest();
    final local = await _runStateLocked(() async {
      final fresh = await _loadLocalStateUnlocked();
      final updated = fresh.copyWith(
        lastCheckedAt: DateTime.now().toUtc().toIso8601String(),
      );
      await _saveLocalStateUnlocked(updated);
      return updated;
    });

    final pin = ignorePin ? null : local.pinnedVersion;
    if (pin != null && pin.isNotEmpty) {
      if (pin == DbUpdateLocalState.bundledVersionId) {
        return DbUpdateCheckResult(
          manifest: manifest,
          localState: local,
          availableVersion: null,
          isPinned: true,
        );
      }
      final target = manifest.findVersion(pin);
      final alreadyPending =
          target != null &&
          local.pendingVersion == target.version &&
          File(pendingDbPath).existsSync();
      final isFailed =
          skipFailedVersion &&
          target != null &&
          local.failedVersion == target.version;
      final needsTarget =
          target != null &&
          target.isCompatibleWith(
            effectiveSupportedSchemaVersion,
            minSupportedSchemaVersion: minSupportedSchemaVersion,
          ) &&
          !alreadyPending &&
          !isFailed &&
          (local.activeVersion != target.version ||
              (target.sha256Sqlite.isNotEmpty &&
                  local.activeSha256 != target.sha256Sqlite));
      return DbUpdateCheckResult(
        manifest: manifest,
        localState: local,
        availableVersion: needsTarget ? target : null,
        isPinned: true,
      );
    }

    final latest = manifest.latestCompatible(
      effectiveSupportedSchemaVersion,
      minSupportedSchemaVersion: minSupportedSchemaVersion,
    );
    if (latest == null) {
      return DbUpdateCheckResult(
        manifest: manifest,
        localState: local,
        availableVersion: null,
        isPinned: false,
      );
    }

    final alreadyActive =
        local.activeVersion == latest.version &&
        (latest.sha256Sqlite.isEmpty ||
            local.activeSha256 == latest.sha256Sqlite);
    final alreadyPending =
        local.pendingVersion == latest.version &&
        File(pendingDbPath).existsSync();
    final isFailed = skipFailedVersion && local.failedVersion == latest.version;

    return DbUpdateCheckResult(
      manifest: manifest,
      localState: local,
      availableVersion: (alreadyActive || alreadyPending || isFailed)
          ? null
          : latest,
      isPinned: false,
    );
  }

  /// Downloads [entry] via streaming I/O, verifies SHA-256 (gzip + sqlite) and
  /// SQLite `PRAGMA quick_check`, and stages `pokedex.sqlite.pending` without
  /// touching the active database.
  Future<void> downloadAndStageVersion(
    DbVersionEntry entry, {
    void Function(double progress)? onProgress,
    Duration streamTimeout = const Duration(seconds: 45),
  }) {
    return _runDownloadLocked(() async {
      if (!entry.isCompatibleWith(
        effectiveSupportedSchemaVersion,
        minSupportedSchemaVersion: minSupportedSchemaVersion,
      )) {
        throw DbUpdateException(
          'Database version ${entry.version} requires schema v${entry.schemaVersion} (app supports v$minSupportedSchemaVersion..v$effectiveSupportedSchemaVersion)',
        );
      }
      final expectedGzSha = entry.sha256Gzip.trim();
      final expectedSqliteSha = entry.sha256Sqlite.trim();
      if (expectedGzSha.isEmpty || expectedSqliteSha.isEmpty) {
        throw DbUpdateException(
          'Manifest entry ${entry.version} is missing required SHA-256 checksums',
        );
      }

      final dir = Directory(databaseDirectory);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final tmpSuffix = _nextUniqueSuffix();
      final tmpGzFile = File('${p.join(databaseDirectory, 'pokedex.sqlite.gz')}.$tmpSuffix');
      final stagedPendingTmp = File('$pendingDbPath.$tmpSuffix');
      final stagedPending = File(pendingDbPath);

      try {
        final downloadUri = Uri.parse(entry.downloadUrl);
        _validateDownloadUri(downloadUri);
        final req = http.Request('GET', downloadUri);
        final http.StreamedResponse streamed;
        try {
          streamed = await _client
              .send(req)
              .timeout(const Duration(seconds: 30));
        } on SocketException catch (e) {
          throw DbUpdateException('Network error: $e', isNetworkError: true);
        } on TimeoutException catch (e) {
          throw DbUpdateException('Request timed out: $e', isNetworkError: true);
        } on http.ClientException catch (e) {
          throw DbUpdateException('HTTP client error: $e', isNetworkError: true);
        }
        if (streamed.statusCode != 200) {
          try {
            await streamed.stream.drain<void>();
          } catch (_) {}
          throw DbUpdateException(
            'Asset download failed with HTTP ${streamed.statusCode}',
            statusCode: streamed.statusCode,
          );
        }

        final maxGzAllowed = maxDownloadBytesOverride ?? maxGzipDownloadBytes;
        final totalBytes = streamed.contentLength ?? entry.sizeBytesGzip;
        if (totalBytes > maxGzAllowed) {
          try {
            await streamed.stream.drain<void>();
          } catch (_) {}
          throw DbUpdateException(
            'Asset download exceeds maximum allowed size ($totalBytes > $maxGzAllowed bytes)',
          );
        }

        var receivedBytes = 0;
        var bytesSinceFlush = 0;
        final gzDigestSink = _DigestSink();
        final gzHashInput = sha256.startChunkedConversion(gzDigestSink);
        final gzSink = tmpGzFile.openWrite();
        try {
          await for (final chunk in streamed.stream.timeout(streamTimeout)) {
            receivedBytes += chunk.length;
            if (receivedBytes > maxGzAllowed) {
              throw DbUpdateException(
                'Asset download exceeded maximum allowed size ($receivedBytes > $maxGzAllowed bytes)',
              );
            }
            gzSink.add(chunk);
            gzHashInput.add(chunk);
            bytesSinceFlush += chunk.length;
            if (bytesSinceFlush >= _sinkFlushIntervalBytes) {
              bytesSinceFlush = 0;
              await gzSink.flush();
            }
            if (totalBytes > 0) {
              onProgress?.call((receivedBytes / totalBytes).clamp(0.0, 1.0));
            }
          }
          await gzSink.flush();
        } on DbUpdateException {
          rethrow;
        } on SocketException catch (e) {
          throw DbUpdateException('Network error: $e', isNetworkError: true);
        } on TimeoutException catch (e) {
          throw DbUpdateException('Download stream timed out: $e', isNetworkError: true);
        } on http.ClientException catch (e) {
          throw DbUpdateException('HTTP client error: $e', isNetworkError: true);
        } finally {
          gzHashInput.close();
          await gzSink.close();
        }

        final actualGzHash = gzDigestSink.value.toString();
        if (actualGzHash.toLowerCase() != expectedGzSha.toLowerCase()) {
          throw DbUpdateException(
            'GZip SHA-256 mismatch for ${entry.version} (expected $expectedGzSha, got $actualGzHash)',
          );
        }

        final maxSqliteAllowed =
            maxDecompressedBytesOverride ?? maxSqliteDecompressedBytes;
        var decompressedBytes = 0;
        var decompressedSinceFlush = 0;
        final sqliteDigestSink = _DigestSink();
        final sqliteHashInput = sha256.startChunkedConversion(sqliteDigestSink);
        final sqliteSink = stagedPendingTmp.openWrite();
        try {
          await for (final chunk
              in tmpGzFile.openRead().transform(gzip.decoder)) {
            decompressedBytes += chunk.length;
            if (decompressedBytes > maxSqliteAllowed) {
              throw DbUpdateException(
                'Decompressed SQLite payload exceeded maximum allowed size ($decompressedBytes > $maxSqliteAllowed bytes)',
              );
            }
            sqliteSink.add(chunk);
            sqliteHashInput.add(chunk);
            decompressedSinceFlush += chunk.length;
            if (decompressedSinceFlush >= _sinkFlushIntervalBytes) {
              decompressedSinceFlush = 0;
              await sqliteSink.flush();
            }
          }
          await sqliteSink.flush();
        } catch (e) {
          if (e is DbUpdateException) rethrow;
          throw DbUpdateException('Failed to decompress GZip archive: $e');
        } finally {
          sqliteHashInput.close();
          await sqliteSink.close();
        }

        final actualSqliteHash = sqliteDigestSink.value.toString();
        if (actualSqliteHash.toLowerCase() != expectedSqliteSha.toLowerCase()) {
          throw DbUpdateException(
            'SQLite SHA-256 mismatch for ${entry.version} (expected $expectedSqliteSha, got $actualSqliteHash)',
          );
        }

        // Verify SQLite integrity before promoting to .pending
        await _verifySqliteQuickCheck(stagedPendingTmp.path);

        await _runStateLocked(() async {
          if (await stagedPending.exists()) {
            await stagedPending.delete();
          }
          await stagedPendingTmp.rename(pendingDbPath);

          final local = await _loadLocalStateUnlocked();
          await _saveLocalStateUnlocked(
            local.copyWith(
              pendingVersion: entry.version,
              pendingSha256: actualSqliteHash,
              pendingSchemaVersion: entry.schemaVersion,
              pendingResetToBundled: false,
              clearFailedVersion: true,
            ),
          );
        });
        onProgress?.call(1.0);
      } finally {
        if (await tmpGzFile.exists()) {
          try {
            await tmpGzFile.delete();
          } catch (_) {}
        }
        if (await stagedPendingTmp.exists()) {
          try {
            await stagedPendingTmp.delete();
          } catch (_) {}
        }
      }
    });
  }

  Future<void> _verifySqliteQuickCheck(String sqlitePath) async {
    Database? db;
    try {
      db = await _databaseFactory.openDatabase(
        sqlitePath,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final check = await db.rawQuery('PRAGMA quick_check;');
      final value = check.isNotEmpty ? check.first.values.first?.toString() : '';
      if (value?.toLowerCase() != 'ok') {
        throw DbUpdateException('PRAGMA quick_check failed: $value');
      }
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='pokemon'",
      );
      if (tables.isEmpty) {
        throw DbUpdateException('Missing required pokemon table in downloaded DB');
      }
    } catch (e) {
      if (e is DbUpdateException) rethrow;
      throw DbUpdateException('SQLite validation failed: $e');
    } finally {
      if (db != null && db.isOpen) {
        await db.close();
      }
    }
  }

  /// Atomically swaps `pokedex.sqlite.pending` into `pokedex.sqlite`, keeping `.bak`.
  /// Must be called while no database connection holds `pokedex.sqlite` open.
  Future<bool> applyPendingUpdateIfPresent() => _runStateLocked(() async {
    final pendingFile = File(pendingDbPath);
    if (!await pendingFile.exists()) {
      final local = await _loadLocalStateUnlocked();
      if (local.pendingVersion != null ||
          local.pendingSha256 != null ||
          local.pendingSchemaVersion != null) {
        await _saveLocalStateUnlocked(
          local.copyWith(
            clearPendingVersion: true,
            clearPendingSha256: true,
            clearPendingSchemaVersion: true,
          ),
        );
      }
      return false;
    }

    final local = await _loadLocalStateUnlocked();
    final pendingSchema = local.pendingSchemaVersion;
    if (pendingSchema != null && !isSchemaCompatible(pendingSchema)) {
      await pendingFile.delete();
      await _saveLocalStateUnlocked(
        local.copyWith(
          clearPendingVersion: true,
          clearPendingSha256: true,
          clearPendingSchemaVersion: true,
        ),
      );
      return false;
    }

    final activeFile = File(activeDbPath);
    final backupFile = File(backupDbPath);
    final prevBackupPath = '$backupDbPath.prev';
    final prevBackupFile = File(prevBackupPath);

    await _deleteWalFiles(activeDbPath, throwOnError: true);

    var movedExistingBackup = false;
    if (await activeFile.exists()) {
      if (await prevBackupFile.exists()) {
        await prevBackupFile.delete();
      }
      if (await backupFile.exists()) {
        await backupFile.rename(prevBackupPath);
        movedExistingBackup = true;
      }
      try {
        await activeFile.rename(backupDbPath);
      } catch (e) {
        if (movedExistingBackup &&
            !await backupFile.exists() &&
            await prevBackupFile.exists()) {
          try {
            await prevBackupFile.rename(backupDbPath);
          } catch (_) {}
        }
        rethrow;
      }
    }

    try {
      await pendingFile.rename(activeDbPath);
    } catch (e) {
      if (!await activeFile.exists() && await backupFile.exists()) {
        try {
          await backupFile.rename(activeDbPath);
        } catch (_) {}
      }
      if (movedExistingBackup &&
          !await backupFile.exists() &&
          await prevBackupFile.exists()) {
        try {
          await prevBackupFile.rename(backupDbPath);
        } catch (_) {}
      }
      rethrow;
    }

    if (movedExistingBackup && await prevBackupFile.exists()) {
      try {
        await prevBackupFile.delete();
      } catch (_) {}
    }

    await _saveLocalStateUnlocked(
      local.copyWith(
        previousVersion: local.activeVersion,
        previousSha256: local.activeSha256,
        clearPreviousSha256: local.activeSha256 == null,
        previousSchemaVersion: local.activeSchemaVersion,
        activeVersion: local.pendingVersion ?? local.activeVersion,
        activeSha256: local.pendingSha256,
        activeSchemaVersion:
            local.pendingSchemaVersion ?? effectiveSupportedSchemaVersion,
        clearPendingVersion: true,
        clearPendingSha256: true,
        clearPendingSchemaVersion: true,
        pendingResetToBundled: false,
        clearFailedVersion: true,
      ),
    );
    return true;
  });

  /// Restores `pokedex.sqlite.bak` if present (used when opening an OTA DB fails).
  Future<bool> rollbackFromBackupIfNeeded() => _runStateLocked(() async {
    final backupFile = File(backupDbPath);
    if (!await backupFile.exists()) return false;

    final activeFile = File(activeDbPath);
    await _deleteWalFiles(activeDbPath);
    if (await activeFile.exists()) {
      await activeFile.delete();
    }
    await backupFile.rename(activeDbPath);

    final local = await _loadLocalStateUnlocked();
    final brokenVersion =
        local.activeVersion != DbUpdateLocalState.bundledVersionId
            ? local.activeVersion
            : null;
    final restoredVersion =
        local.previousVersion ?? DbUpdateLocalState.bundledVersionId;
    final restoredSchema =
        local.previousSchemaVersion ?? effectiveSupportedSchemaVersion;
    await _saveLocalStateUnlocked(
      local.copyWith(
        activeVersion: restoredVersion,
        activeSha256: local.previousSha256,
        clearActiveSha256: local.previousSha256 == null,
        activeSchemaVersion: restoredSchema,
        clearPreviousVersion: true,
        clearPreviousSha256: true,
        clearPreviousSchemaVersion: true,
        clearPendingVersion: true,
        clearPendingSha256: true,
        clearPendingSchemaVersion: true,
        pendingResetToBundled: false,
        failedVersion: brokenVersion,
        clearFailedVersion: brokenVersion == null,
      ),
    );
    return true;
  });

  /// Marks the local database to be reset to the bundled asset on next init/reload.
  Future<void> stageResetToBundled({
    bool pinBundled = true,
    bool updatePrefsTimestamp = true,
  }) =>
      _runStateLocked(() async {
        final pendingFile = File(pendingDbPath);
        if (await pendingFile.exists()) {
          await pendingFile.delete();
        }
        final local = await _loadLocalStateUnlocked();
        await _saveLocalStateUnlocked(
          local.copyWith(
            clearPendingVersion: true,
            clearPendingSha256: true,
            clearPendingSchemaVersion: true,
            pendingResetToBundled: true,
            pinnedVersion:
                pinBundled ? DbUpdateLocalState.bundledVersionId : null,
            clearPinnedVersion: !pinBundled,
            prefsUpdatedAtMs: updatePrefsTimestamp
                ? DateTime.now().millisecondsSinceEpoch
                : null,
          ),
        );
      });

  Future<void> markBundledActive({
    bool clearPending = true,
    bool clearIncompatiblePin = false,
  }) =>
      _runStateLocked(() async {
        final local = await _loadLocalStateUnlocked();
        await _saveLocalStateUnlocked(
          local.copyWith(
            activeVersion: DbUpdateLocalState.bundledVersionId,
            clearActiveSha256: true,
            activeSchemaVersion: effectiveSupportedSchemaVersion,
            clearPreviousVersion: true,
            clearPreviousSha256: true,
            clearPreviousSchemaVersion: true,
            clearPendingVersion: clearPending,
            clearPendingSha256: clearPending,
            clearPendingSchemaVersion: clearPending,
            pendingResetToBundled: false,
            clearPinnedVersion: clearIncompatiblePin,
            prefsUpdatedAtMs: clearIncompatiblePin
                ? DateTime.now().millisecondsSinceEpoch
                : null,
          ),
        );
      });

  Future<DbUpdateLocalState> setAutoUpdateEnabled(bool enabled) =>
      _runStateLocked(() async {
        final local = await _loadLocalStateUnlocked();
        final next = local.copyWith(
          autoUpdateEnabled: enabled,
          prefsUpdatedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        await _saveLocalStateUnlocked(next);
        return next;
      });

  Future<DbUpdateLocalState> setPinnedVersion(
    String? version, {
    String? preservePendingVersion,
  }) =>
      _runStateLocked(() async {
        final local = await _loadLocalStateUnlocked();
        final normalized = (version == null || version.trim().isEmpty)
            ? null
            : version.trim();
        final clearReset =
            normalized != DbUpdateLocalState.bundledVersionId &&
            local.pendingResetToBundled;
        final clearStalePending =
            local.pendingVersion != null &&
            local.pendingVersion != normalized &&
            local.pendingVersion != preservePendingVersion;

        if (clearStalePending) {
          final pendingFile = File(pendingDbPath);
          if (await pendingFile.exists()) {
            try {
              await pendingFile.delete();
            } catch (_) {}
          }
        }

        final next = local.copyWith(
          pinnedVersion: normalized,
          clearPinnedVersion: normalized == null,
          pendingResetToBundled: clearReset ? false : null,
          clearPendingVersion: clearStalePending,
          clearPendingSha256: clearStalePending,
          clearPendingSchemaVersion: clearStalePending,
          prefsUpdatedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        await _saveLocalStateUnlocked(next);
        return next;
      });

  /// Atomically merges remote Cloud-Sync [remotePrefs] using Last-Write-Wins
  /// and cleans up any obsolete staged reset/pending artifacts if the pin changed.
  Future<({DbUpdateLocalState state, bool changed})> mergeRemotePrefs(
    DbUpdatePrefs remotePrefs,
  ) =>
      _runStateLocked(() async {
        final local = await _loadLocalStateUnlocked();
        final merged = local.mergeRemotePrefs(remotePrefs);
        if (!merged.changed) {
          return merged;
        }

        var nextState = merged.state;
        final pinChanged = local.pinnedVersion != nextState.pinnedVersion;
        if (pinChanged) {
          final clearReset =
              nextState.pinnedVersion != DbUpdateLocalState.bundledVersionId &&
              nextState.pendingResetToBundled;
          final clearStalePending =
              nextState.pendingVersion != null &&
              nextState.pendingVersion != nextState.pinnedVersion;

          if (clearStalePending) {
            final pendingFile = File(pendingDbPath);
            if (await pendingFile.exists()) {
              try {
                await pendingFile.delete();
              } catch (_) {}
            }
          }

          if (clearReset || clearStalePending) {
            nextState = nextState.copyWith(
              pendingResetToBundled: clearReset ? false : null,
              clearPendingVersion: clearStalePending,
              clearPendingSha256: clearStalePending,
              clearPendingSchemaVersion: clearStalePending,
            );
          }
        }

        await _saveLocalStateUnlocked(nextState);
        return (state: nextState, changed: true);
      });

  /// Non-blocking startup helper: checks for an OTA update if `autoUpdateEnabled`
  /// is true (or if a remote Cloud-Sync pin differs from the active DB) and
  /// stages `pokedex.sqlite.pending` for the next launch. Never throws.
  Future<bool> checkAndStageInBackground({
    void Function(String error)? onError,
  }) async {
    try {
      final local = await loadLocalState();
      if (!local.autoUpdateEnabled && !local.isPinned) {
        return false;
      }
      if (local.pinnedVersion == DbUpdateLocalState.bundledVersionId) {
        if (!local.isBundled && !local.pendingResetToBundled) {
          await stageResetToBundled(
            pinBundled: true,
            updatePrefsTimestamp: false,
          );
        }
        return false;
      }
      if (!local.autoUpdateEnabled && local.isPinned) {
        if (local.activeVersion == local.pinnedVersion) {
          return false;
        }
        if (local.pendingVersion == local.pinnedVersion &&
            File(pendingDbPath).existsSync()) {
          return false;
        }
      }
      final check = await checkForUpdate(skipFailedVersion: true);
      if (check.availableVersion != null) {
        await downloadAndStageVersion(check.availableVersion!);
        return true;
      }
      return false;
    } catch (e) {
      onLog?.call('Background DB update check failed: $e');
      onError?.call(e.toString());
      return false;
    }
  }

  Future<void> _deleteWalFiles(
    String dbPath, {
    bool throwOnError = false,
  }) async {
    for (final ext in const ['-wal', '-shm']) {
      final aux = File('$dbPath$ext');
      if (await aux.exists()) {
        try {
          await aux.delete();
        } catch (_) {
          if (throwOnError) rethrow;
        }
      }
    }
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? _value;

  Digest get value {
    final v = _value;
    if (v == null) {
      throw StateError('SHA-256 digest was not finalized');
    }
    return v;
  }

  @override
  void add(Digest data) {
    _value = data;
  }

  @override
  void close() {}
}
