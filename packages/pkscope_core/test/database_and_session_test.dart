import 'dart:async';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_core_db_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> seedMinimalPokedexDb(String dbPath) async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE pokemon (
              id INTEGER PRIMARY KEY,
              name_de TEXT,
              name_en TEXT,
              name_fr TEXT,
              name_es TEXT,
              name_it TEXT,
              name_ja TEXT,
              name_ko TEXT,
              name_zh_hans TEXT,
              name_zh_hant TEXT,
              has_gender_differences INTEGER,
              gender_rate INTEGER,
              capture_rate INTEGER,
              evolution_chain_id INTEGER,
              egg_groups TEXT,
              weight REAL,
              speed INTEGER,
              catch_rate_tags TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE forms (
              pokemon_id INTEGER,
              name TEXT,
              form_type TEXT,
              min_gen INTEGER,
              image_id INTEGER,
              types TEXT,
              exclusive_regions TEXT,
              forced_tera_type TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE ball_urls (ball_name TEXT, image_url TEXT);
          ''');
          await db.execute('''
            CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT);
          ''');
          await db.execute('''
            CREATE TABLE evolutions (chain_id INTEGER PRIMARY KEY, chain_json TEXT);
          ''');
          await db.execute('''
            CREATE TABLE matching_balls (unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT);
          ''');
          await db.execute('''
            CREATE TABLE gen1_base_stats (id INTEGER PRIMARY KEY, hp INTEGER, atk INTEGER, def INTEGER, spc INTEGER, spe INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE gen12_pre_evolutions (id INTEGER PRIMARY KEY, pre_id INTEGER, req TEXT);
          ''');
          await db.execute('''
            CREATE TABLE default_levels (pokemon_id INTEGER PRIMARY KEY, default_level INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE shiny_categories (pokemon_id INTEGER, category TEXT);
          ''');
          await db.execute('''
            CREATE TABLE abilities (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, desc_de TEXT, desc_en TEXT);
          ''');
          await db.execute('''
            CREATE TABLE moves (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, type TEXT, power INTEGER, accuracy INTEGER, pp INTEGER, damage_class TEXT, desc_de TEXT, desc_en TEXT);
          ''');
          await db.execute('''
            CREATE TABLE pokemon_moves (pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT);
          ''');
          await db.execute('''
            CREATE TABLE pokemon_abilities (pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER);
          ''');
          await db.execute('''
            CREATE TABLE ribbons (id TEXT PRIMARY KEY, name_en TEXT, name_de TEXT, desc_en TEXT, desc_de TEXT, title_de TEXT, location_de TEXT, image_url TEXT, is_mark INTEGER, min_gen INTEGER, available_games TEXT);
          ''');
          await db.execute('''
            CREATE TABLE special_obtainable (pokemon_id INTEGER, form_name TEXT, region TEXT, obtain_type TEXT);
          ''');
          await db.execute('''
            CREATE TABLE gender_differences (pokemon_id INTEGER PRIMARY KEY, difference_de TEXT, difference_en TEXT);
          ''');
          await db.execute('''
            CREATE TABLE shiny_locks (pokemon_id INTEGER, game_version TEXT, form_name TEXT, reason TEXT);
          ''');

          await db.insert('pokemon', {
            'id': 6,
            'name_de': 'Glurak',
            'name_en': 'Charizard',
            'name_fr': 'Dracaufeu',
            'name_es': 'Charizard',
            'name_it': 'Charizard',
            'name_ja': 'リザードン',
            'name_ko': '리자몽',
            'name_zh_hans': '喷火龙',
            'name_zh_hant': '噴火龍',
            'has_gender_differences': 0,
            'gender_rate': 1,
            'capture_rate': 45,
            'evolution_chain_id': 2,
            'egg_groups': 'monster,dragon',
            'weight': 90.5,
            'speed': 100,
            'catch_rate_tags': '',
          });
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
        },
      ),
    );
    await db.close();
  }

  group('CoreDatabaseService & DAOs', () {
    test('opens user_data.sqlite in WAL mode and persists dexes, hunts & pokemon statuses', () async {
      await seedMinimalPokedexDb(p.join(tempDir.path, 'pokedex.sqlite'));

      final service = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.close);

      final userDb = await service.userDatabase;
      final journalMode = await userDb.rawQuery('PRAGMA journal_mode;');
      expect(journalMode.first.values.first.toString().toLowerCase(), 'wal');

      final dex = UserDex(
        id: 'dex_1',
        title: 'Kanto Living',
        region: 'kanto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await service.userDexDao.saveUserDex(dex);
      await service.userDexDao.savePokemonStatus(
        'dex_1',
        '6',
        isCaught: true,
        isShiny: true,
      );

      final loadedDexes = await service.userDexDao.getAllUserDexes();
      expect(loadedDexes, hasLength(1));
      expect(loadedDexes.first.caughtIds, contains('6'));
      expect(loadedDexes.first.shinyIds, contains('6'));

      final hunt = ShinyHunt(
        id: 'hunt_1',
        title: 'Charizard Hunt',
        pokemonId: 6,
        pokemonName: 'Glurak',
        game: 'FireRed',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        currentEncounters: 42,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      await service.shinyHuntDao.saveShinyHunt(hunt);
      final loadedHunt = await service.shinyHuntDao.getShinyHunt('hunt_1');
      expect(loadedHunt?.currentEncounters, 42);
    });

    test('cross-language Pokemon search finds by ID, German, French, and Japanese names', () async {
      await seedMinimalPokedexDb(p.join(tempDir.path, 'pokedex.sqlite'));

      final service = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(service.close);

      expect((await service.searchPokemon('#6')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('Glurak')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('Dracaufeu')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('リザードン')).map((e) => e.id), [6]);
      expect((await service.searchPokemon('pika')).map((e) => e.id), [25]);
      expect(await service.searchPokemon(''), isEmpty);
    });

    test('readUserDataVersion increments when an external connection writes to user_data.sqlite', () async {
      final serviceA = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      addTearDown(serviceA.close);

      await serviceA.userDatabase;
      final v1 = await serviceA.readUserDataVersion();

      final dbB = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'user_data.sqlite'),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await dbB.rawQuery('PRAGMA busy_timeout = 5000;');
      await dbB.insert('folders', {
        'id': 'f_ext',
        'title': 'External',
        'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        'deleted_at': 0,
      });
      await dbB.close();

      final v2 = await serviceA.readUserDataVersion();
      expect(v2, isNot(equals(v1)));
    });
  });

  group('ServerSessionStore', () {
    test('writes, reads, validates token format, and clears session file', () async {
      final store = ServerSessionStore(databaseDirectory: tempDir.path);
      final token = ServerSessionStore.generateSecureToken();
      expect(token.length, greaterThanOrEqualTo(43));

      final session = ServerSessionInfo(
        host: '127.0.0.1',
        port: 59123,
        token: token,
        pid: pid,
        startedAt: DateTime.utc(2026, 11, 27),
      );
      await store.writeSession(session);

      final loaded = await store.readSession();
      expect(loaded, isNotNull);
      expect(loaded!.host, '127.0.0.1');
      expect(loaded.port, 59123);
      expect(loaded.token, token);
      expect(loaded.baseUri.toString(), 'http://127.0.0.1:59123');

      await store.clearSession();
      expect(await store.readSession(), isNull);
    });

    test('writes, reads, and clears custom API token secret file', () async {
      final store = ServerSessionStore(databaseDirectory: tempDir.path);
      expect(await store.readCustomToken(), isNull);

      await store.writeCustomToken('  my_super_secret_token_123  ');
      expect(store.customTokenFile.existsSync(), isTrue);
      expect(await store.readCustomToken(), 'my_super_secret_token_123');

      await store.clearCustomToken();
      expect(store.customTokenFile.existsSync(), isFalse);
      expect(await store.readCustomToken(), isNull);

      // Writing blank token clears file
      await store.writeCustomToken('abc');
      expect(store.customTokenFile.existsSync(), isTrue);
      await store.writeCustomToken('   ');
      expect(store.customTokenFile.existsSync(), isFalse);
    });

    test('hardens .runtime dir ACL before writing secrets on Windows using DOMAIN\\USER', () async {
      final events = <String>[];
      final commands = <List<String>>[];
      final store = ServerSessionStore(
        databaseDirectory: tempDir.path,
        isWindowsOverride: true,
        isPosixOverride: false,
        environmentOverride: {'USERDOMAIN': 'CORP', 'USERNAME': 'alice'},
        processRunner: (exe, args) async {
          commands.add([exe, ...args]);
          if (args.isNotEmpty && args.first == p.join(tempDir.path, AppIdentity.runtimeSubdir)) {
            final hasAnyFile = Directory(args.first)
                .listSync()
                .whereType<File>()
                .isNotEmpty;
            events.add(hasAnyFile ? 'dir_acl_after_file' : 'dir_acl_before_file');
          } else {
            events.add('file_acl:${p.basename(args.first)}');
          }
          return ProcessResult(0, 0, '', '');
        },
      );

      final session = ServerSessionInfo(
        host: '127.0.0.1',
        port: 59123,
        token: 'tok_123456789012345678901234',
        pid: pid,
        startedAt: DateTime.utc(2026, 12, 25),
      );
      await store.writeSession(session);

      expect(events.first, 'dir_acl_before_file');
      expect(
        commands.first,
        equals([
          'icacls',
          store.runtimeDir.path,
          '/inheritance:r',
          '/grant:r',
          r'CORP\alice:(OI)(CI)F',
        ]),
      );
      // Temp file ACL and final file ACL must both be restricted with (R,W)
      final tempAclCmd = commands.firstWhere(
        (c) => c[1].endsWith('.tmp'),
        orElse: () => const [],
      );
      expect(tempAclCmd, isNotEmpty);
      expect(tempAclCmd.sublist(2), equals(['/inheritance:r', '/grant:r', r'CORP\alice:(R,W)']));
      expect(
        commands.last,
        equals([
          'icacls',
          store.sessionFile.path,
          '/inheritance:r',
          '/grant:r',
          r'CORP\alice:(R,W)',
        ]),
      );

      // Atomic write leaves no stray .tmp files
      final runtimeFiles = store.runtimeDir.listSync().whereType<File>().toList();
      expect(runtimeFiles.map((f) => p.basename(f.path)), equals([AppIdentity.sessionFileName]));
      expect((await store.readSession())?.token, 'tok_123456789012345678901234');

      // Also verify writeCustomToken hardens dir ACL and writes atomically
      commands.clear();
      await store.writeCustomToken('custom_secret_token_123456');
      expect(
        commands.first,
        equals([
          'icacls',
          store.runtimeDir.path,
          '/inheritance:r',
          '/grant:r',
          r'CORP\alice:(OI)(CI)F',
        ]),
      );
      expect(
        commands.last,
        equals([
          'icacls',
          store.customTokenFile.path,
          '/inheritance:r',
          '/grant:r',
          r'CORP\alice:(R,W)',
        ]),
      );
      final allNames = store.runtimeDir.listSync().whereType<File>().map((f) => p.basename(f.path)).toSet();
      expect(allNames, equals({AppIdentity.sessionFileName, AppIdentity.customTokenFileName}));
      expect(await store.readCustomToken(), 'custom_secret_token_123456');
    });

    test('falls back to USERNAME when USERDOMAIN is empty or unset on Windows', () async {
      final commands = <List<String>>[];
      final store = ServerSessionStore(
        databaseDirectory: tempDir.path,
        isWindowsOverride: true,
        isPosixOverride: false,
        environmentOverride: {'USERDOMAIN': '   ', 'USERNAME': 'alice'},
        processRunner: (exe, args) async {
          commands.add([exe, ...args]);
          return ProcessResult(0, 0, '', '');
        },
      );

      await store.writeCustomToken('fallback_principal_token_1234');
      expect(
        commands.first,
        equals([
          'icacls',
          store.runtimeDir.path,
          '/inheritance:r',
          '/grant:r',
          'alice:(OI)(CI)F',
        ]),
      );
      expect(
        commands.last,
        equals([
          'icacls',
          store.customTokenFile.path,
          '/inheritance:r',
          '/grant:r',
          'alice:(R,W)',
        ]),
      );
    });

    test('remains resilient (best-effort) when ACL process runner throws (e.g. FAT32/exFAT)', () async {
      final store = ServerSessionStore(
        databaseDirectory: tempDir.path,
        isWindowsOverride: true,
        isPosixOverride: false,
        environmentOverride: {'USERDOMAIN': 'CORP', 'USERNAME': 'alice'},
        processRunner: (exe, args) async {
          throw const ProcessException('icacls', [], 'Unsupported filesystem');
        },
      );

      final session = ServerSessionInfo(
        host: '127.0.0.1',
        port: 59123,
        token: 'resilient_token_1234567890',
        pid: pid,
        startedAt: DateTime.utc(2026, 12, 25),
      );
      await store.writeSession(session);
      await store.writeCustomToken('resilient_custom_token_12345');

      expect((await store.readSession())?.token, 'resilient_token_1234567890');
      expect(await store.readCustomToken(), 'resilient_custom_token_12345');
      final tmpFiles = store.runtimeDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.tmp'));
      expect(tmpFiles, isEmpty);
    });
  });

  group('PKScopeApiClient.connectEventsWithReconnect', () {
    test('reconnects automatically across server restarts and delivers new events', () async {
      final store = ServerSessionStore(databaseDirectory: tempDir.path);
      final received = <ApiEvent>[];
      final firstEventReceived = Completer<void>();
      final secondConnected = Completer<void>();
      final activeSockets = <WebSocket>[];

      Future<HttpServer> startWsServer(String token, String eventDexId, {bool signalOnConnect = false}) async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) async {
          if (req.uri.path == '/api/status') {
            req.response
              ..statusCode = 200
              ..write('{"ok":true}');
            await req.response.close();
            return;
          }
          if (req.uri.path == '/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
            final ws = await WebSocketTransformer.upgrade(req);
            activeSockets.add(ws);
            if (signalOnConnect && !secondConnected.isCompleted) {
              secondConnected.complete();
            }
            ws.add(
              ApiEvent(
                type: ApiEventType.dexUpdated,
                timestamp: DateTime.now().toUtc(),
                payload: {'dexId': eventDexId},
              ).toJsonString(),
            );
          } else {
            req.response.statusCode = 404;
            await req.response.close();
          }
        });
        await store.writeSession(
          ServerSessionInfo(
            host: '127.0.0.1',
            port: server.port,
            token: token,
            pid: pid,
            startedAt: DateTime.now().toUtc(),
          ),
        );
        return server;
      }

      final srv1 = await startWsServer('tok_1', 'dex_first');
      final client = (await PKScopeApiClient.discover(databaseDirectory: tempDir.path))!;
      addTearDown(client.close);

      var reconnectCalls = 0;
      String? lastReconnectedToken;
      final sub = client
          .connectEventsWithReconnect(
            databaseDirectory: tempDir.path,
            initialBackoff: const Duration(milliseconds: 40),
            maxBackoff: const Duration(milliseconds: 80),
            onReconnected: (_, tok) {
              reconnectCalls++;
              lastReconnectedToken = tok;
            },
          )
          .listen((ev) {
            received.add(ev);
            if (ev.payload['dexId'] == 'dex_first' && !firstEventReceived.isCompleted) {
              firstEventReceived.complete();
            }
          });
      addTearDown(sub.cancel);

      // Wait until first event received; onReconnected must NOT have fired on initial connect
      await firstEventReceived.future.timeout(const Duration(seconds: 3));
      expect(received.any((e) => e.payload['dexId'] == 'dex_first'), isTrue);
      expect(reconnectCalls, 0);

      for (final ws in activeSockets) {
        await ws.close();
      }
      activeSockets.clear();
      await srv1.close(force: true);

      final srv2 = await startWsServer('tok_2', 'dex_second', signalOnConnect: true);
      addTearDown(() async {
        for (final ws in activeSockets) {
          await ws.close();
        }
        await srv2.close(force: true);
      });

      await secondConnected.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(received.any((e) => e.payload['dexId'] == 'dex_second'), isTrue);
      expect(reconnectCalls, 1);
      expect(lastReconnectedToken, 'tok_2');
    });
  });

  group('CoreDexEntryBuilder', () {
    test('expands base, regional, mega, gmax, gender, and glitch forms accurately', () {
      final charizard = Pokemon(
        id: 6,
        nameDe: 'Glurak',
        nameEn: 'Charizard',
        names: const {'de': 'Glurak', 'en': 'Charizard'},
        hasGenderDifferences: false,
        genderRate: 1,
        captureRate: 45,
        evolutionChainId: 2,
        eggGroups: const ['Monster', 'Dragon'],
        weight: 90.5,
        speed: 100,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 6,
            types: const ['Fire', 'Flying'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'mega_x',
            formType: 'mega',
            minGen: 6,
            imageId: 10034,
            types: const ['Fire', 'Dragon'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'gmax',
            formType: 'gmax',
            minGen: 8,
            imageId: 10196,
            types: const ['Fire', 'Flying'],
            exclusiveRegions: const [],
          ),
        ],
      );
      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        names: const {'de': 'Pikachu', 'en': 'Pikachu'},
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: const ['Field'],
        weight: 6.0,
        speed: 90,
        forms: const [],
      );
      final rattata = Pokemon(
        id: 19,
        nameDe: 'Rattfratz',
        nameEn: 'Rattata',
        names: const {'de': 'Rattfratz', 'en': 'Rattata'},
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 255,
        evolutionChainId: 7,
        eggGroups: const ['Field'],
        weight: 3.5,
        speed: 72,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 19,
            types: const ['Normal'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'alola',
            formType: 'regional',
            minGen: 7,
            imageId: 10091,
            types: const ['Dark', 'Normal'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'vc_glitch',
            formType: 'other',
            minGen: 1,
            imageId: 19,
            types: const ['Normal'],
            exclusiveRegions: const [],
          ),
        ],
      );

      final allFormsDex = UserDex(
        id: 'd_all',
        title: 'All Forms',
        region: 'national_overall',
        includeGenders: true,
        includeRegional: true,
        includeMega: true,
        includeGMax: true,
        includeOther: true,
        includeGlitch: false,
        isShinyDex: false,
        caughtIds: const ['6_mega_x', '25_m'],
        shinyIds: const ['6_normal'],
      );

      final entries = CoreDexEntryBuilder.buildEntries(
        allFormsDex,
        [charizard, pikachu, rattata],
      );
      final uids = entries.map((e) => e.uniqueId).toList();
      expect(
        uids,
        containsAll(['6', '6_mega_x', '6_gmax', '25_m', '25_f', '19', '19_alola']),
      );
      expect(uids, isNot(contains('19_vc_glitch')));

      final charizardBase = entries.firstWhere((e) => e.uniqueId == '6');
      expect(charizardBase.isShinyIn(allFormsDex), isTrue);
      expect(charizardBase.isCaughtIn(allFormsDex), isFalse);

      final megaX = entries.firstWhere((e) => e.uniqueId == '6_mega_x');
      expect(megaX.isCaughtIn(allFormsDex), isTrue);
      expect(megaX.displayName('en'), 'Charizard (Mega X)');
    });
  });

  group('CoreDatabasePathHelper (bin/ layout)', () {
    test('resolves parent database/ and reference pokedex.sqlite when exe lives in bin/', () async {
      final appRoot = Directory(p.join(tempDir.path, 'app_bundle'));
      final binDir = Directory(p.join(appRoot.path, 'bin'))..createSync(recursive: true);
      final parentDbDir = Directory(p.join(appRoot.path, 'database'))..createSync(recursive: true);
      final fakeExe = p.join(binDir.path, 'pkscope.exe');

      final resolvedDbDir = CoreDatabasePathHelper.resolveDatabaseDirectory(
        environment: const {},
        currentDirectory: tempDir.path,
        executablePath: fakeExe,
      );
      expect(p.normalize(resolvedDbDir), p.normalize(parentDbDir.path));

      final parentPokedex = File(p.join(parentDbDir.path, 'pokedex.sqlite'))
        ..writeAsStringSync('stub');
      expect(
        p.normalize(
          CoreDatabasePathHelper.resolveReferencePokedexPath(
            resolvedDbDir,
            currentDirectory: tempDir.path,
            executablePath: fakeExe,
          )!,
        ),
        p.normalize(parentPokedex.path),
      );

      // Also resolves parent/data/flutter_assets/assets/db/pokedex.sqlite when database/pokedex.sqlite is absent
      parentPokedex.deleteSync();
      final flutterDb = File(
        p.join(appRoot.path, 'data', 'flutter_assets', 'assets', 'db', 'pokedex.sqlite'),
      )..createSync(recursive: true);
      flutterDb.writeAsStringSync('stub_asset');

      expect(
        p.normalize(
          CoreDatabasePathHelper.resolveReferencePokedexPath(
            resolvedDbDir,
            currentDirectory: tempDir.path,
            executablePath: fakeExe,
          )!,
        ),
        p.normalize(flutterDb.path),
      );
    });

    test('opens reference pokedex.sqlite with PRAGMA user_version = 0 in readOnly mode', () async {
      final dbDir = Directory(p.join(tempDir.path, 'uv0_db'))..createSync(recursive: true);
      final pokedexPath = p.join(dbDir.path, 'pokedex.sqlite');
      // Create a reference DB whose PRAGMA user_version remains 0 (matches data pipeline output)
      final rawDb = await databaseFactoryFfi.openDatabase(
        pokedexPath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await rawDb.execute(
        'CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT, name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT, has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER, evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER, catch_rate_tags TEXT);',
      );
      await rawDb.execute(
        'CREATE TABLE forms (pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT);',
      );
      await rawDb.insert('pokemon', {
        'id': 25,
        'name_de': 'Pikachu',
        'name_en': 'Pikachu',
        'has_gender_differences': 1,
        'gender_rate': 4,
        'capture_rate': 190,
        'evolution_chain_id': 10,
        'egg_groups': 'field',
        'weight': 6.0,
        'speed': 90,
        'catch_rate_tags': '',
      });
      await rawDb.close();

      final svc = CoreDatabaseService(databaseDirectory: dbDir.path);
      addTearDown(svc.close);
      final pokemon = await svc.pokemonDao.getAllPokemon();
      expect(pokemon.map((e) => e.id), [25]);
    });
  });
}
