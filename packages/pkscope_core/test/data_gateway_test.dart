import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

Future<void> _seedMinimalPokedex(String dbDir) async {
  sqfliteFfiInit();
  final dbPath = p.join(dbDir, 'pokedex.sqlite');
  final db = await databaseFactoryFfi.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE pokemon (
            id INTEGER PRIMARY KEY,
            name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT,
            name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT,
            has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER,
            evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER,
            catch_rate_tags TEXT
          );
        ''');
        await db.execute(
          'CREATE TABLE forms (pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT);',
        );
        await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);');
        await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);');
        await db.insert('pokemon', {
          'id': 25,
          'name_de': 'Pikachu',
          'name_en': 'Pikachu',
          'name_fr': 'Pikachu',
          'name_es': 'Pikachu',
          'name_it': 'Pikachu',
          'name_ja': 'ピカチュウ',
          'name_ko': '피카츄',
          'name_zh_hans': '皮卡丘',
          'name_zh_hant': '皮卡丘',
          'has_gender_differences': 1,
          'gender_rate': 4,
          'capture_rate': 190,
          'evolution_chain_id': 10,
          'egg_groups': 'field,fairy',
          'weight': 6.0,
          'speed': 90,
          'catch_rate_tags': '',
        });
        await db.insert('dex_orders', {
          'dex_name': 'kanto_regional',
          'pokemon_id': 25,
          'order_index': 0,
        });
      },
    ),
  );
  await db.close();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    sqfliteFfiInit();
    tempDir = await Directory.systemTemp.createTemp('pkscope_core_gateway_test_');
    await _seedMinimalPokedex(tempDir.path);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('DataGateway Live -> SQLite WAL fallback', () {
    for (final errorCase in <(String, Future<http.Response> Function(http.Request))>[
      ('SocketException', (_) async => throw const SocketException('Connection refused')),
      ('TimeoutException', (_) async => throw TimeoutException('Request timed out')),
      ('http.ClientException', (_) async => throw http.ClientException('Broken pipe')),
      ('HTTP 503', (_) async => http.Response('{"error":"unavailable"}', 503)),
    ]) {
      test('falls back to SQLite WAL on ${errorCase.$1} for reads and writes', () async {
        final fallbackErrors = <LiveUnavailableException>[];
        PKScopeApiClient? activeClient;
        final mockHttp = MockClient(errorCase.$2);
        activeClient = PKScopeApiClient(
          baseUri: Uri.parse('http://127.0.0.1:49999'),
          token: 'test-token',
          httpClient: mockHttp,
        );
        addTearDown(activeClient.close);

        final gw = DataGateway.managed(
          databaseDirectory: tempDir.path,
          apiClientProvider: () => activeClient,
          onLiveFallback: (err) {
            fallbackErrors.add(err);
            activeClient = null;
          },
        );
        addTearDown(gw.close);

        // Read triggers fallback
        final initialDexes = await gw.listDexes();
        expect(initialDexes, isEmpty);
        expect(fallbackErrors, hasLength(1));

        // Subsequent writes go directly to SQLite WAL without additional fallback events
        final created = await gw.createDex(title: 'Fallback Dex', region: 'kanto_regional');
        expect(created['title'], 'Fallback Dex');
        final dexId = created['id'] as String;

        final marked = await gw.markPokemon(
          dexId: dexId,
          pokemonId: 25,
          uniqueId: '25',
          caught: true,
        );
        expect(marked['isCaught'], isTrue);

        final hunt = await gw.createShinyHunt(pokemonToken: '25');
        final inced = await gw.incrementShinyHunt(huntId: hunt['id'] as String, step: 3);
        expect(inced['current_encounters'], 3);
        expect(fallbackErrors, hasLength(1));
      });
    }

    test('falls back on write when Live API drops mid-session (createDex, markPokemon, incrementShinyHunt)', () async {
      final db = CoreDatabaseService(databaseDirectory: tempDir.path);
      addTearDown(db.close);

      // Seed dex and hunt offline first
      final offlineGw = DataGateway.managed(
        databaseDirectory: tempDir.path,
        apiClientProvider: () => null,
        dbService: db,
      );
      final seededDex = await offlineGw.createDex(title: 'Seeded', region: 'kanto_regional');
      final seededHunt = await offlineGw.createShinyHunt(pokemonToken: '25');
      await offlineGw.close();

      // Test createDex fallback
      var fallbackCount = 0;
      PKScopeApiClient? failingClient = PKScopeApiClient(
        baseUri: Uri.parse('http://127.0.0.1:49999'),
        token: 'tok',
        httpClient: MockClient((_) async => throw const SocketException('drop')),
      );
      addTearDown(failingClient.close);

      final gw1 = DataGateway.managed(
        databaseDirectory: tempDir.path,
        apiClientProvider: () => failingClient,
        dbService: db,
        onLiveFallback: (_) {
          fallbackCount++;
        },
      );
      final created = await gw1.createDex(title: 'After Drop', region: 'kanto_regional');
      expect(created['title'], 'After Drop');

      final marked = await gw1.markPokemon(
        dexId: seededDex['id'] as String,
        pokemonId: 25,
        uniqueId: '25',
        caught: true,
        shiny: true,
      );
      expect(marked['isCaught'], isTrue);
      expect(marked['isShiny'], isTrue);

      final inced = await gw1.incrementShinyHunt(huntId: seededHunt['id'] as String, step: 5);
      expect(inced['current_encounters'], 5);
      expect(fallbackCount, 3);
      await gw1.close();
    });

    for (final code in [400, 404, 409, 500]) {
      test('rethrows ApiClientException($code) without falling back to SQLite', () async {
        var fellBack = false;
        final client = PKScopeApiClient(
          baseUri: Uri.parse('http://127.0.0.1:49999'),
          token: 'tok',
          httpClient: MockClient(
            (_) async => http.Response(jsonEncode({'error': 'err $code'}), code),
          ),
        );
        addTearDown(client.close);

        final gw = DataGateway.managed(
          databaseDirectory: tempDir.path,
          apiClientProvider: () => client,
          onLiveFallback: (_) => fellBack = true,
        );
        addTearDown(gw.close);

        await expectLater(
          () => gw.listDexes(),
          throwsA(isA<ApiClientException>().having((e) => e.statusCode, 'statusCode', code)),
        );
        expect(fellBack, isFalse);
      });
    }

    test('GUI-only methods throw LiveUnavailableException when offline or unreachable', () async {
      final offlineGw = await DataGateway.open(
        databaseDirectory: tempDir.path,
        forceOffline: true,
      );
      addTearDown(offlineGw.close);

      await expectLater(() => offlineGw.triggerSync(), throwsA(isA<LiveUnavailableException>()));
      await expectLater(() => offlineGw.listTrackerWindows(), throwsA(isA<LiveUnavailableException>()));
      await expectLater(() => offlineGw.startTracker(), throwsA(isA<LiveUnavailableException>()));

      final client = PKScopeApiClient(
        baseUri: Uri.parse('http://127.0.0.1:49999'),
        token: 'tok',
        httpClient: MockClient((_) async => throw const SocketException('down')),
      );
      addTearDown(client.close);

      final liveGw = DataGateway.managed(
        databaseDirectory: tempDir.path,
        apiClientProvider: () => client,
      );
      addTearDown(liveGw.close);

      await expectLater(() => liveGw.triggerSync(), throwsA(isA<LiveUnavailableException>()));
      await expectLater(() => liveGw.listTrackerWindows(), throwsA(isA<LiveUnavailableException>()));
      await expectLater(() => liveGw.startTracker(), throwsA(isA<LiveUnavailableException>()));
    });
  });

  group('DataGateway createDex, markPokemon, shiny hunt parity', () {
    test('createDex persists trades/gifts/glitch/folderId and validates folder existence', () async {
      final gw = await DataGateway.open(
        databaseDirectory: tempDir.path,
        forceOffline: true,
      );
      addTearDown(gw.close);

      final folder = await gw.createFolder('Specials');
      final folderId = folder['id'] as String;

      final created = await gw.createDex(
        title: 'Complete Special',
        region: 'kanto_regional',
        includeTrades: true,
        includeGifts: true,
        includeGlitch: true,
        folderId: folderId,
      );
      expect(created['includeTrades'], isTrue);
      expect(created['includeGifts'], isTrue);
      expect(created['includeGlitch'], isTrue);

      final folderState = await gw.listFolderSnapshot();
      expect(folderState.structure[folderId], contains(created['id']));

      await expectLater(
        () => gw.createDex(
          title: 'Bad Folder Dex',
          region: 'kanto_regional',
          folderId: 'nonexistent_folder',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('markPokemon with explicit uniqueId/pokemonId runs DexSyncEngine propagation offline', () async {
      final db = CoreDatabaseService(databaseDirectory: tempDir.path);
      addTearDown(db.close);
      final gw = DataGateway.managed(
        databaseDirectory: tempDir.path,
        apiClientProvider: () => null,
        dbService: db,
      );
      addTearDown(gw.close);

      final dexA = UserDex.fromJson(await gw.createDex(title: 'A', region: 'kanto_regional'));
      final dexB = UserDex.fromJson(await gw.createDex(title: 'B', region: 'kanto_regional'));
      dexA.syncLinks.add(
        DexSyncLink(
          targetDexId: dexB.id,
          syncCaught: true,
          syncShiny: true,
        ),
      );
      await db.userDexDao.saveUserDex(dexA);

      final res = await gw.markPokemon(
        dexId: dexA.id,
        pokemonId: 25,
        uniqueId: '25',
        caught: true,
        shiny: true,
      );
      expect(res['isCaught'], isTrue);
      expect(res['isShiny'], isTrue);
      expect(res['syncedDexIds'], contains(dexB.id));

      final reloadedB = (await gw.listDexModels()).firstWhere((d) => d.id == dexB.id);
      expect(reloadedB.caughtIds, contains('25'));
      expect(reloadedB.shinyIds, contains('25'));
    });

    test('updateShinyHunt updates status & incrementStep and addShinyPhase supports explicit IDs', () async {
      final gw = await DataGateway.open(
        databaseDirectory: tempDir.path,
        forceOffline: true,
      );
      addTearDown(gw.close);

      final created = await gw.createShinyHunt(pokemonToken: '25');
      final huntId = created['id'] as String;

      final updated = await gw.updateShinyHunt(
        huntId,
        status: 'paused',
        incrementStep: 5,
      );
      expect(updated['status'], 'paused');
      expect(updated['increment_step'], 5);

      await gw.incrementShinyHunt(huntId: huntId, step: 10);
      final phased = await gw.addShinyPhase(
        huntId: huntId,
        caughtPokemonId: 25,
        caughtPokemonName: 'Pikachu',
      );
      expect(phased['phase'], 2);
      expect(phased['current_encounters'], 0);
      expect(phased['prior_phase_encounters'], 10);
    });

    test('createShinyHunt falls back to explicit pokemonId/pokemonName when catalog is absent', () async {
      final noCatalogDir = await Directory.systemTemp.createTemp('pkscope_no_catalog_');
      addTearDown(() async {
        if (noCatalogDir.existsSync()) {
          await noCatalogDir.delete(recursive: true);
        }
      });
      // Seed an empty pokedex.sqlite so CoreDatabasePathHelper does not fall back to workspace assets/db/pokedex.sqlite
      final emptyCatalog = await databaseFactoryFfi.openDatabase(
        p.join(noCatalogDir.path, 'pokedex.sqlite'),
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE pokemon (
                id INTEGER PRIMARY KEY,
                name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT,
                name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT,
                has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER,
                evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER,
                catch_rate_tags TEXT
              );
            ''');
          },
        ),
      );
      await emptyCatalog.close();

      final db = CoreDatabaseService(databaseDirectory: noCatalogDir.path);
      addTearDown(db.close);
      final gw = DataGateway.managed(
        databaseDirectory: noCatalogDir.path,
        apiClientProvider: () => null,
        dbService: db,
      );
      addTearDown(gw.close);

      final withName = await gw.createShinyHunt(
        pokemonToken: '25',
        pokemonId: 25,
        pokemonName: 'Pikachu',
      );
      expect(withName['pokemon_id'], 25);
      expect(withName['pokemon_name'], 'Pikachu');
      expect(withName['title'], 'Pikachu Hunt');

      final withoutName = await gw.createShinyHunt(
        pokemonToken: '25',
        pokemonId: 25,
      );
      expect(withoutName['pokemon_id'], 25);
      expect(withoutName['pokemon_name'], 'Pokemon #25');
      expect(withoutName['title'], 'Pokemon #25 Hunt');

      await expectLater(
        () => gw.createShinyHunt(pokemonToken: 'nonexistent_mon'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
