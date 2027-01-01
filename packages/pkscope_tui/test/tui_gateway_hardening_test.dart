import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:pkscope_tui/pkscope_tui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

Future<void> _seedPokedex(String dbDir) async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    p.join(dbDir, 'pokedex.sqlite'),
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT, name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT, has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER, evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER, catch_rate_tags TEXT);',
        );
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
      },
    ),
  );
  await db.close();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_tui_gw_test_');
    await _seedPokedex(tempDir.path);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('_trackWrite catches async failures and displays status toast without crashing', () async {
    final token = ServerSessionStore.generateSecureToken();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      switch ('${req.method} ${req.uri.path}') {
        case 'GET /api/status':
          req.response.write(jsonEncode({'app': 'PKScope', 'dexCount': 1}));
        case 'GET /api/dexes':
          req.response.write(jsonEncode({
            'dexes': [
              {'id': 'dex_1', 'title': 'Live Kanto', 'region': 'kanto_regional', 'caughtIds': [], 'shinyIds': []}
            ]
          }));
        case 'GET /api/folders':
          req.response.write(jsonEncode({'folders': [], 'structure': {'root': ['dex_1']}}));
        case 'GET /api/shiny/hunts':
          req.response.write(jsonEncode({'hunts': []}));
        case 'GET /api/events':
          req.response.write(jsonEncode({'events': []}));
        case 'POST /api/dex/mark':
          req.response.statusCode = 500;
          req.response.write(jsonEncode({'error': 'boom-500'}));
        default:
          req.response.statusCode = 404;
          req.response.write('{}');
      }
      await req.response.close();
    });

    final uncaughtErrors = <Object>[];
    await runZonedGuarded(() async {
      final app = TuiApp(
        databaseDirectory: tempDir.path,
        overrideApiUri: Uri.parse('http://127.0.0.1:${server.port}'),
        overrideToken: token,
        width: 100,
        height: 30,
      );
      await app.initialize();
      addTearDown(app.dispose);

      // Toggle caught on slot 0 -> triggers _trackWrite(_persistPokemonMark(...)) -> HTTP 500
      app.handleInput(const TuiInputEvent.char(' '));
      await app.flushPendingWrites();

      expect(app.statusMessage, contains('Write failed'));
    }, (error, _) {
      uncaughtErrors.add(error);
    });

    expect(uncaughtErrors, isEmpty);
  });

  test('TuiApp falls back from Live API to SQLite WAL when server drops mid-session', () async {
    final token = ServerSessionStore.generateSecureToken();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var closed = false;

    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      switch ('${req.method} ${req.uri.path}') {
        case 'GET /api/status':
          req.response.write(jsonEncode({'app': 'PKScope', 'dexCount': 1}));
        case 'GET /api/dexes':
          req.response.write(jsonEncode({
            'dexes': [
              {'id': 'dex_1', 'title': 'Live Kanto', 'region': 'kanto_regional', 'caughtIds': [], 'shinyIds': []}
            ]
          }));
        case 'GET /api/folders':
          req.response.write(jsonEncode({'folders': [], 'structure': {'root': ['dex_1']}}));
        case 'GET /api/shiny/hunts':
          req.response.write(jsonEncode({'hunts': []}));
        case 'GET /api/events':
          req.response.write(jsonEncode({'events': []}));
        default:
          req.response.statusCode = 404;
          req.response.write('{}');
      }
      await req.response.close();
    });

    // Seed dex_1 into SQLite as well so fallback persistence has a target
    final db = CoreDatabaseService(databaseDirectory: tempDir.path);
    await db.userDexDao.saveUserDex(
      UserDex(
        id: 'dex_1',
        title: 'Live Kanto',
        region: 'kanto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
    await db.close();

    final app = TuiApp(
      databaseDirectory: tempDir.path,
      overrideApiUri: Uri.parse('http://127.0.0.1:${server.port}'),
      overrideToken: token,
      width: 100,
      height: 30,
    );
    await app.initialize();
    addTearDown(app.dispose);
    expect(app.isLiveConnected, isTrue);

    // Drop server mid-session
    await server.close(force: true);
    closed = true;

    // Trigger write while live client still thought it was connected
    app.handleInput(const TuiInputEvent.char(' '));
    await app.flushPendingWrites();

    expect(closed, isTrue);
    expect(app.isLiveConnected, isFalse);

    // Verify write fell back to SQLite WAL
    final verifyDb = CoreDatabaseService(databaseDirectory: tempDir.path);
    addTearDown(verifyDb.close);
    final dex = (await verifyDb.userDexDao.getAllUserDexes()).firstWhere((d) => d.id == 'dex_1');
    expect(dex.caughtIds, isNotEmpty);
  });

  test('createQuickHunt succeeds offline without pokedex.sqlite using fallback name', () async {
    final noCatalogDir = await Directory.systemTemp.createTemp('pkscope_tui_no_catalog_');
    addTearDown(() async {
      if (noCatalogDir.existsSync()) {
        await noCatalogDir.delete(recursive: true);
      }
    });
    // Seed an empty pokedex.sqlite so CoreDatabasePathHelper does not fall back to workspace assets/db/pokedex.sqlite
    sqfliteFfiInit();
    final emptyCatalog = await databaseFactoryFfi.openDatabase(
      p.join(noCatalogDir.path, 'pokedex.sqlite'),
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT, name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT, has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER, evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER, catch_rate_tags TEXT);',
          );
          await db.execute(
            'CREATE TABLE forms (pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT);',
          );
          await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);');
          await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);');
        },
      ),
    );
    await emptyCatalog.close();

    final app = TuiApp(
      databaseDirectory: noCatalogDir.path,
      width: 100,
      height: 30,
    );
    await app.initialize();
    addTearDown(app.dispose);

    await app.createQuickHunt(25);

    final verifyDb = CoreDatabaseService(databaseDirectory: noCatalogDir.path);
    addTearDown(verifyDb.close);
    final hunts = await verifyDb.shinyHuntDao.getAllShinyHunts();
    expect(hunts, hasLength(1));
    expect(hunts.single.pokemonId, 25);
    expect(hunts.single.pokemonName, 'Pokemon #25');
  });
}
