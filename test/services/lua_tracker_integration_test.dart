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
  Future<Map<String, dynamic>> exportData({String format = 'json'}) async => {};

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
}
