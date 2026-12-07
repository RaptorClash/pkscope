import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pokevault/services/database_path_helper.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _createValidPokedexSqlite(String path, String markerName) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT)',
        );
        await db.execute(
          'CREATE TABLE forms (id INTEGER PRIMARY KEY, pokemon_id INTEGER, name TEXT)',
        );
        await db.execute(
          'CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER)',
        );
        await db.execute(
          'CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER)',
        );
        await db.execute(
          'CREATE TABLE pokemon_moves (pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT)',
        );
        await db.execute(
          'CREATE TABLE pokemon_abilities (pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER)',
        );
        await db.execute(
          'CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT)',
        );
        await db.execute(
          'CREATE TABLE shiny_locks (id INTEGER PRIMARY KEY, pokemon_id INTEGER, form_name TEXT, game_version TEXT, lock_type TEXT)',
        );
        await db.insert('pokemon', {
          'id': 1,
          'name_de': markerName,
          'name_en': markerName,
        });
      },
    ),
  );
  await db.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pv_app_ota_test_');
    SharedPreferences.setMockInitialValues({'app_db_version': 999});
    DatabasePathHelper.resetOverrides();
    DatabasePathHelper.overrideIsDesktop = true;
    DatabasePathHelper.overrideCurrentDirectory = tempDir;
    // Create pubspec.yaml so DatabasePathHelper uses <tempDir>/database
    await File(p.join(tempDir.path, 'pubspec.yaml')).writeAsString('name: test\n');
    await Directory(p.join(tempDir.path, 'database')).create(recursive: true);
    DatabaseService.setAppDatabaseForTesting(null);
    DatabaseService.resetMigrationForTesting();
  });

  tearDown(() async {
    DatabaseService.bundledPokedexBytesLoaderOverride = null;
    DatabaseService.minSupportedSchemaVersionOverride = null;
    DatabaseService.applyPendingOverride = null;
    await DatabaseService.instance.closeAppDatabaseForTesting();
    DatabasePathHelper.resetOverrides();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('DatabaseService applies pending OTA update atomically on init & reloadAppDatabase', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final pendingPath = p.join(dbDir, 'pokedex.sqlite.pending');

    await _createValidPokedexSqlite(activePath, 'OldAppPokemon');
    await _createValidPokedexSqlite(pendingPath, 'NewOtaPokemon');

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: 'bundled',
        pendingVersion: '2026.12.05',
        pendingSha256: 'abc123',
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'NewOtaPokemon');

    final stateAfter = await updateService.loadLocalState();
    expect(stateAfter.activeVersion, '2026.12.05');
    expect(stateAfter.pendingVersion, isNull);

    // Stage another pending update and reload live
    await _createValidPokedexSqlite(pendingPath, 'HotSwappedPokemon');
    await updateService.saveLocalState(
      stateAfter.copyWith(
        pendingVersion: '2026.12.12',
        pendingSha256: 'def456',
      ),
    );

    await DatabaseService.instance.reloadAppDatabase();
    final reloadedDb = await DatabaseService.instance.appDatabase;
    final reloadedRows = await reloadedDb.query('pokemon');
    expect(reloadedRows.first['name_de'], 'HotSwappedPokemon');
  });

  test('DatabaseService rolls back to .bak if active OTA database is corrupted', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bakPath = p.join(dbDir, 'pokedex.sqlite.bak');

    await _createValidPokedexSqlite(bakPath, 'BackupPokemon');
    await File(activePath).writeAsBytes(utf8.encode('CORRUPT BYTES'));

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'BackupPokemon');
  });

  test('resetAppDatabaseToBundled clears OTA state and pins bundled', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    await _createValidPokedexSqlite(activePath, 'OtaPokemon');

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(activeVersion: '2026.12.05'),
    );

    await DatabaseService.instance.resetAppDatabaseToBundled(
      loadAssetBytesOverride: () async => File(activePath).readAsBytes(),
    );

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, DbUpdateLocalState.bundledVersionId);
    expect(state.pinnedVersion, DbUpdateLocalState.bundledVersionId);
    expect(state.pendingResetToBundled, isFalse);
  });

  test('app update (storedDbVersion < currentAppDbVersion) extracts bundled DB when autoUpdateEnabled and unpinned', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_src.sqlite');

    await _createValidPokedexSqlite(activePath, 'OldOtaPokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'NewBundledPokemon');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    SharedPreferences.setMockInitialValues({'app_db_version': 31});

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.11.28',
        autoUpdateEnabled: true,
        pinnedVersion: null,
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'NewBundledPokemon');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, DbUpdateLocalState.bundledVersionId);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_db_version'), DatabaseService.currentAppDbVersion);
  });

  test('app update preserves active OTA DB when autoUpdateEnabled is false', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_src.sqlite');

    await _createValidPokedexSqlite(activePath, 'ExistingOtaPokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'NewBundledPokemon');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    SharedPreferences.setMockInitialValues({'app_db_version': 31});

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.11.28',
        autoUpdateEnabled: false,
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'ExistingOtaPokemon');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, '2026.11.28');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_db_version'), DatabaseService.currentAppDbVersion);
  });

  test('app update preserves pinned OTA DB even when autoUpdateEnabled is true', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_src.sqlite');

    await _createValidPokedexSqlite(activePath, 'PinnedOtaPokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'NewBundledPokemon');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    SharedPreferences.setMockInitialValues({'app_db_version': 31});

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.11.28',
        autoUpdateEnabled: true,
        pinnedVersion: '2026.11.28',
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'PinnedOtaPokemon');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, '2026.11.28');
    expect(state.pinnedVersion, '2026.11.28');
  });

  test('preserves CLI/TUI pre-installed OTA DB on first Flutter launch (storedDbVersion == 0)', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_src.sqlite');

    await _createValidPokedexSqlite(activePath, 'CliInstalledPokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'BundledPokemon');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    SharedPreferences.setMockInitialValues({});

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.12.05',
        autoUpdateEnabled: true,
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'CliInstalledPokemon');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, '2026.12.05');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_db_version'), DatabaseService.currentAppDbVersion);
  });

  test('rollback on corrupted active OTA DB restores previousVersion and records failedVersion', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bakPath = p.join(dbDir, 'pokedex.sqlite.bak');

    await _createValidPokedexSqlite(bakPath, 'PreviousGoodPokemon');
    await File(activePath).writeAsBytes(utf8.encode('CORRUPT OTA BYTES'));

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.12.05',
        activeSha256: 'badsha',
        previousVersion: '2026.11.28',
        previousSha256: 'goodsha',
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'PreviousGoodPokemon');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, '2026.11.28');
    expect(state.activeSha256, 'goodsha');
    expect(state.failedVersion, '2026.12.05');
  });

  test('concurrent appDatabase calls share one init without race conditions', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final pendingPath = p.join(dbDir, 'pokedex.sqlite.pending');

    await _createValidPokedexSqlite(activePath, 'OldPokemon');
    await _createValidPokedexSqlite(pendingPath, 'SwappedOncePokemon');

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: 'bundled',
        pendingVersion: '2026.12.05',
        pendingSha256: 'sha1',
      ),
    );

    final results = await Future.wait([
      DatabaseService.instance.appDatabase,
      DatabaseService.instance.appDatabase,
      DatabaseService.instance.appDatabase,
    ]);

    expect(identical(results[0], results[1]), isTrue);
    expect(identical(results[1], results[2]), isTrue);
    final rows = await results[0].query('pokemon');
    expect(rows.first['name_de'], 'SwappedOncePokemon');
  });

  test('schema upgrade (activeSchemaVersion < minSupportedSchemaVersion) forces bundled DB and clears pin even when autoUpdateEnabled is false', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_v2.sqlite');

    await _createValidPokedexSqlite(activePath, 'OldSchemaV1Pokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'NewSchemaV2Bundled');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;
    DatabaseService.minSupportedSchemaVersionOverride = 2;

    SharedPreferences.setMockInitialValues({'app_db_version': 999});

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.10.01',
        activeSchemaVersion: 1,
        autoUpdateEnabled: false,
        pinnedVersion: '2026.10.01',
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'NewSchemaV2Bundled');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, DbUpdateLocalState.bundledVersionId);
    expect(state.pinnedVersion, isNull);
  });

  test('reloadAppDatabase returns false when pending swap is deferred due to lock and true when applied cleanly', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final pendingPath = p.join(dbDir, 'pokedex.sqlite.pending');

    await _createValidPokedexSqlite(activePath, 'ActivePokemon');
    await _createValidPokedexSqlite(pendingPath, 'PendingPokemon');

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.12.01',
        pendingVersion: '2026.12.05',
      ),
    );

    DatabaseService.applyPendingOverride = (_) async {
      throw const FileSystemException('Simulated Windows file lock');
    };
    final deferredResult = await DatabaseService.instance.reloadAppDatabase();
    expect(deferredResult, isFalse);

    DatabaseService.applyPendingOverride = null;
    final appliedResult = await DatabaseService.instance.reloadAppDatabase();
    expect(appliedResult, isTrue);
    final rows = await (await DatabaseService.instance.appDatabase).query('pokemon');
    expect(rows.first['name_de'], 'PendingPokemon');
  });

  test('needsBundledExtract and resetAppDatabaseToBundled delete stale pokedex.sqlite.bak', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bakPath = p.join(dbDir, 'pokedex.sqlite.bak');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_clean.sqlite');

    await _createValidPokedexSqlite(activePath, 'IncompatiblePokemon');
    await _createValidPokedexSqlite(bakPath, 'StaleBackupPokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'CleanBundledPokemon');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    // 1. Schema upgrade bundled extract removes stale .bak
    DatabaseService.minSupportedSchemaVersionOverride = 2;
    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.10.01',
        activeSchemaVersion: 1,
      ),
    );

    await DatabaseService.instance.appDatabase;
    expect(File(bakPath).existsSync(), isFalse);

    // 2. Manual resetAppDatabaseToBundled also removes stale .bak
    await _createValidPokedexSqlite(bakPath, 'StaleBackup2Pokemon');
    expect(File(bakPath).existsSync(), isTrue);
    DatabaseService.minSupportedSchemaVersionOverride = null;
    await DatabaseService.instance.resetAppDatabaseToBundled();
    expect(File(bakPath).existsSync(), isFalse);
  });

  test('app downgrade (activeSchemaVersion > supportedSchemaVersion) forces bundled DB and clears pin', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_v1.sqlite');

    await _createValidPokedexSqlite(activePath, 'FutureSchemaV99Pokemon');
    await _createValidPokedexSqlite(bundledSrcPath, 'CurrentSchemaV1Bundled');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2027.05.01',
        activeSchemaVersion: 99,
        autoUpdateEnabled: false,
        pinnedVersion: '2027.05.01',
      ),
    );

    final db = await DatabaseService.instance.appDatabase;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'CurrentSchemaV1Bundled');

    final state = await updateService.loadLocalState();
    expect(state.activeVersion, DbUpdateLocalState.bundledVersionId);
    expect(state.pinnedVersion, isNull);
  });

  test('resetAppDatabaseToBundled and concurrent appDatabase calls serialize cleanly', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bundledSrcPath = p.join(tempDir.path, 'bundled_reset.sqlite');

    await _createValidPokedexSqlite(activePath, 'OldBeforeReset');
    await _createValidPokedexSqlite(bundledSrcPath, 'FreshAfterReset');
    final bundledBytes = await File(bundledSrcPath).readAsBytes();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => bundledBytes;

    // Open initial DB
    await DatabaseService.instance.appDatabase;

    // Fire reset and concurrent appDatabase read simultaneously
    final resetFuture = DatabaseService.instance.resetAppDatabaseToBundled();
    final dbFuture = DatabaseService.instance.appDatabase;

    await resetFuture;
    final db = await dbFuture;
    final rows = await db.query('pokemon');
    expect(rows.first['name_de'], 'FreshAfterReset');
  });

  test('needsBundledExtract failure preserves .bak, sets deferred flag on pendingResetToBundled, and rethrows when !dbExists', () async {
    final dbDir = p.join(tempDir.path, 'database');
    final activePath = p.join(dbDir, 'pokedex.sqlite');
    final bakPath = p.join(dbDir, 'pokedex.sqlite.bak');

    // Case 1: pendingResetToBundled fails to extract -> .bak preserved and reloadAppDatabase returns false
    await _createValidPokedexSqlite(activePath, 'ExistingActive');
    await _createValidPokedexSqlite(bakPath, 'ExistingBackup');
    final updateService = DatabaseUpdateService(
      databaseDirectory: dbDir,
      databaseFactory: databaseFactoryFfi,
    );
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.12.05',
        pendingResetToBundled: true,
      ),
    );
    DatabaseService.bundledPokedexBytesLoaderOverride = () async {
      throw const FileSystemException('Simulated bundled extract failure');
    };

    final reloadResult = await DatabaseService.instance.reloadAppDatabase();
    expect(reloadResult, isFalse);
    expect(File(bakPath).existsSync(), isTrue);

    // Case 2: !dbExists and bundled extract fails -> rethrows instead of opening empty SQLite DB
    await DatabaseService.instance.closeAppDatabaseForTesting();
    if (File(activePath).existsSync()) {
      File(activePath).deleteSync();
    }
    await expectLater(
      DatabaseService.instance.appDatabase,
      throwsA(isA<FileSystemException>()),
    );
    expect(File(activePath).existsSync(), isFalse);
  });

  test('DatabaseService.notifyDbUpdateStateChanged increments dbUpdateStateRevision', () {
    final before = DatabaseService.instance.dbUpdateStateRevision.value;
    DatabaseService.instance.notifyDbUpdateStateChanged();
    expect(DatabaseService.instance.dbUpdateStateRevision.value, before + 1);
  });
}
