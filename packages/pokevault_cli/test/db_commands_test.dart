import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pokevault_cli/pokevault_cli.dart';
import 'package:pokevault_cli/src/commands/db_commands.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

Future<List<int>> _createMinimalDbBytes(String markerName) async {
  final dir = await Directory.systemTemp.createTemp('pv_cli_db_src_');
  try {
    final dbPath = p.join(dir.path, 'src.sqlite');
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT)',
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
    return await File(dbPath).readAsBytes();
  } finally {
    await dir.delete(recursive: true);
  }
}

void main() {
  sqfliteFfiInit();

  group('pokevault db commands (TDD)', () {
    late Directory tempDir;
    late HttpServer server;
    late String manifestUrl;
    late List<int> gzV2;
    late List<int> gzV1;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pv_cli_db_cmd_');
      final rawV1 = await _createMinimalDbBytes('CliV1');
      final rawV2 = await _createMinimalDbBytes('CliV2');
      await File(p.join(tempDir.path, 'pokedex.sqlite')).writeAsBytes(rawV1);

      gzV1 = gzip.encode(rawV1);
      gzV2 = gzip.encode(rawV2);
      final shaRawV1 = sha256.convert(rawV1).toString();
      final shaGzV1 = sha256.convert(gzV1).toString();
      final shaRawV2 = sha256.convert(rawV2).toString();
      final shaGzV2 = sha256.convert(gzV2).toString();

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      manifestUrl = 'http://127.0.0.1:${server.port}/manifest.json';

      server.listen((req) async {
        if (req.uri.path == '/manifest.json') {
          req.response.statusCode = 200;
          req.response.write(
            jsonEncode({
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
                  'download_url':
                      'http://127.0.0.1:${server.port}/pokedex-2026.12.12.sqlite.gz',
                  'sha256_gzip': shaGzV2,
                  'sha256_sqlite': shaRawV2,
                  'content_hash': 'h2',
                  'size_bytes_gzip': gzV2.length,
                  'size_bytes_sqlite': rawV2.length,
                  'diff_summary': '+2 Bänder · +10 Encounters',
                },
                {
                  'version': '2026.11.28',
                  'published_at': '2026-11-28T03:00:00Z',
                  'schema_version': 1,
                  'asset_name': 'pokedex-2026.11.28.sqlite.gz',
                  'download_url':
                      'http://127.0.0.1:${server.port}/pokedex-2026.11.28.sqlite.gz',
                  'sha256_gzip': shaGzV1,
                  'sha256_sqlite': shaRawV1,
                  'content_hash': 'h1',
                  'size_bytes_gzip': gzV1.length,
                  'size_bytes_sqlite': rawV1.length,
                  'diff_summary': '+1 Band · PokéAPI Sync',
                },
              ],
            }),
          );
        } else if (req.uri.path == '/pokedex-2026.12.12.sqlite.gz') {
          req.response.statusCode = 200;
          req.response.add(gzV2);
        } else if (req.uri.path == '/pokedex-2026.11.28.sqlite.gz') {
          req.response.statusCode = 200;
          req.response.add(gzV1);
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<(int, String, String)> runDbCli(List<String> args) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runPokeVaultCli(
        ['--db-dir', tempDir.path, '--offline', ...args],
        out: out,
        err: err,
        dbManifestUrlOverride: manifestUrl,
      );
      return (code, out.toString(), err.toString());
    }

    test('db status --json reports local state', () async {
      final (code, out, _) = await runDbCli(['db', 'status', '--json']);
      expect(code, 0);
      final parsed = jsonDecode(out) as Map<String, dynamic>;
      expect(parsed['active_version'], DbUpdateLocalState.bundledVersionId);
      expect(parsed['supported_schema_version'], 1);
    });

    test('db list --search filters snapshots', () async {
      final (code, out, _) = await runDbCli([
        'db',
        'list',
        '--search',
        'PokéAPI',
      ]);
      expect(code, 0);
      expect(out, contains('2026.11.28'));
      expect(out, isNot(contains('2026.12.12')));
    });

    test('db update downloads & swaps to latest, and db downgrade pins older version', () async {
      final (upCode, upOut, upErr) = await runDbCli(['db', 'update']);
      expect(upCode, 0, reason: upErr);
      expect(upOut, contains('2026.12.12'));

      final (downCode, downOut, downErr) = await runDbCli([
        'db',
        'downgrade',
        '2026.11.28',
      ]);
      expect(downCode, 0, reason: downErr);
      expect(downOut, contains('2026.11.28'));

      final (stCode, stOut, _) = await runDbCli(['db', 'status', '--json']);
      expect(stCode, 0);
      final parsed = jsonDecode(stOut) as Map<String, dynamic>;
      expect(parsed['active_version'], '2026.11.28');
      expect(parsed['pinned_version'], '2026.11.28');

      // db downgrade bundled
      final (bunCode, _, bunErr) = await runDbCli(['db', 'downgrade', 'bundled']);
      expect(bunCode, 0, reason: bunErr);
      final (_, st2Out, _) = await runDbCli(['db', 'status', '--json']);
      final parsed2 = jsonDecode(st2Out) as Map<String, dynamic>;
      expect(parsed2['pinned_version'], 'bundled');
    });

    test('db status text mode reports activeSchemaVersion from local state', () async {
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.12',
          activeSchemaVersion: 2,
        ),
      );
      svc.dispose();

      final (code, out, err) = await runDbCli(['db', 'status']);
      expect(code, 0, reason: err);
      expect(out, contains('schema v2'));
    });

    test('db update defers cleanly on file lock without crashing', () async {
      addTearDown(() => DbCommand.applyPendingOverrideForTesting = null);
      DbCommand.applyPendingOverrideForTesting = (_) async {
        throw const FileSystemException('Simulated Windows file lock');
      };

      final (code, out, err) = await runDbCli(['db', 'update', '--json']);
      expect(code, 0, reason: err);
      final parsed = jsonDecode(out) as Map<String, dynamic>;
      expect(parsed['updated'], isFalse);
      expect(parsed['staged'], isTrue);
      expect(parsed['applied'], isFalse);
      expect(parsed['pending_version'], '2026.12.12');
      expect(File(p.join(tempDir.path, 'pokedex.sqlite.pending')).existsSync(), isTrue);

      // Text mode also succeeds cleanly and mentions staged/restart
      final (txtCode, txtOut, txtErr) = await runDbCli(['db', 'update']);
      expect(txtCode, 0, reason: txtErr);
      expect(txtOut.toLowerCase(), contains('staged'));
      expect(txtOut.toLowerCase(), contains('restart'));
    });

    test('db downgrade persists pin even when swap is deferred by file lock', () async {
      addTearDown(() => DbCommand.applyPendingOverrideForTesting = null);
      DbCommand.applyPendingOverrideForTesting = (_) async {
        throw const FileSystemException('Simulated Windows file lock');
      };

      final (code, out, err) = await runDbCli([
        'db',
        'downgrade',
        '2026.11.28',
        '--json',
      ]);
      expect(code, 0, reason: err);
      final parsed = jsonDecode(out) as Map<String, dynamic>;
      expect(parsed['pinned_version'], '2026.11.28');
      expect(parsed['staged'], isTrue);
      expect(parsed['applied'], isFalse);
      expect(parsed['pending_version'], '2026.11.28');

      // Pin must remain persisted in db_update_state.json
      final (_, stOut, _) = await runDbCli(['db', 'status', '--json']);
      final status = jsonDecode(stOut) as Map<String, dynamic>;
      expect(status['pinned_version'], '2026.11.28');
      expect(status['pending_version'], '2026.11.28');
    });

    test('db update --unpin preserves existing pin when manifest fetch fails', () async {
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.11.28',
          pinnedVersion: '2026.11.28',
        ),
      );
      svc.dispose();

      // Point to closed port to simulate offline/network failure
      final deadServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final deadPort = deadServer.port;
      await deadServer.close(force: true);

      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runPokeVaultCli(
        ['--db-dir', tempDir.path, '--offline', 'db', 'update', '--unpin'],
        out: out,
        err: err,
        dbManifestUrlOverride: 'http://127.0.0.1:$deadPort/manifest.json',
      );
      expect(code, isNot(0));

      final (_, stOut, _) = await runDbCli(['db', 'status', '--json']);
      final status = jsonDecode(stOut) as Map<String, dynamic>;
      expect(status['pinned_version'], '2026.11.28');
    });

    test('db status text mode reports pendingResetToBundled and db downgrade validates args', () async {
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.12',
          pendingResetToBundled: true,
        ),
      );
      svc.dispose();

      final (stCode, stOut, _) = await runDbCli(['db', 'status']);
      expect(stCode, 0);
      expect(stOut.toLowerCase(), contains('bundled'));
      expect(stOut.toLowerCase(), contains('pending'));

      // Blank or extra args must exit 64 (usage error)
      final (blankCode, _, _) = await runDbCli(['db', 'downgrade', '   ']);
      expect(blankCode, 64);

      final (extraCode, _, _) = await runDbCli(['db', 'downgrade', '2026.11.28', 'extra']);
      expect(extraCode, 64);
    });

    test('db update and db downgrade normalize JSON keys consistently', () async {
      final (upCode, upOut, upErr) = await runDbCli(['db', 'update', '--json']);
      expect(upCode, 0, reason: upErr);
      final upJson = jsonDecode(upOut) as Map<String, dynamic>;
      expect(upJson.containsKey('applied'), isTrue);
      expect(upJson.containsKey('staged'), isTrue);
      expect(upJson.containsKey('active_version'), isTrue);
      expect(upJson.containsKey('pinned_version'), isTrue);

      final (downCode, downOut, downErr) = await runDbCli([
        'db',
        'downgrade',
        '2026.11.28',
        '--json',
      ]);
      expect(downCode, 0, reason: downErr);
      final downJson = jsonDecode(downOut) as Map<String, dynamic>;
      expect(downJson.containsKey('applied'), isTrue);
      expect(downJson.containsKey('staged'), isTrue);
      expect(downJson.containsKey('active_version'), isTrue);
      expect(downJson.containsKey('pinned_version'), isTrue);
    });

    test('db update --unpin does not downgrade via stale older .pending when active is already latest', () async {
      await runDbCli(['db', 'update', '--json']);
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      final active = await svc.loadLocalState();
      await File(svc.pendingDbPath).writeAsBytes(
        await File(p.join(tempDir.path, 'pokedex.sqlite')).readAsBytes(),
      );
      await svc.saveLocalState(
        active.copyWith(
          pinnedVersion: '2026.11.28',
          pendingVersion: '2026.11.28',
          pendingSchemaVersion: 1,
        ),
      );
      svc.dispose();

      final (code, out, err) = await runDbCli(['db', 'update', '--unpin', '--json']);
      expect(code, 0, reason: err);
      final parsed = jsonDecode(out) as Map<String, dynamic>;
      expect(parsed['applied'], isFalse);
      expect(parsed['active_version'], '2026.12.12');
      expect(parsed['pinned_version'], isNull);
      expect(File(p.join(tempDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);
    });

    test('db update --unpin clears pendingResetToBundled when previously pinned to bundled', () async {
      await runDbCli(['db', 'update', '--json']);
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      final active = await svc.loadLocalState();
      await svc.saveLocalState(
        active.copyWith(
          pinnedVersion: DbUpdateLocalState.bundledVersionId,
          pendingResetToBundled: true,
        ),
      );
      svc.dispose();

      final (code, out, err) = await runDbCli(['db', 'update', '--unpin', '--json']);
      expect(code, 0, reason: err);
      final parsed = jsonDecode(out) as Map<String, dynamic>;
      expect(parsed['active_version'], '2026.12.12');
      expect(parsed['pinned_version'], isNull);

      final (_, stOut, _) = await runDbCli(['db', 'status', '--json']);
      final status = jsonDecode(stOut) as Map<String, dynamic>;
      expect(status['pending_reset_to_bundled'], isFalse);
    });

    test('db update does not misreport incompatible pendingSchemaVersion as locked', () async {
      await runDbCli(['db', 'update', '--json']);
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      final active = await svc.loadLocalState();
      await File(svc.pendingDbPath).writeAsBytes(
        await File(p.join(tempDir.path, 'pokedex.sqlite')).readAsBytes(),
      );
      await svc.saveLocalState(
        active.copyWith(
          pendingVersion: '2026.12.12',
          pendingSchemaVersion: 99,
        ),
      );
      svc.dispose();

      final (code, out, err) = await runDbCli(['db', 'update', '--json']);
      expect(code, 0, reason: err);
      final parsed = jsonDecode(out) as Map<String, dynamic>;
      expect(parsed['staged'], isFalse);
      expect(parsed['applied'], isFalse);
      expect(parsed['active_version'], '2026.12.12');
    });
  });
}
