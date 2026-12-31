import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';

class MockDatabaseService extends Mock implements DatabaseService {}
class MockGoogleDriveSyncService extends Mock implements GoogleDriveSyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDatabaseService mockDb;
  late MockGoogleDriveSyncService mockSyncService;
  late GoogleDriveSyncCoordinator coordinator;
  late List<String> reloadCallLog;

  setUp(() {
    mockDb = MockDatabaseService();
    mockSyncService = MockGoogleDriveSyncService();
    reloadCallLog = [];

    when(() => mockSyncService.isSignedIn).thenReturn(true);
    when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) async => true);
    when(() => mockSyncService.lastUploadedModifiedTime)
        .thenReturn(DateTime.utc(2026, 1, 1));
    when(() => mockSyncService.downloadBackup()).thenAnswer((_) async => {'format_version': 2});
    when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer((_) async => null);
    when(() => mockDb.exportCloudSyncData()).thenAnswer((_) async => {'format_version': 2});
    when(() => mockDb.mergeCloudSyncData(any())).thenAnswer((_) async {});
  });

  tearDown(() {
    coordinator.dispose();
  });

  group('GoogleDriveSyncCoordinator Isolated Tests (TDD)', () {
    test('Debouncer: triggerAutoUpload coalesces rapid requests into single upload', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {
          reloadCallLog.add('reloaded');
        },
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 60),
      );

      expect(coordinator.hasPendingChanges, isFalse);

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);

      // Trigger multiple times rapidly
      coordinator.triggerAutoUpload();
      coordinator.triggerAutoUpload();

      // Immediately, uploadBackup should not have been called yet
      verifyNever(() => mockSyncService.uploadBackup(any()));

      // Wait past debouncer duration
      await Future.delayed(const Duration(milliseconds: 100));

      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Lifecycle Flush: AppLifecycleState.paused immediately flushes pending changes', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10), // long timer
      );

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);
      verifyNever(() => mockSyncService.uploadBackup(any()));

      // Pause triggers immediate flush
      coordinator.handleAppLifecycleState(AppLifecycleState.paused);

      // Allow flush microtask/async to execute
      await Future.delayed(const Duration(milliseconds: 20));

      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Hook sequence: executes beforeUpload, beforeMerge, and cloudDataMerged in exact order', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {
          reloadCallLog.add('reload');
        },
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 10),
      );

      final List<String> hookLog = [];

      coordinator.registerBeforeUploadHook(() async {
        hookLog.add('beforeUpload');
      });
      coordinator.registerBeforeMergeHook(() async {
        hookLog.add('beforeMerge');
      });
      coordinator.registerCloudDataMergedHook(() async {
        hookLog.add('cloudDataMerged');
      });

      // 1. Test Upload Hook
      await coordinator.executeSilentUpload();
      expect(hookLog, equals(['beforeUpload']));

      // 2. Test Merge Hooks
      await coordinator.mergeCloudData(
        {'format_version': 2},
        isLocalEmpty: false,
        onMergeLegacyFormat: (_) async {},
      );

      expect(hookLog, equals(['beforeUpload', 'beforeMerge', 'cloudDataMerged']));
      expect(reloadCallLog, equals(['reload']));
    });

    test('checkForRemoteUpdates downloads and merges when remote timestamp is newer', () async {
      final now = DateTime.now().toUtc();
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer((_) async => now);

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {
          reloadCallLog.add('reloaded');
        },
        syncService: mockSyncService,
        startDownloadTimer: false,
      );

      await coordinator.checkForRemoteUpdates();

      verify(() => mockSyncService.downloadBackup()).called(1);
      verify(() => mockDb.mergeCloudSyncData(any())).called(1);
      expect(reloadCallLog, contains('reloaded'));
      expect(coordinator.lastSyncTime, isNotNull);
    });

    test('autoHuntDebouncerDuration defaults to 45 seconds', () {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
      );

      expect(coordinator.debouncerDuration, equals(const Duration(seconds: 3)));
      expect(
        coordinator.autoHuntDebouncerDuration,
        equals(const Duration(seconds: 45)),
      );
    });

    test('Deadline priority: long delay does not push back earlier short deadline', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 60),
        autoHuntDebouncerDuration: const Duration(milliseconds: 260),
      );

      coordinator.triggerAutoUpload(); // 60ms deadline
      coordinator.triggerAutoUpload(
        delay: coordinator.autoHuntDebouncerDuration,
      ); // must NOT extend to 260ms

      await Future.delayed(const Duration(milliseconds: 110));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Deadline priority: short delay shortens an active long auto-hunt timer', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 60),
        autoHuntDebouncerDuration: const Duration(milliseconds: 300),
      );

      coordinator.triggerAutoUpload(
        delay: coordinator.autoHuntDebouncerDuration,
      ); // 300ms deadline
      await Future.delayed(const Duration(milliseconds: 20));
      verifyNever(() => mockSyncService.uploadBackup(any()));

      coordinator.triggerAutoUpload(); // shortens to 60ms
      await Future.delayed(const Duration(milliseconds: 110));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('triggerAutoUpload with Duration.zero flushes immediately', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
        autoHuntDebouncerDuration: const Duration(seconds: 45),
      );

      coordinator.triggerAutoUpload(delay: const Duration(seconds: 45));
      coordinator.triggerAutoUpload(delay: Duration.zero);

      await Future.delayed(const Duration(milliseconds: 30));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Re-queue: changes arriving while _isSyncing reschedule with shortest delay', () async {
      final firstUploadCompleter = Completer<bool>();
      var uploadCallCount = 0;
      when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) {
        uploadCallCount++;
        if (uploadCallCount == 1) return firstUploadCompleter.future;
        return Future.value(true);
      });

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 50),
        autoHuntDebouncerDuration: const Duration(milliseconds: 300),
      );

      final firstUploadFuture = coordinator.executeSilentUpload();
      await Future.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isSyncing, isTrue);

      // Long request followed by short request while upload is in flight
      coordinator.triggerAutoUpload(
        delay: coordinator.autoHuntDebouncerDuration,
      );
      coordinator.triggerAutoUpload(); // 50ms wins

      firstUploadCompleter.complete(true);
      await firstUploadFuture;

      expect(uploadCallCount, equals(1));
      expect(coordinator.hasPendingChanges, isTrue);

      // Should fire after ~50ms, not wait 300ms
      await Future.delayed(const Duration(milliseconds: 100));
      expect(uploadCallCount, equals(2));
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Lifecycle Flush: inactive and hidden also flush when hasPendingChanges is true', () async {
      for (final state in [
        AppLifecycleState.paused,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        clearInteractions(mockSyncService);
        coordinator = GoogleDriveSyncCoordinator(
          db: mockDb,
          onReloadRequired: () async {},
          syncService: mockSyncService,
          startDownloadTimer: false,
          debouncerDuration: const Duration(seconds: 10),
        );

        coordinator.triggerAutoUpload();
        expect(coordinator.hasPendingChanges, isTrue);

        coordinator.handleAppLifecycleState(state);
        await Future.delayed(const Duration(milliseconds: 30));

        verify(() => mockSyncService.uploadBackup(any())).called(1);
        expect(coordinator.hasPendingChanges, isFalse);
        coordinator.dispose();
      }
    });

    test('Lifecycle Flush while _isSyncing queues immediate follow-up upload', () async {
      final firstUploadCompleter = Completer<bool>();
      var uploadCallCount = 0;
      when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) {
        uploadCallCount++;
        if (uploadCallCount == 1) return firstUploadCompleter.future;
        return Future.value(true);
      });

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
      );

      final firstUploadFuture = coordinator.executeSilentUpload();
      await Future.delayed(const Duration(milliseconds: 10));
      coordinator.triggerAutoUpload(delay: const Duration(seconds: 45));
      coordinator.handleAppLifecycleState(AppLifecycleState.hidden);

      firstUploadCompleter.complete(true);
      await firstUploadFuture;
      await Future.delayed(const Duration(milliseconds: 30));

      expect(uploadCallCount, equals(2));
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Lifecycle Flush: sequential inactive -> hidden -> paused triggers only 1 upload', () async {
      final firstUploadCompleter = Completer<bool>();
      var uploadCallCount = 0;
      when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) {
        uploadCallCount++;
        if (uploadCallCount == 1) return firstUploadCompleter.future;
        return Future.value(true);
      });

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
      );

      coordinator.triggerAutoUpload();
      coordinator.handleAppLifecycleState(AppLifecycleState.inactive);
      await Future.delayed(const Duration(milliseconds: 10));
      coordinator.handleAppLifecycleState(AppLifecycleState.hidden);
      coordinator.handleAppLifecycleState(AppLifecycleState.paused);

      firstUploadCompleter.complete(true);
      await Future.delayed(const Duration(milliseconds: 30));

      expect(uploadCallCount, equals(1));
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('executeSilentUpload while already syncing without new changes does not requeue duplicate upload', () async {
      final firstUploadCompleter = Completer<bool>();
      var uploadCallCount = 0;
      when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) {
        uploadCallCount++;
        if (uploadCallCount == 1) return firstUploadCompleter.future;
        return Future.value(true);
      });

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
      );

      coordinator.triggerAutoUpload();
      final firstUploadFuture = coordinator.executeSilentUpload();
      await Future.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isSyncing, isTrue);

      await coordinator.executeSilentUpload();

      firstUploadCompleter.complete(true);
      await firstUploadFuture;
      await Future.delayed(const Duration(milliseconds: 30));

      expect(uploadCallCount, equals(1));
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Trailing debounce: rapid manual triggerAutoUpload calls reset short debounce and coalesce into 1 upload', () async {
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 80),
      );

      coordinator.triggerAutoUpload();
      await Future.delayed(const Duration(milliseconds: 45));
      coordinator.triggerAutoUpload();
      await Future.delayed(const Duration(milliseconds: 45));
      verifyNever(() => mockSyncService.uploadBackup(any()));

      await Future.delayed(const Duration(milliseconds: 60));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Re-queue: changes arriving during checkForRemoteUpdates still trigger follow-up upload', () async {
      final downloadCompleter = Completer<Map<String, dynamic>?>();
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 1)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) => downloadCompleter.future);
      when(() => mockDb.mergeCloudSyncData(any())).thenAnswer((_) async {});

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 50),
      );

      final checkFuture = coordinator.checkForRemoteUpdates();
      await Future.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isSyncing, isTrue);

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);

      downloadCompleter.complete({'format_version': 2});
      await checkFuture;

      await Future.delayed(const Duration(milliseconds: 100));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('Lifecycle Flush during checkForRemoteUpdates preserves previously debounced upload', () async {
      final downloadCompleter = Completer<Map<String, dynamic>?>();
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 1)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) => downloadCompleter.future);
      when(() => mockDb.mergeCloudSyncData(any())).thenAnswer((_) async {});

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
      );

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);

      final checkFuture = coordinator.checkForRemoteUpdates();
      await Future.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isSyncing, isTrue);

      coordinator.handleAppLifecycleState(AppLifecycleState.paused);

      downloadCompleter.complete({'format_version': 2});
      await checkFuture;

      await Future.delayed(const Duration(milliseconds: 30));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('executeSilentUpload during checkForRemoteUpdates preserves previously debounced upload', () async {
      final downloadCompleter = Completer<Map<String, dynamic>?>();
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 1)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) => downloadCompleter.future);
      when(() => mockDb.mergeCloudSyncData(any())).thenAnswer((_) async {});

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
      );

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);

      final checkFuture = coordinator.checkForRemoteUpdates();
      await Future.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isSyncing, isTrue);

      await coordinator.executeSilentUpload();

      downloadCompleter.complete({'format_version': 2});
      await checkFuture;

      await Future.delayed(const Duration(milliseconds: 30));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });
  });

  group('Issue #107 Sync Race & Auto-Sync Gate Tests (TDD)', () {
    test('mutationRevision: mutation arriving during upload keeps hasPendingChanges true and triggers follow-up upload', () async {
      final firstUploadCompleter = Completer<bool>();
      var uploadCallCount = 0;
      when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) {
        uploadCallCount++;
        if (uploadCallCount == 1) return firstUploadCompleter.future;
        return Future.value(true);
      });

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 40),
      );

      final uploadFuture = coordinator.executeSilentUpload();
      await Future.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isSyncing, isTrue);

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);

      firstUploadCompleter.complete(true);
      await uploadFuture;

      expect(uploadCallCount, equals(1));
      expect(coordinator.hasPendingChanges, isTrue);

      await Future.delayed(const Duration(milliseconds: 90));
      expect(uploadCallCount, equals(2));
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('mergeCloudData upgrades legacy v1 backup even when called inside checkForRemoteUpdates (_isSyncing == true)', () async {
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 1)),
      );
      when(() => mockSyncService.downloadBackup()).thenAnswer(
        (_) async => {
          'dexes': [],
          'folders': [],
          'structure': {'root': []},
        },
      );

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
      );

      await coordinator.checkForRemoteUpdates();

      verify(() => mockSyncService.uploadBackup(any())).called(1);
    });

    test('checkForRemoteUpdates sets isSyncing BEFORE getRemoteModifiedTime completes and serializes concurrent calls', () async {
      final remoteTimeCompleter = Completer<DateTime?>();
      var metadataCalls = 0;
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer((_) {
        metadataCalls++;
        return remoteTimeCompleter.future;
      });

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 30),
      );

      final firstPoll = coordinator.checkForRemoteUpdates();
      await Future.delayed(const Duration(milliseconds: 5));

      expect(coordinator.isSyncing, isTrue);

      // Concurrent poll must be ignored
      await coordinator.checkForRemoteUpdates();
      expect(metadataCalls, equals(1));

      // Concurrent silent upload with pending changes must NOT overlap getRemoteModifiedTime
      coordinator.triggerAutoUpload();
      await coordinator.executeSilentUpload();
      verifyNever(() => mockSyncService.uploadBackup(any()));

      remoteTimeCompleter.complete(null);
      await firstPoll;

      // Pending change must be requeued and flushed after poll finishes
      await Future.delayed(const Duration(milliseconds: 40));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('autoSyncEnabled == false blocks triggerAutoUpload, checkForRemoteUpdates, performStartupSync, and lifecycle sync', () async {
      var autoSync = false;
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(milliseconds: 30),
        isAutoSyncEnabled: () => autoSync,
      );

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isFalse);
      await Future.delayed(const Duration(milliseconds: 60));
      verifyNever(() => mockSyncService.uploadBackup(any()));

      await coordinator.checkForRemoteUpdates();
      await coordinator.performStartupSync();
      coordinator.handleAppLifecycleState(AppLifecycleState.resumed);
      coordinator.handleAppLifecycleState(AppLifecycleState.paused);
      await Future.delayed(const Duration(milliseconds: 40));

      verifyNever(() => mockSyncService.getRemoteModifiedTime());
      verifyNever(() => mockSyncService.uploadBackup(any()));

      // Once enabled, auto-sync resumes normally
      autoSync = true;
      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);
      await Future.delayed(const Duration(milliseconds: 60));
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('performStartupSync uploads initial backup when remoteTime is null', () async {
      when(() => mockSyncService.getRemoteModifiedTime())
          .thenAnswer((_) async => null);

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        isAutoSyncEnabled: () => true,
      );

      await coordinator.performStartupSync();

      verify(() => mockSyncService.getRemoteModifiedTime()).called(1);
      verifyNever(() => mockSyncService.downloadBackup());
      verify(() => mockSyncService.uploadBackup(any())).called(1);
    });

    test('performStartupSync downloads & merges without uploading when remote is newer and no local pending changes', () async {
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) async => {'format_version': 2});

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        isAutoSyncEnabled: () => true,
      );

      await coordinator.performStartupSync();

      verify(() => mockSyncService.getRemoteModifiedTime()).called(1);
      verify(() => mockSyncService.downloadBackup()).called(1);
      verify(() => mockDb.mergeCloudSyncData(any())).called(1);
      verifyNever(() => mockSyncService.uploadBackup(any()));
    });

    test('performStartupSync downloads & merges AND uploads when remote is newer and local has pending changes', () async {
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) async => {'format_version': 2});

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        debouncerDuration: const Duration(seconds: 10),
        isAutoSyncEnabled: () => true,
      );

      coordinator.triggerAutoUpload();
      expect(coordinator.hasPendingChanges, isTrue);

      await coordinator.performStartupSync();

      verify(() => mockSyncService.getRemoteModifiedTime()).called(1);
      verify(() => mockSyncService.downloadBackup()).called(1);
      verify(() => mockDb.mergeCloudSyncData(any())).called(1);
      verify(() => mockSyncService.uploadBackup(any())).called(1);
      expect(coordinator.hasPendingChanges, isFalse);
    });

    test('performStartupSync invokes legacyFormatMerger and does NOT overwrite when local DB is empty and remote is legacy v1', () async {
      final legacyPayload = <String, dynamic>{
        'dexes': [
          {'id': 'legacy_1', 'title': 'Old Dex'},
        ],
        'folders': [],
        'structure': {'root': ['legacy_1']},
      };
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) async => legacyPayload);

      Map<String, dynamic>? mergedLegacy;
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        isAutoSyncEnabled: () => true,
        isLocalEmptyResolver: () => true,
        legacyFormatMerger: (data) async {
          mergedLegacy = data;
        },
      );

      await coordinator.performStartupSync();

      expect(mergedLegacy, equals(legacyPayload));
      verifyNever(() => mockSyncService.uploadBackup(any()));
      verifyNever(() => mockDb.mergeCloudSyncData(any()));
    });

    test('performStartupSync blocks legacy v1 and uploads v2 when local DB is non-empty', () async {
      final legacyPayload = <String, dynamic>{
        'dexes': [
          {'id': 'legacy_1', 'title': 'Old Dex'},
        ],
        'folders': [],
        'structure': {'root': ['legacy_1']},
      };
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) async => legacyPayload);

      var legacyMergerCalled = false;
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        isAutoSyncEnabled: () => true,
        isLocalEmptyResolver: () => false,
        legacyFormatMerger: (_) async {
          legacyMergerCalled = true;
        },
      );

      await coordinator.performStartupSync();

      expect(legacyMergerCalled, isFalse);
      verify(() => mockSyncService.uploadBackup(any())).called(1);
    });

    test('checkForRemoteUpdates invokes legacyFormatMerger and does NOT overwrite when local DB is empty and remote is legacy v1', () async {
      final legacyPayload = <String, dynamic>{
        'dexes': [
          {'id': 'legacy_2', 'title': 'Old Dex 2'},
        ],
        'folders': [],
        'structure': {'root': ['legacy_2']},
      };
      when(() => mockSyncService.getRemoteModifiedTime()).thenAnswer(
        (_) async => DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) async => legacyPayload);

      Map<String, dynamic>? mergedLegacy;
      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        onReloadRequired: () async {},
        syncService: mockSyncService,
        startDownloadTimer: false,
        isAutoSyncEnabled: () => true,
        isLocalEmptyResolver: () => true,
        legacyFormatMerger: (data) async {
          mergedLegacy = data;
        },
      );

      await coordinator.checkForRemoteUpdates();

      expect(mergedLegacy, equals(legacyPayload));
      verifyNever(() => mockSyncService.uploadBackup(any()));
      verifyNever(() => mockDb.mergeCloudSyncData(any()));
    });
  });
}
