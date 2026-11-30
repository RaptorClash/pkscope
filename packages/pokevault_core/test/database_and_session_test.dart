import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pokevault_core/pokevault_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_core_db_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> seedMinimalPokedexDb(String dbPath) async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE pokemon (
              id INTEGER PRIMARY KEY,
              name_de TEXT,
              name_en TEXT,
              name_fr TEXT,
              name_es TEXT,
              name_it TEXT,
              name_ja TEXT,
              name_ko TEXT,
              name_zh_hans TEXT,
              name_zh_hant TEXT,
              has_gender_differences INTEGER,
              gender_rate INTEGER,
              capture_rate INTEGER,
              evolution_chain_id INTEGER,
              egg_groups TEXT,
              weight REAL,
              speed INTEGER,
              catch_rate_tags TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE forms (
              pokemon_id INTEGER,
              name TEXT,
              form_type TEXT,
              min_gen INTEGER,
              image_id INTEGER,
              types TEXT,
              exclusive_regions TEXT,
              forced_tera_type TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE ball_urls (ball_name TEXT, image_url TEXT);
          ''');
          await db.execute('''
            CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT);
          ''');
          await db.execute('''
            CREATE TABLE evolutions (chain_id INTEGER PRIMARY KEY, chain_json TEXT);
          ''');
          await db.execute('''
            CREATE TABLE matching_balls (unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT);
          ''');
          await db.execute('''
            CREATE TABLE gen1_base_stats (id INTEGER PRIMARY KEY, hp INTEGER, atk INTEGER, def INTEGER, spc INTEGER, spe INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE gen12_pre_evolutions (id INTEGER PRIMARY KEY, pre_id INTEGER, req TEXT);
          ''');
          await db.execute('''
            CREATE TABLE default_levels (pokemon_id INTEGER PRIMARY KEY, default_level INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE shiny_categories (pokemon_id INTEGER, category TEXT);
          ''');
          await db.execute('''
            CREATE TABLE abilities (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, desc_de TEXT, desc_en TEXT);
          ''');
          await db.execute('''
            CREATE TABLE moves (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, type TEXT, power INTEGER, accuracy INTEGER, pp INTEGER, damage_class TEXT, desc_de TEXT, desc_en TEXT);
          ''');
          await db.execute('''
            CREATE TABLE pokemon_moves (pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT);
          ''');
          await db.execute('''
            CREATE TABLE pokemon_abilities (pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE ribbons (id TEXT PRIMARY KEY, name_en TEXT, name_de TEXT, desc_en TEXT, desc_de TEXT, title_de TEXT, location_de TEXT, image_url TEXT, is_mark INTEGER, min_gen INTEGER, available_games TEXT);
          ''');
          await db.execute('''
            CREATE TABLE special_obtainable (pokemon_id INTEGER, form_name TEXT, region TEXT, obtain_type TEXT);
          ''');
          await db.execute('''
            CREATE TABLE gender_differences (pokemon_id INTEGER PRIMARY KEY, difference_de TEXT, difference_en TEXT);
          ''');
          await db.execute('''
            CREATE TABLE shiny_locks (pokemon_id INTEGER, game_version TEXT, form_name TEXT, reason TEXT);
          ''');

          await db.insert('pokemon', {
            'id': 6,
            'name_de': 'Glurak',
            'name_en': 'Charizard',
            'name_fr': 'Dracaufeu',
            'name_es': 'Charizard',
            'name_it': 'Charizard',
            'name_ja': 'リザードン',
            'name_ko': '리자몽',
            'name_zh_hans': '喷火龙',
            'name_zh_hant': '噴火龍',
            'has_gender_differences': 0,
            'gender_rate': 1,
            'capture_rate': 45,
            'evolution_chain_id': 2,
            'egg_groups': 'monster,dragon',
            'weight': 90.5,
            'speed': 100,
            'catch_rate_tags': '',
          });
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

  group('CoreDatabaseService & DAOs', () {
    test('opens user_data.sqlite in WAL mode and persists dexes, hunts & pokemon statuses', () async {
      await seedMinimalPokedexDb(p.join(tempDir.path, 'pokedex.sqlite'));

      final service = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.close);

      final userDb = await service.userDatabase;
      final journalMode = await userDb.rawQuery('PRAGMA journal_mode;');
      expect(journalMode.first.values.first.toString().toLowerCase(), 'wal');

      final dex = UserDex(
        id: 'dex_1',
        title: 'Kanto Living',
        region: 'kanto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await service.userDexDao.saveUserDex(dex);
      await service.userDexDao.savePokemonStatus(
        'dex_1',
        '6',
        isCaught: true,
        isShiny: true,
      );

      final loadedDexes = await service.userDexDao.getAllUserDexes();
      expect(loadedDexes, hasLength(1));
      expect(loadedDexes.first.caughtIds, contains('6'));
      expect(loadedDexes.first.shinyIds, contains('6'));

      final hunt = ShinyHunt(
        id: 'hunt_1',
        title: 'Charizard Hunt',
        pokemonId: 6,
        pokemonName: 'Glurak',
        game: 'FireRed',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        currentEncounters: 42,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      await service.shinyHuntDao.saveShinyHunt(hunt);
      final loadedHunt = await service.shinyHuntDao.getShinyHunt('hunt_1');
      expect(loadedHunt?.currentEncounters, 42);
    });

    test('cross-language Pokemon search finds by ID, German, French, and Japanese names', () async {
      await seedMinimalPokedexDb(p.join(tempDir.path, 'pokedex.sqlite'));

      final service = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.close);

      expect((await service.searchPokemon('#6')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('Glurak')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('Dracaufeu')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('リザードン')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('pika')).map((e) => e.id), [25]);
      expect(await service.searchPokemon(''), isEmpty);
    });

    test('readUserDataVersion increments when an external connection writes to user_data.sqlite', () async {
      final serviceA = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(serviceA.close);

      await serviceA.userDatabase;
      final v1 = await serviceA.readUserDataVersion();

      final dbB = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'user_data.sqlite'),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await dbB.rawQuery('PRAGMA busy_timeout = 5000;');
      await dbB.insert('folders', {
        'id': 'f_ext',
        'title': 'External',
        'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        'deleted_at': 0,
      });
      await dbB.close();

      final v2 = await serviceA.readUserDataVersion();
      expect(v2, isNot(equals(v1)));
    });
  });

  group('ServerSessionStore', () {
    test('writes, reads, validates token format, and clears session file', () async {
      final store = ServerSessionStore(databaseDirectory: tempDir.path);
      final token = ServerSessionStore.generateSecureToken();
      expect(token.length, greaterThanOrEqualTo(43));

      final session = ServerSessionInfo(
        host: '127.0.0.1',
        port: 59123,
        token: token,
        pid: pid,
        startedAt: DateTime.utc(2026, 11, 27),
      );
      await store.writeSession(session);

      final loaded = await store.readSession();
      expect(loaded, isNotNull);
      expect(loaded!.host, '127.0.0.1');
      expect(loaded.port, 59123);
      expect(loaded.token, token);
      expect(loaded.baseUri.toString(), 'http://127.0.0.1:59123');

      await store.clearSession();
      expect(await store.readSession(), isNull);
    });
  });

  group('CoreDatabasePathHelper (bin/ layout)', () {
    test('resolves parent database/ and reference pokedex.sqlite when exe lives in bin/', () async {
      final appRoot = Directory(p.join(tempDir.path, 'app_bundle'));
      final binDir = Directory(p.join(appRoot.path, 'bin'))..createSync(recursive: true);
      final parentDbDir = Directory(p.join(appRoot.path, 'database'))..createSync(recursive: true);
      final fakeExe = p.join(binDir.path, 'pokevault.exe');

      final resolvedDbDir = CoreDatabasePathHelper.resolveDatabaseDirectory(
        environment: const {},
        currentDirectory: tempDir.path,
        executablePath: fakeExe,
      );
      expect(p.normalize(resolvedDbDir), p.normalize(parentDbDir.path));

      final parentPokedex = File(p.join(parentDbDir.path, 'pokedex.sqlite'))
        ..writeAsStringSync('stub');
      expect(
        p.normalize(
          CoreDatabasePathHelper.resolveReferencePokedexPath(
            resolvedDbDir,
            currentDirectory: tempDir.path,
            executablePath: fakeExe,
          )!,
        ),
        p.normalize(parentPokedex.path),
      );

      // Also resolves parent/data/flutter_assets/assets/db/pokedex.sqlite when database/pokedex.sqlite is absent
      parentPokedex.deleteSync();
      final flutterDb = File(
        p.join(appRoot.path, 'data', 'flutter_assets', 'assets', 'db', 'pokedex.sqlite'),
      )..createSync(recursive: true);
      flutterDb.writeAsStringSync('stub_asset');

      expect(
        p.normalize(
          CoreDatabasePathHelper.resolveReferencePokedexPath(
            resolvedDbDir,
            currentDirectory: tempDir.path,
            executablePath: fakeExe,
          )!,
        ),
        p.normalize(flutterDb.path),
      );
    });
  });
}
