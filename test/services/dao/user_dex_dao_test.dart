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

    test('deleteFolder(recursive: false) handles tombstone collision when child was previously in root', () async {
      await userDexDao.saveUserDex(UserDex(
        id: 'dex-1',
        title: 'Dex 1',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await userDexDao.saveFolder(DexFolder(id: 'folder-1', title: 'Folder 1'));

      // Initial placement in root
      await userDexDao.saveStructure({
        'root': ['dex-1', 'folder-1'],
      });
      // Move dex-1 into folder-1 (leaves tombstone ('root', 'dex-1', deleted_at > 0))
      await userDexDao.saveStructure({
        'root': ['folder-1'],
        'folder-1': ['dex-1'],
      });

      await userDexDao.deleteFolder('folder-1', recursive: false);

      expect(await userDexDao.getAllFolders(), isEmpty);
      final structAfter = await userDexDao.getStructure();
      expect(structAfter['root'], equals(['dex-1']));

      final rootRow = await db.query(
        'folder_structure',
        where: 'parent_id = ? AND child_id = ?',
        whereArgs: ['root', 'dex-1'],
      );
      expect(rootRow, hasLength(1));
      expect(rootRow.first['deleted_at'], equals(0));

      final oldFolderRow = await db.query(
        'folder_structure',
        where: 'parent_id = ? AND child_id = ?',
        whereArgs: ['folder-1', 'dex-1'],
      );
      expect(oldFolderRow, hasLength(1));
      expect((oldFolderRow.first['deleted_at'] as num).toInt(), greaterThan(0));
    });

    test('deleteFolder(recursive: false) promotes children one level up to direct parent and appends at end (with tombstone)', () async {
      for (final id in ['folder_a', 'folder_b', 'folder_c']) {
        await userDexDao.saveFolder(DexFolder(id: id, title: id));
      }
      for (final id in ['dex_x', 'dex_y', 'dex_d', 'dex_deep']) {
        await userDexDao.saveUserDex(UserDex(
          id: id,
          title: id,
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ));
      }

      // First place folder_c and dex_d directly under folder_a to create future tombstones
      await userDexDao.saveStructure({
        'root': ['folder_a'],
        'folder_a': ['dex_x', 'folder_b', 'dex_y', 'folder_c', 'dex_d'],
        'folder_c': ['dex_deep'],
      });
      // Move folder_c and dex_d inside folder_b
      await userDexDao.saveStructure({
        'root': ['folder_a'],
        'folder_a': ['dex_x', 'folder_b', 'dex_y'],
        'folder_b': ['folder_c', 'dex_d'],
        'folder_c': ['dex_deep'],
      });

      await userDexDao.deleteFolder('folder_b', recursive: false);

      final folderIds = (await userDexDao.getAllFolders()).map((f) => f.id).toSet();
      expect(folderIds, equals({'folder_a', 'folder_c'}));

      final structAfter = await userDexDao.getStructure();
      expect(structAfter['root'], equals(['folder_a']));
      expect(structAfter['folder_a'], equals(['dex_x', 'dex_y', 'folder_c', 'dex_d']));
      expect(structAfter['folder_c'], equals(['dex_deep']));
      expect(structAfter.containsKey('folder_b'), isFalse);
    });

    test('deleteFolder(recursive: true) soft-deletes nested folders, dexes, structure edges, and event_instances', () async {
      for (final id in ['folder_a', 'folder_b', 'folder_c']) {
        await userDexDao.saveFolder(DexFolder(id: id, title: id));
      }
      for (final id in ['dex_1', 'dex_2']) {
        await userDexDao.saveUserDex(UserDex(
          id: id,
          title: id,
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ));
      }

      await db.insert('event_instances', {
        'id': 'ev-inst-1',
        'dex_id': 'dex_2',
        'event_id': 'event-1',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });

      await userDexDao.saveStructure({
        'root': ['folder_a'],
        'folder_a': ['folder_b'],
        'folder_b': ['dex_1', 'folder_c'],
        'folder_c': ['dex_2'],
      });

      await userDexDao.deleteFolder('folder_a', recursive: true);

      // Verify reload state is completely empty
      expect(await userDexDao.getAllFolders(), isEmpty);
      expect(await userDexDao.getAllUserDexes(), isEmpty);
      expect(await userDexDao.getStructure(), equals({'root': []}));

      final activeEvents = await db.query(
        'event_instances',
        where: 'dex_id = ? AND deleted_at = 0',
        whereArgs: ['dex_2'],
      );
      expect(activeEvents, isEmpty);
    });

    test('deleteFolder(recursive: true) handles cycle in folder_structure without hanging', () async {
      await userDexDao.saveFolder(DexFolder(id: 'folder_cycle_1', title: 'Cycle 1'));
      await userDexDao.saveFolder(DexFolder(id: 'folder_cycle_2', title: 'Cycle 2'));
      await db.insert('folder_structure', {
        'parent_id': 'root',
        'child_id': 'folder_cycle_1',
        'order_index': 0,
        'updated_at': 100,
        'deleted_at': 0,
      });
      await db.insert('folder_structure', {
        'parent_id': 'folder_cycle_1',
        'child_id': 'folder_cycle_2',
        'order_index': 0,
        'updated_at': 100,
        'deleted_at': 0,
      });
      await db.insert('folder_structure', {
        'parent_id': 'folder_cycle_2',
        'child_id': 'folder_cycle_1',
        'order_index': 0,
        'updated_at': 100,
        'deleted_at': 0,
      });

      await userDexDao.deleteFolder('folder_cycle_1', recursive: true);

      expect(await userDexDao.getAllFolders(), isEmpty);
      expect(await userDexDao.getStructure(), equals({'root': []}));
    });

    test('deleteFolder(recursive: true) recognizes subfolder IDs without folder_ prefix', () async {
      await userDexDao.saveFolder(DexFolder(id: 'parent-no-prefix', title: 'Parent'));
      await userDexDao.saveFolder(DexFolder(id: 'child-no-prefix', title: 'Child'));
      await userDexDao.saveUserDex(UserDex(
        id: 'nested-dex',
        title: 'Nested Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await userDexDao.saveStructure({
        'root': ['parent-no-prefix'],
        'parent-no-prefix': ['child-no-prefix'],
        'child-no-prefix': ['nested-dex'],
      });

      await userDexDao.deleteFolder('parent-no-prefix', recursive: true);

      expect(await userDexDao.getAllFolders(), isEmpty);
      expect(await userDexDao.getAllUserDexes(), isEmpty);
      expect(await userDexDao.getStructure(), equals({'root': []}));
    });

    test('clearUserData deletes scanner_templates as well', () async {
      await userDexDao.saveUserDex(UserDex(
        id: 'd-tpl',
        title: 'Tpl Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await db.insert('scanner_templates', {
        'id': 'tpl-1',
        'name': 'Test Template',
        'kind': 'ocr',
        'payload_json': '{}',
        'created_at': 1000,
        'updated_at': 1000,
        'deleted_at': 0,
      });

      await userDexDao.clearUserData();

      final templates = await db.query('scanner_templates');
      expect(templates, isEmpty);
    });

    test('deleteUserDex clears shiny_hunts.target_dex_id and bumps updated_at', () async {
      await userDexDao.saveUserDex(UserDex(
        id: 'dex-target',
        title: 'Target Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await userDexDao.saveUserDex(UserDex(
        id: 'dex-other',
        title: 'Other Dex',
        region: 'johto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));

      await db.insert('shiny_hunts', {
        'id': 'hunt-target',
        'title': 'Target Hunt',
        'pokemon_id': 25,
        'target_dex_id': 'dex-target',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });
      await db.insert('shiny_hunts', {
        'id': 'hunt-other',
        'title': 'Other Hunt',
        'pokemon_id': 152,
        'target_dex_id': 'dex-other',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });

      await userDexDao.deleteUserDex('dex-target');

      final targetRow = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt-target'])).first;
      expect(targetRow['target_dex_id'], isNull);
      expect((targetRow['updated_at'] as num).toInt(), greaterThan(100));

      final otherRow = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt-other'])).first;
      expect(otherRow['target_dex_id'], equals('dex-other'));
      expect((otherRow['updated_at'] as num).toInt(), equals(100));
    });

    test('deleteFolder recursive clears shiny_hunts.target_dex_id and bumps updated_at', () async {
      await userDexDao.saveFolder(DexFolder(id: 'folder_rec', title: 'Rec Folder'));
      await userDexDao.saveUserDex(UserDex(
        id: 'dex-in-folder',
        title: 'Dex In Folder',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await userDexDao.saveStructure({
        'root': ['folder_rec'],
        'folder_rec': ['dex-in-folder'],
      });
      await db.insert('shiny_hunts', {
        'id': 'hunt-in-folder',
        'title': 'Folder Hunt',
        'pokemon_id': 4,
        'target_dex_id': 'dex-in-folder',
        'created_at': 200,
        'updated_at': 200,
        'deleted_at': 0,
      });

      await userDexDao.deleteFolder('folder_rec', recursive: true);

      final row = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt-in-folder'])).first;
      expect(row['target_dex_id'], isNull);
      expect((row['updated_at'] as num).toInt(), greaterThan(200));
    });

    test('cleanOrphanedUserDataBeforeFk clears target_dex_id referencing soft-deleted dexes', () async {
      await userDexDao.saveUserDex(UserDex(
        id: 'dex-active',
        title: 'Active',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ));
      await db.insert('user_dexes', {
        'id': 'dex-soft-deleted',
        'title': 'Soft Deleted',
        'region': 'johto',
        'deleted_at': 99999,
        'updated_at': 99999,
      });
      await db.insert('shiny_hunts', {
        'id': 'hunt-soft',
        'title': 'Soft Hunt',
        'pokemon_id': 7,
        'target_dex_id': 'dex-soft-deleted',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });
      await db.insert('shiny_hunts', {
        'id': 'hunt-active',
        'title': 'Active Hunt',
        'pokemon_id': 1,
        'target_dex_id': 'dex-active',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });

      await DatabaseMigrator.cleanOrphanedUserDataBeforeFk(db);

      final softRow = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt-soft'])).first;
      expect(softRow['target_dex_id'], isNull);

      final activeRow = (await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt-active'])).first;
      expect(activeRow['target_dex_id'], equals('dex-active'));
    });

    test('getAllUserDexes avoids N+1 queries and groups rows across active, empty, deleted and orphaned dexes', () async {
      for (int i = 0; i < 25; i++) {
        final dex = UserDex(
          id: 'dex-$i',
          title: 'Dex $i',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        );
        await userDexDao.saveUserDex(dex);
        if (i.isEven) {
          await userDexDao.savePokemonStatus(
            'dex-$i',
            '${i + 1}',
            isCaught: true,
            isShiny: i % 4 == 0,
            isAlpha: i % 6 == 0,
            ribbons: ['rib_$i'],
            teraTypes: ['fire'],
            languages: ['de', 'en'],
          );
        }
      }

      // Soft-deleted dex + orphaned user_pokemon row must be ignored
      final deletedDex = UserDex(
        id: 'dex-soft-deleted',
        title: 'Deleted',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(deletedDex);
      await userDexDao.savePokemonStatus('dex-soft-deleted', '150', isCaught: true);
      await userDexDao.deleteUserDex('dex-soft-deleted');

      final countingDb = _QueryCountingDatabase(db);
      final countingDao = UserDexDao(() async => countingDb);

      final loaded = await countingDao.getAllUserDexes();
      expect(loaded.length, equals(25));
      expect(countingDb.queryCount, lessThanOrEqualTo(2));

      final dex0 = loaded.firstWhere((d) => d.id == 'dex-0');
      expect(dex0.caughtIds, contains('1'));
      expect(dex0.shinyIds, contains('1'));
      expect(dex0.alphaIds, contains('1'));
      expect(dex0.caughtRibbons['1'], equals(['rib_0']));
      expect(dex0.caughtTeraTypes['1'], equals(['fire']));
      expect(dex0.caughtLanguages['1'], equals(['de', 'en']));

      final dex1 = loaded.firstWhere((d) => d.id == 'dex-1');
      expect(dex1.caughtIds, isEmpty);
      expect(loaded.any((d) => d.id == 'dex-soft-deleted'), isFalse);
    });

    test('getAllUserDexes returns empty list in 1 query when no active dexes exist', () async {
      final countingDb = _QueryCountingDatabase(db);
      final countingDao = UserDexDao(() async => countingDb);

      final loaded = await countingDao.getAllUserDexes();
      expect(loaded, isEmpty);
      expect(countingDb.queryCount, equals(1));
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
