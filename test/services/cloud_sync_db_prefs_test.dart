import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockDatabaseService extends Mock implements DatabaseService {}

class MockGoogleDriveSyncService extends Mock
    implements GoogleDriveSyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late MockDatabaseService mockDb;
  late MockGoogleDriveSyncService mockSyncService;
  late DatabaseUpdateService updateService;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pv_cloud_prefs_');
    mockDb = MockDatabaseService();
    mockSyncService = MockGoogleDriveSyncService();
    updateService = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      databaseFactory: databaseFactoryFfi,
    );

    when(() => mockSyncService.isSignedIn).thenReturn(true);
    when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) async => true);
    when(() => mockSyncService.lastUploadedModifiedTime)
        .thenReturn(DateTime.utc(2026, 1, 1));
    when(() => mockSyncService.getRemoteModifiedTime())
        .thenAnswer((_) async => null);
    when(() => mockDb.exportCloudSyncData()).thenAnswer(
      (_) async => {
        'format_version': 2,
        'user_dexes': <dynamic>[],
        'folders': <dynamic>[],
        'folder_structure': <dynamic>[],
        'user_pokemon': <dynamic>[],
        'shiny_hunts': <dynamic>[],
      },
    );
    when(() => mockDb.mergeCloudSyncData(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('executeSilentUpload exports db_update_prefs alongside user data', () async {
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.11.28',
        autoUpdateEnabled: false,
        pinnedVersion: '2026.11.28',
        prefsUpdatedAtMs: 5000,
      ),
    );

    Map<String, dynamic>? capturedPayload;
    when(() => mockSyncService.uploadBackup(any())).thenAnswer((inv) async {
      capturedPayload = inv.positionalArguments.first as Map<String, dynamic>;
      return true;
    });

    final coordinator = GoogleDriveSyncCoordinator(
      db: mockDb,
      onReloadRequired: () async {},
      syncService: mockSyncService,
      startDownloadTimer: false,
      dbUpdateServiceResolver: () async => updateService,
    );

    await coordinator.executeSilentUpload();
    coordinator.dispose();

    expect(capturedPayload, isNotNull);
    expect(capturedPayload!['db_update_prefs'], isA<Map<String, dynamic>>());
    final prefs = capturedPayload!['db_update_prefs'] as Map<String, dynamic>;
    expect(prefs['auto_update_enabled'], isFalse);
    expect(prefs['pinned_version'], '2026.11.28');
    expect(prefs['updated_at'], 5000);
  });

  test('mergeCloudData applies newer db_update_prefs via Last-Write-Wins and ignores legacy payloads without it', () async {
    await updateService.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.12.05',
        autoUpdateEnabled: true,
        pinnedVersion: null,
        prefsUpdatedAtMs: 1000,
      ),
    );

    final coordinator = GoogleDriveSyncCoordinator(
      db: mockDb,
      onReloadRequired: () async {},
      syncService: mockSyncService,
      startDownloadTimer: false,
      dbUpdateServiceResolver: () async => updateService,
    );

    // 1. Legacy cloud payload without db_update_prefs must succeed cleanly
    await coordinator.mergeCloudData(
      {'format_version': 2},
      isLocalEmpty: false,
    );
    var state = await updateService.loadLocalState();
    expect(state.autoUpdateEnabled, isTrue);
    expect(state.pinnedVersion, isNull);

    // 2. Newer remote db_update_prefs updates local state
    await coordinator.mergeCloudData(
      {
        'format_version': 2,
        'db_update_prefs': {
          'auto_update_enabled': false,
          'pinned_version': '2026.11.28',
          'updated_at': 9000,
        },
      },
      isLocalEmpty: false,
    );
    coordinator.dispose();

    state = await updateService.loadLocalState();
    expect(state.autoUpdateEnabled, isFalse);
    expect(state.pinnedVersion, '2026.11.28');
    expect(state.prefsUpdatedAtMs, 9000);
  });

  group('GoogleDriveSyncService.mergeForUpload with db_update_prefs', () {
    test('merges db_update_prefs without TypeError when remote backup exists and respects LWW', () {
      final localNewer = <String, dynamic>{
        'format_version': 2,
        'user_dexes': <dynamic>[],
        'folders': <dynamic>[],
        'folder_structure': <dynamic>[],
        'user_pokemon': <dynamic>[],
        'shiny_hunts': <dynamic>[],
        'db_update_prefs': {
          'auto_update_enabled': false,
          'pinned_version': '2026.11.28',
          'updated_at': 5000,
        },
      };

      final remoteOlder = <String, dynamic>{
        'format_version': 2,
        'user_dexes': <dynamic>[],
        'db_update_prefs': {
          'auto_update_enabled': true,
          'pinned_version': null,
          'updated_at': 1000,
          'future_field': 'keep-me',
        },
      };

      final mergedLocalWins = GoogleDriveSyncService.mergeForUpload(
        localNewer,
        remoteOlder,
      );
      final prefs1 = mergedLocalWins['db_update_prefs'] as Map<String, dynamic>;
      expect(prefs1['auto_update_enabled'], isFalse);
      expect(prefs1['pinned_version'], '2026.11.28');
      expect(prefs1['updated_at'], 5000);
      expect(prefs1['future_field'], 'keep-me');

      final remoteNewer = <String, dynamic>{
        'format_version': 2,
        'user_dexes': <dynamic>[],
        'db_update_prefs': {
          'auto_update_enabled': true,
          'pinned_version': '2026.12.12',
          'updated_at': 9000,
        },
      };

      final mergedRemoteWins = GoogleDriveSyncService.mergeForUpload(
        localNewer,
        remoteNewer,
      );
      final prefs2 = mergedRemoteWins['db_update_prefs'] as Map<String, dynamic>;
      expect(prefs2['auto_update_enabled'], isTrue);
      expect(prefs2['pinned_version'], '2026.12.12');
      expect(prefs2['updated_at'], 9000);
    });

    test('attaches local db_update_prefs cleanly onto legacy remote backup without it', () {
      final localData = <String, dynamic>{
        'format_version': 2,
        'user_dexes': <dynamic>[],
        'db_update_prefs': {
          'auto_update_enabled': false,
          'pinned_version': 'bundled',
          'updated_at': 2500,
        },
      };

      final legacyRemote = <String, dynamic>{
        'format_version': 2,
        'user_dexes': [
          {'id': 'dex1', 'updated_at': 100},
        ],
      };

      final merged = GoogleDriveSyncService.mergeForUpload(
        localData,
        legacyRemote,
      );
      expect(merged['user_dexes'], hasLength(1));
      final prefs = merged['db_update_prefs'] as Map<String, dynamic>;
      expect(prefs['auto_update_enabled'], isFalse);
      expect(prefs['pinned_version'], 'bundled');
      expect(prefs['updated_at'], 2500);
    });
  });

  test('DatabaseService.exportCloudSyncData includes db_update_prefs for manual sync callers', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final rootDir = await Directory.systemTemp.createTemp('pv_manual_sync_prefs_');
    final dbSubdir = Directory(p.join(rootDir.path, 'database'))..createSync(recursive: true);
    await File(p.join(rootDir.path, 'pubspec.yaml')).writeAsString('name: test\n');

    DatabasePathHelper.resetOverrides();
    DatabasePathHelper.overrideIsDesktop = true;
    DatabasePathHelper.overrideCurrentDirectory = rootDir;

    final userDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 13,
        onCreate: DatabaseMigrator.createUserDataTables,
      ),
    );
    DatabaseService.setUserDatabaseForTesting(userDb);

    addTearDown(() async {
      DatabaseService.setUserDatabaseForTesting(null);
      await userDb.close();
      DatabasePathHelper.resetOverrides();
      if (await rootDir.exists()) {
        await rootDir.delete(recursive: true);
      }
    });

    final localSvc = DatabaseUpdateService(
      databaseDirectory: dbSubdir.path,
      databaseFactory: databaseFactoryFfi,
    );
    await localSvc.saveLocalState(
      const DbUpdateLocalState(
        activeVersion: '2026.12.01',
        autoUpdateEnabled: false,
        pinnedVersion: '2026.12.01',
        prefsUpdatedAtMs: 7777,
      ),
    );
    localSvc.dispose();

    final exported = await DatabaseService.instance.exportCloudSyncData();
    expect(exported['db_update_prefs'], isA<Map<String, dynamic>>());
    final prefs = exported['db_update_prefs'] as Map<String, dynamic>;
    expect(prefs['auto_update_enabled'], isFalse);
    expect(prefs['pinned_version'], '2026.12.01');
    expect(prefs['updated_at'], 7777);
  });

  test('mergeCloudData ignores malformed db_update_prefs without blocking onReloadRequired', () async {
    var reloaded = false;
    final coordinator = GoogleDriveSyncCoordinator(
      db: mockDb,
      onReloadRequired: () async {
        reloaded = true;
      },
      syncService: mockSyncService,
      startDownloadTimer: false,
      dbUpdateServiceResolver: () async => updateService,
    );

    await coordinator.mergeCloudData(
      {
        'format_version': 2,
        'user_dexes': <dynamic>[],
        'db_update_prefs': {
          'auto_update_enabled': 1,
          'updated_at': 'not-an-int',
        },
      },
      isLocalEmpty: false,
    );
    coordinator.dispose();

    expect(reloaded, isTrue);
  });

  test('GoogleDriveSyncService.uploadBackup aborts safely on transient remote fetch error instead of clobbering', () async {
    final syncService = GoogleDriveSyncService.instance;
    syncService.setAuthClientForTesting(_FailingAuthClient());
    addTearDown(() => syncService.setAuthClientForTesting(null));

    final ok = await syncService.uploadBackup({
      'format_version': 2,
      'user_dexes': <dynamic>[],
    });
    expect(ok, isFalse);
  });
}

class _FailingAuthClient extends http.BaseClient implements AuthClient {
  @override
  AccessCredentials get credentials => AccessCredentials(
        AccessToken(
          'Bearer',
          'fake-token',
          DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        null,
        const [],
      );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw const SocketException('Simulated transient network error');
  }
}
