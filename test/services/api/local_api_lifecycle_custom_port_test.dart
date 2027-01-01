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
import 'package:pkscope_core/pkscope_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestDexProvider extends ChangeNotifier implements DexProvider {
  @override
  void Function(String event, Map<String, dynamic> payload)? onEventStreamNotify;

  @override
  Future<void> get initialized => Future.value();

  @override
  List<UserDex> get userDexes => const [];

  @override
  List<DexFolder> get folders => const [];

  @override
  Map<String, List<String>> get structure => const {'root': []};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestShinyHuntProvider extends ChangeNotifier implements ShinyHuntProvider {
  @override
  Future<void> get initialized => Future.value();

  @override
  List<ShinyHunt> get activeHunts => const [];

  @override
  List<ShinyHunt> get hunts => const [];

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('LocalApiServer keeps requestedPort in sync when constructed with port:', () {
    final serverWithPort = LocalApiServer(
      backend: _UnusedBackend(),
      databaseDirectory: Directory.systemTemp.path,
      port: 49234,
    );
    expect(serverWithPort.requestedPort, 49234);

    final serverWithRequested = LocalApiServer(
      backend: _UnusedBackend(),
      databaseDirectory: Directory.systemTemp.path,
      requestedPort: 49235,
    );
    expect(serverWithRequested.requestedPort, 49235);
  });

  test('LocalApiLifecycle with custom port does not restart on repeated attachAndSync()', () async {
    final tempDir = await Directory.systemTemp.createTemp('pkscope_lifecycle_port_');
    addTearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final customPort = probe.port;
    await probe.close(force: true);

    SharedPreferences.setMockInitialValues({
      'localApiEnabled': true,
      'localApiHost': '127.0.0.1',
      'localApiPort': customPort,
      'localApiAllowLan': false,
    });

    final dex = _TestDexProvider();
    final hunts = _TestShinyHuntProvider();
    final settings = _TestSettingsProvider();
    final lifecycle = LocalApiLifecycle.instance;
    addTearDown(() async {
      await lifecycle.stop();
    });

    await lifecycle.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunts,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: tempDir.path,
    );

    expect(lifecycle.isRunning, isTrue);
    expect(lifecycle.activePort, customPort);
    final firstToken = lifecycle.activeToken;
    expect(firstToken, isNotEmpty);

    await lifecycle.attachAndSync(
      dexProvider: dex,
      shinyHuntProvider: hunts,
      settingsProvider: settings,
      forceInTests: true,
      overrideDatabaseDirectory: tempDir.path,
    );

    // If the server restarted due to requestedPort mismatch, a new token is generated.
    expect(lifecycle.activeToken, firstToken);
    expect(lifecycle.activePort, customPort);
  });

  test('POST /api/dex/mark-batch marks 150 items in 1 request under 120 req/s limit', () async {
    final tempDir = await Directory.systemTemp.createTemp('pkscope_batch_api_');
    addTearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    final backend = _BatchTestBackend();
    final server = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
      maxRequestsPerSecond: 120,
      enableLuaSpool: false,
    );
    await server.start();
    addTearDown(() => server.stop());

    final baseUri = Uri.parse('http://127.0.0.1:${server.port}');
    final headers = {
      'Authorization': 'Bearer ${server.activeToken}',
      'Content-Type': 'application/json',
    };

    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    // Valid 150-item batch succeeds in 1 HTTP call
    final items = List.generate(
      150,
      (i) => {'uniqueId': '${i + 1}', 'caught': true},
    );
    final res = await http.post(
      baseUri.replace(path: '/api/dex/mark-batch'),
      headers: headers,
      body: jsonEncode({'dexId': 'dex_1', 'sync': false, 'items': items}),
    );
    expect(res.statusCode, 200);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['count'], 150);
    expect(backend.caughtIds.length, 150);

    // Invalid empty items -> 400
    final badEmpty = await http.post(
      baseUri.replace(path: '/api/dex/mark-batch'),
      headers: headers,
      body: jsonEncode({'dexId': 'dex_1', 'items': []}),
    );
    expect(badEmpty.statusCode, 400);

    // Missing dex -> 404
    final notFound = await http.post(
      baseUri.replace(path: '/api/dex/mark-batch'),
      headers: headers,
      body: jsonEncode({
        'dexId': 'missing_dex',
        'items': [
          {'uniqueId': '1', 'caught': true},
        ],
      }),
    );
    expect(notFound.statusCode, 404);
  });
}

class _BatchTestBackend implements LocalApiBackend {
  final Set<String> caughtIds = {};

  @override
  Future<Map<String, dynamic>?> markPokemonBatch(Map<String, dynamic> body) async {
    final dexId = body['dexId']?.toString() ?? '';
    if (dexId != 'dex_1') return null;
    final items = (body['items'] as List).cast<Map<String, dynamic>>();
    final updated = <Map<String, dynamic>>[];
    for (final item in items) {
      final uid = item['uniqueId']?.toString() ?? '';
      if (item['caught'] == true) caughtIds.add(uid);
      updated.add({
        'dexId': dexId,
        'uniqueId': uid,
        'isCaught': caughtIds.contains(uid),
        'isShiny': false,
        'isAlpha': false,
        'syncedDexIds': const <String>[],
      });
    }
    return {'dexId': dexId, 'count': updated.length, 'updated': updated};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedBackend implements LocalApiBackend {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
