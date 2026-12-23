import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<Database> openInMemoryV13() async {
    return databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 13,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS user_dexes (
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
              is_shiny_dex INTEGER,
              is_alpha INTEGER DEFAULT 0,
              mega_sort TEXT DEFAULT 'origin',
              gmax_sort TEXT DEFAULT 'origin',
              regional_sort TEXT DEFAULT 'mechanic',
              view_mode TEXT DEFAULT 'list',
              custom_boxes TEXT DEFAULT '[]',
              sort_mode TEXT DEFAULT 'dex',
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS folders (
              id TEXT PRIMARY KEY,
              title TEXT,
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS folder_structure (
              parent_id TEXT,
              child_id TEXT,
              order_index INTEGER,
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0,
              PRIMARY KEY (parent_id, child_id)
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS user_pokemon (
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
            CREATE TABLE IF NOT EXISTS shiny_hunts (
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
              created_at INTEGER,
              updated_at INTEGER,
              completed_at INTEGER,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
        },
      ),
    );
  }

  Future<Database> openFreshV14() async {
    return databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 14,
        onCreate: DatabaseMigrator.createUserDataTables,
        onUpgrade: DatabaseMigrator.upgradeUserDataTables,
        onDowngrade: DatabaseMigrator.downgradeUserDataTables,
        onOpen: (db) async {
          await DatabaseMigrator.ensureUserDataIndexes(db);
        },
      ),
    );
  }

  group('DatabaseMigrator V14 (scanner_templates)', () {
    test('fresh V14 database creates scanner_templates table and index', () async {
      final db = await openFreshV14();
      addTearDown(db.close);

      final cols = await db.rawQuery("PRAGMA table_info('scanner_templates')");
      final colNames = cols.map((r) => r['name'].toString()).toSet();
      expect(colNames, containsAll({
        'id',
        'name',
        'kind',
        'payload_json',
        'created_at',
        'updated_at',
        'deleted_at',
      }));

      final idxs = await db.rawQuery("PRAGMA index_list('scanner_templates')");
      final idxNames = idxs.map((r) => r['name'].toString()).toSet();
      expect(idxNames, contains('idx_scanner_templates_kind_deleted'));
    });

    test('upgrades V13 -> V14 idempotently preserving existing data and survives V14 -> V13 -> V14', () async {
      final db = await openInMemoryV13();
      addTearDown(db.close);

      await db.insert('user_dexes', {
        'id': 'dex_1',
        'title': 'Sinnoh',
        'region': 'sinnoh',
        'updated_at': 100,
        'deleted_at': 0,
      });

      await DatabaseMigrator.upgradeUserDataTables(db, 13, 14);
      await DatabaseMigrator.ensureUserDataIndexes(db);
      // Re-run idempotently
      await DatabaseMigrator.upgradeUserDataTables(db, 13, 14);

      final dexRows = await db.query('user_dexes');
      expect(dexRows.length, 1);
      expect(dexRows.first['title'], 'Sinnoh');

      await db.insert('scanner_templates', {
        'id': 'tpl_1',
        'name': 'MelonDS',
        'kind': 'desktop',
        'payload_json': '{"version":1}',
        'created_at': 1000,
        'updated_at': 1000,
        'deleted_at': 0,
      });

      // Downgrade non-destructively then re-upgrade
      await DatabaseMigrator.downgradeUserDataTables(db, 14, 13);
      await DatabaseMigrator.upgradeUserDataTables(db, 13, 14);

      final tplRows = await db.query('scanner_templates');
      expect(tplRows.length, 1);
      expect(tplRows.first['name'], 'MelonDS');
    });
  });

  group('ScannerTemplateDao CRUD & Merge', () {
    late Database db;
    late ScannerTemplateDao dao;

    setUp(() async {
      db = await openFreshV14();
      dao = ScannerTemplateDao(() async => db);
    });

    tearDown(() async {
      await db.close();
    });

    test('upserts, filters by kind, updates non-destructively, and soft-deletes', () async {
      await dao.upsertTemplate({
        'id': 'tpl_d1',
        'name': 'Desktop 1',
        'kind': 'desktop',
        'payload_json': '{"a":1}',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });
      await dao.upsertTemplate({
        'id': 'tpl_c1',
        'name': 'Camera 1',
        'kind': 'camera',
        'payload_json': '{"b":2}',
        'created_at': 200,
        'updated_at': 200,
        'deleted_at': 0,
      });

      expect((await dao.getTemplates()).length, 2);
      final desktops = await dao.getTemplates(kind: 'desktop');
      expect(desktops.length, 1);
      expect(desktops.first['id'], 'tpl_d1');

      // Update name & payload without clearing created_at
      await dao.upsertTemplate({
        'id': 'tpl_d1',
        'name': 'Desktop 1 Updated',
        'kind': 'desktop',
        'payload_json': '{"a":99}',
        'updated_at': 300,
        'deleted_at': 0,
      });

      final updated = await dao.getTemplateById('tpl_d1');
      expect(updated, isNotNull);
      expect(updated!['name'], 'Desktop 1 Updated');
      expect(updated['created_at'], 100);
      expect(updated['updated_at'], 300);

      // Soft delete hides from default query, keeps tombstone when requested
      await dao.softDeleteTemplate('tpl_d1', timestampMs: 400);
      expect(await dao.getTemplates(kind: 'desktop'), isEmpty);
      final withDeleted = await dao.getTemplates(kind: 'desktop', includeDeleted: true);
      expect(withDeleted.length, 1);
      expect(withDeleted.first['deleted_at'], 400);
      expect(withDeleted.first['updated_at'], 400);
    });

    test('mergeImportedTemplates respects LWW updated_at and revives soft-deleted when explicitly imported', () async {
      await dao.upsertTemplate({
        'id': 'tpl_1',
        'name': 'Deleted Local',
        'kind': 'desktop',
        'payload_json': '{"v":1}',
        'created_at': 100,
        'updated_at': 500,
        'deleted_at': 500,
      });
      await dao.upsertTemplate({
        'id': 'tpl_2',
        'name': 'Newer Local',
        'kind': 'desktop',
        'payload_json': '{"v":2}',
        'created_at': 100,
        'updated_at': 900,
        'deleted_at': 0,
      });

      final mergedCount = await dao.mergeImportedTemplates([
        {
          'id': 'tpl_1',
          'name': 'Revived Import',
          'kind': 'desktop',
          'payload_json': '{"v":3}',
          'created_at': 100,
          'updated_at': 200,
          'deleted_at': 0,
        },
        {
          'id': 'tpl_2',
          'name': 'Stale Import',
          'kind': 'desktop',
          'payload_json': '{"v":0}',
          'created_at': 100,
          'updated_at': 300,
          'deleted_at': 0,
        },
        {
          'id': 'tpl_3',
          'name': 'Brand New',
          'kind': 'camera',
          'payload_json': '{"v":4}',
          'created_at': 600,
          'updated_at': 600,
          'deleted_at': 0,
        },
        // Invalid entry missing id should be skipped safely
        {
          'name': 'Missing Id',
          'kind': 'desktop',
          'payload_json': '{}',
        },
      ]);

      expect(mergedCount, 2); // tpl_1 revived + tpl_3 inserted
      final t1 = await dao.getTemplateById('tpl_1');
      expect(t1!['name'], 'Revived Import');
      expect(t1['deleted_at'], 0);
      final t2 = await dao.getTemplateById('tpl_2');
      expect(t2!['name'], 'Newer Local');
      final t3 = await dao.getTemplateById('tpl_3');
      expect(t3!['name'], 'Brand New');
    });
  });

  group('CloudSyncDao scanner_templates integration', () {
    test('exports and merges scanner_templates with LWW, tombstones, and unknown columns', () async {
      final db = await openFreshV14();
      addTearDown(db.close);
      final cloudDao = CloudSyncDao(() async => db);
      final tplDao = ScannerTemplateDao(() async => db);

      await tplDao.upsertTemplate({
        'id': 'tpl_sync_1',
        'name': 'Local v1',
        'kind': 'desktop',
        'payload_json': '{"x":1}',
        'created_at': 100,
        'updated_at': 100,
        'deleted_at': 0,
      });

      final exported = await cloudDao.exportCloudSyncData();
      expect(exported['scanner_templates'], isA<List>());
      expect((exported['scanner_templates'] as List).length, 1);

      await cloudDao.mergeCloudSyncData({
        'scanner_templates': [
          {
            'id': 'tpl_sync_1',
            'name': 'Remote v2',
            'kind': 'desktop',
            'payload_json': '{"x":2}',
            'created_at': 100,
            'updated_at': 500,
            'deleted_at': 0,
            'future_unknown_col': 'ignored_safely',
          },
          {
            'id': 'tpl_sync_2',
            'name': 'Remote Deleted',
            'kind': 'camera',
            'payload_json': '{"y":1}',
            'created_at': 200,
            'updated_at': 300,
            'deleted_at': 300,
          },
        ],
      });

      final t1 = await tplDao.getTemplateById('tpl_sync_1');
      expect(t1!['name'], 'Remote v2');
      expect(t1['updated_at'], 500);
      expect(await tplDao.getTemplates(kind: 'camera'), isEmpty);
      final allWithDeleted = await tplDao.getTemplates(includeDeleted: true);
      expect(allWithDeleted.length, 2);
    });

    test('exportCloudSyncData tolerates pre-V14 database without scanner_templates table', () async {
      final db = await openInMemoryV13();
      addTearDown(db.close);
      final cloudDao = CloudSyncDao(() async => db);

      final exported = await cloudDao.exportCloudSyncData();
      expect(exported.containsKey('scanner_templates'), isFalse);
    });
  });
}
