import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/services/database_path_helper.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:pokevault/services/dex_storage_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
    tempDir = Directory.systemTemp.createTempSync('pokevault_sqlite_export_');
    DatabasePathHelper.overrideCurrentDirectory = tempDir;
    DatabasePathHelper.overrideExecutablePath = p.join(tempDir.path, 'pokevault.exe');
    DatabasePathHelper.overrideDocumentsDirectory = Directory(p.join(tempDir.path, 'docs'));
    DatabasePathHelper.overrideIsDesktop = true;
    DatabaseService.resetMigrationForTesting();
  });

  tearDown(() async {
    await DatabaseService.instance.closeUserDatabase();
    DatabaseService.setUserDatabaseForTesting(null);
    DatabaseService.resetMigrationForTesting();
    DatabasePathHelper.resetOverrides();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('DexStorageService.exportRawSqliteDatabase', () {
    test('copies exact bytes of existing user_data.sqlite with expected filename', () async {
      final sourceFile = File(p.join(tempDir.path, 'user_data.sqlite'));
      final expectedBytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      await sourceFile.writeAsBytes(expectedBytes);

      String? capturedName;
      Uint8List? capturedBytes;
      var checkpointCalled = false;

      final resultPath = await DexStorageService.exportRawSqliteDatabase(
        sourceDbPathOverride: sourceFile.path,
        checkpointOverride: () async {
          checkpointCalled = true;
        },
        saveOverride: (suggestedName, bytes) async {
          capturedName = suggestedName;
          capturedBytes = bytes;
          final dest = File(p.join(tempDir.path, suggestedName));
          await dest.writeAsBytes(bytes);
          return dest.path;
        },
        showNotifications: false,
      );

      expect(checkpointCalled, isTrue);
      expect(capturedName, isNotNull);
      expect(capturedName, startsWith('pokevault_user_data_'));
      expect(capturedName, endsWith('.sqlite'));
      expect(capturedBytes, equals(expectedBytes));
      expect(resultPath, isNotNull);
      expect(File(resultPath!).existsSync(), isTrue);
    });

    test('returns null cleanly when user cancels save dialog', () async {
      final sourceFile = File(p.join(tempDir.path, 'user_data.sqlite'));
      await sourceFile.writeAsBytes([1, 2, 3]);

      final resultPath = await DexStorageService.exportRawSqliteDatabase(
        sourceDbPathOverride: sourceFile.path,
        checkpointOverride: () async {},
        saveOverride: (_, _) async => null,
        showNotifications: false,
      );

      expect(resultPath, isNull);
    });

    test('throws UserDatabaseNotFoundException when user_data.sqlite does not exist', () async {
      final missingPath = p.join(tempDir.path, 'non_existent_user_data.sqlite');

      await expectLater(
        () => DexStorageService.exportRawSqliteDatabase(
          sourceDbPathOverride: missingPath,
          checkpointOverride: () async {},
          showNotifications: false,
        ),
        throwsA(
          allOf(
            isA<UserDatabaseNotFoundException>(),
            isA<FileSystemException>(),
          ),
        ),
      );
    });

    test('exports uncommitted WAL data cleanly even when DatabaseService._userDatabase is null (cold recovery)', () async {
      final dbPath = p.join(tempDir.path, 'wal_user_data.sqlite');
      final db = await databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
          onOpen: (d) async {
            await d.rawQuery('PRAGMA journal_mode = WAL;');
            await d.rawQuery('PRAGMA wal_autocheckpoint = 0;');
          },
        ),
      );

      await db.insert('user_dexes', {
        'id': 'wal_dex_1',
        'title': 'WAL Uncheckpointed Dex',
        'region': 'national',
        'include_genders': 0,
        'include_regional': 1,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      // Keep DatabaseService._userDatabase null (simulates cold-start recovery mode)
      DatabaseService.setUserDatabaseForTesting(null);

      final exportedPath = await DexStorageService.exportRawSqliteDatabase(
        sourceDbPathOverride: dbPath,
        saveOverride: (suggestedName, bytes) async {
          final exportDir = Directory(p.join(tempDir.path, 'exported'))
            ..createSync(recursive: true);
          final outFile = File(p.join(exportDir.path, suggestedName));
          await outFile.writeAsBytes(bytes, flush: true);
          return outFile.path;
        },
        showNotifications: false,
      );

      await db.close();

      expect(exportedPath, isNotNull);
      final verifyDb = await databaseFactory.openDatabase(
        exportedPath!,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await verifyDb.query(
          'user_dexes',
          where: 'id = ?',
          whereArgs: ['wal_dex_1'],
        );
        expect(rows, hasLength(1));
        expect(rows.first['title'], 'WAL Uncheckpointed Dex');
      } finally {
        await verifyDb.close();
      }
    });

    test('falls back to raw 1:1 byte copy when database file is corrupted', () async {
      final corruptFile = File(p.join(tempDir.path, 'corrupt_user_data.sqlite'));
      final garbageBytes = Uint8List.fromList([0xDE, 0xAD, 0xBE, 0xEF, 1, 2, 3, 4]);
      await corruptFile.writeAsBytes(garbageBytes, flush: true);

      Uint8List? exportedBytes;
      final exportedPath = await DexStorageService.exportRawSqliteDatabase(
        sourceDbPathOverride: corruptFile.path,
        saveOverride: (suggestedName, bytes) async {
          exportedBytes = bytes;
          final out = File(p.join(tempDir.path, suggestedName));
          await out.writeAsBytes(bytes, flush: true);
          return out.path;
        },
        showNotifications: false,
      );

      expect(exportedPath, isNotNull);
      expect(exportedBytes, equals(garbageBytes));
    });
  });

  group('DexStorageService.exportJsonFromDatabaseService', () {
    test('returns null when user cancels save dialog', () async {
      final dbPath = p.join(tempDir.path, 'user_data.sqlite');
      final db = await databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      DatabaseService.setUserDatabaseForTesting(db);

      final result = await DexStorageService.exportJsonFromDatabaseService(
        saveOverride: (_, _) async => null,
        showNotifications: false,
      );

      await db.close();
      DatabaseService.setUserDatabaseForTesting(null);

      expect(result, isNull);
    });

    test('exports dexes, folders, structure, and shiny_hunts directly from DatabaseService without DexProvider', () async {
      final dbPath = p.join(tempDir.path, 'user_data.sqlite');
      final db = await databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 13,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      DatabaseService.setUserDatabaseForTesting(db);

      final testDex = UserDex(
        id: 'recovery_dex_1',
        title: 'Recovery Export Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['1', '25'],
        shinyIds: ['25'],
      );
      await DatabaseService.instance.userDexDao.saveUserDex(testDex);
      await DatabaseService.instance.userDexDao.saveStructure({
        'root': ['recovery_dex_1'],
      });

      String? capturedFileName;
      String? capturedJson;

      final result = await DexStorageService.exportJsonFromDatabaseService(
        saveOverride: (fileName, jsonString) async {
          capturedFileName = fileName;
          capturedJson = jsonString;
          return p.join(tempDir.path, fileName);
        },
        showNotifications: false,
      );

      await db.close();

      expect(result, isNotNull);
      expect(capturedFileName, startsWith('pokevault_backup_'));
      expect(capturedFileName, endsWith('.json'));

      final decoded = jsonDecode(capturedJson!) as Map<String, dynamic>;
      expect(decoded.keys, containsAll(['dexes', 'folders', 'structure', 'shiny_hunts']));
      final dexList = decoded['dexes'] as List<dynamic>;
      expect(dexList, hasLength(1));
      expect((dexList.first as Map<String, dynamic>)['id'], 'recovery_dex_1');
      expect((decoded['structure'] as Map<String, dynamic>)['root'], ['recovery_dex_1']);
    });
  });

  group('DexStorageService.importRawSqliteDatabase', () {
    test('replaces active user_data.sqlite with valid backup and reloads data', () async {
      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final currentDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await currentDb.insert('user_dexes', {
        'id': 'old_dex',
        'title': 'Old Local Dex',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await currentDb.close();

      // Create valid backup DB with different data
      final backupPath = p.join(tempDir.path, 'backup_restore.sqlite');
      final backupDb = await databaseFactory.openDatabase(
        backupPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await backupDb.insert('user_dexes', {
        'id': 'restored_dex_1',
        'title': 'Restored Dex From SQLite',
        'region': 'national',
        'include_genders': 0,
        'include_regional': 1,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await backupDb.close();

      final result = await DexStorageService.importRawSqliteDatabase(
        sourceFilePathOverride: backupPath,
        targetDbPathOverride: targetPath,
        reopenOverride: () async {},
        showNotifications: false,
      );

      expect(result, isNotNull);

      final reopened = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final dexes = await reopened.query('user_dexes');
        expect(dexes, hasLength(1));
        expect(dexes.first['id'], 'restored_dex_1');
        expect(dexes.first['title'], 'Restored Dex From SQLite');
      } finally {
        await reopened.close();
      }
    });

    test('rejects non-SQLite garbage file with InvalidSqliteBackupException without overwriting target', () async {
      final targetPath = p.join(tempDir.path, 'existing_user_data.sqlite');
      final existingDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await existingDb.insert('user_dexes', {
        'id': 'keep_me',
        'title': 'Keep Me',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await existingDb.close();

      final badFile = File(p.join(tempDir.path, 'not_a_db.sqlite'));
      await badFile.writeAsString('definitely not a sqlite database');

      await expectLater(
        () => DexStorageService.importRawSqliteDatabase(
          sourceFilePathOverride: badFile.path,
          targetDbPathOverride: targetPath,
          showNotifications: false,
        ),
        throwsA(isA<InvalidSqliteBackupException>()),
      );

      final checkDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await checkDb.query('user_dexes');
        expect(rows.single['id'], 'keep_me');
      } finally {
        await checkDb.close();
      }
    });

    test('rejects SQLite file missing PokéVault user tables (e.g. pokedex.sqlite) without overwriting target', () async {
      final targetPath = p.join(tempDir.path, 'existing_user_data_2.sqlite');
      final existingDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await existingDb.insert('user_dexes', {
        'id': 'safe_dex',
        'title': 'Safe Dex',
        'region': 'johto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await existingDb.close();

      final foreignDbPath = p.join(tempDir.path, 'pokedex_other.sqlite');
      final foreignDb = await databaseFactory.openDatabase(
        foreignDbPath,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name TEXT);');
          },
        ),
      );
      await foreignDb.close();

      await expectLater(
        () => DexStorageService.importRawSqliteDatabase(
          sourceFilePathOverride: foreignDbPath,
          targetDbPathOverride: targetPath,
          showNotifications: false,
        ),
        throwsA(isA<InvalidSqliteBackupException>()),
      );

      final checkDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await checkDb.query('user_dexes');
        expect(rows.single['id'], 'safe_dex');
      } finally {
        await checkDb.close();
      }
    });

    test('rolls back to original user_data.sqlite when reopening restored database fails', () async {
      final targetPath = p.join(tempDir.path, 'rollback_target.sqlite');
      final originalDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await originalDb.insert('user_dexes', {
        'id': 'original_before_fail',
        'title': 'Original Before Fail',
        'region': 'hoenn',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await originalDb.close();

      final candidatePath = p.join(tempDir.path, 'candidate.sqlite');
      final candidateDb = await databaseFactory.openDatabase(
        candidatePath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await candidateDb.insert('user_dexes', {
        'id': 'should_be_rolled_back',
        'title': 'Rolled Back',
        'region': 'sinnoh',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await candidateDb.close();

      await expectLater(
        () => DexStorageService.importRawSqliteDatabase(
          sourceFilePathOverride: candidatePath,
          targetDbPathOverride: targetPath,
          reopenOverride: () async => throw StateError('Simulated migration crash'),
          showNotifications: false,
        ),
        throwsA(isA<StateError>()),
      );

      final checkDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await checkDb.query('user_dexes');
        expect(rows, hasLength(1));
        expect(rows.single['id'], 'original_before_fail');
      } finally {
        await checkDb.close();
      }
    });

    test('rejects SQLite file missing either user_dexes or folders table', () async {
      final onlyDexesPath = p.join(tempDir.path, 'only_dexes.sqlite');
      final db1 = await databaseFactory.openDatabase(
        onlyDexesPath,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE user_dexes (id TEXT PRIMARY KEY);');
          },
        ),
      );
      await db1.close();

      await expectLater(
        () => DatabaseService.instance.validateUserDatabaseFile(onlyDexesPath),
        throwsA(isA<InvalidSqliteBackupException>()),
      );

      final onlyFoldersPath = p.join(tempDir.path, 'only_folders.sqlite');
      final db2 = await databaseFactory.openDatabase(
        onlyFoldersPath,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE folders (id TEXT PRIMARY KEY);');
          },
        ),
      );
      await db2.close();

      await expectLater(
        () => DatabaseService.instance.validateUserDatabaseFile(onlyFoldersPath),
        throwsA(isA<InvalidSqliteBackupException>()),
      );
    });

    test('replaceUserDatabaseFromFile handles self-overwrite safely without losing WAL data', () async {
      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final db = await DatabaseService.instance.userDatabase;
      await db.insert('user_dexes', {
        'id': 'self_keep_dex',
        'title': 'Self Keep Dex',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      await DatabaseService.instance.replaceUserDatabaseFromFile(
        targetPath,
        targetDbPathOverride: targetPath,
        reopenOverride: () async {},
      );

      final checkDb = await databaseFactory.openDatabase(
        targetPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await checkDb.query('user_dexes');
        expect(rows, hasLength(1));
        expect(rows.single['id'], 'self_keep_dex');
      } finally {
        await checkDb.close();
      }
    });

    test('concurrent userDatabase access waits for replaceUserDatabaseFromFile transition', () async {
      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final initialDb = await DatabaseService.instance.userDatabase;
      await initialDb.insert('user_dexes', {
        'id': 'before_swap',
        'title': 'Before Swap',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      final backupPath = p.join(tempDir.path, 'concurrent_backup.sqlite');
      final backupDb = await databaseFactory.openDatabase(
        backupPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await backupDb.insert('user_dexes', {
        'id': 'after_swap',
        'title': 'After Swap',
        'region': 'johto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await backupDb.close();

      final reopenStarted = Completer<void>();
      final allowReopenFinish = Completer<void>();
      var swapCompleted = false;

      final replaceFuture = DatabaseService.instance.replaceUserDatabaseFromFile(
        backupPath,
        targetDbPathOverride: targetPath,
        reopenOverride: () async {
          reopenStarted.complete();
          await allowReopenFinish.future;
          final reopened = await databaseFactory.openDatabase(
            targetPath,
            options: OpenDatabaseOptions(
              version: 13,
              singleInstance: false,
              onCreate: DatabaseService.createUserDataTables,
            ),
          );
          DatabaseService.setUserDatabaseForTesting(reopened);
        },
      ).then((_) {
        swapCompleted = true;
      });

      await reopenStarted.future;

      var concurrentResolvedBeforeSwap = false;
      final concurrentDbFuture = DatabaseService.instance.userDatabase.then((db) {
        if (!swapCompleted) {
          concurrentResolvedBeforeSwap = true;
        }
        return db;
      });

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(concurrentResolvedBeforeSwap, isFalse);

      allowReopenFinish.complete();
      await replaceFuture;
      final db = await concurrentDbFuture;
      final rows = await db.query('user_dexes');
      expect(rows.single['id'], 'after_swap');
    });

    test('keeps a single self-contained rotating .pre_restore.bak with prior WAL data on successful restore', () async {
      Future<String> createValidDbFile(String fileName, String dexId) async {
        final dbPath = p.join(tempDir.path, fileName);
        final db = await databaseFactory.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 13,
            singleInstance: false,
            onCreate: DatabaseService.createUserDataTables,
          ),
        );
        await db.insert('user_dexes', {
          'id': dexId,
          'title': dexId,
          'region': 'kanto',
          'include_genders': 0,
          'include_regional': 0,
          'include_mega': 0,
          'include_gmax': 0,
          'include_other': 0,
          'is_shiny_dex': 0,
        });
        await db.close();
        return dbPath;
      }

      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final activeDb = await DatabaseService.instance.userDatabase;
      await activeDb.rawQuery('PRAGMA wal_autocheckpoint = 0;');
      await activeDb.insert('user_dexes', {
        'id': 'before_restore_wal',
        'title': 'Before Restore WAL',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      final firstImportPath = await createValidDbFile('first_import.sqlite', 'imported_row');
      await DatabaseService.instance.replaceUserDatabaseFromFile(
        firstImportPath,
        targetDbPathOverride: targetPath,
      );

      final rotatingBackupPath = '$targetPath.pre_restore.bak';
      expect(File(rotatingBackupPath).existsSync(), isTrue);

      final backupInspectDb = await databaseFactory.openDatabase(
        rotatingBackupPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final quickCheck = await backupInspectDb.rawQuery('PRAGMA quick_check;');
        expect(quickCheck.first.values.first?.toString().toLowerCase(), 'ok');
        final rows = await backupInspectDb.query('user_dexes');
        expect(rows, hasLength(1));
        expect(rows.single['id'], 'before_restore_wal');
      } finally {
        await backupInspectDb.close();
      }
    });

    test('second restore overwrites the single rotating .pre_restore.bak without leaving temp artifacts', () async {
      Future<String> createValidDbFile(String fileName, String dexId) async {
        final dbPath = p.join(tempDir.path, fileName);
        final db = await databaseFactory.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 13,
            singleInstance: false,
            onCreate: DatabaseService.createUserDataTables,
          ),
        );
        await db.insert('user_dexes', {
          'id': dexId,
          'title': dexId,
          'region': 'kanto',
          'include_genders': 0,
          'include_regional': 0,
          'include_mega': 0,
          'include_gmax': 0,
          'include_other': 0,
          'is_shiny_dex': 0,
        });
        await db.close();
        return dbPath;
      }

      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final initialDb = await DatabaseService.instance.userDatabase;
      await initialDb.insert('user_dexes', {
        'id': 'initial_row',
        'title': 'Initial',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      final firstImportPath = await createValidDbFile('import_one.sqlite', 'imported_row');
      final secondImportPath = await createValidDbFile('import_two.sqlite', 'second_import');

      await DatabaseService.instance.replaceUserDatabaseFromFile(
        firstImportPath,
        targetDbPathOverride: targetPath,
      );
      await DatabaseService.instance.replaceUserDatabaseFromFile(
        secondImportPath,
        targetDbPathOverride: targetPath,
      );

      final rotatingBackupPath = '$targetPath.pre_restore.bak';
      expect(File(rotatingBackupPath).existsSync(), isTrue);

      final siblingNames = File(targetPath)
          .parent
          .listSync()
          .map((e) => p.basename(e.path))
          .toList();
      expect(
        siblingNames.where((name) => name.contains('.pre_restore_')),
        isEmpty,
      );
      expect(
        siblingNames.where((name) => name == 'user_data.sqlite.pre_restore.bak'),
        hasLength(1),
      );

      final backupInspectDb = await databaseFactory.openDatabase(
        rotatingBackupPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await backupInspectDb.query('user_dexes');
        expect(rows, hasLength(1));
        expect(rows.single['id'], 'imported_row');
      } finally {
        await backupInspectDb.close();
      }
    });

    test('restoring directly from .pre_restore.bak succeeds and rotates previous active data into .pre_restore.bak', () async {
      Future<String> createValidDbFile(String fileName, String dexId) async {
        final dbPath = p.join(tempDir.path, fileName);
        final db = await databaseFactory.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 13,
            singleInstance: false,
            onCreate: DatabaseService.createUserDataTables,
          ),
        );
        await db.insert('user_dexes', {
          'id': dexId,
          'title': dexId,
          'region': 'kanto',
          'include_genders': 0,
          'include_regional': 0,
          'include_mega': 0,
          'include_gmax': 0,
          'include_other': 0,
          'is_shiny_dex': 0,
        });
        await db.close();
        return dbPath;
      }

      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final initialDb = await DatabaseService.instance.userDatabase;
      await initialDb.insert('user_dexes', {
        'id': 'pre_restore_original',
        'title': 'Original',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      final secondImportPath = await createValidDbFile('second.sqlite', 'second_import');
      await DatabaseService.instance.replaceUserDatabaseFromFile(
        secondImportPath,
        targetDbPathOverride: targetPath,
      );

      final rotatingBackupPath = '$targetPath.pre_restore.bak';
      expect(File(rotatingBackupPath).existsSync(), isTrue);

      await DatabaseService.instance.replaceUserDatabaseFromFile(
        rotatingBackupPath,
        targetDbPathOverride: targetPath,
      );

      final activeRows = await (await DatabaseService.instance.userDatabase).query('user_dexes');
      expect(activeRows, hasLength(1));
      expect(activeRows.single['id'], 'pre_restore_original');

      final rotatedBackupDb = await databaseFactory.openDatabase(
        rotatingBackupPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final backupRows = await rotatedBackupDb.query('user_dexes');
        expect(backupRows, hasLength(1));
        expect(backupRows.single['id'], 'second_import');
      } finally {
        await rotatedBackupDb.close();
      }
    });

    test('failed restore preserves existing .pre_restore.bak and cleans up staged .tmp files', () async {
      final targetPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      final initialDb = await DatabaseService.instance.userDatabase;
      await initialDb.insert('user_dexes', {
        'id': 'active_before_failure',
        'title': 'Active Before Failure',
        'region': 'hoenn',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      final rotatingBackupPath = '$targetPath.pre_restore.bak';
      final priorBackupDb = await databaseFactory.openDatabase(
        rotatingBackupPath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await priorBackupDb.insert('user_dexes', {
        'id': 'untouched_prior_backup',
        'title': 'Untouched Prior Backup',
        'region': 'johto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await priorBackupDb.close();

      final candidatePath = p.join(tempDir.path, 'failing_candidate.sqlite');
      final candidateDb = await databaseFactory.openDatabase(
        candidatePath,
        options: OpenDatabaseOptions(
          version: 13,
          singleInstance: false,
          onCreate: DatabaseService.createUserDataTables,
        ),
      );
      await candidateDb.insert('user_dexes', {
        'id': 'candidate_that_fails',
        'title': 'Candidate',
        'region': 'sinnoh',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await candidateDb.close();

      await expectLater(
        () => DatabaseService.instance.replaceUserDatabaseFromFile(
          candidatePath,
          targetDbPathOverride: targetPath,
          reopenOverride: () async => throw StateError('reopen failed'),
        ),
        throwsA(isA<StateError>()),
      );

      final activeRows = await (await DatabaseService.instance.userDatabase).query('user_dexes');
      expect(activeRows, hasLength(1));
      expect(activeRows.single['id'], 'active_before_failure');

      final backupInspectDb = await databaseFactory.openDatabase(
        rotatingBackupPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final backupRows = await backupInspectDb.query('user_dexes');
        expect(backupRows, hasLength(1));
        expect(backupRows.single['id'], 'untouched_prior_backup');
      } finally {
        await backupInspectDb.close();
      }

      final leftoverTemp = File(targetPath)
          .parent
          .listSync()
          .map((e) => p.basename(e.path))
          .where((name) => name.contains('.pre_restore_'))
          .toList();
      expect(leftoverTemp, isEmpty);
    });

    test('buildSqliteImportTypeGroups uses wildcard MIME type on Android and sqlite/db/bak extensions elsewhere', () {
      final androidGroups = DexStorageService.buildSqliteImportTypeGroups(
        isAndroidOverride: true,
      );
      expect(androidGroups, hasLength(1));
      expect(androidGroups.single.mimeTypes, ['*/*']);
      expect(androidGroups.single.extensions, isNull);

      final desktopGroups = DexStorageService.buildSqliteImportTypeGroups(
        isAndroidOverride: false,
      );
      expect(desktopGroups, hasLength(1));
      expect(desktopGroups.single.extensions, ['sqlite', 'db', 'bak']);
    });
  });
}
