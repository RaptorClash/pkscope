import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pkscope_cli/pkscope_cli.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

Future<void> _seedMinimalPokedex(String dbDir) async {
  sqfliteFfiInit();
  final dbPath = p.join(dbDir, 'pokedex.sqlite');
  final db = await databaseFactoryFfi.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE pokemon (
            id INTEGER PRIMARY KEY,
            name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT,
            name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT,
            has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER,
            evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER,
            catch_rate_tags TEXT
          );
        ''');
        await db.execute(
          'CREATE TABLE forms (pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT);',
        );
        await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);');
        await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);');
        await db.execute('CREATE TABLE ball_urls (ball_name TEXT, image_url TEXT);');
        await db.execute('CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT);');
        await db.execute('CREATE TABLE evolutions (chain_id INTEGER PRIMARY KEY, chain_json TEXT);');
        await db.execute('CREATE TABLE matching_balls (unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT);');
        await db.execute('CREATE TABLE gen1_base_stats (id INTEGER PRIMARY KEY, hp INTEGER, atk INTEGER, def INTEGER, spc INTEGER, spe INTEGER);');
        await db.execute('CREATE TABLE gen12_pre_evolutions (id INTEGER PRIMARY KEY, pre_id INTEGER, req TEXT);');
        await db.execute('CREATE TABLE default_levels (pokemon_id INTEGER PRIMARY KEY, default_level INTEGER);');
        await db.execute('CREATE TABLE shiny_categories (pokemon_id INTEGER, category TEXT);');
        await db.execute('CREATE TABLE abilities (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, desc_de TEXT, desc_en TEXT);');
        await db.execute('CREATE TABLE moves (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, type TEXT, power INTEGER, accuracy INTEGER, pp INTEGER, damage_class TEXT, desc_de TEXT, desc_en TEXT);');
        await db.execute('CREATE TABLE pokemon_moves (pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT);');
        await db.execute('CREATE TABLE pokemon_abilities (pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER);');
        await db.execute('CREATE TABLE ribbons (id TEXT PRIMARY KEY, name_en TEXT, name_de TEXT, desc_en TEXT, desc_de TEXT, title_de TEXT, location_de TEXT, image_url TEXT, is_mark INTEGER, min_gen INTEGER, available_games TEXT);');
        await db.execute('CREATE TABLE special_obtainable (pokemon_id INTEGER, form_name TEXT, region TEXT, obtain_type TEXT);');
        await db.execute('CREATE TABLE gender_differences (pokemon_id INTEGER PRIMARY KEY, difference_de TEXT, difference_en TEXT);');
        await db.execute('CREATE TABLE shiny_locks (pokemon_id INTEGER, game_version TEXT, form_name TEXT, reason TEXT);');

        await db.insert('pokemon', {
          'id': 25,
          'name_de': 'Pikachu',
          'name_en': 'Pikachu',
          'name_fr': 'Pikachu',
          'name_es': 'Pikachu',
          'name_it': 'Pikachu',
          'name_ja': 'ピカチュウ',
          'name_ko': '피카츄',
          'name_zh_hans': '皮卡丘',
          'name_zh_hant': '皮卡丘',
          'has_gender_differences': 1,
          'gender_rate': 4,
          'capture_rate': 190,
          'evolution_chain_id': 10,
          'egg_groups': 'field,fairy',
          'weight': 6.0,
          'speed': 90,
          'catch_rate_tags': '',
        });
        await db.insert('pokemon', {
          'id': 133,
          'name_de': 'Evoli',
          'name_en': 'Eevee',
          'name_fr': 'Évoli',
          'name_es': 'Eevee',
          'name_it': 'Eevee',
          'name_ja': 'イーブイ',
          'name_ko': '이브이',
          'name_zh_hans': '伊布',
          'name_zh_hant': '伊布',
          'has_gender_differences': 1,
          'gender_rate': 1,
          'capture_rate': 45,
          'evolution_chain_id': 67,
          'egg_groups': 'field',
          'weight': 6.5,
          'speed': 55,
          'catch_rate_tags': '',
        });
      },
    ),
  );
  await db.close();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_cli_live_test_');
    await _seedMinimalPokedex(tempDir.path);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('routes all CLI commands through authenticated Live GUI REST API', () async {
    final token = ServerSessionStore.generateSecureToken();
    final hits = <String>[];
    var trackerRunning = false;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      final auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $token') {
        req.response.statusCode = 401;
        await req.response.close();
        return;
      }

      final bodyRaw = await utf8.decoder.bind(req).join();
      final body = bodyRaw.trim().isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(bodyRaw) as Map)
          : <String, dynamic>{};
      final key = '${req.method} ${req.uri.path}';
      hits.add(key);

      req.response.headers.contentType = ContentType.json;

      switch (key) {
        case 'GET /api/status':
          req.response.write(jsonEncode({
            'app': 'PokéVault',
            'version': '1.7.0',
            'dexCount': 1,
            'activeHuntCount': 1,
            'trackerRunning': trackerRunning,
          }));
        case 'GET /api/dexes':
          req.response.write(jsonEncode({
            'dexes': [
              {'id': 'dex_live_1', 'title': 'Live Kanto', 'region': 'kanto_regional', 'caughtIds': ['25'], 'shinyIds': []}
            ]
          }));
        case 'POST /api/dexes':
          req.response.write(jsonEncode({
            'id': 'dex_live_2',
            'title': body['title'],
            'region': body['region'],
            'includeTrades': body['includeTrades'] ?? false,
            'includeGifts': body['includeGifts'] ?? false,
            'includeGlitch': body['includeGlitch'] ?? false,
            'folderId': body['folderId'] ?? 'root',
          }));
        case 'GET /api/dexes/dex_live_1/entries':
          req.response.write(jsonEncode({
            'dex': {'id': 'dex_live_1', 'title': 'Live Kanto', 'region': 'kanto_regional'},
            'entries': [{'id': 25}],
          }));
        case 'PATCH /api/dexes/dex_live_1':
          req.response.write(jsonEncode({'id': 'dex_live_1', 'title': body['title']}));
        case 'DELETE /api/dexes/dex_live_1':
          req.response.write('{}');
        case 'GET /api/folders':
          req.response.write(jsonEncode({
            'folders': [{'id': 'f_live_1', 'title': 'Live Folder'}],
            'structure': {'root': ['f_live_1']},
          }));
        case 'POST /api/folders':
          req.response.write(jsonEncode({'id': 'f_live_2', 'title': body['title']}));
        case 'DELETE /api/folders/f_live_1':
          req.response.write('{}');
        case 'GET /api/pokemon/search':
          final q = (req.uri.queryParameters['q'] ?? '').toLowerCase();
          final results = [
            {
              'id': 25,
              'name': 'Pikachu',
              'nameDe': 'Pikachu',
              'nameEn': 'Pikachu',
              'captureRate': 190,
              'eggGroups': ['field', 'fairy'],
              'weight': 6.0,
              'speed': 90,
              'genderRate': 4,
              'hasGenderDifferences': true,
              'evolutionChainId': 10,
            },
            {
              'id': 133,
              'name': 'Eevee',
              'nameDe': 'Evoli',
              'nameEn': 'Eevee',
              'captureRate': 45,
              'eggGroups': ['field'],
              'weight': 6.5,
              'speed': 55,
              'genderRate': 1,
              'hasGenderDifferences': true,
              'evolutionChainId': 67,
            },
          ].where((m) => '${m['id']}' == q || m['nameEn'].toString().toLowerCase().contains(q) || m['nameDe'].toString().toLowerCase().contains(q)).toList();
          req.response.write(jsonEncode({'results': results}));
        case 'POST /api/dex/mark':
          req.response.write(jsonEncode({
            'dexId': body['dexId'],
            'pokemonId': body['pokemonId'],
            'uniqueId': body['uniqueId'],
            'isCaught': body['caught'] ?? false,
            'isShiny': body['shiny'] ?? false,
            'isAlpha': body['alpha'] ?? false,
          }));
        case 'POST /api/dex/mark-batch':
          final items = (body['items'] as List).cast<Map>();
          final updated = items
              .map((raw) {
                final item = Map<String, dynamic>.from(raw);
                return {
                  'dexId': body['dexId'],
                  'uniqueId': item['uniqueId'] ?? '${item['pokemonId']}',
                  'isCaught': item['caught'] ?? false,
                  'isShiny': item['shiny'] ?? false,
                  'isAlpha': item['alpha'] ?? false,
                };
              })
              .toList();
          req.response.write(jsonEncode({
            'dexId': body['dexId'],
            'count': updated.length,
            'updated': updated,
          }));
        case 'GET /api/shiny/hunts':
          req.response.write(jsonEncode({
            'hunts': [
              {'id': 'h_live_1', 'title': 'Live Pikachu', 'pokemon_id': 25, 'pokemon_name': 'Pikachu', 'phase': 1, 'current_encounters': 12, 'status': 'active'}
            ]
          }));
        case 'POST /api/shiny/hunts':
          req.response.write(jsonEncode({
            'id': 'h_live_2',
            'title': body['title'],
            'pokemon_id': body['pokemonId'],
            'pokemon_name': body['pokemonName'],
            'phase': 1,
            'current_encounters': 0,
            'status': 'active',
          }));
        case 'POST /api/shiny/inc':
          req.response.write(jsonEncode({
            'id': body['huntId'] ?? 'h_live_1',
            'title': 'Live Pikachu',
            'current_encounters': 15,
            'phase': 1,
          }));
        case 'POST /api/shiny/phase':
          req.response.write(jsonEncode({
            'id': body['huntId'],
            'phase': 2,
            'current_encounters': 0,
          }));
        case 'PATCH /api/shiny/hunts/h_live_1':
          req.response.write(jsonEncode({'id': 'h_live_1', 'status': body['status']}));
        case 'DELETE /api/shiny/hunts/h_live_1':
          req.response.write('{}');
        case 'GET /api/export':
          final fmt = req.uri.queryParameters['format'] ?? 'json';
          final incMeta = req.uri.queryParameters['include_metadata'] == 'true';
          if (fmt == 'xlsx') {
            final bytes = XlsxExporter.buildBackupWorkbook(
              dexes: const [],
              hunts: const [],
              includeMetadata: incMeta,
            );
            req.response.write(jsonEncode({
              'format': 'xlsx',
              'encoding': 'base64',
              'includeMetadata': incMeta,
              'content': base64Encode(bytes),
            }));
          } else {
            req.response.write(jsonEncode({'format': 'json', 'dexes': [], 'folders': []}));
          }
        case 'POST /api/sync':
          req.response.write(jsonEncode({'synced': true, 'timestamp': '2026-11-28T00:00:00Z'}));
        case 'GET /api/tracker/status':
          req.response.write(jsonEncode({'running': trackerRunning}));
        case 'GET /api/tracker/windows':
          req.response.write(jsonEncode({
            'windows': [{'title': 'mGBA - Emerald', 'emulatorType': 'gba'}]
          }));
        case 'POST /api/tracker/start':
          trackerRunning = true;
          req.response.write(jsonEncode({'running': true, 'window': body['window']}));
        case 'POST /api/tracker/stop':
          trackerRunning = false;
          req.response.write(jsonEncode({'running': false}));
        default:
          req.response.statusCode = 404;
          req.response.write(jsonEncode({'error': 'Not mocked: $key'}));
      }
      await req.response.close();
    });

    await ServerSessionStore(databaseDirectory: tempDir.path).writeSession(
      ServerSessionInfo(
        host: '127.0.0.1',
        port: server.port,
        token: token,
        pid: pid,
        startedAt: DateTime.now().toUtc(),
      ),
    );

    Future<(int, String, String)> runLive(List<String> args) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runPkScopeCli(
        ['--db-dir', tempDir.path, ...args],
        out: out,
        err: err,
      );
      return (code, out.toString(), err.toString());
    }

    expect(jsonDecode((await runLive(['status', '--json'])).$2)['mode'], 'live');
    expect((await runLive(['dex', 'list', '--json'])).$1, 0);
    expect((await runLive(['dex', 'show', 'dex_live_1', '--json'])).$1, 0);
    expect((await runLive(['dex', 'create', '--name', 'Live2', '--json'])).$1, 0);
    final liveCreateSpecial = await runLive([
      'dex',
      'create',
      '--name',
      'LiveSpecial',
      '--trades',
      '--gifts',
      '--glitch',
      '--folder',
      'f_live_1',
      '--json',
    ]);
    expect(liveCreateSpecial.$1, 0, reason: 'stderr: ${liveCreateSpecial.$3}');
    final liveSpecialJson = jsonDecode(liveCreateSpecial.$2) as Map<String, dynamic>;
    expect(liveSpecialJson['includeTrades'], isTrue);
    expect(liveSpecialJson['includeGifts'], isTrue);
    expect(liveSpecialJson['includeGlitch'], isTrue);
    expect(liveSpecialJson['folderId'], 'f_live_1');

    final liveBadFolder = await runLive([
      'dex',
      'create',
      '--name',
      'LiveBadFolder',
      '--folder',
      'nonexistent_folder',
    ]);
    expect(liveBadFolder.$1, isNonZero);
    expect(liveBadFolder.$3, contains('nonexistent_folder'));
    expect((await runLive(['dex', 'rename', 'dex_live_1', 'LiveRenamed', '--json'])).$1, 0);
    expect((await runLive(['dex', 'delete', 'dex_live_1', '--json'])).$1, 0);

    expect((await runLive(['folder', 'list', '--json'])).$1, 0);
    expect((await runLive(['folder', 'create', 'NewFolder', '--json'])).$1, 0);
    expect((await runLive(['folder', 'delete', 'f_live_1', '--recursive'])).$1, 0);

    expect((await runLive(['search', 'Pikachu', '--json'])).$1, 0);
    final infoRes = await runLive(['info', '25', '--json']);
    expect(infoRes.$1, 0);
    final infoJson = jsonDecode(infoRes.$2) as Map<String, dynamic>;
    expect(infoJson['weight'], 6.0);
    expect(infoJson['speed'], 90);
    expect(infoJson['genderRate'], 4);
    expect(infoJson['hasGenderDifferences'], isTrue);

    final breedRes = await runLive(['calc', 'breed', '--start', '25', '--target', '133', '--json']);
    expect(breedRes.$1, 0, reason: 'stderr: ${breedRes.$3}');
    final breedJson = jsonDecode(breedRes.$2) as Map<String, dynamic>;
    expect(breedJson['paths'], isNotEmpty);

    expect((await runLive(['mark', '--dex', 'dex_live_1', '--pokemon', '25', '--shiny', '--json'])).$1, 0);

    expect((await runLive(['shiny', 'list', '--json'])).$1, 0);
    expect((await runLive(['shiny', 'create', '--pokemon', '25', '--json'])).$1, 0);
    expect((await runLive(['shiny', 'inc', '--id', 'h_live_1', '--step', '3', '--json'])).$1, 0);
    expect((await runLive(['shiny', 'phase', '--id', 'h_live_1', '--pokemon', '25', '--json'])).$1, 0);
    expect((await runLive(['shiny', 'complete', 'h_live_1', '--json'])).$1, 0);
    expect((await runLive(['shiny', 'delete', 'h_live_1', '--json'])).$1, 0);

    expect((await runLive(['export', '--format', 'json'])).$1, 0);
    final liveXlsxPath = p.join(tempDir.path, 'live_backup.xlsx');
    expect((await runLive(['export', '--format', 'xlsx', '--out', liveXlsxPath, '--json'])).$1, 0);
    expect(File(liveXlsxPath).readAsBytesSync().sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);
    final liveXlsxMetaPath = p.join(tempDir.path, 'live_backup_meta.xlsx');
    expect((await runLive(['export', '--format', 'xlsx', '--out', liveXlsxMetaPath, '--include-metadata', '--json'])).$1, 0);
    expect(File(liveXlsxMetaPath).readAsBytesSync().sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);
    expect(jsonDecode((await runLive(['sync', '--json'])).$2)['synced'], isTrue);

    expect((await runLive(['tracker', 'windows'])).$2, contains('mGBA'));
    expect(jsonDecode((await runLive(['tracker', 'start', '--window', 'mGBA', '--json'])).$2)['running'], isTrue);
    expect(jsonDecode((await runLive(['tracker', 'status', '--json'])).$2)['running'], isTrue);
    expect(jsonDecode((await runLive(['tracker', 'stop', '--json'])).$2)['running'], isFalse);

    expect(hits, contains('POST /api/sync'));
    expect(hits, contains('POST /api/dex/mark'));
    expect(hits, contains('POST /api/tracker/start'));

    // Issue #139: Range mark 1-150 must use POST /api/dex/mark-batch in 1 request
    final hitsBeforeBatch = hits.length;
    final batchRes = await runLive(['mark', 'dex_live_1', '1-150', '--caught', '--json']);
    expect(batchRes.$1, 0, reason: 'stderr: ${batchRes.$3}');
    final batchJson = jsonDecode(batchRes.$2) as Map<String, dynamic>;
    expect(batchJson['count'], 150);
    final batchHits = hits.sublist(hitsBeforeBatch);
    expect(batchHits, contains('POST /api/dex/mark-batch'));
    expect(batchHits.where((h) => h == 'POST /api/dex/mark'), isEmpty);
    expect(batchHits.where((h) => h == 'GET /api/pokemon/search'), isEmpty);
  });
}
