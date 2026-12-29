import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('UserDexDao.saveMultiplePokemonStatuses', () {
    late Database db;
    late UserDexDao dao;

    setUp(() async {
      db = await openDatabase(
        inMemoryDatabasePath,
        version: 19,
        singleInstance: false,
        onCreate: DatabaseMigrator.createUserDataTables,
        onUpgrade: DatabaseMigrator.upgradeUserDataTables,
      );
      dao = UserDexDao(() async => db);
      await dao.saveUserDex(
        UserDex(
          id: 'dex_1',
          title: 'National',
          region: 'national',
          includeGenders: false,
          includeRegional: true,
          includeMega: true,
          includeGMax: true,
          includeOther: true,
          isShinyDex: false,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('upserts multiple statuses atomically in a single transaction', () async {
      await dao.saveMultiplePokemonStatuses('dex_1', const [
        PokemonStatusBatchItem(uniqueId: '1', isCaught: true),
        PokemonStatusBatchItem(uniqueId: '2', isCaught: true, isShiny: true),
        PokemonStatusBatchItem(uniqueId: '3', isCaught: true, isAlpha: true),
      ]);

      final dexes = await dao.getAllUserDexes();
      expect(dexes, hasLength(1));
      final dex = dexes.first;
      expect(dex.caughtIds, containsAll(['1', '2', '3']));
      expect(dex.shinyIds, contains('2'));
      expect(dex.alphaIds, contains('3'));
    });

    test('preserves ribbons, tera types, languages, and untouched flags on partial update', () async {
      await dao.savePokemonStatus(
        'dex_1',
        '25',
        isCaught: false,
        isShiny: true,
        isAlpha: true,
        ribbons: ['champ'],
        teraTypes: ['electric'],
        languages: ['de', 'en'],
      );

      await dao.saveMultiplePokemonStatuses('dex_1', const [
        PokemonStatusBatchItem(uniqueId: '25', isCaught: true),
      ]);

      final rows = await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex_1', '25'],
      );
      expect(rows, hasLength(1));
      final row = rows.first;
      expect(row['is_caught'], 1);
      expect(row['is_shiny'], 1);
      expect(row['is_alpha'], 1);
      expect(row['caught_ribbons'], 'champ');
      expect(row['caught_tera_types'], 'electric');
      expect(row['caught_languages'], 'de,en');
    });

    test('empty list and blank uniqueIds are safe no-ops', () async {
      await dao.saveMultiplePokemonStatuses('dex_1', const []);
      await dao.saveMultiplePokemonStatuses('dex_1', const [
        PokemonStatusBatchItem(uniqueId: '', isCaught: true),
        PokemonStatusBatchItem(uniqueId: '4'),
      ]);

      final rows = await db.query('user_pokemon', where: 'dex_id = ?', whereArgs: ['dex_1']);
      expect(rows, isEmpty);
    });
  });
}
