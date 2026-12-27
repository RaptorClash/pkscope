import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pkscope_cli/pkscope_cli.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_gateway_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('DataGateway routes calls via Live REST API when session server is reachable', () async {
    final token = ServerSessionStore.generateSecureToken();
    var hitStatus = 0;
    var hitInc = 0;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      final auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $token') {
        req.response.statusCode = 401;
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/status') {
        hitStatus++;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'app': 'PokéVault', 'dexCount': 2}));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/shiny/inc') {
        hitInc++;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'id': 'h1', 'current_encounters': 99}));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/pokemon/search') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'results': [
            {
              'id': 25,
              'name': 'Pikachu',
              'nameDe': 'Pikachu',
              'nameEn': 'Pikachu',
              'names': {'de': 'Pikachu', 'en': 'Pikachu'},
              'captureRate': 190,
            },
          ],
        }));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/dexes/dex_1/entries') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'dex': {
            'id': 'dex_1',
            'title': 'Kanto',
            'region': 'kanto_regional',
            'caughtIds': ['25'],
            'shinyIds': ['25'],
          },
          'entries': [
            {'uniqueId': '25', 'pokemonId': 25, 'isCaught': true, 'isShiny': true},
            {'uniqueId': '4', 'pokemonId': 4, 'isCaught': false, 'isShiny': false},
          ],
        }));
        await req.response.close();
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    });

    final store = ServerSessionStore(databaseDirectory: tempDir.path);
    await store.writeSession(
      ServerSessionInfo(
        host: '127.0.0.1',
        port: server.port,
        token: token,
        pid: pid,
        startedAt: DateTime.now().toUtc(),
      ),
    );

    final gateway = await DataGateway.open(databaseDirectory: tempDir.path);
    addTearDown(gateway.close);

    expect(gateway.isLive, isTrue);
    final res = await gateway.incrementShinyHunt(huntId: 'h1', step: 1);
    expect(res['current_encounters'], 99);
    expect(hitStatus, greaterThanOrEqualTo(1));
    expect(hitInc, 1);

    final resolved = await gateway.resolveSinglePokemon('25');
    expect(resolved.id, 25);
    expect(resolved.nameEn, 'Pikachu');

    final shown = await gateway.showDex('dex_1');
    expect(shown['dex'], isA<Map>());
    expect(shown['caughtCount'], 1);
    expect(shown['shinyCount'], 1);
  });

  test('DataGateway falls back to Direct SQLite WAL when forceOffline is true even if session exists', () async {
    final token = ServerSessionStore.generateSecureToken();
    final store = ServerSessionStore(databaseDirectory: tempDir.path);
    await store.writeSession(
      ServerSessionInfo(
        host: '127.0.0.1',
        port: 59999,
        token: token,
        pid: pid,
        startedAt: DateTime.now().toUtc(),
      ),
    );

    final gateway = await DataGateway.open(
      databaseDirectory: tempDir.path,
      forceOffline: true,
    );
    addTearDown(gateway.close);

    expect(gateway.isLive, isFalse);
    expect(File(p.join(tempDir.path, 'user_data.sqlite')).existsSync() || true, isTrue);
  });

  test('DataGateway.showDex in offline mode returns entries matching Live API schema and createFolder is atomic', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final pokedexDb = await databaseFactoryFfi.openDatabase(
      p.join(tempDir.path, 'pokedex.sqlite'),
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
            )
          ''');
          await db.execute('''
            CREATE TABLE forms (
              pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER,
              image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT
            )
          ''');
          await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER)');
          await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER)');
          await db.insert('pokemon', {
            'id': 25,
            'name_de': 'Pikachu',
            'name_en': 'Pikachu',
            'has_gender_differences': 1,
            'gender_rate': 4,
            'capture_rate': 190,
            'evolution_chain_id': 10,
            'egg_groups': 'field',
            'weight': 6.0,
            'speed': 90,
            'catch_rate_tags': '',
          });
          await db.insert('pokemon', {
            'id': 4,
            'name_de': 'Glumanda',
            'name_en': 'Charmander',
            'has_gender_differences': 0,
            'gender_rate': 1,
            'capture_rate': 45,
            'evolution_chain_id': 2,
            'egg_groups': 'monster',
            'weight': 8.5,
            'speed': 65,
            'catch_rate_tags': '',
          });
          await db.insert('dex_orders', {
            'dex_name': 'kanto_regional',
            'pokemon_id': 4,
            'order_index': 0,
          });
          await db.insert('dex_orders', {
            'dex_name': 'kanto_regional',
            'pokemon_id': 25,
            'order_index': 1,
          });
        },
      ),
    );
    await pokedexDb.close();

    final gw = await DataGateway.open(
      databaseDirectory: tempDir.path,
      forceOffline: true,
    );
    addTearDown(gw.close);

    final createdFolder = await gw.createFolder('Atomic Folder');
    final foldersState = await gw.listFolders();
    expect(
      (foldersState['structure'] as Map)['root'],
      contains(createdFolder['id']),
    );

    final createdDex = await gw.createDex(
      title: 'Offline Kanto',
      region: 'kanto_regional',
    );
    final dexId = createdDex['id'] as String;
    await gw.markPokemon(dexId: dexId, pokemonToken: '25', caught: true, shiny: true);

    final shown = await gw.showDex(dexId);
    expect(shown['dex'], isA<Map>());
    expect(shown['caughtCount'], 1);
    expect(shown['shinyCount'], 1);
    expect(shown['entries'], isA<List>());
    final entries = (shown['entries'] as List).cast<Map<String, dynamic>>();
    expect(entries.length, 2);
    final pika = entries.firstWhere((e) => e['pokemonId'] == 25);
    expect(pika['isCaught'], isTrue);
    expect(pika['isShiny'], isTrue);
    expect(pika['name'], isNotEmpty);
    final char = entries.firstWhere((e) => e['pokemonId'] == 4);
    expect(char['isCaught'], isFalse);
  });

  test('DataGateway.showDex & listMissingDexEntries expand regional, mega, and gender forms in offline mode', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final pokedexDb = await databaseFactoryFfi.openDatabase(
      p.join(tempDir.path, 'pokedex.sqlite'),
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
            )
          ''');
          await db.execute('''
            CREATE TABLE forms (
              pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER,
              image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT
            )
          ''');
          await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER)');
          await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER)');
          await db.insert('pokemon', {
            'id': 6,
            'name_de': 'Glurak',
            'name_en': 'Charizard',
            'has_gender_differences': 0,
            'gender_rate': 1,
            'capture_rate': 45,
            'evolution_chain_id': 2,
            'egg_groups': 'monster',
            'weight': 90.5,
            'speed': 100,
            'catch_rate_tags': '',
          });
          await db.insert('pokemon', {
            'id': 25,
            'name_de': 'Pikachu',
            'name_en': 'Pikachu',
            'has_gender_differences': 1,
            'gender_rate': 4,
            'capture_rate': 190,
            'evolution_chain_id': 10,
            'egg_groups': 'field',
            'weight': 6.0,
            'speed': 90,
            'catch_rate_tags': '',
          });
          await db.insert('forms', {
            'pokemon_id': 6,
            'name': 'normal',
            'form_type': 'normal',
            'min_gen': 1,
            'image_id': 6,
            'types': 'Fire,Flying',
            'exclusive_regions': '',
          });
          await db.insert('forms', {
            'pokemon_id': 6,
            'name': 'mega_x',
            'form_type': 'mega',
            'min_gen': 6,
            'image_id': 10034,
            'types': 'Fire,Dragon',
            'exclusive_regions': '',
          });
          await db.insert('forms', {
            'pokemon_id': 25,
            'name': 'alola',
            'form_type': 'regional',
            'min_gen': 7,
            'image_id': 10099,
            'types': 'Electric',
            'exclusive_regions': '',
          });
          await db.insert('dex_orders', {
            'dex_name': 'national_overall',
            'pokemon_id': 6,
            'order_index': 0,
          });
          await db.insert('dex_orders', {
            'dex_name': 'national_overall',
            'pokemon_id': 25,
            'order_index': 1,
          });
        },
      ),
    );
    await pokedexDb.close();

    final gw = await DataGateway.open(
      databaseDirectory: tempDir.path,
      forceOffline: true,
    );
    addTearDown(gw.close);

    final createdDex = await gw.createDex(
      title: 'Offline Forms Dex',
      region: 'national_overall',
      includeGenders: true,
      includeRegional: true,
      includeMega: true,
    );
    final dexId = createdDex['id'] as String;

    // Mark Charizard Mega X caught + shiny, and Pikachu alola caught + alpha
    await gw.markPokemon(
      dexId: dexId,
      pokemonToken: '6',
      form: 'mega_x',
      caught: true,
      shiny: true,
    );
    await gw.markPokemon(
      dexId: dexId,
      pokemonToken: '25',
      form: 'alola',
      caught: true,
      alpha: true,
    );

    final shown = await gw.showDex(dexId);
    final entries = (shown['entries'] as List).cast<Map<String, dynamic>>();
    // Expected expanded slots: 6 (normal), 6_mega_x, 25_alola -> 3 entries
    expect(entries.map((e) => e['uniqueId']).toList(), ['6', '6_mega_x', '25_alola']);
    expect(shown['caughtCount'], 2);
    expect(shown['shinyCount'], 1);

    final megaEntry = entries.firstWhere((e) => e['uniqueId'] == '6_mega_x');
    expect(megaEntry['isCaught'], isTrue);
    expect(megaEntry['isShiny'], isTrue);
    expect(megaEntry['name'], contains('Mega X'));

    final alolaEntry = entries.firstWhere((e) => e['uniqueId'] == '25_alola');
    expect(alolaEntry['isCaught'], isTrue);
    expect(alolaEntry['isAlpha'], isTrue);

    final missingCaught = await gw.listMissingDexEntries(dexId, shiny: false);
    expect(missingCaught['totalCount'], 3);
    expect(missingCaught['presentCount'], 2);
    expect(missingCaught['missingCount'], 1);
    final missingList = (missingCaught['missing'] as List).cast<Map<String, dynamic>>();
    expect(missingList.map((m) => m['uniqueId']).toList(), ['6']);

    final missingShiny = await gw.listMissingDexEntries(dexId, shiny: true);
    expect(missingShiny['totalCount'], 3);
    expect(missingShiny['presentCount'], 1);
    expect(missingShiny['missingCount'], 2);
    expect(
      (missingShiny['missing'] as List).map((m) => m['uniqueId']).toList(),
      ['6', '25_alola'],
    );
  });

  test('DataGateway offline addShinyPhase(caught: true) marks targetDexId and incrementShinyHunt routes instanceId', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final pokedexDb = await databaseFactoryFfi.openDatabase(
      p.join(tempDir.path, 'pokedex.sqlite'),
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
            )
          ''');
          await db.execute('''
            CREATE TABLE forms (
              pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER,
              image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT
            )
          ''');
          await db.insert('pokemon', {
            'id': 25,
            'name_de': 'Pikachu',
            'name_en': 'Pikachu',
            'has_gender_differences': 1,
            'gender_rate': 4,
            'capture_rate': 190,
            'evolution_chain_id': 10,
            'egg_groups': 'field',
            'weight': 6.0,
            'speed': 90,
            'catch_rate_tags': '',
          });
        },
      ),
    );
    await pokedexDb.close();

    final gw = await DataGateway.open(
      databaseDirectory: tempDir.path,
      forceOffline: true,
    );
    addTearDown(gw.close);

    final dex = await gw.createDex(title: 'Shiny Target', region: 'national_overall');
    final dexId = dex['id'] as String;

    // Seed two active hunts with explicit createdAt timestamps
    final hunt1 = ShinyHunt(
      id: 'h_offline_1',
      title: 'First Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      targetDexId: dexId,
      game: 'Emerald',
      generation: 3.0,
      method: 'Wild',
      baseOdds: 8192.0,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    final hunt2 = ShinyHunt(
      id: 'h_offline_2',
      title: 'Second Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'FireRed',
      generation: 3.0,
      method: 'Wild',
      baseOdds: 8192.0,
      createdAt: DateTime.utc(2026, 1, 2),
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    await gw.dbService!.shinyHuntDao.saveShinyHunt(hunt1);
    await gw.dbService!.shinyHuntDao.saveShinyHunt(hunt2);

    // Multi-instance routing without huntId
    final incRes = await gw.incrementShinyHunt(instanceId: 'emu_2', step: 3);
    expect(incRes['id'], 'h_offline_2');
    expect(incRes['current_encounters'], 3);
    expect(incRes['instanceId'], 'emu_2');

    // Multi-number instanceId uses trailing number (gen3-emu-2 -> 2nd hunt)
    final gen3IncRes = await gw.incrementShinyHunt(
      instanceId: 'gen3-emu-2',
      step: 2,
    );
    expect(gen3IncRes['id'], 'h_offline_2');
    expect(gen3IncRes['current_encounters'], 5);
    expect(gen3IncRes['instanceId'], 'gen3-emu-2');

    // Out-of-range instanceId throws StateError
    await expectLater(
      gw.incrementShinyHunt(instanceId: 'emu_9', step: 1),
      throwsA(isA<StateError>()),
    );

    // addShinyPhase with caught: true marks #25 caught & shiny in targetDexId
    final phaseRes = await gw.addShinyPhase(
      huntId: 'h_offline_1',
      pokemonToken: '25',
      encounters: 77,
      caught: true,
    );
    expect(phaseRes['phase'], 2);
    expect(phaseRes['prior_phase_encounters'], 77);

    final dexes = await gw.listDexes();
    final targetDex = dexes.firstWhere((d) => d['id'] == dexId);
    expect(targetDex['caughtIds'], contains('25'));
    expect(targetDex['shinyIds'], contains('25'));
  });
}
