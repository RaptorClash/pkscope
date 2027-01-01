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
import 'overlay/overlay_models.dart';
import 'overlay/overlay_presets.dart';
import 'overlay/overlay_profile_store.dart';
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
  String _overlayToken = '';
  List<OverlayProfile> _overlayProfiles = OverlayPresets.defaults();
  bool? _debugIsRunningOverride;
  String? _lastError;

  bool get isRunning => _debugIsRunningOverride ?? (_server?.isRunning ?? false);
  int get activePort => _server?.port ?? _port;
  String get activeHost => _server?.effectiveBindHost ?? _host;
  bool get enabled => _enabled;
  String get configuredHost => _host;
  int get configuredPort => _port;
  bool get allowLan => _allowLan;
  String get customToken => _customToken;
  String get activeToken => _server?.activeToken ?? _customToken;
  String get overlayToken => _server?.overlayToken ?? _overlayToken;
  List<OverlayProfile> get overlayProfiles => List.unmodifiable(_overlayProfiles);
  String? get lastError => _lastError;

  /// Builds the display/connect host used in URLs copied for OBS or opened in the browser.
  String get urlDisplayHost {
    final host = activeHost.trim();
    if (host == '0.0.0.0' || host == '::' || host.isEmpty) {
      return AppIdentity.defaultApiHost;
    }
    return host;
  }

  /// Builds the read-only OBS Browser-Source URL for [profileId].
  String buildOverlayUrl(
    String profileId, {
    String? hostOverride,
    String? huntId,
  }) {
    final safeId = OverlayProfile.isValidProfileId(profileId)
        ? profileId
        : OverlayPresets.defaultProfileId;
    final targetHost = (hostOverride != null && hostOverride.trim().isNotEmpty)
        ? hostOverride.trim()
        : urlDisplayHost;
    final token = overlayToken;
    final query = <String, String>{};
    if (token.isNotEmpty) query['token'] = token;
    final trimmedHunt = huntId?.trim() ?? '';
    if (trimmedHunt.isNotEmpty && trimmedHunt != 'auto') {
      query['huntId'] = trimmedHunt;
    }
    return Uri(
      scheme: 'http',
      host: targetHost,
      port: activePort,
      path: '/overlay/$safeId',
      queryParameters: query.isNotEmpty ? query : null,
    ).toString();
  }

  /// Builds the browser URL for the visual Overlay Studio, passing tokens and
  /// the optional initial [profileId] via URL fragment (`#...`) so they never
  /// hit HTTP server logs or Referer headers.
  String buildStudioUrl({String? profileId}) {
    final params = <String, String>{};
    if (activeToken.isNotEmpty) params['editorToken'] = activeToken;
    if (overlayToken.isNotEmpty) params['overlayToken'] = overlayToken;
    final trimmedProfile = profileId?.trim() ?? '';
    if (trimmedProfile.isNotEmpty && OverlayProfile.isValidProfileId(trimmedProfile)) {
      params['profile'] = trimmedProfile;
    }
    final fragment = params.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return Uri(
      scheme: 'http',
      host: urlDisplayHost,
      port: activePort,
      path: '/overlay/studio',
      fragment: fragment.isNotEmpty ? fragment : null,
    ).toString();
  }

  /// Detects local non-loopback IPv4 addresses for Dual-PC LAN OBS setups.
  Future<List<String>> detectLocalLanIpv4Addresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final addrs = <String>{};
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('169.254.')) {
            addrs.add(addr.address);
          }
        }
      }
      final sorted = addrs.toList()..sort();
      return sorted;
    } catch (_) {
      return const [];
    }
  }

  /// Reloads saved OBS overlay profiles from disk.
  Future<List<OverlayProfile>> refreshOverlayProfiles() async {
    final dbDir = await _resolveDbDir();
    final store = _server?.overlayStore ?? OverlayProfileStore(databaseDirectory: dbDir);
    _overlayProfiles = await store.loadProfiles();
    notifyListeners();
    return overlayProfiles;
  }

  /// Rotates the read-only OBS overlay token (immediately invalidating the old token).
  Future<String> rotateOverlayToken() async {
    final srv = _server;
    if (srv != null && srv.isRunning) {
      _overlayToken = await srv.rotateOverlayToken();
    } else {
      final dbDir = await _resolveDbDir();
      final store = OverlayProfileStore(databaseDirectory: dbDir);
      _overlayToken = await store.rotateOverlayToken();
    }
    notifyListeners();
    return _overlayToken;
  }

  @visibleForTesting
  void setDatabaseDirectoryForTesting(String? dir) {
    _overrideDatabaseDirectory = dir;
  }

  @visibleForTesting
  void setIsRunningForTesting(bool? running) {
    _debugIsRunningOverride = running;
    notifyListeners();
  }

  @visibleForTesting
  void setOverlayStateForTesting({
    String? overlayToken,
    List<OverlayProfile>? profiles,
  }) {
    if (overlayToken != null) _overlayToken = overlayToken;
    if (profiles != null) _overlayProfiles = List<OverlayProfile>.from(profiles);
    notifyListeners();
  }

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
    _overlayToken = '';
    _overlayProfiles = OverlayPresets.defaults();
    _debugIsRunningOverride = null;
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
          requestedPort: _port,
          bindHost: effectiveHost,
          allowLan: _allowLan,
          customToken: _customToken,
          onOverlayProfilesChanged: () {
            unawaited(refreshOverlayProfiles());
          },
          onOverlayTokenRotated: (newToken) {
            _overlayToken = newToken;
            notifyListeners();
          },
        );
        _backend!.attachServer(srv);
        await srv.start();
        _server = srv;
        _overlayToken = srv.overlayToken;
        _overlayProfiles = await srv.overlayStore.loadProfiles();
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
