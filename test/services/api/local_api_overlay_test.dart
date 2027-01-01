import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/api/local_api_server.dart';
import 'package:pkscope/services/api/overlay/overlay_html_builder.dart';
import 'package:pkscope/services/api/overlay/overlay_i18n.dart';
import 'package:pkscope/services/api/overlay/overlay_presets.dart';
import 'package:pkscope_core/pkscope_core.dart';

class _FakeOverlayBackend implements LocalApiBackend {
  List<Map<String, dynamic>> hunts = [
    {
      'id': 'hunt-1',
      'title': 'Shiny Umbreon <script>alert(1)</script>',
      'pokemon_id': 197,
      'pokemon_name': 'Umbreon',
      'game': 'HeartGold',
      'method': 'Soft Reset',
      'has_shiny_charm': false,
      'base_odds': 8192.0,
      'effective_target_odds': 8192.0,
      'spawns_per_encounter': 1,
      'current_encounters': 1428,
      'prior_phase_encounters': 2463,
      'status': 'active',
      'phase': 3,
      'phase_history': [
        {
          'phase_number': 1,
          'encounters': 1200,
          'caught_pokemon_id': 41,
          'caught_pokemon_name': 'Zubat',
          'completed_at': 1700000000000,
        },
      ],
      'total_time_seconds': 5142,
      'timer_started_at': DateTime.now().toUtc().millisecondsSinceEpoch,
    },
  ];

  List<Map<String, dynamic>> dexes = [
    {
      'id': 'dex-1',
      'title': 'National Living Dex',
      'region': 'national_overall',
      'isShinyDex': false,
      'caughtIds': ['1', '2', '3'],
      'shinyIds': ['1'],
      'totalCount': 1025,
    },
  ];

  int incrementCalls = 0;
  int settingsUpdateCalls = 0;

  @override
  Future<Map<String, dynamic>> getStatus() async => {
    'app': 'PKScope',
    'version': '1.7.1',
    'uiLanguage': 'en',
    'pokemonLanguage': 'en',
    'effectivePokemonLanguage': 'en',
    'dexCount': dexes.length,
    'activeHuntCount': hunts.length,
    'trackerRunning': false,
  };

  @override
  Future<List<Map<String, dynamic>>> listDexes() async => dexes;

  @override
  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body) async => body;

  @override
  Future<Map<String, dynamic>?> updateDex(String dexId, Map<String, dynamic> body) async => null;

  @override
  Future<bool> deleteDex(String dexId) async => false;

  @override
  Future<Map<String, dynamic>?> getDexEntries(String dexId) async => null;

  @override
  Future<Map<String, dynamic>?> markPokemon(Map<String, dynamic> body) async => body;

  @override
  Future<Map<String, dynamic>?> markPokemonBatch(Map<String, dynamic> body) async => {
    'dexId': body['dexId'],
    'count': (body['items'] as List?)?.length ?? 0,
    'updated': const <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> listFolders() async => {'folders': [], 'structure': {}};

  @override
  Future<Map<String, dynamic>> createFolder(String title) async => {'title': title};

  @override
  Future<bool> deleteFolder(String folderId, {bool recursive = false}) async => false;

  @override
  Future<List<Map<String, dynamic>>> searchPokemon(String query) async => [];

  @override
  Future<List<Map<String, dynamic>>> listShinyHunts() async => hunts;

  @override
  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body) async => body;

  @override
  Future<Map<String, dynamic>?> updateShinyHunt(String id, Map<String, dynamic> body) async => null;

  @override
  Future<bool> deleteShinyHunt(String id) async => false;

  @override
  Future<Map<String, dynamic>?> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  }) async {
    incrementCalls++;
    return {'id': huntId ?? 'hunt-1', 'current_encounters': 1429};
  }

  @override
  Future<Map<String, dynamic>?> addShinyPhase({
    required String huntId,
    int? caughtPokemonId,
    String? caughtPokemonName,
    String? caughtFormName,
    String? caughtGender,
    bool removeFromTargetForms = false,
    int? encounters,
    bool caught = false,
  }) async => null;

  @override
  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) async => {'format': format};

  @override
  Future<Map<String, dynamic>> triggerSync() async => {'synced': true};

  @override
  Future<Map<String, dynamic>> getSettings() async => {'uiLanguage': 'en'};

  @override
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) async {
    settingsUpdateCalls++;
    return body;
  }

  @override
  Future<Map<String, dynamic>> getTrackerStatus() async => {
    'running': trackerRunning,
    'focusEnemies': focusEnemies,
  };

  bool trackerRunning = false;
  List<Map<String, dynamic>> focusEnemies = [];

  @override
  Future<List<Map<String, dynamic>>> listTrackerWindows() async => [];

  @override
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body) async => {'running': true};

  @override
  Future<Map<String, dynamic>> stopTracker() async => {'running': false};

  @override
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body) async => body;

  @override
  Future<List<Map<String, dynamic>>> listEvents({Map<String, String>? query}) async => [];

  @override
  Future<Map<String, dynamic>?> getEventById(String eventId) async => null;

  @override
  Future<List<Map<String, dynamic>>> listEventInstances(String dexId, {String? eventId}) async => [];

  @override
  Future<Map<String, dynamic>> createEventInstance(String dexId, Map<String, dynamic> body) async => body;

  @override
  Future<Map<String, dynamic>?> updateEventInstance(
    String dexId,
    String instanceId,
    Map<String, dynamic> body,
  ) async => null;

  @override
  Future<bool> deleteEventInstance(String dexId, String instanceId) async => false;
}

Future<HttpClientResponse> _get(
  HttpClient client,
  String url, {
  Map<String, String> headers = const {},
}) async {
  final req = await client.getUrl(Uri.parse(url));
  req.followRedirects = false;
  headers.forEach(req.headers.set);
  return req.close();
}

Future<HttpClientResponse> _send(
  HttpClient client,
  String method,
  String url, {
  Map<String, String> headers = const {},
  Object? jsonBody,
}) async {
  final req = await client.openUrl(method, Uri.parse(url));
  req.followRedirects = false;
  headers.forEach(req.headers.set);
  if (jsonBody != null) {
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(jsonBody));
  }
  return req.close();
}

Future<String> _readBody(HttpClientResponse res) async =>
    utf8.decode(await res.fold<List<int>>([], (acc, chunk) => acc..addAll(chunk)));

void main() {
  late Directory tempDir;
  late _FakeOverlayBackend backend;
  late LocalApiServer server;
  late HttpClient client;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_local_api_overlay_');
    backend = _FakeOverlayBackend();
    server = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
      enableLuaSpool: false,
      maxAuthFailuresPerWindow: 3,
      initialAuthLockout: const Duration(seconds: 5),
    );
    await server.start();
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  String baseUrl([String path = '']) => 'http://127.0.0.1:${server.port}$path';

  group('OBS Read-Only Overlay routes', () {
    test('serves overlay HTML with CSP header and rejects unknown profile ID', () async {
      final token = server.overlayToken;
      expect(token, startsWith('ovl_'));

      final resDefault = await _get(client, baseUrl('/overlay?token=$token'));
      final bodyDefault = await _readBody(resDefault);
      expect(resDefault.statusCode, HttpStatus.ok);
      expect(resDefault.headers.contentType?.mimeType, 'text/html');
      expect(resDefault.headers.value('content-security-policy'), isNotNull);
      expect(bodyDefault, contains('/overlay/api/snapshot'));
      expect(bodyDefault, isNot(contains(server.activeToken)));

      final resPreset = await _get(client, baseUrl('/overlay/vertical-9x16?token=$token'));
      final bodyPreset = await _readBody(resPreset);
      expect(resPreset.statusCode, HttpStatus.ok);
      expect(bodyPreset, contains('vertical-9x16'));

      final resUnknown = await _get(client, baseUrl('/overlay/does-not-exist?token=$token'));
      await _readBody(resUnknown);
      expect(resUnknown.statusCode, HttpStatus.notFound);
    });

    test('serves read-only snapshot without leaking private API token or raw script injection', () async {
      final token = server.overlayToken;
      final res = await _get(client, baseUrl('/overlay/api/snapshot?token=$token'));
      final raw = await _readBody(res);
      expect(res.statusCode, HttpStatus.ok);
      expect(raw, isNot(contains(server.activeToken)));

      final data = jsonDecode(raw) as Map<String, dynamic>;
      final hunts = data['hunts'] as List<dynamic>;
      expect(hunts, hasLength(1));
      final hunt = hunts.first as Map<String, dynamic>;
      expect(hunt['spriteUrl'], contains('/overlay/sprite/pokemon/'));
      expect(hunt['spriteUrl'], contains('token=$token'));
      expect(hunt['effectiveTargetOdds'], 8192.0);
      expect(hunt['totalEncounters'], 3891);

      final dexes = data['dexes'] as List<dynamic>;
      expect(dexes, hasLength(1));
      expect((dexes.first as Map<String, dynamic>)['caughtCount'], 3);
      expect((dexes.first as Map<String, dynamic>)['totalCount'], 1025);

      // Verify overlay HTML itself never embeds raw <script>alert(1)</script>
      final htmlRes = await _get(client, baseUrl('/overlay/stream-16x9?token=$token'));
      final htmlBody = await _readBody(htmlRes);
      expect(htmlBody, isNot(contains('<script>alert(1)</script>')));
    });

    test('parses real ShinyHunt.toJson() stringified phase_history, int has_shiny_charm, target_gender/forms, and trackerFocus', () async {
      backend.hunts = [
        {
          'id': 'hunt-real',
          'title': 'Alolan Vulpix Female',
          'pokemon_id': 37,
          'pokemon_name': 'Vulpix',
          'game': 'Scarlet',
          'method': 'Outbreak',
          'has_shiny_charm': 1,
          'base_odds': 4096.0,
          'effective_target_odds': 1365.67,
          'spawns_per_encounter': 1,
          'current_encounters': 250,
          'prior_phase_encounters': 100,
          'status': 'active',
          'phase': 2,
          'target_gender': 'female',
          'target_forms': jsonEncode(['alola']),
          'phase_history': jsonEncode([
            {
              'phase_number': 1,
              'encounters': 100,
              'caught_pokemon_id': 19,
              'caught_pokemon_name': 'Rattata',
              'completed_at': 1700000000000,
            },
          ]),
          'total_time_seconds': 600,
          'timer_started_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        },
      ];
      backend.trackerRunning = true;
      backend.focusEnemies = [
        {
          'pokemonId': 25,
          'pokemonName': 'Pikachu',
          'shiny': true,
          'inactive': false,
          'types': ['electric'],
          'weaknesses': {'4x': [], '2x': ['ground']},
          'captureRate': 190,
          'isCaught': true,
        },
      ];

      final token = server.overlayToken;
      final res = await _get(client, baseUrl('/overlay/api/snapshot?token=$token'));
      expect(res.statusCode, HttpStatus.ok);
      final data = jsonDecode(await _readBody(res)) as Map<String, dynamic>;

      final hunt = (data['hunts'] as List).first as Map<String, dynamic>;
      expect(hunt['hasShinyCharm'], isTrue);
      expect(hunt['targetGender'], 'female');
      expect(hunt['targetForms'], equals(['alola']));
      final phases = hunt['phaseHistory'] as List;
      expect(phases, hasLength(1));
      expect((phases.first as Map)['caughtPokemonName'], 'Rattata');
      final sprites = hunt['sprites'] as Map<String, dynamic>;
      expect(sprites['fallbackChain'], isA<List>());
      final chain = (sprites['fallbackChain'] as List).cast<String>();
      expect(chain, isNotEmpty);
      expect(chain.first, startsWith('/overlay/sprite/'));

      final focus = data['trackerFocus'] as List;
      expect(focus, hasLength(1));
      expect((focus.first as Map)['pokemonId'], 25);
      expect((focus.first as Map)['shiny'], isTrue);
      expect((focus.first as Map)['spriteUrl'], contains('/overlay/sprite/pokemon/shiny/25.png'));
      expect((focus.first as Map)['types'], equals(['electric']));
      expect((focus.first as Map)['captureRate'], 190);
      expect((focus.first as Map)['isCaught'], isTrue);
      expect(data['trackerRunning'], isTrue);
    });

    test('overlay WebSocket receives live tracker_event', () async {
      final token = server.overlayToken;
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=$token',
      );
      final events = <ApiEvent>[];
      final sub = ws.listen((raw) {
        events.add(ApiEvent.fromJsonString(raw.toString()));
      });
      try {
        final connDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (server.connectedOverlayClientCount < 1 &&
            DateTime.now().isBefore(connDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(server.connectedOverlayClientCount, greaterThanOrEqualTo(1));

        server.broadcastEvent(
          ApiEvent(
            type: ApiEventType.trackerEvent,
            timestamp: DateTime.now().toUtc(),
            payload: const {'ok': true, 'count': 1},
          ),
        );
        final evtDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (!events.any((e) => e.type == ApiEventType.trackerEvent) &&
            DateTime.now().isBefore(evtDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        expect(events.any((e) => e.type == ApiEventType.trackerEvent), isTrue);
      } finally {
        await sub.cancel();
        await ws.close();
      }
    });

    test('serves offline sprite from image_cache and redirects to PokeAPI when missing', () async {
      final token = server.overlayToken;
      final cachedFile = File(p.join(tempDir.path, 'image_cache', 'pokemon', 'shiny', '197.png'));
      await cachedFile.parent.create(recursive: true);
      final fakePngBytes = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      await cachedFile.writeAsBytes(fakePngBytes);

      final localRes = await _get(
        client,
        baseUrl('/overlay/sprite/pokemon/shiny/197.png?token=$token'),
      );
      final localBytes = await localRes.fold<List<int>>([], (acc, c) => acc..addAll(c));
      expect(localRes.statusCode, HttpStatus.ok);
      expect(localRes.headers.contentType?.mimeType, 'image/png');
      expect(localBytes, equals(fakePngBytes));

      final missRes = await _get(
        client,
        baseUrl('/overlay/sprite/pokemon/shiny/999.png?token=$token'),
      );
      await _readBody(missRes);
      expect(missRes.statusCode, HttpStatus.found);
      expect(
        missRes.headers.value(HttpHeaders.locationHeader),
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/999.png',
      );
    });

    test('overlay WebSocket receives live hunt and overlay_config_updated events and ignores client writes', () async {
      final token = server.overlayToken;
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=$token',
      );
      final events = <ApiEvent>[];
      final sub = ws.listen((raw) {
        events.add(ApiEvent.fromJsonString(raw.toString()));
      });

      try {
        // Attempt to send a malicious message over read-only socket
        ws.add(jsonEncode({'type': 'increment', 'step': 99}));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(backend.incrementCalls, 0);

        server.broadcastEvent(
          ApiEvent(
            type: ApiEventType.huntUpdated,
            timestamp: DateTime.now().toUtc(),
            payload: const {'id': 'hunt-1', 'current_encounters': 1429},
          ),
        );

        // Save profile via authenticated admin API -> must trigger overlay_config_updated
        final updated = OverlayPresets.defaults().first.copyWith(name: 'Renamed Stream');
        final putRes = await _send(
          client,
          'PUT',
          baseUrl('/api/overlay/profiles/${updated.id}'),
          headers: {'Authorization': 'Bearer ${server.activeToken}'},
          jsonBody: updated.toJson(),
        );
        await _readBody(putRes);
        expect(putRes.statusCode, HttpStatus.ok);

        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(events.any((e) => e.type == ApiEventType.huntUpdated), isTrue);
        expect(events.any((e) => e.type == ApiEventType.overlayConfigUpdated), isTrue);
      } finally {
        await sub.cancel();
        await ws.close();
      }
    });
  });

  group('Adversarial security checks', () {
    test('rejects overlayToken on every /api/* write and read endpoint with 401', () async {
      final strictServer = LocalApiServer(
        backend: backend,
        databaseDirectory: tempDir.path,
        port: 0,
        enableLuaSpool: false,
        maxAuthFailuresPerWindow: 10,
      );
      await strictServer.start();
      try {
        final ovToken = strictServer.overlayToken;
        final headers = {'Authorization': 'Bearer $ovToken'};
        String sUrl(String path) => 'http://127.0.0.1:${strictServer.port}$path';

        final r1 = await _get(client, sUrl('/api/status'), headers: headers);
        await _readBody(r1);
        expect(r1.statusCode, HttpStatus.unauthorized);

        final r2 = await _send(client, 'POST', sUrl('/api/shiny/inc'), headers: headers, jsonBody: {'step': 1});
        await _readBody(r2);
        expect(r2.statusCode, HttpStatus.unauthorized);

        final r3 = await _send(client, 'PATCH', sUrl('/api/settings'), headers: headers, jsonBody: {'uiLanguage': 'de'});
        await _readBody(r3);
        expect(r3.statusCode, HttpStatus.unauthorized);

        final r4 = await _send(
          client,
          'PUT',
          sUrl('/api/overlay/profiles/stream-16x9'),
          headers: headers,
          jsonBody: OverlayPresets.defaults().first.toJson(),
        );
        await _readBody(r4);
        expect(r4.statusCode, HttpStatus.unauthorized);

        final r5 = await _send(client, 'POST', sUrl('/api/overlay/token/rotate'), headers: headers);
        await _readBody(r5);
        expect(r5.statusCode, HttpStatus.unauthorized);

        expect(backend.incrementCalls, 0);
        expect(backend.settingsUpdateCalls, 0);
      } finally {
        await strictServer.stop();
      }
    });

    test('missing or invalid overlay token returns 401 and triggers lockout', () async {
      final r1 = await _get(client, baseUrl('/overlay'));
      await _readBody(r1);
      expect(r1.statusCode, HttpStatus.unauthorized);

      final r2 = await _get(client, baseUrl('/overlay/api/snapshot?token=wrong'));
      await _readBody(r2);
      expect(r2.statusCode, HttpStatus.unauthorized);

      final r3 = await _get(client, baseUrl('/overlay/sprite/pokemon/shiny/1.png?token=wrong'));
      await _readBody(r3);
      expect(r3.statusCode, HttpStatus.unauthorized);

      // 4th request after 3 failures must be locked out with 429
      final r4 = await _get(client, baseUrl('/overlay?token=${server.overlayToken}'));
      await _readBody(r4);
      expect(r4.statusCode, HttpStatus.tooManyRequests);
    });

    test('blocks path traversal attempts on /overlay/sprite/', () async {
      final token = server.overlayToken;
      final secretFile = File(p.join(tempDir.path, 'user_data.sqlite'));
      await secretFile.writeAsString('SECRET_DB');

      final traversalPaths = [
        '/overlay/sprite/%2e%2e/%2e%2e/user_data.sqlite?token=$token',
        '/overlay/sprite/pokemon/..%2f..%2fuser_data.sqlite?token=$token',
        '/overlay/sprite/pokemon/shiny/1.exe?token=$token',
        '/overlay/sprite/other/secret.png?token=$token',
      ];
      for (final path in traversalPaths) {
        final res = await _get(client, baseUrl(path));
        final body = await _readBody(res);
        expect(
          res.statusCode == HttpStatus.badRequest ||
              res.statusCode == HttpStatus.unauthorized ||
              res.statusCode == HttpStatus.forbidden,
          isTrue,
          reason: 'Expected 400/401/403 for $path, got ${res.statusCode}',
        );
        expect(body, isNot(contains('SECRET_DB')));
      }

      // Raw TCP requests without Uri normalization verify wire-level blocking
      for (final rawPath in [
        '/overlay/sprite/../../user_data.sqlite?token=$token',
        '/overlay/sprite/%2e%2e/%2e%2e/user_data.sqlite?token=$token',
      ]) {
        final socket = await Socket.connect('127.0.0.1', server.port);
        socket.write(
          'GET $rawPath HTTP/1.1\r\n'
          'Host: 127.0.0.1:${server.port}\r\n'
          'Connection: close\r\n\r\n',
        );
        await socket.flush();
        final rawResp = utf8.decode(await socket.fold<List<int>>([], (a, b) => a..addAll(b)));
        await socket.close();
        expect(rawResp, isNot(contains('SECRET_DB')));
        expect(
          rawResp.startsWith('HTTP/1.1 400') ||
              rawResp.startsWith('HTTP/1.1 401') ||
              rawResp.startsWith('HTTP/1.1 403'),
          isTrue,
          reason: 'Unexpected raw traversal response for $rawPath: ${rawResp.split('\r\n').first}',
        );
      }
    });

    test('studio shell contains viewport stage, zoom, sidebar toggles, hunt slots, template picker, sprite fallback, and 13-language switcher', () async {
      final studioRes = await _get(client, baseUrl('/overlay/studio'));
      final studioBody = await _readBody(studioRes);
      expect(studioRes.statusCode, HttpStatus.ok);
      expect(studioRes.headers.contentType?.mimeType, 'text/html');
      expect(studioBody, isNot(contains(server.activeToken)));
      expect(studioBody, isNot(contains(server.overlayToken)));
      expect(studioBody, contains('id="canvasStage"'));
      expect(studioBody, contains('id="btnZoomFit"'));
      expect(studioBody, contains('id="btnZoomIn"'));
      expect(studioBody, contains('id="btnZoomOut"'));
      expect(studioBody, contains('id="btnToggleLeft"'));
      expect(studioBody, contains('id="btnToggleRight"'));
      expect(studioBody, contains('id="selStudioLang"'));
      expect(studioBody, contains('id="profHuntSlot1"'));
      expect(studioBody, contains('id="selTemplate"'));
      expect(studioBody, contains('id="btnAddTemplate"'));
      expect(studioBody, contains('attachSpriteFallback'));

      final ocrRes = await _get(client, baseUrl('/overlay/ocr-hud?token=${server.overlayToken}'));
      final ocrBody = await _readBody(ocrRes);
      expect(ocrRes.statusCode, HttpStatus.ok);
      expect(ocrBody, contains('ocr-hud'));
      expect(ocrBody, contains('zh-Hant'));
    });

    test('GET /api/overlay/presets returns all 7 built-in presets with Bearer apiToken and rejects overlayToken', () async {
      final denied = await _get(
        client,
        baseUrl('/api/overlay/presets'),
        headers: {'Authorization': 'Bearer ${server.overlayToken}'},
      );
      await _readBody(denied);
      expect(denied.statusCode, HttpStatus.unauthorized);

      final ok = await _get(
        client,
        baseUrl('/api/overlay/presets'),
        headers: {'Authorization': 'Bearer ${server.activeToken}'},
      );
      final body = jsonDecode(await _readBody(ok)) as Map<String, dynamic>;
      expect(ok.statusCode, HttpStatus.ok);
      expect((body['presets'] as List), hasLength(7));
    });

    test('studio shell contains no embedded secrets and token rotation invalidates old overlayToken', () async {
      final studioRes = await _get(client, baseUrl('/overlay/studio'));
      final studioBody = await _readBody(studioRes);
      expect(studioRes.statusCode, HttpStatus.ok);
      expect(studioRes.headers.contentType?.mimeType, 'text/html');
      expect(studioBody, isNot(contains(server.activeToken)));
      expect(studioBody, isNot(contains(server.overlayToken)));

      final oldToken = server.overlayToken;
      final rotateRes = await _send(
        client,
        'POST',
        baseUrl('/api/overlay/token/rotate'),
        headers: {'Authorization': 'Bearer ${server.activeToken}'},
      );
      final rotatedJson = jsonDecode(await _readBody(rotateRes)) as Map<String, dynamic>;
      expect(rotateRes.statusCode, HttpStatus.ok);
      final newToken = rotatedJson['overlayToken'] as String;
      expect(newToken, startsWith('ovl_'));
      expect(newToken, isNot(equals(oldToken)));

      final oldCheck = await _get(client, baseUrl('/overlay/api/snapshot?token=$oldToken'));
      await _readBody(oldCheck);
      expect(oldCheck.statusCode, HttpStatus.unauthorized);

      final newCheck = await _get(client, baseUrl('/overlay/api/snapshot?token=$newToken'));
      await _readBody(newCheck);
      expect(newCheck.statusCode, HttpStatus.ok);
    });

    test('does not inject raw uppercase </STYLE> from customCss into overlay HTML', () async {
      final auth = {'Authorization': 'Bearer ${server.activeToken}'};
      final injected = OverlayPresets.defaults().first.copyWith(
        id: 'css-xss',
        customCss: '.a{} </STYLE><script>alert(9)</script>',
      );
      final putRes = await _send(
        client,
        'PUT',
        baseUrl('/api/overlay/profiles/css-xss'),
        headers: auth,
        jsonBody: injected.toJson(),
      );
      await _readBody(putRes);
      expect(putRes.statusCode, HttpStatus.ok);

      final htmlRes = await _get(client, baseUrl('/overlay/css-xss?token=${server.overlayToken}'));
      final htmlBody = await _readBody(htmlRes);
      expect(htmlRes.statusCode, HttpStatus.ok);
      expect(htmlBody, isNot(contains('</STYLE><script>alert(9)</script>')));
      expect(htmlBody, contains('<style id="ovCustomCss"></style>'));
      expect(htmlBody, contains(r'/^auto:\d+$/'));
      expect(htmlBody, contains(r'/^(https?:\/\/|\/overlay\/sprite\/)/'));
    });

    test('token rotation immediately closes already-connected overlay WebSockets', () async {
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}',
      );
      var closed = false;
      final sub = ws.listen((_) {}, onDone: () => closed = true);
      try {
        final connDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (server.connectedOverlayClientCount < 1 &&
            DateTime.now().isBefore(connDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(server.connectedOverlayClientCount, 1);
        final rotateRes = await _send(
          client,
          'POST',
          baseUrl('/api/overlay/token/rotate'),
          headers: {'Authorization': 'Bearer ${server.activeToken}'},
        );
        await _readBody(rotateRes);
        expect(rotateRes.statusCode, HttpStatus.ok);
        final closeDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (!closed && DateTime.now().isBefore(closeDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        expect(closed, isTrue);
        expect(server.connectedOverlayClientCount, 0);
      } finally {
        await sub.cancel();
        await ws.close();
      }
    });

    test('overlay auth lockout is scoped and does NOT lock out Bearer /api/* requests', () async {
      for (var i = 0; i < 3; i++) {
        final bad = await _get(client, baseUrl('/overlay/api/snapshot?token=stale_obs_token'));
        await _readBody(bad);
        expect(bad.statusCode, HttpStatus.unauthorized);
      }
      final lockedOverlay = await _get(client, baseUrl('/overlay?token=${server.overlayToken}'));
      await _readBody(lockedOverlay);
      expect(lockedOverlay.statusCode, HttpStatus.tooManyRequests);

      final apiOk = await _get(
        client,
        baseUrl('/api/status'),
        headers: {'Authorization': 'Bearer ${server.activeToken}'},
      );
      await _readBody(apiOk);
      expect(apiOk.statusCode, HttpStatus.ok);
    });

    test('serves cached SVG sprites with sandbox CSP header and rejects invalid characters', () async {
      final token = server.overlayToken;
      final svgFile = File(p.join(tempDir.path, 'image_cache', 'pokemon', 'other', 'dream-world', '25.svg'));
      await svgFile.parent.create(recursive: true);
      await svgFile.writeAsString('<svg xmlns="http://www.w3.org/2000/svg"></svg>');

      final okRes = await _get(
        client,
        baseUrl('/overlay/sprite/pokemon/other/dream-world/25.svg?token=$token'),
      );
      await _readBody(okRes);
      expect(okRes.statusCode, HttpStatus.ok);
      expect(okRes.headers.value('content-security-policy'), contains('sandbox'));

      final badRes = await _get(
        client,
        baseUrl('/overlay/sprite/pokemon/bad%20name.png?token=$token'),
      );
      await _readBody(badRes);
      expect(
        badRes.statusCode == HttpStatus.badRequest || badRes.statusCode == HttpStatus.forbidden,
        isTrue,
      );
    });

    test('POST /api/overlay/profiles/import requires Bearer apiToken and broadcasts overlay_config_updated', () async {
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}',
      );
      final events = <ApiEvent>[];
      final sub = ws.listen((raw) => events.add(ApiEvent.fromJsonString(raw.toString())));
      try {
        final payload = {
          'profiles': [
            OverlayPresets.defaults().first.copyWith(id: 'imported-scene', name: 'Imported Scene').toJson(),
          ],
        };
        final denied = await _send(
          client,
          'POST',
          baseUrl('/api/overlay/profiles/import'),
          headers: {'Authorization': 'Bearer ${server.overlayToken}'},
          jsonBody: payload,
        );
        await _readBody(denied);
        expect(denied.statusCode, HttpStatus.unauthorized);

        final ok = await _send(
          client,
          'POST',
          baseUrl('/api/overlay/profiles/import'),
          headers: {'Authorization': 'Bearer ${server.activeToken}'},
          jsonBody: payload,
        );
      final okBody = jsonDecode(await _readBody(ok)) as Map<String, dynamic>;
      expect(ok.statusCode, HttpStatus.ok);
      expect((okBody['profiles'] as List).any((p) => (p as Map)['id'] == 'imported-scene'), isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 150));
      final evtDeadline = DateTime.now().add(const Duration(seconds: 3));
      while (!events.any((e) => e.type == ApiEventType.overlayConfigUpdated) &&
          DateTime.now().isBefore(evtDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      expect(events.any((e) => e.type == ApiEventType.overlayConfigUpdated), isTrue);
    } finally {
      await sub.cancel();
      await ws.close();
    }
  });
});

  group('Live-Sync improvements', () {
    test('snapshot exports lastInteractionAtMs and updatedAtMs from snake_case and camelCase', () async {
      final origHunts = List<Map<String, dynamic>>.from(backend.hunts);
      try {
        const lastMs = 1767110000123;
        const updMs = 1767110000456;
        backend.hunts = [
          {
            'id': 'hunt-snake',
            'pokemon_id': 25,
            'pokemon_name': 'Pikachu',
            'status': 'active',
            'last_interaction_at': lastMs,
            'updated_at': updMs,
          },
          {
            'id': 'hunt-camel',
            'pokemonId': 150,
            'pokemonName': 'Mewtwo',
            'status': 'active',
            'lastInteractionAt': '2026-12-30T18:00:00.000Z',
            'updatedAt': '2026-12-30T18:05:00.000Z',
          },
        ];

        final res = await _get(client, baseUrl('/overlay/api/snapshot?token=${server.overlayToken}'));
        final body = jsonDecode(await _readBody(res)) as Map<String, dynamic>;
        expect(res.statusCode, HttpStatus.ok);
        final hunts = body['hunts'] as List;
        final snake = hunts.firstWhere((h) => (h as Map)['id'] == 'hunt-snake') as Map;
        final camel = hunts.firstWhere((h) => (h as Map)['id'] == 'hunt-camel') as Map;
        expect(snake['lastInteractionAtMs'], lastMs);
        expect(snake['updatedAtMs'], updMs);
        expect(camel['lastInteractionAtMs'], DateTime.parse('2026-12-30T18:00:00.000Z').millisecondsSinceEpoch);
        expect(camel['updatedAtMs'], DateTime.parse('2026-12-30T18:05:00.000Z').millisecondsSinceEpoch);
      } finally {
        backend.hunts = origHunts;
      }
    });

    test('tracks OBS WS clients per profileId, excludes Studio WS, and notifies Studio only', () async {
      final studioWs = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&client=studio',
      );
      final studioEvents = <Map<String, dynamic>>[];
      final studioSub = studioWs.listen((raw) {
        studioEvents.add(jsonDecode(raw.toString()) as Map<String, dynamic>);
      });

      WebSocket? obsWs;
      dynamic obsSub;
      final obsEvents = <Map<String, dynamic>>[];
      try {
        final studioDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (server.connectedOverlayClientCount < 1 && DateTime.now().isBefore(studioDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }

        // Studio does NOT count as an OBS client
        final snapBeforeRes = await _get(client, baseUrl('/overlay/api/snapshot?token=${server.overlayToken}'));
        final snapBefore = jsonDecode(await _readBody(snapBeforeRes)) as Map<String, dynamic>;
        final obsBefore = snapBefore['obsClients'] as Map<String, dynamic>;
        expect(obsBefore['total'], 0);
        expect(obsBefore['byProfile'], isEmpty);

        // Connect an OBS Browser Source on ds-dual-screen
        obsWs = await WebSocket.connect(
          'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&profileId=ds-dual-screen',
        );
        obsSub = obsWs.listen((raw) {
          obsEvents.add(jsonDecode(raw.toString()) as Map<String, dynamic>);
        });

        final connDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (!studioEvents.any((e) =>
                e['type'] == 'overlay_clients_updated' &&
                (e['payload'] as Map)['total'] == 1) &&
            DateTime.now().isBefore(connDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        final connectEvt = studioEvents.lastWhere((e) => e['type'] == 'overlay_clients_updated');
        final connectPayload = connectEvt['payload'] as Map<String, dynamic>;
        expect(connectPayload['total'], 1);
        expect((connectPayload['byProfile'] as Map)['ds-dual-screen'], 1);

        final snapDuringRes = await _get(client, baseUrl('/overlay/api/snapshot?token=${server.overlayToken}'));
        final snapDuring = jsonDecode(await _readBody(snapDuringRes)) as Map<String, dynamic>;
        final obsDuring = snapDuring['obsClients'] as Map<String, dynamic>;
        expect(obsDuring['total'], 1);
        expect((obsDuring['byProfile'] as Map)['ds-dual-screen'], 1);

        // Disconnect OBS and verify Studio gets updated to 0
        await obsSub.cancel();
        obsSub = null;
        await obsWs.close();
        obsWs = null;

        final discDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (!studioEvents.any((e) =>
                e['type'] == 'overlay_clients_updated' &&
                (e['payload'] as Map)['total'] == 0) &&
            DateTime.now().isBefore(discDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        expect(
          studioEvents.any((e) =>
              e['type'] == 'overlay_clients_updated' &&
              (e['payload'] as Map)['total'] == 0),
          isTrue,
        );

        // OBS must never receive overlay_clients_updated
        expect(obsEvents.any((e) => e['type'] == 'overlay_clients_updated'), isFalse);
      } finally {
        if (obsSub != null) await obsSub.cancel();
        if (obsWs != null) await obsWs.close();
        await studioSub.cancel();
        await studioWs.close();
      }
    });

    test('forwards ApiEventType.settingsChanged over /overlay/ws', () async {
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&profileId=stream-16x9',
      );
      final events = <ApiEvent>[];
      final sub = ws.listen((raw) => events.add(ApiEvent.fromJsonString(raw.toString())));
      try {
        final deadlineConn = DateTime.now().add(const Duration(seconds: 3));
        while (server.connectedOverlayClientCount < 1 && DateTime.now().isBefore(deadlineConn)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }

        final patchRes = await _send(
          client,
          'PATCH',
          baseUrl('/api/settings'),
          headers: {'Authorization': 'Bearer ${server.activeToken}'},
          jsonBody: {'uiLanguage': 'de'},
        );
        await _readBody(patchRes);
        expect(patchRes.statusCode, HttpStatus.ok);

        final deadlineEvt = DateTime.now().add(const Duration(seconds: 3));
        while (!events.any((e) => e.type == ApiEventType.settingsChanged) &&
            DateTime.now().isBefore(deadlineEvt)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        expect(events.any((e) => e.type == ApiEventType.settingsChanged), isTrue);
      } finally {
        await sub.cancel();
        await ws.close();
      }
    });

    test('overlay HTML includes profileId WS query, reconnect snapshot refresh, and lastInteractionAtMs sorting', () async {
      final htmlRes = await _get(client, baseUrl('/overlay/ds-dual-screen?token=${server.overlayToken}'));
      final htmlBody = await _readBody(htmlRes);
      expect(htmlRes.statusCode, HttpStatus.ok);
      expect(htmlBody, contains('&profileId='));
      expect(htmlBody, contains('hasConnectedWsOnce'));
      expect(htmlBody, contains('loadSnapshot(false)'));
      expect(htmlBody, contains('lastInteractionAtMs'));
    });

    test('Studio HTML supports #profile selection, Studio WS client, OBS status badge, and contextual save toast', () async {
      final studioRes = await _get(client, baseUrl('/overlay/studio'));
      final studioBody = await _readBody(studioRes);
      expect(studioRes.statusCode, HttpStatus.ok);
      expect(studioBody, contains("hash.get('profile')"));
      expect(studioBody, contains('&client=studio'));
      expect(studioBody, contains('overlay_clients_updated'));
      expect(studioBody, contains('id="obsStatusBadge"'));
      expect(studioBody, contains('toast_saved_synced'));
      expect(studioBody, contains('toast_saved_other_profile'));
      expect(studioBody, contains('toast_saved_no_obs'));
      expect(studioBody, contains('lastInteractionAtMs'));
    });

    test('OverlayI18n has full 13-locale parity for live-sync status and toast keys', () {
      const requiredKeys = [
        'obs_status_synced',
        'obs_status_other',
        'obs_status_none',
        'obs_status_offline',
        'toast_saved_synced',
        'toast_saved_other_profile',
        'toast_saved_no_obs',
        'auto_sync_on',
        'auto_sync_off',
        'obs_size_mismatch',
        'obs_recommended_size',
        'obs_size_banner',
        'sprite_custom_pokemon_id',
        'sprite_shiny_lbl',
      ];
      expect(OverlayI18n.translations.keys.toSet(), OverlayI18n.supportedLocales.toSet());
      for (final loc in OverlayI18n.supportedLocales) {
        final dict = OverlayI18n.translations[loc]!;
        for (final key in requiredKeys) {
          expect(dict[key], isNotNull, reason: 'Missing $key in locale $loc');
          expect(dict[key]!.trim(), isNotEmpty, reason: 'Empty $key in locale $loc');
        }
      }
    });

    test('GET /overlay/api/profile/<id> returns profile JSON and enforces auth and validation', () async {
      final unauthRes = await _get(client, baseUrl('/overlay/api/profile/stream-16x9'));
      await _readBody(unauthRes);
      expect(unauthRes.statusCode, HttpStatus.unauthorized);

      final badTokenRes = await _get(client, baseUrl('/overlay/api/profile/stream-16x9?token=ovl_wrong'));
      await _readBody(badTokenRes);
      expect(badTokenRes.statusCode, HttpStatus.unauthorized);

      final badIdRes = await _get(client, baseUrl('/overlay/api/profile/bad%2Fid?token=${server.overlayToken}'));
      await _readBody(badIdRes);
      expect(badIdRes.statusCode, HttpStatus.badRequest);

      final notFoundRes = await _get(client, baseUrl('/overlay/api/profile/does-not-exist?token=${server.overlayToken}'));
      await _readBody(notFoundRes);
      expect(notFoundRes.statusCode, HttpStatus.notFound);

      final okRes = await _get(client, baseUrl('/overlay/api/profile/stream-16x9?token=${server.overlayToken}'));
      final okBody = jsonDecode(await _readBody(okRes)) as Map<String, dynamic>;
      expect(okRes.statusCode, HttpStatus.ok);
      expect(okBody['id'], 'stream-16x9');
      expect(okBody['canvasWidth'], 1920);
      expect(okBody['canvasHeight'], 1080);
      expect(okBody['theme'], isA<Map>());
      expect(okBody['widgets'], isA<List>());
    });

    test('PUT /api/overlay/profiles/:id broadcasts full profile JSON in overlay_config_updated', () async {
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&profileId=hot-reload-test',
      );
      final events = <ApiEvent>[];
      final sub = ws.listen((raw) => events.add(ApiEvent.fromJsonString(raw.toString())));
      try {
        final deadlineConn = DateTime.now().add(const Duration(seconds: 3));
        while (server.connectedOverlayClientCount < 1 && DateTime.now().isBefore(deadlineConn)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }

        final custom = OverlayPresets.defaults().first.copyWith(
          id: 'hot-reload-test',
          name: 'Hot Reload Test',
        );
        final saveRes = await _send(
          client,
          'PUT',
          baseUrl('/api/overlay/profiles/hot-reload-test'),
          headers: {'Authorization': 'Bearer ${server.activeToken}'},
          jsonBody: custom.toJson(),
        );
        await _readBody(saveRes);
        expect(saveRes.statusCode, HttpStatus.ok);

        final deadlineEvt = DateTime.now().add(const Duration(seconds: 3));
        while (!events.any((e) => e.type == ApiEventType.overlayConfigUpdated) &&
            DateTime.now().isBefore(deadlineEvt)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        final evt = events.firstWhere((e) => e.type == ApiEventType.overlayConfigUpdated);
        expect(evt.payload['profileId'], 'hot-reload-test');
        final pushedProfile = evt.payload['profile'] as Map<String, dynamic>?;
        expect(pushedProfile, isNotNull);
        expect(pushedProfile!['id'], 'hot-reload-test');
        expect(pushedProfile['name'], 'Hot Reload Test');
        expect(pushedProfile['widgets'], isA<List>());
      } finally {
        await sub.cancel();
        await ws.close();
        await _send(
          client,
          'DELETE',
          baseUrl('/api/overlay/profiles/hot-reload-test'),
          headers: {'Authorization': 'Bearer ${server.activeToken}'},
        ).then((r) => _readBody(r));
      }
    });

    test('tracks OBS WS viewport vw/vh in snapshot and Studio events and ignores invalid bounds', () async {
      final studioWs = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&client=studio',
      );
      final studioEvents = <Map<String, dynamic>>[];
      final studioSub = studioWs.listen((raw) {
        studioEvents.add(jsonDecode(raw.toString()) as Map<String, dynamic>);
      });

      WebSocket? obsValid;
      WebSocket? obsInvalid;
      try {
        final studioDeadline = DateTime.now().add(const Duration(seconds: 3));
        while (server.connectedOverlayClientCount < 1 && DateTime.now().isBefore(studioDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }

        obsValid = await WebSocket.connect(
          'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&profileId=stream-16x9&vw=800&vh=600',
        );
        final d1 = DateTime.now().add(const Duration(seconds: 3));
        while (!studioEvents.any((e) =>
                e['type'] == 'overlay_clients_updated' &&
                (e['payload'] as Map)['total'] == 1) &&
            DateTime.now().isBefore(d1)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }

        final evt1 = studioEvents.lastWhere((e) => e['type'] == 'overlay_clients_updated');
        final clients1 = (evt1['payload'] as Map<String, dynamic>)['clients'] as List;
        expect(clients1, hasLength(1));
        expect(clients1.first, {
          'profileId': 'stream-16x9',
          'width': 800,
          'height': 600,
        });

        obsInvalid = await WebSocket.connect(
          'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}&profileId=dex-bar&vw=-5&vh=99999',
        );
        final d2 = DateTime.now().add(const Duration(seconds: 3));
        while (!studioEvents.any((e) =>
                e['type'] == 'overlay_clients_updated' &&
                (e['payload'] as Map)['total'] == 2) &&
            DateTime.now().isBefore(d2)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }

        final snapRes = await _get(client, baseUrl('/overlay/api/snapshot?token=${server.overlayToken}'));
        final snap = jsonDecode(await _readBody(snapRes)) as Map<String, dynamic>;
        final obsClients = snap['obsClients'] as Map<String, dynamic>;
        final details = (obsClients['clients'] as List).cast<Map<String, dynamic>>();
        expect(details, hasLength(2));
        final dexEntry = details.firstWhere((c) => c['profileId'] == 'dex-bar');
        expect(dexEntry.containsKey('width'), isFalse);
        expect(dexEntry.containsKey('height'), isFalse);
      } finally {
        if (obsValid != null) await obsValid.close();
        if (obsInvalid != null) await obsInvalid.close();
        await studioSub.cancel();
        await studioWs.close();
      }
    });

    test('overlay HTML uses in-place applyProfileUpdate, CSS zoom, and sends vw/vh on WS', () async {
      final htmlRes = await _get(client, baseUrl('/overlay/stream-16x9?token=${server.overlayToken}'));
      final htmlBody = await _readBody(htmlRes);
      expect(htmlRes.statusCode, HttpStatus.ok);
      expect(htmlBody, contains('function applyProfileUpdate'));
      expect(htmlBody, contains('function loadProfile'));
      expect(htmlBody, isNot(contains('window.location.reload()')));
      expect(htmlBody, contains('c.style.zoom'));
      expect(htmlBody, contains('&vw='));
      expect(htmlBody, contains('&vh='));
      expect(htmlBody, contains('new URL('));
    });

    test('Studio HTML supports live auto-sync, OBS size mismatch warning, and disambiguated clones', () async {
      final studioRes = await _get(client, baseUrl('/overlay/studio'));
      final studioBody = await _readBody(studioRes);
      expect(studioRes.statusCode, HttpStatus.ok);
      expect(studioBody, contains('id="btnAutoSync"'));
      expect(studioBody, contains('function scheduleAutoSync'));
      expect(studioBody, contains('obs_size_mismatch'));
      expect(studioBody, contains('obs_recommended_size'));
      expect(studioBody, contains('id="obsSizeHint"'));
      expect(studioBody, contains('clone.name'));
    });

    test('Studio HTML prevents dropdown clobbering on WS updates and fixes UX bugs', () async {
      final studioRes = await _get(client, baseUrl('/overlay/studio'));
      final studioBody = await _readBody(studioRes);
      expect(studioRes.statusCode, HttpStatus.ok);
      expect(studioBody, contains('function isInspectorControlFocused'));
      expect(studioBody, contains('function scheduleSnapshotRefresh'));
      expect(studioBody, contains('function refreshSnapshotBindingsIfIdle'));
      expect(studioBody, contains("frame.type === 'overlay_config_updated'"));
      expect(studioBody, contains('defaultHuntSlots.splice'));
      expect(studioBody, contains("new URL(url, window.location.href)"));
      expect(studioBody, contains('el.dataset.widgetId = widgetId'));
      final newProfIdx = studioBody.indexOf("document.getElementById('btnNewProfile').onclick");
      expect(newProfIdx, greaterThan(-1));
      final newProfSnippet = studioBody.substring(newProfIdx, newProfIdx + 760);
      expect(newProfSnippet, contains('saveActiveProfile({ silent: true })'));
      final keydownIdx = studioBody.indexOf("window.addEventListener('keydown'");
      expect(keydownIdx, greaterThan(-1));
      final keydownSnippet = studioBody.substring(keydownIdx, keydownIdx + 600);
      final guardIdx = keydownSnippet.indexOf("['INPUT','TEXTAREA','SELECT']");
      final undoIdx = keydownSnippet.indexOf("e.key.toLowerCase() === 'z'");
      expect(guardIdx, greaterThan(-1));
      expect(undoIdx, greaterThan(guardIdx));
    });

    test('Overlay HTML guards 0x0 fitCanvas and re-reports resized viewport over WS', () async {
      final htmlRes = await _get(client, baseUrl('/overlay/stream-16x9?token=${server.overlayToken}'));
      final htmlBody = await _readBody(htmlRes);
      expect(htmlRes.statusCode, HttpStatus.ok);
      expect(htmlBody, contains('window.innerWidth <= 0 || window.innerHeight <= 0'));
      expect(htmlBody, contains('lastReportedVw'));
      expect(htmlBody, contains('lastReportedVh'));
    });

    test('Overlay HTML scopes ?huntId= to auto, supports custom Pokemon sprites, and stabilizes sprite CSS', () async {
      final htmlRes = await _get(client, baseUrl('/overlay/stream-16x9?token=${server.overlayToken}'));
      final htmlBody = await _readBody(htmlRes);
      expect(htmlRes.statusCode, HttpStatus.ok);
      expect(htmlBody, contains("if (overrideId && raw === 'auto')"));
      expect(htmlBody, contains('function resolveCustomSprite'));
      expect(htmlBody, contains('customPokemonId'));
      expect(htmlBody, contains('customPokemonShiny'));
      expect(htmlBody, contains('image-rendering: pixelated'));
      expect(htmlBody, contains('flex: 1 1 0'));
      expect(htmlBody, contains('translate3d(0, -4px, 0)'));
    });

    test('Studio HTML renders OBS size banner, reconciles sprites in-place, and supports per-widget Pokemon binding', () async {
      final studioRes = await _get(client, baseUrl('/overlay/studio'));
      final studioBody = await _readBody(studioRes);
      expect(studioRes.statusCode, HttpStatus.ok);
      expect(studioBody, contains('id="obsSizeBanner"'));
      expect(studioBody, contains('obs_size_banner'));
      expect(studioBody, contains('var studioWidgetNodes = {}'));
      expect(studioBody, contains('function resolveCustomSprite'));
      expect(studioBody, contains('customPokemonId'));
      expect(studioBody, contains('customPokemonShiny'));
      final bindIdx = studioBody.indexOf('id="selHuntBindWrap"');
      final xIdx = studioBody.indexOf('id="selX"');
      expect(bindIdx, greaterThan(-1));
      expect(xIdx, greaterThan(bindIdx));
    });

    test('Overlay HTML cleans up interval and resize timers on beforeunload and token revocation', () {
      final html = OverlayHtmlBuilder.buildOverlayHtml(
        profile: OverlayPresets.defaults().first,
        overlayToken: server.overlayToken,
      );
      expect(html, contains('var liveTimerId = setInterval('));
      expect(html, contains('function stopRuntimeTimers()'));
      expect(html, contains('clearInterval(liveTimerId)'));
      expect(html, contains('clearTimeout(resizeReportTimer)'));
      expect(html, contains("window.addEventListener('beforeunload', stopRuntimeTimers)"));
      expect(html, contains('stopRuntimeTimers();'));
    });

    test('Overlay HTML reuses AudioContext with cleanup and Studio HTML revokes export Blob URL', () {
      final overlayHtml = OverlayHtmlBuilder.buildOverlayHtml(
        profile: OverlayPresets.defaults().first,
        overlayToken: server.overlayToken,
      );
      expect(overlayHtml, contains('var chimeAudioCtx = null;'));
      expect(overlayHtml, contains("if (!chimeAudioCtx || chimeAudioCtx.state === 'closed')"));
      expect(overlayHtml, contains('chimeAudioCtx.close()'));

      final studioHtml = OverlayHtmlBuilder.buildStudioHtml();
      expect(studioHtml, contains('var blobUrl = URL.createObjectURL(blob);'));
      expect(studioHtml, contains('URL.revokeObjectURL(blobUrl)'));
    });

    test('Overlay HTML tracks relative image URL via dataset.primarySrc and skips redundant liveEncounter rebuilds', () {
      final overlayHtml = OverlayHtmlBuilder.buildOverlayHtml(
        profile: OverlayPresets.defaults().first,
        overlayToken: server.overlayToken,
      );
      expect(overlayHtml, contains('logo.dataset.primarySrc !== imgUrl'));
      expect(overlayHtml, contains('logo.dataset.primarySrc = imgUrl'));
      expect(overlayHtml, isNot(contains('if (logo.src !== imgUrl)')));
      expect(overlayHtml, contains('if (el.dataset.liveSig === liveSig) return;'));
      expect(overlayHtml, contains('el.dataset.liveSig = liveSig;'));
    });
  });

  group('Admin profile CRUD', () {
    test('lists, saves, updates, and deletes overlay profiles with Bearer apiToken', () async {
      final auth = {'Authorization': 'Bearer ${server.activeToken}'};

      final listRes = await _get(client, baseUrl('/api/overlay/profiles'), headers: auth);
      final listData = jsonDecode(await _readBody(listRes)) as Map<String, dynamic>;
      expect(listRes.statusCode, HttpStatus.ok);
      expect((listData['profiles'] as List), hasLength(7));

      final custom = OverlayPresets.defaults().first.copyWith(
        id: 'tiktok-live',
        name: 'TikTok Live',
      );
      final saveRes = await _send(
        client,
        'PUT',
        baseUrl('/api/overlay/profiles/tiktok-live'),
        headers: auth,
        jsonBody: custom.toJson(),
      );
      await _readBody(saveRes);
      expect(saveRes.statusCode, HttpStatus.ok);

      final delRes = await _send(
        client,
        'DELETE',
        baseUrl('/api/overlay/profiles/tiktok-live'),
        headers: auth,
      );
      await _readBody(delRes);
      expect(delRes.statusCode, HttpStatus.ok);

      final missingDel = await _send(
        client,
        'DELETE',
        baseUrl('/api/overlay/profiles/tiktok-live'),
        headers: auth,
      );
      await _readBody(missingDel);
      expect(missingDel.statusCode, HttpStatus.notFound);
    });
  });
}
