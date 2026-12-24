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

  void emitWifi(bool value) {
    wifi = value;
    _ctrl.add(value);
  }

  @override
  Future<bool> isOnWifiOrEthernet() async => wifi;

  @override
  Stream<bool> get onWifiOrEthernetChanged => _ctrl.stream;

  @override
  void dispose() {
    _ctrl.close();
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
}
