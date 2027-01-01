import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:universal_io/io.dart';
import '../identity/app_identity.dart';
import 'api_events.dart';
import 'server_session_store.dart';

/// Exception thrown when the local PKScope API server rejects or fails a call.
class ApiClientException implements Exception {
  final int statusCode;
  final String message;

  ApiClientException(this.statusCode, this.message);

  @override
  String toString() => 'ApiClientException($statusCode): $message';
}

/// Authenticated pure-Dart REST + WebSocket client for communicating with a running
/// PKScope GUI instance.
class PKScopeApiClient {
  final Uri baseUri;
  final String token;
  final Duration requestTimeout;
  final int maxRateLimitRetries;
  final Duration Function(int attempt, int? retryAfterSeconds)? retryDelay;
  final http.Client _http;
  final bool _ownsHttpClient;

  PKScopeApiClient({
    required this.baseUri,
    required this.token,
    this.requestTimeout = const Duration(seconds: 10),
    this.maxRateLimitRetries = 3,
    this.retryDelay,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  /// Discovers a running local GUI server via `.runtime/server_session.json` or environment vars.
  static Future<PKScopeApiClient?> discover({
    required String databaseDirectory,
    Duration pingTimeout = const Duration(milliseconds: 500),
    Map<String, String>? environmentOverride,
  }) async {
    final env = environmentOverride ?? Platform.environment;
    final envUrl = env[AppIdentity.apiUrlEnvVar];
    final envToken = env[AppIdentity.tokenEnvVar];
    if (envUrl != null && envUrl.trim().isNotEmpty && envToken != null && envToken.isNotEmpty) {
      final parsedEnvUri = Uri.tryParse(envUrl.trim());
      if (parsedEnvUri != null &&
          (parsedEnvUri.scheme == 'http' || parsedEnvUri.scheme == 'https') &&
          parsedEnvUri.host.isNotEmpty) {
        final client = PKScopeApiClient(baseUri: parsedEnvUri, token: envToken);
        var returned = false;
        try {
          if (await client.ping(timeout: pingTimeout)) {
            returned = true;
            return client;
          }
        } finally {
          if (!returned) client.close();
        }
      }
    }

    final store = ServerSessionStore(databaseDirectory: databaseDirectory);
    final session = await store.readSession();
    if (session == null) return null;

    final client = PKScopeApiClient(
      baseUri: session.baseUri,
      token: session.token,
    );
    var returned = false;
    try {
      if (await client.ping(timeout: pingTimeout)) {
        returned = true;
        return client;
      }
    } finally {
      if (!returned) client.close();
    }
    return null;
  }

  Map<String, String> get _headers => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Uri _endpoint(String path, [Map<String, String>? query]) => baseUri.replace(
    path: path,
    queryParameters: query != null && query.isNotEmpty ? query : null,
  );

  Future<bool> ping({
    Duration timeout = const Duration(milliseconds: 500),
  }) async {
    try {
      final res = await _http
          .get(_endpoint('/api/status'), headers: _headers)
          .timeout(timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> getStatus() => _getJson('/api/status');

  Future<List<Map<String, dynamic>>> listDexes() async {
    final data = await _getJson('/api/dexes');
    return _mapList(data['dexes']);
  }

  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body) =>
      _postJson('/api/dexes', body);

  Future<Map<String, dynamic>> updateDex(String dexId, Map<String, dynamic> body) =>
      _patchJson('/api/dexes/$dexId', body);

  Future<void> deleteDex(String dexId) => _delete('/api/dexes/$dexId');

  Future<Map<String, dynamic>> getDexEntries(String dexId) =>
      _getJson('/api/dexes/$dexId/entries');

  Future<Map<String, dynamic>> markPokemon(Map<String, dynamic> body) =>
      _postJson('/api/dex/mark', body);

  Future<Map<String, dynamic>> markPokemonBatch(Map<String, dynamic> body) =>
      _postJson('/api/dex/mark-batch', body);

  Future<Map<String, dynamic>> listFolders() => _getJson('/api/folders');

  Future<Map<String, dynamic>> createFolder(String title) =>
      _postJson('/api/folders', {'title': title});

  Future<void> deleteFolder(String folderId, {bool recursive = false}) =>
      _delete('/api/folders/$folderId', query: {'recursive': '$recursive'});

  Future<List<Map<String, dynamic>>> searchPokemon(String query) async {
    final data = await _getJson('/api/pokemon/search', query: {'q': query});
    return _mapList(data['results']);
  }

  Future<List<Map<String, dynamic>>> listShinyHunts() async {
    final data = await _getJson('/api/shiny/hunts');
    return _mapList(data['hunts']);
  }

  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body) =>
      _postJson('/api/shiny/hunts', body);

  Future<Map<String, dynamic>> updateShinyHunt(String id, Map<String, dynamic> body) =>
      _patchJson('/api/shiny/hunts/$id', body);

  Future<void> deleteShinyHunt(String id) => _delete('/api/shiny/hunts/$id');

  Future<Map<String, dynamic>> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  }) => _postJson('/api/shiny/inc', {
    'huntId': ?huntId,
    'instanceId': ?instanceId,
    'step': step,
  });

  Future<Map<String, dynamic>> addShinyPhase({
    required String huntId,
    int? caughtPokemonId,
    String? caughtPokemonName,
    String? caughtFormName,
    String? caughtGender,
    bool removeFromTargetForms = false,
    int? encounters,
    bool caught = false,
  }) => _postJson('/api/shiny/phase', {
    'huntId': huntId,
    'caughtPokemonId': ?caughtPokemonId,
    'caughtPokemonName': ?caughtPokemonName,
    'caughtFormName': ?caughtFormName,
    'caughtGender': ?caughtGender,
    if (removeFromTargetForms) 'removeFromTargetForms': true,
    'encounters': ?encounters,
    'caught': caught,
  });

  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) => _getJson(
    '/api/export',
    query: {
      'format': format,
      if (includeMetadata) 'include_metadata': 'true',
    },
  );

  Future<Map<String, dynamic>> triggerSync() => _postJson('/api/sync', const {});

  Future<Map<String, dynamic>> getSettings() => _getJson('/api/settings');

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) =>
      _patchJson('/api/settings', body);

  Future<Map<String, dynamic>> getTrackerStatus() =>
      _getJson('/api/tracker/status');

  Future<Map<String, dynamic>> listTrackerWindows() =>
      _getJson('/api/tracker/windows');

  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body) =>
      _postJson('/api/tracker/start', body);

  Future<Map<String, dynamic>> stopTracker() =>
      _postJson('/api/tracker/stop', const {});

  /// Opens an authenticated WebSocket stream of [ApiEvent] frames.
  Future<Stream<ApiEvent>> connectEvents() async {
    final socket = await _openSocket(baseUri: baseUri, token: token);
    return socket.map((raw) => ApiEvent.fromJsonString(raw.toString()));
  }

  Future<WebSocket> _openSocket({
    required Uri baseUri,
    required String token,
  }) {
    final wsUri = baseUri.replace(
      scheme: baseUri.scheme == 'https' ? 'wss' : 'ws',
      path: '/ws',
    );
    return WebSocket.connect(
      wsUri.toString(),
      headers: {
        'Authorization': 'Bearer $token',
        'Origin': baseUri.toString(),
      },
    );
  }

  /// Opens a resilient WebSocket [ApiEvent] stream that automatically rediscovers
  /// the active session via [ServerSessionStore] and reconnects with exponential
  /// backoff whenever the server restarts or the socket drops.
  Stream<ApiEvent> connectEventsWithReconnect({
    required String databaseDirectory,
    Duration initialBackoff = const Duration(milliseconds: 500),
    Duration maxBackoff = const Duration(seconds: 5),
    int? maxReconnectAttempts,
    void Function(Uri baseUri, String token)? onReconnected,
  }) {
    late final StreamController<ApiEvent> controller;
    var cancelled = false;
    WebSocket? activeSocket;
    StreamSubscription<dynamic>? socketSub;

    Future<void> runLoop() async {
      var backoff = initialBackoff;
      var firstAttempt = true;
      var consecutiveFailures = 0;
      final store = ServerSessionStore(databaseDirectory: databaseDirectory);

      try {
        while (!cancelled) {
          var targetUri = baseUri;
          var targetToken = token;
          final isReconnect = !firstAttempt;
          if (isReconnect) {
            final session = await store.readSession();
            if (session != null) {
              targetUri = session.baseUri;
              targetToken = session.token;
            }
          }
          firstAttempt = false;

          try {
            final ws = await _openSocket(baseUri: targetUri, token: targetToken);
            if (cancelled) {
              await ws.close();
              return;
            }
            if (isReconnect) {
              onReconnected?.call(targetUri, targetToken);
            }
            activeSocket = ws;
            backoff = initialBackoff;
            consecutiveFailures = 0;
            final closed = Completer<void>();
            socketSub = ws.listen(
              (raw) {
                if (cancelled) return;
                try {
                  controller.add(ApiEvent.fromJsonString(raw.toString()));
                } catch (_) {}
              },
              onError: (_) {
                if (!closed.isCompleted) closed.complete();
              },
              onDone: () {
                if (!closed.isCompleted) closed.complete();
              },
              cancelOnError: true,
            );
            await closed.future;
            await socketSub?.cancel();
            socketSub = null;
            activeSocket = null;
          } catch (_) {
            consecutiveFailures += 1;
            if (maxReconnectAttempts != null &&
                consecutiveFailures >= maxReconnectAttempts) {
              break;
            }
          }

          if (cancelled) break;
          await Future<void>.delayed(backoff);
          final nextMs = (backoff.inMilliseconds * 2).clamp(
            initialBackoff.inMilliseconds,
            maxBackoff.inMilliseconds,
          );
          backoff = Duration(milliseconds: nextMs);
        }
      } finally {
        if (!controller.isClosed) {
          await controller.close();
        }
      }
    }

    controller = StreamController<ApiEvent>(
      onListen: () {
        unawaited(runLoop());
      },
      onCancel: () async {
        cancelled = true;
        await socketSub?.cancel();
        socketSub = null;
        final ws = activeSocket;
        activeSocket = null;
        if (ws != null) {
          try {
            await ws.close();
          } catch (_) {}
        }
      },
    );

    return controller.stream;
  }

  Future<List<Map<String, dynamic>>> listEvents({
    Map<String, String>? query,
  }) async {
    final res = await _getJson('/api/events', query: query);
    return _mapList(res['events']);
  }

  Future<Map<String, dynamic>> getEventById(String eventId) =>
      _getJson('/api/events/${Uri.encodeComponent(eventId)}');

  Future<List<Map<String, dynamic>>> listEventInstances(
    String dexId, {
    String? eventId,
  }) async {
    final res = await _getJson(
      '/api/dexes/${Uri.encodeComponent(dexId)}/event-instances',
      query: eventId != null && eventId.isNotEmpty ? {'event_id': eventId} : null,
    );
    return _mapList(res['instances']);
  }

  Future<Map<String, dynamic>> createEventInstance(
    String dexId,
    Map<String, dynamic> body,
  ) =>
      _postJson('/api/dexes/${Uri.encodeComponent(dexId)}/event-instances', body);

  Future<Map<String, dynamic>> updateEventInstance(
    String dexId,
    String instanceId,
    Map<String, dynamic> body,
  ) =>
      _patchJson(
        '/api/dexes/${Uri.encodeComponent(dexId)}/event-instances/${Uri.encodeComponent(instanceId)}',
        body,
      );

  Future<void> deleteEventInstance(String dexId, String instanceId) => _delete(
    '/api/dexes/${Uri.encodeComponent(dexId)}/event-instances/${Uri.encodeComponent(instanceId)}',
  );

  Future<http.Response> _executeWithRetry(
    Future<http.Response> Function() send,
  ) async {
    for (var attempt = 0; ; attempt++) {
      final res = await send().timeout(requestTimeout);
      if (res.statusCode == 429 && attempt < maxRateLimitRetries) {
        final retryAfterSeconds = int.tryParse(
          res.headers['retry-after'] ?? '',
        );
        final delay = retryDelay != null
            ? retryDelay!(attempt, retryAfterSeconds)
            : (retryAfterSeconds != null
                  ? Duration(seconds: retryAfterSeconds.clamp(1, 5))
                  : Duration(
                      milliseconds: (1000 * (attempt + 1)).clamp(100, 5000),
                    ));
        await Future<void>.delayed(delay);
        continue;
      }
      return res;
    }
  }

  Future<Map<String, dynamic>> _getJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final res = await _executeWithRetry(
      () => _http.get(_endpoint(path, query), headers: _headers),
    );
    return _decodeResponse(res);
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final encoded = jsonEncode(body);
    final res = await _executeWithRetry(
      () => _http.post(_endpoint(path), headers: _headers, body: encoded),
    );
    return _decodeResponse(res);
  }

  Future<Map<String, dynamic>> _patchJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final encoded = jsonEncode(body);
    final res = await _executeWithRetry(
      () => _http.patch(_endpoint(path), headers: _headers, body: encoded),
    );
    return _decodeResponse(res);
  }

  Future<void> _delete(String path, {Map<String, String>? query}) async {
    final res = await _executeWithRetry(
      () => _http.delete(_endpoint(path, query), headers: _headers),
    );
    _decodeResponse(res);
  }

  Map<String, dynamic> _decodeResponse(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.trim().isEmpty) return const {};
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'data': decoded};
    }
    throw ApiClientException(res.statusCode, res.body);
  }

  static List<Map<String, dynamic>> _mapList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  void close() {
    if (_ownsHttpClient) {
      _http.close();
    }
  }
}
