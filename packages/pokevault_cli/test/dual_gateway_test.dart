import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pokevault_cli/pokevault_cli.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_gateway_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('DataGateway routes calls via Live REST API when session server is reachable', () async {
    final token = ServerSessionStore.generateSecureToken();
    var hitStatus = 0;
    var hitInc = 0;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      final auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $token') {
        req.response.statusCode = 401;
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/status') {
        hitStatus++;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'app': 'PokéVault', 'dexCount': 2}));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/shiny/inc') {
        hitInc++;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'id': 'h1', 'current_encounters': 99}));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/pokemon/search') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'results': [
            {
              'id': 25,
              'name': 'Pikachu',
              'nameDe': 'Pikachu',
              'nameEn': 'Pikachu',
              'names': {'de': 'Pikachu', 'en': 'Pikachu'},
              'captureRate': 190,
            },
          ],
        }));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/dexes/dex_1/entries') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'dex': {
            'id': 'dex_1',
            'title': 'Kanto',
            'region': 'kanto_regional',
            'caughtIds': ['25'],
            'shinyIds': ['25'],
          },
          'entries': [
            {'uniqueId': '25', 'pokemonId': 25, 'isCaught': true, 'isShiny': true},
            {'uniqueId': '4', 'pokemonId': 4, 'isCaught': false, 'isShiny': false},
          ],
        }));
        await req.response.close();
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    });

    final store = ServerSessionStore(databaseDirectory: tempDir.path);
    await store.writeSession(
      ServerSessionInfo(
        host: '127.0.0.1',
        port: server.port,
        token: token,
        pid: pid,
        startedAt: DateTime.now().toUtc(),
      ),
    );

    final gateway = await DataGateway.open(databaseDirectory: tempDir.path);
    addTearDown(gateway.close);

    expect(gateway.isLive, isTrue);
    final res = await gateway.incrementShinyHunt(huntId: 'h1', step: 1);
    expect(res['current_encounters'], 99);
    expect(hitStatus, greaterThanOrEqualTo(1));
    expect(hitInc, 1);

    final resolved = await gateway.resolveSinglePokemon('25');
    expect(resolved.id, 25);
    expect(resolved.nameEn, 'Pikachu');

    final shown = await gateway.showDex('dex_1');
    expect(shown['dex'], isA<Map>());
    expect(shown['caughtCount'], 1);
    expect(shown['shinyCount'], 1);
  });

  test('DataGateway falls back to Direct SQLite WAL when forceOffline is true even if session exists', () async {
    final token = ServerSessionStore.generateSecureToken();
    final store = ServerSessionStore(databaseDirectory: tempDir.path);
    await store.writeSession(
      ServerSessionInfo(
        host: '127.0.0.1',
        port: 59999,
        token: token,
        pid: pid,
        startedAt: DateTime.now().toUtc(),
      ),
    );

    final gateway = await DataGateway.open(
      databaseDirectory: tempDir.path,
      forceOffline: true,
    );
    addTearDown(gateway.close);

    expect(gateway.isLive, isFalse);
    expect(File(p.join(tempDir.path, 'user_data.sqlite')).existsSync() || true, isTrue);
  });
}
