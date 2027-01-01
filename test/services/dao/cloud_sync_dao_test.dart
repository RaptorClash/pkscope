import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/services/dao/cloud_sync_dao.dart';
import 'package:pkscope/services/dao/user_dex_dao.dart';
import 'package:pkscope/services/dao/database_migrator.dart';
import 'package:pkscope/models/user_dex.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late CloudSyncDao cloudSyncDao;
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
    cloudSyncDao = CloudSyncDao(() async => db);
    userDexDao = UserDexDao(() async => db);
  });

  tearDown(() async {
    await db.close();
  });

  group('CloudSyncDao Isolated Tests (TDD)', () {
    test('exportCloudSyncData exports all user data tables with format_version 2', () async {
      final dex = UserDex(
        id: 'dex-cloud-1',
        title: 'Cloud Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(dex);

      final exported = await cloudSyncDao.exportCloudSyncData();

      expect(exported['format_version'], equals(2));
      expect(exported['user_dexes'], isA<List>());
      expect((exported['user_dexes'] as List).length, equals(1));
      expect(exported['folders'], isA<List>());
      expect(exported['folder_structure'], isA<List>());
      expect(exported['user_pokemon'], isA<List>());
      expect(exported['shiny_hunts'], isA<List>());
    });

    test('mergeCloudSyncData safely imports remote rows, updates newer records, and ignores unknown columns', () async {
      // 1. Initial local record
      final initialDex = UserDex(
        id: 'dex-cloud-merge',
        title: 'Initial Title',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(initialDex);

      // 2. Prepare incoming cloud payload with unknown column and unknown table
      final remotePayload = <String, dynamic>{
        'format_version': 2,
        'user_dexes': [
          {
            'id': 'dex-cloud-merge',
            'title': 'Updated Remote Title',
            'region': 'kanto',
            'include_genders': 0,
            'include_regional': 0,
            'include_mega': 0,
            'include_gmax': 0,
            'include_other': 0,
            'is_shiny_dex': 0,
            'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch + 10000,
            'deleted_at': 0,
            'future_column_should_be_ignored': 'some_val',
          },
          {
            'id': 'dex-brand-new',
            'title': 'Brand New Dex',
            'region': 'johto',
            'include_genders': 0,
            'include_regional': 0,
            'include_mega': 0,
            'include_gmax': 0,
            'include_other': 0,
            'is_shiny_dex': 0,
            'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
            'deleted_at': 0,
          }
        ],
        'future_table_does_not_exist': [
          {'id': 'foo', 'data': 'bar'}
        ],
      };

      await cloudSyncDao.mergeCloudSyncData(remotePayload);

      final dexes = await userDexDao.getAllUserDexes();
      expect(dexes.length, equals(2));

      final updated = dexes.firstWhere((d) => d.id == 'dex-cloud-merge');
      expect(updated.title, equals('Updated Remote Title'));

      final brandNew = dexes.firstWhere((d) => d.id == 'dex-brand-new');
      expect(brandNew.title, equals('Brand New Dex'));
    });

    test('mergeCloudSyncData batches inserts/updates, handles conflicts, special PKs, duplicates, and large payloads', () async {
      // Seed local dex + existing pokemon row
      final localDex = UserDex(
        id: 'dex__local|1',
        title: 'Local Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await userDexDao.saveUserDex(localDex);
      await db.insert('user_pokemon', {
        'dex_id': 'dex__local|1',
        'unique_id': '25_normal__ts:1',
        'is_caught': 1,
        'is_shiny': 0,
        'updated_at': 1000,
      });
      await db.insert('user_pokemon', {
        'dex_id': 'dex__local|1',
        'unique_id': '1_normal__ts:1',
        'is_caught': 0,
        'is_shiny': 0,
        'updated_at': 500,
      });

      final remotePokemon = <Map<String, dynamic>>[
        // Older than local -> must NOT overwrite
        {
          'dex_id': 'dex__local|1',
          'unique_id': '25_normal__ts:1',
          'is_caught': 0,
          'is_shiny': 1,
          'updated_at': 900,
        },
        // Equal timestamp -> must NOT overwrite
        {
          'dex_id': 'dex__local|1',
          'unique_id': '25_normal__ts:1',
          'is_caught': 0,
          'is_shiny': 1,
          'updated_at': 1000,
        },
        // Newer than local -> must update
        {
          'dex_id': 'dex__local|1',
          'unique_id': '1_normal__ts:1',
          'is_caught': 1,
          'is_shiny': 1,
          'updated_at': 1500,
        },
        // Duplicate PK inside same remote payload (newer wins, no UNIQUE constraint error)
        {
          'dex_id': 'dex__local|1',
          'unique_id': '4_normal__dup|1',
          'is_caught': 0,
          'is_shiny': 0,
          'updated_at': 200,
        },
        {
          'dex_id': 'dex__local|1',
          'unique_id': '4_normal__dup|1',
          'is_caught': 1,
          'is_shiny': 1,
          'updated_at': 800,
        },
        {
          'dex_id': 'dex__local|1',
          'unique_id': '4_normal__dup|1',
          'is_caught': 0,
          'is_shiny': 0,
          'updated_at': 400,
        },
        // Bulk 2,000 new rows
        for (int i = 0; i < 2000; i++)
          {
            'dex_id': 'dex__local|1',
            'unique_id': 'bulk_${i}__a|b:c',
            'is_caught': i.isEven ? 1 : 0,
            'is_shiny': 0,
            'updated_at': 100 + i,
          },
      ];

      await cloudSyncDao.mergeCloudSyncData({
        'format_version': 2,
        'user_pokemon': remotePokemon,
      });

      final allRows = await db.query(
        'user_pokemon',
        where: 'dex_id = ?',
        whereArgs: ['dex__local|1'],
      );
      expect(allRows.length, equals(2003));

      final byId = {for (final r in allRows) r['unique_id'].toString(): r};
      expect(byId['25_normal__ts:1']!['is_caught'], equals(1));
      expect(byId['25_normal__ts:1']!['is_shiny'], equals(0));
      expect(byId['1_normal__ts:1']!['is_caught'], equals(1));
      expect(byId['1_normal__ts:1']!['is_shiny'], equals(1));
      expect(byId['4_normal__dup|1']!['is_caught'], equals(1));
      expect(byId['4_normal__dup|1']!['is_shiny'], equals(1));
      expect(byId['4_normal__dup|1']!['updated_at'], equals(800));
    });

    test('mergeCloudSyncData uses single preload query per table instead of per-row queries', () async {
      await db.insert('user_dexes', {
        'id': 'dex-q',
        'title': 'Q Dex',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
        'updated_at': 1,
        'deleted_at': 0,
      });

      final txnQueryCount = _CountingTransactionDatabase(db);
      final countingDao = CloudSyncDao(() async => txnQueryCount);

      final rows = List.generate(
        50,
        (i) => {
          'dex_id': 'dex-q',
          'unique_id': 'p_$i',
          'is_caught': 1,
          'updated_at': 10,
        },
      );

      await countingDao.mergeCloudSyncData({
        'format_version': 2,
        'user_pokemon': rows,
      });

      // Only 1 preload query on user_pokemon (not 50!)
      expect(txnQueryCount.txnQueryCount, equals(1));
      expect(txnQueryCount.batchCommitCount, equals(1));
    });
  });
}

class _CountingTransaction implements Transaction {
  final Transaction _inner;
  final void Function() _onQuery;
  final void Function() _onBatchCommit;

  _CountingTransaction(this._inner, this._onQuery, this._onBatchCommit);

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
    _onQuery();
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
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) =>
      _inner.rawQuery(sql, arguments);

  @override
  Batch batch() => _CountingBatch(_inner.batch(), _onBatchCommit);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingBatch implements Batch {
  final Batch _inner;
  final void Function() _onCommit;

  _CountingBatch(this._inner, this._onCommit);

  @override
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _inner.insert(
        table,
        values,
        nullColumnHack: nullColumnHack,
        conflictAlgorithm: conflictAlgorithm,
      );

  @override
  void update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _inner.update(
        table,
        values,
        where: where,
        whereArgs: whereArgs,
        conflictAlgorithm: conflictAlgorithm,
      );

  @override
  Future<List<Object?>> commit({bool? exclusive, bool? noResult, bool? continueOnError}) {
    _onCommit();
    return _inner.commit(
      exclusive: exclusive,
      noResult: noResult,
      continueOnError: continueOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingTransactionDatabase implements Database {
  final Database _inner;
  int txnQueryCount = 0;
  int batchCommitCount = 0;

  _CountingTransactionDatabase(this._inner);

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action, {bool? exclusive}) {
    return _inner.transaction(
      (txn) => action(
        _CountingTransaction(
          txn,
          () => txnQueryCount++,
          () => batchCommitCount++,
        ),
      ),
      exclusive: exclusive,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
