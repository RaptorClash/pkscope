import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();

  Future<Database> openV19Database() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 19,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE user_dexes (
              id TEXT PRIMARY KEY,
              title TEXT,
              region TEXT,
              include_genders INTEGER,
              include_regional INTEGER,
              include_mega INTEGER,
              include_gmax INTEGER,
              include_other INTEGER,
              include_trades INTEGER DEFAULT 0,
              include_gifts INTEGER DEFAULT 0,
              include_glitch INTEGER DEFAULT 0,
              include_events INTEGER DEFAULT 0,
              event_regions TEXT DEFAULT '[]',
              event_categories TEXT DEFAULT '[]',
              event_types TEXT DEFAULT '[]',
              event_view_mode TEXT DEFAULT 'by_event',
              special_games TEXT DEFAULT '[]',
              is_shiny_dex INTEGER,
              is_alpha INTEGER DEFAULT 0,
              mega_sort TEXT DEFAULT 'origin',
              gmax_sort TEXT DEFAULT 'origin',
              regional_sort TEXT DEFAULT 'mechanic',
              view_mode TEXT DEFAULT 'list',
              custom_boxes TEXT DEFAULT '[]',
              sync_links TEXT DEFAULT '[]',
              sort_mode TEXT DEFAULT 'dex',
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE folders (
              id TEXT PRIMARY KEY,
              title TEXT,
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE folder_structure (
              parent_id TEXT,
              child_id TEXT,
              order_index INTEGER,
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0,
              PRIMARY KEY (parent_id, child_id)
            )
          ''');
          await db.execute('''
            CREATE TABLE user_pokemon (
              dex_id TEXT,
              unique_id TEXT,
              is_caught INTEGER DEFAULT 0,
              is_shiny INTEGER DEFAULT 0,
              is_ignored INTEGER DEFAULT 0,
              is_alpha INTEGER DEFAULT 0,
              caught_ribbons TEXT DEFAULT '',
              caught_tera_types TEXT DEFAULT '',
              caught_languages TEXT DEFAULT '',
              updated_at INTEGER DEFAULT 0,
              PRIMARY KEY (dex_id, unique_id)
            )
          ''');
          await db.execute('''
            CREATE TABLE shiny_hunts (
              id TEXT PRIMARY KEY,
              title TEXT,
              pokemon_id INTEGER,
              pokemon_name TEXT,
              pokemon_form_id INTEGER,
              target_dex_id TEXT,
              target_unique_id TEXT,
              game TEXT,
              generation REAL,
              method TEXT,
              has_shiny_charm INTEGER DEFAULT 0,
              base_odds REAL,
              spawns_per_encounter INTEGER DEFAULT 1,
              current_encounters INTEGER DEFAULT 0,
              prior_phase_encounters INTEGER DEFAULT 0,
              increment_step INTEGER DEFAULT 1,
              status TEXT DEFAULT 'active',
              phase INTEGER DEFAULT 1,
              phase_history TEXT DEFAULT '[]',
              pause_history TEXT DEFAULT '[]',
              total_time_seconds INTEGER DEFAULT 0,
              ball_used TEXT,
              notes TEXT,
              hunting_type TEXT,
              target_gender TEXT,
              use_cute_charm INTEGER DEFAULT 0,
              target_forms TEXT DEFAULT '[]',
              custom_form_probability REAL,
              created_at INTEGER,
              updated_at INTEGER,
              completed_at INTEGER,
              timer_started_at INTEGER,
              last_interaction_at INTEGER,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
        },
      ),
    );
    return db;
  }

  group('user_pokemon collector metadata migration v20 & DAO', () {
    test('upgrades v19 -> v20 idempotently and supports Up -> Down -> Up safely', () async {
      final db = await openV19Database();
      addTearDown(() => db.close());

      await db.insert('user_dexes', {
        'id': 'dex_1',
        'title': 'Kanto',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await db.insert('user_pokemon', {
        'dex_id': 'dex_1',
        'unique_id': '25',
        'is_caught': 1,
        'updated_at': 100,
      });

      // Upgrade v19 -> v20
      await DatabaseMigrator.upgradeUserDataTables(db, 19, 20);
      final cols = (await db.rawQuery("PRAGMA table_info('user_pokemon')"))
          .map((r) => r['name'].toString())
          .toSet();
      expect(
        cols,
        containsAll(['caught_ball', 'caught_date', 'origin_game', 'notes']),
      );

      final row = (await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25'],
      )).single;
      expect(row['caught_ball'], equals(''));
      expect(row['caught_date'], equals(''));
      expect(row['origin_game'], equals(''));
      expect(row['notes'], equals(''));

      // Populate metadata
      await db.update(
        'user_pokemon',
        {
          'caught_ball': 'moon_ball',
          'caught_date': '2026-08-14',
          'origin_game': 'emerald',
          'notes': '6IV Ribbon Master',
        },
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25'],
      );

      // Idempotent re-upgrade & Up -> Down -> Up
      await DatabaseMigrator.downgradeUserDataTables(db, 20, 19);
      await DatabaseMigrator.upgradeUserDataTables(db, 19, 20);
      await DatabaseMigrator.upgradeUserDataTables(db, 20, 20);

      final afterRow = (await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25'],
      )).single;
      expect(afterRow['caught_ball'], equals('moon_ball'));
      expect(afterRow['caught_date'], equals('2026-08-14'));
      expect(afterRow['origin_game'], equals('emerald'));
      expect(afterRow['notes'], equals('6IV Ribbon Master'));
    });

    test('savePokemonStatus persists metadata non-destructively and survives uncatching', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 20,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      addTearDown(() => db.close());

      final dao = UserDexDao(() async => db);
      await dao.saveUserDex(UserDex(
        id: 'dex_meta',
        title: 'Living Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));

      final meta = PokemonEntryMetadata(
        ball: 'luxury_ball',
        caughtDate: '2026-10-01',
        originGame: 'scarlet',
        notes: 'Full odds shiny',
      );
      await dao.savePokemonStatus(
        'dex_meta',
        '25',
        isCaught: true,
        metadata: meta,
      );

      // Uncatch without passing metadata -> metadata must remain intact
      await dao.savePokemonStatus('dex_meta', '25', isCaught: false);

      final dexes = await dao.getAllUserDexes();
      final dex = dexes.single;
      expect(dex.caughtIds, isNot(contains('25')));
      expect(dex.entryMetadata['25'], equals(meta));

      // Clear metadata explicitly
      await dao.savePokemonStatus(
        'dex_meta',
        '25',
        metadata: const PokemonEntryMetadata.empty(),
      );
      final cleared = (await dao.getAllUserDexes()).single;
      expect(cleared.entryMetadata.containsKey('25'), isFalse);
    });

    test('saveUserDexWithPokemon persists entries that only have metadata', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 20,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      addTearDown(() => db.close());

      final dao = UserDexDao(() async => db);
      final dex = UserDex(
        id: 'dex_only_meta',
        title: 'Notes Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        entryMetadata: {
          '151': PokemonEntryMetadata(
            originGame: 'pokemon_go',
            notes: 'Pending transfer',
          ),
        },
      );

      await dao.saveUserDexWithPokemon(dex);
      final loaded = (await dao.getAllUserDexes()).single;
      expect(loaded.caughtIds, isEmpty);
      expect(loaded.entryMetadata['151']?.originGame, equals('pokemon_go'));
      expect(loaded.entryMetadata['151']?.notes, equals('Pending transfer'));
    });

    test('CloudSyncDao exports and merges metadata on v20 and safely ignores on v19', () async {
      final dbV20 = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 20,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      final dbV20Target = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 20,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      final dbV19Target = await openV19Database();
      addTearDown(() async {
        await dbV20.close();
        await dbV20Target.close();
        await dbV19Target.close();
      });

      final srcDao = UserDexDao(() async => dbV20);
      await srcDao.saveUserDex(UserDex.fallback('dex_sync'));
      await srcDao.savePokemonStatus(
        'dex_sync',
        '6',
        isCaught: true,
        metadata: PokemonEntryMetadata(
          ball: 'beast_ball',
          caughtDate: '2026-05-05',
          originGame: 'Custom ROM Hack',
          notes: 'Alpha Mark',
        ),
      );

      final exported = await CloudSyncDao(() async => dbV20).exportCloudSyncData();
      final exportedPokemon = (exported['user_pokemon'] as List).single as Map<String, dynamic>;
      expect(exportedPokemon['caught_ball'], equals('beast_ball'));
      expect(exportedPokemon['caught_date'], equals('2026-05-05'));
      expect(exportedPokemon['origin_game'], equals('Custom ROM Hack'));
      expect(exportedPokemon['notes'], equals('Alpha Mark'));

      // Merge into another v20 DB
      await CloudSyncDao(() async => dbV20Target).mergeCloudSyncData(exported);
      final syncedDex = (await UserDexDao(() async => dbV20Target).getAllUserDexes()).single;
      expect(syncedDex.entryMetadata['6']?.ball, equals('beast_ball'));
      expect(syncedDex.entryMetadata['6']?.originGame, equals('Custom ROM Hack'));

      // Merge into older v19 DB (missing metadata columns) must not crash
      await CloudSyncDao(() async => dbV19Target).mergeCloudSyncData(exported);
      final v19Rows = await dbV19Target.query('user_pokemon');
      expect(v19Rows, hasLength(1));
      expect(v19Rows.single['unique_id'], equals('6'));
    });
  });
}
