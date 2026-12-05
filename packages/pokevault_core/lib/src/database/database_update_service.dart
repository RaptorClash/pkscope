import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:universal_io/io.dart';
import 'db_update_manifest.dart';

/// Exception thrown when an OTA database update fails verification or staging.
class DbUpdateException implements Exception {
  final String message;
  DbUpdateException(this.message);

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
  static const String defaultManifestUrl =
      'https://github.com/RaptorClash/pokevault/releases/download/data-latest/manifest.json';

  static final Map<String, Future<void>> _stateLocks = {};
  static final Map<String, Future<void>> _downloadLocks = {};

  static bool isSchemaCompatible(int schemaVersion) =>
      schemaVersion >= minSupportedSchemaVersion &&
      schemaVersion <= supportedSchemaVersion;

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

  DatabaseUpdateService({
    required this.databaseDirectory,
    http.Client? httpClient,
    DatabaseFactory? databaseFactory,
    this.manifestUrl = defaultManifestUrl,
    this.onLog,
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
    final tmp = File('$stateFilePath.tmp');
    await tmp.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(state.toJson())}\n',
    );
    await tmp.rename(stateFilePath);
  }

  Future<DbUpdateLocalState> loadLocalState() =>
      _runStateLocked(_loadLocalStateUnlocked);

  Future<void> saveLocalState(DbUpdateLocalState state) =>
      _runStateLocked(() => _saveLocalStateUnlocked(state));

  /// Fetches and parses remote `manifest.json` with a 15-second timeout.
  Future<DbUpdateManifest> fetchManifest() async {
    final response = await _client
        .get(Uri.parse(manifestUrl))
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw DbUpdateException(
        'Manifest download failed with HTTP ${response.statusCode}',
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
            supportedSchemaVersion,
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
      supportedSchemaVersion,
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
        supportedSchemaVersion,
        minSupportedSchemaVersion: minSupportedSchemaVersion,
      )) {
        throw DbUpdateException(
          'Database version ${entry.version} requires schema v${entry.schemaVersion} (app supports v$minSupportedSchemaVersion..v$supportedSchemaVersion)',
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

      final tmpGzFile = File(tempGzPath);
      final stagedPendingTmp = File('$pendingDbPath.tmp');
      final stagedPending = File(pendingDbPath);

      try {
        final req = http.Request('GET', Uri.parse(entry.downloadUrl));
        final streamed = await _client
            .send(req)
            .timeout(const Duration(seconds: 30));
        if (streamed.statusCode != 200) {
          throw DbUpdateException(
            'Asset download failed with HTTP ${streamed.statusCode}',
          );
        }

        final totalBytes = streamed.contentLength ?? entry.sizeBytesGzip;
        var receivedBytes = 0;
        final gzDigestSink = _DigestSink();
        final gzHashInput = sha256.startChunkedConversion(gzDigestSink);
        final gzSink = tmpGzFile.openWrite();
        try {
          await for (final chunk in streamed.stream.timeout(streamTimeout)) {
            gzSink.add(chunk);
            gzHashInput.add(chunk);
            receivedBytes += chunk.length;
            if (totalBytes > 0) {
              onProgress?.call((receivedBytes / totalBytes).clamp(0.0, 1.0));
            }
          }
          await gzSink.flush();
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

        final sqliteDigestSink = _DigestSink();
        final sqliteHashInput = sha256.startChunkedConversion(sqliteDigestSink);
        final sqliteSink = stagedPendingTmp.openWrite();
        try {
          await for (final chunk
              in tmpGzFile.openRead().transform(gzip.decoder)) {
            sqliteSink.add(chunk);
            sqliteHashInput.add(chunk);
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

        if (await stagedPending.exists()) {
          await stagedPending.delete();
        }
        await stagedPendingTmp.rename(pendingDbPath);

        await _runStateLocked(() async {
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
    if (!await pendingFile.exists()) return false;

    final activeFile = File(activeDbPath);
    final backupFile = File(backupDbPath);

    await _deleteWalFiles(activeDbPath);

    if (await activeFile.exists()) {
      if (await backupFile.exists()) {
        await backupFile.delete();
      }
      await activeFile.rename(backupDbPath);
    }

    try {
      await pendingFile.rename(activeDbPath);
    } catch (e) {
      if (!await activeFile.exists() && await backupFile.exists()) {
        await backupFile.rename(activeDbPath);
      }
      rethrow;
    }

    final local = await _loadLocalStateUnlocked();
    await _saveLocalStateUnlocked(
      local.copyWith(
        previousVersion: local.activeVersion,
        previousSha256: local.activeSha256,
        clearPreviousSha256: local.activeSha256 == null,
        previousSchemaVersion: local.activeSchemaVersion,
        activeVersion: local.pendingVersion ?? local.activeVersion,
        activeSha256: local.pendingSha256,
        activeSchemaVersion:
            local.pendingSchemaVersion ?? supportedSchemaVersion,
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
        local.previousSchemaVersion ?? supportedSchemaVersion;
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
  Future<void> stageResetToBundled({bool pinBundled = true}) =>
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
            prefsUpdatedAtMs: DateTime.now().millisecondsSinceEpoch,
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
            activeSchemaVersion: supportedSchemaVersion,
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

  Future<DbUpdateLocalState> setPinnedVersion(String? version) =>
      _runStateLocked(() async {
        final local = await _loadLocalStateUnlocked();
        final normalized = (version == null || version.trim().isEmpty)
            ? null
            : version.trim();
        final next = local.copyWith(
          pinnedVersion: normalized,
          clearPinnedVersion: normalized == null,
          prefsUpdatedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        await _saveLocalStateUnlocked(next);
        return next;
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
          await stageResetToBundled(pinBundled: true);
        }
        return false;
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

  Future<void> _deleteWalFiles(String dbPath) async {
    for (final ext in const ['-wal', '-shm']) {
      final aux = File('$dbPath$ext');
      if (await aux.exists()) {
        try {
          await aux.delete();
        } catch (_) {}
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
