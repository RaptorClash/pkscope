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
  });
}

class _FakeHttpClientNoClose implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(invocation.memberName.toString());
  }
}
