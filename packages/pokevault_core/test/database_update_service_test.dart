import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:pokevault_core/pokevault_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

Future<(Uint8List sqliteBytes, Uint8List gzBytes, String shaSqlite, String shaGz)>
_buildTestDbAsset(String markerName) async {
  final tempDir = await Directory.systemTemp.createTemp('pv_core_ota_asset_');
  try {
    final dbPath = p.join(tempDir.path, 'src.sqlite');
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT)',
          );
          await db.execute(
            'CREATE TABLE forms (id INTEGER PRIMARY KEY, pokemon_id INTEGER, name TEXT)',
          );
          await db.insert('pokemon', {
            'id': 1,
            'name_de': markerName,
            'name_en': markerName,
          });
        },
      ),
    );
    await db.close();

    final sqliteBytes = Uint8List.fromList(await File(dbPath).readAsBytes());
    final gzBytes = Uint8List.fromList(gzip.encode(sqliteBytes));
    final shaSqlite = sha256.convert(sqliteBytes).toString();
    final shaGz = sha256.convert(gzBytes).toString();
    return (sqliteBytes, gzBytes, shaSqlite, shaGz);
  } finally {
    await tempDir.delete(recursive: true);
  }
}

void main() {
  sqfliteFfiInit();

  group('DbUpdateManifest & DbUpdatePrefs', () {
    test('parses manifest and filters compatible schema versions', () {
      final raw = jsonEncode({
        'manifest_version': 1,
        'schema_version': 2,
        'latest_version': '2027.01.02',
        'checked_at': '2027-01-02T03:00:00Z',
        'versions': [
          {
            'version': '2027.01.02',
            'published_at': '2027-01-02T03:00:00Z',
            'schema_version': 2,
            'asset_name': 'pokedex-2027.01.02.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2027.01.02.sqlite.gz',
            'sha256_gzip': 'aaa',
            'sha256_sqlite': 'bbb',
            'content_hash': 'ccc',
            'size_bytes_gzip': 1000,
            'size_bytes_sqlite': 4000,
            'diff_summary': '+12 Pokémon',
            'row_counts': {'pokemon': 1037},
          },
          {
            'version': '2026.12.05',
            'published_at': '2026-12-05T03:00:00Z',
            'schema_version': 1,
            'asset_name': 'pokedex-2026.12.05.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2026.12.05.sqlite.gz',
            'sha256_gzip': 'ddd',
            'sha256_sqlite': 'eee',
            'content_hash': 'fff',
            'size_bytes_gzip': 900,
            'size_bytes_sqlite': 3800,
            'diff_summary': '+1 Band',
            'row_counts': {'pokemon': 1025},
          },
        ],
      });

      final manifest = DbUpdateManifest.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      expect(manifest.versions.length, 2);
      final compat = manifest.compatibleVersions(1);
      expect(compat.length, 1);
      expect(compat.first.version, '2026.12.05');
      expect(compat.first.diffSummary, '+1 Band');
    });

    test('Last-Write-Wins merge for DbUpdatePrefs', () {
      const local = DbUpdateLocalState(
        activeVersion: '2026.12.05',
        autoUpdateEnabled: true,
        pinnedVersion: null,
        prefsUpdatedAtMs: 1000,
      );

      const olderRemote = DbUpdatePrefs(
        autoUpdateEnabled: false,
        pinnedVersion: '2026.11.28',
        updatedAtMs: 500,
      );
      final mergedOlder = local.mergeRemotePrefs(olderRemote);
      expect(mergedOlder.changed, isFalse);
      expect(mergedOlder.state.autoUpdateEnabled, isTrue);

      const newerRemote = DbUpdatePrefs(
        autoUpdateEnabled: false,
        pinnedVersion: '2026.11.28',
        updatedAtMs: 2000,
      );
      final mergedNewer = local.mergeRemotePrefs(newerRemote);
      expect(mergedNewer.changed, isTrue);
      expect(mergedNewer.state.autoUpdateEnabled, isFalse);
      expect(mergedNewer.state.pinnedVersion, '2026.11.28');
      expect(mergedNewer.state.prefsUpdatedAtMs, 2000);
    });
  });

  group('DatabaseUpdateService', () {
    late Directory dbDir;

    setUp(() async {
      dbDir = await Directory.systemTemp.createTemp('pv_core_ota_db_');
    });

    tearDown(() async {
      if (await dbDir.exists()) {
        await dbDir.delete(recursive: true);
      }
    });

    test('downloads, verifies SHA-256 + quick_check, stages pending, and swaps atomically', () async {
      final (sqliteV1, _, _, _) = await _buildTestDbAsset('BisasamV1');
      final activeDbFile = File(p.join(dbDir.path, 'pokedex.sqlite'));
      await activeDbFile.writeAsBytes(sqliteV1);

      final (_, gzV2, shaSqliteV2, shaGzV2) = await _buildTestDbAsset('BisasamV2');

      final manifestJson = jsonEncode({
        'manifest_version': 1,
        'schema_version': 1,
        'latest_version': '2026.12.05',
        'checked_at': '2026-12-05T03:00:00Z',
        'versions': [
          {
            'version': '2026.12.05',
            'published_at': '2026-12-05T03:00:00Z',
            'schema_version': 1,
            'asset_name': 'pokedex-2026.12.05.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2026.12.05.sqlite.gz',
            'sha256_gzip': shaGzV2,
            'sha256_sqlite': shaSqliteV2,
            'content_hash': 'hash-v2',
            'size_bytes_gzip': gzV2.length,
            'size_bytes_sqlite': 4096,
            'diff_summary': '+1 Test',
            'row_counts': {'pokemon': 1},
          },
        ],
      });

      final client = MockClient((req) async {
        if (req.url.toString().endsWith('manifest.json')) {
          return http.Response(manifestJson, 200);
        }
        if (req.url.toString().endsWith('.sqlite.gz')) {
          return http.Response.bytes(gzV2, 200);
        }
        return http.Response('Not found', 404);
      });

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );

      final check = await service.checkForUpdate();
      expect(check.availableVersion?.version, '2026.12.05');

      await service.downloadAndStageVersion(check.availableVersion!);

      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isTrue);
      var state = await service.loadLocalState();
      expect(state.pendingVersion, '2026.12.05');
      expect(state.pendingSha256, shaSqliteV2);

      // Apply pending update atomically
      final swapped = await service.applyPendingUpdateIfPresent();
      expect(swapped, isTrue);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.bak')).existsSync(), isTrue);

      state = await service.loadLocalState();
      expect(state.activeVersion, '2026.12.05');
      expect(state.activeSha256, shaSqliteV2);
      expect(state.pendingVersion, isNull);

      // Verify actual DB content was updated
      final db = await databaseFactoryFfi.openDatabase(
        activeDbFile.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final rows = await db.query('pokemon');
      await db.close();
      expect(rows.first['name_de'], 'BisasamV2');

      // Re-checking now must report no new update
      final secondCheck = await service.checkForUpdate();
      expect(secondCheck.availableVersion, isNull);
    });

    test('rejects SHA-256 mismatch and corrupt SQLite without touching active DB', () async {
      final (sqliteV1, _, _, _) = await _buildTestDbAsset('SafeDB');
      final activeDbFile = File(p.join(dbDir.path, 'pokedex.sqlite'));
      await activeDbFile.writeAsBytes(sqliteV1);

      final corruptSqlite = Uint8List.fromList(utf8.encode('NOT A VALID SQLITE FILE'));
      final corruptGz = Uint8List.fromList(gzip.encode(corruptSqlite));
      final shaCorruptSqlite = sha256.convert(corruptSqlite).toString();
      final shaCorruptGz = sha256.convert(corruptGz).toString();

      final badHashEntry = DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T03:00:00Z',
        schemaVersion: 1,
        assetName: 'bad.sqlite.gz',
        downloadUrl: 'https://example.test/bad.sqlite.gz',
        sha256Gzip: '00000000000000000000000000000000',
        sha256Sqlite: shaCorruptSqlite,
        contentHash: 'x',
        sizeBytesGzip: corruptGz.length,
        sizeBytesSqlite: corruptSqlite.length,
      );

      final corruptSqliteEntry = DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T03:00:00Z',
        schemaVersion: 1,
        assetName: 'bad.sqlite.gz',
        downloadUrl: 'https://example.test/bad.sqlite.gz',
        sha256Gzip: shaCorruptGz,
        sha256Sqlite: shaCorruptSqlite,
        contentHash: 'x',
        sizeBytesGzip: corruptGz.length,
        sizeBytesSqlite: corruptSqlite.length,
      );

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response.bytes(corruptGz, 200)),
        databaseFactory: databaseFactoryFfi,
      );

      await expectLater(
        () => service.downloadAndStageVersion(badHashEntry),
        throwsA(isA<DbUpdateException>()),
      );
      await expectLater(
        () => service.downloadAndStageVersion(corruptSqliteEntry),
        throwsA(isA<DbUpdateException>()),
      );

      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
      expect(await activeDbFile.readAsBytes(), sqliteV1);
    });

    test('rollbackFromBackupIfNeeded restores .bak cleanly', () async {
      final (sqliteGood, _, _, _) = await _buildTestDbAsset('GoodBackup');
      final activeDbFile = File(p.join(dbDir.path, 'pokedex.sqlite'));
      final backupDbFile = File(p.join(dbDir.path, 'pokedex.sqlite.bak'));
      await activeDbFile.writeAsBytes(utf8.encode('CORRUPTED'));
      await backupDbFile.writeAsBytes(sqliteGood);

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response('', 500)),
        databaseFactory: databaseFactoryFfi,
      );

      final restored = await service.rollbackFromBackupIfNeeded();
      expect(restored, isTrue);
      expect(await activeDbFile.readAsBytes(), sqliteGood);
    });

    test('respects pinnedVersion and skips newer versions until unpinned', () async {
      final (sqlitePinned, gzPinned, shaSqliteP, shaGzP) =
          await _buildTestDbAsset('PinnedOld');
      await File(p.join(dbDir.path, 'pokedex.sqlite')).writeAsBytes(sqlitePinned);

      final manifestJson = jsonEncode({
        'manifest_version': 1,
        'schema_version': 1,
        'latest_version': '2026.12.12',
        'checked_at': '2026-12-12T03:00:00Z',
        'versions': [
          {
            'version': '2026.12.12',
            'published_at': '2026-12-12T03:00:00Z',
            'schema_version': 1,
            'asset_name': 'pokedex-2026.12.12.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2026.12.12.sqlite.gz',
            'sha256_gzip': 'newgz',
            'sha256_sqlite': 'newsql',
            'content_hash': 'h2',
            'size_bytes_gzip': 100,
            'size_bytes_sqlite': 200,
          },
          {
            'version': '2026.11.28',
            'published_at': '2026-11-28T03:00:00Z',
            'schema_version': 1,
            'asset_name': 'pokedex-2026.11.28.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2026.11.28.sqlite.gz',
            'sha256_gzip': shaGzP,
            'sha256_sqlite': shaSqliteP,
            'content_hash': 'h1',
            'size_bytes_gzip': gzPinned.length,
            'size_bytes_sqlite': sqlitePinned.length,
          },
        ],
      });

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response(manifestJson, 200)),
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );

      await service.saveLocalState(
        DbUpdateLocalState(
          activeVersion: '2026.11.28',
          activeSha256: shaSqliteP,
          pinnedVersion: '2026.11.28',
        ),
      );

      final checkPinned = await service.checkForUpdate();
      expect(checkPinned.availableVersion, isNull);
      expect(checkPinned.isPinned, isTrue);

      await service.setPinnedVersion(null);
      final checkUnpinned = await service.checkForUpdate();
      expect(checkUnpinned.availableVersion?.version, '2026.12.12');
    });

    test('checkAndStageInBackground fails gracefully when offline', () async {
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => throw const SocketException('Offline')),
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );

      final result = await service.checkAndStageInBackground();
      expect(result, isFalse);
    });

    test('rejects manifest entries with empty sha256_gzip or sha256_sqlite', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('HashCheck');

      final missingGzEntry = DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T03:00:00Z',
        schemaVersion: 1,
        assetName: 'pokedex-2026.12.05.sqlite.gz',
        downloadUrl: 'https://example.test/db.sqlite.gz',
        sha256Gzip: '   ',
        sha256Sqlite: shaSqliteV1,
        contentHash: 'h',
        sizeBytesGzip: gzV1.length,
        sizeBytesSqlite: sqliteV1.length,
      );

      final missingSqliteEntry = DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T03:00:00Z',
        schemaVersion: 1,
        assetName: 'pokedex-2026.12.05.sqlite.gz',
        downloadUrl: 'https://example.test/db.sqlite.gz',
        sha256Gzip: shaGzV1,
        sha256Sqlite: '',
        contentHash: 'h',
        sizeBytesGzip: gzV1.length,
        sizeBytesSqlite: sqliteV1.length,
      );

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response.bytes(gzV1, 200)),
        databaseFactory: databaseFactoryFfi,
      );

      await expectLater(
        () => service.downloadAndStageVersion(missingGzEntry),
        throwsA(isA<DbUpdateException>()),
      );
      await expectLater(
        () => service.downloadAndStageVersion(missingSqliteEntry),
        throwsA(isA<DbUpdateException>()),
      );
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
    });

    test('checkForUpdate skips re-downloading pinned version when already staged as pending', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('PinnedPending');
      await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqliteV1);

      final manifestJson = jsonEncode({
        'manifest_version': 1,
        'schema_version': 1,
        'latest_version': '2026.12.12',
        'checked_at': '2026-12-12T03:00:00Z',
        'versions': [
          {
            'version': '2026.12.12',
            'published_at': '2026-12-12T03:00:00Z',
            'schema_version': 1,
            'asset_name': 'pokedex-2026.12.12.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2026.12.12.sqlite.gz',
            'sha256_gzip': 'gz2',
            'sha256_sqlite': 'sql2',
            'content_hash': 'h2',
            'size_bytes_gzip': 100,
            'size_bytes_sqlite': 200,
          },
          {
            'version': '2026.11.28',
            'published_at': '2026-11-28T03:00:00Z',
            'schema_version': 1,
            'asset_name': 'pokedex-2026.11.28.sqlite.gz',
            'download_url': 'https://example.test/pokedex-2026.11.28.sqlite.gz',
            'sha256_gzip': shaGzV1,
            'sha256_sqlite': shaSqliteV1,
            'content_hash': 'h1',
            'size_bytes_gzip': gzV1.length,
            'size_bytes_sqlite': sqliteV1.length,
          },
        ],
      });

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response(manifestJson, 200)),
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );

      await service.saveLocalState(
        DbUpdateLocalState(
          activeVersion: '2026.12.12',
          activeSha256: 'sql2',
          pendingVersion: '2026.11.28',
          pendingSha256: shaSqliteV1,
          pinnedVersion: '2026.11.28',
        ),
      );

      final check = await service.checkForUpdate();
      expect(check.isPinned, isTrue);
      expect(check.availableVersion, isNull);
    });

    test('rollback restores previousVersion/Sha256, records failedVersion, and background skips failedVersion', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('GoodV1');
      final (sqliteV2, gzV2, shaSqliteV2, shaGzV2) = await _buildTestDbAsset('BrokenV2');
      final (_, gzV3, shaSqliteV3, shaGzV3) = await _buildTestDbAsset('FixedV3');

      await File(p.join(dbDir.path, 'pokedex.sqlite')).writeAsBytes(sqliteV1);
      await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqliteV2);

      var activeLatest = '2026.12.05';
      final client = MockClient((req) async {
        if (req.url.toString().endsWith('manifest.json')) {
          final versions = activeLatest == '2026.12.12'
              ? [
                  {
                    'version': '2026.12.12',
                    'published_at': '2026-12-12T03:00:00Z',
                    'schema_version': 1,
                    'asset_name': 'pokedex-2026.12.12.sqlite.gz',
                    'download_url': 'https://example.test/v3.sqlite.gz',
                    'sha256_gzip': shaGzV3,
                    'sha256_sqlite': shaSqliteV3,
                    'content_hash': 'h3',
                    'size_bytes_gzip': gzV3.length,
                    'size_bytes_sqlite': 4096,
                  },
                  {
                    'version': '2026.12.05',
                    'published_at': '2026-12-05T03:00:00Z',
                    'schema_version': 1,
                    'asset_name': 'pokedex-2026.12.05.sqlite.gz',
                    'download_url': 'https://example.test/v2.sqlite.gz',
                    'sha256_gzip': shaGzV2,
                    'sha256_sqlite': shaSqliteV2,
                    'content_hash': 'h2',
                    'size_bytes_gzip': gzV2.length,
                    'size_bytes_sqlite': 4096,
                  },
                ]
              : [
                  {
                    'version': '2026.12.05',
                    'published_at': '2026-12-05T03:00:00Z',
                    'schema_version': 1,
                    'asset_name': 'pokedex-2026.12.05.sqlite.gz',
                    'download_url': 'https://example.test/v2.sqlite.gz',
                    'sha256_gzip': shaGzV2,
                    'sha256_sqlite': shaSqliteV2,
                    'content_hash': 'h2',
                    'size_bytes_gzip': gzV2.length,
                    'size_bytes_sqlite': 4096,
                  },
                ];
          return http.Response(
            jsonEncode({
              'manifest_version': 1,
              'schema_version': 1,
              'latest_version': activeLatest,
              'checked_at': '2026-12-12T03:00:00Z',
              'versions': versions,
            }),
            200,
          );
        }
        if (req.url.toString().endsWith('v3.sqlite.gz')) {
          return http.Response.bytes(gzV3, 200);
        }
        if (req.url.toString().endsWith('v2.sqlite.gz')) {
          return http.Response.bytes(gzV2, 200);
        }
        if (req.url.toString().endsWith('v1.sqlite.gz')) {
          return http.Response.bytes(gzV1, 200);
        }
        return http.Response('404', 404);
      });

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );

      await service.saveLocalState(
        DbUpdateLocalState(
          activeVersion: '2026.11.28',
          activeSha256: shaSqliteV1,
          pendingVersion: '2026.12.05',
          pendingSha256: shaSqliteV2,
        ),
      );

      // Swap v1 -> v2 saves previousVersion/previousSha256
      expect(await service.applyPendingUpdateIfPresent(), isTrue);
      var state = await service.loadLocalState();
      expect(state.activeVersion, '2026.12.05');
      expect(state.previousVersion, '2026.11.28');
      expect(state.previousSha256, shaSqliteV1);

      // Rollback restores v1 metadata and records failedVersion = 2026.12.05
      expect(await service.rollbackFromBackupIfNeeded(), isTrue);
      state = await service.loadLocalState();
      expect(state.activeVersion, '2026.11.28');
      expect(state.activeSha256, shaSqliteV1);
      expect(state.failedVersion, '2026.12.05');
      expect(state.previousVersion, isNull);
      expect(state.previousSha256, isNull);

      // Background check skips failedVersion 2026.12.05
      expect(await service.checkAndStageInBackground(), isFalse);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);

      // Manual checkForUpdate (default skipFailedVersion: false) still shows 2026.12.05
      final manualCheck = await service.checkForUpdate();
      expect(manualCheck.availableVersion?.version, '2026.12.05');

      // Newer version 2026.12.12 is picked up automatically by background check
      activeLatest = '2026.12.12';
      expect(await service.checkAndStageInBackground(), isTrue);
      state = await service.loadLocalState();
      expect(state.pendingVersion, '2026.12.12');
      expect(state.failedVersion, isNull);
    });

    test('streams multi-chunk download with progress and times out stalled streams', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('Streamed');
      final progressValues = <double>[];

      final chunkClient = MockClient.streaming((req, bodyStream) async {
        final mid = gzV1.length ~/ 2;
        return http.StreamedResponse(
          Stream.fromIterable([gzV1.sublist(0, mid), gzV1.sublist(mid)]),
          200,
          contentLength: gzV1.length,
        );
      });

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: chunkClient,
        databaseFactory: databaseFactoryFfi,
      );

      final entry = DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T03:00:00Z',
        schemaVersion: 1,
        assetName: 'stream.sqlite.gz',
        downloadUrl: 'https://example.test/stream.sqlite.gz',
        sha256Gzip: shaGzV1,
        sha256Sqlite: shaSqliteV1,
        contentHash: 'h',
        sizeBytesGzip: gzV1.length,
        sizeBytesSqlite: sqliteV1.length,
      );

      await service.downloadAndStageVersion(
        entry,
        onProgress: progressValues.add,
      );
      expect(progressValues, isNotEmpty);
      expect(progressValues.last, 1.0);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isTrue);

      // Stalled body stream triggers timeout cleanly
      final stalledController = StreamController<List<int>>();
      final stalledClient = MockClient.streaming((req, bodyStream) async {
        stalledController.add(gzV1.sublist(0, 4));
        return http.StreamedResponse(
          stalledController.stream,
          200,
          contentLength: gzV1.length,
        );
      });

      final timeoutService = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: stalledClient,
        databaseFactory: databaseFactoryFfi,
      );

      await expectLater(
        () => timeoutService.downloadAndStageVersion(
          entry,
          streamTimeout: const Duration(milliseconds: 50),
        ),
        throwsA(anyOf(isA<TimeoutException>(), isA<DbUpdateException>())),
      );
      await stalledController.close();
    });

    test('parses and serializes diffKind, diffCounts, and schema version state fields with backwards-compatible defaults', () async {
      final legacyEntry = DbVersionEntry.fromJson({
        'version': '2026.12.01',
        'published_at': '2026-12-01T00:00:00Z',
        'schema_version': 1,
        'asset_name': 'a.gz',
        'download_url': 'https://example.test/a.gz',
        'sha256_gzip': 'g',
        'sha256_sqlite': 's',
        'content_hash': 'c',
        'size_bytes_gzip': 10,
        'size_bytes_sqlite': 20,
        'diff_summary': 'Legacy summary',
      });
      expect(legacyEntry.diffKind, '');
      expect(legacyEntry.diffCounts, isEmpty);
      expect(legacyEntry.isCompatibleWith(2, minSupportedSchemaVersion: 1), isTrue);
      expect(legacyEntry.isCompatibleWith(2, minSupportedSchemaVersion: 2), isFalse);

      final structuredEntry = DbVersionEntry.fromJson({
        'version': '2026.12.05',
        'published_at': '2026-12-05T00:00:00Z',
        'schema_version': 2,
        'asset_name': 'b.gz',
        'download_url': 'https://example.test/b.gz',
        'sha256_gzip': 'g',
        'sha256_sqlite': 's',
        'content_hash': 'c',
        'size_bytes_gzip': 10,
        'size_bytes_sqlite': 20,
        'diff_kind': 'changes',
        'diff_counts': {'pokemon': 3, 'forms': -1},
      });
      expect(structuredEntry.diffKind, 'changes');
      expect(structuredEntry.diffCounts, {'pokemon': 3, 'forms': -1});
      expect(structuredEntry.toJson()['diff_kind'], 'changes');
      expect(structuredEntry.toJson()['diff_counts'], {'pokemon': 3, 'forms': -1});

      final legacyState = DbUpdateLocalState.fromJson({
        'active_version': '2026.12.01',
      });
      expect(legacyState.activeSchemaVersion, 1);
      expect(legacyState.previousSchemaVersion, isNull);
      expect(legacyState.pendingSchemaVersion, isNull);

      final roundTripped = DbUpdateLocalState.fromJson(
        legacyState
            .copyWith(
              activeSchemaVersion: 2,
              previousSchemaVersion: 1,
              pendingSchemaVersion: 3,
            )
            .toJson(),
      );
      expect(roundTripped.activeSchemaVersion, 2);
      expect(roundTripped.previousSchemaVersion, 1);
      expect(roundTripped.pendingSchemaVersion, 3);
    });

    test('propagates schema versions through stage -> apply -> rollback -> markBundledActive(clearIncompatiblePin)', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('V1');
      final (sqliteV2, gzV2, shaSqliteV2, shaGzV2) = await _buildTestDbAsset('V2');

      final client = MockClient((req) async {
        if (req.url.path.endsWith('v1.sqlite.gz')) {
          return http.Response.bytes(gzV1, 200, headers: {'content-length': '${gzV1.length}'});
        }
        if (req.url.path.endsWith('v2.sqlite.gz')) {
          return http.Response.bytes(gzV2, 200, headers: {'content-length': '${gzV2.length}'});
        }
        return http.Response('404', 404);
      });

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
      );

      final entryV1 = DbVersionEntry(
        version: '2026.12.01',
        publishedAt: '2026-12-01T00:00:00Z',
        schemaVersion: 1,
        assetName: 'v1.sqlite.gz',
        downloadUrl: 'https://example.test/v1.sqlite.gz',
        sha256Gzip: shaGzV1,
        sha256Sqlite: shaSqliteV1,
        contentHash: 'h1',
        sizeBytesGzip: gzV1.length,
        sizeBytesSqlite: sqliteV1.length,
      );
      await service.downloadAndStageVersion(entryV1);
      var state = await service.loadLocalState();
      expect(state.pendingSchemaVersion, 1);
      await service.applyPendingUpdateIfPresent();
      state = await service.loadLocalState();
      expect(state.activeSchemaVersion, 1);

      // Force-stage schema v2 in state to test propagation through apply & rollback
      DatabaseUpdateService.supportedSchemaVersionOverride = 2;
      try {
        await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqliteV2);
        await service.saveLocalState(
          state.copyWith(
            pendingVersion: '2026.12.05',
            pendingSha256: shaSqliteV2,
            pendingSchemaVersion: 2,
            pinnedVersion: '2026.12.01',
          ),
        );
        await service.applyPendingUpdateIfPresent();
        state = await service.loadLocalState();
        expect(state.activeSchemaVersion, 2);
        expect(state.previousSchemaVersion, 1);
        expect(state.pendingSchemaVersion, isNull);

        await service.rollbackFromBackupIfNeeded();
        state = await service.loadLocalState();
        expect(state.activeSchemaVersion, 1);
        expect(state.previousSchemaVersion, isNull);
      } finally {
        DatabaseUpdateService.supportedSchemaVersionOverride = null;
      }

      await service.markBundledActive(clearPending: true, clearIncompatiblePin: true);
      state = await service.loadLocalState();
      expect(state.activeVersion, DbUpdateLocalState.bundledVersionId);
      expect(state.activeSchemaVersion, DatabaseUpdateService.supportedSchemaVersion);
      expect(state.pinnedVersion, isNull);
    });

    test('serializes concurrent downloadAndStageVersion and checkForUpdate vs applyPendingUpdateIfPresent without clobbering state', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('ConcV1');
      final (sqliteV2, gzV2, shaSqliteV2, shaGzV2) = await _buildTestDbAsset('ConcV2');

      final manifestFetchStarted = Completer<void>();
      final allowManifestFinish = Completer<void>();

      final client = MockClient.streaming((req, bodyStream) async {
        if (req.url.path.endsWith('manifest.json')) {
          if (!manifestFetchStarted.isCompleted) {
            manifestFetchStarted.complete();
          }
          await allowManifestFinish.future;
          final body = utf8.encode(
            jsonEncode({
              'manifest_version': 1,
              'schema_version': 1,
              'latest_version': '2026.12.05',
              'checked_at': '2026-12-05T03:00:00Z',
              'versions': [
                {
                  'version': '2026.12.05',
                  'published_at': '2026-12-05T03:00:00Z',
                  'schema_version': 1,
                  'asset_name': 'v2.sqlite.gz',
                  'download_url': 'https://example.test/v2.sqlite.gz',
                  'sha256_gzip': shaGzV2,
                  'sha256_sqlite': shaSqliteV2,
                  'content_hash': 'h2',
                  'size_bytes_gzip': gzV2.length,
                  'size_bytes_sqlite': sqliteV2.length,
                },
              ],
            }),
          );
          return http.StreamedResponse(Stream.value(body), 200);
        }
        if (req.url.path.endsWith('v1.sqlite.gz')) {
          return http.StreamedResponse(
            Stream.fromIterable([
              gzV1.sublist(0, gzV1.length ~/ 2),
              gzV1.sublist(gzV1.length ~/ 2),
            ]),
            200,
            contentLength: gzV1.length,
          );
        }
        return http.StreamedResponse(
          Stream.fromIterable([
            gzV2.sublist(0, gzV2.length ~/ 2),
            gzV2.sublist(gzV2.length ~/ 2),
          ]),
          200,
          contentLength: gzV2.length,
        );
      });

      final serviceA = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );
      final serviceB = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );

      final entryV1 = DbVersionEntry(
        version: '2026.12.01',
        publishedAt: '2026-12-01T00:00:00Z',
        schemaVersion: 1,
        assetName: 'v1.sqlite.gz',
        downloadUrl: 'https://example.test/v1.sqlite.gz',
        sha256Gzip: shaGzV1,
        sha256Sqlite: shaSqliteV1,
        contentHash: 'h1',
        sizeBytesGzip: gzV1.length,
        sizeBytesSqlite: sqliteV1.length,
      );
      final entryV2 = DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T00:00:00Z',
        schemaVersion: 1,
        assetName: 'v2.sqlite.gz',
        downloadUrl: 'https://example.test/v2.sqlite.gz',
        sha256Gzip: shaGzV2,
        sha256Sqlite: shaSqliteV2,
        contentHash: 'h2',
        sizeBytesGzip: gzV2.length,
        sizeBytesSqlite: sqliteV2.length,
      );

      // Concurrent downloads on the same directory must not collide on temp files
      await Future.wait([
        serviceA.downloadAndStageVersion(entryV1),
        serviceB.downloadAndStageVersion(entryV2),
      ]);
      final afterDownloads = await serviceA.loadLocalState();
      expect(afterDownloads.pendingVersion, anyOf('2026.12.01', '2026.12.05'));
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isTrue);

      // Simulate startup race: checkForUpdate starts fetching manifest while
      // applyPendingUpdateIfPresent swaps the pending DB to active.
      final checkFuture = serviceA.checkForUpdate();
      await manifestFetchStarted.future;
      expect(await serviceB.applyPendingUpdateIfPresent(), isTrue);
      final swappedVersion = (await serviceB.loadLocalState()).activeVersion;
      allowManifestFinish.complete();
      final checkResult = await checkFuture;

      expect(checkResult.localState.activeVersion, swappedVersion);
      final finalState = await serviceA.loadLocalState();
      expect(finalState.activeVersion, swappedVersion);
      expect(finalState.pendingVersion, isNull);
    });

    test('dispose does not instantiate HttpClient for local-only operations and guards throwing close()', () async {
      var createdClients = 0;
      await HttpOverrides.runZoned(
        () async {
          final service = DatabaseUpdateService(
            databaseDirectory: dbDir.path,
            databaseFactory: databaseFactoryFfi,
          );
          final state = await service.loadLocalState();
          expect(state.activeVersion, DbUpdateLocalState.bundledVersionId);
          expect(await service.applyPendingUpdateIfPresent(), isFalse);
          service.dispose();
          expect(createdClients, 0);

          // Also verify dispose() never throws even if HttpClient was initialized
          // and its close() throws UnimplementedError (like test Fake HttpClients).
          final netService = DatabaseUpdateService(
            databaseDirectory: dbDir.path,
            databaseFactory: databaseFactoryFfi,
            manifestUrl: 'https://example.test/manifest.json',
          );
          await expectLater(netService.fetchManifest(), throwsA(anything));
          expect(createdClients, greaterThan(0));
          expect(() => netService.dispose(), returnsNormally);
        },
        createHttpClient: (_) {
          createdClients++;
          return _FakeHttpClientNoClose();
        },
      );
    });

    test('CoreDatabaseService.reloadAppDatabase returns false when pending swap is deferred by lock and true when applied', () async {
      final (sqliteV1, _, _, _) = await _buildTestDbAsset('CoreV1');
      final (sqliteV2, gzV2, shaSqliteV2, shaGzV2) = await _buildTestDbAsset('CoreV2');
      await File(p.join(dbDir.path, 'pokedex.sqlite')).writeAsBytes(sqliteV1);

      final coreDb = CoreDatabaseService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(() async {
        CoreDatabaseService.applyPendingOverride = null;
        await coreDb.close();
      });

      // Open V1 first so active DB is held open before staging V2
      await coreDb.appDatabase;

      final client = MockClient((req) async {
        if (req.url.path.endsWith('pokedex-2026.12.05.sqlite.gz')) {
          return http.Response.bytes(gzV2, 200);
        }
        return http.Response('not found', 404);
      });
      final updateService = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
      );
      await updateService.downloadAndStageVersion(
        DbVersionEntry(
          version: '2026.12.05',
          publishedAt: '2026-12-05T00:00:00Z',
          schemaVersion: 1,
          assetName: 'pokedex-2026.12.05.sqlite.gz',
          downloadUrl: 'https://example.test/pokedex-2026.12.05.sqlite.gz',
          sha256Gzip: shaGzV2,
          sha256Sqlite: shaSqliteV2,
          contentHash: 'h2',
          sizeBytesGzip: gzV2.length,
          sizeBytesSqlite: sqliteV2.length,
        ),
      );
      updateService.dispose();

      // Simulate Windows file lock during swap
      CoreDatabaseService.applyPendingOverride = (_) async {
        throw const FileSystemException('Simulated lock');
      };
      final deferred = await coreDb.reloadAppDatabase();
      expect(deferred, isFalse);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isTrue);

      // Clear lock simulation -> swap succeeds
      CoreDatabaseService.applyPendingOverride = null;
      final applied = await coreDb.reloadAppDatabase();
      expect(applied, isTrue);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
      final rows = await (await coreDb.appDatabase).query('pokemon');
      expect(rows.first['name_en'], 'CoreV2');
    });

    test('rejects non-HTTPS download_url for non-loopback hosts', () async {
      final (sqliteV1, gzV1, shaSqliteV1, shaGzV1) = await _buildTestDbAsset('InsecureTest');
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response.bytes(gzV1, 200)),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      await expectLater(
        service.downloadAndStageVersion(
          DbVersionEntry(
            version: '2026.12.05',
            publishedAt: '2026-12-05T00:00:00Z',
            schemaVersion: 1,
            assetName: 'v1.sqlite.gz',
            downloadUrl: 'http://example.com/v1.sqlite.gz',
            sha256Gzip: shaGzV1,
            sha256Sqlite: shaSqliteV1,
            contentHash: 'h1',
            sizeBytesGzip: gzV1.length,
            sizeBytesSqlite: sqliteV1.length,
          ),
        ),
        throwsA(isA<DbUpdateException>()),
      );
    });

    test('rejects oversized gzip/decompressed payload exceeding size cap', () async {
      final oversizedPayload = Uint8List.fromList(List<int>.filled(4096, 65));
      final gzBytes = Uint8List.fromList(gzip.encode(oversizedPayload));
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient.streaming((req, _) async {
          return http.StreamedResponse(Stream.value(gzBytes), 200);
        }),
        databaseFactory: databaseFactoryFfi,
        maxDecompressedBytesOverride: 1024,
      );
      addTearDown(service.dispose);

      // Exceeds decompressed size cap (simulates zip bomb)
      await expectLater(
        service.downloadAndStageVersion(
          DbVersionEntry(
            version: '2026.12.05',
            publishedAt: '2026-12-05T00:00:00Z',
            schemaVersion: 1,
            assetName: 'bomb.sqlite.gz',
            downloadUrl: 'https://example.test/bomb.sqlite.gz',
            sha256Gzip: sha256.convert(gzBytes).toString(),
            sha256Sqlite: sha256.convert(oversizedPayload).toString(),
            contentHash: 'hb',
            sizeBytesGzip: gzBytes.length,
            sizeBytesSqlite: oversizedPayload.length,
          ),
        ),
        throwsA(isA<DbUpdateException>()),
      );
    });

    test('checkAndStageInBackground reacting to bundled pin does not bump prefsUpdatedAtMs', () async {
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.05',
          pinnedVersion: DbUpdateLocalState.bundledVersionId,
          prefsUpdatedAtMs: 42000,
        ),
      );

      await service.checkAndStageInBackground();
      final state = await service.loadLocalState();
      expect(state.pendingResetToBundled, isTrue);
      expect(state.prefsUpdatedAtMs, 42000);
    });

    test('applyPendingUpdateIfPresent rejects incompatible pendingSchemaVersion and preserves .bak on rename failure', () async {
      final (sqliteActive, _, _, _) = await _buildTestDbAsset('Active');
      final (sqliteBak, _, _, _) = await _buildTestDbAsset('GoodBackup');
      final (sqlitePending, _, _, _) = await _buildTestDbAsset('FuturePending');

      await File(p.join(dbDir.path, 'pokedex.sqlite')).writeAsBytes(sqliteActive);
      await File(p.join(dbDir.path, 'pokedex.sqlite.bak')).writeAsBytes(sqliteBak);
      await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqlitePending);

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          activeSchemaVersion: 1,
          pendingVersion: '2027.01.01',
          pendingSchemaVersion: 99,
        ),
      );

      final applied = await service.applyPendingUpdateIfPresent();
      expect(applied, isFalse);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.bak')).readAsBytesSync(), equals(sqliteBak));
      final state = await service.loadLocalState();
      expect(state.pendingVersion, isNull);
    });

    test('mergeRemotePrefs runs atomically and cleans stale pendingResetToBundled & .pending on remote unpin', () async {
      final (sqlitePending, _, _, _) = await _buildTestDbAsset('StalePending');
      await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqlitePending);

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          pinnedVersion: DbUpdateLocalState.bundledVersionId,
          pendingVersion: '2026.11.01',
          pendingResetToBundled: true,
          prefsUpdatedAtMs: 1000,
        ),
      );

      final res = await service.mergeRemotePrefs(
        const DbUpdatePrefs(
          autoUpdateEnabled: true,
          pinnedVersion: null,
          updatedAtMs: 5000,
        ),
      );
      expect(res.changed, isTrue);
      final state = await service.loadLocalState();
      expect(state.pinnedVersion, isNull);
      expect(state.pendingResetToBundled, isFalse);
      expect(state.pendingVersion, isNull);
      expect(File(p.join(dbDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
    });

    test('CoreDatabaseService.appDatabase serializes concurrent calls into single instance', () async {
      final (sqliteV1, _, _, _) = await _buildTestDbAsset('SingleFlight');
      final (sqliteV2, _, _, _) = await _buildTestDbAsset('SingleFlightV2');
      await File(p.join(dbDir.path, 'pokedex.sqlite')).writeAsBytes(sqliteV1);
      await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqliteV2);

      final updateService = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await updateService.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: 'bundled',
          pendingVersion: '2026.12.05',
          pendingSchemaVersion: 1,
        ),
      );
      updateService.dispose();

      final coreDb = CoreDatabaseService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(() async => coreDb.close());

      final dbs = await Future.wait([
        coreDb.appDatabase,
        coreDb.appDatabase,
        coreDb.appDatabase,
      ]);
      expect(identical(dbs[0], dbs[1]), isTrue);
      expect(identical(dbs[1], dbs[2]), isTrue);
    });

    test('fetchManifest classifies HTTP 404 statusCode and network/timeout errors as isNetworkError', () async {
      final service404 = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async => http.Response('Not Found', 404)),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service404.dispose);

      await expectLater(
        service404.fetchManifest(),
        throwsA(
          isA<DbUpdateException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.isNetworkError, 'isNetworkError', isFalse),
        ),
      );

      final serviceSocket = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) => throw const SocketException('No route to host')),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(serviceSocket.dispose);

      await expectLater(
        serviceSocket.fetchManifest(),
        throwsA(
          isA<DbUpdateException>().having((e) => e.isNetworkError, 'isNetworkError', isTrue),
        ),
      );

      final serviceClientEx = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) => throw http.ClientException('Connection reset')),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(serviceClientEx.dispose);

      await expectLater(
        serviceClientEx.fetchManifest(),
        throwsA(
          isA<DbUpdateException>().having((e) => e.isNetworkError, 'isNetworkError', isTrue),
        ),
      );

      final serviceTimeout = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) => throw TimeoutException('Timed out')),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(serviceTimeout.dispose);

      await expectLater(
        serviceTimeout.fetchManifest(),
        throwsA(
          isA<DbUpdateException>().having((e) => e.isNetworkError, 'isNetworkError', isTrue),
        ),
      );
    });

    test('checkAndStageInBackground makes zero HTTP requests when autoUpdateEnabled is false and pinned version is already active or pending', () async {
      var httpCalls = 0;
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async {
          httpCalls++;
          return http.Response('unexpected', 500);
        }),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      // Case 1: pinnedVersion == activeVersion, autoUpdateEnabled == false
      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.05',
          autoUpdateEnabled: false,
          pinnedVersion: '2026.12.05',
        ),
      );
      expect(await service.checkAndStageInBackground(), isFalse);
      expect(httpCalls, 0);

      // Case 2: pinnedVersion == pendingVersion with existing .pending file, autoUpdateEnabled == false
      final (sqlitePending, _, _, _) = await _buildTestDbAsset('PendingPin');
      await File(p.join(dbDir.path, 'pokedex.sqlite.pending')).writeAsBytes(sqlitePending);
      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          pendingVersion: '2026.12.05',
          autoUpdateEnabled: false,
          pinnedVersion: '2026.12.05',
        ),
      );
      expect(await service.checkAndStageInBackground(), isFalse);
      expect(httpCalls, 0);
    });

    test('checkForUpdate respects supportedSchemaVersionOverride via effectiveSupportedSchemaVersion', () async {
      addTearDown(() => DatabaseUpdateService.supportedSchemaVersionOverride = null);
      DatabaseUpdateService.supportedSchemaVersionOverride = 2;

      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({
              'manifest_version': 1,
              'schema_version': 2,
              'latest_version': '2027.01.02',
              'checked_at': '2027-01-02T00:00:00Z',
              'versions': [
                {
                  'version': '2027.01.02',
                  'published_at': '2027-01-02T00:00:00Z',
                  'schema_version': 2,
                  'asset_name': 'v2.sqlite.gz',
                  'download_url': 'https://example.test/v2.sqlite.gz',
                  'sha256_gzip': 'aa',
                  'sha256_sqlite': 'bb',
                  'content_hash': 'cc',
                  'size_bytes_gzip': 100,
                  'size_bytes_sqlite': 200,
                },
              ],
            }),
            200,
          );
        }),
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      final result = await service.checkForUpdate();
      expect(result.availableVersion, isNotNull);
      expect(result.availableVersion!.version, '2027.01.02');
      expect(result.availableVersion!.schemaVersion, 2);
    });

    test('applyPendingUpdateIfPresent clears stale pending metadata when .pending file is missing on disk', () async {
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          pendingVersion: '2026.12.05',
          pendingSha256: 'deadbeef',
          pendingSchemaVersion: 1,
        ),
      );
      expect(await File(service.pendingDbPath).exists(), isFalse);

      final applied = await service.applyPendingUpdateIfPresent();
      expect(applied, isFalse);

      final updated = await service.loadLocalState();
      expect(updated.pendingVersion, isNull);
      expect(updated.pendingSha256, isNull);
      expect(updated.pendingSchemaVersion, isNull);
      expect(updated.hasPendingAction, isFalse);
    });

    test('setPinnedVersion(null) clears pendingResetToBundled and obsolete .pending file unless preserved', () async {
      final service = DatabaseUpdateService(
        databaseDirectory: dbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.dispose);

      // Case 1: unpinning from bundled clears pendingResetToBundled and stale .pending
      final (sqliteBytes, _, _, _) = await _buildTestDbAsset('StalePending');
      await File(service.pendingDbPath).writeAsBytes(sqliteBytes);
      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.05',
          pinnedVersion: DbUpdateLocalState.bundledVersionId,
          pendingResetToBundled: true,
          pendingVersion: '2026.12.01',
          pendingSha256: 'abc',
          pendingSchemaVersion: 1,
        ),
      );

      final unpinned = await service.setPinnedVersion(null);
      expect(unpinned.pinnedVersion, isNull);
      expect(unpinned.pendingResetToBundled, isFalse);
      expect(unpinned.pendingVersion, isNull);
      expect(unpinned.pendingSha256, isNull);
      expect(unpinned.pendingSchemaVersion, isNull);
      expect(await File(service.pendingDbPath).exists(), isFalse);

      // Case 2: preservePendingVersion keeps matching .pending file intact
      await File(service.pendingDbPath).writeAsBytes(sqliteBytes);
      await service.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          pinnedVersion: '2026.12.01',
          pendingVersion: '2026.12.05',
          pendingSha256: 'def',
          pendingSchemaVersion: 1,
        ),
      );
      final preserved = await service.setPinnedVersion(
        null,
        preservePendingVersion: '2026.12.05',
      );
      expect(preserved.pinnedVersion, isNull);
      expect(preserved.pendingVersion, '2026.12.05');
      expect(await File(service.pendingDbPath).exists(), isTrue);
    });

    test('CloudSyncDao.extractDbUpdatePrefs returns null instead of throwing on malformed field types', () {
      expect(
        CloudSyncDao.extractDbUpdatePrefs({
          'db_update_prefs': {
            'auto_update_enabled': 1,
            'pinned_version': 42,
            'updated_at': '1700000000',
          },
        }),
        isNull,
      );
      expect(
        CloudSyncDao.extractDbUpdatePrefs({'db_update_prefs': 'not-a-map'}),
        isNull,
      );
    });
  });
}

class _FakeHttpClientNoClose implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(invocation.memberName.toString());
  }
}
