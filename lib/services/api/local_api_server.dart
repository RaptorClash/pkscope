import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:universal_io/io.dart';
import '../offline_image_store.dart';
import 'overlay/overlay_html_builder.dart';
import 'overlay/overlay_models.dart';
import 'overlay/overlay_presets.dart';
import 'overlay/overlay_profile_store.dart';
import 'overlay/overlay_snapshot_builder.dart';

class _PayloadTooLargeException implements Exception {}

/// Typed HTTP error that [LocalApiBackend] implementations can throw to return
/// a specific status code (e.g. `409 Conflict`, `501 Not Implemented`) without
/// triggering post-action WebSocket event broadcasts.
class ApiHttpException implements Exception {
  final int statusCode;
  final String message;
  final Map<String, dynamic>? extra;

  const ApiHttpException(
    this.statusCode,
    this.message, {
    this.extra,
  });

  @override
  String toString() => 'ApiHttpException($statusCode): $message';
}

class _RateWindow {
  int windowStartMs;
  int count;
  _RateWindow(this.windowStartMs, this.count);
}

class _OverlayWsClientInfo {
  final bool isStudio;
  final String? profileId;
  final int? viewportWidth;
  final int? viewportHeight;
  const _OverlayWsClientInfo({
    required this.isStudio,
    this.profileId,
    this.viewportWidth,
    this.viewportHeight,
  });
}

class _AuthFailureState {
  int windowStartMs;
  int failureCount;
  int lockoutUntilMs;
  int lockoutStrikes;
  _AuthFailureState(
    this.windowStartMs,
    this.failureCount,
    this.lockoutUntilMs,
    this.lockoutStrikes,
  );
}

/// Domain adapter contract bridging [LocalApiServer] HTTP/WS requests to PKScope state.
abstract class LocalApiBackend {
  Future<Map<String, dynamic>> getStatus();
  Future<List<Map<String, dynamic>>> listDexes();
  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body);
  Future<Map<String, dynamic>?> updateDex(String dexId, Map<String, dynamic> body);
  Future<bool> deleteDex(String dexId);
  Future<Map<String, dynamic>?> getDexEntries(String dexId);
  Future<Map<String, dynamic>?> markPokemon(Map<String, dynamic> body);
  Future<Map<String, dynamic>?> markPokemonBatch(Map<String, dynamic> body);

  Future<Map<String, dynamic>> listFolders();
  Future<Map<String, dynamic>> createFolder(String title);
  Future<bool> deleteFolder(String folderId, {bool recursive = false});

  Future<List<Map<String, dynamic>>> searchPokemon(String query);

  Future<List<Map<String, dynamic>>> listShinyHunts();
  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body);
  Future<Map<String, dynamic>?> updateShinyHunt(String id, Map<String, dynamic> body);
  Future<bool> deleteShinyHunt(String id);
  Future<Map<String, dynamic>?> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  });
  Future<Map<String, dynamic>?> addShinyPhase({
    required String huntId,
    int? caughtPokemonId,
    String? caughtPokemonName,
    String? caughtFormName,
    String? caughtGender,
    bool removeFromTargetForms = false,
    int? encounters,
    bool caught = false,
  });

  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  });
  Future<Map<String, dynamic>> triggerSync();
  Future<Map<String, dynamic>> getSettings();
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body);

  Future<Map<String, dynamic>> getTrackerStatus();
  Future<List<Map<String, dynamic>>> listTrackerWindows();
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body);
  Future<Map<String, dynamic>> stopTracker();
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body);

  Future<List<Map<String, dynamic>>> listEvents({
    Map<String, String>? query,
  });
  Future<Map<String, dynamic>?> getEventById(String eventId);
  Future<List<Map<String, dynamic>>> listEventInstances(String dexId, {String? eventId});
  Future<Map<String, dynamic>> createEventInstance(String dexId, Map<String, dynamic> body);
  Future<Map<String, dynamic>?> updateEventInstance(String dexId, String instanceId, Map<String, dynamic> body);
  Future<bool> deleteEventInstance(String dexId, String instanceId);
}

/// Authenticated local HTTP + WebSocket server enabling real-time synchronization
/// between the PKScope GUI, CLI, TUI, and external emulator scripts.
///
/// Security defaults:
/// - Binds strictly to `127.0.0.1` unless [allowLan] is explicitly enabled with a non-empty [customToken].
/// - Requires `Authorization: Bearer <token>` on every REST & WebSocket request (constant-time check).
/// - Validates WebSocket `Origin` headers to prevent browser localhost-CSRF / DNS-rebinding.
/// - Emits no wildcard CORS headers (`Access-Control-Allow-Origin: *`).
class LocalApiServer {
  static const int maxJsonBodyBytes = 1024 * 1024;
  static const int maxLuaSpoolFileBytes = 64 * 1024;
  static const int maxLuaSpoolFilesPerTick = 64;
  static const int minLanTokenLength = 24;
  static const int defaultMaxWebSocketClients = 32;

  static bool isLanTokenValid(String token) =>
      token.trim().length >= minLanTokenLength;

  final LocalApiBackend backend;
  final String databaseDirectory;
  final int requestedPort;
  final String bindHost;
  final bool allowLan;
  final String? customToken;
  final int maxRequestsPerSecond;
  final int maxWebSocketClients;
  final int maxAuthFailuresPerWindow;
  final Duration authFailureWindow;
  final Duration initialAuthLockout;
  final Duration maxAuthLockout;
  final bool enableLuaSpool;
  final Duration luaSpoolPollInterval;
  final void Function()? onOverlayProfilesChanged;
  final void Function(String newToken)? onOverlayTokenRotated;
  final DateTime Function() _clock;

  HttpServer? _server;
  String _activeToken = '';
  String _overlayToken = '';
  final Set<WebSocket> _wsClients = {};
  final Map<WebSocket, _OverlayWsClientInfo> _overlayWsClients = {};
  int _pendingWsUpgrades = 0;
  final Map<String, _RateWindow> _rateWindows = {};
  final Map<String, _AuthFailureState> _authFailureStates = {};
  late final ServerSessionStore _sessionStore;
  late final OverlayProfileStore _overlayStore;
  Timer? _luaSpoolTimer;
  bool _isProcessingLuaSpool = false;

  LocalApiServer({
    required this.backend,
    required this.databaseDirectory,
    int requestedPort = AppIdentity.defaultApiPort,
    int? port,
    this.bindHost = '',
    this.allowLan = false,
    this.customToken,
    this.maxRequestsPerSecond = 120,
    this.maxWebSocketClients = defaultMaxWebSocketClients,
    this.maxAuthFailuresPerWindow = 5,
    this.authFailureWindow = const Duration(seconds: 60),
    this.initialAuthLockout = const Duration(seconds: 15),
    this.maxAuthLockout = const Duration(seconds: 300),
    this.enableLuaSpool = true,
    this.luaSpoolPollInterval = const Duration(milliseconds: 200),
    this.onOverlayProfilesChanged,
    this.onOverlayTokenRotated,
    DateTime Function()? clock,
  }) : requestedPort = port ?? requestedPort,
       _clock = clock ?? DateTime.now {
    _sessionStore = ServerSessionStore(databaseDirectory: databaseDirectory);
    _overlayStore = OverlayProfileStore(databaseDirectory: databaseDirectory);
  }

  bool get isRunning => _server != null;
  int get port => _server?.port ?? requestedPort;
  String get activeToken => _activeToken;
  String get overlayToken => _overlayToken;
  OverlayProfileStore get overlayStore => _overlayStore;
  int get connectedClientCount => _wsClients.length;
  int get connectedOverlayClientCount => _overlayWsClients.length;

  /// Number of connected OBS Browser-Source WebSockets (excludes Overlay Studio clients).
  int get connectedObsClientCount {
    var count = 0;
    for (final entry in _overlayWsClients.entries) {
      if (entry.key.readyState == WebSocket.open && !entry.value.isStudio) {
        count++;
      }
    }
    return count;
  }

  /// Counts connected OBS Browser-Source WebSockets grouped by `profileId`.
  Map<String, int> get obsClientsByProfile {
    final map = <String, int>{};
    for (final entry in _overlayWsClients.entries) {
      if (entry.key.readyState != WebSocket.open || entry.value.isStudio) continue;
      final key = entry.value.profileId ?? '_unknown';
      map[key] = (map[key] ?? 0) + 1;
    }
    return map;
  }

  /// Detailed info for each connected OBS Browser-Source WebSocket client.
  List<Map<String, dynamic>> get obsClientDetails {
    final details = <Map<String, dynamic>>[];
    for (final entry in _overlayWsClients.entries) {
      final info = entry.value;
      if (entry.key.readyState != WebSocket.open || info.isStudio) continue;
      details.add({
        'profileId': info.profileId ?? '_unknown',
        if (info.viewportWidth != null && info.viewportHeight != null) ...{
          'width': info.viewportWidth,
          'height': info.viewportHeight,
        },
      });
    }
    return details;
  }

  /// Rotates the dedicated read-only OBS overlay token, disconnects active
  /// overlay WebSockets using the old token, and persists it immediately.
  Future<String> rotateOverlayToken() async {
    _overlayToken = await _overlayStore.rotateOverlayToken();
    final overlaySockets = List<WebSocket>.from(_overlayWsClients.keys);
    _overlayWsClients.clear();
    for (final ws in overlaySockets) {
      try {
        await ws.close(WebSocketStatus.policyViolation, 'Overlay token rotated');
      } catch (_) {}
    }
    onOverlayTokenRotated?.call(_overlayToken);
    return _overlayToken;
  }
  Directory get luaSpoolDirectory =>
      Directory(p.join(databaseDirectory, '.runtime', 'lua_spool'));

  String get effectiveBindHost {
    final trimmed = bindHost.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return allowLan ? '0.0.0.0' : AppIdentity.defaultApiHost;
  }

  static bool isLoopbackHost(String host) {
    final h = host.trim().toLowerCase();
    return h == '127.0.0.1' || h == 'localhost' || h == '::1';
  }

  Future<void> start() async {
    if (_server != null) return;

    final targetHost = effectiveBindHost;
    final custom = customToken?.trim() ?? '';
    if ((allowLan || !isLoopbackHost(targetHost)) && !isLanTokenValid(custom)) {
      throw ArgumentError(
        'Non-loopback or LAN binding ($targetHost) requires a custom Auth Token of at least $minLanTokenLength characters.',
      );
    }

    _activeToken = custom.isNotEmpty
        ? custom
        : ServerSessionStore.generateSecureToken();
    _overlayToken = await _overlayStore.loadOrCreateOverlayToken();
    await _overlayStore.loadProfiles();

    final parsedAddr = InternetAddress.tryParse(targetHost);
    if (parsedAddr == null) {
      throw ArgumentError('Invalid bind IP address "$targetHost".');
    }

    HttpServer? bound;
    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        bound = await HttpServer.bind(parsedAddr, requestedPort);
        break;
      } on SocketException {
        if (attempt == maxAttempts) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    _server = bound!;

    final advertisedHost =
        parsedAddr.address == '0.0.0.0' || parsedAddr.address == '::'
        ? AppIdentity.defaultApiHost
        : parsedAddr.address;
    await _sessionStore.writeSession(
      ServerSessionInfo(
        host: advertisedHost,
        port: _server!.port,
        token: _activeToken,
        pid: pid,
        startedAt: DateTime.now().toUtc(),
      ),
    );

    if (enableLuaSpool) {
      try {
        await luaSpoolDirectory.create(recursive: true);
      } catch (e) {
        debugPrint('LocalApiServer failed to create Lua spool dir: $e');
      }
      _luaSpoolTimer?.cancel();
      _luaSpoolTimer = Timer.periodic(luaSpoolPollInterval, (_) {
        unawaited(processLuaSpoolOnce());
      });
    }

    _server!.listen(
      _handleRequest,
      onError: (Object err) => debugPrint('LocalApiServer error: $err'),
    );
  }

  Future<void> stop() async {
    _luaSpoolTimer?.cancel();
    _luaSpoolTimer = null;

    final sockets = List<WebSocket>.from(_wsClients);
    _wsClients.clear();
    for (final ws in sockets) {
      try {
        await ws.close();
      } catch (_) {}
    }

    final overlaySockets = List<WebSocket>.from(_overlayWsClients.keys);
    _overlayWsClients.clear();
    for (final ws in overlaySockets) {
      try {
        await ws.close();
      } catch (_) {}
    }

    final srv = _server;
    _server = null;
    _rateWindows.clear();
    _authFailureStates.clear();
    if (srv != null) {
      await srv.close(force: true);
    }
    await _sessionStore.clearSession(expectedPid: pid);
  }

  static const Set<ApiEventType> _overlayEventTypes = {
    ApiEventType.huntUpdated,
    ApiEventType.huntPhaseAdded,
    ApiEventType.dexUpdated,
    ApiEventType.pokemonMarked,
    ApiEventType.trackerEvent,
    ApiEventType.settingsChanged,
    ApiEventType.overlayConfigUpdated,
  };

  /// Pushes a structured [ApiEvent] to all connected WebSocket clients.
  void broadcastEvent(ApiEvent event) {
    final payload = event.toJsonString();
    if (_wsClients.isNotEmpty) {
      _broadcastToSet(_wsClients, payload);
    }
    if (_overlayWsClients.isNotEmpty && _overlayEventTypes.contains(event.type)) {
      _broadcastToOverlayClients(payload);
    }
  }

  void _broadcastToOverlayClients(String payload, {bool studiosOnly = false}) {
    final dead = <WebSocket>[];
    for (final entry in _overlayWsClients.entries) {
      final ws = entry.key;
      if (studiosOnly && !entry.value.isStudio) continue;
      try {
        if (ws.readyState == WebSocket.open) {
          ws.add(payload);
        } else {
          dead.add(ws);
        }
      } catch (_) {
        dead.add(ws);
      }
    }
    for (final ws in dead) {
      _overlayWsClients.remove(ws);
    }
  }

  void _broadcastObsClientsToStudios() {
    if (_overlayWsClients.isEmpty) return;
    _overlayWsClients.removeWhere((ws, _) => ws.readyState != WebSocket.open);
    final hasStudio = _overlayWsClients.values.any((info) => info.isStudio);
    if (!hasStudio) return;
    final frame = jsonEncode({
      'type': 'overlay_clients_updated',
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'payload': {
        'total': connectedObsClientCount,
        'byProfile': obsClientsByProfile,
        'clients': obsClientDetails,
      },
    });
    _broadcastToOverlayClients(frame, studiosOnly: true);
  }

  static void _broadcastToSet(Set<WebSocket> target, String payload) {
    final dead = <WebSocket>[];
    for (final ws in target) {
      try {
        if (ws.readyState == WebSocket.open) {
          ws.add(payload);
        } else {
          dead.add(ws);
        }
      } catch (_) {
        dead.add(ws);
      }
    }
    target.removeAll(dead);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final res = request.response;
      res.headers.set('X-Content-Type-Options', 'nosniff');
      res.headers.set('Cache-Control', 'no-store');
    } on SocketException {
      return;
    } on HttpException {
      return;
    } on StateError {
      return;
    }

    if (!_isAllowedHost(request)) {
      await _sendJson(request, HttpStatus.forbidden, {'error': 'Forbidden host'});
      return;
    }

    if (!_checkRateLimit(request)) {
      await _sendJson(
        request,
        HttpStatus.tooManyRequests,
        {'error': 'Too many requests'},
        headers: const {'Retry-After': '1'},
      );
      return;
    }

    final path = request.uri.path;
    final isOverlayRoute = path == '/overlay' || path.startsWith('/overlay/');
    final authScope = isOverlayRoute ? 'overlay' : 'api';

    // Static Overlay Studio shell (no secrets embedded; saves via Bearer /api/overlay/*)
    if (path == '/overlay/studio') {
      if (request.method.toUpperCase() != 'GET') {
        await _sendJson(request, HttpStatus.methodNotAllowed, {'error': 'Method not allowed'});
        return;
      }
      await _sendResponseSafe(
        request,
        HttpStatus.ok,
        body: OverlayHtmlBuilder.buildStudioHtml(),
        contentType: ContentType.html,
        headers: const {
          'Content-Security-Policy':
              "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: https:; connect-src 'self' ws: wss:;",
        },
      );
      return;
    }

    final lockoutRemainingSeconds = _getAuthLockoutRemainingSeconds(request, scope: authScope);
    if (lockoutRemainingSeconds > 0) {
      await _sendJson(
        request,
        HttpStatus.tooManyRequests,
        {
          'error': 'Too many authentication failures. Try again later.',
          'retryAfterSeconds': lockoutRemainingSeconds,
        },
        headers: {'Retry-After': '$lockoutRemainingSeconds'},
      );
      return;
    }

    // Read-only OBS overlay routes (authenticated strictly via ?token=<overlayToken>)
    if (isOverlayRoute) {
      try {
        await _handleOverlayRequest(request);
      } catch (e) {
        debugPrint('LocalApiServer overlay error: $e');
        await _sendJson(request, HttpStatus.internalServerError, {
          'error': 'Internal server error',
        });
      }
      return;
    }

    // Enforce Bearer token authentication on every API route (including /ws)
    if (!_isAuthorized(request)) {
      _recordAuthFailure(request, scope: 'api');
      await _sendJson(request, HttpStatus.unauthorized, {'error': 'Unauthorized'});
      return;
    }
    _clearAuthFailures(request, scope: 'api');

    if (path == '/ws') {
      await _handleWebSocketUpgrade(request);
      return;
    }

    try {
      await _routeRest(request);
    } on _PayloadTooLargeException {
      await _sendJson(request, HttpStatus.requestEntityTooLarge, {
        'error': 'Payload too large (max $maxJsonBodyBytes bytes)',
      });
    } on ApiHttpException catch (e) {
      await _sendJson(request, e.statusCode, {
        'error': e.message,
        ...?e.extra,
      });
    } on FormatException {
      await _sendJson(request, HttpStatus.badRequest, {
        'error': 'Invalid JSON payload',
      });
    } on ArgumentError catch (e) {
      await _sendJson(request, HttpStatus.badRequest, {
        'error': e.message?.toString() ?? e.toString(),
      });
    } on StateError catch (e) {
      await _sendJson(request, HttpStatus.badRequest, {
        'error': e.message,
      });
    } catch (e) {
      debugPrint('LocalApiServer unhandled error: $e');
      await _sendJson(request, HttpStatus.internalServerError, {
        'error': 'Internal server error',
      });
    }
  }

  Future<void> _handleWebSocketUpgrade(HttpRequest request) async {
    final origin = request.headers.value('origin');
    if (origin != null && origin.trim().isNotEmpty && !_isAllowedOrigin(origin)) {
      await _sendResponseSafe(
        request,
        HttpStatus.forbidden,
        body: 'Forbidden WebSocket origin',
      );
      return;
    }

    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      await _sendResponseSafe(request, HttpStatus.badRequest);
      return;
    }

    _wsClients.removeWhere((ws) => ws.readyState != WebSocket.open);
    if (maxWebSocketClients > 0 &&
        _wsClients.length + _pendingWsUpgrades >= maxWebSocketClients) {
      await _sendJson(request, HttpStatus.serviceUnavailable, {
        'error': 'Too many WebSocket clients (max $maxWebSocketClients)',
      });
      return;
    }

    _pendingWsUpgrades += 1;
    final WebSocket ws;
    try {
      ws = await WebSocketTransformer.upgrade(request);
      ws.pingInterval = const Duration(seconds: 30);
      _wsClients.add(ws);
    } finally {
      _pendingWsUpgrades -= 1;
    }
    ws.listen(
      (_) {},
      onDone: () => _wsClients.remove(ws),
      onError: (_) => _wsClients.remove(ws),
      cancelOnError: true,
    );
  }

  bool _isAllowedHost(HttpRequest request) {
    final rawHost = request.headers.value(HttpHeaders.hostHeader);
    if (rawHost == null || rawHost.trim().isEmpty) return false;
    final host = _extractHostnameFromHostHeader(rawHost);
    if (host.isEmpty) return false;

    if (isLoopbackHost(host)) return true;

    final activeHost = effectiveBindHost.trim().toLowerCase();
    if (host == activeHost) return true;

    // When explicitly bound to a wildcard address (0.0.0.0 / ::), allow literal
    // local/LAN IP headers while still rejecting arbitrary DNS domain names.
    if (activeHost == '0.0.0.0' || activeHost == '::') {
      return InternetAddress.tryParse(host) != null;
    }
    return false;
  }

  static String _extractHostnameFromHostHeader(String rawHost) {
    final trimmed = rawHost.trim().toLowerCase();
    if (trimmed.startsWith('[')) {
      final closeIdx = trimmed.indexOf(']');
      if (closeIdx <= 1) return '';
      return trimmed.substring(1, closeIdx);
    }
    final colonIdx = trimmed.indexOf(':');
    if (colonIdx == -1) return trimmed;
    // If multiple colons without brackets, treat as unbracketed IPv6 literal
    if (trimmed.indexOf(':', colonIdx + 1) != -1) return trimmed;
    return trimmed.substring(0, colonIdx);
  }

  bool _isAllowedOrigin(String rawOrigin) {
    final uri = Uri.tryParse(rawOrigin.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    if (isLoopbackHost(host)) return true;
    final activeHost = effectiveBindHost.trim().toLowerCase();
    if (host == activeHost) return true;
    if (activeHost == '0.0.0.0' || activeHost == '::') {
      return InternetAddress.tryParse(host) != null;
    }
    return false;
  }

  bool _isAuthorized(HttpRequest request) {
    final authHeader = request.headers.value(HttpHeaders.authorizationHeader);
    if (authHeader == null) return false;
    const prefix = 'Bearer ';
    if (!authHeader.startsWith(prefix)) return false;
    final provided = authHeader.substring(prefix.length).trim();
    return _constantTimeEquals(provided, _activeToken);
  }

  static bool _constantTimeEquals(String a, String b) {
    final bytesA = utf8.encode(a);
    final bytesB = utf8.encode(b);
    if (bytesA.isEmpty || bytesB.isEmpty) {
      return false;
    }
    final maxLen = bytesA.length > bytesB.length ? bytesA.length : bytesB.length;
    var diff = bytesA.length ^ bytesB.length;
    for (var i = 0; i < maxLen; i++) {
      final va = i < bytesA.length ? bytesA[i] : 0;
      final vb = i < bytesB.length ? bytesB[i] : 0;
      diff |= va ^ vb;
    }
    return diff == 0;
  }

  Future<void> _routeRest(HttpRequest request) async {
    final method = request.method.toUpperCase();
    final segments = request.uri.pathSegments;

    if (method == 'GET' && segments.length == 2 && segments[0] == 'api' && segments[1] == 'status') {
      return _sendJson(request, 200, await backend.getStatus());
    }

    // --- Dexes ---
    if (segments.length == 2 && segments[0] == 'api' && segments[1] == 'dexes') {
      if (method == 'GET') {
        return _sendJson(request, 200, {'dexes': await backend.listDexes()});
      }
      if (method == 'POST') {
        final body = await _readJsonBody(request);
        final created = await backend.createDex(body);
        broadcastEvent(ApiEvent(type: ApiEventType.dexUpdated, timestamp: DateTime.now().toUtc(), payload: created));
        return _sendJson(request, 201, created);
      }
    }

    if (segments.length == 3 && segments[0] == 'api' && segments[1] == 'dexes') {
      final dexId = segments[2];
      if (method == 'PATCH') {
        final body = await _readJsonBody(request);
        final updated = await backend.updateDex(dexId, body);
        if (updated == null) return _sendJson(request, 404, {'error': 'Dex not found'});
        broadcastEvent(ApiEvent(type: ApiEventType.dexUpdated, timestamp: DateTime.now().toUtc(), payload: updated));
        return _sendJson(request, 200, updated);
      }
      if (method == 'DELETE') {
        final ok = await backend.deleteDex(dexId);
        if (!ok) return _sendJson(request, 404, {'error': 'Dex not found'});
        broadcastEvent(ApiEvent(type: ApiEventType.dexUpdated, timestamp: DateTime.now().toUtc(), payload: {'deletedId': dexId}));
        return _sendJson(request, 200, {'deleted': true});
      }
    }

    if (method == 'GET' && segments.length == 4 && segments[0] == 'api' && segments[1] == 'dexes' && segments[3] == 'entries') {
      final res = await backend.getDexEntries(segments[2]);
      if (res == null) return _sendJson(request, 404, {'error': 'Dex not found'});
      return _sendJson(request, 200, res);
    }

    if (method == 'POST' && request.uri.path == '/api/dex/mark') {
      final body = await _readJsonBody(request);
      final res = await backend.markPokemon(body);
      if (res == null) return _sendJson(request, 404, {'error': 'Dex or Pokemon not found'});
      broadcastEvent(ApiEvent(type: ApiEventType.pokemonMarked, timestamp: DateTime.now().toUtc(), payload: res));
      return _sendJson(request, 200, res);
    }

    if (method == 'POST' && request.uri.path == '/api/dex/mark-batch') {
      final body = await _readJsonBody(request);
      final dexId = body['dexId']?.toString().trim() ?? '';
      final rawItems = body['items'];
      if (dexId.isEmpty) {
        return _sendJson(request, HttpStatus.badRequest, {
          'error': 'dexId is required',
        });
      }
      if (rawItems is! List || rawItems.isEmpty || rawItems.length > 2000) {
        return _sendJson(request, HttpStatus.badRequest, {
          'error': 'items must be a non-empty list with at most 2000 entries',
        });
      }
      final res = await backend.markPokemonBatch(body);
      if (res == null) {
        return _sendJson(request, HttpStatus.notFound, {
          'error': 'Dex not found',
        });
      }
      broadcastEvent(
        ApiEvent(
          type: ApiEventType.dexUpdated,
          timestamp: DateTime.now().toUtc(),
          payload: {'dexId': dexId, 'count': res['count'] ?? 0},
        ),
      );
      return _sendJson(request, 200, res);
    }

    // --- Folders ---
    if (segments.length == 2 && segments[0] == 'api' && segments[1] == 'folders') {
      if (method == 'GET') {
        return _sendJson(request, 200, await backend.listFolders());
      }
      if (method == 'POST') {
        final body = await _readJsonBody(request);
        final created = await backend.createFolder(body['title']?.toString() ?? 'New Folder');
        broadcastEvent(ApiEvent(type: ApiEventType.folderUpdated, timestamp: DateTime.now().toUtc(), payload: created));
        return _sendJson(request, 201, created);
      }
    }
    if (method == 'DELETE' && segments.length == 3 && segments[0] == 'api' && segments[1] == 'folders') {
      final recursive = request.uri.queryParameters['recursive'] == 'true';
      final ok = await backend.deleteFolder(segments[2], recursive: recursive);
      if (!ok) return _sendJson(request, 404, {'error': 'Folder not found'});
      broadcastEvent(ApiEvent(type: ApiEventType.folderUpdated, timestamp: DateTime.now().toUtc(), payload: {'deletedId': segments[2]}));
      return _sendJson(request, 200, {'deleted': true});
    }

    // --- Pokemon Search ---
    if (method == 'GET' && request.uri.path == '/api/pokemon/search') {
      final q = request.uri.queryParameters['q'] ?? '';
      return _sendJson(request, 200, {'results': await backend.searchPokemon(q)});
    }

    // --- Shiny Hunts ---
    if (segments.length == 3 && segments[0] == 'api' && segments[1] == 'shiny' && segments[2] == 'hunts') {
      if (method == 'GET') {
        return _sendJson(request, 200, {'hunts': await backend.listShinyHunts()});
      }
      if (method == 'POST') {
        final body = await _readJsonBody(request);
        final created = await backend.createShinyHunt(body);
        broadcastEvent(ApiEvent(type: ApiEventType.huntUpdated, timestamp: DateTime.now().toUtc(), payload: created));
        return _sendJson(request, 201, created);
      }
    }
    if (segments.length == 4 && segments[0] == 'api' && segments[1] == 'shiny' && segments[2] == 'hunts') {
      final huntId = segments[3];
      if (method == 'PATCH') {
        final body = await _readJsonBody(request);
        final updated = await backend.updateShinyHunt(huntId, body);
        if (updated == null) return _sendJson(request, 404, {'error': 'Hunt not found'});
        broadcastEvent(ApiEvent(type: ApiEventType.huntUpdated, timestamp: DateTime.now().toUtc(), payload: updated));
        return _sendJson(request, 200, updated);
      }
      if (method == 'DELETE') {
        final ok = await backend.deleteShinyHunt(huntId);
        if (!ok) return _sendJson(request, 404, {'error': 'Hunt not found'});
        broadcastEvent(ApiEvent(type: ApiEventType.huntUpdated, timestamp: DateTime.now().toUtc(), payload: {'deletedId': huntId}));
        return _sendJson(request, 200, {'deleted': true});
      }
    }
    if (method == 'POST' && request.uri.path == '/api/shiny/inc') {
      final body = await _readJsonBody(request);
      final updated = await backend.incrementShinyHunt(
        huntId: body['huntId']?.toString(),
        instanceId: body['instanceId']?.toString(),
        step: (body['step'] as num?)?.toInt() ?? 1,
      );
      if (updated == null) return _sendJson(request, 404, {'error': 'No matching hunt'});
      broadcastEvent(ApiEvent(type: ApiEventType.huntUpdated, timestamp: DateTime.now().toUtc(), payload: updated));
      return _sendJson(request, 200, updated);
    }
    if (method == 'POST' && request.uri.path == '/api/shiny/phase') {
      final body = await _readJsonBody(request);
      final updated = await backend.addShinyPhase(
        huntId: body['huntId']?.toString() ?? '',
        caughtPokemonId: (body['caughtPokemonId'] as num?)?.toInt(),
        caughtPokemonName: body['caughtPokemonName']?.toString(),
        caughtFormName: body['caughtFormName']?.toString(),
        caughtGender: body['caughtGender']?.toString(),
        removeFromTargetForms: (body['removeFromTargetForms'] as bool?) ?? false,
        encounters: (body['encounters'] as num?)?.toInt(),
        caught: (body['caught'] as bool?) ?? false,
      );
      if (updated == null) return _sendJson(request, 404, {'error': 'Hunt not found'});
      broadcastEvent(ApiEvent(type: ApiEventType.huntPhaseAdded, timestamp: DateTime.now().toUtc(), payload: updated));
      return _sendJson(request, 200, updated);
    }

    // --- Event Dex & Collector Instances ---
    if (method == 'GET' && segments.length == 2 && segments[0] == 'api' && segments[1] == 'events') {
      final events = await backend.listEvents(query: request.uri.queryParameters);
      return _sendJson(request, 200, {'events': events});
    }
    if (method == 'GET' && segments.length == 3 && segments[0] == 'api' && segments[1] == 'events') {
      final eventId = segments[2];
      final ev = await backend.getEventById(eventId);
      if (ev == null) return _sendJson(request, 404, {'error': 'Event not found'});
      return _sendJson(request, 200, ev);
    }
    if (segments.length == 4 &&
        segments[0] == 'api' &&
        segments[1] == 'dexes' &&
        segments[3] == 'event-instances') {
      final dexId = segments[2];
      if (method == 'GET') {
        final evFilter = request.uri.queryParameters['event_id'];
        final items = await backend.listEventInstances(dexId, eventId: evFilter);
        return _sendJson(request, 200, {'instances': items});
      }
      if (method == 'POST') {
        final body = await _readJsonBody(request);
        final created = await backend.createEventInstance(dexId, body);
        broadcastEvent(ApiEvent(
          type: ApiEventType.eventInstancesUpdated,
          timestamp: DateTime.now().toUtc(),
          payload: created,
        ));
        return _sendJson(request, 201, created);
      }
    }
    if (segments.length == 5 &&
        segments[0] == 'api' &&
        segments[1] == 'dexes' &&
        segments[3] == 'event-instances') {
      final dexId = segments[2];
      final instanceId = segments[4];
      if (method == 'PUT' || method == 'PATCH') {
        final body = await _readJsonBody(request);
        final updated = await backend.updateEventInstance(dexId, instanceId, body);
        if (updated == null) {
          return _sendJson(request, 404, {'error': 'Event instance not found'});
        }
        broadcastEvent(ApiEvent(
          type: ApiEventType.eventInstancesUpdated,
          timestamp: DateTime.now().toUtc(),
          payload: updated,
        ));
        return _sendJson(request, 200, updated);
      }
      if (method == 'DELETE') {
        final deleted = await backend.deleteEventInstance(dexId, instanceId);
        if (!deleted) {
          return _sendJson(request, 404, {'error': 'Event instance not found'});
        }
        broadcastEvent(ApiEvent(
          type: ApiEventType.eventInstancesUpdated,
          timestamp: DateTime.now().toUtc(),
          payload: {'dexId': dexId, 'instanceId': instanceId, 'deleted': true},
        ));
        return _sendJson(request, 200, {'deleted': true});
      }
    }

    // --- Export / Sync / Settings ---
    if (method == 'GET' && request.uri.path == '/api/export') {
      final format = request.uri.queryParameters['format'] ?? 'json';
      final includeMetadata =
          request.uri.queryParameters['include_metadata'] == 'true';
      return _sendJson(
        request,
        200,
        await backend.exportData(
          format: format,
          includeMetadata: includeMetadata,
        ),
      );
    }
    if (method == 'POST' && request.uri.path == '/api/sync') {
      final res = await backend.triggerSync();
      broadcastEvent(ApiEvent(type: ApiEventType.syncCompleted, timestamp: DateTime.now().toUtc(), payload: res));
      return _sendJson(request, 200, res);
    }
    if (request.uri.path == '/api/settings') {
      if (method == 'GET') {
        return _sendJson(request, 200, await backend.getSettings());
      }
      if (method == 'PATCH') {
        final body = await _readJsonBody(request);
        final updated = await backend.updateSettings(body);
        broadcastEvent(ApiEvent(type: ApiEventType.settingsChanged, timestamp: DateTime.now().toUtc(), payload: updated));
        return _sendJson(request, 200, updated);
      }
    }

    // --- Tracker Remote Control ---
    if (method == 'GET' && request.uri.path == '/api/tracker/status') {
      return _sendJson(request, 200, await backend.getTrackerStatus());
    }
    if (method == 'GET' && request.uri.path == '/api/tracker/windows') {
      return _sendJson(request, 200, {'windows': await backend.listTrackerWindows()});
    }
    if (method == 'POST' && request.uri.path == '/api/tracker/start') {
      final body = await _readJsonBody(request);
      final res = await backend.startTracker(body);
      broadcastEvent(ApiEvent(type: ApiEventType.trackerEvent, timestamp: DateTime.now().toUtc(), payload: res));
      return _sendJson(request, 200, res);
    }
    if (method == 'POST' && request.uri.path == '/api/tracker/stop') {
      final res = await backend.stopTracker();
      broadcastEvent(ApiEvent(type: ApiEventType.trackerEvent, timestamp: DateTime.now().toUtc(), payload: res));
      return _sendJson(request, 200, res);
    }
    if (method == 'POST' && request.uri.path == '/api/tracker/focus') {
      final body = await _readJsonBody(request);
      final validationError = _validateTrackerFocusBody(body);
      if (validationError != null) {
        return _sendJson(request, 400, {'error': validationError});
      }
      final res = await backend.pushTrackerFocus(body);
      broadcastEvent(ApiEvent(type: ApiEventType.trackerEvent, timestamp: DateTime.now().toUtc(), payload: res));
      return _sendJson(request, 200, res);
    }

    // --- Overlay Studio Admin Routes (Bearer apiToken required) ---
    if (method == 'GET' && request.uri.path == '/api/overlay/presets') {
      final presets = OverlayPresets.defaults();
      return _sendJson(request, 200, {
        'presets': presets.map((p) => p.toJson()).toList(),
      });
    }
    if (method == 'GET' && request.uri.path == '/api/overlay/profiles') {
      final profiles = await _overlayStore.loadProfiles();
      return _sendJson(request, 200, {
        'profiles': profiles.map((p) => p.toJson()).toList(),
      });
    }
    if (method == 'POST' && request.uri.path == '/api/overlay/profiles/import') {
      final body = await _readJsonBody(request);
      final rawJson = body['rawJson'] is String
          ? body['rawJson'] as String
          : jsonEncode(body);
      final imported = await _overlayStore.importProfilesJson(rawJson);
      onOverlayProfilesChanged?.call();
      broadcastEvent(
        ApiEvent(
          type: ApiEventType.overlayConfigUpdated,
          timestamp: DateTime.now().toUtc(),
          payload: {'imported': true, 'count': imported.length},
        ),
      );
      return _sendJson(request, 200, {
        'profiles': imported.map((p) => p.toJson()).toList(),
      });
    }
    if (segments.length == 4 &&
        segments[0] == 'api' &&
        segments[1] == 'overlay' &&
        segments[2] == 'profiles') {
      final profileId = segments[3];
      if (!OverlayProfile.isValidProfileId(profileId)) {
        return _sendJson(request, 400, {'error': 'Invalid overlay profile ID'});
      }
      if (method == 'PUT') {
        final body = await _readJsonBody(request);
        body['id'] = profileId;
        final saved = await _overlayStore.saveProfile(OverlayProfile.fromJson(body));
        onOverlayProfilesChanged?.call();
        broadcastEvent(
          ApiEvent(
            type: ApiEventType.overlayConfigUpdated,
            timestamp: DateTime.now().toUtc(),
            payload: {'profileId': saved.id, 'profile': saved.toJson()},
          ),
        );
        return _sendJson(request, 200, saved.toJson());
      }
      if (method == 'DELETE') {
        final deleted = await _overlayStore.deleteProfile(profileId);
        if (!deleted) {
          return _sendJson(request, 404, {'error': 'Overlay profile not found'});
        }
        onOverlayProfilesChanged?.call();
        broadcastEvent(
          ApiEvent(
            type: ApiEventType.overlayConfigUpdated,
            timestamp: DateTime.now().toUtc(),
            payload: {'profileId': profileId, 'deleted': true},
          ),
        );
        return _sendJson(request, 200, {'deleted': true});
      }
    }
    if (method == 'POST' && request.uri.path == '/api/overlay/token/rotate') {
      final newToken = await rotateOverlayToken();
      return _sendJson(request, 200, {'overlayToken': newToken});
    }

    return _sendJson(request, 404, {'error': 'Not found'});
  }

  bool _isOverlayTokenAuthorized(HttpRequest request) {
    final provided = request.uri.queryParameters['token']?.trim() ?? '';
    return _constantTimeEquals(provided, _overlayToken);
  }

  Future<void> _handleOverlayRequest(HttpRequest request) async {
    if (request.method.toUpperCase() != 'GET') {
      await _sendJson(request, HttpStatus.methodNotAllowed, {'error': 'Method not allowed'});
      return;
    }

    if (!_isOverlayTokenAuthorized(request)) {
      _recordAuthFailure(request, scope: 'overlay');
      await _sendJson(request, HttpStatus.unauthorized, {'error': 'Unauthorized'});
      return;
    }
    _clearAuthFailures(request, scope: 'overlay');

    final rawPath = request.uri.path;

    // 1. Read-only WebSocket
    if (rawPath == '/overlay/ws') {
      await _handleOverlayWebSocketUpgrade(request);
      return;
    }

    // 2. Read-only live snapshot
    if (rawPath == '/overlay/api/snapshot') {
      _overlayWsClients.removeWhere((ws, _) => ws.readyState != WebSocket.open);
      final profiles = await _overlayStore.loadProfiles();
      final snapshot = await OverlaySnapshotBuilder.build(
        backend: backend,
        profiles: profiles,
        overlayToken: _overlayToken,
        obsClientTotal: connectedObsClientCount,
        obsClientsByProfile: obsClientsByProfile,
        obsClientDetails: obsClientDetails,
      );
      await _sendJson(request, HttpStatus.ok, snapshot);
      return;
    }

    // 2b. Read-only single profile JSON (for in-place live hot-reload)
    if (rawPath.startsWith('/overlay/api/profile/')) {
      final profileId = rawPath.substring('/overlay/api/profile/'.length);
      if (profileId.contains('/') || !OverlayProfile.isValidProfileId(profileId)) {
        await _sendJson(request, HttpStatus.badRequest, {'error': 'Invalid overlay profile ID'});
        return;
      }
      final profile = await _overlayStore.getProfile(profileId);
      if (profile == null) {
        await _sendJson(request, HttpStatus.notFound, {'error': 'Overlay profile not found'});
        return;
      }
      await _sendJson(request, HttpStatus.ok, profile.toJson());
      return;
    }

    // 3. Offline-first sprite proxy with strict path traversal protection
    if (rawPath.startsWith('/overlay/sprite/')) {
      await _handleOverlaySprite(request);
      return;
    }

    // 4. Overlay HTML page (`/overlay` or `/overlay/<profileId>`)
    String profileId = OverlayPresets.defaultProfileId;
    if (rawPath != '/overlay' && rawPath != '/overlay/') {
      final rest = rawPath.substring('/overlay/'.length);
      if (rest.contains('/') || !OverlayProfile.isValidProfileId(rest)) {
        await _sendJson(request, HttpStatus.badRequest, {'error': 'Invalid overlay profile ID'});
        return;
      }
      profileId = rest;
    }

    var profile = await _overlayStore.getProfile(profileId);
    if (profile == null && rawPath == '/overlay') {
      final all = await _overlayStore.loadProfiles();
      profile = all.firstOrNull;
    }
    if (profile == null) {
      await _sendJson(request, HttpStatus.notFound, {'error': 'Overlay profile not found'});
      return;
    }

    final html = OverlayHtmlBuilder.buildOverlayHtml(
      profile: profile,
      overlayToken: _overlayToken,
    );
    await _sendResponseSafe(
      request,
      HttpStatus.ok,
      body: html,
      contentType: ContentType.html,
      headers: const {
        'Content-Security-Policy':
            "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: https:; connect-src 'self' ws: wss:;",
      },
    );
  }

  Future<void> _handleOverlayWebSocketUpgrade(HttpRequest request) async {
    final origin = request.headers.value('origin');
    if (origin != null && origin.trim().isNotEmpty && !_isAllowedOrigin(origin)) {
      await _sendResponseSafe(
        request,
        HttpStatus.forbidden,
        body: 'Forbidden WebSocket origin',
      );
      return;
    }
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      await _sendResponseSafe(request, HttpStatus.badRequest);
      return;
    }
    _overlayWsClients.removeWhere((ws, _) => ws.readyState != WebSocket.open);
    if (maxWebSocketClients > 0 &&
        _overlayWsClients.length + _pendingWsUpgrades >= maxWebSocketClients) {
      await _sendJson(request, HttpStatus.serviceUnavailable, {
        'error': 'Too many WebSocket clients (max $maxWebSocketClients)',
      });
      return;
    }
    final isStudio = request.uri.queryParameters['client']?.trim().toLowerCase() == 'studio';
    final rawProfileId = request.uri.queryParameters['profileId']?.trim() ?? '';
    final profileId = (!isStudio && OverlayProfile.isValidProfileId(rawProfileId))
        ? rawProfileId
        : null;
    final parsedVw = int.tryParse(request.uri.queryParameters['vw']?.trim() ?? '');
    final parsedVh = int.tryParse(request.uri.queryParameters['vh']?.trim() ?? '');
    final hasValidViewport = !isStudio &&
        parsedVw != null &&
        parsedVh != null &&
        parsedVw >= 1 &&
        parsedVw <= 15360 &&
        parsedVh >= 1 &&
        parsedVh <= 15360;
    _pendingWsUpgrades += 1;
    final WebSocket ws;
    try {
      ws = await WebSocketTransformer.upgrade(request);
      ws.pingInterval = const Duration(seconds: 30);
      _overlayWsClients[ws] = _OverlayWsClientInfo(
        isStudio: isStudio,
        profileId: profileId,
        viewportWidth: hasValidViewport ? parsedVw : null,
        viewportHeight: hasValidViewport ? parsedVh : null,
      );
      if (!isStudio) {
        _broadcastObsClientsToStudios();
      }
    } finally {
      _pendingWsUpgrades -= 1;
    }
    void handleDisconnect() {
      final removed = _overlayWsClients.remove(ws);
      if (removed != null && !removed.isStudio) {
        _broadcastObsClientsToStudios();
      }
    }
    // Strictly read-only: ignore all incoming client messages
    ws.listen(
      (_) {},
      onDone: handleDisconnect,
      onError: (_) => handleDisconnect(),
      cancelOnError: true,
    );
  }

  Future<void> _handleOverlaySprite(HttpRequest request) async {
    // Inspect the raw percent-encoded path before normalization to catch traversal.
    final rawUriStr = request.uri.toString();
    final qIdx = rawUriStr.indexOf('?');
    final rawEncodedPath = qIdx >= 0 ? rawUriStr.substring(0, qIdx) : rawUriStr;
    final lowerRaw = rawEncodedPath.toLowerCase();
    if (lowerRaw.contains('%2e') ||
        lowerRaw.contains('%5c') ||
        lowerRaw.contains('%2f') ||
        rawEncodedPath.contains('..') ||
        rawEncodedPath.contains(r'\')) {
      await _sendJson(request, HttpStatus.forbidden, {'error': 'Invalid sprite path'});
      return;
    }

    const prefix = '/overlay/sprite/';
    if (!request.uri.path.startsWith(prefix)) {
      await _sendJson(request, HttpStatus.badRequest, {'error': 'Invalid sprite path'});
      return;
    }
    final relPath = request.uri.path.substring(prefix.length);
    if (relPath.isEmpty ||
        !RegExp(r'^[a-zA-Z0-9._/-]+$').hasMatch(relPath) ||
        relPath.contains(':') ||
        relPath.contains('..') ||
        relPath.contains(r'\') ||
        relPath.startsWith('/')) {
      await _sendJson(request, HttpStatus.forbidden, {'error': 'Invalid sprite path'});
      return;
    }
    final segments = relPath.split('/');
    if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) {
      await _sendJson(request, HttpStatus.forbidden, {'error': 'Invalid sprite path'});
      return;
    }
    if (segments.first != 'pokemon' && segments.first != 'items') {
      await _sendJson(request, HttpStatus.forbidden, {'error': 'Unsupported sprite prefix'});
      return;
    }
    final ext = p.extension(relPath).toLowerCase();
    final mime = switch (ext) {
      '.png' => 'image/png',
      '.gif' => 'image/gif',
      '.webp' => 'image/webp',
      '.svg' => 'image/svg+xml',
      _ => null,
    };
    if (mime == null) {
      await _sendJson(request, HttpStatus.badRequest, {'error': 'Unsupported sprite extension'});
      return;
    }

    final cacheRoot = p.normalize(p.absolute(p.join(databaseDirectory, 'image_cache')));
    final targetPath = p.normalize(p.absolute(p.joinAll([cacheRoot, ...segments])));
    if (!p.isWithin(cacheRoot, targetPath)) {
      await _sendJson(request, HttpStatus.forbidden, {'error': 'Invalid sprite path'});
      return;
    }

    final file = File(targetPath);
    if (file.existsSync()) {
      try {
        final bytes = await file.readAsBytes();
        final res = request.response;
        res.statusCode = HttpStatus.ok;
        res.headers.contentType = ContentType.parse(mime);
        res.headers.set('Cache-Control', 'public, max-age=3600');
        if (ext == '.svg') {
          res.headers.set('Content-Security-Policy', "default-src 'none'; sandbox");
        }
        res.add(bytes);
        await res.close();
        return;
      } on SocketException {
        return;
      } on HttpException {
        return;
      } on StateError {
        return;
      }
    }

    // Fallback redirect to PokéAPI sprites CDN when not cached offline
    final redirectUrl = '${OfflineImageStore.pokeApiSpritesPrefix}$relPath';
    try {
      final res = request.response;
      res.statusCode = HttpStatus.found;
      res.headers.set(HttpHeaders.locationHeader, redirectUrl);
      await res.close();
    } on SocketException {
      return;
    } on HttpException {
      return;
    } on StateError {
      return;
    }
  }

  String? _validateTrackerFocusBody(Map<String, dynamic> body) {
    final rawEnemies = body['enemies'];
    if (rawEnemies != null && rawEnemies is! List) {
      return 'enemies must be a JSON array';
    }
    final enemiesList = rawEnemies as List? ?? const [];
    if (enemiesList.length > 5) {
      return 'At most 5 focus enemies allowed';
    }
    for (final item in enemiesList) {
      if (item is! Map) {
        return 'Each enemy entry must be an object';
      }
      final pid = item['pokemonId'];
      if (pid is! int || pid <= 0) {
        return 'Each enemy requires a positive integer pokemonId';
      }
    }
    return null;
  }

  /// Processes queued, token-authenticated Lua tracker spool files (`*.json`)
  /// from [luaSpoolDirectory] so emulators without HTTP header support
  /// (BizHawk, DeSmuME) can communicate with PKScope securely without setup.
  @visibleForTesting
  Future<int> processLuaSpoolOnce() async {
    if (!isRunning || !enableLuaSpool || _isProcessingLuaSpool) {
      return 0;
    }
    _isProcessingLuaSpool = true;
    var processed = 0;
    try {
      final dir = luaSpoolDirectory;
      if (!await dir.exists()) return 0;

      final jsonFiles = <File>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name.endsWith('.json')) {
          jsonFiles.add(entity);
        }
      }
      if (jsonFiles.isEmpty) return 0;

      jsonFiles.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
      final batch = jsonFiles.length > maxLuaSpoolFilesPerTick
          ? jsonFiles.sublist(0, maxLuaSpoolFilesPerTick)
          : jsonFiles;

      for (final file in batch) {
        try {
          if (await file.length() > maxLuaSpoolFileBytes) {
            continue;
          }
          final raw = await file.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is! Map) continue;

          final token = decoded['token']?.toString().trim() ?? '';
          if (!_constantTimeEquals(token, _activeToken)) continue;

          final path = decoded['path']?.toString().trim() ?? '';
          final rawPayload = decoded['payload'];
          if (rawPayload != null && rawPayload is! Map) continue;
          final payload = rawPayload is Map
              ? Map<String, dynamic>.from(rawPayload)
              : <String, dynamic>{};

          final handled = await _dispatchLuaSpoolEvent(path, payload);
          if (handled) {
            processed += 1;
          }
        } catch (e) {
          debugPrint('LocalApiServer Lua spool error (${p.basename(file.path)}): $e');
        } finally {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
      return processed;
    } catch (e) {
      debugPrint('LocalApiServer Lua spool scan error: $e');
      return processed;
    } finally {
      _isProcessingLuaSpool = false;
    }
  }

  Future<bool> _dispatchLuaSpoolEvent(
    String path,
    Map<String, dynamic> payload,
  ) async {
    switch (path) {
      case '/api/shiny/inc':
        final updated = await backend.incrementShinyHunt(
          huntId: payload['huntId']?.toString(),
          instanceId: payload['instanceId']?.toString(),
          step: (payload['step'] as num?)?.toInt() ?? 1,
        );
        if (updated == null) return false;
        broadcastEvent(
          ApiEvent(
            type: ApiEventType.huntUpdated,
            timestamp: DateTime.now().toUtc(),
            payload: updated,
          ),
        );
        return true;

      case '/api/shiny/phase':
        final updated = await backend.addShinyPhase(
          huntId: payload['huntId']?.toString() ?? '',
          caughtPokemonId: (payload['caughtPokemonId'] as num?)?.toInt(),
          caughtPokemonName: payload['caughtPokemonName']?.toString(),
          caughtFormName: payload['caughtFormName']?.toString(),
          caughtGender: payload['caughtGender']?.toString(),
          removeFromTargetForms: (payload['removeFromTargetForms'] as bool?) ?? false,
          encounters: (payload['encounters'] as num?)?.toInt(),
          caught: (payload['caught'] as bool?) ?? false,
        );
        if (updated == null) return false;
        broadcastEvent(
          ApiEvent(
            type: ApiEventType.huntPhaseAdded,
            timestamp: DateTime.now().toUtc(),
            payload: updated,
          ),
        );
        return true;

      case '/api/dex/mark':
        final res = await backend.markPokemon(payload);
        if (res == null) return false;
        broadcastEvent(
          ApiEvent(
            type: ApiEventType.pokemonMarked,
            timestamp: DateTime.now().toUtc(),
            payload: res,
          ),
        );
        return true;

      case '/api/tracker/focus':
        final validationError = _validateTrackerFocusBody(payload);
        if (validationError != null) return false;
        final res = await backend.pushTrackerFocus(payload);
        broadcastEvent(
          ApiEvent(
            type: ApiEventType.trackerEvent,
            timestamp: DateTime.now().toUtc(),
            payload: res,
          ),
        );
        return true;

      default:
        return false;
    }
  }

  Future<Map<String, dynamic>> _readJsonBody(HttpRequest request) async {
    if (request.contentLength > maxJsonBodyBytes) {
      throw _PayloadTooLargeException();
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      if (builder.length + chunk.length > maxJsonBodyBytes) {
        throw _PayloadTooLargeException();
      }
      builder.add(chunk);
    }
    final raw = utf8.decode(builder.takeBytes()).trim();
    if (raw.isEmpty) return const {};
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw FormatException('Invalid JSON body: ${e.message}');
    }
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw const FormatException('JSON body must be an object.');
  }

  int _getAuthLockoutRemainingSeconds(HttpRequest request, {String scope = 'api'}) {
    if (maxAuthFailuresPerWindow <= 0) return 0;
    final ip = request.connectionInfo?.remoteAddress.address ?? 'unknown';
    final state = _authFailureStates['$scope:$ip'];
    if (state == null || state.lockoutUntilMs <= 0) return 0;
    final nowMs = _clock().millisecondsSinceEpoch;
    final remainingMs = state.lockoutUntilMs - nowMs;
    if (remainingMs <= 0) {
      state.lockoutUntilMs = 0;
      return 0;
    }
    return (remainingMs / 1000).ceil();
  }

  void _recordAuthFailure(HttpRequest request, {String scope = 'api'}) {
    if (maxAuthFailuresPerWindow <= 0) return;
    final ip = request.connectionInfo?.remoteAddress.address ?? 'unknown';
    final key = '$scope:$ip';
    final nowMs = _clock().millisecondsSinceEpoch;
    final windowMs = authFailureWindow.inMilliseconds;
    final staleThresholdMs = windowMs + maxAuthLockout.inMilliseconds;

    if (_authFailureStates.length > 256) {
      _authFailureStates.removeWhere(
        (_, s) => nowMs - s.windowStartMs >= staleThresholdMs && s.lockoutUntilMs <= nowMs,
      );
    }

    final state = _authFailureStates[key];
    if (state == null) {
      final initialState = _AuthFailureState(nowMs, 1, 0, 0);
      _authFailureStates[key] = initialState;
      if (initialState.failureCount >= maxAuthFailuresPerWindow) {
        _armAuthLockout(initialState, nowMs);
      }
      return;
    }

    if (nowMs - state.windowStartMs >= staleThresholdMs) {
      state.lockoutStrikes = 0;
      state.windowStartMs = nowMs;
      state.failureCount = 1;
    } else if (nowMs - state.windowStartMs >= windowMs) {
      state.windowStartMs = nowMs;
      state.failureCount = 1;
    } else {
      state.failureCount += 1;
    }

    if (state.failureCount >= maxAuthFailuresPerWindow) {
      _armAuthLockout(state, nowMs);
    }
  }

  void _armAuthLockout(_AuthFailureState state, int nowMs) {
    final baseMs = initialAuthLockout.inMilliseconds;
    final capMs = maxAuthLockout.inMilliseconds;
    final multiplier = 1 << state.lockoutStrikes.clamp(0, 10);
    final rawMs = baseMs * multiplier;
    final lockoutMs = rawMs.clamp(baseMs, capMs);
    state.lockoutUntilMs = nowMs + lockoutMs;
    state.lockoutStrikes += 1;
    state.failureCount = 0;
    state.windowStartMs = nowMs;
  }

  void _clearAuthFailures(HttpRequest request, {String scope = 'api'}) {
    final ip = request.connectionInfo?.remoteAddress.address ?? 'unknown';
    _authFailureStates.remove('$scope:$ip');
  }

  bool _checkRateLimit(HttpRequest request) {
    if (maxRequestsPerSecond <= 0) return true;
    final ip = request.connectionInfo?.remoteAddress.address ?? 'unknown';
    final nowMs = _clock().millisecondsSinceEpoch;
    final win = _rateWindows[ip];
    if (win == null || nowMs - win.windowStartMs >= 1000) {
      if (_rateWindows.length > 256) {
        _rateWindows.removeWhere((_, w) => nowMs - w.windowStartMs >= 2000);
      }
      _rateWindows[ip] = _RateWindow(nowMs, 1);
      return true;
    }
    win.count += 1;
    return win.count <= maxRequestsPerSecond;
  }

  Future<void> _sendResponseSafe(
    HttpRequest request,
    int statusCode, {
    String? body,
    ContentType? contentType,
    Map<String, String>? headers,
  }) async {
    try {
      final res = request.response;
      res.statusCode = statusCode;
      if (contentType != null) {
        res.headers.contentType = contentType;
      }
      if (headers != null) {
        headers.forEach(res.headers.set);
      }
      if (body != null) {
        res.write(body);
      }
      await res.close();
    } on SocketException {
      // Client disconnected before response finished writing.
    } on HttpException {
      // Client aborted connection mid-response.
    } on StateError {
      // Response headers/stream already closed.
    }
  }

  Future<void> _sendJson(
    HttpRequest request,
    int statusCode,
    Map<String, dynamic> body, {
    Map<String, String>? headers,
  }) => _sendResponseSafe(
    request,
    statusCode,
    body: jsonEncode(body),
    contentType: ContentType.json,
    headers: headers,
  );
}
