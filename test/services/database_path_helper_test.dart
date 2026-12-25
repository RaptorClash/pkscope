import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/database_path_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory mockCurrentDir;
  late Directory mockDocumentsDir;
  late Directory mockSupportDir;
  late Directory mockExeDir;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('pokevault_path_test_');
    mockCurrentDir = Directory(p.join(tempRoot.path, 'project'))..createSync(recursive: true);
    mockDocumentsDir = Directory(p.join(tempRoot.path, 'documents'))..createSync(recursive: true);
    mockSupportDir = Directory(p.join(tempRoot.path, 'support'))..createSync(recursive: true);
    mockExeDir = Directory(p.join(tempRoot.path, 'release'))..createSync(recursive: true);

    DatabasePathHelper.overrideCurrentDirectory = mockCurrentDir;
    DatabasePathHelper.overrideDocumentsDirectory = mockDocumentsDir;
    DatabasePathHelper.overrideSupportDirectory = mockSupportDir;
    DatabasePathHelper.overrideIsDesktop = true;
    DatabasePathHelper.overrideExecutablePath = p.join(mockExeDir.path, 'pokevault.exe');
  });

  tearDown(() {
    DatabasePathHelper.resetOverrides();
    try {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('DatabasePathHelper Path Resolution', () {
    test('Development mode: uses <current_dir>/database when pubspec.yaml exists', () async {
      File(p.join(mockCurrentDir.path, 'pubspec.yaml')).writeAsStringSync('name: pokevault\n');

      final dirPath = await DatabasePathHelper.resolveDatabaseDirectory();
      expect(dirPath, equals(p.join(mockCurrentDir.path, 'database')));

      final userDbPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      expect(userDbPath, equals(p.join(mockCurrentDir.path, 'database', 'user_data.sqlite')));

      final pokedexDbPath = await DatabasePathHelper.resolveDatabasePath('pokedex.sqlite');
      expect(pokedexDbPath, equals(p.join(mockCurrentDir.path, 'database', 'pokedex.sqlite')));
    });

    test('Portable / Release mode: uses <exe_dir>/database when no pubspec.yaml in current dir', () async {
      // Ensure no pubspec.yaml in mockCurrentDir
      final pubspec = File(p.join(mockCurrentDir.path, 'pubspec.yaml'));
      if (pubspec.existsSync()) pubspec.deleteSync();

      final dirPath = await DatabasePathHelper.resolveDatabaseDirectory();
      expect(dirPath, equals(p.join(mockExeDir.path, 'database')));

      final userDbPath = await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');
      expect(userDbPath, equals(p.join(mockExeDir.path, 'database', 'user_data.sqlite')));
    });

    test('Read-only fallback: falls back to support directory if exe folder is read-only', () async {
      final pubspec = File(p.join(mockCurrentDir.path, 'pubspec.yaml'));
      if (pubspec.existsSync()) pubspec.deleteSync();

      DatabasePathHelper.overrideSimulateReadOnly = true;

      final dirPath = await DatabasePathHelper.resolveDatabaseDirectory();
      expect(dirPath, equals(p.join(mockSupportDir.path, 'database')));
    });
  });

  group('DatabasePathHelper Migration (Copy-Verify-Delete)', () {
    test('Migrates user_data.sqlite, WAL, SHM and pokedex.sqlite from Documents to target dir', () async {
      File(p.join(mockCurrentDir.path, 'pubspec.yaml')).writeAsStringSync('name: pokevault\n');

      // Create legacy database files in Documents
      final docUserDb = File(p.join(mockDocumentsDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('LEGACY_USER_DATA_CONTENT');
      final docUserWal = File(p.join(mockDocumentsDir.path, 'user_data.sqlite-wal'))
        ..writeAsStringSync('LEGACY_WAL_CONTENT');
      final docUserShm = File(p.join(mockDocumentsDir.path, 'user_data.sqlite-shm'))
        ..writeAsStringSync('LEGACY_SHM_CONTENT');
      final docPokedexDb = File(p.join(mockDocumentsDir.path, 'pokedex.sqlite'))
        ..writeAsStringSync('LEGACY_POKEDEX_CONTENT');

      await DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();

      final targetDatabaseDir = p.join(mockCurrentDir.path, 'database');
      final targetUserDb = File(p.join(targetDatabaseDir, 'user_data.sqlite'));
      final targetUserWal = File(p.join(targetDatabaseDir, 'user_data.sqlite-wal'));
      final targetUserShm = File(p.join(targetDatabaseDir, 'user_data.sqlite-shm'));
      final targetPokedexDb = File(p.join(targetDatabaseDir, 'pokedex.sqlite'));

      // 1. Files exist in target folder with correct contents
      expect(targetUserDb.existsSync(), isTrue);
      expect(targetUserDb.readAsStringSync(), equals('LEGACY_USER_DATA_CONTENT'));

      expect(targetUserWal.existsSync(), isTrue);
      expect(targetUserWal.readAsStringSync(), equals('LEGACY_WAL_CONTENT'));

      expect(targetUserShm.existsSync(), isTrue);
      expect(targetUserShm.readAsStringSync(), equals('LEGACY_SHM_CONTENT'));

      expect(targetPokedexDb.existsSync(), isTrue);
      expect(targetPokedexDb.readAsStringSync(), equals('LEGACY_POKEDEX_CONTENT'));

      // 2. Documents directory has been cleaned up completely
      expect(docUserDb.existsSync(), isFalse);
      expect(docUserWal.existsSync(), isFalse);
      expect(docUserShm.existsSync(), isFalse);
      expect(docPokedexDb.existsSync(), isFalse);
    });

    test('Handles conflict when target already exists and creates backup if Documents copy is newer', () async {
      File(p.join(mockCurrentDir.path, 'pubspec.yaml')).writeAsStringSync('name: pokevault\n');
      final targetDatabaseDir = Directory(p.join(mockCurrentDir.path, 'database'))..createSync(recursive: true);

      // Target file created in the past
      final targetUserDb = File(p.join(targetDatabaseDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('OLD_TARGET_CONTENT');
      targetUserDb.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 5)));

      // Documents file created more recently
      final docUserDb = File(p.join(mockDocumentsDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('NEWER_DOCUMENTS_CONTENT');
      docUserDb.setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 5)));

      await DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();

      // Documents file should have replaced target because it was newer, and backed up old target
      expect(targetUserDb.readAsStringSync(), equals('NEWER_DOCUMENTS_CONTENT'));
      expect(docUserDb.existsSync(), isFalse);

      // Check that a backup file exists in targetDatabaseDir
      final backups = targetDatabaseDir
          .listSync()
          .where((f) => p.basename(f.path).startsWith('user_data.sqlite.bak_'))
          .toList();
      expect(backups.isNotEmpty, isTrue);
    });

    test('Cleans up older Documents file without overwriting newer target database', () async {
      File(p.join(mockCurrentDir.path, 'pubspec.yaml')).writeAsStringSync('name: pokevault\n');
      final targetDatabaseDir = Directory(p.join(mockCurrentDir.path, 'database'))..createSync(recursive: true);

      // Target file is newer
      final targetUserDb = File(p.join(targetDatabaseDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('NEW_TARGET_CONTENT');
      targetUserDb.setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 5)));

      // Documents file is older
      final docUserDb = File(p.join(mockDocumentsDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('OLD_DOCUMENTS_CONTENT');
      docUserDb.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 5)));

      await DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();

      // Target remains untouched
      expect(targetUserDb.readAsStringSync(), equals('NEW_TARGET_CONTENT'));
      // Documents file cleaned up
      expect(docUserDb.existsSync(), isFalse);
    });

    test('Conflict handling with WAL/SHM: backs up target WAL and copies newer Documents WAL', () async {
      File(p.join(mockCurrentDir.path, 'pubspec.yaml')).writeAsStringSync('name: pokevault\n');
      final targetDatabaseDir = Directory(p.join(mockCurrentDir.path, 'database'))..createSync(recursive: true);

      // Target older files
      final targetUserDb = File(p.join(targetDatabaseDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('OLD_TARGET_DB');
      final targetUserWal = File(p.join(targetDatabaseDir.path, 'user_data.sqlite-wal'))
        ..writeAsStringSync('OLD_TARGET_WAL');
      final oldTime = DateTime.now().subtract(const Duration(hours: 3));
      targetUserDb.setLastModifiedSync(oldTime);
      targetUserWal.setLastModifiedSync(oldTime);

      // Documents newer files
      final docUserDb = File(p.join(mockDocumentsDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('NEWER_DOC_DB');
      final docUserWal = File(p.join(mockDocumentsDir.path, 'user_data.sqlite-wal'))
        ..writeAsStringSync('NEWER_DOC_WAL');
      final newTime = DateTime.now().subtract(const Duration(minutes: 5));
      docUserDb.setLastModifiedSync(newTime);
      docUserWal.setLastModifiedSync(newTime);

      await DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();

      // Target DB and WAL must contain newer Documents content
      expect(targetUserDb.readAsStringSync(), equals('NEWER_DOC_DB'));
      expect(targetUserWal.readAsStringSync(), equals('NEWER_DOC_WAL'));

      // Both target DB and target WAL backups must exist
      final dbBackups = targetDatabaseDir
          .listSync()
          .where((f) => p.basename(f.path).startsWith('user_data.sqlite.bak_'))
          .toList();
      final walBackups = targetDatabaseDir
          .listSync()
          .where((f) => p.basename(f.path).startsWith('user_data.sqlite-wal.bak_'))
          .toList();
      expect(dbBackups.isNotEmpty, isTrue);
      expect(walBackups.isNotEmpty, isTrue);

      // Documents files must be deleted
      expect(docUserDb.existsSync(), isFalse);
      expect(docUserWal.existsSync(), isFalse);
    });

    test('Conflict handling with WAL: newer target does NOT inherit old Documents WAL', () async {
      File(p.join(mockCurrentDir.path, 'pubspec.yaml')).writeAsStringSync('name: pokevault\n');
      final targetDatabaseDir = Directory(p.join(mockCurrentDir.path, 'database'))..createSync(recursive: true);

      // Target newer DB without WAL
      final targetUserDb = File(p.join(targetDatabaseDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('NEWER_TARGET_DB');
      targetUserDb.setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 5)));

      // Documents older DB with WAL
      final docUserDb = File(p.join(mockDocumentsDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('OLDER_DOC_DB');
      final docUserWal = File(p.join(mockDocumentsDir.path, 'user_data.sqlite-wal'))
        ..writeAsStringSync('OLDER_DOC_WAL');
      final oldTime = DateTime.now().subtract(const Duration(hours: 3));
      docUserDb.setLastModifiedSync(oldTime);
      docUserWal.setLastModifiedSync(oldTime);

      await DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();

      // Target must NOT have received the older WAL from Documents!
      final targetWal = File(p.join(targetDatabaseDir.path, 'user_data.sqlite-wal'));
      expect(targetWal.existsSync(), isFalse, reason: 'Old Documents WAL must never be copied to newer target DB');

      // Documents files must be deleted
      expect(docUserDb.existsSync(), isFalse);
      expect(docUserWal.existsSync(), isFalse);
    });

    test('Mobile migration: migrates Documents DBs to Support directory when on mobile', () async {
      DatabasePathHelper.overrideIsDesktop = false;

      final docUserDb = File(p.join(mockDocumentsDir.path, 'user_data.sqlite'))
        ..writeAsStringSync('MOBILE_USER_DATA');
      final docPokedexDb = File(p.join(mockDocumentsDir.path, 'pokedex.sqlite'))
        ..writeAsStringSync('MOBILE_POKEDEX_DATA');

      await DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();

      final mobileTargetDir = p.join(mockSupportDir.path, 'database');
      final targetUserDb = File(p.join(mobileTargetDir, 'user_data.sqlite'));
      final targetPokedexDb = File(p.join(mobileTargetDir, 'pokedex.sqlite'));

      expect(targetUserDb.existsSync(), isTrue);
      expect(targetUserDb.readAsStringSync(), equals('MOBILE_USER_DATA'));
      expect(targetPokedexDb.existsSync(), isTrue);
      expect(targetPokedexDb.readAsStringSync(), equals('MOBILE_POKEDEX_DATA'));

      expect(docUserDb.existsSync(), isFalse);
      expect(docPokedexDb.existsSync(), isFalse);
    });
  });

  group('DatabasePathHelper Test Temp Cleanup & Bundled Asset Resolution', () {
    test('cleanupStaleTestDirectories deletes stale proc_* dirs and keeps recent ones', () {
      final baseDir = Directory(p.join(tempRoot.path, 'pkscope_test_dbs'))..createSync(recursive: true);
      final staleDir = Directory(p.join(baseDir.path, 'proc_1001'))..createSync();
      final staleFile = File(p.join(staleDir.path, 'pokedex.sqlite'))..writeAsStringSync('old');
      final freshDir = Directory(p.join(baseDir.path, 'proc_1002'))..createSync();
      final freshFile = File(p.join(freshDir.path, 'pokedex.sqlite'))..writeAsStringSync('new');

      final now = DateTime.now();
      final refNow = now.add(const Duration(hours: 2));
      staleFile.setLastModifiedSync(now);
      freshFile.setLastModifiedSync(refNow.subtract(const Duration(minutes: 10)));

      final deleted = DatabasePathHelper.cleanupStaleTestDirectories(
        baseDir: baseDir,
        maxAge: const Duration(hours: 1),
        now: refNow,
        currentPid: 999999,
      );

      expect(deleted, equals(1));
      expect(staleDir.existsSync(), isFalse);
      expect(freshDir.existsSync(), isTrue);
    });

    test('cleanupStaleTestDirectories never deletes current process proc_<pid> directory', () {
      final baseDir = Directory(p.join(tempRoot.path, 'pkscope_test_dbs'))..createSync(recursive: true);
      const ownPid = 424242;
      final ownDir = Directory(p.join(baseDir.path, 'proc_$ownPid'))..createSync();
      final ownFile = File(p.join(ownDir.path, 'user_data.sqlite'))..writeAsStringSync('active');

      final futureNow = DateTime.now().add(const Duration(hours: 5));
      ownFile.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 2)));

      final deleted = DatabasePathHelper.cleanupStaleTestDirectories(
        baseDir: baseDir,
        maxAge: const Duration(hours: 1),
        now: futureNow,
        currentPid: ownPid,
      );

      expect(deleted, equals(0));
      expect(ownDir.existsSync(), isTrue);
    });

    test('cleanupStaleTestDirectories ignores non-proc_* directories and regular files', () {
      final baseDir = Directory(p.join(tempRoot.path, 'pkscope_test_dbs'))..createSync(recursive: true);
      final otherDir = Directory(p.join(baseDir.path, 'shared_cache'))..createSync();
      final otherFile = File(p.join(baseDir.path, 'notes.txt'))..writeAsStringSync('keep');

      final futureNow = DateTime.now().add(const Duration(hours: 5));

      final deleted = DatabasePathHelper.cleanupStaleTestDirectories(
        baseDir: baseDir,
        maxAge: const Duration(hours: 1),
        now: futureNow,
        currentPid: 999999,
      );

      expect(deleted, equals(0));
      expect(otherDir.existsSync(), isTrue);
      expect(otherFile.existsSync(), isTrue);
    });

    test('cleanupStaleTestDirectories preserves proc_* dir when a child file was recently modified', () {
      final baseDir = Directory(p.join(tempRoot.path, 'pkscope_test_dbs'))..createSync(recursive: true);
      final activeDir = Directory(p.join(baseDir.path, 'proc_99999'))..createSync();
      final activeFile = File(p.join(activeDir.path, 'user_data.sqlite'))..writeAsStringSync('writing');

      final now = DateTime.now();
      // Child file is 5 minutes old while directory itself was created at ~now - 2h relative to fake referenceNow
      final refNow = now.add(const Duration(hours: 2));
      activeFile.setLastModifiedSync(refNow.subtract(const Duration(minutes: 5)));

      final deleted = DatabasePathHelper.cleanupStaleTestDirectories(
        baseDir: baseDir,
        maxAge: const Duration(hours: 1),
        now: refNow,
        currentPid: 111111,
      );

      expect(deleted, equals(0));
      expect(activeDir.existsSync(), isTrue);
    });

    test('cleanupStaleTestDirectories returns 0 when baseDir does not exist', () {
      final missingDir = Directory(p.join(tempRoot.path, 'does_not_exist'));
      final deleted = DatabasePathHelper.cleanupStaleTestDirectories(
        baseDir: missingDir,
        maxAge: const Duration(hours: 1),
        currentPid: 999999,
      );
      expect(deleted, equals(0));
    });

    test('resolveBundledAssetDatabasePath finds asset from root and nested subdir, else null', () {
      final workspaceRoot = Directory(p.join(tempRoot.path, 'ws'))..createSync(recursive: true);
      File(p.join(workspaceRoot.path, 'pubspec.yaml')).writeAsStringSync('name: pkscope\n');
      final assetsDbDir = Directory(p.join(workspaceRoot.path, 'assets', 'db'))..createSync(recursive: true);
      final assetDb = File(p.join(assetsDbDir.path, 'pokedex.sqlite'))..writeAsStringSync('sqlite');
      final nestedDir = Directory(p.join(workspaceRoot.path, 'a', 'b'))..createSync(recursive: true);

      expect(
        DatabasePathHelper.resolveBundledAssetDatabasePath(
          'pokedex.sqlite',
          currentDirectory: workspaceRoot,
        ),
        equals(assetDb.path),
      );
      expect(
        DatabasePathHelper.resolveBundledAssetDatabasePath(
          'pokedex.sqlite',
          currentDirectory: nestedDir,
        ),
        equals(assetDb.path),
      );

      final emptyDir = Directory(p.join(tempRoot.path, 'empty'))..createSync(recursive: true);
      expect(
        DatabasePathHelper.resolveBundledAssetDatabasePath(
          'pokedex.sqlite',
          currentDirectory: emptyDir,
        ),
        isNull,
      );
    });
  });

  group('cleanupCurrentTestDirectory', () {
    test('removes only proc_<currentPid> and leaves sibling proc_* intact', () {
      final baseDir = Directory(p.join(tempRoot.path, 'pkscope_test_dbs'))..createSync(recursive: true);
      final ownDir = Directory(p.join(baseDir.path, 'proc_1234'))..createSync();
      File(p.join(ownDir.path, 'user_data.sqlite')).writeAsStringSync('own');
      final otherDir = Directory(p.join(baseDir.path, 'proc_5678'))..createSync();
      File(p.join(otherDir.path, 'user_data.sqlite')).writeAsStringSync('other');

      final deleted = DatabasePathHelper.cleanupCurrentTestDirectory(
        baseDir: baseDir,
        currentPid: 1234,
      );

      expect(deleted, isTrue);
      expect(ownDir.existsSync(), isFalse);
      expect(otherDir.existsSync(), isTrue);
      expect(baseDir.existsSync(), isTrue);
    });

    test('removes parent baseDir when proc_<currentPid> was the last entry', () {
      final baseDir = Directory(p.join(tempRoot.path, 'pkscope_test_dbs'))..createSync(recursive: true);
      final ownDir = Directory(p.join(baseDir.path, 'proc_1234'))..createSync();
      File(p.join(ownDir.path, 'user_data.sqlite')).writeAsStringSync('own');

      final deleted = DatabasePathHelper.cleanupCurrentTestDirectory(
        baseDir: baseDir,
        currentPid: 1234,
      );

      expect(deleted, isTrue);
      expect(ownDir.existsSync(), isFalse);
      expect(baseDir.existsSync(), isFalse);
    });

    test('returns false safely when proc_<currentPid> or baseDir does not exist', () {
      final missingBase = Directory(p.join(tempRoot.path, 'missing_base'));
      expect(
        DatabasePathHelper.cleanupCurrentTestDirectory(
          baseDir: missingBase,
          currentPid: 1234,
        ),
        isFalse,
      );

      final emptyBase = Directory(p.join(tempRoot.path, 'empty_base'))..createSync(recursive: true);
      expect(
        DatabasePathHelper.cleanupCurrentTestDirectory(
          baseDir: emptyBase,
          currentPid: 1234,
        ),
        isFalse,
      );
    });

    test('returns false safely on web when baseDir is omitted', () {
      expect(
        DatabasePathHelper.cleanupCurrentTestDirectory(isWebOverride: true),
        isFalse,
      );
    });
  });
}
