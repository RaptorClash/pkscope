import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_io/io.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/shiny_hunt_provider.dart';
import '../../utils/app_environment.dart';
import '../database_path_helper.dart';
import 'local_api_server.dart';
import 'provider_local_api_backend.dart';

/// Coordinates the lifecycle and persisted security/network settings of [LocalApiServer] on desktop platforms.
class LocalApiLifecycle extends ChangeNotifier {
  LocalApiLifecycle._();
  static final LocalApiLifecycle instance = LocalApiLifecycle._();

  LocalApiServer? _server;
  ProviderLocalApiBackend? _backend;
  Future<void>? _activeSync;
  bool _resyncPending = false;
  Future<void> _mutationChain = Future.value();
  String? _overrideDatabaseDirectory;

  /// Default Local API port for the current build environment
  /// (`59124` in Dev builds, `59123` in Production builds).
  static int get defaultPort => AppEnvironment.defaultLocalApiPort;

  bool _enabled = true;
  String _host = AppIdentity.defaultApiHost;
  int _port = defaultPort;
  bool _allowLan = false;
  String _customToken = '';
  String? _lastError;

  bool get isRunning => _server?.isRunning ?? false;
  int get activePort => _server?.port ?? _port;
  String get activeHost => _server?.effectiveBindHost ?? _host;
  bool get enabled => _enabled;
  String get configuredHost => _host;
  int get configuredPort => _port;
  bool get allowLan => _allowLan;
  String get customToken => _customToken;
  String get activeToken => _server?.activeToken ?? _customToken;
  String? get lastError => _lastError;

  @visibleForTesting
  void setLastErrorForTesting(String? error) {
    _lastError = error;
    notifyListeners();
  }

  @visibleForTesting
  void setConfigForTesting({
    String? host,
    int? port,
    bool? allowLan,
    String? customToken,
  }) {
    if (host != null) _host = host;
    if (port != null) _port = port;
    if (allowLan != null) _allowLan = allowLan;
    if (customToken != null) _customToken = customToken;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTesting() {
    _backend?.dispose();
    _backend = null;
    _server = null;
    _activeSync = null;
    _resyncPending = false;
    _mutationChain = Future.value();
    _overrideDatabaseDirectory = null;
    _enabled = true;
    _host = AppIdentity.defaultApiHost;
    _port = defaultPort;
    _allowLan = false;
    _customToken = '';
    _lastError = null;
  }

  Future<String> _resolveDbDir() async {
    final override = _overrideDatabaseDirectory;
    if (override != null && override.trim().isNotEmpty) {
      return override;
    }
    return DatabasePathHelper.resolveDatabaseDirectory();
  }

  Future<T> _enqueueMutation<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _mutationChain = _mutationChain.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> attachAndSync({
    required DexProvider dexProvider,
    required ShinyHuntProvider shinyHuntProvider,
    required SettingsProvider settingsProvider,
    bool forceInTests = false,
    String? overrideDatabaseDirectory,
  }) async {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isLinux || Platform.isMacOS) ||
        (!forceInTests && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return;
    }

    if (overrideDatabaseDirectory != null) {
      _overrideDatabaseDirectory = overrideDatabaseDirectory;
    }

    await _enqueueMutation(() async {
      final prefs = await SharedPreferences.getInstance();
      final dbDir = await _resolveDbDir();
      final store = ServerSessionStore(databaseDirectory: dbDir);

      _enabled = prefs.getBool('localApiEnabled') ?? true;
      _host = prefs.getString('localApiHost') ?? AppIdentity.defaultApiHost;
      _port = prefs.getInt('localApiPort') ?? defaultPort;
      _allowLan = prefs.getBool('localApiAllowLan') ?? false;

      var storedToken = (await store.readCustomToken()) ?? '';
      final legacyToken = prefs.getString('localApiCustomToken') ?? '';
      if (storedToken.isEmpty && legacyToken.trim().isNotEmpty) {
        storedToken = legacyToken.trim();
        await store.writeCustomToken(storedToken);
      }
      if (prefs.containsKey('localApiCustomToken')) {
        await prefs.remove('localApiCustomToken');
      }
      _customToken = storedToken;

      final existingBackend = _backend;
      if (existingBackend != null &&
          (!identical(existingBackend.dexProvider, dexProvider) ||
              !identical(existingBackend.shinyHuntProvider, shinyHuntProvider) ||
              !identical(existingBackend.settingsProvider, settingsProvider))) {
        existingBackend.dispose();
        _backend = null;
        await stop();
      }

      _backend ??= ProviderLocalApiBackend(
        dexProvider: dexProvider,
        shinyHuntProvider: shinyHuntProvider,
        settingsProvider: settingsProvider,
      );

      await _syncServerState();
    });
  }

  Future<void> setEnabled(bool val) async {
    _enabled = val;
    notifyListeners();
    await _enqueueMutation(() async {
      _enabled = val;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('localApiEnabled', val);
      await _syncServerState();
    });
  }

  Future<void> setNetworkConfig({
    required String host,
    required int port,
    required bool allowLan,
    required String customToken,
  }) async {
    final normalizedHost = host.trim().isEmpty
        ? (allowLan ? '0.0.0.0' : AppIdentity.defaultApiHost)
        : host.trim();
    if (port < 1024 || port > 65535) {
      throw ArgumentError('Port must be between 1024 and 65535.');
    }
    if (InternetAddress.tryParse(normalizedHost) == null) {
      throw ArgumentError('Invalid IP address "$normalizedHost".');
    }
    final trimmedToken = customToken.trim();
    if ((allowLan || !LocalApiServer.isLoopbackHost(normalizedHost)) &&
        !LocalApiServer.isLanTokenValid(trimmedToken)) {
      throw ArgumentError(
        'Non-loopback / LAN binding requires a custom Auth Token of at least ${LocalApiServer.minLanTokenLength} characters.',
      );
    }

    _host = normalizedHost;
    _port = port;
    _allowLan = allowLan;
    _customToken = trimmedToken;
    notifyListeners();

    await _enqueueMutation(() async {
      _host = normalizedHost;
      _port = port;
      _allowLan = allowLan;
      _customToken = trimmedToken;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('localApiHost', _host);
      await prefs.setInt('localApiPort', _port);
      await prefs.setBool('localApiAllowLan', _allowLan);
      if (prefs.containsKey('localApiCustomToken')) {
        await prefs.remove('localApiCustomToken');
      }
      final dbDir = await _resolveDbDir();
      final store = ServerSessionStore(databaseDirectory: dbDir);
      await store.writeCustomToken(_customToken);
      await _syncServerState();
    });
  }

  Future<void> _syncServerState() async {
    if (_backend == null) return;
    if (_activeSync != null) {
      _resyncPending = true;
      await _activeSync;
      return;
    }

    Future<void> runLoop() async {
      do {
        _resyncPending = false;
        await _performSyncOnce();
      } while (_resyncPending);
    }

    final syncFuture = runLoop();
    _activeSync = syncFuture;
    try {
      await syncFuture;
    } finally {
      if (identical(_activeSync, syncFuture)) {
        _activeSync = null;
      }
    }
  }

  Future<void> _performSyncOnce() async {
    if (_backend == null) return;
    try {
      if (!_enabled) {
        await stop();
        return;
      }

      final effectiveHost = _allowLan && LocalApiServer.isLoopbackHost(_host)
          ? '0.0.0.0'
          : _host;

      if ((_allowLan || !LocalApiServer.isLoopbackHost(effectiveHost)) &&
          !LocalApiServer.isLanTokenValid(_customToken)) {
        await stop();
        _lastError =
            'LAN / non-loopback mode requires a custom Auth Token of at least ${LocalApiServer.minLanTokenLength} characters.';
        debugPrint('LocalApiLifecycle: $_lastError');
        notifyListeners();
        return;
      }

      final needsRestart =
          _server != null &&
          (_server!.requestedPort != _port ||
              _server!.effectiveBindHost != effectiveHost ||
              _server!.allowLan != _allowLan ||
              (_server!.customToken ?? '') != _customToken);

      if (needsRestart) {
        await stop();
      }

      if (_server == null) {
        _lastError = null;
        final dbDir = await _resolveDbDir();
        final srv = LocalApiServer(
          backend: _backend!,
          databaseDirectory: dbDir,
          port: _port,
          bindHost: effectiveHost,
          allowLan: _allowLan,
          customToken: _customToken,
        );
        _backend!.attachServer(srv);
        await srv.start();
        _server = srv;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('LocalApiLifecycle sync error: $e');
      _lastError = e.toString();
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _lastError = null;
    final srv = _server;
    _server = null;
    if (srv != null) {
      await srv.stop();
      notifyListeners();
    }
  }
}
