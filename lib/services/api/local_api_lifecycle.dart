import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_io/io.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/shiny_hunt_provider.dart';
import '../database_path_helper.dart';
import 'local_api_server.dart';
import 'provider_local_api_backend.dart';

/// Coordinates the lifecycle and persisted security/network settings of [LocalApiServer] on desktop platforms.
class LocalApiLifecycle extends ChangeNotifier {
  LocalApiLifecycle._();
  static final LocalApiLifecycle instance = LocalApiLifecycle._();

  LocalApiServer? _server;
  ProviderLocalApiBackend? _backend;
  bool _starting = false;

  bool _enabled = true;
  String _host = AppIdentity.defaultApiHost;
  int _port = AppIdentity.defaultApiPort;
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

  Future<void> attachAndSync({
    required DexProvider dexProvider,
    required ShinyHuntProvider shinyHuntProvider,
    required SettingsProvider settingsProvider,
  }) async {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isLinux || Platform.isMacOS) ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool('localApiEnabled') ?? true;
    _host = prefs.getString('localApiHost') ?? AppIdentity.defaultApiHost;
    _port = prefs.getInt('localApiPort') ?? AppIdentity.defaultApiPort;
    _allowLan = prefs.getBool('localApiAllowLan') ?? false;
    _customToken = prefs.getString('localApiCustomToken') ?? '';

    _backend ??= ProviderLocalApiBackend(
      dexProvider: dexProvider,
      shinyHuntProvider: shinyHuntProvider,
      settingsProvider: settingsProvider,
    );

    await _syncServerState();
  }

  Future<void> setEnabled(bool val) async {
    _enabled = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('localApiEnabled', val);
    await _syncServerState();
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
    if ((allowLan || !LocalApiServer.isLoopbackHost(normalizedHost)) &&
        customToken.trim().isEmpty) {
      throw ArgumentError(
        'Non-loopback / LAN binding requires a custom Auth Token.',
      );
    }

    _host = normalizedHost;
    _port = port;
    _allowLan = allowLan;
    _customToken = customToken.trim();
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('localApiHost', _host);
    await prefs.setInt('localApiPort', _port);
    await prefs.setBool('localApiAllowLan', _allowLan);
    await prefs.setString('localApiCustomToken', _customToken);
    await _syncServerState();
  }

  Future<void> _syncServerState() async {
    if (_starting || _backend == null) return;
    _starting = true;
    try {
      if (!_enabled) {
        await stop();
        return;
      }

      final effectiveHost = _allowLan && LocalApiServer.isLoopbackHost(_host)
          ? '0.0.0.0'
          : _host;

      if ((_allowLan || !LocalApiServer.isLoopbackHost(effectiveHost)) &&
          _customToken.trim().isEmpty) {
        debugPrint(
          'LocalApiLifecycle: non-loopback mode skipped until a custom auth token is configured.',
        );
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
        final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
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
    } finally {
      _starting = false;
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
