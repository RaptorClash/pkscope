import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DatabasePathHelper.resetOverrides();
    DatabaseService.bundledPokedexBytesLoaderOverride = null;
    DatabaseService.minSupportedSchemaVersionOverride = null;
    DatabaseService.applyPendingOverride = null;
    await DatabaseService.instance.closeAppDatabaseForTesting();
    DatabaseService.resetMigrationForTesting();

    // Ensure no leftover pokedex.sqlite exists in the worker's temp dir before each test.
    final testDbDir = await DatabasePathHelper.resolveDatabaseDirectory();
    for (final suffix in const ['', '-wal', '-shm']) {
      final f = File(p.join(testDbDir, 'pokedex.sqlite$suffix'));
      if (f.existsSync()) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    }
  });

  tearDown(() async {
    DatabaseService.bundledPokedexBytesLoaderOverride = null;
    DatabaseService.minSupportedSchemaVersionOverride = null;
    DatabaseService.applyPendingOverride = null;
    await DatabaseService.instance.closeAppDatabaseForTesting();
    DatabaseService.resetMigrationForTesting();
    DatabasePathHelper.resetOverrides();
  });

  test('opens bundled assets/db/pokedex.sqlite without copying into TEMP in default test mode', () async {
    final testDbDir = await DatabasePathHelper.resolveDatabaseDirectory();
    final tempPokedexFile = File(p.join(testDbDir, 'pokedex.sqlite'));
    expect(tempPokedexFile.existsSync(), isFalse);

    final db = await DatabaseService.instance.appDatabase;
    final countRows = await db.rawQuery('SELECT COUNT(*) AS cnt FROM pokemon');
    expect((countRows.first['cnt'] as num).toInt(), greaterThan(0));

    final shinyCats = await db.query(
      'shiny_categories',
      where: "category = 'gen1_huntable' AND pokemon_id IN (92, 93, 104, 105)",
    );
    expect(shinyCats.length, equals(4));

    expect(
      tempPokedexFile.existsSync(),
      isFalse,
      reason: 'Default test mode must open assets/db/pokedex.sqlite read-only instead of copying 49 MB into TEMP.',
    );
  });

  test('appDatabase rejects writes in default test mode (readOnly protection)', () async {
    final db = await DatabaseService.instance.appDatabase;

    await expectLater(
      () => db.execute('CREATE TABLE _should_fail_readonly_check (id INTEGER)'),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('bypasses read-only shortcut when overrideCurrentDirectory is set', () async {
    final tempRoot = await Directory.systemTemp.createTemp('pkscope_ro_bypass_');
    try {
      await File(p.join(tempRoot.path, 'pubspec.yaml')).writeAsString('name: test\n');
      final dbDir = Directory(p.join(tempRoot.path, 'database'))..createSync(recursive: true);

      // Build a minimal valid SQLite database to serve as the custom bundled bytes.
      final seedPath = p.join(tempRoot.path, 'seed.sqlite');
      final seedDb = await databaseFactoryFfi.openDatabase(
        seedPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT)');
            await db.insert('pokemon', {'id': 25, 'name_de': 'Pikachu', 'name_en': 'Pikachu'});
          },
        ),
      );
      await seedDb.close();
      final seedBytes = await File(seedPath).readAsBytes();

      DatabasePathHelper.overrideCurrentDirectory = tempRoot;
      DatabasePathHelper.overrideIsDesktop = true;
      DatabaseService.bundledPokedexBytesLoaderOverride = () async => seedBytes;

      final db = await DatabaseService.instance.appDatabase;
      final rows = await db.query('pokemon', where: 'id = 25');
      expect(rows.single['name_en'], equals('Pikachu'));

      final extractedFile = File(p.join(dbDir.path, 'pokedex.sqlite'));
      expect(extractedFile.existsSync(), isTrue);
    } finally {
      await DatabaseService.instance.closeAppDatabaseForTesting();
      DatabasePathHelper.resetOverrides();
      if (await tempRoot.exists()) {
        try {
          await tempRoot.delete(recursive: true);
        } catch (_) {}
      }
    }
  });
}
