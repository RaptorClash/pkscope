import 'dart:convert';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('UserDex sync_links V19 migration & DAO persistence', () {
    test('upgrades V18 schema to V19 idempotently adding sync_links column', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 18,
        onCreate: DatabaseMigrator.createUserDataTables,
      );
      // Simulate a pre-V19 table without sync_links
      await db.execute('DROP TABLE user_dexes');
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

      await DatabaseMigrator.upgradeUserDataTables(db, 18, 19);
      // Run twice to verify idempotency
      await DatabaseMigrator.upgradeUserDataTables(db, 18, 19);

      final cols = await db.rawQuery("PRAGMA table_info('user_dexes')");
      expect(cols.any((r) => r['name'] == 'sync_links'), isTrue);
      await db.close();
    });

    test('UserDex.toJson/fromJson roundtrips syncLinks cleanly', () {
      const link = DexSyncLink(
        targetDexId: 'nat_dex',
        syncCaught: true,
        syncShiny: true,
        syncAlpha: false,
        syncUnmark: false,
        matchBaseSpeciesForForms: true,
      );
      final dex = UserDex(
        id: 'hoenn_dex',
        title: 'Hoenn',
        region: 'hoenn',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        syncLinks: const [link],
      );

      final jsonStr = jsonEncode(dex.toJson());
      final restored = UserDex.fromJson(jsonDecode(jsonStr) as Map<String, dynamic>);
      expect(restored.syncLinks.length, 1);
      expect(restored.syncLinks.first, link);
    });

    test('UserDexDao persists sync_links, prunes on deleteUserDex, and CloudSyncDao roundtrips', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 19,
        singleInstance: false,
        onCreate: DatabaseMigrator.createUserDataTables,
        onUpgrade: DatabaseMigrator.upgradeUserDataTables,
      );
      final dao = UserDexDao(() async => db);
      final cloudDao = CloudSyncDao(() async => db);

      final hoenn = UserDex(
        id: 'hoenn',
        title: 'Hoenn',
        region: 'hoenn',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        syncLinks: const [DexSyncLink(targetDexId: 'nat')],
      );
      final nat = UserDex(
        id: 'nat',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        syncLinks: const [DexSyncLink(targetDexId: 'hoenn')],
      );

      await dao.saveUserDex(hoenn);
      await dao.saveUserDex(nat);

      final loaded = await dao.getAllUserDexes();
      expect(loaded.firstWhere((d) => d.id == 'hoenn').syncLinks.first.targetDexId, 'nat');
      expect(loaded.firstWhere((d) => d.id == 'nat').syncLinks.first.targetDexId, 'hoenn');

      // Cloud sync export/merge roundtrip into a fresh DB
      final exported = await cloudDao.exportCloudSyncData();
      final db2 = await openDatabase(
        inMemoryDatabasePath,
        version: 19,
        singleInstance: false,
        onCreate: DatabaseMigrator.createUserDataTables,
      );
      final cloudDao2 = CloudSyncDao(() async => db2);
      final dao2 = UserDexDao(() async => db2);
      await cloudDao2.mergeCloudSyncData(exported);
      final merged = await dao2.getAllUserDexes();
      expect(merged.firstWhere((d) => d.id == 'hoenn').syncLinks.first.targetDexId, 'nat');
      await db2.close();

      // Deleting 'nat' prunes dangling link from 'hoenn'
      await dao.deleteUserDex('nat');
      final afterDelete = await dao.getAllUserDexes();
      expect(afterDelete.firstWhere((d) => d.id == 'hoenn').syncLinks, isEmpty);

      await db.close();
    });
  });
}
