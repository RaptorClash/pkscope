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

/// Coordinates the lifecycle and persisted security settings of [LocalApiServer] on desktop platforms.
class LocalApiLifecycle extends ChangeNotifier {
  LocalApiLifecycle._();
  static final LocalApiLifecycle instance = LocalApiLifecycle._();

  LocalApiServer? _server;
  ProviderLocalApiBackend? _backend;
  bool _starting = false;

  bool _enabled = true;
  int _port = AppIdentity.defaultApiPort;
  bool _allowLan = false;
  String _customToken = '';

  bool get isRunning => _server?.isRunning ?? false;
  int get activePort => _server?.port ?? _port;
  bool get enabled => _enabled;
  int get configuredPort => _port;
  bool get allowLan => _allowLan;
  String get customToken => _customToken;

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

  Future<void> setPort(int port) async {
    if (port < 1024 || port > 65535) return;
    _port = port;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('localApiPort', port);
    await _syncServerState();
  }

  Future<void> setSecurity({
    required bool allowLan,
    required String customToken,
  }) async {
    _allowLan = allowLan;
    _customToken = customToken.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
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

      if (_allowLan && _customToken.trim().isEmpty) {
        debugPrint(
          'LocalApiLifecycle: LAN mode skipped until a custom auth token is configured.',
        );
        return;
      }

      final needsRestart =
          _server != null &&
          (_server!.requestedPort != _port ||
              _server!.allowLan != _allowLan ||
              (_server!.customToken ?? '') != _customToken);

      if (needsRestart) {
        await stop();
      }

      if (_server == null) {
        final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
        final srv = LocalApiServer(
          backend: _backend!,
          databaseDirectory: dbDir,
          port: _port,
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
    } finally {
      _starting = false;
    }
  }

  Future<void> stop() async {
    final srv = _server;
    _server = null;
    if (srv != null) {
      await srv.stop();
      notifyListeners();
    }
  }
}
