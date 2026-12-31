import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';

class _RecordingSyncCoordinator extends GoogleDriveSyncCoordinator {
  final List<Duration?> recordedDelays = [];

  _RecordingSyncCoordinator({
    required super.db,
    required super.onReloadRequired,
  }) : super(startDownloadTimer: false);

  @override
  void triggerAutoUpload({Duration? delay}) {
    recordedDelays.add(delay);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String dbPath;
  Database? db;
  Database? appDb;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('shiny_hunt_sync_test_');
    dbPath = p.join(tempDir.path, 'user_data.sqlite');
    DatabasePathHelper.overrideCurrentDirectory = tempDir;
    DatabasePathHelper.overrideIsDesktop = true;

    db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 10,
        onCreate: DatabaseService.createUserDataTables,
      ),
    );
    DatabaseService.setUserDatabaseForTesting(db);

    final dbDir = Directory(p.join(tempDir.path, 'database'));
    if (!dbDir.existsSync()) dbDir.createSync(recursive: true);
    appDb = await databaseFactory.openDatabase(
      p.join(dbDir.path, 'pokedex.sqlite'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (d, v) async {
          await d.execute('CREATE TABLE IF NOT EXISTS pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT)');
          await d.execute('CREATE TABLE IF NOT EXISTS forms (id INTEGER PRIMARY KEY, pokemon_id INTEGER, name TEXT, form_type TEXT)');
          await d.execute('CREATE TABLE IF NOT EXISTS dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER)');
          await d.execute('CREATE TABLE IF NOT EXISTS special_dexes (dex_name TEXT, pokemon_id INTEGER)');
          await d.execute('CREATE TABLE IF NOT EXISTS gen1_base_stats (id INTEGER PRIMARY KEY)');
          await d.execute('CREATE TABLE IF NOT EXISTS ball_urls (name TEXT PRIMARY KEY, url TEXT)');
          await d.execute('CREATE TABLE IF NOT EXISTS ribbons (id TEXT PRIMARY KEY, name TEXT, icon_url TEXT)');
        },
      ),
    );
    DatabaseService.setAppDatabaseForTesting(appDb);
  });

  tearDown(() async {
    if (db != null && db!.isOpen) {
      await db!.close();
    }
    if (appDb != null && appDb!.isOpen) {
      await appDb!.close();
    }
    db = null;
    appDb = null;
    DatabaseService.setUserDatabaseForTesting(null);
    DatabaseService.setAppDatabaseForTesting(null);
    DatabasePathHelper.resetOverrides();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('ShinyHuntProvider & DexProvider Sync Coordination Tests', () {
    test('ShinyHuntProvider flushes pending writes to SQLite before DexProvider cloud upload', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final now = DateTime.now();
      final testHunt = ShinyHunt(
        id: 'hunt_coord_1',
        title: 'Glumanda Hunt',
        pokemonId: 4,
        pokemonName: 'Glumanda',
        game: 'FireRed',
        generation: 3,
        method: 'soft_reset',
        baseOdds: 8192,
        createdAt: now,
        updatedAt: now,
      );
      await huntProvider.createHunt(testHunt);

      // Tap to increment encounters
      huntProvider.increment('hunt_coord_1');
      huntProvider.increment('hunt_coord_1');
      expect(huntProvider.getHuntById('hunt_coord_1')?.currentEncounters, equals(2));

      // Execute registered beforeUploadHooks (verifying hook actually flushes writes)
      await dexProvider.runBeforeUploadHooksForTesting();

      // Check SQLite directly
      final rows = await db!.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_coord_1']);
      expect(rows, isNotEmpty);
      expect(rows.first['current_encounters'], equals(2));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('DexProvider.mergeCloudData triggers ShinyHuntProvider.loadHunts automatically', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;
      expect(huntProvider.hunts, isEmpty);

      // Simulate incoming cloud sync data with a shiny hunt from another device
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      final remoteCloudData = <String, dynamic>{
        'format_version': 2,
        'user_dexes': [],
        'folders': [],
        'folder_structure': [],
        'user_pokemon': [],
        'shiny_hunts': [
          {
            'id': 'remote_hunt_99',
            'title': 'Rayquaza Hunt',
            'pokemon_id': 384,
            'pokemon_name': 'Rayquaza',
            'game': 'Emerald',
            'generation': 3.0,
            'method': 'soft_reset',
            'base_odds': 8192.0,
            'current_encounters': 500,
            'status': 'active',
            'phase': 1,
            'created_at': nowMs,
            'updated_at': nowMs,
            'deleted_at': 0,
          }
        ],
      };

      // When DexProvider merges cloud data, it must invoke registered cloudDataMergedHooks
      await dexProvider.mergeCloudData(remoteCloudData);

      // ShinyHuntProvider should have reloaded its hunts automatically
      expect(huntProvider.hunts.any((h) => h.id == 'remote_hunt_99'), isTrue);
      final hunt = huntProvider.getHuntById('remote_hunt_99');
      expect(hunt?.pokemonName, equals('Rayquaza'));
      expect(hunt?.currentEncounters, equals(500));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('ShinyHuntProvider.loadHunts automatically flushes pending dirty writes to prevent counter rollback', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final now = DateTime.now();
      final testHunt = ShinyHunt(
        id: 'hunt_rollback_test',
        title: 'Mewtu Hunt',
        pokemonId: 150,
        pokemonName: 'Mewtu',
        game: 'FireRed',
        generation: 3,
        method: 'soft_reset',
        baseOdds: 8192,
        currentEncounters: 10,
        createdAt: now,
        updatedAt: now,
      );
      await huntProvider.createHunt(testHunt);

      // Increment counters in memory (dirty, unwritten to SQLite yet)
      huntProvider.increment('hunt_rollback_test');
      huntProvider.increment('hunt_rollback_test');
      huntProvider.increment('hunt_rollback_test');
      expect(huntProvider.getHuntById('hunt_rollback_test')?.currentEncounters, equals(13));

      // Trigger loadHunts directly (e.g. cloud refresh or lifecycle event)
      await huntProvider.loadHunts();

      // Verified: encounters MUST NOT be reset to 10
      expect(huntProvider.getHuntById('hunt_rollback_test')?.currentEncounters, equals(13));

      // Check SQLite has persisted the 13 encounters
      final rows = await db!.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_rollback_test']);
      expect(rows.first['current_encounters'], equals(13));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('DexProvider.mergeCloudData triggers beforeMergeHooks and flushes dirty shiny hunt state before merging', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final baseTime = DateTime.now().subtract(const Duration(minutes: 5));
      final testHunt = ShinyHunt(
        id: 'hunt_merge_dirty_test',
        title: 'Groudon Hunt',
        pokemonId: 383,
        pokemonName: 'Groudon',
        game: 'Ruby',
        generation: 3,
        method: 'soft_reset',
        baseOdds: 8192,
        currentEncounters: 100,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      await huntProvider.createHunt(testHunt);

      // User increments locally just before merge (in memory dirty state)
      huntProvider.increment('hunt_merge_dirty_test');
      expect(huntProvider.getHuntById('hunt_merge_dirty_test')?.currentEncounters, equals(101));

      // Cloud data comes in with a new hunt
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      final remoteCloudData = <String, dynamic>{
        'format_version': 2,
        'user_dexes': [],
        'folders': [],
        'folder_structure': [],
        'user_pokemon': [],
        'shiny_hunts': [
          {
            'id': 'remote_hunt_kyogre',
            'title': 'Kyogre Hunt',
            'pokemon_id': 382,
            'pokemon_name': 'Kyogre',
            'game': 'Sapphire',
            'generation': 3.0,
            'method': 'soft_reset',
            'base_odds': 8192.0,
            'current_encounters': 250,
            'status': 'active',
            'phase': 1,
            'created_at': nowMs,
            'updated_at': nowMs,
            'deleted_at': 0,
          }
        ],
      };

      await dexProvider.mergeCloudData(remoteCloudData);

      // Local dirty hunt is preserved at 101 encounters
      expect(huntProvider.getHuntById('hunt_merge_dirty_test')?.currentEncounters, equals(101));
      // Remote hunt is also merged
      expect(huntProvider.getHuntById('remote_hunt_kyogre')?.currentEncounters, equals(250));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('attachDexProvider and detachDexProvider manage hooks cleanly', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
      );
      await huntProvider.initialized;
      await Future.delayed(const Duration(milliseconds: 50));

      huntProvider.attachDexProvider(dexProvider);
      // Detaching removes hooks without error
      huntProvider.detachDexProvider();
      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('incrementAuto/decrementAuto use autoHuntDebouncerDuration (45s) while manual actions use default (3s)', () async {
      final spyCoordinator = _RecordingSyncCoordinator(
        db: DatabaseService.instance,
        onReloadRequired: () async {},
      );
      final dexProvider = DexProvider(
        databaseService: DatabaseService.instance,
        syncCoordinator: spyCoordinator,
      );
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: true,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'hunt_delay_test',
          title: 'Delay Test',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: 'Black 2',
          generation: 5,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );
      spyCoordinator.recordedDelays.clear();

      huntProvider.incrementAuto('hunt_delay_test');
      expect(
        spyCoordinator.recordedDelays,
        equals([const Duration(seconds: 45)]),
      );

      huntProvider.decrementAuto('hunt_delay_test');
      expect(
        spyCoordinator.recordedDelays,
        equals([
          const Duration(seconds: 45),
          const Duration(seconds: 45),
        ]),
      );

      huntProvider.increment('hunt_delay_test');
      expect(
        spyCoordinator.recordedDelays.last,
        isNull, // uses default 3s debouncerDuration
      );

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('critical hunt transitions flush cloud upload immediately (Duration.zero)', () async {
      final spyCoordinator = _RecordingSyncCoordinator(
        db: DatabaseService.instance,
        onReloadRequired: () async {},
      );
      final dexProvider = DexProvider(
        databaseService: DatabaseService.instance,
        syncCoordinator: spyCoordinator,
      );
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: true,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'hunt_immediate_test',
          title: 'Immediate Test',
          pokemonId: 150,
          pokemonName: 'Mewtu',
          game: 'Black 2',
          generation: 5,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );

      spyCoordinator.recordedDelays.clear();
      await huntProvider.pauseHunt('hunt_immediate_test');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(spyCoordinator.recordedDelays.last, equals(Duration.zero));

      spyCoordinator.recordedDelays.clear();
      await huntProvider.recordPhaseShiny('hunt_immediate_test');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(spyCoordinator.recordedDelays.last, equals(Duration.zero));

      spyCoordinator.recordedDelays.clear();
      await huntProvider.completeHunt('hunt_immediate_test');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(spyCoordinator.recordedDelays.last, equals(Duration.zero));

      spyCoordinator.recordedDelays.clear();
      await huntProvider.reopenHunt('hunt_immediate_test');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(spyCoordinator.recordedDelays.last, equals(Duration.zero));

      spyCoordinator.recordedDelays.clear();
      await huntProvider.deleteHunt('hunt_immediate_test');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(spyCoordinator.recordedDelays.last, equals(Duration.zero));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('discardPendingWrites cancels debounce and prevents dirty hunts from flushing to SQLite', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: true,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'hunt_discard_1',
          title: 'Discard Test',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: 'Yellow',
          generation: 1,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );

      huntProvider.increment('hunt_discard_1');
      huntProvider.increment('hunt_discard_1');
      expect(huntProvider.getHuntById('hunt_discard_1')?.currentEncounters, equals(2));

      await huntProvider.discardPendingWrites();
      await huntProvider.flushPendingWrites();
      await Future.delayed(const Duration(milliseconds: 300));

      final rows = await db!.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_discard_1']);
      expect(rows, isNotEmpty);
      expect(rows.first['current_encounters'], equals(0));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('restoreFromJsonData discards pending shiny writes and reloads ShinyHuntProvider', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: true,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'old_hunt_1',
          title: 'Old Hunt',
          pokemonId: 1,
          pokemonName: 'Bulbasaur',
          game: 'Red',
          generation: 1,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );
      huntProvider.increment('old_hunt_1');
      huntProvider.increment('old_hunt_1');

      final nowMs = now.toUtc().millisecondsSinceEpoch;
      final restorePayload = <String, dynamic>{
        'format_version': 2,
        'user_dexes': [
          {
            'id': 'restored_dex_1',
            'title': 'Restored Kanto',
            'region': 'kanto',
            'include_genders': 0,
            'include_regional': 0,
            'include_mega': 0,
            'include_gmax': 0,
            'include_other': 0,
            'is_shiny_dex': 0,
            'created_at': nowMs,
            'updated_at': nowMs,
            'deleted_at': 0,
          },
        ],
        'folders': [],
        'folder_structure': [
          {'parent_id': 'root', 'child_id': 'restored_dex_1', 'order_index': 0, 'updated_at': nowMs, 'deleted_at': 0},
        ],
        'user_pokemon': [],
        'shiny_hunts': [
          {
            'id': 'restored_hunt_1',
            'title': 'Restored Hunt',
            'pokemon_id': 150,
            'pokemon_name': 'Mewtwo',
            'game': 'FireRed',
            'generation': 3.0,
            'method': 'soft_reset',
            'base_odds': 8192.0,
            'current_encounters': 42,
            'status': 'active',
            'phase': 1,
            'created_at': nowMs,
            'updated_at': nowMs,
            'deleted_at': 0,
          },
        ],
      };

      final restored = await dexProvider.restoreFromJsonData(restorePayload);
      expect(restored, isTrue);

      // Flush must NOT resurrect old_hunt_1
      await huntProvider.flushPendingWrites();

      expect(huntProvider.hunts.map((h) => h.id).toList(), equals(['restored_hunt_1']));
      expect(huntProvider.getHuntById('old_hunt_1'), isNull);

      final activeDbHunts =
          await db!.query('shiny_hunts', where: 'deleted_at = 0');
      expect(
        activeDbHunts.map((r) => r['id']).toList(),
        equals(['restored_hunt_1']),
      );
      final tombstonedDbHunts = await db!.query(
        'shiny_hunts',
        where: 'id = ?',
        whereArgs: ['old_hunt_1'],
      );
      expect(tombstonedDbHunts, hasLength(1));
      expect((tombstonedDbHunts.single['deleted_at'] as num).toInt(), greaterThan(0));

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('await deleteDex writes sequentially and clears targetDexId in SQLite and ShinyHuntProvider', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final dex = dexProvider.createDex(
        'To Delete',
        'kanto',
        false,
        false,
        false,
        false,
        false,
        false,
        'root',
      );
      final dexId = dex.id;
      await Future.delayed(const Duration(milliseconds: 50));

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'hunt_linked_dex',
          title: 'Linked Hunt',
          pokemonId: 4,
          pokemonName: 'Charmander',
          targetDexId: dexId,
          game: 'FireRed',
          generation: 3,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await dexProvider.deleteDex(dexId);

      // Verify SQLite dex soft-deleted, structure updated, and hunt target_dex_id cleared
      final dexRows = await db!.query('user_dexes', where: 'id = ?', whereArgs: [dexId]);
      expect((dexRows.first['deleted_at'] as num).toInt(), greaterThan(0));

      final structRows = await db!.query(
        'folder_structure',
        where: 'child_id = ? AND deleted_at = 0',
        whereArgs: [dexId],
      );
      expect(structRows, isEmpty);

      final huntRows = await db!.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_linked_dex']);
      expect(huntRows.first['target_dex_id'], isNull);

      // Verify in-memory ShinyHuntProvider synchronized
      expect(huntProvider.getHuntById('hunt_linked_dex')?.targetDexId, isNull);

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('await deleteFolder recursive clears targetDexId in ShinyHuntProvider', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      dexProvider.createFolder('Kill Folder', 'root');
      final folderId = dexProvider.folders.first.id;
      final dex = dexProvider.createDex(
        'Nested Dex',
        'kanto',
        false,
        false,
        false,
        false,
        false,
        false,
        folderId,
      );
      final dexId = dex.id;
      await Future.delayed(const Duration(milliseconds: 50));

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'hunt_nested_dex',
          title: 'Nested Hunt',
          pokemonId: 7,
          pokemonName: 'Squirtle',
          targetDexId: dexId,
          game: 'LeafGreen',
          generation: 3,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await dexProvider.deleteFolder(folderId, true);

      final huntRows = await db!.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_nested_dex']);
      expect(huntRows.first['target_dex_id'], isNull);
      expect(huntProvider.getHuntById('hunt_nested_dex')?.targetDexId, isNull);

      huntProvider.dispose();
      dexProvider.dispose();
    });

    test('deleteDex flushes pending shiny hunt counter writes before clearing targetDexId', () async {
      final dexProvider = DexProvider(databaseService: DatabaseService.instance);
      await dexProvider.initialized;
      final huntProvider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: true,
        dexProvider: dexProvider,
      );
      await huntProvider.initialized;

      final dex = dexProvider.createDex(
        'Race Dex',
        'kanto',
        false,
        false,
        false,
        false,
        false,
        false,
        'root',
      );
      final dexId = dex.id;
      await Future.delayed(const Duration(milliseconds: 50));

      final now = DateTime.now();
      await huntProvider.createHunt(
        ShinyHunt(
          id: 'hunt_race_1',
          title: 'Race Hunt',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          targetDexId: dexId,
          game: 'Yellow',
          generation: 1,
          method: 'soft_reset',
          baseOdds: 8192,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Leave counter increment dirty inside the 250ms debounce window
      huntProvider.increment('hunt_race_1');
      expect(huntProvider.getHuntById('hunt_race_1')?.currentEncounters, equals(1));

      await dexProvider.deleteDex(dexId);

      expect(huntProvider.getHuntById('hunt_race_1')?.currentEncounters, equals(1));
      expect(huntProvider.getHuntById('hunt_race_1')?.targetDexId, isNull);

      final huntRows = await db!.query('shiny_hunts', where: 'id = ?', whereArgs: ['hunt_race_1']);
      expect(huntRows.first['current_encounters'], equals(1));
      expect(huntRows.first['target_dex_id'], isNull);

      huntProvider.dispose();
      dexProvider.dispose();
    });
  });
}
