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
  });
}
