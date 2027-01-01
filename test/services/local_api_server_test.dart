import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/local_api_lifecycle.dart';
import 'package:pkscope/services/api/local_api_server.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/utils/app_environment.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiBackend implements LocalApiBackend {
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
  final List<DexFolder> folders = [DexFolder(id: 'folder_1', title: 'Main')];
  final Map<String, List<String>> structure = {
    'root': ['folder_1'],
    'folder_1': ['dex_kanto'],
  };
  final List<ShinyHunt> hunts = [
    ShinyHunt(
      id: 'hunt_1',
      title: 'Charmander Reset',
      pokemonId: 4,
      pokemonName: 'Glumanda',
      game: 'FireRed',
      generation: 3.0,
      method: 'Soft Reset',
      baseOdds: 8192.0,
      currentEncounters: 10,
      incrementStep: 1,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ];
  final List<Pokemon> catalog = [
    Pokemon(
      id: 4,
      nameDe: 'Glumanda',
      nameEn: 'Charmander',
      names: {'de': 'Glumanda', 'en': 'Charmander', 'ja': 'ヒトカゲ'},
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 45,
      evolutionChainId: 2,
      eggGroups: ['monster', 'dragon'],
      weight: 8.5,
      speed: 65,
      forms: [],
    ),
    Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      names: {'de': 'Pikachu', 'en': 'Pikachu', 'ja': 'ピカチュウ'},
      hasGenderDifferences: true,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: ['field', 'fairy'],
      weight: 6.0,
      speed: 90,
      forms: [],
    ),
  ];

  String uiLanguage = 'de';
  String pokemonLanguage = 'auto';
  bool syncTriggered = false;
  bool throwOnSync = false;
  bool trackerRunning = false;
  String? trackerWindow;
  ApiHttpException? trackerStartException;
  final List<String> seenInstances = [];

  @override
  Future<Map<String, dynamic>> getStatus() async => {
    'app': AppIdentity.appName,
    'version': AppIdentity.appVersion,
    'uiLanguage': uiLanguage,
    'pokemonLanguage': pokemonLanguage,
    'dexCount': dexes.length,
    'activeHuntCount': hunts.where((h) => h.isActive).length,
    'trackerRunning': trackerRunning,
  };

  @override
  Future<List<Map<String, dynamic>>> listDexes() async =>
      dexes.map((d) => d.toJson()).toList();

  @override
  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body) async {
    final dex = UserDex(
      id: body['id']?.toString() ?? 'dex_${dexes.length + 1}',
      title: body['title']?.toString() ?? 'New Dex',
      region: body['region']?.toString() ?? 'kanto_regional',
      includeGenders: (body['includeGenders'] as bool?) ?? false,
      includeRegional: (body['includeRegional'] as bool?) ?? false,
      includeMega: (body['includeMega'] as bool?) ?? false,
      includeGMax: (body['includeGMax'] as bool?) ?? false,
      includeOther: (body['includeOther'] as bool?) ?? false,
      isShinyDex: (body['isShinyDex'] as bool?) ?? false,
    );
    dexes.add(dex);
    return dex.toJson();
  }

  @override
  Future<Map<String, dynamic>?> updateDex(
    String dexId,
    Map<String, dynamic> body,
  ) async {
    final idx = dexes.indexWhere((d) => d.id == dexId);
    if (idx == -1) return null;
    final old = dexes[idx];
    final updated = UserDex(
      id: old.id,
      title: body['title']?.toString() ?? old.title,
      region: old.region,
      includeGenders: (body['includeGenders'] as bool?) ?? old.includeGenders,
      includeRegional: (body['includeRegional'] as bool?) ?? old.includeRegional,
      includeMega: (body['includeMega'] as bool?) ?? old.includeMega,
      includeGMax: (body['includeGMax'] as bool?) ?? old.includeGMax,
      includeOther: (body['includeOther'] as bool?) ?? old.includeOther,
      isShinyDex: (body['isShinyDex'] as bool?) ?? old.isShinyDex,
      caughtIds: old.caughtIds,
      shinyIds: old.shinyIds,
      ignoredIds: old.ignoredIds,
    );
    dexes[idx] = updated;
    return updated.toJson();
  }

  @override
  Future<bool> deleteDex(String dexId) async {
    final before = dexes.length;
    dexes.removeWhere((d) => d.id == dexId);
    return dexes.length < before;
  }

  @override
  Future<Map<String, dynamic>?> getDexEntries(String dexId) async {
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;
    return {
      'dex': dex.toJson(),
      'entries': catalog.map((p) {
        final uid = '${p.id}';
        return {
          'uniqueId': uid,
          'pokemonId': p.id,
          'name': p.getName(
            CoreI18n.resolveEffectivePokemonLanguage(uiLanguage, pokemonLanguage),
          ),
          'isCaught': dex.caughtIds.contains(uid),
          'isShiny': dex.shinyIds.contains(uid),
        };
      }).toList(),
    };
  }

  @override
  Future<Map<String, dynamic>?> markPokemon(Map<String, dynamic> body) async {
    final dexId = body['dexId']?.toString() ?? '';
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;

    final uid = body['uniqueId']?.toString() ?? body['pokemonId']?.toString() ?? '';
    if (uid.isEmpty) return null;

    final caught = body['caught'] as bool?;
    final shiny = body['shiny'] as bool?;
    if (caught == true && !dex.caughtIds.contains(uid)) {
      dex.caughtIds.add(uid);
    } else if (caught == false) {
      dex.caughtIds.remove(uid);
    }
    if (shiny == true && !dex.shinyIds.contains(uid)) {
      dex.shinyIds.add(uid);
    } else if (shiny == false) {
      dex.shinyIds.remove(uid);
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
    'folders': folders.map((f) => f.toJson()).toList(),
    'structure': structure,
  };

  @override
  Future<Map<String, dynamic>> createFolder(String title) async {
    final folder = DexFolder(id: 'folder_${folders.length + 1}', title: title);
    folders.add(folder);
    structure['root'] = [...(structure['root'] ?? []), folder.id];
    return folder.toJson();
  }

  @override
  Future<bool> deleteFolder(String folderId, {bool recursive = false}) async {
    final before = folders.length;
    folders.removeWhere((f) => f.id == folderId);
    return folders.length < before;
  }

  @override
  Future<List<Map<String, dynamic>>> searchPokemon(String query) async {
    final q = query.trim().toLowerCase();
    return catalog
        .where(
          (p) =>
              '${p.id}' == q ||
              p.names.values.any((n) => n.toLowerCase().contains(q)),
        )
        .map(
          (p) => {
            'id': p.id,
            'nameDe': p.nameDe,
            'nameEn': p.nameEn,
            'names': p.names,
            'captureRate': p.captureRate,
          },
        )
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> listShinyHunts() async =>
      hunts.map((h) => h.toJson()).toList();

  @override
  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body) async {
    final hunt = ShinyHunt(
      id: body['id']?.toString() ?? 'hunt_${hunts.length + 1}',
      title: body['title']?.toString() ?? 'Hunt',
      pokemonId: (body['pokemonId'] as num?)?.toInt() ?? 25,
      pokemonName: body['pokemonName']?.toString() ?? 'Pikachu',
      game: body['game']?.toString() ?? 'Scarlet',
      generation: (body['generation'] as num?)?.toDouble() ?? 9.0,
      method: body['method']?.toString() ?? 'Wild',
      baseOdds: (body['baseOdds'] as num?)?.toDouble() ?? 4096.0,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    hunts.add(hunt);
    return hunt.toJson();
  }

  @override
  Future<Map<String, dynamic>?> updateShinyHunt(
    String id,
    Map<String, dynamic> body,
  ) async {
    final hunt = hunts.where((h) => h.id == id).firstOrNull;
    if (hunt == null) return null;
    if (body['title'] != null) hunt.title = body['title'].toString();
    if (body['status'] != null) hunt.status = body['status'].toString();
    return hunt.toJson();
  }

  @override
  Future<bool> deleteShinyHunt(String id) async {
    final before = hunts.length;
    hunts.removeWhere((h) => h.id == id);
    return hunts.length < before;
  }

  @override
  Future<Map<String, dynamic>?> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  }) async {
    if (huntId == null || huntId.trim().isEmpty) {
      final active = hunts.where((h) => h.isActive).toList();
      if (active.length > 1) {
        throw StateError(
          'Multiple active shiny hunts found. Specify huntId: ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
        );
      }
    }
    final hunt = huntId != null
        ? hunts.where((h) => h.id == huntId).firstOrNull
        : hunts.where((h) => h.isActive).firstOrNull;
    if (hunt == null) return null;
    hunt.currentEncounters = (hunt.currentEncounters + step).clamp(0, 9999999);
    if (instanceId != null) seenInstances.add(instanceId);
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
    return hunt.toJson();
  }

  @override
  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) async {
    if (format == 'csv') {
      return {'format': 'csv', 'content': 'dex_id,title\ndex_kanto,Kanto Living Dex\n'};
    }
    return {
      'format': 'json',
      'dexes': dexes.map((d) => d.toJson()).toList(),
      'hunts': hunts.map((h) => h.toJson()).toList(),
    };
  }

  @override
  Future<Map<String, dynamic>> triggerSync() async {
    if (throwOnSync) {
      throw Exception('Sensitive /Users/secret/database/user_data.sqlite failure');
    }
    syncTriggered = true;
    return {'synced': true};
  }

  @override
  Future<Map<String, dynamic>> getSettings() async => {
    'uiLanguage': uiLanguage,
    'pokemonLanguage': pokemonLanguage,
  };

  @override
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) async {
    if (body['uiLanguage'] != null) uiLanguage = body['uiLanguage'].toString();
    if (body['pokemonLanguage'] != null) {
      pokemonLanguage = body['pokemonLanguage'].toString();
    }
    return getSettings();
  }

  @override
  Future<Map<String, dynamic>> getTrackerStatus() async => {
    'running': trackerRunning,
    'window': trackerWindow,
  };

  @override
  Future<List<Map<String, dynamic>>> listTrackerWindows() async => [
    {'title': 'mGBA - Pokemon FireRed', 'pid': 1234},
  ];

  @override
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body) async {
    final err = trackerStartException;
    if (err != null) throw err;
    trackerRunning = true;
    trackerWindow = body['window']?.toString() ?? 'mGBA';
    return getTrackerStatus();
  }

  @override
  Future<Map<String, dynamic>> stopTracker() async {
    trackerRunning = false;
    return getTrackerStatus();
  }

  Map<String, dynamic>? lastFocusPush;

  @override
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body) async {
    lastFocusPush = body;
    final enemies = body['enemies'] as List? ?? const [];
    return {
      'ok': true,
      'count': enemies.length,
      'battleType': body['battleType']?.toString() ?? 'single',
      'enemies': enemies,
    };
  }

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
  late Directory tempDir;
  late _FakeApiBackend backend;
  late LocalApiServer server;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_api_test_');
    backend = _FakeApiBackend();
    server = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
    );
  });

  tearDown(() async {
    await server.stop();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('writes secure session file on start and removes it on stop', () async {
    await server.start();
    expect(server.isRunning, isTrue);
    expect(server.port, greaterThan(0));

    final store = ServerSessionStore(databaseDirectory: tempDir.path);
    final session = await store.readSession();
    expect(session, isNotNull);
    expect(session!.port, server.port);
    expect(session.token.length, greaterThanOrEqualTo(43));

    await server.stop();
    expect(server.isRunning, isFalse);
    expect(await store.readSession(), isNull);
  });

  test('enforces Bearer token auth, omits wildcard CORS, and rejects malicious WS Origin', () async {
    await server.start();
    final baseUri = Uri.parse('http://127.0.0.1:${server.port}');

    // 1. Missing token -> 401
    final noAuth = await http.get(baseUri.replace(path: '/api/status'));
    expect(noAuth.statusCode, 401);
    expect(noAuth.headers['access-control-allow-origin'], isNull);

    // 2. Wrong token -> 401
    final badAuth = await http.get(
      baseUri.replace(path: '/api/status'),
      headers: {'Authorization': 'Bearer wrong-token'},
    );
    expect(badAuth.statusCode, 401);

    // 3. LAN bind or custom non-loopback IP without explicit custom token is rejected
    final unsafeLan = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      allowLan: true,
      customToken: '',
      port: 0,
    );
    await expectLater(unsafeLan.start(), throwsArgumentError);

    final unsafeCustomIp = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      bindHost: '192.168.1.50',
      customToken: '',
      port: 0,
    );
    await expectLater(unsafeCustomIp.start(), throwsArgumentError);

    // 4. Custom loopback bindHost + custom port works cleanly
    final customPortServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      bindHost: '127.0.0.1',
      port: 0,
    );
    await customPortServer.start();
    expect(customPortServer.effectiveBindHost, '127.0.0.1');
    await customPortServer.stop();

    // 4. WebSocket upgrade with foreign Origin -> rejected
    final wsUri = 'ws://127.0.0.1:${server.port}/ws';
    await expectLater(
      WebSocket.connect(
        wsUri,
        headers: {
          'Authorization': 'Bearer ${server.activeToken}',
          'Origin': 'https://evil.example',
        },
      ),
      throwsA(isA<WebSocketException>()),
    );
  });

  test('supports full REST CRUD, search, multi-instance shiny inc/phase, export, sync, tracker & WS events', () async {
    await server.start();
    final client = await PKScopeApiClient.discover(
      databaseDirectory: tempDir.path,
    );
    expect(client, isNotNull);
    addTearDown(client!.close);

    final eventStream = await client.connectEvents();
    final receivedEvents = <ApiEvent>[];
    final sub = eventStream.listen(receivedEvents.add);
    addTearDown(sub.cancel);

    final status = await client.getStatus();
    expect(status['dexCount'], 1);

    // Search
    final found = await client.searchPokemon('ヒトカゲ');
    expect(found.map((e) => e['id']), [4]);

    // Mark Pokemon
    final marked = await client.markPokemon({
      'dexId': 'dex_kanto',
      'uniqueId': '25',
      'caught': true,
      'shiny': true,
    });
    expect(marked['isCaught'], isTrue);
    expect(marked['isShiny'], isTrue);

    // Multi-emulator Shiny increment
    final incRes = await client.incrementShinyHunt(
      huntId: 'hunt_1',
      instanceId: 'emu_3',
      step: 4,
    );
    expect(incRes['current_encounters'], 14);
    expect(backend.seenInstances, contains('emu_3'));

    // Phase log
    final phaseRes = await client.addShinyPhase(
      huntId: 'hunt_1',
      caughtPokemonId: 41,
      caughtPokemonName: 'Zubat',
    );
    expect(phaseRes['phase'], 2);
    expect(phaseRes['current_encounters'], 0);

    // Export & Sync & Settings & Tracker
    final csvExport = await client.exportData(format: 'csv');
    expect(csvExport['format'], 'csv');
    await client.triggerSync();
    expect(backend.syncTriggered, isTrue);

    final settings = await client.updateSettings({'pokemonLanguage': 'ja'});
    expect(settings['pokemonLanguage'], 'ja');

    final tracker = await client.startTracker({'window': 'mGBA'});
    expect(tracker['running'], isTrue);

    // Give WebSocket loop a moment to deliver broadcast frames
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      receivedEvents.map((e) => e.type),
      containsAll([
        ApiEventType.pokemonMarked,
        ApiEventType.huntUpdated,
        ApiEventType.huntPhaseAdded,
        ApiEventType.settingsChanged,
        ApiEventType.syncCompleted,
      ]),
    );
  });

  test('rejects DNS-rebinding Host headers, enforces 1MB body cap, masks 500 errors, and surfaces multi-hunt StateError as 400', () async {
    await server.start();
    final baseUri = Uri.parse('http://127.0.0.1:${server.port}');

    // 1. DNS-rebinding Host header -> 403
    final client = HttpClient();
    addTearDown(client.close);
    final reqEvil = await client.get('127.0.0.1', server.port, '/api/status');
    reqEvil.headers.set('Authorization', 'Bearer ${server.activeToken}');
    reqEvil.headers.set('Host', 'evil.example.com:${server.port}');
    final resEvil = await reqEvil.close();
    expect(resEvil.statusCode, 403);
    await resEvil.drain<void>();

    // Loopback localhost Host header -> 200
    final reqLocalhost = await client.get('127.0.0.1', server.port, '/api/status');
    reqLocalhost.headers.set('Authorization', 'Bearer ${server.activeToken}');
    reqLocalhost.headers.set('Host', 'localhost:${server.port}');
    final resLocalhost = await reqLocalhost.close();
    expect(resLocalhost.statusCode, 200);
    await resLocalhost.drain<void>();

    // Wildcard 0.0.0.0 server allows literal LAN IP Host headers
    final lanServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      allowLan: true,
      customToken: 'lan-secret-token-12345678',
      port: 0,
    );
    await lanServer.start();
    addTearDown(lanServer.stop);

    final reqLanIp = await client.get('127.0.0.1', lanServer.port, '/api/status');
    reqLanIp.headers.set('Authorization', 'Bearer lan-secret-token-12345678');
    reqLanIp.headers.set('Host', '192.168.1.42:${lanServer.port}');
    final resLanIp = await reqLanIp.close();
    expect(resLanIp.statusCode, 200);
    await resLanIp.drain<void>();

    final reqLanEvil = await client.get('127.0.0.1', lanServer.port, '/api/status');
    reqLanEvil.headers.set('Authorization', 'Bearer lan-secret-token-12345678');
    reqLanEvil.headers.set('Host', 'attacker.invalid:${lanServer.port}');
    final resLanEvil = await reqLanEvil.close();
    expect(resLanEvil.statusCode, 403);
    await resLanEvil.drain<void>();

    // 2. Oversized JSON body (> 1 MB) -> 413
    final bigPayload = jsonEncode({'title': 'x' * (1024 * 1024 + 512)});
    final bigRes = await http.post(
      baseUri.replace(path: '/api/dexes'),
      headers: {
        'Authorization': 'Bearer ${server.activeToken}',
        'Content-Type': 'application/json',
      },
      body: bigPayload,
    );
    expect(bigRes.statusCode, 413);

    // 3. Unexpected backend exception -> 500 without leaking raw exception details
    backend.throwOnSync = true;
    final errRes = await http.post(
      baseUri.replace(path: '/api/sync'),
      headers: {'Authorization': 'Bearer ${server.activeToken}'},
    );
    expect(errRes.statusCode, 500);
    expect(errRes.body, isNot(contains('Sensitive')));
    expect(errRes.body, isNot(contains('user_data.sqlite')));
    backend.throwOnSync = false;

    // 4. Multiple active hunts without huntId -> 400 listing active hunt IDs
    await backend.createShinyHunt({'id': 'hunt_2', 'title': 'Eevee Hunt', 'pokemonId': 133});
    final ambigRes = await http.post(
      baseUri.replace(path: '/api/shiny/inc'),
      headers: {
        'Authorization': 'Bearer ${server.activeToken}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'step': 1}),
    );
    expect(ambigRes.statusCode, 400);
    expect(ambigRes.body, contains('hunt_1'));
    expect(ambigRes.body, contains('hunt_2'));
  });

  test('ProviderLocalApiBackend suppression depth prevents leaked/swallowed broadcasts on no-op and multi-flag updates', () async {
    final fakeDex = _TestDexProvider([
      UserDex(
        id: 'dex_1',
        title: 'Kanto',
        region: 'kanto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['1'],
      ),
    ]);
    final fakeHunts = _TestShinyHuntProvider();
    final fakeSettings = _TestSettingsProvider();

    final provBackend = ProviderLocalApiBackend(
      dexProvider: fakeDex,
      shinyHuntProvider: fakeHunts,
      settingsProvider: fakeSettings,
    );
    addTearDown(provBackend.dispose);

    final provServer = LocalApiServer(
      backend: provBackend,
      databaseDirectory: tempDir.path,
      port: 0,
    );
    provBackend.attachServer(provServer);
    await provServer.start();
    addTearDown(provServer.stop);

    final received = <ApiEvent>[];
    final client = PKScopeApiClient(
      baseUri: Uri.parse('http://127.0.0.1:${provServer.port}'),
      token: provServer.activeToken,
    );
    final eventsStream = await client.connectEvents();
    final sub = eventsStream.listen(received.add);
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // 1. No-op markPokemon (already caught '1') must NOT swallow the next GUI change
    await provBackend.markPokemon({
      'dexId': 'dex_1',
      'uniqueId': '1',
      'caught': true,
    });
    fakeDex.togglePokemon('dex_1', '4');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(
      received.where((e) => e.type == ApiEventType.dexUpdated).length,
      1,
      reason: 'GUI change after a no-op API call must still broadcast',
    );

    received.clear();

    // 2. Multi-flag markPokemon (2 notifyListeners calls) must NOT emit a spurious dexUpdated broadcast
    await provBackend.markPokemon({
      'dexId': 'dex_1',
      'uniqueId': '25',
      'caught': true,
      'shiny': true,
    });
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(
      received.where((e) => e.type == ApiEventType.dexUpdated),
      isEmpty,
      reason: 'API-originated multi-flag update must suppress all internal provider notifications',
    );
  });

  test('enforces per-IP rate limiting (429 + Retry-After) and explicit malformed JSON 400', () async {
    final limitedServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
      maxRequestsPerSecond: 5,
    );
    await limitedServer.start();
    addTearDown(limitedServer.stop);

    final headers = {'Authorization': 'Bearer ${limitedServer.activeToken}'};

    // Malformed JSON -> 400 with clear message
    final badJsonRes = await http.post(
      Uri.parse('http://127.0.0.1:${limitedServer.port}/api/dexes'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: '{not-valid-json',
    );
    expect(badJsonRes.statusCode, 400);
    expect(jsonDecode(badJsonRes.body)['error'], contains('Invalid JSON'));

    // Burst of 8 status requests (total 9 within 1s) -> hits 429 after 5 requests
    final statuses = <http.Response>[];
    for (var i = 0; i < 8; i++) {
      statuses.add(
        await http.get(
          Uri.parse('http://127.0.0.1:${limitedServer.port}/api/status'),
          headers: headers,
        ),
      );
    }
    expect(statuses.any((r) => r.statusCode == 429), isTrue);
    final rejected = statuses.firstWhere((r) => r.statusCode == 429);
    expect(rejected.headers['retry-after'], isNotNull);
    expect(jsonDecode(rejected.body)['error'], isNotEmpty);
  });

  test('LocalApiLifecycle migrates plaintext token, converges concurrent updates, and disposes old backend on rebind', () async {
    final lifecycleDir = await Directory.systemTemp.createTemp('pokevault_lifecycle_test_');
    addTearDown(() async {
      await LocalApiLifecycle.instance.stop();
      LocalApiLifecycle.instance.resetForTesting();
      await lifecycleDir.delete(recursive: true);
    });

    SharedPreferences.setMockInitialValues({
      'localApiEnabled': true,
      'localApiHost': '127.0.0.1',
      'localApiPort': 0,
      'localApiAllowLan': false,
      'localApiCustomToken': 'migrated_legacy_token_xyz',
    });

    final dex1 = _TestDexProvider([]);
    final hunt1 = _TestShinyHuntProvider();
    final settings1 = _TestSettingsProvider();

    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex1,
      shinyHuntProvider: hunt1,
      settingsProvider: settings1,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );

    final store = ServerSessionStore(databaseDirectory: lifecycleDir.path);
    expect(await store.readCustomToken(), 'migrated_legacy_token_xyz');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('localApiCustomToken'), isNull);
    expect(LocalApiLifecycle.instance.isRunning, isTrue);
    expect(LocalApiLifecycle.instance.activeToken, 'migrated_legacy_token_xyz');

    // Concurrent config updates must not drop the second call
    final f1 = LocalApiLifecycle.instance.setNetworkConfig(
      host: '127.0.0.1',
      port: 59124,
      allowLan: false,
      customToken: 'token_first_call',
    );
    final f2 = LocalApiLifecycle.instance.setNetworkConfig(
      host: '127.0.0.1',
      port: 59125,
      allowLan: false,
      customToken: 'token_second_call',
    );
    await Future.wait([f1, f2]);
    expect(LocalApiLifecycle.instance.configuredPort, 59125);
    expect(LocalApiLifecycle.instance.activeToken, 'token_second_call');
    expect(await store.readCustomToken(), 'token_second_call');

    // Rebinding new provider instances disposes old backend listener without leaking
    final dex2 = _TestDexProvider([]);
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex2,
      shinyHuntProvider: hunt1,
      settingsProvider: settings1,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(dex1.hasListeners, isFalse);
    expect(dex2.hasListeners, isTrue);
  });

  test('LocalApiLifecycle uses dev port 59124 in dev mode, prod port 59123 in prod mode, and honors custom port', () async {
    final lifecycleDir = await Directory.systemTemp.createTemp('pkscope_lifecycle_port_test_');
    addTearDown(() async {
      AppEnvironment.resetForTesting();
      await LocalApiLifecycle.instance.stop();
      LocalApiLifecycle.instance.resetForTesting();
      await lifecycleDir.delete(recursive: true);
    });

    final dex = _TestDexProvider([]);
    final hunt = _TestShinyHuntProvider();
    final settings = _TestSettingsProvider();

    // Dev mode without stored localApiPort -> 59124
    AppEnvironment.debugOverrideIsDebugMode = true;
    AppEnvironment.debugUseFlavorOverride = true;
    AppEnvironment.debugOverrideAppFlavor = null;
    LocalApiLifecycle.instance.resetForTesting();
    SharedPreferences.setMockInitialValues({'localApiEnabled': false});
    expect(LocalApiLifecycle.defaultPort, 59124);
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunt,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(LocalApiLifecycle.instance.configuredPort, 59124);

    // Prod mode without stored localApiPort -> 59123
    AppEnvironment.debugOverrideIsDebugMode = false;
    AppEnvironment.debugOverrideAppFlavor = 'prod';
    LocalApiLifecycle.instance.resetForTesting();
    SharedPreferences.setMockInitialValues({'localApiEnabled': false});
    expect(LocalApiLifecycle.defaultPort, 59123);
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunt,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(LocalApiLifecycle.instance.configuredPort, 59123);

    // Explicit custom port overrides default in both dev and prod modes
    AppEnvironment.debugOverrideIsDebugMode = true;
    AppEnvironment.debugOverrideAppFlavor = 'dev';
    LocalApiLifecycle.instance.resetForTesting();
    SharedPreferences.setMockInitialValues({
      'localApiEnabled': false,
      'localApiPort': 59200,
    });
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunt,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(LocalApiLifecycle.instance.configuredPort, 59200);
  });

  test('POST /api/tracker/focus enforces auth, validates payloads, pushes 3 enemies, clears, and broadcasts WS event', () async {
    await server.start();
    final baseUri = Uri.parse('http://127.0.0.1:${server.port}/api/tracker/focus');
    final authHeaders = {
      'Authorization': 'Bearer ${server.activeToken}',
      'Content-Type': 'application/json',
    };

    // 1. Missing token -> 401
    final noAuth = await http.post(baseUri, body: jsonEncode({'enemies': []}));
    expect(noAuth.statusCode, 401);

    // Connect WS to verify trackerEvent broadcast
    final client = PKScopeApiClient(
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      token: server.activeToken,
    );
    final received = <ApiEvent>[];
    final sub = (await client.connectEvents()).listen(received.add);
    addTearDown(() async {
      await sub.cancel();
      client.close();
    });
    await Future<void>.delayed(const Duration(milliseconds: 25));

    // 2. Valid 3-enemy Gen-5 Rotation Battle push -> 200
    final okRes = await http.post(
      baseUri,
      headers: authHeaders,
      body: jsonEncode({
        'battleType': 'rotation',
        'instanceId': 'slot_1',
        'enemies': [
          {'pokemonId': 227, 'shiny': false, 'inactive': false},
          {'pokemonId': 523, 'shiny': true, 'inactive': false},
          {'pokemonId': 114, 'shiny': false, 'inactive': true},
        ],
      }),
    );
    expect(okRes.statusCode, 200);
    final okJson = jsonDecode(okRes.body) as Map<String, dynamic>;
    expect(okJson['ok'], isTrue);
    expect(okJson['count'], 3);
    expect(okJson['battleType'], 'rotation');
    expect(backend.lastFocusPush?['instanceId'], 'slot_1');

    // 3. Clear focus with empty enemies list -> 200
    final clearRes = await http.post(
      baseUri,
      headers: authHeaders,
      body: jsonEncode({'enemies': []}),
    );
    expect(clearRes.statusCode, 200);
    expect((jsonDecode(clearRes.body) as Map<String, dynamic>)['count'], 0);

    // 4. Adversarial: enemies not a list -> 400
    final badType = await http.post(
      baseUri,
      headers: authHeaders,
      body: jsonEncode({'enemies': 'not-a-list'}),
    );
    expect(badType.statusCode, 400);

    // 5. Adversarial: > 5 enemies -> 400
    final tooMany = await http.post(
      baseUri,
      headers: authHeaders,
      body: jsonEncode({
        'enemies': List.generate(6, (i) => {'pokemonId': i + 1}),
      }),
    );
    expect(tooMany.statusCode, 400);

    // 6. Adversarial: invalid pokemonId -> 400
    final badId = await http.post(
      baseUri,
      headers: authHeaders,
      body: jsonEncode({
        'enemies': [
          {'pokemonId': -5},
        ],
      }),
    );
    expect(badId.statusCode, 400);

    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(
      received.where((e) => e.type == ApiEventType.trackerEvent).length,
      greaterThanOrEqualTo(2),
    );
  });

  test('ProviderLocalApiBackend.pushTrackerFocus resolves pokemon names and propagates isInactive to DesktopTrackerService', () async {
    final fakeDex = _TestDexProvider(
      [],
      allPokemon: [
        Pokemon(
          id: 227,
          nameDe: 'Panzaeron',
          nameEn: 'Skarmory',
          names: const {'de': 'Panzaeron', 'en': 'Skarmory'},
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 25,
          evolutionChainId: 118,
          eggGroups: const ['flying'],
          weight: 50.5,
          speed: 70,
          forms: const [],
        ),
        Pokemon(
          id: 523,
          nameDe: 'Zebritz',
          nameEn: 'Zebstrika',
          names: const {'de': 'Zebritz', 'en': 'Zebstrika'},
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 75,
          evolutionChainId: 267,
          eggGroups: const ['ground'],
          weight: 79.5,
          speed: 116,
          forms: const [],
        ),
      ],
    );
    final provBackend = ProviderLocalApiBackend(
      dexProvider: fakeDex,
      shinyHuntProvider: _TestShinyHuntProvider(),
      settingsProvider: _TestSettingsProvider(),
    );
    addTearDown(() async {
      DesktopTrackerService.instance.applyExternalFocus(events: const []);
      provBackend.dispose();
    });

    final res = await provBackend.pushTrackerFocus({
      'battleType': 'rotation',
      'enemies': [
        {'pokemonId': 227, 'shiny': false, 'inactive': true},
        {'pokemonId': 523, 'shiny': true, 'inactive': false},
        {'pokemonId': 999, 'shiny': false, 'inactive': false},
      ],
    });
    expect(res['ok'], isTrue);
    expect(res['count'], 3);

    final focus = DesktopTrackerService.instance.activeFocusEventsNotifier.value;
    expect(focus, hasLength(3));
    expect(focus[0].pokemonId, 227);
    expect(focus[0].matchedName, 'Skarmory');
    expect(focus[0].isInactive, isTrue);
    expect(focus[1].pokemonId, 523);
    expect(focus[1].matchedName, 'Zebstrika');
    expect(focus[1].isShiny, isTrue);
    expect(focus[1].isInactive, isFalse);
    expect(focus[2].matchedName, '#999');
    expect(DesktopTrackerService.instance.latestEventNotifier.value?.pokemonId, 523);
  });

  test('ProviderLocalApiBackend.pushTrackerFocus forwards instanceId and parses instanceIndex safely', () async {
    final provBackend = ProviderLocalApiBackend(
      dexProvider: _TestDexProvider([]),
      shinyHuntProvider: _TestShinyHuntProvider(),
      settingsProvider: _TestSettingsProvider(),
    );
    addTearDown(() async {
      DesktopTrackerService.instance.applyExternalFocus(events: const []);
      provBackend.dispose();
    });

    final withNumeric = await provBackend.pushTrackerFocus({
      'battleType': 'rotation',
      'instanceId': 'emu-2',
      'enemies': [
        {'pokemonId': 227, 'shiny': false, 'inactive': false},
      ],
    });
    expect(withNumeric['instanceId'], 'emu-2');
    final evNumeric = DesktopTrackerService.instance.activeFocusEventsNotifier.value.single;
    expect(evNumeric.instanceIndex, 2);
    expect(evNumeric.rawText, contains('emu-2'));

    final withNonNumeric = await provBackend.pushTrackerFocus({
      'battleType': 'single',
      'instanceId': 'main',
      'enemies': [
        {'pokemonId': 523, 'shiny': false, 'inactive': false},
      ],
    });
    expect(withNonNumeric['instanceId'], 'main');
    final evNonNumeric = DesktopTrackerService.instance.activeFocusEventsNotifier.value.single;
    expect(evNonNumeric.instanceIndex, isNull);
    expect(evNonNumeric.rawText, contains('main'));

    final withoutInstance = await provBackend.pushTrackerFocus({
      'battleType': 'single',
      'enemies': [
        {'pokemonId': 114, 'shiny': false, 'inactive': false},
      ],
    });
    expect(withoutInstance.containsKey('instanceId'), isFalse);
    final evNone = DesktopTrackerService.instance.activeFocusEventsNotifier.value.single;
    expect(evNone.instanceIndex, isNull);
    expect(evNone.rawText, 'lua_tracker:single');
  });

  test('enforces minimum 24-character custom token for LAN / non-loopback bindings', () async {
    expect(LocalApiServer.minLanTokenLength, 24);
    expect(LocalApiServer.isLanTokenValid('a' * 23), isFalse);
    expect(LocalApiServer.isLanTokenValid('a' * 24), isTrue);
    expect(LocalApiServer.isLanTokenValid('   ${'a' * 23}   '), isFalse);

    // 23-char token rejected for allowLan: true
    final shortLan = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      allowLan: true,
      customToken: 'a' * 23,
      port: 0,
    );
    await expectLater(shortLan.start(), throwsA(isA<ArgumentError>()));

    // 23-char token rejected for non-loopback bindHost
    final shortCustomHost = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      bindHost: '192.168.1.50',
      customToken: 'a' * 23,
      port: 0,
    );
    await expectLater(shortCustomHost.start(), throwsA(isA<ArgumentError>()));

    // 24-char token accepted for allowLan: true
    final validLan = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      allowLan: true,
      customToken: 'a' * 24,
      port: 0,
    );
    await validLan.start();
    await validLan.stop();

    // Short custom token still allowed on loopback
    final loopbackShort = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      bindHost: '127.0.0.1',
      customToken: 'short',
      port: 0,
    );
    await loopbackShort.start();
    await loopbackShort.stop();

    // LocalApiLifecycle rejects < 24 chars on setNetworkConfig
    final lifecycleDir = await Directory.systemTemp.createTemp('pkscope_lan_min_tok_');
    addTearDown(() async {
      await LocalApiLifecycle.instance.stop();
      LocalApiLifecycle.instance.resetForTesting();
      await lifecycleDir.delete(recursive: true);
    });
    await expectLater(
      LocalApiLifecycle.instance.setNetworkConfig(
        host: '0.0.0.0',
        port: 59124,
        allowLan: true,
        customToken: 'a' * 23,
      ),
      throwsA(isA<ArgumentError>()),
    );

    // LocalApiLifecycle keeps server stopped and populates lastError for legacy short LAN token
    final store = ServerSessionStore(databaseDirectory: lifecycleDir.path);
    await store.writeCustomToken('too_short_token');
    SharedPreferences.setMockInitialValues({
      'localApiEnabled': true,
      'localApiHost': '0.0.0.0',
      'localApiPort': 0,
      'localApiAllowLan': true,
    });
    final dex = _TestDexProvider([]);
    final hunt = _TestShinyHuntProvider();
    final settings = _TestSettingsProvider();
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunt,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(LocalApiLifecycle.instance.isRunning, isFalse);
    expect(LocalApiLifecycle.instance.lastError, isNotNull);
    expect(LocalApiLifecycle.instance.lastError, contains('24'));
  });

  test('applies per-IP 401 rate-limiting with exponential backoff and reset on valid auth', () async {
    var now = DateTime.utc(2026, 12, 25, 12, 0, 0);
    final authServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
      maxAuthFailuresPerWindow: 5,
      authFailureWindow: const Duration(seconds: 60),
      initialAuthLockout: const Duration(seconds: 15),
      maxAuthLockout: const Duration(seconds: 45),
      clock: () => now,
    );
    await authServer.start();
    addTearDown(authServer.stop);

    final statusUri = Uri.parse('http://127.0.0.1:${authServer.port}/api/status');

    // First 5 failures return 401
    for (var i = 0; i < 5; i++) {
      final res = await http.get(
        statusUri,
        headers: {'Authorization': 'Bearer wrong-$i'},
      );
      expect(res.statusCode, 401);
    }

    // 6th request during lockout returns 429 with Retry-After: 15, even with valid token
    final lockedRes = await http.get(
      statusUri,
      headers: {'Authorization': 'Bearer ${authServer.activeToken}'},
    );
    expect(lockedRes.statusCode, 429);
    expect(lockedRes.headers['retry-after'], '15');

    // Advance 15s -> lockout expires; 5 more failures trigger 30s lockout
    now = now.add(const Duration(seconds: 15));
    for (var i = 0; i < 5; i++) {
      final res = await http.get(
        statusUri,
        headers: {'Authorization': 'Bearer wrong-again-$i'},
      );
      expect(res.statusCode, 401);
    }
    final lockedRes2 = await http.get(
      statusUri,
      headers: {'Authorization': 'Bearer ${authServer.activeToken}'},
    );
    expect(lockedRes2.statusCode, 429);
    expect(lockedRes2.headers['retry-after'], '30');

    // Advance 30s -> 5 more failures hit maxAuthLockout cap (45s, not 60s)
    now = now.add(const Duration(seconds: 30));
    for (var i = 0; i < 5; i++) {
      final res = await http.get(
        statusUri,
        headers: {'Authorization': 'Bearer wrong-cap-$i'},
      );
      expect(res.statusCode, 401);
    }
    final lockedResCap = await http.get(
      statusUri,
      headers: {'Authorization': 'Bearer wrong-cap-check'},
    );
    expect(lockedResCap.statusCode, 429);
    expect(lockedResCap.headers['retry-after'], '45');

    // Advance 45s -> valid auth succeeds and resets failure count & strikes
    now = now.add(const Duration(seconds: 45));
    final okRes = await http.get(
      statusUri,
      headers: {'Authorization': 'Bearer ${authServer.activeToken}'},
    );
    expect(okRes.statusCode, 200);

    // Next 5 failures via /ws upgrade also trigger initial 15s lockout (reset verified)
    Future<({int statusCode, String? retryAfter})> attemptWsUpgrade(String token) async {
      final client = HttpClient();
      try {
        final req = await client.get('127.0.0.1', authServer.port, '/ws');
        req.persistentConnection = false;
        req.headers.set('Authorization', 'Bearer $token');
        req.headers.set('Connection', 'Upgrade');
        req.headers.set('Upgrade', 'websocket');
        req.headers.set('Sec-WebSocket-Version', '13');
        req.headers.set('Sec-WebSocket-Key', 'dGhlIHNhbXBsZSBub25jZQ==');
        final res = await req.close();
        final retryAfter = res.headers.value('retry-after');
        await res.drain<void>();
        return (statusCode: res.statusCode, retryAfter: retryAfter);
      } finally {
        client.close(force: true);
      }
    }

    for (var i = 0; i < 5; i++) {
      final res = await attemptWsUpgrade('bad-ws-$i');
      expect(res.statusCode, 401);
    }
    final lockedWsRes = await attemptWsUpgrade(authServer.activeToken);
    expect(lockedWsRes.statusCode, 429);
    expect(lockedWsRes.retryAfter, '15');
  });

  test('caps concurrent WebSocket clients with HTTP 503 and reuses freed slots', () async {
    expect(LocalApiServer.defaultMaxWebSocketClients, 32);
    final wsServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
      maxWebSocketClients: 2,
    );
    await wsServer.start();
    addTearDown(wsServer.stop);

    final wsUrl = 'ws://127.0.0.1:${wsServer.port}/ws';
    final headers = {'Authorization': 'Bearer ${wsServer.activeToken}'};

    final ws1 = await WebSocket.connect(wsUrl, headers: headers);
    addTearDown(() async => ws1.close());
    final ws2 = await WebSocket.connect(wsUrl, headers: headers);
    addTearDown(() async => ws2.close());
    for (var i = 0; i < 20 && wsServer.connectedClientCount < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(wsServer.connectedClientCount, 2);

    // 3rd WebSocket upgrade must be rejected with HTTP 503 JSON error
    final client = HttpClient();
    addTearDown(client.close);
    final req3 = await client.get('127.0.0.1', wsServer.port, '/ws');
    req3.headers.set('Authorization', 'Bearer ${wsServer.activeToken}');
    req3.headers.set('Connection', 'Upgrade');
    req3.headers.set('Upgrade', 'websocket');
    req3.headers.set('Sec-WebSocket-Version', '13');
    req3.headers.set('Sec-WebSocket-Key', 'dGhlIHNhbXBsZSBub25jZQ==');
    final res3 = await req3.close();
    expect(res3.statusCode, HttpStatus.serviceUnavailable);
    final body3 = jsonDecode(await utf8.decoder.bind(res3).join()) as Map<String, dynamic>;
    expect(body3['error'], contains('WebSocket'));

    // Closing one existing socket frees a slot for a new client
    await ws1.close();
    for (var i = 0; i < 20 && wsServer.connectedClientCount > 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final ws3 = await WebSocket.connect(wsUrl, headers: headers);
    addTearDown(() async => ws3.close());
    for (var i = 0; i < 20 && wsServer.connectedClientCount < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(wsServer.connectedClientCount, 2);
  });

  test('POST /api/tracker/start propagates 501/409 without broadcasting trackerEvent and broadcasts on 200 resume', () async {
    final testServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
    );
    await testServer.start();
    addTearDown(testServer.stop);

    final wsUrl = 'ws://127.0.0.1:${testServer.port}/ws';
    final ws = await WebSocket.connect(
      wsUrl,
      headers: {'Authorization': 'Bearer ${testServer.activeToken}'},
    );
    addTearDown(() async => ws.close());

    final receivedEvents = <ApiEvent>[];
    final sub = ws.listen((raw) {
      receivedEvents.add(ApiEvent.fromJsonString(raw.toString()));
    });
    addTearDown(sub.cancel);

    final startUri = Uri.parse('http://127.0.0.1:${testServer.port}/api/tracker/start');
    final authHeaders = {
      'Authorization': 'Bearer ${testServer.activeToken}',
      'Content-Type': 'application/json',
    };

    // 501 Not Implemented (cold start unsupported)
    backend.trackerStartException = const ApiHttpException(
      HttpStatus.notImplemented,
      'Cold-starting the Desktop Tracker via API is not supported.',
      extra: {'running': false},
    );
    final res501 = await http.post(startUri, headers: authHeaders, body: '{}');
    expect(res501.statusCode, HttpStatus.notImplemented);
    final body501 = jsonDecode(res501.body) as Map<String, dynamic>;
    expect(body501['error'], contains('Cold-starting'));
    expect(body501['running'], isFalse);

    // 409 Conflict (already running)
    backend.trackerStartException = const ApiHttpException(
      HttpStatus.conflict,
      'Desktop Tracker is already running.',
      extra: {'running': true, 'paused': false},
    );
    final res409 = await http.post(startUri, headers: authHeaders, body: '{}');
    expect(res409.statusCode, HttpStatus.conflict);
    final body409 = jsonDecode(res409.body) as Map<String, dynamic>;
    expect(body409['error'], contains('already running'));
    expect(body409['running'], isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      receivedEvents.where((e) => e.type == ApiEventType.trackerEvent),
      isEmpty,
    );

    // 200 OK (resume paused session) broadcasts trackerEvent
    backend.trackerStartException = null;
    final res200 = await http.post(startUri, headers: authHeaders, body: '{}');
    expect(res200.statusCode, HttpStatus.ok);
    for (var i = 0; i < 20 && receivedEvents.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(
      receivedEvents.any((e) => e.type == ApiEventType.trackerEvent),
      isTrue,
    );
  });

  test('handles abrupt client disconnect mid-request without crashing or throwing unhandled errors', () async {
    final testServer = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
    );
    await testServer.start();
    addTearDown(testServer.stop);

    for (var i = 0; i < 5; i++) {
      final raw = await Socket.connect('127.0.0.1', testServer.port);
      raw.write(
        'GET /api/status HTTP/1.1\r\n'
        'Host: 127.0.0.1:${testServer.port}\r\n'
        'Authorization: Bearer ${testServer.activeToken}\r\n'
        'Connection: close\r\n\r\n',
      );
      await raw.flush();
      raw.destroy();
    }

    await Future<void>.delayed(const Duration(milliseconds: 50));
    final ok = await http.get(
      Uri.parse('http://127.0.0.1:${testServer.port}/api/status'),
      headers: {'Authorization': 'Bearer ${testServer.activeToken}'},
    );
    expect(ok.statusCode, HttpStatus.ok);
  });

  test('LocalApiLifecycle stops a running loopback server if LAN is enabled without a valid token', () async {
    final lifecycleDir = await Directory.systemTemp.createTemp('pkscope_lan_stop_');
    addTearDown(() async {
      await LocalApiLifecycle.instance.stop();
      LocalApiLifecycle.instance.resetForTesting();
      await lifecycleDir.delete(recursive: true);
    });

    final dex = _TestDexProvider([]);
    final hunt = _TestShinyHuntProvider();
    final settings = _TestSettingsProvider();

    // 1. Start healthy loopback server
    SharedPreferences.setMockInitialValues({
      'localApiEnabled': true,
      'localApiHost': '127.0.0.1',
      'localApiPort': 0,
      'localApiAllowLan': false,
    });
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunt,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(LocalApiLifecycle.instance.isRunning, isTrue);

    // 2. Re-sync with allowLan=true and empty token -> server must stop and set lastError
    SharedPreferences.setMockInitialValues({
      'localApiEnabled': true,
      'localApiHost': '127.0.0.1',
      'localApiPort': 0,
      'localApiAllowLan': true,
    });
    await LocalApiLifecycle.instance.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunt,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: lifecycleDir.path,
    );
    expect(LocalApiLifecycle.instance.isRunning, isFalse);
    expect(LocalApiLifecycle.instance.lastError, isNotNull);
    expect(LocalApiLifecycle.instance.lastError, contains('24'));
  });

  test('ProviderLocalApiBackend enriches shiny hunt JSON with gender-aware target odds and normalizes targetGender', () async {
    final torchic = Pokemon(
      id: 255,
      nameDe: 'Flemmli',
      nameEn: 'Torchic',
      hasGenderDifferences: true,
      genderRate: 1, // 12.5% female
      captureRate: 45,
      evolutionChainId: 130,
      eggGroups: const ['field'],
      weight: 2.5,
      speed: 45,
      forms: const [],
    );
    final dex = _TestDexProvider(const [], allPokemon: [torchic]);
    final hunts = <ShinyHunt>[];
    final huntProv = _MutableTestShinyHuntProvider(hunts);
    final settings = _TestSettingsProvider();
    final providerBackend = ProviderLocalApiBackend(
      dexProvider: dex,
      shinyHuntProvider: huntProv,
      settingsProvider: settings,
    );
    addTearDown(providerBackend.dispose);

    final created = await providerBackend.createShinyHunt({
      'id': 'torchic_f',
      'title': 'Female Torchic',
      'pokemonId': 255,
      'pokemonName': 'Torchic',
      'baseOdds': 8192.0,
      'generation': 3.0,
      'targetGender': 'female',
      'customFormProbability': 2.5, // invalid > 1.0 -> must be ignored
    });
    expect(created['effective_target_odds'], closeTo(65536.0, 0.01));
    expect(created['has_target_modifier'], isTrue);
    expect(created['custom_form_probability'], isNull);

    final createdAny = await providerBackend.createShinyHunt({
      'id': 'torchic_any',
      'title': 'Any Torchic',
      'pokemonId': 255,
      'pokemonName': 'Torchic',
      'baseOdds': 8192.0,
      'targetGender': 'any',
    });
    expect(createdAny['target_gender'], isNull);
    expect(createdAny['effective_target_odds'], closeTo(8192.0, 0.01));
    expect(createdAny['has_target_modifier'], isFalse);

    final listed = await providerBackend.listShinyHunts();
    final femaleEntry = listed.firstWhere((h) => h['id'] == 'torchic_f');
    expect(femaleEntry['effective_target_odds'], closeTo(65536.0, 0.01));
    expect(femaleEntry['has_target_modifier'], isTrue);
  });

  test('ProviderLocalApiBackend.addShinyPhase trims caughtFormName and ignores whitespace-only form names', () async {
    final targetDex = UserDex(
      id: 'dex_phase_trim',
      title: 'Shiny Dex',
      region: 'national',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
      caughtIds: [],
      shinyIds: [],
    );
    final dex = _TestDexProvider([targetDex]);
    final now = DateTime.utc(2026, 12, 28, 12, 0);
    final hunts = <ShinyHunt>[
      ShinyHunt(
        id: 'sinistea_hunt',
        title: 'Sinistea Hunt',
        pokemonId: 854,
        pokemonName: 'Sinistea',
        game: 'Sword',
        generation: 8.0,
        method: 'Wild',
        baseOdds: 4096.0,
        targetDexId: 'dex_phase_trim',
        createdAt: now,
        updatedAt: now,
      ),
    ];
    final huntProv = _MutableTestShinyHuntProvider(hunts);
    final settings = _TestSettingsProvider();
    final providerBackend = ProviderLocalApiBackend(
      dexProvider: dex,
      shinyHuntProvider: huntProv,
      settingsProvider: settings,
    );
    addTearDown(providerBackend.dispose);

    await providerBackend.addShinyPhase(
      huntId: 'sinistea_hunt',
      caughtPokemonId: 854,
      caughtPokemonName: 'Sinistea',
      caughtFormName: '  antique  ',
      encounters: 120,
      caught: true,
    );
    expect(hunts.single.phaseHistory.last.caughtFormName, equals('antique'));
    expect(dex.markedCaughtAndShiny, contains('dex_phase_trim:854_antique'));

    await providerBackend.addShinyPhase(
      huntId: 'sinistea_hunt',
      caughtPokemonId: 854,
      caughtPokemonName: 'Sinistea',
      caughtFormName: '   ',
      encounters: 50,
      caught: true,
    );
    expect(hunts.single.phaseHistory.last.caughtFormName, isNull);
    expect(dex.markedCaughtAndShiny, contains('dex_phase_trim:854'));
  });
}

class _MutableTestShinyHuntProvider extends ChangeNotifier implements ShinyHuntProvider {
  final List<ShinyHunt> _hunts;
  _MutableTestShinyHuntProvider(this._hunts);

  @override
  Future<void> get initialized => Future.value();

  @override
  List<ShinyHunt> get hunts => _hunts;

  @override
  List<ShinyHunt> get activeHunts => _hunts.where((h) => h.deletedAt == 0 && !h.isCompleted).toList();

  @override
  ShinyHunt? getHuntById(String id) => _hunts.where((h) => h.id == id).firstOrNull;

  @override
  Future<void> createHunt(ShinyHunt hunt) async {
    _hunts.add(hunt);
    notifyListeners();
  }

  @override
  Future<void> recordPhaseShiny(
    String huntId, {
    String? caughtPokemonName,
    int? caughtPokemonId,
    String? caughtFormName,
    String? caughtGender,
    bool removeFromTargetForms = false,
    String? phaseUniqueId,
    int? encounters,
    bool syncToDex = false,
    String? targetDexId,
    DexProvider? dexProvider,
  }) async {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;
    final now = DateTime.now().toUtc();
    hunt.phaseHistory.add(
      ShinyPhaseEntry(
        phaseNumber: hunt.phase,
        encounters: encounters ?? hunt.currentEncounters,
        caughtPokemonId: caughtPokemonId,
        caughtPokemonName: caughtPokemonName,
        caughtFormName: caughtFormName,
        caughtGender: caughtGender,
        completedAt: now,
      ),
    );
    hunt.phase += 1;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestDexProvider extends ChangeNotifier implements DexProvider {
  @override
  void Function(String eventName, Map<String, dynamic> payload)? onEventStreamNotify;
  final List<UserDex> _dexes;
  final List<String> markedCaughtAndShiny = [];
  @override
  final List<Pokemon> allPokemon;
  _TestDexProvider(this._dexes, {this.allPokemon = const []});

  @override
  List<String> get lastSyncedDexIds => const [];

  @override
  Future<void> markPokemonCaughtAndShiny(
    String dexId,
    String pokemonUniqueId, {
    bool propagateSync = true,
  }) async {
    markedCaughtAndShiny.add('$dexId:$pokemonUniqueId');
    final dex = _dexes.firstWhere((d) => d.id == dexId);
    dex.caughtIds.add(pokemonUniqueId);
    dex.shinyIds.add(pokemonUniqueId);
    notifyListeners();
  }

  @override
  bool get hasListeners => super.hasListeners;

  @override
  Future<void> get initialized => Future.value();

  @override
  List<UserDex> get userDexes => _dexes;

  @override
  void togglePokemon(
    String dexId,
    String pokemonUniqueId, {
    bool? targetState,
    bool propagateSync = true,
  }) {
    final dex = _dexes.firstWhere((d) => d.id == dexId);
    final currentlyCaught = dex.caughtIds.contains(pokemonUniqueId);
    final next = targetState ?? !currentlyCaught;
    if (next && !currentlyCaught) {
      dex.caughtIds.add(pokemonUniqueId);
    } else if (!next && currentlyCaught) {
      dex.caughtIds.remove(pokemonUniqueId);
    }
    notifyListeners();
  }

  @override
  void toggleShiny(
    String dexId,
    String pokemonUniqueId, {
    bool? targetState,
    bool propagateSync = true,
  }) {
    final dex = _dexes.firstWhere((d) => d.id == dexId);
    final currentlyShiny = dex.shinyIds.contains(pokemonUniqueId);
    final next = targetState ?? !currentlyShiny;
    if (next && !currentlyShiny) {
      dex.shinyIds.add(pokemonUniqueId);
    } else if (!next && currentlyShiny) {
      dex.shinyIds.remove(pokemonUniqueId);
    }
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestShinyHuntProvider extends ChangeNotifier implements ShinyHuntProvider {
  @override
  Future<void> get initialized => Future.value();

  @override
  List<ShinyHunt> get activeHunts => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestSettingsProvider extends ChangeNotifier implements SettingsProvider {
  @override
  String get currentLanguage => 'en';

  @override
  String get pokemonLanguage => 'en';

  @override
  String get effectivePokemonLanguage => 'en';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
