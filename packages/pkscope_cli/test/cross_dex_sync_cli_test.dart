import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pkscope_cli/pkscope_cli.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_cli_sync_test_');
    // Seed a minimal reference pokedex.sqlite so DataGateway.resolveSinglePokemon
    // and getAllDexOrders work in offline direct-SQLite mode.
    final refDb = await openDatabase(
      p.join(tempDir.path, 'pokedex.sqlite'),
      version: 1,
      singleInstance: false,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE pokemon (
            id INTEGER PRIMARY KEY,
            name_de TEXT,
            name_en TEXT,
            names_json TEXT,
            has_gender_diff INTEGER DEFAULT 0,
            gender_rate INTEGER DEFAULT 4,
            capture_rate INTEGER DEFAULT 190,
            evolution_chain_id INTEGER DEFAULT 1,
            egg_groups TEXT DEFAULT '[]',
            weight INTEGER DEFAULT 60,
            speed INTEGER DEFAULT 90,
            catch_rate_tags TEXT DEFAULT '[]',
            forms_json TEXT DEFAULT '[]'
          )
        ''');
        await db.execute('''
          CREATE TABLE forms (
            pokemon_id INTEGER,
            form_name TEXT,
            form_type TEXT,
            min_gen INTEGER DEFAULT 1,
            image_id INTEGER,
            types TEXT DEFAULT '[]',
            past_types TEXT DEFAULT '[]',
            exclusive_regions TEXT DEFAULT '[]',
            forced_tera_type TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE dex_orders (
            dex_name TEXT,
            pokemon_id INTEGER,
            order_index INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE special_dexes (
            dex_name TEXT,
            pokemon_id INTEGER
          )
        ''');
        await db.insert('pokemon', {
          'id': 25,
          'name_de': 'Pikachu',
          'name_en': 'Pikachu',
          'names_json': '{"de":"Pikachu","en":"Pikachu"}',
          'forms_json': '[]',
        });
        await db.insert('forms', {
          'pokemon_id': 25,
          'form_name': 'normal',
          'form_type': 'normal',
          'min_gen': 1,
          'image_id': 25,
          'types': '["electric"]',
        });
        await db.insert('dex_orders', {'dex_name': 'hoenn', 'pokemon_id': 25, 'order_index': 1});
        await db.insert('dex_orders', {'dex_name': 'paldea_national', 'pokemon_id': 25, 'order_index': 25});
      },
    );
    await refDb.close();
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> seedDexes(CoreDatabaseService db) async {
    await db.userDexDao.saveUserDex(
      UserDex(
        id: 'hoenn',
        title: 'Hoenn',
        region: 'hoenn',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        syncLinks: const [
          DexSyncLink(targetDexId: 'nat'),
          DexSyncLink(targetDexId: 'shiny'),
        ],
      ),
    );
    await db.userDexDao.saveUserDex(
      UserDex(
        id: 'nat',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
    await db.userDexDao.saveUserDex(
      UserDex(
        id: 'shiny',
        title: 'Shiny Nat',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: true,
      ),
    );
  }

  test('offline DataGateway.markPokemon propagates caught to linked dexes and respects Shiny-Dex guard', () async {
    final gw = await DataGateway.open(databaseDirectory: tempDir.path, forceOffline: true);
    try {
      await seedDexes(gw.dbService!);

      final res = await gw.markPokemon(
        dexId: 'hoenn',
        pokemonToken: '25',
        caught: true,
      );
      expect(res['syncedDexIds'], contains('nat'));
      expect(res['syncedDexIds'], isNot(contains('shiny')));

      final dexes = await gw.dbService!.userDexDao.getAllUserDexes();
      final nat = dexes.firstWhere((d) => d.id == 'nat');
      final shinyDex = dexes.firstWhere((d) => d.id == 'shiny');
      expect(CrossDexLookup.isStatusSet(nat.caughtIds, '25'), isTrue);
      expect(CrossDexLookup.isStatusSet(shinyDex.caughtIds, '25'), isFalse);

      // Shiny catch propagates to Shiny-Dex too
      final shinyRes = await gw.markPokemon(
        dexId: 'hoenn',
        pokemonToken: '25',
        caught: true,
        shiny: true,
      );
      expect(shinyRes['syncedDexIds'], containsAll(['nat', 'shiny']));
      final dexesAfter = await gw.dbService!.userDexDao.getAllUserDexes();
      expect(
        CrossDexLookup.isStatusSet(
          dexesAfter.firstWhere((d) => d.id == 'shiny').shinyIds,
          '25',
        ),
        isTrue,
      );
    } finally {
      await gw.close();
    }
  });

  test('offline DataGateway.markPokemon respects propagateSync: false (--no-sync)', () async {
    final gw = await DataGateway.open(databaseDirectory: tempDir.path, forceOffline: true);
    try {
      await seedDexes(gw.dbService!);

      final res = await gw.markPokemon(
        dexId: 'hoenn',
        pokemonToken: '25',
        caught: true,
        propagateSync: false,
      );
      expect(res['syncedDexIds'], isEmpty);

      final dexes = await gw.dbService!.userDexDao.getAllUserDexes();
      expect(
        CrossDexLookup.isStatusSet(dexes.firstWhere((d) => d.id == 'nat').caughtIds, '25'),
        isFalse,
      );
    } finally {
      await gw.close();
    }
  });
}
