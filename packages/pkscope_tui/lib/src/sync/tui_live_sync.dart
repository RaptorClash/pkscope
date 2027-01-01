import 'dart:async';
import 'package:pkscope_core/pkscope_core.dart';

/// Coordinates dual-mode real-time synchronization for the TUI:
/// - **Live GUI Mode:** Connects to `/ws` on the running GUI `LocalApiServer` (<10 ms updates).
/// - **Direct SQLite WAL Mode:** Polls `PRAGMA data_version` lightly (~300 ms) so external
///   CLI commands or another process appear immediately without blocking.
class TuiLiveSync {
  final String databaseDirectory;
  final bool forceOffline;
  final Duration pollInterval;
  final int maxReconnectAttempts;
  final Uri? overrideApiUri;
  final String? overrideToken;

  final StreamController<ApiEvent> _changeController =
      StreamController<ApiEvent>.broadcast();

  PKScopeApiClient? _apiClient;
  CoreDatabaseService? _dbService;
  StreamSubscription<ApiEvent>? _wsSub;
  Timer? _pollTimer;
  int _lastDataVersion = -1;
  int _pollTickCount = 0;
  bool _isPolling = false;
  bool _disposed = false;

  TuiLiveSync({
    required this.databaseDirectory,
    this.forceOffline = false,
    this.pollInterval = const Duration(milliseconds: 300),
    this.maxReconnectAttempts = 3,
    this.overrideApiUri,
    this.overrideToken,
  });

  Stream<ApiEvent> get changes => _changeController.stream;
  bool get isLiveGuiConnected => _apiClient != null;
  PKScopeApiClient? get apiClient => _apiClient;
  CoreDatabaseService get dbService =>
      _dbService ??= CoreDatabaseService(databaseDirectory: databaseDirectory);

  Future<void> start() async {
    await _connectBestAvailable();
  }

  Future<PKScopeApiClient?> _discoverOrOverride() async {
    if (overrideApiUri != null) {
      var token = overrideToken ?? '';
      if (token.isEmpty) {
        final session = await ServerSessionStore(
          databaseDirectory: databaseDirectory,
        ).readSession();
        token = session?.token ?? '';
      }
      if (token.isNotEmpty) {
        final c = PKScopeApiClient(baseUri: overrideApiUri!, token: token);
        if (await c.ping()) return c;
        c.close();
      }
    }
    return PKScopeApiClient.discover(databaseDirectory: databaseDirectory);
  }

  Future<void> _connectBestAvailable() async {
    if (_disposed) return;

    if (!forceOffline) {
      final client = await _discoverOrOverride();
      if (client != null) {
        _apiClient = client;
        _pollTimer?.cancel();
        _pollTimer = null;
        final stream = client.connectEventsWithReconnect(
          databaseDirectory: databaseDirectory,
          initialBackoff: const Duration(milliseconds: 100),
          maxBackoff: const Duration(seconds: 2),
          maxReconnectAttempts: maxReconnectAttempts,
          onReconnected: (uri, tok) {
            if (_disposed) return;
            if (_apiClient?.baseUri != uri || _apiClient?.token != tok) {
              _apiClient?.close();
              _apiClient = PKScopeApiClient(baseUri: uri, token: tok);
            }
          },
        );
        _wsSub = stream.listen(
          (evt) {
            if (!_disposed) _changeController.add(evt);
          },
          onDone: _handleWsDisconnected,
          onError: (_) => _handleWsDisconnected(),
          cancelOnError: true,
        );
        return;
      }
    }

    await _startSqliteWatcher();
  }

  /// Called by [DataGateway] when a live REST call fails due to an unreachable
  /// server so the TUI tears down the dead client and falls back to SQLite WAL
  /// polling immediately.
  void notifyLiveUnavailable() {
    if (_disposed) return;
    if (_apiClient != null || _wsSub != null) {
      _handleWsDisconnected();
    } else if (_pollTimer == null) {
      unawaited(_startSqliteWatcher());
    }
  }

  void _handleWsDisconnected() {
    _wsSub?.cancel();
    _wsSub = null;
    _apiClient?.close();
    _apiClient = null;
    if (!_disposed) {
      unawaited(_startSqliteWatcher());
    }
  }

  Future<void> _startSqliteWatcher() async {
    if (_disposed) return;
    await dbService.userDatabase;
    _lastDataVersion = await dbService.readUserDataVersion();
    _pollTickCount = 0;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) async {
      if (_disposed || _isPolling) return;
      _isPolling = true;
      try {
        _pollTickCount++;
        // Throttle GUI-reconnection discovery to once every ~3s (10 ticks)
        if (!forceOffline && _pollTickCount % 10 == 0) {
          final maybeClient = await _discoverOrOverride();
          if (maybeClient != null) {
            maybeClient.close();
            _pollTimer?.cancel();
            await _connectBestAvailable();
            if (!_disposed) {
              _changeController.add(
                ApiEvent(
                  type: ApiEventType.dexUpdated,
                  timestamp: DateTime.now().toUtc(),
                ),
              );
            }
            return;
          }
        }

        final ver = await dbService.readUserDataVersion();
        if (ver != _lastDataVersion) {
          _lastDataVersion = ver;
          if (!_disposed) {
            _changeController.add(
              ApiEvent(
                type: ApiEventType.dexUpdated,
                timestamp: DateTime.now().toUtc(),
              ),
            );
          }
        }
      } catch (_) {
      } finally {
        _isPolling = false;
      }
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    _pollTimer?.cancel();
    await _wsSub?.cancel();
    _apiClient?.close();
    await _dbService?.close();
    await _changeController.close();
  }
}
