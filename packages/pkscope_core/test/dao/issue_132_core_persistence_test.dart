import 'dart:convert';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Issue #132 — UserDex.fromMap custom_boxes guard', () {
    Map<String, dynamic> baseMap(Object? customBoxes) => {
          'id': 'dex_1',
          'title': 'Test',
          'region': 'national',
          'include_genders': 0,
          'include_regional': 0,
          'include_mega': 0,
          'include_gmax': 0,
          'include_other': 0,
          'is_shiny_dex': 0,
          'custom_boxes': customBoxes,
        };

    test('returns empty list for null, empty, invalid JSON, and non-list values', () {
      for (final raw in [null, '', '   ', '{not-json', '{"a":1}', '42', 'true']) {
        final dex = UserDex.fromMap(baseMap(raw));
        expect(dex.customBoxes, isEmpty, reason: 'Failed for raw=$raw');
      }
    });

    test('skips malformed elements while preserving valid custom boxes', () {
      final raw = jsonEncode([
        'bad-string',
        123,
        null,
        {
          'title': 'Box A',
          'pokemonIds': ['1', '2'],
          'regionKey': 'kanto',
          'columns': 6,
          'rows': 5,
        },
        {
          'title': 'Broken',
          'pokemonIds': 'not-a-list',
        },
      ]);
      final dex = UserDex.fromMap(baseMap(raw));
      expect(dex.customBoxes, hasLength(1));
      expect(dex.customBoxes.first.title, 'Box A');
      expect(dex.customBoxes.first.pokemonIds, ['1', '2']);
    });
  });

  group('Issue #132 — PokemonDao.getAllShinyLocks error caching', () {
    test('does not permanently cache empty list after a DB error', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 1,
        singleInstance: false,
      );
      addTearDown(db.close);

      var failNext = true;
      final dao = PokemonDao(() async {
        if (failNext) {
          throw StateError('transient db failure');
        }
        return db;
      });

      final first = await dao.getAllShinyLocks();
      expect(first, isEmpty);

      await db.execute('''
        CREATE TABLE shiny_locks (
          pokemon_id INTEGER,
          game TEXT,
          notes TEXT
        )
      ''');
      await db.insert('shiny_locks', {
        'pokemon_id': 150,
        'game': 'sv',
        'notes': 'locked',
      });

      failNext = false;
      final second = await dao.getAllShinyLocks();
      expect(second, hasLength(1));
      expect(second.first['pokemon_id'], 150);
    });
  });

  group('Issue #132 — DatabaseMigrator V12 defaults', () {
    test('V11 -> V12 migration sets include_trades and include_gifts DEFAULT 0', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 11,
        singleInstance: false,
      );
      addTearDown(db.close);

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
          is_shiny_dex INTEGER,
          updated_at INTEGER DEFAULT 0,
          deleted_at INTEGER DEFAULT 0
        )
      ''');

      await DatabaseMigrator.upgradeUserDataTables(db, 11, 12);

      final cols = await db.rawQuery("PRAGMA table_info('user_dexes')");
      final tradesCol = cols.firstWhere((c) => c['name'] == 'include_trades');
      final giftsCol = cols.firstWhere((c) => c['name'] == 'include_gifts');

      expect(tradesCol['dflt_value']?.toString(), '0');
      expect(giftsCol['dflt_value']?.toString(), '0');
    });
  });

  group('Issue #132 — UserDexDao transactions & tombstones', () {
    late Database db;
    late UserDexDao dao;
    late ShinyHuntDao huntDao;
    late EventInstanceDao eventDao;
    late ScannerTemplateDao tplDao;

    setUp(() async {
      db = await openDatabase(
        inMemoryDatabasePath,
        version: 21,
        singleInstance: false,
        onCreate: DatabaseMigrator.createUserDataTables,
        onUpgrade: DatabaseMigrator.upgradeUserDataTables,
      );
      dao = UserDexDao(() async => db);
      huntDao = ShinyHuntDao(() async => db);
      eventDao = EventInstanceDao(() async => db);
      tplDao = ScannerTemplateDao(() async => db);
    });

    tearDown(() async {
      await db.close();
    });

    test('saveStructure rolls back soft-deletes if batch insert fails', () async {
      await dao.saveStructure({
        'root': ['dex_a', 'dex_b'],
      });

      // Trigger failure during INSERT into folder_structure
      await db.execute('''
        CREATE TRIGGER fail_bad_child BEFORE INSERT ON folder_structure
        WHEN NEW.child_id = 'boom'
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END;
      ''');

      await expectLater(
        dao.saveStructure({
          'root': ['dex_a', 'boom'],
        }),
        throwsA(isA<DatabaseException>()),
      );

      final after = await dao.getStructure();
      expect(after['root'], ['dex_a', 'dex_b']);
    });

    test('cleanupOrphanedPokemon soft-resets orphaned rows instead of hard-deleting', () async {
      await dao.saveUserDex(
        UserDex(
          id: 'dex_1',
          title: 'Custom',
          region: 'custom_empty',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      );
      await dao.savePokemonStatus(
        'dex_1',
        '25__slot1',
        isCaught: true,
        isShiny: true,
        isAlpha: true,
        ribbons: ['champ'],
        teraTypes: ['electric'],
        languages: ['de'],
        metadata: PokemonEntryMetadata(
          ball: 'master',
          caughtDate: '2026-01-01',
          originGame: 'sv',
          notes: 'keep',
        ),
      );
      await dao.savePokemonStatus(
        'dex_1',
        '25__slot2',
        isCaught: true,
      );
      // Already blank orphan row should not be bumped again
      await db.insert('user_pokemon', {
        'dex_id': 'dex_1',
        'unique_id': '25__blank',
        'is_caught': 0,
        'is_shiny': 0,
        'is_ignored': 0,
        'is_alpha': 0,
        'caught_ribbons': '',
        'caught_tera_types': '',
        'caught_languages': '',
        'caught_ball': '',
        'caught_date': '',
        'origin_game': '',
        'notes': '',
        'updated_at': 123,
      });

      final count = await dao.cleanupOrphanedPokemon('dex_1', {'25__slot2'});
      expect(count, 1);

      final orphanRows = await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25__slot1'],
      );
      expect(orphanRows, hasLength(1), reason: 'Orphan row must be soft-reset, not deleted');
      final orphan = orphanRows.first;
      expect(orphan['is_caught'], 0);
      expect(orphan['is_shiny'], 0);
      expect(orphan['is_ignored'], 0);
      expect(orphan['is_alpha'], 0);
      expect(orphan['caught_ribbons'], '');
      expect(orphan['caught_tera_types'], '');
      expect(orphan['caught_languages'], '');
      expect(orphan['caught_ball'], '');
      expect(orphan['caught_date'], '');
      expect(orphan['origin_game'], '');
      expect(orphan['notes'], '');
      expect((orphan['updated_at'] as num).toInt(), greaterThan(0));

      final blankRows = await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25__blank'],
      );
      expect(blankRows.single['updated_at'], 123);

      // Active row untouched
      final activeRows = await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25__slot2'],
      );
      expect(activeRows.single['is_caught'], 1);
    });

    test('softResetUserDataForRestore tombstones all tables and DAOs accept executor+override', () async {
      await dao.saveFolder(DexFolder(id: 'folder_1', title: 'Main'));
      await dao.saveUserDexWithPokemon(
        UserDex(
          id: 'dex_1',
          title: 'Nat',
          region: 'national',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['1'],
        ),
      );
      await dao.saveStructure({
        'root': ['folder_1'],
        'folder_1': ['dex_1'],
      });
      await huntDao.saveShinyHunt(
        ShinyHunt(
          id: 'hunt_1',
          title: 'Mew',
          pokemonId: 151,
          pokemonName: 'Mew',
          game: 'emerald',
          generation: 3,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      );

      final hasEventTable =
          (await db.rawQuery("PRAGMA table_info('event_instances')")).isNotEmpty;
      if (hasEventTable) {
        await eventDao.saveInstance(
          const EventInstance(
            id: 'ev_1',
            dexId: 'dex_1',
            eventId: 'evt_mew',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
      }
      final hasTplTable =
          (await db.rawQuery("PRAGMA table_info('scanner_templates')")).isNotEmpty;
      if (hasTplTable) {
        await tplDao.mergeImportedTemplates([
          {
            'id': 'tpl_1',
            'name': 'Desktop 1',
            'kind': 'desktop',
            'payload_json': '{}',
            'created_at': 1000,
            'updated_at': 1000,
            'deleted_at': 0,
          },
        ]);
      }

      const tombstoneTs = 9999999999990;
      const restoreTs = tombstoneTs + 1;

      await db.transaction((txn) async {
        await dao.softResetUserDataForRestore(
          executor: txn,
          tombstoneTimestampMs: tombstoneTs,
        );

        // Restore only a fresh folder/dex/hunt/event/template inside same transaction
        await dao.saveFolder(
          DexFolder(id: 'folder_2', title: 'Restored'),
          executor: txn,
          updatedAtOverride: restoreTs,
        );
        await dao.saveUserDexWithPokemon(
          UserDex(
            id: 'dex_2',
            title: 'Restored Dex',
            region: 'kanto',
            includeGenders: false,
            includeRegional: false,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
            caughtIds: ['25'],
          ),
          executor: txn,
          updatedAtOverride: restoreTs,
        );
        await dao.saveStructure(
          {
            'root': ['folder_2'],
            'folder_2': ['dex_2'],
          },
          executor: txn,
          updatedAtOverride: restoreTs,
        );
        await huntDao.saveShinyHunt(
          ShinyHunt(
            id: 'hunt_2',
            title: 'Restored Hunt',
            pokemonId: 25,
            pokemonName: 'Pikachu',
            game: 'sv',
            generation: 9,
            method: 'outbreak',
            baseOdds: 4096,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
          executor: txn,
          updatedAtOverride: restoreTs,
        );
        if (hasEventTable) {
          await eventDao.saveInstance(
            const EventInstance(
              id: 'ev_2',
              dexId: 'dex_2',
              eventId: 'evt_pika',
              createdAt: 1000,
              updatedAt: 1000,
            ),
            executor: txn,
            updatedAtOverride: restoreTs,
          );
        }
        if (hasTplTable) {
          await tplDao.mergeImportedTemplates(
            [
              {
                'id': 'tpl_2',
                'name': 'Restored Tpl',
                'kind': 'desktop',
                'payload_json': '{}',
                'created_at': 1000,
                'updated_at': 1000,
                'deleted_at': 0,
              },
            ],
            executor: txn,
            updatedAtOverride: restoreTs,
          );
        }
      });

      final oldDex = (await db.query('user_dexes', where: 'id = ?', whereArgs: ['dex_1'])).single;
      expect(oldDex['deleted_at'], tombstoneTs);
      expect(oldDex['updated_at'], tombstoneTs);

      final oldMon = (await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '1'],
      )).single;
      expect(oldMon['is_caught'], 0);
      expect(oldMon['updated_at'], tombstoneTs);

      final oldHunt = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_1'])).single;
      expect(oldHunt['deleted_at'], tombstoneTs);

      final newDex = (await db.query('user_dexes', where: 'id = ?', whereArgs: ['dex_2'])).single;
      expect(newDex['deleted_at'], 0);
      expect(newDex['updated_at'], restoreTs);

      final newMon = (await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_2', '25'],
      )).single;
      expect(newMon['is_caught'], 1);
      expect(newMon['updated_at'], restoreTs);

      final newHunt = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_2'])).single;
      expect(newHunt['deleted_at'], 0);
      expect(newHunt['updated_at'], restoreTs);
    });
  });
}
