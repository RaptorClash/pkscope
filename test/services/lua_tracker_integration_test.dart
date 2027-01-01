import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pkscope/services/api/local_api_server.dart';
import 'package:pkscope_core/pkscope_core.dart';

class _LuaTestApiBackend implements LocalApiBackend {
  final List<UserDex> dexes = [
    UserDex(
      id: 'dex_kanto',
      title: 'Kanto Living Dex',
      region: 'kanto_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['1'],
    ),
  ];

  final List<ShinyHunt> hunts = [
    ShinyHunt(
      id: 'hunt_mewtwo',
      title: 'Mewtwo Soft Reset',
      pokemonId: 150,
      pokemonName: 'Mewtwo',
      game: 'FireRed',
      generation: 3.0,
      method: 'Soft Reset',
      baseOdds: 8192.0,
      targetDexId: 'dex_kanto',
      currentEncounters: 0,
      incrementStep: 1,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ];

  final List<String> recordedInstances = [];

  @override
  Future<Map<String, dynamic>> getStatus() async => {
    'app': AppIdentity.appName,
    'version': AppIdentity.appVersion,
    'dexCount': dexes.length,
    'activeHuntCount': hunts.where((h) => h.isActive).length,
  };

  @override
  Future<List<Map<String, dynamic>>> listDexes() async =>
      dexes.map((d) => d.toJson()).toList();

  @override
  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body) async =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>?> updateDex(
    String dexId,
    Map<String, dynamic> body,
  ) async => throw UnimplementedError();

  @override
  Future<bool> deleteDex(String dexId) async => false;

  @override
  Future<Map<String, dynamic>?> getDexEntries(String dexId) async => null;

  @override
  Future<Map<String, dynamic>?> markPokemon(Map<String, dynamic> body) async {
    final dexId = body['dexId']?.toString() ?? '';
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;
    final uid =
        body['uniqueId']?.toString() ?? body['pokemonId']?.toString() ?? '';
    if (uid.isEmpty) return null;

    if (body['caught'] == true && !dex.caughtIds.contains(uid)) {
      dex.caughtIds.add(uid);
    }
    if (body['shiny'] == true && !dex.shinyIds.contains(uid)) {
      dex.shinyIds.add(uid);
    }
    return {
      'dexId': dexId,
      'uniqueId': uid,
      'isCaught': dex.caughtIds.contains(uid),
      'isShiny': dex.shinyIds.contains(uid),
    };
  }

  @override
  Future<Map<String, dynamic>?> markPokemonBatch(
    Map<String, dynamic> body,
  ) async {
    final dexId = body['dexId']?.toString() ?? '';
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;
    final rawItems = body['items'] as List? ?? const [];
    final updated = <Map<String, dynamic>>[];
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final res = await markPokemon({
        ...Map<String, dynamic>.from(raw),
        'dexId': dexId,
      });
      if (res != null) updated.add(res);
    }
    return {'dexId': dexId, 'count': updated.length, 'updated': updated};
  }

  @override
  Future<Map<String, dynamic>> listFolders() async => {
    'folders': [],
    'structure': {},
  };

  @override
  Future<Map<String, dynamic>> createFolder(String title) async => {};

  @override
  Future<bool> deleteFolder(String folderId, {bool recursive = false}) async =>
      false;

  @override
  Future<List<Map<String, dynamic>>> searchPokemon(String query) async => [];

  @override
  Future<List<Map<String, dynamic>>> listShinyHunts() async =>
      hunts.map((h) => h.toJson()).toList();

  @override
  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body) async =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>?> updateShinyHunt(
    String id,
    Map<String, dynamic> body,
  ) async => null;

  @override
  Future<bool> deleteShinyHunt(String id) async => false;

  @override
  Future<Map<String, dynamic>?> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  }) async {
    final hunt = (huntId != null && huntId.isNotEmpty)
        ? hunts.where((h) => h.id == huntId).firstOrNull
        : hunts.where((h) => h.isActive).firstOrNull;
    if (hunt == null) return null;
    hunt.currentEncounters += step;
    if (instanceId != null && instanceId.isNotEmpty) {
      recordedInstances.add(instanceId);
    }
    return hunt.toJson();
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
  }) async {
    final hunt = hunts.where((h) => h.id == huntId).firstOrNull;
    if (hunt == null) return null;
    final enc = encounters ?? hunt.currentEncounters;
    hunt.phaseHistory.add(
      ShinyPhaseEntry(
        phaseNumber: hunt.phase,
        encounters: enc,
        caughtPokemonId: caughtPokemonId,
        caughtPokemonName: caughtPokemonName,
        completedAt: DateTime.now().toUtc(),
      ),
    );
    hunt.priorPhaseEncounters += enc;
    hunt.currentEncounters = 0;
    hunt.phase += 1;
    if (caught && caughtPokemonId != null && hunt.targetDexId != null) {
      await markPokemon({
        'dexId': hunt.targetDexId,
        'pokemonId': caughtPokemonId,
        'caught': true,
        'shiny': true,
      });
    }
    return hunt.toJson();
  }

  @override
  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) async => {};

  @override
  Future<Map<String, dynamic>> triggerSync() async => {'synced': true};

  @override
  Future<Map<String, dynamic>> getSettings() async => {};

  @override
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) async =>
      {};

  @override
  Future<Map<String, dynamic>> getTrackerStatus() async => {'running': false};

  @override
  Future<List<Map<String, dynamic>>> listTrackerWindows() async => [];

  @override
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body) async =>
      {};

  @override
  Future<Map<String, dynamic>> stopTracker() async => {'running': false};

  @override
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body) async =>
      {'ok': true, 'count': (body['enemies'] as List? ?? const []).length};

  @override
  Future<List<Map<String, dynamic>>> listEvents({Map<String, String>? query}) async => const [];

  @override
  Future<Map<String, dynamic>?> getEventById(String eventId) async => null;

  @override
  Future<List<Map<String, dynamic>>> listEventInstances(String dexId, {String? eventId}) async => const [];

  @override
  Future<Map<String, dynamic>> createEventInstance(String dexId, Map<String, dynamic> body) async =>
      {'id': 'stub', 'dex_id': dexId, ...body};

  @override
  Future<Map<String, dynamic>?> updateEventInstance(String dexId, String instanceId, Map<String, dynamic> body) async => null;

  @override
  Future<bool> deleteEventInstance(String dexId, String instanceId) async => false;
}

void main() {
  group('Lua Tracker Script & Guide Artifacts', () {
    test('tool/pkscope_tracker.lua exists with required config, adapters, profiles & endpoints', () {
      final file = File('tool/pkscope_tracker.lua');
      expect(file.existsSync(), isTrue, reason: 'Lua tracker script must exist');
      final content = file.readAsStringSync();
      expect(content.trim(), isNotEmpty);

      for (final key in [
        'API_HOST',
        'API_PORT',
        'SESSION_FILE',
        'AUTH_TOKEN',
        'INSTANCE_ID',
        'HUNT_ID',
        'DEX_ID',
        'AUTO_MARK_CAUGHT',
        'AUTO_LOG_PHASE',
        'TARGET_SPECIES_ID',
        'CUSTOM_PROFILE',
      ]) {
        expect(content, contains(key), reason: 'Missing config key $key');
      }

      // Emulator adapters (mGBA, BizHawk, DeSmuME)
      expect(content, contains('socket.tcp'));
      expect(content, contains('comm.httpPost'));
      expect(content, contains('memory.'));

      // Game profiles across Gen 1-5
      expect(content, contains('GAME_PROFILES'));
      for (final code in [
        'BPR',
        'BPG',
        'BPE',
        'AXV',
        'AXP',
        'ADA',
        'APA',
        'CPU',
        'IPK',
        'IPG',
        'IRB',
        'IRA',
        'IRE',
        'IRD',
      ]) {
        expect(content, contains(code), reason: 'Missing ROM game code $code');
      }

      // API Auth & Endpoints
      expect(content, contains('Authorization: Bearer'));
      expect(content, contains('server_session.json'));
      expect(content, contains('/api/shiny/inc'));
      expect(content, contains('/api/shiny/phase'));
      expect(content, contains('/api/dex/mark'));
      expect(content, contains('/api/tracker/focus'));
      expect(content, contains('PUSH_FOCUS'));
      expect(content, contains('readGen5Enemies'));
      expect(content, contains('enemyStride'));
      expect(content, contains('seenBattlePids'));
      expect(content, contains('JSON_ARRAY_MT'));
      expect(content, contains('jsonArray(focusPayload)'));
      expect(content, contains('step = #newlySeen'));

      // Issue #111: Transport options, session caching, async mGBA socket, file-spool & status validation
      for (final key in ['TRANSPORT', 'SPOOL_DIR', 'HTTP_BRIDGE_URL']) {
        expect(content, contains(key), reason: 'Missing config key $key');
      }
      expect(content, contains('getSessionConfig'));
      expect(content, contains('invalidateSessionCache'));
      expect(content, contains('sock:add'));
      expect(content, contains('"received"'));
      expect(content, contains('"error"'));
      expect(content, contains('os.rename'));
      expect(content, contains('lua_spool'));
      expect(content, contains('HTTP/1%.[01] 2%d%d'));
      expect(content, contains('Unauthorized'));
      expect(content, contains('"error"%s*:'));
      expect(content, contains('SESSION_CACHE_TTL_SECONDS'));
      expect(content, contains('not sentOk or not bytesSent'));
      expect(content, contains('%010d_%06d_%s'));

      // Issue #140: Gen 4/5 decryption, Ruby/Sapphire IWRAM, Gen 2 language-independent, Gen 1/2 battle & catch, core guards
      for (final token in [
        'mul32',
        'nextGen45Prng',
        'decryptGen45Mon',
        '0x03004350',
        '0x03004360',
        '0x030045C0',
        'POKEMON_GLD',
        'POKEMON_SLV',
        'battleModeAddr',
        'pokedexOwnedAddr',
        'boxCountAddr',
        'findNewlyOwnedSpecies',
        'getSystem',
        'safeReadString',
        '_PKSCOPE_TEST_MODE',
      ]) {
        expect(content, contains(token), reason: 'Missing Issue #140 token: $token');
      }
      expect(
        File('tool/test_pkscope_tracker.lua').existsSync(),
        isTrue,
        reason: 'Lua unit test suite must exist',
      );
      expect(
        File('tool/run_lua_tests.py').existsSync(),
        isTrue,
        reason: 'Lua test runner script must exist',
      );
    });

    test('docs/LUA_TRACKER_GUIDE.md exists and documents emulators, Gen 1-5, auth & Gen 6+ OCR', () {
      final doc = File('docs/LUA_TRACKER_GUIDE.md');
      expect(doc.existsSync(), isTrue, reason: 'Lua tracker guide must exist');
      final content = doc.readAsStringSync();
      for (final term in [
        'mGBA',
        'BizHawk',
        'DeSmuME',
        'Gen 1',
        'Gen 5',
        'Gen 6+',
        'server_session.json',
        'lua_spool',
        'TRANSPORT',
        'CUSTOM_PROFILE',
        'emu_1',
      ]) {
        expect(content, contains(term), reason: 'Guide missing section/term: $term');
      }
    });
  });

  group('Lua Tracker <-> LocalApiServer Integration', () {
    late Directory tempDbDir;
    late _LuaTestApiBackend backend;
    late LocalApiServer server;
    const token = 'lua-test-token-1234567890';

    setUp(() async {
      tempDbDir = await Directory.systemTemp.createTemp('pokevault_lua_test_');
      backend = _LuaTestApiBackend();
      server = LocalApiServer(
        backend: backend,
        databaseDirectory: tempDbDir.path,
        port: 0,
        customToken: token,
      );
      await server.start();
    });

    tearDown(() async {
      await server.stop();
      if (tempDbDir.existsSync()) {
        await tempDbDir.delete(recursive: true);
      }
    });

    Uri apiUri(String path) =>
        Uri.parse('http://127.0.0.1:${server.port}$path');

    Map<String, String> authHeaders() => {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };

    test('unauthenticated POST /api/shiny/inc returns 401', () async {
      final resp = await http.post(
        apiUri('/api/shiny/inc'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'huntId': 'hunt_mewtwo', 'instanceId': 'emu_1', 'step': 1}),
      );
      expect(resp.statusCode, 401);
      expect(backend.hunts.first.currentEncounters, 0);
    });

    test('multi-instance emu_1..emu_4 concurrent increments are lossless', () async {
      final futures = <Future<http.Response>>[];
      for (var round = 0; round < 5; round++) {
        for (final emu in ['emu_1', 'emu_2', 'emu_3', 'emu_4']) {
          futures.add(
            http.post(
              apiUri('/api/shiny/inc'),
              headers: authHeaders(),
              body: jsonEncode({
                'huntId': 'hunt_mewtwo',
                'instanceId': emu,
                'step': 1,
              }),
            ),
          );
        }
      }
      final responses = await Future.wait(futures);
      for (final r in responses) {
        expect(r.statusCode, 200);
      }
      expect(backend.hunts.first.currentEncounters, 20);
      expect(
        backend.recordedInstances.toSet(),
        containsAll(['emu_1', 'emu_2', 'emu_3', 'emu_4']),
      );
    });

    test('POST /api/shiny/phase respects caught=false vs caught=true', () async {
      backend.hunts.first.currentEncounters = 340;

      // Phase 1: fled/not caught -> Dex must NOT be marked caught
      final phase1 = await http.post(
        apiUri('/api/shiny/phase'),
        headers: authHeaders(),
        body: jsonEncode({
          'huntId': 'hunt_mewtwo',
          'caughtPokemonId': 41,
          'caughtPokemonName': 'Zubat',
          'encounters': 340,
          'caught': false,
        }),
      );
      expect(phase1.statusCode, 200);
      expect(backend.hunts.first.phase, 2);
      expect(backend.hunts.first.currentEncounters, 0);
      expect(backend.hunts.first.phaseHistory.length, 1);
      expect(backend.dexes.first.caughtIds, isNot(contains('41')));
      expect(backend.dexes.first.shinyIds, isNot(contains('41')));

      // Phase 2: caught=true -> Dex MUST be marked caught & shiny
      backend.hunts.first.currentEncounters = 120;
      final phase2 = await http.post(
        apiUri('/api/shiny/phase'),
        headers: authHeaders(),
        body: jsonEncode({
          'huntId': 'hunt_mewtwo',
          'caughtPokemonId': 92,
          'caughtPokemonName': 'Nebulak',
          'encounters': 120,
          'caught': true,
        }),
      );
      expect(phase2.statusCode, 200);
      expect(backend.hunts.first.phase, 3);
      expect(backend.dexes.first.caughtIds, contains('92'));
      expect(backend.dexes.first.shinyIds, contains('92'));
    });

    test('POST /api/dex/mark syncs caught & shiny pokemon from Lua catch event', () async {
      final markResp = await http.post(
        apiUri('/api/dex/mark'),
        headers: authHeaders(),
        body: jsonEncode({
          'dexId': 'dex_kanto',
          'pokemonId': 150,
          'shiny': true,
          'caught': true,
        }),
      );
      expect(markResp.statusCode, 200);
      final body = jsonDecode(markResp.body) as Map<String, dynamic>;
      expect(body['isCaught'], isTrue);
      expect(body['isShiny'], isTrue);
      expect(backend.dexes.first.caughtIds, contains('150'));
      expect(backend.dexes.first.shinyIds, contains('150'));
    });
  });

  group('Lua Tracker File-Spool Bridge <-> LocalApiServer', () {
    late Directory tempDbDir;
    late _LuaTestApiBackend backend;
    late LocalApiServer server;
    const token = 'lua-spool-token-1234567890';

    setUp(() async {
      tempDbDir = await Directory.systemTemp.createTemp('pkscope_lua_spool_');
      backend = _LuaTestApiBackend();
      server = LocalApiServer(
        backend: backend,
        databaseDirectory: tempDbDir.path,
        port: 0,
        customToken: token,
        enableLuaSpool: true,
        luaSpoolPollInterval: const Duration(hours: 1),
      );
      await server.start();
    });

    tearDown(() async {
      await server.stop();
      if (tempDbDir.existsSync()) {
        await tempDbDir.delete(recursive: true);
      }
    });

    File spoolFile(String name) =>
        File('${server.luaSpoolDirectory.path}${Platform.pathSeparator}$name');

    Future<void> writeSpool(String name, Object content) async {
      await server.luaSpoolDirectory.create(recursive: true);
      final encoded = content is String ? content : jsonEncode(content);
      await spoolFile(name).writeAsString(encoded, flush: true);
    }

    test('processes all 4 allowlisted endpoints, deletes files, and broadcasts WS events', () async {
      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/ws',
        headers: {'Authorization': 'Bearer $token'},
      );
      final receivedTypes = <String>[];
      final wsSub = ws.listen((msg) {
        final decoded = jsonDecode(msg as String) as Map<String, dynamic>;
        receivedTypes.add(decoded['type']?.toString() ?? '');
      });

      backend.hunts.first.currentEncounters = 5;
      await writeSpool('001_inc.json', {
        'token': token,
        'path': '/api/shiny/inc',
        'payload': {'huntId': 'hunt_mewtwo', 'instanceId': 'emu_1', 'step': 2},
      });
      await writeSpool('002_phase.json', {
        'token': token,
        'path': '/api/shiny/phase',
        'payload': {
          'huntId': 'hunt_mewtwo',
          'caughtPokemonId': 92,
          'caught': false,
        },
      });
      await writeSpool('003_mark.json', {
        'token': token,
        'path': '/api/dex/mark',
        'payload': {
          'dexId': 'dex_kanto',
          'pokemonId': 150,
          'shiny': true,
          'caught': true,
        },
      });
      await writeSpool('004_focus.json', {
        'token': token,
        'path': '/api/tracker/focus',
        'payload': {
          'instanceId': 'emu_1',
          'battleType': 'single',
          'enemies': [
            {'pokemonId': 150, 'shiny': true, 'inactive': false},
          ],
        },
      });

      final processed = await server.processLuaSpoolOnce();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(processed, 4);
      expect(backend.hunts.first.phase, 2);
      expect(backend.hunts.first.priorPhaseEncounters, 7);
      expect(backend.hunts.first.currentEncounters, 0);
      expect(backend.dexes.first.caughtIds, contains('150'));
      expect(backend.dexes.first.shinyIds, contains('150'));
      expect(backend.recordedInstances, contains('emu_1'));

      for (final f in [
        '001_inc.json',
        '002_phase.json',
        '003_mark.json',
        '004_focus.json',
      ]) {
        expect(spoolFile(f).existsSync(), isFalse, reason: '$f must be deleted');
      }

      expect(
        receivedTypes,
        containsAll([
          ApiEventType.huntUpdated.wireName,
          ApiEventType.huntPhaseAdded.wireName,
          ApiEventType.pokemonMarked.wireName,
          ApiEventType.trackerEvent.wireName,
        ]),
      );

      await wsSub.cancel();
      await ws.close();
    });

    test('rejects missing or invalid token and deletes rejected file', () async {
      await writeSpool('001_missing_token.json', {
        'path': '/api/shiny/inc',
        'payload': {'huntId': 'hunt_mewtwo', 'step': 1},
      });
      await writeSpool('002_wrong_token.json', {
        'token': 'wrong-token-0000000000',
        'path': '/api/shiny/inc',
        'payload': {'huntId': 'hunt_mewtwo', 'step': 1},
      });

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 0);
      expect(backend.hunts.first.currentEncounters, 0);
      expect(spoolFile('001_missing_token.json').existsSync(), isFalse);
      expect(spoolFile('002_wrong_token.json').existsSync(), isFalse);
    });

    test('ignores partial .tmp files without deleting them', () async {
      await writeSpool('001_partial.tmp', {
        'token': token,
        'path': '/api/shiny/inc',
        'payload': {'huntId': 'hunt_mewtwo', 'step': 1},
      });

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 0);
      expect(backend.hunts.first.currentEncounters, 0);
      expect(spoolFile('001_partial.tmp').existsSync(), isTrue);
    });

    test('discards malformed JSON safely while still processing subsequent valid file', () async {
      await writeSpool('001_corrupt.json', '{not valid json');
      await writeSpool('002_valid.json', {
        'token': token,
        'path': '/api/shiny/inc',
        'payload': {'huntId': 'hunt_mewtwo', 'instanceId': 'emu_2', 'step': 3},
      });

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 1);
      expect(backend.hunts.first.currentEncounters, 3);
      expect(spoolFile('001_corrupt.json').existsSync(), isFalse);
      expect(spoolFile('002_valid.json').existsSync(), isFalse);
    });

    test('discards oversized files (> 64 KB) safely', () async {
      final padding = 'A' * (LocalApiServer.maxLuaSpoolFileBytes + 128);
      await writeSpool('001_huge.json', {
        'token': token,
        'path': '/api/shiny/inc',
        'payload': {'huntId': 'hunt_mewtwo', 'step': 1, 'pad': padding},
      });

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 0);
      expect(backend.hunts.first.currentEncounters, 0);
      expect(spoolFile('001_huge.json').existsSync(), isFalse);
    });

    test('rejects non-allowlisted paths and deletes them', () async {
      await writeSpool('001_settings.json', {
        'token': token,
        'path': '/api/settings',
        'payload': {'foo': 'bar'},
      });
      await writeSpool('002_dexes.json', {
        'token': token,
        'path': '/api/dexes',
        'payload': {'title': 'Injected'},
      });

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 0);
      expect(backend.dexes.length, 1);
      expect(spoolFile('001_settings.json').existsSync(), isFalse);
      expect(spoolFile('002_dexes.json').existsSync(), isFalse);
    });

    test('rejects invalid /api/tracker/focus payloads', () async {
      await writeSpool('001_too_many.json', {
        'token': token,
        'path': '/api/tracker/focus',
        'payload': {
          'enemies': List.generate(
            6,
            (i) => {'pokemonId': i + 1, 'shiny': false, 'inactive': false},
          ),
        },
      });
      await writeSpool('002_bad_id.json', {
        'token': token,
        'path': '/api/tracker/focus',
        'payload': {
          'enemies': [
            {'pokemonId': 0, 'shiny': false, 'inactive': false},
          ],
        },
      });

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 0);
      expect(spoolFile('001_too_many.json').existsSync(), isFalse);
      expect(spoolFile('002_bad_id.json').existsSync(), isFalse);
    });

    test('processes multi-instance emu_1..emu_4 batch losslessly in chronological order', () async {
      final emus = ['emu_1', 'emu_2', 'emu_3', 'emu_4'];
      for (var i = 0; i < 12; i++) {
        final emu = emus[i % emus.length];
        final name = '${i.toString().padLeft(4, '0')}_$emu.json';
        await writeSpool(name, {
          'token': token,
          'path': '/api/shiny/inc',
          'payload': {'huntId': 'hunt_mewtwo', 'instanceId': emu, 'step': 1},
        });
      }

      final processed = await server.processLuaSpoolOnce();
      expect(processed, 12);
      expect(backend.hunts.first.currentEncounters, 12);
      expect(
        backend.recordedInstances,
        equals([
          'emu_1', 'emu_2', 'emu_3', 'emu_4',
          'emu_1', 'emu_2', 'emu_3', 'emu_4',
          'emu_1', 'emu_2', 'emu_3', 'emu_4',
        ]),
      );
    });
  });
}
