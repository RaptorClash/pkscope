import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:universal_io/io.dart';

class _PayloadTooLargeException implements Exception {}

class _RateWindow {
  int windowStartMs;
  int count;
  _RateWindow(this.windowStartMs, this.count);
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
    int? encounters,
    bool caught = false,
  });

  Future<Map<String, dynamic>> exportData({String format = 'json'});
  Future<Map<String, dynamic>> triggerSync();
  Future<Map<String, dynamic>> getSettings();
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body);

  Future<Map<String, dynamic>> getTrackerStatus();
  Future<List<Map<String, dynamic>>> listTrackerWindows();
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body);
  Future<Map<String, dynamic>> stopTracker();
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body);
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

  final LocalApiBackend backend;
  final String databaseDirectory;
  final int requestedPort;
  final String bindHost;
  final bool allowLan;
  final String? customToken;
  final int maxRequestsPerSecond;

  HttpServer? _server;
  String _activeToken = '';
  final Set<WebSocket> _wsClients = {};
  final Map<String, _RateWindow> _rateWindows = {};
  late final ServerSessionStore _sessionStore;

  LocalApiServer({
    required this.backend,
    required this.databaseDirectory,
    this.requestedPort = AppIdentity.defaultApiPort,
    int? port,
    this.bindHost = '',
    this.allowLan = false,
    this.customToken,
    this.maxRequestsPerSecond = 120,
  }) : _requestedPort = port ?? requestedPort {
    _sessionStore = ServerSessionStore(databaseDirectory: databaseDirectory);
  }

  final int _requestedPort;

  bool get isRunning => _server != null;
  int get port => _server?.port ?? _requestedPort;
  String get activeToken => _activeToken;
  int get connectedClientCount => _wsClients.length;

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
    if ((allowLan || !isLoopbackHost(targetHost)) && custom.isEmpty) {
      throw ArgumentError(
        'Non-loopback or LAN binding ($targetHost) requires a non-empty custom Auth Token for security.',
      );
    }

    _activeToken = custom.isNotEmpty
        ? custom
        : ServerSessionStore.generateSecureToken();

    final parsedAddr = InternetAddress.tryParse(targetHost);
    if (parsedAddr == null) {
      throw ArgumentError('Invalid bind IP address "$targetHost".');
    }

    HttpServer? bound;
    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        bound = await HttpServer.bind(parsedAddr, _requestedPort);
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

    _server!.listen(
      _handleRequest,
      onError: (Object err) => debugPrint('LocalApiServer error: $err'),
    );
  }

  Future<void> stop() async {
    final sockets = List<WebSocket>.from(_wsClients);
    _wsClients.clear();
    for (final ws in sockets) {
      try {
        await ws.close();
      } catch (_) {}
    }

    final srv = _server;
    _server = null;
    if (srv != null) {
      await srv.close(force: true);
    }
    await _sessionStore.clearSession(expectedPid: pid);
  }

  /// Pushes a structured [ApiEvent] to all connected WebSocket clients.
  void broadcastEvent(ApiEvent event) {
    if (_wsClients.isEmpty) return;
    final payload = event.toJsonString();
    final dead = <WebSocket>[];
    for (final ws in _wsClients) {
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
    _wsClients.removeAll(dead);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final res = request.response;
    res.headers.set('X-Content-Type-Options', 'nosniff');
    res.headers.set('Cache-Control', 'no-store');

    if (!_isAllowedHost(request)) {
      res.statusCode = HttpStatus.forbidden;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'error': 'Forbidden host'}));
      await res.close();
      return;
    }

    if (!_checkRateLimit(request)) {
      res.statusCode = HttpStatus.tooManyRequests;
      res.headers.set('Retry-After', '1');
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'error': 'Too many requests'}));
      await res.close();
      return;
    }

    // Enforce Bearer token authentication on every route (including /ws)
    if (!_isAuthorized(request)) {
      res.statusCode = HttpStatus.unauthorized;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'error': 'Unauthorized'}));
      await res.close();
      return;
    }

    final path = request.uri.path;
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
      request.response.statusCode = HttpStatus.forbidden;
      request.response.write('Forbidden WebSocket origin');
      await request.response.close();
      return;
    }

    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    final ws = await WebSocketTransformer.upgrade(request);
    ws.pingInterval = const Duration(seconds: 30);
    _wsClients.add(ws);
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
        encounters: (body['encounters'] as num?)?.toInt(),
        caught: (body['caught'] as bool?) ?? false,
      );
      if (updated == null) return _sendJson(request, 404, {'error': 'Hunt not found'});
      broadcastEvent(ApiEvent(type: ApiEventType.huntPhaseAdded, timestamp: DateTime.now().toUtc(), payload: updated));
      return _sendJson(request, 200, updated);
    }

    // --- Export / Sync / Settings ---
    if (method == 'GET' && request.uri.path == '/api/export') {
      final format = request.uri.queryParameters['format'] ?? 'json';
      return _sendJson(request, 200, await backend.exportData(format: format));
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
      final rawEnemies = body['enemies'];
      if (rawEnemies != null && rawEnemies is! List) {
        return _sendJson(request, 400, {'error': 'enemies must be a JSON array'});
      }
      final enemiesList = rawEnemies as List? ?? const [];
      if (enemiesList.length > 5) {
        return _sendJson(request, 400, {'error': 'At most 5 focus enemies allowed'});
      }
      for (final item in enemiesList) {
        if (item is! Map) {
          return _sendJson(request, 400, {'error': 'Each enemy entry must be an object'});
        }
        final pid = item['pokemonId'];
        if (pid is! int || pid <= 0) {
          return _sendJson(request, 400, {'error': 'Each enemy requires a positive integer pokemonId'});
        }
      }
      final res = await backend.pushTrackerFocus(body);
      broadcastEvent(ApiEvent(type: ApiEventType.trackerEvent, timestamp: DateTime.now().toUtc(), payload: res));
      return _sendJson(request, 200, res);
    }

    return _sendJson(request, 404, {'error': 'Not found'});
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

  bool _checkRateLimit(HttpRequest request) {
    if (maxRequestsPerSecond <= 0) return true;
    final ip = request.connectionInfo?.remoteAddress.address ?? 'unknown';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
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

  Future<void> _sendJson(
    HttpRequest request,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    final res = request.response;
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }
}
