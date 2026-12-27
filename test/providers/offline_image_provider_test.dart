import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pkscope/models/offline_image_models.dart';
import 'package:pkscope/providers/offline_image_provider.dart';
import 'package:pkscope/services/network_connectivity_monitor.dart';
import 'package:pkscope/services/offline_image_store.dart';
import 'package:pkscope/services/wakelock_controller.dart';

class _FakeConnectivity implements NetworkConnectivityMonitor {
  final StreamController<bool> _ctrl = StreamController<bool>.broadcast();
  bool wifi = true;
  bool disposed = false;
  Future<bool> Function()? checkOverride;

  void emitWifi(bool value) {
    wifi = value;
    _ctrl.add(value);
  }

  @override
  Future<bool> isOnWifiOrEthernet() async =>
      checkOverride != null ? await checkOverride!() : wifi;

  @override
  Stream<bool> get onWifiOrEthernetChanged => _ctrl.stream;

  @override
  void dispose() {
    disposed = true;
    if (!_ctrl.isClosed) {
      _ctrl.close();
    }
  }
}

class _FakeWakelock implements WakelockController {
  int enableCalls = 0;
  int disableCalls = 0;
  bool active = false;

  @override
  Future<void> enable() async {
    enableCalls++;
    active = true;
  }

  @override
  Future<void> disable() async {
    disableCalls++;
    active = false;
  }
}

OfflineImageEntry _entry(int id, {String? fallback}) => OfflineImageEntry(
      url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/$id.png',
      fallbackUrl: fallback,
      relativePath: 'pokemon/other/official-artwork/$id.png',
      category: OfflineImageCategory.normalArtwork,
    );

void main() {
  late Directory tempDir;
  late OfflineImageStore store;
  late _FakeConnectivity connectivity;
  late _FakeWakelock wakelock;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_offline_prov_test_');
    OfflineImageStore.overrideRootDir = tempDir;
    store = OfflineImageStore.instance;
    store.resetForTesting();
    await store.initialize(dbVersion: 33);
    connectivity = _FakeConnectivity();
    wakelock = _FakeWakelock();
  });

  tearDown(() async {
    connectivity.dispose();
    OfflineImageStore.resetOverrides();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('downloads missing files, skips already-local ones, and manages wakelock', () async {
    final localEntry = _entry(1);
    await store.saveBytes(localEntry.url, List<int>.filled(64, 1));

    final requested = <String>[];
    final client = MockClient((req) async {
      requested.add(req.url.toString());
      return http.Response.bytes(List<int>.filled(100, 9), 200);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    await provider.startDownload(
      label: 'Test',
      entries: [localEntry, _entry(2), _entry(3)],
    );

    expect(requested.length, 2);
    expect(provider.progress.status, OfflineDownloadStatus.completed);
    expect(provider.progress.skippedCount, 1);
    expect(provider.progress.completedCount, 2);
    expect(wakelock.enableCalls, greaterThanOrEqualTo(1));
    expect(wakelock.active, isFalse);
    expect(provider.stats.totalFiles, 3);
    provider.dispose();
  });

  test('handles 404 by trying fallbackUrl and recording unavailable primary path', () async {
    const fallbackUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/999.png';
    final missing = _entry(999, fallback: fallbackUrl);

    final client = MockClient((req) async {
      if (req.url.toString() == missing.url) {
        return http.Response('Not Found', 404);
      }
      if (req.url.toString() == fallbackUrl) {
        return http.Response.bytes(List<int>.filled(24, 5), 200);
      }
      return http.Response('Not Found', 404);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    await provider.startDownload(label: 'Fallback', entries: [missing]);

    expect(store.isUnavailable(missing.relativePath), isTrue);
    expect(store.getLocalFileSync(fallbackUrl), isNotNull);
    expect(provider.progress.fallbackCount, 1);
    expect(provider.progress.status, OfflineDownloadStatus.completed);
    provider.dispose();
  });

  test('retries HTTP 429 and 503 with exponential backoff before succeeding', () async {
    int attempts = 0;
    final delays = <Duration>[];
    final client = MockClient((req) async {
      attempts++;
      if (attempts == 1) return http.Response('Rate limited', 429);
      if (attempts == 2) return http.Response('Unavailable', 503);
      return http.Response.bytes(List<int>.filled(32, 3), 200);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (d) async => delays.add(d),
    );

    await provider.startDownload(label: 'Retry', entries: [_entry(25)]);

    expect(attempts, 3);
    expect(delays, [const Duration(seconds: 1), const Duration(seconds: 2)]);
    expect(provider.progress.status, OfflineDownloadStatus.completed);
    expect(store.getLocalFileSync(_entry(25).url), isNotNull);
    provider.dispose();
  });

  test('auto-pauses on cellular drop and auto-resumes when Wi-Fi returns', () async {
    final gate = Completer<void>();
    int callCount = 0;
    final client = MockClient((req) async {
      callCount++;
      if (callCount == 1) {
        connectivity.emitWifi(false);
        await gate.future;
      }
      return http.Response.bytes(List<int>.filled(10, 1), 200);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      concurrency: 1,
      retryDelay: (_) async {},
    );

    final runFuture = provider.startDownload(
      label: 'WifiTest',
      entries: [_entry(1), _entry(2)],
    );

    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(provider.progress.status, OfflineDownloadStatus.pausedNoWifi);
    expect(wakelock.active, isFalse);

    connectivity.emitWifi(true);
    await runFuture;

    expect(provider.progress.status, OfflineDownloadStatus.completed);
    expect(store.getLocalFileSync(_entry(1).url), isNotNull);
    expect(store.getLocalFileSync(_entry(2).url), isNotNull);
    provider.dispose();
  });

  test('transitions to pausedDiskFull on FileSystemException and releases wakelock', () async {
    OfflineImageStore.overrideSimulateDiskFull = true;
    final client = MockClient((req) async {
      return http.Response.bytes(List<int>.filled(16, 1), 200);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      concurrency: 1,
      retryDelay: (_) async {},
    );

    final runFuture = provider.startDownload(
      label: 'DiskFull',
      entries: [_entry(1), _entry(2)],
    );

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(provider.progress.status, OfflineDownloadStatus.pausedDiskFull);
    expect(wakelock.active, isFalse);

    provider.cancel();
    await runFuture;
    expect(provider.progress.status, OfflineDownloadStatus.cancelled);
    provider.dispose();
  });

  test('ignores rapid double-tap startDownload calls while downloading', () async {
    final gate = Completer<void>();
    int requests = 0;
    final client = MockClient((req) async {
      requests++;
      await gate.future;
      return http.Response.bytes(List<int>.filled(16, 1), 200);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      concurrency: 1,
      retryDelay: (_) async {},
    );

    final f1 = provider.startDownload(label: 'Run1', entries: [_entry(1)]);
    final f2 = provider.startDownload(label: 'Run2', entries: [_entry(2)]);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.complete();
    await Future.wait([f1, f2]);

    expect(requests, 1);
    expect(provider.progress.label, 'Run1');
    provider.dispose();
  });

  test('dispose() disposes connectivityMonitor', () {
    final client = MockClient((_) async => http.Response('', 200));
    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    expect(connectivity.disposed, isFalse);
    provider.dispose();
    expect(connectivity.disposed, isTrue);
  });

  test('pausedDiskFull with concurrent workers retries the exact failed item without dropping or duplicating', () async {
    final requested = <String>[];
    final client = MockClient((req) async {
      requested.add(req.url.toString());
      return http.Response.bytes(List<int>.filled(16, 2), 200);
    });

    OfflineImageStore.overrideSimulateDiskFull = true;
    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      concurrency: 3,
      retryDelay: (_) async {},
    );

    final entries = [_entry(1), _entry(2), _entry(3), _entry(4)];
    final runFuture = provider.startDownload(
      label: 'DiskFullConcurrent',
      entries: entries,
    );

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(provider.progress.status, OfflineDownloadStatus.pausedDiskFull);

    OfflineImageStore.overrideSimulateDiskFull = false;
    provider.resume();
    await runFuture;

    expect(provider.progress.status, OfflineDownloadStatus.completed);
    expect(provider.progress.completedCount, 4);
    expect(provider.progress.failedCount, 0);
    for (final e in entries) {
      expect(store.getLocalFileSync(e.url), isNotNull, reason: '${e.url} should exist');
    }
    provider.dispose();
  });

  test('deleteAll waits for cancelled in-flight workers so no stray files remain', () async {
    OfflineImageStore.overrideClearExternalCaches = () async {};
    final gate = Completer<void>();
    final started = Completer<void>();
    final entry = _entry(42);
    final client = MockClient((req) async {
      if (!started.isCompleted) started.complete();
      await gate.future;
      return http.Response.bytes(List<int>.filled(64, 7), 200);
    });

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      concurrency: 1,
      retryDelay: (_) async {},
    );

    final dlFuture = provider.startDownload(label: 'InFlight', entries: [entry]);
    await started.future;

    final delFuture = provider.deleteAll();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    gate.complete();

    await Future.wait([delFuture, dlFuture]);

    expect(provider.stats.totalFiles, 0);
    expect(store.getLocalFileSync(entry.url), isNull);
    provider.dispose();
  });

  test('primary 404 with no fallback or failing fallback counts as failed', () async {
    const missingFbUrl = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/998.png';
    final noFbEntry = _entry(997);
    final failingFbEntry = _entry(998, fallback: missingFbUrl);

    final client = MockClient((req) async => http.Response('Not Found', 404));

    final providerNoFb = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    await providerNoFb.startDownload(label: 'NoFb', entries: [noFbEntry]);
    expect(providerNoFb.progress.failedCount, 1);
    expect(providerNoFb.progress.completedCount, 0);
    expect(providerNoFb.progress.fallbackCount, 0);
    providerNoFb.dispose();

    final providerFailingFb = OfflineImageProvider(
      store: store,
      connectivityMonitor: _FakeConnectivity(),
      wakelockController: wakelock,
      httpClient: MockClient((req) async => http.Response('Not Found', 404)),
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    await providerFailingFb.startDownload(label: 'FailFb', entries: [failingFbEntry]);
    expect(providerFailingFb.progress.failedCount, 1);
    expect(providerFailingFb.progress.completedCount, 0);
    expect(providerFailingFb.progress.fallbackCount, 0);
    providerFailingFb.dispose();
  });

  test('sets status to error when all queued downloads fail with HTTP 500', () async {
    final client = MockClient((req) async => http.Response('Server Error', 500));
    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    final entries = [_entry(10), _entry(11)];
    await provider.startDownload(label: 'AllFail', entries: entries);

    expect(provider.progress.status, OfflineDownloadStatus.error);
    expect(provider.progress.completedCount, 0);
    expect(provider.progress.failedCount, entries.length);
    provider.dispose();
  });

  test('sets status to completed with failedCount on partial failure', () async {
    final okEntry = _entry(20);
    final failEntry = _entry(21);
    final client = MockClient((req) async {
      if (req.url.toString() == okEntry.url) {
        return http.Response.bytes(List<int>.filled(32, 4), 200);
      }
      return http.Response('Server Error', 500);
    });
    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: client,
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );

    await provider.startDownload(label: 'PartialFail', entries: [okEntry, failEntry]);

    expect(provider.progress.status, OfflineDownloadStatus.completed);
    expect(provider.progress.completedCount, 1);
    expect(provider.progress.failedCount, 1);
    provider.dispose();
  });

  test('startDownload aborts cleanly if deleteAll begins while awaiting connectivity check', () async {
    OfflineImageStore.overrideClearExternalCaches = () async {};
    final checkStarted = Completer<void>();
    final checkGate = Completer<bool>();
    int httpRequests = 0;

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: MockClient((req) async {
        httpRequests++;
        return http.Response.bytes(List<int>.filled(32, 1), 200);
      }),
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );
    await provider.refreshStats();

    connectivity.checkOverride = () {
      if (!checkStarted.isCompleted) checkStarted.complete();
      return checkGate.future;
    };

    final dlFuture = provider.startDownload(label: 'Race', entries: [_entry(50)]);
    await checkStarted.future;

    final delFuture = provider.deleteAll();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    checkGate.complete(true);

    await Future.wait([dlFuture, delFuture]);

    expect(httpRequests, 0);
    expect(provider.stats.totalFiles, 0);
    expect(store.getLocalFileSync(_entry(50).url), isNull);
    expect(provider.progress.status, OfflineDownloadStatus.idle);
    provider.dispose();
  });

  test('startDownload aborts cleanly if deleteCategory begins while awaiting connectivity check', () async {
    OfflineImageStore.overrideClearExternalCaches = () async {};
    final checkStarted = Completer<void>();
    final checkGate = Completer<bool>();
    int httpRequests = 0;

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: MockClient((req) async {
        httpRequests++;
        return http.Response.bytes(List<int>.filled(32, 1), 200);
      }),
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );
    await provider.refreshStats();

    connectivity.checkOverride = () {
      if (!checkStarted.isCompleted) checkStarted.complete();
      return checkGate.future;
    };

    final dlFuture = provider.startDownload(label: 'RaceCat', entries: [_entry(51)]);
    await checkStarted.future;

    final delFuture = provider.deleteCategory(OfflineImageCategory.normalArtwork);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    checkGate.complete(true);

    await Future.wait([dlFuture, delFuture]);

    expect(httpRequests, 0);
    expect(store.getLocalFileSync(_entry(51).url), isNull);
    provider.dispose();
  });

  test('startDownload aborts cleanly if deleteUnused begins while awaiting connectivity check', () async {
    OfflineImageStore.overrideClearExternalCaches = () async {};
    final checkStarted = Completer<void>();
    final checkGate = Completer<bool>();
    int httpRequests = 0;

    final provider = OfflineImageProvider(
      store: store,
      connectivityMonitor: connectivity,
      wakelockController: wakelock,
      httpClient: MockClient((req) async {
        httpRequests++;
        return http.Response.bytes(List<int>.filled(32, 1), 200);
      }),
      wifiOnlyGetter: () => true,
      retryDelay: (_) async {},
    );
    await provider.refreshStats();

    connectivity.checkOverride = () {
      if (!checkStarted.isCompleted) checkStarted.complete();
      return checkGate.future;
    };

    final dlFuture = provider.startDownload(label: 'RaceUnused', entries: [_entry(52)]);
    await checkStarted.future;

    final delFuture = provider.deleteUnused(<String>{});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    checkGate.complete(true);

    await Future.wait([dlFuture, delFuture]);

    expect(httpRequests, 0);
    expect(store.getLocalFileSync(_entry(52).url), isNull);
    provider.dispose();
  });
}
