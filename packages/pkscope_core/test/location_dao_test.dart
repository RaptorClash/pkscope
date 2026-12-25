import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PokemonDao location queries', () {
    Future<Database> createDb({required bool includeLocationNames}) async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await db.execute(
        'CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT)',
      );
      await db.insert('encounters', {
        'pokemon_id': 1,
        'gen': 'gen_1',
        'version': 'red',
        'location_data': 'Pallet Town (Starter)|||||Pallet Town|||gift|||5|||100',
      });
      await db.insert('encounters', {
        'pokemon_id': 16,
        'gen': 'gen_1',
        'version': 'red',
        'location_data': 'Route 1|||walk|||2-5|||50',
      });
      await db.insert('encounters', {
        'pokemon_id': 19,
        'gen': 'gen_1',
        'version': 'blue',
        'location_data': 'Route 1|||walk|||2-4|||50|||||Route 2|||walk|||3|||15',
      });
      await db.insert('encounters', {
        'pokemon_id': 129,
        'gen': 'gen_1',
        'version': 'red',
        'location_data': 'Route 1|||old-rod|||5|||100',
      });

      if (includeLocationNames) {
        await db.execute(
          'CREATE TABLE location_names ('
          'canonical_key TEXT NOT NULL, '
          'lang_code TEXT NOT NULL, '
          'display_name TEXT NOT NULL, '
          'PRIMARY KEY (canonical_key, lang_code))',
        );
        await db.insert('location_names', {
          'canonical_key': 'Pallet Town',
          'lang_code': 'en',
          'display_name': 'Pallet Town',
        });
        await db.insert('location_names', {
          'canonical_key': 'Pallet Town',
          'lang_code': 'de',
          'display_name': 'Alabastia',
        });
        await db.insert('location_names', {
          'canonical_key': 'Route 1',
          'lang_code': 'ja',
          'display_name': '1ばんどうろ',
        });
      }
      return db;
    }

    test('getAllLocationNames returns localized map from location_names', () async {
      final db = await createDb(includeLocationNames: true);
      final dao = PokemonDao(() async => db);

      final map = await dao.getAllLocationNames();
      expect(map['Pallet Town']?['de'], 'Alabastia');
      expect(map['Pallet Town']?['en'], 'Pallet Town');
      expect(map['Route 1']?['ja'], '1ばんどうろ');

      await db.close();
    });

    test('getAllLocationNames falls back to encounters when table is absent', () async {
      final db = await createDb(includeLocationNames: false);
      final dao = PokemonDao(() async => db);

      final map = await dao.getAllLocationNames();
      expect(map.keys, containsAll(['Pallet Town', 'Route 1', 'Route 2']));
      expect(map['Pallet Town']?['en'], 'Pallet Town');
      expect(map['Route 1']?['en'], 'Route 1');

      await db.close();
    });

    test('getEncountersForLocation filters by version and extracts methods', () async {
      final db = await createDb(includeLocationNames: true);
      final dao = PokemonDao(() async => db);

      final all = await dao.getEncountersForLocation('Route 1');
      expect(all.length, 3);
      final pidgey = all.firstWhere((e) => e['pokemon_id'] == 16);
      expect(pidgey['version'], 'red');
      expect(pidgey['method'], 'walk');

      final redOnly = await dao.getEncountersForLocation(
        'Route 1',
        versions: const ['red'],
      );
      expect(redOnly.map((e) => e['pokemon_id']).toSet(), {16, 129});

      final empty = await dao.getEncountersForLocation('Unknown Place');
      expect(empty, isEmpty);

      await db.close();
    });

    test('getAvailableLocationsForVersions returns distinct canonical keys', () async {
      final db = await createDb(includeLocationNames: true);
      final dao = PokemonDao(() async => db);

      final redLocs = await dao.getAvailableLocationsForVersions(['red']);
      expect(redLocs, {'Pallet Town', 'Route 1'});

      final blueLocs = await dao.getAvailableLocationsForVersions(['blue']);
      expect(blueLocs, {'Route 1', 'Route 2'});

      final empty = await dao.getAvailableLocationsForVersions([]);
      expect(empty, isEmpty);

      await db.close();
    });

    test('getEncountersForLocation escapes SQL LIKE wildcards', () async {
      final db = await createDb(includeLocationNames: true);
      await db.insert('encounters', {
        'pokemon_id': 25,
        'gen': 'gen_1',
        'version': 'yellow',
        'location_data': 'area_1|||walk|||3|||5',
      });
      await db.insert('encounters', {
        'pokemon_id': 26,
        'gen': 'gen_1',
        'version': 'yellow',
        'location_data': 'areaX1|||walk|||3|||5',
      });
      await db.insert('encounters', {
        'pokemon_id': 52,
        'gen': 'gen_1',
        'version': 'yellow',
        'location_data': '100% Cave|||walk|||10|||20',
      });
      await db.insert('encounters', {
        'pokemon_id': 53,
        'gen': 'gen_1',
        'version': 'yellow',
        'location_data': '1000 Cave|||walk|||10|||20',
      });

      final dao = PokemonDao(() async => db);

      // Exact match for underscore-containing key works and ignores areaX1
      final exactUnderscore = await dao.getEncountersForLocation('area_1');
      expect(exactUnderscore.map((e) => e['pokemon_id']).toList(), [25]);

      // Pure wildcard queries must NOT match unrelated rows
      expect(await dao.getEncountersForLocation('area%'), isEmpty);
      expect(await dao.getEncountersForLocation('_____'), isEmpty);
      expect(await dao.getEncountersForLocation('%'), isEmpty);

      // Exact match for percent-containing key works and ignores 1000 Cave
      final exactPercent = await dao.getEncountersForLocation('100% Cave');
      expect(exactPercent.map((e) => e['pokemon_id']).toList(), [52]);

      await db.close();
    });
  });
}
