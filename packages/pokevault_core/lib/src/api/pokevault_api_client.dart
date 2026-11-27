import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:universal_io/io.dart';
import '../identity/app_identity.dart';
import 'api_events.dart';
import 'server_session_store.dart';

/// Exception thrown when the local PokéVault API server rejects or fails a call.
class ApiClientException implements Exception {
  final int statusCode;
  final String message;

  ApiClientException(this.statusCode, this.message);

  @override
  String toString() => 'ApiClientException($statusCode): $message';
}

/// Authenticated pure-Dart REST + WebSocket client for communicating with a running
/// PokéVault GUI instance.
class PokeVaultApiClient {
  final Uri baseUri;
  final String token;
  final http.Client _http;
  final bool _ownsHttpClient;

  PokeVaultApiClient({
    required this.baseUri,
    required this.token,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  /// Discovers a running local GUI server via `.runtime/server_session.json` or environment vars.
  static Future<PokeVaultApiClient?> discover({
    required String databaseDirectory,
    Duration pingTimeout = const Duration(milliseconds: 500),
  }) async {
    final envUrl = Platform.environment[AppIdentity.apiUrlEnvVar];
    final envToken = Platform.environment[AppIdentity.tokenEnvVar];
    if (envUrl != null && envUrl.isNotEmpty && envToken != null && envToken.isNotEmpty) {
      final client = PokeVaultApiClient(baseUri: Uri.parse(envUrl), token: envToken);
      if (await client.ping(timeout: pingTimeout)) {
        return client;
      }
      client.close();
    }

    final store = ServerSessionStore(databaseDirectory: databaseDirectory);
    final session = await store.readSession();
    if (session == null) return null;

    final client = PokeVaultApiClient(
      baseUri: session.baseUri,
      token: session.token,
    );
    if (await client.ping(timeout: pingTimeout)) {
      return client;
    }
    client.close();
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
    int? encounters,
    bool caught = false,
  }) => _postJson('/api/shiny/phase', {
    'huntId': huntId,
    'caughtPokemonId': ?caughtPokemonId,
    'caughtPokemonName': ?caughtPokemonName,
    'encounters': ?encounters,
    'caught': caught,
  });

  Future<Map<String, dynamic>> exportData({String format = 'json'}) =>
      _getJson('/api/export', query: {'format': format});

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
    final wsUri = baseUri.replace(
      scheme: baseUri.scheme == 'https' ? 'wss' : 'ws',
      path: '/ws',
    );
    final socket = await WebSocket.connect(
      wsUri.toString(),
      headers: {
        'Authorization': 'Bearer $token',
        'Origin': baseUri.toString(),
      },
    );
    return socket.map((raw) => ApiEvent.fromJsonString(raw.toString()));
  }

  Future<Map<String, dynamic>> _getJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final res = await _http.get(_endpoint(path, query), headers: _headers);
    return _decodeResponse(res);
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final res = await _http.post(
      _endpoint(path),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _decodeResponse(res);
  }

  Future<Map<String, dynamic>> _patchJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final res = await _http.patch(
      _endpoint(path),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _decodeResponse(res);
  }

  Future<void> _delete(String path, {Map<String, String>? query}) async {
    final res = await _http.delete(_endpoint(path, query), headers: _headers);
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
