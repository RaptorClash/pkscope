import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/dao/user_dex_dao.dart';
import 'package:pkscope/services/dao/database_migrator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late UserDexDao userDexDao;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 13,
        onCreate: DatabaseMigrator.createUserDataTables,
      ),
    );
    userDexDao = UserDexDao(() async => db);
  });

  tearDown(() async {
    await db.close();
  });

  group('UserDexDao Isolated Tests (TDD)', () {
    test('saveUserDex and getAllUserDexes persists and retrieves dexes with pokemon status', () async {
      final dex = UserDex(
        id: 'dex-1',
        title: 'Kanto Living Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      await userDexDao.saveUserDex(dex);

      await userDexDao.savePokemonStatus(
        'dex-1',
        '25',
        isCaught: true,
        isShiny: true,
        isAlpha: false,
        ribbons: ['champion_kalos'],
        teraTypes: ['electric'],
        languages: ['de', 'en'],
      );

      final dexes = await userDexDao.getAllUserDexes();
      expect(dexes.length, equals(1));
      final loaded = dexes.first;
      expect(loaded.id, equals('dex-1'));
      expect(loaded.title, equals('Kanto Living Dex'));
      expect(loaded.caughtIds.contains('25'), isTrue);
      expect(loaded.shinyIds.contains('25'), isTrue);
      expect(loaded.caughtRibbons['25'], equals(['champion_kalos']));
      expect(loaded.caughtTeraTypes['25'], equals(['electric']));
      expect(loaded.caughtLanguages['25'], equals(['de', 'en']));
    });

    test('deleteUserDex performs soft delete and unlinks folder structure', () async {
      final dex = UserDex(
        id: 'dex-del',
        title: 'To Delete',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(dex);
      expect((await userDexDao.getAllUserDexes()).length, equals(1));

      await userDexDao.deleteUserDex('dex-del');
      expect((await userDexDao.getAllUserDexes()).length, equals(0));
    });

    test('cleanupOrphanedPokemon deletes removed custom form unique IDs', () async {
      final dex = UserDex(
        id: 'dex-orphan',
        title: 'Orphan Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(dex);

      // Save valid and orphan unique IDs
      await userDexDao.savePokemonStatus('dex-orphan', '25', isCaught: true);
      await userDexDao.savePokemonStatus('dex-orphan', '25__form_custom_old', isCaught: true);
      await userDexDao.savePokemonStatus('dex-orphan', '25__form_custom_active', isCaught: true);

      final deleted = await userDexDao.cleanupOrphanedPokemon(
        'dex-orphan',
        {'25', '25__form_custom_active'},
      );

      expect(deleted, equals(1));

      final loaded = (await userDexDao.getAllUserDexes()).first;
      expect(loaded.caughtIds.contains('25'), isTrue);
      expect(loaded.caughtIds.contains('25__form_custom_active'), isTrue);
      expect(loaded.caughtIds.contains('25__form_custom_old'), isFalse);
    });

    test('Folder CRUD and Structure management works as expected', () async {
      final folder = DexFolder(
        id: 'folder-1',
        title: 'Gen 1 Folders',
      );
      await userDexDao.saveFolder(folder);

      final folders = await userDexDao.getAllFolders();
      expect(folders.length, equals(1));
      expect(folders.first.title, equals('Gen 1 Folders'));

      await userDexDao.saveStructure({
        'root': ['folder-1'],
        'folder-1': ['dex-1', 'dex-2'],
      });

      final struct = await userDexDao.getStructure();
      expect(struct['root'], equals(['folder-1']));
      expect(struct['folder-1'], equals(['dex-1', 'dex-2']));

      // Delete non-recursive moves children to root
      await userDexDao.deleteFolder('folder-1', recursive: false);
      final foldersAfter = await userDexDao.getAllFolders();
      expect(foldersAfter, isEmpty);

      final structAfter = await userDexDao.getStructure();
      expect(structAfter['root']?.contains('dex-1'), isTrue);
      expect(structAfter['root']?.contains('dex-2'), isTrue);
    });

    test('clearUserData deletes all user table contents', () async {
      await userDexDao.saveUserDex(UserDex(
        id: 'd-1',
        title: 'D1',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await userDexDao.saveFolder(DexFolder(id: 'f-1', title: 'F1'));

      await userDexDao.clearUserData();

      expect(await userDexDao.getAllUserDexes(), isEmpty);
      expect(await userDexDao.getAllFolders(), isEmpty);
    });

    test('savePokemonStatus partial sequential updates preserve untouched columns', () async {
      final dex = UserDex(
        id: 'dex-atomic',
        title: 'Atomic Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(dex);

      await userDexDao.savePokemonStatus('dex-atomic', '25', isCaught: true);
      await userDexDao.savePokemonStatus('dex-atomic', '25', isShiny: true);
      await userDexDao.savePokemonStatus('dex-atomic', '25', isAlpha: true);
      await userDexDao.savePokemonStatus(
        'dex-atomic',
        '25',
        ribbons: ['r1', 'r2'],
        teraTypes: ['electric'],
        languages: ['de'],
      );
      await userDexDao.savePokemonStatus('dex-atomic', '25', isCaught: false);

      final loaded = (await userDexDao.getAllUserDexes()).first;
      expect(loaded.caughtIds.contains('25'), isFalse);
      expect(loaded.shinyIds.contains('25'), isTrue);
      expect(loaded.alphaIds.contains('25'), isTrue);
      expect(loaded.caughtRibbons['25'], equals(['r1', 'r2']));
      expect(loaded.caughtTeraTypes['25'], equals(['electric']));
      expect(loaded.caughtLanguages['25'], equals(['de']));
    });

    test('savePokemonStatus handles concurrent Future.wait partial writes without lost updates', () async {
      final dex = UserDex(
        id: 'dex-race',
        title: 'Race Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: true,
      );
      await userDexDao.saveUserDex(dex);

      await Future.wait([
        userDexDao.savePokemonStatus('dex-race', '150_normal', isCaught: true),
        userDexDao.savePokemonStatus('dex-race', '150_normal', isShiny: true),
        userDexDao.savePokemonStatus('dex-race', '150_normal', isAlpha: true),
        userDexDao.savePokemonStatus(
          'dex-race',
          '150_normal',
          ribbons: ['champion'],
        ),
      ]);

      final loaded = (await userDexDao.getAllUserDexes()).first;
      expect(loaded.caughtIds.contains('150_normal'), isTrue);
      expect(loaded.shinyIds.contains('150_normal'), isTrue);
      expect(loaded.alphaIds.contains('150_normal'), isTrue);
      expect(loaded.caughtRibbons['150_normal'], equals(['champion']));
    });

    test('savePokemonStatus executes single atomic upsert without pre-SELECT', () async {
      final dex = UserDex(
        id: 'dex-single-query',
        title: 'Single Query Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(dex);

      final trackingDb = _QueryCountingDatabase(db);
      final countingDao = UserDexDao(() async => trackingDb);

      trackingDb.queryCount = 0;
      trackingDb.rawInsertCount = 0;
      await countingDao.savePokemonStatus('dex-single-query', '6', isCaught: true);
      expect(trackingDb.queryCount, equals(0));
      expect(trackingDb.rawInsertCount, equals(1));

      // All-null optional params edge case inserts default row cleanly
      await countingDao.savePokemonStatus('dex-single-query', '999');
      final rows = await db.query(
        'user_pokemon',
        where: 'dex_id = ? AND unique_id = ?',
        whereArgs: ['dex-single-query', '999'],
      );
      expect(rows, hasLength(1));
      expect(rows.first['is_caught'], equals(0));
      expect(rows.first['is_shiny'], equals(0));
      expect(rows.first['caught_ribbons'], equals(''));
    });
  });
}

class _QueryCountingDatabase implements Database {
  final Database _inner;
  int queryCount = 0;
  int rawInsertCount = 0;

  _QueryCountingDatabase(this._inner);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    queryCount++;
    return _inner.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) {
    rawInsertCount++;
    return _inner.rawInsert(sql, arguments);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
