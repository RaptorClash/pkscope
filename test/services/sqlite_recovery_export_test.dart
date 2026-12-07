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
    DatabasePathHelper.overrideIsDesktop = true;
  });

  tearDown(() {
    DatabaseService.setUserDatabaseForTesting(null);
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

    test('throws FileSystemException when user_data.sqlite does not exist', () async {
      final missingPath = p.join(tempDir.path, 'non_existent_user_data.sqlite');

      await expectLater(
        () => DexStorageService.exportRawSqliteDatabase(
          sourceDbPathOverride: missingPath,
          checkpointOverride: () async {},
          showNotifications: false,
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('DexStorageService.exportJsonFromDatabaseService', () {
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
}
