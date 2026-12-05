import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:pokevault/services/google_drive_sync_service.dart';
import 'package:pokevault/services/sync/google_drive_sync_coordinator.dart';
import 'package:pokevault_core/pokevault_core.dart';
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
}
