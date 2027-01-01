import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/services/dao/database_migrator.dart';
import 'package:pkscope/services/dao/pokemon_dao.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late PokemonDao pokemonDao;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE pokemon (
              id INTEGER PRIMARY KEY,
              name_de TEXT,
              name_en TEXT,
              type1 TEXT,
              type2 TEXT,
              generation INTEGER,
              is_legendary INTEGER,
              is_mythical INTEGER
            );
          ''');
          await db.execute('''
            CREATE TABLE forms (
              id INTEGER PRIMARY KEY,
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
            CREATE TABLE shiny_locks (
              id INTEGER PRIMARY KEY,
              pokemon_id INTEGER,
              game_version TEXT,
              reason TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE dex_orders (
              dex_name TEXT,
              pokemon_id INTEGER,
              order_index INTEGER
            );
          ''');
          await db.execute('''
            CREATE TABLE special_dexes (
              dex_name TEXT,
              pokemon_id INTEGER
            );
          ''');
          await db.execute('''
            CREATE TABLE ribbons (
              id TEXT PRIMARY KEY,
              name_de TEXT,
              name_en TEXT,
              description_de TEXT,
              description_en TEXT,
              image_path TEXT,
              group_name TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE default_levels (
              pokemon_id INTEGER PRIMARY KEY,
              default_level INTEGER
            );
          ''');
          await db.execute('''
            CREATE TABLE shiny_categories (
              pokemon_id INTEGER,
              category TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE matching_balls (
              unique_id TEXT PRIMARY KEY,
              normal_balls TEXT,
              shiny_balls TEXT
            );
          ''');
        },
      ),
    );

    // Insert mock data
    await db.insert('pokemon', {
      'id': 25,
      'name_de': 'Pikachu',
      'name_en': 'Pikachu',
      'type1': 'electric',
      'type2': null,
      'generation': 1,
      'is_legendary': 0,
      'is_mythical': 0,
    });
    await db.insert('forms', {
      'id': 2501,
      'pokemon_id': 25,
      'name': 'pikachu-alola-cap',
      'form_type': 'cap',
      'min_gen': 7,
      'image_id': 25,
      'types': 'electric',
      'exclusive_regions': 'alola',
    });
    await db.insert('shiny_locks', {
      'id': 1,
      'pokemon_id': 25,
      'game_version': 'lets-go-pikachu',
      'reason': 'Starter Pikachu cannot be shiny',
    });
    await db.insert('dex_orders', {
      'dex_name': 'kanto',
      'pokemon_id': 25,
      'order_index': 25,
    });
    await db.insert('ribbons', {
      'id': 'champion_kalos',
      'name_de': 'Kalos-Champ-Band',
      'name_en': 'Kalos Champion Ribbon',
      'description_de': 'Band für Sieg über Liga',
      'description_en': 'Ribbon for League',
      'image_path': 'kalos.png',
      'group_name': 'champion',
    });
    await db.insert('default_levels', {
      'pokemon_id': 25,
      'default_level': 5,
    });
    await db.insert('shiny_categories', {
      'pokemon_id': 25,
      'category': 'gen1_wild',
    });
    await db.insert('matching_balls', {
      'unique_id': '3_normal',
      'normal_balls': 'nest_ball',
      'shiny_balls': 'dusk_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '252_normal',
      'normal_balls': 'friend_ball',
      'shiny_balls': 'dive_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '412_plant',
      'normal_balls': 'nest_ball',
      'shiny_balls': 'dive_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '638_normal',
      'normal_balls': 'dive_ball,heavy_ball',
      'shiny_balls': 'love_ball',
    });

    pokemonDao = PokemonDao(() async => db);
  });

  tearDown(() async {
    await db.close();
  });

  group('PokemonDao Isolated Tests (TDD)', () {
    test('getAllPokemon retrieves pokemon with forms', () async {
      final list = await pokemonDao.getAllPokemon();
      expect(list.length, equals(1));
      expect(list.first.id, equals(25));
      expect(list.first.nameDe, equals('Pikachu'));
      expect(list.first.forms.length, equals(1));
      expect(list.first.forms.first.name, equals('pikachu-alola-cap'));
    });

    test('getShinyLocks and getAllShinyLocks retrieve locks from DB and cache', () async {
      final allLocks = await pokemonDao.getAllShinyLocks();
      expect(allLocks.length, equals(1));
      expect(allLocks.first['pokemon_id'], equals(25));

      final pikachuLocks = await pokemonDao.getShinyLocks(25);
      expect(pikachuLocks.length, equals(1));

      final emptyLocks = await pokemonDao.getShinyLocks(999);
      expect(emptyLocks, isEmpty);
    });

    test('getAllDexOrders builds map including national_overall fallback', () async {
      final orders = await pokemonDao.getAllDexOrders();
      expect(orders.containsKey('kanto'), isTrue);
      expect(orders['kanto'], equals([25]));
      expect(orders.containsKey('national_overall'), isTrue);
    });

    test('getAllRibbons returns cached reference and clearMemoryCache invalidates it', () async {
      final r1 = await pokemonDao.getAllRibbons();
      final r2 = await pokemonDao.getAllRibbons();
      expect(identical(r1, r2), isTrue);

      pokemonDao.clearMemoryCache();
      final r3 = await pokemonDao.getAllRibbons();
      expect(identical(r1, r3), isFalse);
      expect(r3.length, equals(1));
    });

    test('getDefaultLevel and getShinyCategories cache results per pokemonId', () async {
      final lvl1 = await pokemonDao.getDefaultLevel(25);
      expect(lvl1, equals(5));

      final lvlDefault = await pokemonDao.getDefaultLevel(999);
      expect(lvlDefault, equals(15)); // default fallback

      final cats = await pokemonDao.getShinyCategories(25);
      expect(cats, equals(['gen1_wild']));
    });

    test('getMatchingBalls resolves instance, gender, special and glitch ids and stops at <id>_normal', () async {
      final instance = await pokemonDao.getMatchingBalls('638_normal__1');
      expect(instance?['normal'], equals(['dive_ball', 'heavy_ball']));
      expect(instance?['shiny'], equals(['love_ball']));

      final genderF = await pokemonDao.getMatchingBalls('3_f');
      expect(genderF?['normal'], equals(['nest_ball']));

      final special = await pokemonDao.getMatchingBalls('638_special_event');
      expect(special?['normal'], equals(['dive_ball', 'heavy_ball']));

      final glitch = await pokemonDao.getMatchingBalls('252_vc_glitch');
      expect(glitch?['normal'], equals(['friend_ball']));

      // Species without a normal row must return null after <id>_normal
      expect(await pokemonDao.getMatchingBalls('412'), isNull);
    });

    test('getBasePokemonId caches results, handles -1 and unknown ids, and clears on clearMemoryCache', () async {
      await db.execute('''
        CREATE TABLE evolutions (
          chain_id INTEGER PRIMARY KEY,
          chain_json TEXT
        );
      ''');
      await db.insert('evolutions', {
        'chain_id': 10,
        'chain_json': '{"species_id": 25}',
      });

      expect(await pokemonDao.getBasePokemonId(-1), equals(-1));
      expect(await pokemonDao.getBasePokemonId(10), equals(25));
      expect(await pokemonDao.getBasePokemonId(999), equals(-1));

      // Mutate DB after caching: cached values must still be returned
      await db.delete('evolutions', where: 'chain_id = ?', whereArgs: [10]);
      await db.insert('evolutions', {
        'chain_id': 999,
        'chain_json': '{"species_id": 150}',
      });

      expect(await pokemonDao.getBasePokemonId(10), equals(25));
      expect(await pokemonDao.getBasePokemonId(999), equals(-1));

      pokemonDao.clearMemoryCache();
      expect(await pokemonDao.getBasePokemonId(10), equals(-1));
      expect(await pokemonDao.getBasePokemonId(999), equals(150));
    });

    test('getMovesCount and getAbilitiesCount return exact counts via COUNT(*)', () async {
      await db.execute('CREATE TABLE moves (id INTEGER PRIMARY KEY, name_en TEXT);');
      await db.execute('CREATE TABLE abilities (id INTEGER PRIMARY KEY, name_en TEXT);');

      expect(await pokemonDao.getMovesCount(), equals(0));
      expect(await pokemonDao.getAbilitiesCount(), equals(0));

      await db.insert('moves', {'id': 1, 'name_en': 'Pound'});
      await db.insert('moves', {'id': 2, 'name_en': 'Karate Chop'});
      await db.insert('moves', {'id': 3, 'name_en': 'Double Slap'});
      await db.insert('abilities', {'id': 1, 'name_en': 'Stench'});
      await db.insert('abilities', {'id': 2, 'name_en': 'Drizzle'});

      expect(await pokemonDao.getMovesCount(), equals(3));
      expect(await pokemonDao.getAbilitiesCount(), equals(2));
    });

    test('DatabaseMigrator.ensureAppDatabaseIndexes creates idx_encounters_version used by query planner', () async {
      await db.execute('''
        CREATE TABLE encounters (
          id INTEGER PRIMARY KEY,
          pokemon_id INTEGER,
          version TEXT,
          location_data TEXT
        );
      ''');
      final versions = ['red', 'blue', 'yellow', 'gold', 'silver', 'crystal', 'ruby', 'sapphire'];
      final batch = db.batch();
      for (int i = 1; i <= 200; i++) {
        batch.insert('encounters', {
          'id': i,
          'pokemon_id': (i % 151) + 1,
          'version': versions[i % versions.length],
          'location_data': 'route-${(i % 20) + 1}|||walk',
        });
      }
      await batch.commit(noResult: true);

      await DatabaseMigrator.ensureAppDatabaseIndexes(db);
      await db.execute('ANALYZE;');

      final indexes = await db.rawQuery("PRAGMA index_list('encounters')");
      final indexNames = indexes.map((r) => r['name']?.toString()).toSet();
      expect(indexNames, contains('idx_encounters_version'));

      final plan = await db.rawQuery(
        "EXPLAIN QUERY PLAN SELECT pokemon_id FROM encounters WHERE version IN ('red', 'blue')",
      );
      final planText = plan.map((r) => r.values.join(' ')).join('\n');
      expect(planText, contains('idx_encounters_version'));
    });
  });
}
