import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:universal_io/io.dart';
import '../models/offline_image_models.dart';
import '../services/database_service.dart';
import '../services/network_connectivity_monitor.dart';
import '../services/offline_image_store.dart';
import '../services/wakelock_controller.dart';

/// Global background manager for downloading, pausing, tracking, and deleting
/// deduplicated offline Pokémon images.
class OfflineImageProvider with ChangeNotifier {
  final OfflineImageStore _store;
  final NetworkConnectivityMonitor _connectivity;
  final WakelockController _wakelock;
  final http.Client _httpClient;
  final bool Function() wifiOnlyGetter;
  final int _concurrency;
  final Future<void> Function(Duration) _retryDelay;
  final int _dbVersion;

  OfflineStorageStats _stats = OfflineStorageStats.empty;
  OfflineDownloadProgress _progress = OfflineDownloadProgress.idle;

  StreamSubscription<bool>? _wifiSub;
  bool _isOnWifi = true;
  bool _isBusyDeleting = false;
  bool _isStartingDownload = false;
  bool _disposed = false;
  bool _cancelRequested = false;
  int _deleteGeneration = 0;
  Completer<void>? _resumeCompleter;
  Future<void>? _activeDownloadFuture;

  OfflineImageProvider({
    OfflineImageStore? store,
    NetworkConnectivityMonitor? connectivityMonitor,
    WakelockController? wakelockController,
    http.Client? httpClient,
    required this.wifiOnlyGetter,
    int concurrency = 6,
    Future<void> Function(Duration)? retryDelay,
    int? dbVersion,
  })  : _store = store ?? OfflineImageStore.instance,
        _connectivity = connectivityMonitor ?? ConnectivityPlusMonitor(),
        _wakelock = wakelockController ?? const WakelockPlusController(),
        _httpClient = httpClient ?? http.Client(),
        _concurrency = concurrency < 1 ? 1 : concurrency,
        _retryDelay = retryDelay ?? ((d) => Future<void>.delayed(d)),
        _dbVersion = dbVersion ?? DatabaseService.currentAppDbVersion {
    if (!kIsWeb) {
      _wifiSub = _connectivity.onWifiOrEthernetChanged.listen(_onWifiChanged);
      unawaited(refreshStats());
    }
  }

  OfflineStorageStats get stats => _stats;
  OfflineDownloadProgress get progress => _progress;
  bool get isOnWifi => _isOnWifi;
  bool get isDeleting => _isBusyDeleting;

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  /// Refreshes exact byte & file statistics from disk.
  Future<void> refreshStats() async {
    if (kIsWeb || _disposed) return;
    await _store.initialize(dbVersion: _dbVersion);
    if (_disposed) return;
    _isOnWifi = await _connectivity.isOnWifiOrEthernet();
    if (_disposed) return;
    _stats = await _store.computeStats();
    _safeNotify();
  }

  void _onWifiChanged(bool wifi) {
    _isOnWifi = wifi;
    if (_progress.status == OfflineDownloadStatus.downloading &&
        wifiOnlyGetter() &&
        !wifi) {
      _pauseInternal(OfflineDownloadStatus.pausedNoWifi);
    } else if (_progress.status == OfflineDownloadStatus.pausedNoWifi && wifi) {
      resume();
    } else {
      _safeNotify();
    }
  }

  /// Re-evaluates active download state if user toggles the Wi-Fi-only switch.
  void notifyWifiOnlySettingChanged() {
    if (_progress.status == OfflineDownloadStatus.downloading &&
        wifiOnlyGetter() &&
        !_isOnWifi) {
      _pauseInternal(OfflineDownloadStatus.pausedNoWifi);
    } else if (_progress.status == OfflineDownloadStatus.pausedNoWifi &&
        !wifiOnlyGetter()) {
      resume();
    }
  }

  void _pauseInternal(OfflineDownloadStatus pausedStatus) {
    if (_resumeCompleter == null || _resumeCompleter!.isCompleted) {
      _resumeCompleter = Completer<void>();
    }
    _progress = _progress.copyWith(status: pausedStatus);
    unawaited(_wakelock.disable());
    _safeNotify();
  }

  /// Pauses the active download manually.
  void pause() {
    if (_progress.status != OfflineDownloadStatus.downloading) return;
    _pauseInternal(OfflineDownloadStatus.pausedByUser);
  }

  /// Resumes a paused download.
  void resume() {
    if (_progress.status != OfflineDownloadStatus.pausedByUser &&
        _progress.status != OfflineDownloadStatus.pausedNoWifi &&
        _progress.status != OfflineDownloadStatus.pausedDiskFull) {
      return;
    }
    _progress = _progress.copyWith(
      status: OfflineDownloadStatus.downloading,
      clearError: true,
    );
    unawaited(_wakelock.enable());
    final gate = _resumeCompleter;
    _resumeCompleter = null;
    if (gate != null && !gate.isCompleted) {
      gate.complete();
    }
    _safeNotify();
  }

  /// Cancels the active download while keeping all already-saved files on disk.
  void cancel() {
    if (!_progress.isActive) return;
    _cancelRequested = true;
    final gate = _resumeCompleter;
    _resumeCompleter = null;
    if (gate != null && !gate.isCompleted) {
      gate.complete();
    }
    _progress = _progress.copyWith(status: OfflineDownloadStatus.cancelled);
    unawaited(_wakelock.disable());
    _safeNotify();
  }

  /// Starts downloading missing assets from [entries] using a bounded HTTP pool.
  ///
  /// Rapid repeated calls while a download is already active are safely ignored.
  Future<void> startDownload({
    required String label,
    required List<OfflineImageEntry> entries,
  }) async {
    if (kIsWeb || _progress.isActive || _isStartingDownload || _isBusyDeleting) {
      return;
    }
    _isStartingDownload = true;
    final startDeleteGen = _deleteGeneration;
    try {
      await _store.initialize(dbVersion: _dbVersion);
      if (_isBusyDeleting || _disposed || _deleteGeneration != startDeleteGen) {
        return;
      }

      // Filter out already-local & known-404 entries up front (deduplication).
      final queue = <OfflineImageEntry>[];
      int skipped = 0;
      final seen = <String>{};
      for (final e in entries) {
        if (!seen.add(e.relativePath)) continue;
        if (_store.hasRelativePath(e.relativePath) ||
            _store.isUnavailable(e.relativePath)) {
          skipped++;
          continue;
        }
        queue.add(e);
      }

      if (queue.isEmpty) {
        _progress = OfflineDownloadProgress(
          label: label,
          skippedCount: skipped,
          status: OfflineDownloadStatus.completed,
        );
        _stats = await _store.computeStats();
        _safeNotify();
        return;
      }

      _cancelRequested = false;
      _resumeCompleter = null;
      _isOnWifi = await _connectivity.isOnWifiOrEthernet();
      if (_isBusyDeleting || _disposed || _deleteGeneration != startDeleteGen) {
        return;
      }

      final shouldStartPausedWifi = wifiOnlyGetter() && !_isOnWifi;
      _progress = OfflineDownloadProgress(
        label: label,
        totalCount: queue.length,
        skippedCount: skipped,
        status: shouldStartPausedWifi
            ? OfflineDownloadStatus.pausedNoWifi
            : OfflineDownloadStatus.downloading,
      );
      if (shouldStartPausedWifi) {
        _resumeCompleter = Completer<void>();
      } else {
        await _wakelock.enable();
      }
      _safeNotify();

      int nextIndex = 0;
      final retryQueue = <OfflineImageEntry>[];
      int completed = 0;
      int failed = 0;
      int downloadedBytes = 0;
      int fallbackCount = 0;
      int lastNotifyAt = 0;

      void maybeEmitProgress({bool force = false}) {
        final done = completed + failed;
        if (!force && done - lastNotifyAt < 5 && done != queue.length) return;
        lastNotifyAt = done;
        _progress = _progress.copyWith(
          completedCount: completed,
          failedCount: failed,
          downloadedBytes: downloadedBytes,
          fallbackCount: fallbackCount,
        );
        _safeNotify();
      }

      Future<void> worker() async {
        while (!_cancelRequested && !_disposed) {
          // Wait cleanly if paused (user / cellular / disk full).
          while (_resumeCompleter != null &&
              !_resumeCompleter!.isCompleted &&
              !_cancelRequested &&
              !_disposed) {
            await _resumeCompleter!.future;
          }
          if (_cancelRequested || _disposed) break;
          if (wifiOnlyGetter() && !_isOnWifi) {
            _pauseInternal(OfflineDownloadStatus.pausedNoWifi);
            continue;
          }
          final OfflineImageEntry item;
          if (retryQueue.isNotEmpty) {
            item = retryQueue.removeLast();
          } else if (nextIndex < queue.length) {
            item = queue[nextIndex++];
          } else {
            break;
          }

          try {
            final result = await _downloadWithFallbackAndRetry(item);
            if (_cancelRequested || _disposed) break;
            if (result.bytesSaved > 0) {
              downloadedBytes += result.bytesSaved;
            }
            if (result.usedFallback) {
              fallbackCount++;
            }
            if (result.succeeded) {
              completed++;
            } else {
              failed++;
            }
          } on FileSystemException catch (e) {
            // Re-queue the exact failed item so resume retries it once space is freed.
            retryQueue.add(item);
            _progress = _progress.copyWith(errorMessage: e.message);
            _pauseInternal(OfflineDownloadStatus.pausedDiskFull);
            continue;
          } catch (_) {
            if (_cancelRequested || _disposed) break;
            failed++;
          }
          maybeEmitProgress();
        }
      }

      final workerCount = _concurrency.clamp(1, queue.length);
      final poolFuture = Future.wait(List.generate(workerCount, (_) => worker()));
      _activeDownloadFuture = poolFuture;
      try {
        await poolFuture;
        maybeEmitProgress(force: true);
        if (!_cancelRequested && !_disposed) {
          _progress = _progress.copyWith(
            status: (completed == 0 && failed > 0)
                ? OfflineDownloadStatus.error
                : OfflineDownloadStatus.completed,
          );
        }
      } finally {
        _activeDownloadFuture = null;
        await _wakelock.disable();
        _stats = await _store.computeStats();
        _safeNotify();
      }
    } finally {
      _isStartingDownload = false;
    }
  }

  Future<_DownloadResult> _downloadWithFallbackAndRetry(
    OfflineImageEntry entry,
  ) async {
    final primaryStatus = await _fetchAndStore(entry.url);
    if (primaryStatus.saved) {
      return _DownloadResult(
        succeeded: true,
        bytesSaved: primaryStatus.bytes,
      );
    }
    if (primaryStatus.notFound) {
      await _store.markUnavailable(entry.relativePath, dbVersion: _dbVersion);
      final fallback = entry.fallbackUrl;
      if (fallback != null && fallback.isNotEmpty) {
        final fbRel = OfflineImageStore.urlToRelativePath(fallback);
        if (fbRel != null && _store.hasRelativePath(fbRel)) {
          return const _DownloadResult(succeeded: true, usedFallback: true);
        }
        final fbStatus = await _fetchAndStore(fallback);
        if (fbStatus.saved) {
          return _DownloadResult(
            succeeded: true,
            bytesSaved: fbStatus.bytes,
            usedFallback: true,
          );
        }
        if (fbStatus.notFound && fbRel != null) {
          await _store.markUnavailable(fbRel, dbVersion: _dbVersion);
        }
      }
      return const _DownloadResult(succeeded: false);
    }
    return const _DownloadResult(succeeded: false);
  }

  Future<_FetchStatus> _fetchAndStore(String url) async {
    final uri = Uri.parse(url);
    const maxAttempts = 3;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      if (_cancelRequested || _disposed) return const _FetchStatus();
      try {
        final response = await _httpClient
            .get(uri)
            .timeout(const Duration(seconds: 20));
        if (_cancelRequested || _disposed) return const _FetchStatus();
        if (response.statusCode == 200) {
          await _store.saveBytes(url, response.bodyBytes);
          return _FetchStatus(saved: true, bytes: response.bodyBytes.length);
        }
        if (response.statusCode == 404) {
          return const _FetchStatus(notFound: true);
        }
        final retryable = response.statusCode == 429 ||
            response.statusCode == 503 ||
            response.statusCode >= 500;
        if (!retryable || attempt == maxAttempts - 1) {
          return const _FetchStatus();
        }
      } on FileSystemException {
        rethrow;
      } catch (_) {
        if (attempt == maxAttempts - 1) return const _FetchStatus();
      }
      final delaySeconds = 1 << attempt; // 1s, 2s, 4s
      await _retryDelay(Duration(seconds: delaySeconds));
    }
    return const _FetchStatus();
  }

  Future<void> _cancelAndAwaitActive() async {
    if (_progress.isActive) cancel();
    final active = _activeDownloadFuture;
    if (active != null) {
      try {
        await active;
      } catch (_) {}
    }
  }

  /// Deletes all offline images (plus RAM & legacy temp cache).
  Future<int> deleteAll() async {
    if (kIsWeb || _isBusyDeleting) return 0;
    _deleteGeneration++;
    _isBusyDeleting = true;
    _safeNotify();
    try {
      await _cancelAndAwaitActive();
      final freed = await _store.deleteAll();
      _progress = OfflineDownloadProgress.idle;
      _stats = await _store.computeStats();
      return freed;
    } finally {
      _isBusyDeleting = false;
      _safeNotify();
    }
  }

  /// Deletes only files belonging to [category].
  Future<int> deleteCategory(OfflineImageCategory category) async {
    if (kIsWeb || _isBusyDeleting) return 0;
    _deleteGeneration++;
    _isBusyDeleting = true;
    _safeNotify();
    try {
      await _cancelAndAwaitActive();
      final freed = await _store.deleteCategory(category);
      _stats = await _store.computeStats();
      return freed;
    } finally {
      _isBusyDeleting = false;
      _safeNotify();
    }
  }

  /// Deletes locally cached files not referenced by any current user Dex.
  Future<int> deleteUnused(Set<String> referencedPaths) async {
    if (kIsWeb || _isBusyDeleting) return 0;
    _deleteGeneration++;
    _isBusyDeleting = true;
    _safeNotify();
    try {
      await _cancelAndAwaitActive();
      final freed = await _store.deleteUnused(referencedPaths);
      _stats = await _store.computeStats();
      return freed;
    } finally {
      _isBusyDeleting = false;
      _safeNotify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelRequested = true;
    final gate = _resumeCompleter;
    _resumeCompleter = null;
    if (gate != null && !gate.isCompleted) {
      gate.complete();
    }
    _wifiSub?.cancel();
    _connectivity.dispose();
    unawaited(_wakelock.disable());
    _httpClient.close();
    super.dispose();
  }
}

class _DownloadResult {
  final bool succeeded;
  final int bytesSaved;
  final bool usedFallback;

  const _DownloadResult({
    this.succeeded = false,
    this.bytesSaved = 0,
    this.usedFallback = false,
  });
}

class _FetchStatus {
  final bool saved;
  final bool notFound;
  final int bytes;

  const _FetchStatus({
    this.saved = false,
    this.notFound = false,
    this.bytes = 0,
  });
}
