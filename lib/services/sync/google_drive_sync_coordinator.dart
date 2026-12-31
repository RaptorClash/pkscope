import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:pkscope_core/models.dart' show EventInstance, EventProofMediaRef;
import 'package:shared_preferences/shared_preferences.dart';
import '../proof_media_storage_service.dart';
import 'package:flutter/widgets.dart';
import 'package:pkscope_core/pkscope_core.dart'
    show CloudSyncDao, DatabaseUpdateService;
import '../database_service.dart';
import '../google_drive_sync_service.dart';

/// Coordinates periodic background synchronization and debounced cloud backup
/// uploads to Google Drive with lifecycle management and pre/post sync hooks.
class GoogleDriveSyncCoordinator {
  final DatabaseService db;
  final GoogleDriveSyncService syncService;
  final Future<void> Function() onReloadRequired;
  final Duration debouncerDuration;
  final Duration autoHuntDebouncerDuration;
  final Duration checkInterval;
  final Future<DatabaseUpdateService?> Function()? dbUpdateServiceResolver;
  final bool Function()? isAutoSyncEnabled;
  final bool Function()? isLocalEmptyResolver;
  final Future<void> Function(Map<String, dynamic>)? legacyFormatMerger;

  Timer? _uploadDebouncer;
  DateTime? _scheduledUploadAt;
  Duration? _pendingRequeueDelay;
  Timer? _downloadTimer;
  DateTime? _lastSyncTime;
  bool _isSyncing = false;
  bool _hasPendingChanges = false;
  int _mutationRevision = 0;
  int? _activeUploadRevision;

  final List<Future<void> Function()> _beforeUploadHooks = [];
  final List<Future<void> Function()> _beforeMergeHooks = [];
  final List<Future<void> Function()> _cloudDataMergedHooks = [];

  /// Optional callbacks attached at app startup for syncing theme presets & active theme.
  Map<String, dynamic>? Function()? themePrefsExporter;
  Future<void> Function(Map<String, dynamic> remoteThemePrefs)? themePrefsMerger;

  bool get _isAutoSyncAllowed => isAutoSyncEnabled?.call() ?? true;
  bool get isSyncing => _isSyncing;
  bool get hasPendingChanges => _hasPendingChanges;
  DateTime? get lastSyncTime => _lastSyncTime;

  GoogleDriveSyncCoordinator({
    required this.db,
    required this.onReloadRequired,
    GoogleDriveSyncService? syncService,
    bool startDownloadTimer = true,
    this.debouncerDuration = const Duration(seconds: 3),
    this.autoHuntDebouncerDuration = const Duration(seconds: 45),
    this.checkInterval = const Duration(seconds: 60),
    this.dbUpdateServiceResolver,
    this.isAutoSyncEnabled,
    this.isLocalEmptyResolver,
    this.legacyFormatMerger,
  }) : syncService = syncService ?? GoogleDriveSyncService.instance {
    if (startDownloadTimer) {
      _downloadTimer = Timer.periodic(checkInterval, (_) {
        checkForRemoteUpdates();
      });
    }
  }

  void registerBeforeUploadHook(Future<void> Function() hook) {
    if (!_beforeUploadHooks.contains(hook)) {
      _beforeUploadHooks.add(hook);
    }
  }

  void unregisterBeforeUploadHook(Future<void> Function() hook) {
    _beforeUploadHooks.remove(hook);
  }

  void registerBeforeMergeHook(Future<void> Function() hook) {
    if (!_beforeMergeHooks.contains(hook)) {
      _beforeMergeHooks.add(hook);
    }
  }

  void unregisterBeforeMergeHook(Future<void> Function() hook) {
    _beforeMergeHooks.remove(hook);
  }

  void registerCloudDataMergedHook(Future<void> Function() hook) {
    if (!_cloudDataMergedHooks.contains(hook)) {
      _cloudDataMergedHooks.add(hook);
    }
  }

  void unregisterCloudDataMergedHook(Future<void> Function() hook) {
    _cloudDataMergedHooks.remove(hook);
  }

  Future<void> runBeforeUploadHooks() async {
    for (final hook in _beforeUploadHooks) {
      await hook();
    }
  }

  void triggerAutoUpload({Duration? delay}) {
    if (!syncService.isSignedIn || !_isAutoSyncAllowed) return;

    final effectiveDelay = delay ?? debouncerDuration;
    _mutationRevision++;
    _hasPendingChanges = true;

    if (_isSyncing) {
      if (_pendingRequeueDelay == null ||
          effectiveDelay < _pendingRequeueDelay!) {
        _pendingRequeueDelay = effectiveDelay;
      }
      return;
    }

    final candidateDeadline = DateTime.now().add(effectiveDelay);
    if (effectiveDelay > debouncerDuration &&
        _uploadDebouncer != null &&
        _uploadDebouncer!.isActive &&
        _scheduledUploadAt != null &&
        !_scheduledUploadAt!.isAfter(candidateDeadline)) {
      return;
    }

    _uploadDebouncer?.cancel();
    if (effectiveDelay <= Duration.zero) {
      _uploadDebouncer = null;
      _scheduledUploadAt = null;
      unawaited(executeSilentUpload());
      return;
    }

    _scheduledUploadAt = candidateDeadline;
    _uploadDebouncer = Timer(effectiveDelay, () {
      _scheduledUploadAt = null;
      executeSilentUpload();
    });
  }

  void _drainPendingRequeue() {
    final requeueDelay = _pendingRequeueDelay;
    _pendingRequeueDelay = null;
    if (requeueDelay != null && syncService.isSignedIn && _isAutoSyncAllowed) {
      triggerAutoUpload(delay: requeueDelay);
    }
  }

  /// Performs a single upload while the caller already holds `_isSyncing = true`.
  Future<bool> _uploadInternal() async {
    final targetRevision = _mutationRevision;
    _activeUploadRevision = targetRevision;
    try {
      for (final hook in _beforeUploadHooks) {
        try {
          await hook();
        } catch (e) {
          debugPrint('Error in beforeUploadHook: $e');
        }
      }
      final Map<String, dynamic> exportData = Map<String, dynamic>.from(
        await db.exportCloudSyncData(),
      );
      if (dbUpdateServiceResolver != null ||
          !exportData.containsKey('db_update_prefs')) {
        await _attachDbUpdatePrefs(exportData);
      }
      final themePrefs = themePrefsExporter?.call();
      if (themePrefs != null) {
        exportData['theme_prefs'] = themePrefs;
      }
      final bool success = await syncService.uploadBackup(exportData);

      if (success) {
        debugPrint("Lautloser Upload erfolgreich.");
        final serverTime =
            syncService.lastUploadedModifiedTime ??
            await syncService.getRemoteModifiedTime();
        if (serverTime != null) {
          _lastSyncTime = serverTime.toUtc();
        }
        if (_mutationRevision == targetRevision &&
            _pendingRequeueDelay == null) {
          _hasPendingChanges = false;
        } else if (_mutationRevision > targetRevision &&
            _pendingRequeueDelay == null) {
          _pendingRequeueDelay = debouncerDuration;
        }
        await _syncProofMediaBestEffort(exportData);
      }
      return success;
    } finally {
      _activeUploadRevision = null;
    }
  }

  Future<void> executeSilentUpload({bool bypassAutoSyncGate = false}) async {
    if (!syncService.isSignedIn) return;
    if (!bypassAutoSyncGate && !_isAutoSyncAllowed) return;
    if (_isSyncing) {
      final hadActiveDebouncer = _uploadDebouncer?.isActive ?? false;
      if (hadActiveDebouncer) {
        _uploadDebouncer?.cancel();
        _uploadDebouncer = null;
        _scheduledUploadAt = null;
      }
      final hasNewerMutation =
          _activeUploadRevision != null &&
          _mutationRevision > _activeUploadRevision!;
      if (_pendingRequeueDelay != null ||
          hadActiveDebouncer ||
          hasNewerMutation) {
        _pendingRequeueDelay = Duration.zero;
      }
      return;
    }

    _uploadDebouncer?.cancel();
    _uploadDebouncer = null;
    _scheduledUploadAt = null;
    _pendingRequeueDelay = null;
    _isSyncing = true;
    try {
      await _uploadInternal();
    } finally {
      _isSyncing = false;
      _drainPendingRequeue();
    }
  }

  Future<void> _syncProofMediaBestEffort(Map<String, dynamic> exportData) async {
    try {
      final rawInstances = exportData['event_instances'];
      if (rawInstances is! List || rawInstances.isEmpty) return;
      final refs = <EventProofMediaRef>[];
      for (final item in rawInstances.whereType<Map>()) {
        final inst = EventInstance.fromMap(Map<String, dynamic>.from(item));
        if (inst.isDeleted) continue;
        refs.addAll(inst.mediaRefs);
      }
      if (refs.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      final wifiOnly = prefs.getBool('syncProofVideosWifiOnly') ?? true;
      await syncService.syncProofMediaDelta(
        localRefs: refs,
        storageService: ProofMediaStorageService(),
        wifiOnlyVideos: wifiOnly,
      );
    } catch (e) {
      debugPrint('Proof media delta sync skipped: $e');
    }
  }

  Future<void> checkForRemoteUpdates({bool bypassAutoSyncGate = false}) async {
    if (!syncService.isSignedIn || _isSyncing) return;
    if (!bypassAutoSyncGate && !_isAutoSyncAllowed) return;

    _isSyncing = true;
    try {
      final remoteTime = await syncService.getRemoteModifiedTime();
      if (remoteTime == null) return;

      if (_lastSyncTime == null || remoteTime.isAfter(_lastSyncTime!)) {
        debugPrint("Neue Daten in der Cloud gefunden! Lade herunter...");
        final cloudData = await syncService.downloadBackup();
        if (cloudData != null) {
          await mergeCloudData(
            cloudData,
            isLocalEmpty: isLocalEmptyResolver?.call() ?? false,
            onMergeLegacyFormat: legacyFormatMerger,
          );
          _lastSyncTime = remoteTime.toUtc();
        }
      }
    } finally {
      _isSyncing = false;
      _drainPendingRequeue();
    }
  }

  /// Performs a coordinated startup sync: checks remote timestamp, merges newer
  /// remote data, and uploads only if no remote backup exists or local changes
  /// are pending.
  Future<void> performStartupSync() async {
    if (!syncService.isSignedIn || !_isAutoSyncAllowed || _isSyncing) return;

    _isSyncing = true;
    try {
      final remoteTime = await syncService.getRemoteModifiedTime();
      if (remoteTime == null) {
        await _uploadInternal();
        return;
      }

      if (_lastSyncTime == null || remoteTime.isAfter(_lastSyncTime!)) {
        debugPrint("Neue Daten in der Cloud gefunden! Lade herunter...");
        final cloudData = await syncService.downloadBackup();
        if (cloudData != null) {
          await mergeCloudData(
            cloudData,
            isLocalEmpty: isLocalEmptyResolver?.call() ?? false,
            onMergeLegacyFormat: legacyFormatMerger,
          );
          _lastSyncTime = remoteTime.toUtc();
        }
      }

      if (_hasPendingChanges) {
        await _uploadInternal();
      }
    } finally {
      _isSyncing = false;
      _drainPendingRequeue();
    }
  }

  Future<void> mergeCloudData(
    Map<String, dynamic> cloudData, {
    required bool isLocalEmpty,
    Future<void> Function(Map<String, dynamic>)? onMergeLegacyFormat,
  }) async {
    try {
      for (final hook in _beforeMergeHooks) {
        try {
          await hook();
        } catch (e) {
          debugPrint('Error in beforeMergeHook: $e');
        }
      }

      final formatVersion =
          (cloudData['format_version'] as num?)?.toInt() ?? 0;
      if (cloudData.containsKey('format_version') && formatVersion >= 2) {
        await db.mergeCloudSyncData(cloudData);
        await _mergeRemoteDbUpdatePrefs(cloudData);
        if (cloudData['theme_prefs'] is Map && themePrefsMerger != null) {
          await themePrefsMerger!(
            Map<String, dynamic>.from(cloudData['theme_prefs'] as Map),
          );
        }
      } else {
        if (isLocalEmpty && onMergeLegacyFormat != null) {
          debugPrint("Lade altes Backup-Format herunter...");
          await onMergeLegacyFormat(cloudData);
        } else {
          debugPrint(
            "Veraltetes Cloud-Backup blockiert! (Verhindert Zombie-Dexe)",
          );
          if (_isSyncing) {
            await _uploadInternal();
          } else {
            await executeSilentUpload(bypassAutoSyncGate: true);
          }
        }
      }

      await onReloadRequired();

      for (final hook in _cloudDataMergedHooks) {
        try {
          await hook();
        } catch (e) {
          debugPrint('Error in cloudDataMergedHook: $e');
        }
      }
    } catch (e) {
      debugPrint("Merge Error: $e");
      rethrow;
    }
  }

  void handleAppLifecycleState(AppLifecycleState state) {
    if (!_isAutoSyncAllowed) return;
    if (state == AppLifecycleState.resumed) {
      if (_hasPendingChanges) {
        executeSilentUpload();
      } else {
        checkForRemoteUpdates();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (_hasPendingChanges) {
        final hadActiveDebouncer = _uploadDebouncer?.isActive ?? false;
        _uploadDebouncer?.cancel();
        _uploadDebouncer = null;
        _scheduledUploadAt = null;
        if (_isSyncing) {
          if (_pendingRequeueDelay != null || hadActiveDebouncer) {
            _pendingRequeueDelay = Duration.zero;
          }
        } else {
          unawaited(executeSilentUpload());
        }
      }
    }
  }

  void startAutoSyncIfEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    bool isAutoSync = prefs.getBool('autoSyncEnabled') ?? false;

    if (isAutoSync && syncService.isSignedIn) {
      await checkForRemoteUpdates();

      _downloadTimer?.cancel();
      _downloadTimer = Timer.periodic(checkInterval, (_) {
        checkForRemoteUpdates();
      });
    }
  }

  void dispose() {
    _uploadDebouncer?.cancel();
    _uploadDebouncer = null;
    _scheduledUploadAt = null;
    _pendingRequeueDelay = null;
    _downloadTimer?.cancel();
  }

  Future<({DatabaseUpdateService? service, bool owned})>
      _resolveDbUpdateService() async {
    if (kIsWeb) return (service: null, owned: false);
    try {
      if (dbUpdateServiceResolver != null) {
        return (service: await dbUpdateServiceResolver!(), owned: false);
      }
      return (service: await db.createDatabaseUpdateService(), owned: true);
    } catch (_) {
      return (service: null, owned: false);
    }
  }

  Future<void> _attachDbUpdatePrefs(Map<String, dynamic> exportData) async {
    final resolved = await _resolveDbUpdateService();
    final updateService = resolved.service;
    if (updateService == null) return;
    try {
      final local = await updateService.loadLocalState();
      exportData['db_update_prefs'] = local.toPrefs().toJson();
    } catch (e) {
      debugPrint('Failed to attach db_update_prefs: $e');
    } finally {
      if (resolved.owned) {
        updateService.dispose();
      }
    }
  }

  Future<void> _mergeRemoteDbUpdatePrefs(Map<String, dynamic> cloudData) async {
    ({DatabaseUpdateService? service, bool owned})? resolved;
    var disposeInBackground = false;
    try {
      final remotePrefs = CloudSyncDao.extractDbUpdatePrefs(cloudData);
      if (remotePrefs == null) return;
      resolved = await _resolveDbUpdateService();
      final updateService = resolved.service;
      if (updateService == null) return;

      final merged = await updateService.mergeRemotePrefs(remotePrefs);
      if (!merged.changed) return;

      // If a pin or auto-update setting changed remotely, stage the target DB in background
      disposeInBackground = resolved.owned;
      unawaited(
        updateService
            .checkAndStageInBackground()
            .then((staged) {
              if (staged) {
                db.notifyDbUpdateStateChanged();
              }
            })
            .whenComplete(() {
              if (disposeInBackground) {
                updateService.dispose();
              }
            }),
      );
    } catch (e) {
      debugPrint('Failed to merge remote db_update_prefs: $e');
    } finally {
      if (resolved != null && resolved.owned && !disposeInBackground) {
        resolved.service?.dispose();
      }
    }
  }
}
