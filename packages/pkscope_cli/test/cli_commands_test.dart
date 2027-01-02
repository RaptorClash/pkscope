import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:pkscope_cli/pkscope_cli.dart';
import 'package:pkscope_cli/src/commands/system_commands.dart' show resolveSiblingBinary;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

String _readZipSheet2(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  var eocdOffset = -1;
  for (var i = bytes.length - 22; i >= 0 && i >= bytes.length - 65557; i--) {
    if (bytes[i] == 0x50 &&
        bytes[i + 1] == 0x4B &&
        bytes[i + 2] == 0x05 &&
        bytes[i + 3] == 0x06) {
      eocdOffset = i;
      break;
    }
  }
  final totalEntries = bd.getUint16(eocdOffset + 10, Endian.little);
  var cursor = bd.getUint32(eocdOffset + 16, Endian.little);
  for (var idx = 0; idx < totalEntries; idx++) {
    final method = bd.getUint16(cursor + 10, Endian.little);
    final compSize = bd.getUint32(cursor + 20, Endian.little);
    final nameLen = bd.getUint16(cursor + 28, Endian.little);
    final extraLen = bd.getUint16(cursor + 30, Endian.little);
    final commentLen = bd.getUint16(cursor + 32, Endian.little);
    final localOffset = bd.getUint32(cursor + 42, Endian.little);
    final name = utf8.decode(bytes.sublist(cursor + 46, cursor + 46 + nameLen));
    cursor += 46 + nameLen + extraLen + commentLen;
    if (name == 'xl/worksheets/sheet2.xml') {
      final localNameLen = bd.getUint16(localOffset + 26, Endian.little);
      final localExtraLen = bd.getUint16(localOffset + 28, Endian.little);
      final start = localOffset + 30 + localNameLen + localExtraLen;
      final payload = bytes.sublist(start, start + compSize);
      final raw = method == 8 ? ZLibDecoder(raw: true).convert(payload) : payload;
      return utf8.decode(raw);
    }
  }
  throw StateError('xl/worksheets/sheet2.xml not found');
}

Future<void> _seedPokedex(String dbDir) async {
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
        await db.execute('''
          CREATE TABLE forms (
            pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER,
            image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT
          );
        ''');
        await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);');
        await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);');
        await db.execute('CREATE TABLE ball_urls (ball_name TEXT, image_url TEXT);');
        await db.execute('CREATE TABLE encounters (pokemon_id INTEGER, gen TEXT, version TEXT, location_data TEXT);');
        await db.execute('CREATE TABLE evolutions (chain_id INTEGER PRIMARY KEY, chain_json TEXT);');
        await db.execute('CREATE TABLE matching_balls (unique_id TEXT PRIMARY KEY, normal_balls TEXT, shiny_balls TEXT);');
        await db.execute('CREATE TABLE gen1_base_stats (id INTEGER PRIMARY KEY, hp INTEGER, atk INTEGER, def INTEGER, spc INTEGER, spe INTEGER);');
        await db.execute('CREATE TABLE gen12_pre_evolutions (id INTEGER PRIMARY KEY, pre_id INTEGER, req TEXT);');
        await db.execute('CREATE TABLE default_levels (pokemon_id INTEGER PRIMARY KEY, default_level INTEGER);');
        await db.execute('CREATE TABLE shiny_categories (pokemon_id INTEGER, category TEXT);');
        await db.execute('CREATE TABLE abilities (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, desc_de TEXT, desc_en TEXT);');
        await db.execute('CREATE TABLE moves (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, type TEXT, power INTEGER, accuracy INTEGER, pp INTEGER, damage_class TEXT, desc_de TEXT, desc_en TEXT);');
        await db.execute('CREATE TABLE pokemon_moves (pokemon_id INTEGER, move_id INTEGER, learn_method TEXT, level_learned INTEGER, version_group TEXT);');
        await db.execute('CREATE TABLE pokemon_abilities (pokemon_id INTEGER, ability_id INTEGER, is_hidden INTEGER);');
        await db.execute('CREATE TABLE ribbons (id TEXT PRIMARY KEY, name_en TEXT, name_de TEXT, desc_en TEXT, desc_de TEXT, title_de TEXT, location_de TEXT, image_url TEXT, is_mark INTEGER, min_gen INTEGER, available_games TEXT);');
        await db.execute('CREATE TABLE special_obtainable (pokemon_id INTEGER, form_name TEXT, region TEXT, obtain_type TEXT);');
        await db.execute('CREATE TABLE gender_differences (pokemon_id INTEGER PRIMARY KEY, difference_de TEXT, difference_en TEXT);');
        await db.execute('CREATE TABLE shiny_locks (pokemon_id INTEGER, game_version TEXT, form_name TEXT, reason TEXT);');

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
        await db.insert('pokemon', {
          'id': 132,
          'name_de': 'Ditto',
          'name_en': 'Ditto',
          'name_fr': 'Métamorph',
          'name_es': 'Ditto',
          'name_it': 'Ditto',
          'name_ja': 'メタモン',
          'name_ko': '메타몽',
          'name_zh_hans': '百变怪',
          'name_zh_hant': '百變怪',
          'has_gender_differences': 0,
          'gender_rate': -1,
          'capture_rate': 35,
          'evolution_chain_id': 66,
          'egg_groups': 'ditto',
          'weight': 4.0,
          'speed': 48,
          'catch_rate_tags': '',
        });
      },
    ),
  );
  await db.close();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pokevault_cli_test_');
    await _seedPokedex(tempDir.path);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<(int, String, String)> runCli(List<String> args) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runPkScopeCli(
      ['--db-dir', tempDir.path, '--offline', ...args],
      out: out,
      err: err,
    );
    return (code, out.toString(), err.toString());
  }

  group('CLI Core Commands (Direct SQLite WAL Mode)', () {
    test('handles empty database cleanly and creates/lists/deletes dexes & folders', () async {
      final (c0, out0, _) = await runCli(['dex', 'list', '--json']);
      expect(c0, 0);
      final emptyList = jsonDecode(out0) as Map<String, dynamic>;
      expect(emptyList['dexes'], isEmpty);

      final (c1, out1, _) = await runCli([
        'dex',
        'create',
        '--name',
        'Kanto',
        '--region',
        'kanto_regional',
        '--json',
      ]);
      expect(c1, 0);
      final created = jsonDecode(out1) as Map<String, dynamic>;
      expect(created['title'], 'Kanto');
      final dexId = created['id'] as String;

      final (c2, out2, _) = await runCli(['dex', 'list', '--json']);
      expect(c2, 0);
      expect((jsonDecode(out2)['dexes'] as List), hasLength(1));

      final (cf1, outF, _) = await runCli(['folder', 'create', 'Gen 1', '--json']);
      expect(cf1, 0);
      expect(jsonDecode(outF)['title'], 'Gen 1');

      final (c3, _, _) = await runCli(['dex', 'delete', dexId]);
      expect(c3, 0);
      final (c4, out4, _) = await runCli(['dex', 'list', '--json']);
      expect(c4, 0);
      expect(jsonDecode(out4)['dexes'], isEmpty);
    });

    test('dex create supports --trades, --gifts, --glitch, --folder and rejects unknown folder', () async {
      final (cf, outF, _) = await runCli(['folder', 'create', 'Special Folder', '--json']);
      expect(cf, 0);
      final folderId = jsonDecode(outF)['id'] as String;

      final (c1, out1, err1) = await runCli([
        'dex',
        'create',
        '--name',
        'Full Dex',
        '--region',
        'kanto_regional',
        '--trades',
        '--gifts',
        '--glitch',
        '--underleveled',
        '--folder',
        folderId,
        '--json',
      ]);
      expect(c1, 0, reason: 'stderr: $err1');
      final created = jsonDecode(out1) as Map<String, dynamic>;
      expect(created['includeTrades'], isTrue);
      expect(created['includeGifts'], isTrue);
      expect(created['includeGlitch'], isTrue);
      expect(created['includeUnderleveled'], isTrue);

      final (cUl, outUl, errUl) = await runCli([
        'dex',
        'create',
        '--name',
        'UL Dex',
        '--region',
        'underleveled_dex',
        '--special-games',
        'rby,sm',
        '--json',
      ]);
      expect(cUl, 0, reason: 'stderr: $errUl');
      final createdUl = jsonDecode(outUl) as Map<String, dynamic>;
      expect(createdUl['region'], 'underleveled_dex');
      expect(createdUl['specialGames'], ['rby', 'sm']);

      final (fl, outList, _) = await runCli(['folder', 'list', '--json']);
      expect(fl, 0);
      final structure = (jsonDecode(outList)['structure'] as Map<String, dynamic>);
      expect(structure[folderId], contains(created['id']));

      final (cBad, _, errBad) = await runCli([
        'dex',
        'create',
        '--name',
        'Invalid Folder Dex',
        '--folder',
        'missing_folder_id',
      ]);
      expect(cBad, isNonZero);
      expect(errBad, contains('missing_folder_id'));
    });

    test('searches Pokemon across languages and marks caught/shiny status', () async {
      final (_, outDex, _) = await runCli([
        'dex',
        'create',
        '--name',
        'TestDex',
        '--region',
        'kanto_regional',
        '--json',
      ]);
      final dexId = jsonDecode(outDex)['id'] as String;

      final (cs, outSearch, _) = await runCli(['search', 'ピカチュウ', '--json']);
      expect(cs, 0);
      final searchJson = jsonDecode(outSearch) as Map<String, dynamic>;
      expect((searchJson['results'] as List).first['id'], 25);

      final (cm, outMark, _) = await runCli([
        'mark',
        '--dex',
        dexId,
        '--pokemon',
        '25',
        '--caught',
        '--shiny',
        '--json',
      ]);
      expect(cm, 0);
      final markJson = jsonDecode(outMark) as Map<String, dynamic>;
      expect(markJson['isCaught'], isTrue);
      expect(markJson['isShiny'], isTrue);

      // Unknown Pokemon fails gracefully with non-zero exit code
      final (cmBad, _, errBad) = await runCli([
        'mark',
        '--dex',
        dexId,
        '--pokemon',
        'MissingNoXYZ',
      ]);
      expect(cmBad, isNonZero);
      expect(errBad, isNotEmpty);
    });

    test('creates, increments, logs phases, and lists shiny hunts', () async {
      final (ch1, outHunt, _) = await runCli([
        'shiny',
        'create',
        '--pokemon',
        '25',
        '--game',
        'Scarlet',
        '--method',
        'Outbreak',
        '--json',
      ]);
      expect(ch1, 0);
      final huntId = jsonDecode(outHunt)['id'] as String;

      final (ci, outInc, _) = await runCli([
        'shiny',
        'inc',
        '--id',
        huntId,
        '--step',
        '5',
        '--json',
      ]);
      expect(ci, 0);
      expect(jsonDecode(outInc)['current_encounters'], 5);

      final (cp, outPhase, _) = await runCli([
        'shiny',
        'phase',
        '--id',
        huntId,
        '--pokemon',
        'Zubat',
        '--json',
      ]);
      expect(cp, 0);
      final phaseJson = jsonDecode(outPhase) as Map<String, dynamic>;
      expect(phaseJson['phase'], 2);
      expect(phaseJson['current_encounters'], 0);
    });

    test('supports custom aliases with collision prevention, calculators, guides, export, and dry-run install-path', () async {
      final (ca1, _, _) = await runCli(['alias', 'add', 'f', 'search']);
      expect(ca1, 0);

      // Collision with built-in command rejected
      final (caBad, _, errBad) = await runCli(['alias', 'add', 'mark', 'dex list']);
      expect(caBad, isNonZero);
      expect(errBad, contains('collides'));

      // Execute alias with forwarded arguments
      final (caRun, outAliasRun, _) = await runCli(['f', '25', '--json']);
      expect(caRun, 0);
      expect((jsonDecode(outAliasRun)['results'] as List).first['id'], 25);

      // Catch rate & breeding calculators & guides
      final (cc, outCalc, _) = await runCli([
        'calc',
        'catch',
        '--pokemon',
        '25',
        '--ball',
        'ultra',
        '--hp',
        '10',
        '--json',
      ]);
      expect(cc, 0);
      expect(jsonDecode(outCalc)['catchChancePercent'], greaterThan(0));

      final (cb, outBreed, _) = await runCli([
        'calc',
        'breed',
        '--start',
        '132',
        '--target',
        '25',
        '--json',
      ]);
      expect(cb, 0);
      expect((jsonDecode(outBreed)['paths'] as List).first, [132, 25]);

      final (cg, outGuide, _) = await runCli(['guide', 'list', '--json']);
      expect(cg, 0);
      expect((jsonDecode(outGuide)['guides'] as List), isNotEmpty);

      // Export to file
      final exportPath = p.join(tempDir.path, 'export.json');
      final (ce, _, _) = await runCli(['export', '--format', 'json', '--out', exportPath]);
      expect(ce, 0);
      expect(File(exportPath).existsSync(), isTrue);

      // install-path dry-run
      final (cpInstall, outPath, _) = await runCli(['install-path', '--dry-run']);
      expect(cpInstall, 0);
      expect(outPath, contains('Dry-run'));
    });

    test('interactive shell executes multiple commands and exits cleanly', () async {
      final out = StringBuffer();
      final err = StringBuffer();
      final lines = Stream<String>.fromIterable([
        'help',
        'search 25 --json',
        'config set tui.style classic',
        'config get tui.style',
        'exit',
      ]);

      final code = await runPkScopeCli(
        ['--db-dir', tempDir.path, '--offline', 'shell'],
        out: out,
        err: err,
        inputLines: lines,
      );
      expect(code, 0);
      expect(out.toString(), contains('classic'));
      expect(out.toString(), contains('Pikachu'));
    });
  });

  group('CLI Complete Command & Error Path Coverage', () {
    test('status, --version, help, and unknown command exit codes', () async {
      final (cv, outV, _) = await runCli(['--version']);
      expect(cv, 0);
      expect(outV.trim(), isNotEmpty);

      final (ch, outH, _) = await runCli(['help']);
      expect(ch, 0);
      expect(outH, contains('dex'));
      expect(outH, contains('shiny'));

      final (csPlain, outStatusPlain, _) = await runCli(['status']);
      expect(csPlain, 0);
      expect(outStatusPlain, contains('direct-sqlite-wal'));

      final (csJson, outStatusJson, _) = await runCli(['status', '--json']);
      expect(csJson, 0);
      expect(jsonDecode(outStatusJson)['mode'], 'direct-sqlite-wal');

      final (cBad, _, errBad) = await runCli(['nonexistent-cmd']);
      expect(cBad, 64);
      expect(errBad, isNotEmpty);
    });

    test('dex show, rename, flags, and missing/invalid argument errors', () async {
      // Missing args -> 64
      expect((await runCli(['dex', 'show'])).$1, 64);
      expect((await runCli(['dex', 'rename', 'only-one'])).$1, 64);
      expect((await runCli(['dex', 'delete'])).$1, 64);

      // Unknown dex -> 1
      expect((await runCli(['dex', 'show', 'missing-id'])).$1, 1);
      expect((await runCli(['dex', 'rename', 'missing-id', 'New'])).$1, 1);
      expect((await runCli(['dex', 'delete', 'missing-id'])).$1, 1);

      // Create with all optional flags
      final (cCreate, outCreate, _) = await runCli([
        'dex',
        'create',
        '--name',
        'Full Dex',
        '--region',
        'national_overall',
        '--shiny',
        '--genders',
        '--regional',
        '--mega',
        '--gmax',
        '--other',
        '--json',
      ]);
      expect(cCreate, 0);
      final created = jsonDecode(outCreate) as Map<String, dynamic>;
      expect(created['isShinyDex'], isTrue);
      expect(created['includeGenders'], isTrue);
      expect(created['includeRegional'], isTrue);
      expect(created['includeMega'], isTrue);
      expect(created['includeGMax'], isTrue);
      expect(created['includeOther'], isTrue);
      final dexId = created['id'] as String;

      // Plain list & show
      final (cList, outList, _) = await runCli(['dex', 'list']);
      expect(cList, 0);
      expect(outList, contains('Full Dex'));

      final (cShow, outShow, _) = await runCli(['dex', 'show', dexId]);
      expect(cShow, 0);
      expect(outShow, contains('Full Dex'));

      final (cShowJson, outShowJson, _) = await runCli(['dex', 'show', dexId, '--json']);
      expect(cShowJson, 0);
      expect(jsonDecode(outShowJson)['dex']['id'], dexId);

      // Rename plain & JSON
      final (cRen, outRen, _) = await runCli(['dex', 'rename', dexId, 'Renamed Dex']);
      expect(cRen, 0);
      expect(outRen, contains('Renamed Dex'));

      final (cRenJson, outRenJson, _) = await runCli(['dex', 'rename', dexId, 'Final Dex', '--json']);
      expect(cRenJson, 0);
      expect(jsonDecode(outRenJson)['title'], 'Final Dex');

      // Create trades_dex with --special-games
      final (cTrades, outTrades, _) = await runCli([
        'dex',
        'create',
        '--name',
        'SV Trades',
        '--region',
        'trades_dex',
        '--special-games',
        'sv,rby',
        '--json',
      ]);
      expect(cTrades, 0);
      final createdTrades = jsonDecode(outTrades) as Map<String, dynamic>;
      expect(createdTrades['region'], 'trades_dex');
      expect(createdTrades['specialGames'], ['sv', 'rby']);
    });

    test('folder list, create, and delete (recursive & non-recursive)', () async {
      expect((await runCli(['folder', 'create'])).$1, 64);
      expect((await runCli(['folder', 'delete'])).$1, 64);

      final (cEmpty, outEmpty, _) = await runCli(['folder', 'list']);
      expect(cEmpty, 0);
      expect(outEmpty, contains('No folders'));

      final (c1, out1, _) = await runCli(['folder', 'create', 'Johto', '--json']);
      expect(c1, 0);
      final folderId = jsonDecode(out1)['id'] as String;

      final (cList, outList, _) = await runCli(['folder', 'list']);
      expect(cList, 0);
      expect(outList, contains('Johto'));

      final (cListJson, outListJson, _) = await runCli(['folder', 'list', '--json']);
      expect(cListJson, 0);
      expect((jsonDecode(outListJson)['folders'] as List), hasLength(1));

      final (cDel, outDel, _) = await runCli(['folder', 'delete', folderId, '--recursive', '--json']);
      expect(cDel, 0);
      expect(jsonDecode(outDel)['deleted'], isTrue);
    });

    test('search and mark cover forms, gender, alpha, unmarking, and errors', () async {
      expect((await runCli(['search'])).$1, 64);
      final (cNoMatch, outNoMatch, _) = await runCli(['search', 'ZzzNotAPokemon']);
      expect(cNoMatch, 0);
      expect(outNoMatch, contains('No Pokémon matched'));

      final (cPlain, outPlain, _) = await runCli(['search', 'Métamorph']);
      expect(cPlain, 0);
      expect(outPlain, contains('Ditto'));

      final (_, outDex, _) = await runCli(['dex', 'create', '--name', 'MarkDex', '--json']);
      final dexId = jsonDecode(outDex)['id'] as String;

      final (cm1, outM1, _) = await runCli([
        'mark',
        '--dex',
        dexId,
        '--pokemon',
        'Pikachu',
        '--caught',
        '--shiny',
        '--alpha',
        '--form',
        'alola',
        '--gender',
        'f',
        '--json',
      ]);
      expect(cm1, 0);
      final m1 = jsonDecode(outM1) as Map<String, dynamic>;
      expect(m1['uniqueId'], '25_alola_f');
      expect(m1['isCaught'], isTrue);
      expect(m1['isShiny'], isTrue);
      expect(m1['isAlpha'], isTrue);

      final (cm2, outM2, _) = await runCli([
        'mark',
        '--dex',
        dexId,
        '--pokemon',
        '25',
        '--no-caught',
        '--no-shiny',
        '--form',
        'alola',
        '--gender',
        'f',
      ]);
      expect(cm2, 0);
      expect(outM2, contains('caught=false'));
      expect(outM2, contains('shiny=false'));

      // Unknown dex -> 1
      expect(
        (await runCli(['mark', '--dex', 'no-such-dex', '--pokemon', '25'])).$1,
        1,
      );

      // Issue #139: --no-shiny / --alpha must NOT implicitly force caught=true
      final (_, outFlagDex, _) = await runCli(['dex', 'create', '--name', 'FlagDex', '--json']);
      final flagDexId = jsonDecode(outFlagDex)['id'] as String;

      final (cNoShiny, outNoShiny, _) = await runCli([
        'mark',
        flagDexId,
        '25',
        '--no-shiny',
        '--json',
      ]);
      expect(cNoShiny, 0);
      final noShinyJson = jsonDecode(outNoShiny) as Map<String, dynamic>;
      expect(noShinyJson['isCaught'], isFalse);
      expect(noShinyJson['isShiny'], isFalse);

      final (cAlphaOnly, outAlphaOnly, _) = await runCli([
        'mark',
        flagDexId,
        '132',
        '--alpha',
        '--json',
      ]);
      expect(cAlphaOnly, 0);
      final alphaOnlyJson = jsonDecode(outAlphaOnly) as Map<String, dynamic>;
      expect(alphaOnlyJson['isAlpha'], isTrue);
      expect(alphaOnlyJson['isCaught'], isFalse);

      // Default with no status flags still sets caught=true
      final (cDefault, outDefault, _) = await runCli([
        'mark',
        flagDexId,
        '25',
        '--json',
      ]);
      expect(cDefault, 0);
      expect(jsonDecode(outDefault)['isCaught'], isTrue);
    });

    test('shiny list, inc negative/default, complete, and delete', () async {
      final (cEmpty, outEmpty, _) = await runCli(['shiny', 'list']);
      expect(cEmpty, 0);
      expect(outEmpty, contains('No Shiny Hunts'));

      expect((await runCli(['shiny', 'complete'])).$1, 64);
      expect((await runCli(['shiny', 'delete'])).$1, 64);
      expect((await runCli(['shiny', 'inc'])).$1, 1);

      final (_, outCreate, _) = await runCli([
        'shiny',
        'create',
        '--pokemon',
        'Ditto',
        '--title',
        'Custom Ditto',
        '--game',
        'Violet',
        '--gen',
        '9',
        '--method',
        'Masuda',
        '--odds',
        '512',
        '--step',
        '2',
        '--charm',
        '--json',
      ]);
      final huntId = jsonDecode(outCreate)['id'] as String;

      // Default active hunt without --id & negative --step undo
      final (ci1, outInc1, _) = await runCli(['shiny', 'inc', '--step', '10', '--instance', 'emu_1', '--json']);
      expect(ci1, 0);
      expect(jsonDecode(outInc1)['current_encounters'], 10);

      final (ci2, outInc2, _) = await runCli(['shiny', 'inc', '--step', '-3', '--json']);
      expect(ci2, 0);
      expect(jsonDecode(outInc2)['current_encounters'], 7);

      final (cl, outList, _) = await runCli(['shiny', 'list']);
      expect(cl, 0);
      expect(outList, contains('Custom Ditto'));

      final (cc, outComp, _) = await runCli(['shiny', 'complete', huntId, '--json']);
      expect(cc, 0);
      expect(jsonDecode(outComp)['status'], 'completed');

      final (cd, outDel, _) = await runCli(['shiny', 'delete', huntId, '--json']);
      expect(cd, 0);
      expect(jsonDecode(outDel)['deleted'], isTrue);
    });

    test('calc catch/breed/odds, guide list/show, and CSV/JSON export', () async {
      // Master ball -> 100%
      final (cMaster, outMaster, _) = await runCli([
        'calc',
        'catch',
        '--pokemon',
        '132',
        '--ball',
        'master',
        '--hp',
        '100',
        '--status',
        'sleep',
        '--json',
      ]);
      expect(cMaster, 0);
      expect(jsonDecode(outMaster)['catchChancePercent'], 100.0);

      // Plain catch output with great/quick/dusk & para
      for (final ball in ['poke', 'great', 'quick', 'dusk']) {
        final (cBall, outBall, _) = await runCli([
          'calc',
          'catch',
          '--pokemon',
          '25',
          '--ball',
          ball,
          '--hp',
          '50',
          '--status',
          'para',
        ]);
        expect(cBall, 0);
        expect(outBall, contains('Pikachu'));
      }

      // Odds
      final (cOdds, outOdds, _) = await runCli(['calc', 'odds', '--odds', '512', '--rolls', '512', '--json']);
      expect(cOdds, 0);
      expect(jsonDecode(outOdds)['probabilityPercent'], greaterThan(60.0));

      final (cOddsPlain, outOddsPlain, _) = await runCli(['calc', 'odds', '--rolls', '100']);
      expect(cOddsPlain, 0);
      expect(outOddsPlain, contains('100 rolls'));

      // Guide show valid, missing arg, unknown
      expect((await runCli(['guide', 'show'])).$1, 64);
      expect((await runCli(['guide', 'show', 'gen99'])).$1, 1);
      final (cg, outG, _) = await runCli(['guide', 'show', 'gen9']);
      expect(cg, 0);
      expect(outG, contains('Gen 9'));
      final (cgJson, outGJson, _) = await runCli(['guide', 'show', 'gen1', '--json']);
      expect(cgJson, 0);
      expect(jsonDecode(outGJson)['id'], 'gen1');

      // CSV export stdout & file
      await runCli(['dex', 'create', '--name', 'CsvDex']);
      final (cCsv, outCsv, _) = await runCli(['export', '--format', 'csv']);
      expect(cCsv, 0);
      expect(outCsv, contains('dex_id,title,region,caught_count,shiny_count'));
      expect(outCsv, contains('CsvDex'));

      final csvPath = p.join(tempDir.path, 'backup.csv');
      final (cCsvFile, outCsvFile, _) = await runCli(['export', '--format', 'csv', '--out', csvPath, '--json']);
      expect(cCsvFile, 0);
      expect(jsonDecode(outCsvFile)['format'], 'csv');
      expect(File(csvPath).readAsStringSync(), contains('CsvDex'));

      // CSV export deduplicates dual caught IDs (e.g. '1_normal' and '1' -> caught_count 1)
      final dualDb = CoreDatabaseService(databaseDirectory: tempDir.path);
      final dualDex = UserDex(
        id: 'dex_dual_csv',
        title: 'DualCsvDex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['1_normal', '1'],
      );
      await dualDb.userDexDao.saveUserDex(dualDex);
      await dualDb.userDexDao.savePokemonStatus('dex_dual_csv', '1_normal', isCaught: true);
      await dualDb.userDexDao.savePokemonStatus('dex_dual_csv', '1', isCaught: true);
      await dualDb.close();

      final (cDualCsv, outDualCsv, _) = await runCli(['export', '--format', 'csv']);
      expect(cDualCsv, 0);
      expect(outDualCsv, contains('dex_dual_csv,"DualCsvDex",kanto,1,0'));

      // CSV export neutralizes leading spreadsheet formula-injection triggers
      final injTitles = <String, String>{
        'dex_inj_eq': "=CMD|' /C calc'!A0",
        'dex_inj_plus': '+1+1',
        'dex_inj_minus': '-2+3',
        'dex_inj_at': '@SUM(1+1)',
        'dex_inj_tab': '\t=1+1',
        'dex_inj_cr': '\r=1+1',
      };
      final injDb = CoreDatabaseService(databaseDirectory: tempDir.path);
      for (final entry in injTitles.entries) {
        await injDb.userDexDao.saveUserDex(
          UserDex(
            id: entry.key,
            title: entry.value,
            region: 'kanto',
            includeGenders: false,
            includeRegional: false,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
          ),
        );
      }
      await injDb.close();

      final (cInjCsv, outInjCsv, _) = await runCli(['export', '--format', 'csv']);
      expect(cInjCsv, 0);
      for (final entry in injTitles.entries) {
        expect(outInjCsv, contains('${entry.key},"\'${entry.value}",kanto,0,0'));
      }

      // XLSX export to file (human & --json) and safety error without --out
      final xlsxPath = p.join(tempDir.path, 'backup.xlsx');
      final (cXlsx, outXlsx, _) = await runCli(['export', '--format', 'xlsx', '--out', xlsxPath]);
      expect(cXlsx, 0);
      expect(outXlsx, contains('xlsx'));
      final xlsxBytes = File(xlsxPath).readAsBytesSync();
      expect(xlsxBytes.length, greaterThan(22));
      expect(xlsxBytes.sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);

      final xlsxJsonPath = p.join(tempDir.path, 'backup_json.xlsx');
      final (cXlsxJson, outXlsxJson, _) = await runCli(['export', '--format', 'xlsx', '--out', xlsxJsonPath, '--json']);
      expect(cXlsxJson, 0);
      expect(jsonDecode(outXlsxJson)['format'], 'xlsx');
      expect(jsonDecode(outXlsxJson)['exported'], isTrue);

      final (cXlsxNoOut, outXlsxNoOut, errXlsxNoOut) = await runCli(['export', '--format', 'xlsx']);
      expect(cXlsxNoOut, isNonZero);
      expect(outXlsxNoOut, isEmpty);
      expect(errXlsxNoOut, contains('--out'));

      // XLSX export with --include-metadata includes collector metadata columns
      final metaDb = await CoreDatabaseService(databaseDirectory: tempDir.path).userDatabase;
      final metaDao = UserDexDao(() async => metaDb);
      final metaDex = UserDex.fallback('dex_meta_cli');
      await metaDao.saveUserDex(metaDex);
      await metaDao.savePokemonStatus(
        'dex_meta_cli',
        '25',
        isCaught: true,
        metadata: PokemonEntryMetadata(
          ball: 'moon_ball',
          caughtDate: '2026-08-14',
          originGame: 'emerald',
          notes: '6IV CLI Note',
        ),
      );
      await metaDb.close();

      final xlsxNoMetaPath = p.join(tempDir.path, 'backup_no_meta.xlsx');
      final (cNoMeta, _, _) = await runCli(['export', '--format', 'xlsx', '--out', xlsxNoMetaPath]);
      expect(cNoMeta, 0);

      final xlsxMetaPath = p.join(tempDir.path, 'backup_with_meta.xlsx');
      final (cWithMeta, _, _) = await runCli([
        'export',
        '--format',
        'xlsx',
        '--out',
        xlsxMetaPath,
        '--include-metadata',
      ]);
      expect(cWithMeta, 0);

      final noMetaSheet2 = _readZipSheet2(File(xlsxNoMetaPath).readAsBytesSync());
      expect(noMetaSheet2, isNot(contains('origin_game')));
      expect(noMetaSheet2, isNot(contains('moon_ball')));

      final withMetaSheet2 = _readZipSheet2(File(xlsxMetaPath).readAsBytesSync());
      expect(withMetaSheet2, contains('origin_game'));
      expect(withMetaSheet2, contains('caught_date'));
      expect(withMetaSheet2, contains('moon_ball'));
      expect(withMetaSheet2, contains('2026-08-14'));
      expect(withMetaSheet2, contains('emerald'));
      expect(withMetaSheet2, contains('6IV CLI Note'));
    });

    test('config list/get/set, alias force/remove, offline tracker/sync, and system commands', () async {
      expect((await runCli(['config', 'get'])).$1, 64);
      expect((await runCli(['config', 'set', 'only-key'])).$1, 64);
      expect((await runCli(['config', 'get', 'bad.key'])).$1, 1);
      expect((await runCli(['config', 'set', 'bad.key', 'val'])).$1, 1);

      expect((await runCli(['config', 'set', 'tui.style', 'purist'])).$1, 0);
      expect((await runCli(['config', 'set', 'tui.mouse', 'false'])).$1, 0);
      expect((await runCli(['config', 'set', 'tui.pixelArtMode', 'sprites'])).$1, 0);
      expect((await runCli(['config', 'set', 'ui.language', 'en'])).$1, 0);
      expect((await runCli(['config', 'set', 'pokemon.language', 'ja'])).$1, 0);

      final (cCfgList, outCfgList, _) = await runCli(['config', 'list', '--json']);
      expect(cCfgList, 0);
      final cfgJson = jsonDecode(outCfgList) as Map<String, dynamic>;
      expect(cfgJson['tuiStyle'], 'purist');
      expect(cfgJson['tuiMouseEnabled'], isFalse);
      expect(cfgJson['tuiPixelArtMode'], 'sprites');
      expect(cfgJson['uiLanguage'], 'en');
      expect(cfgJson['pokemonLanguage'], 'ja');

      expect((await runCli(['config', 'get', 'tui.pixelArtMode'])).$2.trim(), 'sprites');

      // Alias list, add --force, remove
      expect((await runCli(['alias', 'list'])).$2, contains('No custom aliases'));
      expect((await runCli(['alias', 'add', 'q', 'dex list'])).$1, 0);
      expect((await runCli(['alias', 'add', 'q', 'shiny list'])).$1, 1);
      expect((await runCli(['alias', 'add', '--force', 'q', 'shiny list'])).$1, 0);
      expect((await runCli(['alias', 'list', '--json'])).$2, contains('shiny list'));
      expect((await runCli(['alias', 'remove', 'q'])).$1, 0);
      expect((await runCli(['alias', 'remove', 'q'])).$1, 1);

      // Offline GUI-only commands
      expect((await runCli(['sync'])).$1, 1);
      expect((await runCli(['tracker', 'windows'])).$1, 1);
      expect((await runCli(['tracker', 'start'])).$1, 1);
      final (cTrStat, outTrStat, _) = await runCli(['tracker', 'status', '--json']);
      expect(cTrStat, 0);
      expect(jsonDecode(outTrStat)['running'], isFalse);
      expect((await runCli(['tracker', 'stop', '--json'])).$1, 0);

      // uninstall-path dry-run & missing gui/tui binary error
      final (cUninst, outUninst, _) = await runCli(['uninstall-path', '--dry-run']);
      expect(cUninst, 0);
      expect(outUninst, contains('Dry-run'));
      expect((await runCli(['gui'])).$1, 1);
      expect((await runCli(['tui'])).$1, 1);
    });

    test('shell handles quoted tokens, aliases, and invalid commands without crashing', () async {
      await runCli(['alias', 'add', 'mkdex', 'dex create --name']);
      final out = StringBuffer();
      final err = StringBuffer();
      final lines = Stream<String>.fromIterable([
        'mkdex "Quoted Shell Dex"',
        'unknown-shell-cmd',
        'dex list --json',
        'quit',
      ]);

      final code = await runPkScopeCli(
        ['--db-dir', tempDir.path, '--offline', 'shell'],
        out: out,
        err: err,
        inputLines: lines,
      );
      expect(code, 0);
      expect(err.toString(), isNotEmpty);
      expect(out.toString(), contains('Quoted Shell Dex'));
      expect(out.toString(), contains('Bye!'));
    });

    test('CliTable formats aligned tables, respects --no-color, and generates shell completions', () async {
      final tableColor = CliTable.render(
        headers: ['ID', 'Title'],
        rows: [
          ['1', 'Kanto'],
          ['25', 'Pikachu'],
        ],
        useColor: true,
      );
      expect(tableColor, contains('\x1b['));
      expect(tableColor, contains('Pikachu'));

      final tablePlain = CliTable.render(
        headers: ['ID', 'Title'],
        rows: [
          ['1', 'Kanto'],
        ],
        useColor: false,
      );
      expect(tablePlain, isNot(contains('\x1b[')));
      expect(tablePlain, contains('Kanto'));

      await runCli(['dex', 'create', '--name', 'TableDex']);
      final outNoColor = StringBuffer();
      final codeNoColor = await runPkScopeCli(
        ['--db-dir', tempDir.path, '--offline', '--no-color', 'dex', 'list'],
        out: outNoColor,
      );
      expect(codeNoColor, 0);
      expect(outNoColor.toString(), isNot(contains('\x1b[')));
      expect(outNoColor.toString(), contains('TableDex'));

      // Shell completion scripts
      final (cps, outPs, _) = await runCli(['completion', 'powershell']);
      expect(cps, 0);
      expect(outPs, contains('Register-ArgumentCompleter'));
      expect(outPs, contains('shiny'));

      final (cbash, outBash, _) = await runCli(['completion', 'bash']);
      expect(cbash, 0);
      expect(outBash, contains('complete -F'));

      final (czsh, outZsh, _) = await runCli(['completion', 'zsh']);
      expect(czsh, 0);
      expect(outZsh, contains('compdef _pkscope'));

      expect((await runCli(['completion'])).$1, 64);
      expect((await runCli(['completion', 'fish-unknown'])).$1, 64);

      // Alias collision protection includes completion
      expect((await runCli(['alias', 'add', 'completion', 'dex list'])).$1, 1);
    });

    test('supports trailing global flags, per-line shell flags, positional mark, multi-hunt guard, nested completions, table maxWidth, and clean export', () async {
      // 1. Trailing global flags (--db-dir, --offline, --json, --no-color after command)
      await runCli(['dex', 'create', '--name', 'TrailingDex', '--json']);
      final outTrail = StringBuffer();
      final cTrail = await runPkScopeCli(
        ['dex', 'list', '--db-dir', tempDir.path, '--offline', '--json', '--no-color'],
        out: outTrail,
      );
      expect(cTrail, 0);
      final trailJson = jsonDecode(outTrail.toString()) as Map<String, dynamic>;
      expect((trailJson['dexes'] as List).first['title'], 'TrailingDex');
      final dexId = (trailJson['dexes'] as List).first['id'] as String;

      // 2. Positional mark <dexId> <pokemonToken>
      final (cPosMark, outPosMark, _) = await runCli([
        'mark',
        dexId,
        '25',
        '--caught',
        '--shiny',
        '--json',
      ]);
      expect(cPosMark, 0);
      final posMarkJson = jsonDecode(outPosMark) as Map<String, dynamic>;
      expect(posMarkJson['isCaught'], isTrue);
      expect(posMarkJson['isShiny'], isTrue);

      // Missing dex/pokemon returns usage code 64
      expect((await runCli(['mark'])).$1, 64);

      // 3. Per-line --json inside InteractiveShell without leaking into next command
      final shellOut = StringBuffer();
      final shellCode = await runPkScopeCli(
        ['--db-dir', tempDir.path, '--offline', 'shell'],
        out: shellOut,
        inputLines: Stream<String>.fromIterable([
          'dex list --json',
          'quit',
        ]),
      );
      expect(shellCode, 0);
      expect(shellOut.toString(), contains('"dexes"'));

      // 4. Ambiguous multi-hunt shiny inc without --id fails with active hunt list
      final (_, outH1, _) = await runCli(['shiny', 'create', '-p', '25', '--title', 'Hunt Alpha', '--json']);
      final (_, outH2, _) = await runCli(['shiny', 'create', '-p', '132', '--title', 'Hunt Beta', '--json']);
      final h1Id = jsonDecode(outH1)['id'] as String;
      final h2Id = jsonDecode(outH2)['id'] as String;

      final (cAmbig, _, errAmbig) = await runCli(['shiny', 'inc']);
      expect(cAmbig, isNonZero);
      expect(errAmbig, contains(h1Id));
      expect(errAmbig, contains(h2Id));
      expect(errAmbig, contains('Hunt Alpha'));
      expect(errAmbig, contains('Hunt Beta'));

      final (cTargeted, outTargeted, _) = await runCli(['shiny', 'inc', '--id', h1Id, '--json']);
      expect(cTargeted, 0);
      expect(jsonDecode(outTargeted)['current_encounters'], 1);

      // 5. Nested subcommand completions
      final (_, outBash, _) = await runCli(['completion', 'bash']);
      expect(outBash, contains('list'));
      expect(outBash, contains('create'));
      expect(outBash, contains('phase'));

      final (_, outZsh, _) = await runCli(['completion', 'zsh']);
      expect(outZsh, contains('list'));
      expect(outZsh, contains('phase'));

      final (_, outPs, _) = await runCli(['completion', 'powershell']);
      expect(outPs, contains('list'));
      expect(outPs, contains('phase'));

      // 6. CliTable maxWidth truncation
      final narrowTable = CliTable.render(
        headers: ['ID', 'Long Title', 'Region'],
        rows: [
          ['dex_1234567890', 'A Very Long Pokédex Title That Exceeds Width', 'national_overall'],
        ],
        useColor: false,
        maxWidth: 40,
      );
      for (final line in narrowTable.split('\n')) {
        expect(line.length, lessThanOrEqualTo(40));
      }
      expect(narrowTable, contains('…'));

      // 7. Pure JSON stdout on export without --out
      final (cExp, outExp, _) = await runCli(['export', '--format', 'json']);
      expect(cExp, 0);
      final expJson = jsonDecode(outExp) as Map<String, dynamic>;
      expect(expJson['dexes'], isA<List>());
    });

    test('supports info, bulk mark with ID ranges, dex missing, and shiny pause/resume', () async {
      // 1. pokevault info <pokemon>
      final (cInfo, outInfo, _) = await runCli(['info', '25', '--json']);
      expect(cInfo, 0);
      final infoJson = jsonDecode(outInfo) as Map<String, dynamic>;
      expect(infoJson['id'], 25);
      expect(infoJson['nameEn'], 'Pikachu');
      expect(infoJson['captureRate'], 190);
      expect(infoJson['eggGroups'], containsAll(['field', 'fairy']));

      final (cInfoText, outInfoText, _) = await runCli(['info', 'Ditto']);
      expect(cInfoText, 0);
      expect(outInfoText, contains('#0132'));
      expect(outInfoText, contains('Ditto'));

      expect((await runCli(['info', 'MissingNoXYZ'])).$1, isNonZero);

      // 2. dex missing before and after bulk mark
      final (_, outDex, _) = await runCli([
        'dex',
        'create',
        '--name',
        'MissingTest',
        '--region',
        'national_overall',
        '--json',
      ]);
      final dexId = jsonDecode(outDex)['id'] as String;

      final (cMiss1, outMiss1, _) = await runCli(['dex', 'missing', dexId, '--json']);
      expect(cMiss1, 0);
      final miss1 = jsonDecode(outMiss1) as Map<String, dynamic>;
      expect(miss1['missingCount'], 2);
      expect((miss1['missing'] as List).map((e) => e['id']), containsAll([25, 132]));

      // Bulk mark multiple tokens + ID range
      final (cBulk, outBulk, _) = await runCli([
        'mark',
        dexId,
        '25',
        '132',
        '--caught',
        '--json',
      ]);
      expect(cBulk, 0);
      final bulkJson = jsonDecode(outBulk) as Map<String, dynamic>;
      expect((bulkJson['updated'] as List), hasLength(2));

      final (cMiss2, outMiss2, _) = await runCli(['dex', 'missing', dexId, '--json']);
      expect(cMiss2, 0);
      expect(jsonDecode(outMiss2)['missingCount'], 0);

      // Missing shiny check + range expansion
      final (cMissShiny, outMissShiny, _) = await runCli([
        'dex',
        'missing',
        dexId,
        '--shiny',
        '--limit',
        '1',
        '--json',
      ]);
      expect(cMissShiny, 0);
      final missShinyJson = jsonDecode(outMissShiny) as Map<String, dynamic>;
      expect(missShinyJson['missingCount'], 2);
      expect((missShinyJson['missing'] as List), hasLength(1));

      final (cRange, outRange, _) = await runCli([
        'mark',
        dexId,
        '25-25',
        '--shiny',
        '--json',
      ]);
      expect(cRange, 0);
      expect(jsonDecode(outRange)['isShiny'], isTrue);

      // Invalid reversed range fails with exit 64
      expect((await runCli(['mark', dexId, '10-5', '--caught'])).$1, 64);

      // 3. shiny pause & resume
      final (_, outH, _) = await runCli(['shiny', 'create', '-p', '25', '--title', 'PauseTest', '--json']);
      final hId = jsonDecode(outH)['id'] as String;

      final (cPause, outPause, _) = await runCli(['shiny', 'pause', hId, '--json']);
      expect(cPause, 0);
      expect(jsonDecode(outPause)['status'], 'paused');

      final (cResume, outResume, _) = await runCli(['shiny', 'resume', hId, '--json']);
      expect(cResume, 0);
      expect(jsonDecode(outResume)['status'], 'active');

      // 4. Completions include new commands & subcommands
      final (_, outBash, _) = await runCli(['completion', 'bash']);
      expect(outBash, contains('info'));
      expect(outBash, contains('missing'));
      expect(outBash, contains('pause'));
      expect(outBash, contains('resume'));
    });

    test('renameDex preserves all UserDex metadata and customBoxes, and calc catch matches CoreCalculators', () async {
      final db = CoreDatabaseService(databaseDirectory: tempDir.path);
      addTearDown(db.close);
      final seeded = UserDex(
        id: 'dex_meta_keep',
        title: 'Before Rename',
        region: 'paldea',
        includeGenders: true,
        includeRegional: true,
        includeMega: false,
        includeGMax: true,
        includeOther: true,
        includeTrades: true,
        includeGifts: true,
        includeGlitch: false,
        isShinyDex: true,
        caughtIds: ['25_m'],
        shinyIds: ['25_m'],
        alphaIds: ['25_m'],
        viewMode: 'grid',
        sortMode: 'name',
        megaSort: 'dex',
        gmaxSort: 'dex',
        regionalSort: 'origin',
        customBoxes: [CustomBoxState(title: 'Main Box', pokemonIds: ['25_m'])],
      );
      await db.userDexDao.saveUserDex(seeded);
      await db.userDexDao.savePokemonStatus(
        'dex_meta_keep',
        '25_m',
        isCaught: true,
        isShiny: true,
        isAlpha: true,
      );
      await db.close();

      final (cRen, outRen, _) = await runCli(['dex', 'rename', 'dex_meta_keep', 'After Rename', '--json']);
      expect(cRen, 0);
      final renamedJson = jsonDecode(outRen) as Map<String, dynamic>;
      expect(renamedJson['title'], 'After Rename');
      expect(renamedJson['megaSort'], 'dex');
      expect(renamedJson['gmaxSort'], 'dex');
      expect(renamedJson['regionalSort'], 'origin');
      expect(renamedJson['caughtIds'], ['25_m']);
      expect(renamedJson['shinyIds'], ['25_m']);
      expect(renamedJson['alphaIds'], ['25_m']);
      expect((renamedJson['customBoxes'] as List).first['title'], 'Main Box');

      // Verify showDex returns caughtCount & shinyCount consistently
      final (cShow, outShow, _) = await runCli(['dex', 'show', 'dex_meta_keep', '--json']);
      expect(cShow, 0);
      final showJson = jsonDecode(outShow) as Map<String, dynamic>;
      expect(showJson['caughtCount'], 1);
      expect(showJson['shinyCount'], 1);

      // Verify calc catch matches CoreCalculators
      final (cCalc, outCalc, _) = await runCli([
        'calc',
        'catch',
        '-p',
        '25',
        '--ball',
        'quick',
        '--status',
        'sleep',
        '--hp',
        '50',
        '--json',
      ]);
      expect(cCalc, 0);
      final calcJson = jsonDecode(outCalc) as Map<String, dynamic>;
      expect(calcJson['catchChancePercent'], 100.0);

      // Nested UsageException inside shell preserves exit code 64 and prints clean usage (no "Error:" prefix)
      final shellErr = StringBuffer();
      final shellOut2 = StringBuffer();
      await runPkScopeCli(
        ['--db-dir', tempDir.path, '--offline', 'shell'],
        out: shellOut2,
        err: shellErr,
        inputLines: Stream<String>.fromIterable([
          'dex show',
          'quit',
        ]),
      );
      expect(shellErr.toString(), contains('Usage:'));
      expect(shellErr.toString(), isNot(contains('Error: UsageException')));

      final nestedCtx = await createCliContextForTesting(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        out: StringBuffer(),
        err: StringBuffer(),
      );
      expect(await nestedCtx.dispatchNested(['dex', 'show']), 64);
    });

    test('resolveSiblingBinary resolves parent GUI binary from bin/, supports PKSCOPE_BIN_DIR, and prevents self-launch', () {
      final rootDir = Directory.systemTemp.createTempSync('pokevault_sibling_test_');
      addTearDown(() => rootDir.deleteSync(recursive: true));

      final binDir = Directory(p.join(rootDir.path, 'bin'))..createSync(recursive: true);
      final guiWin = File(p.join(rootDir.path, AppIdentity.guiWindowsExe))..writeAsStringSync('');
      final guiLinux = File(p.join(rootDir.path, AppIdentity.guiLinuxBin))..writeAsStringSync('');
      final cliWin = File(p.join(binDir.path, '${AppIdentity.cliCommand}.exe'))..writeAsStringSync('');
      final cliLinux = File(p.join(binDir.path, AppIdentity.cliCommand))..writeAsStringSync('');
      final tuiWin = File(p.join(binDir.path, '${AppIdentity.tuiCommand}.exe'))..writeAsStringSync('');

      // Windows release bundle: CLI in <root>/bin/pokevault.exe finds <root>/PokeVault.exe
      final resolvedGuiWin = resolveSiblingBinary(
        AppIdentity.guiWindowsExe,
        resolvedExecutable: cliWin.path,
        searchParentWhenInBin: true,
        caseInsensitiveFs: true,
      );
      expect(resolvedGuiWin?.path, equals(guiWin.path));

      // Linux release bundle: CLI in <root>/bin/pokevault finds <root>/PokeVault
      final resolvedGuiLinux = resolveSiblingBinary(
        AppIdentity.guiLinuxBin,
        resolvedExecutable: cliLinux.path,
        searchParentWhenInBin: true,
        caseInsensitiveFs: false,
      );
      expect(resolvedGuiLinux?.path, equals(guiLinux.path));

      // POKEVAULT_BIN_DIR pointing to <root>/bin also resolves parent GUI binary
      final resolvedViaEnv = resolveSiblingBinary(
        AppIdentity.guiWindowsExe,
        envBinDir: binDir.path,
        resolvedExecutable: p.join(rootDir.path, 'other', 'dart.exe'),
        searchParentWhenInBin: true,
        caseInsensitiveFs: true,
      );
      expect(resolvedViaEnv?.path, equals(guiWin.path));

      // Self-launch guard: never return resolvedExecutable itself (including case-insensitive Windows match)
      final isolatedDir = Directory(p.join(rootDir.path, 'isolated', 'bin'))..createSync(recursive: true);
      final isolatedCli = File(p.join(isolatedDir.path, 'pkscope.exe'))..writeAsStringSync('');
      expect(
        resolveSiblingBinary(
          'pkscope.exe',
          resolvedExecutable: isolatedCli.path,
          searchParentWhenInBin: true,
          caseInsensitiveFs: true,
        ),
        isNull,
      );
      expect(
        resolveSiblingBinary(
          'PKScope.exe',
          resolvedExecutable: isolatedCli.path,
          searchParentWhenInBin: true,
          caseInsensitiveFs: true,
        ),
        isNull,
      );
      expect(
        resolveSiblingBinary(
          AppIdentity.guiWindowsExe,
          envBinDir: isolatedDir.path,
          resolvedExecutable: p.join(rootDir.path, 'other', 'dart.exe'),
          searchParentWhenInBin: true,
          caseInsensitiveFs: true,
        ),
        isNull,
      );

      // TUI sibling remains resolved inside bin/ when searchParentWhenInBin is false
      final resolvedTui = resolveSiblingBinary(
        '${AppIdentity.tuiCommand}.exe',
        resolvedExecutable: cliWin.path,
        searchParentWhenInBin: false,
        caseInsensitiveFs: true,
      );
      expect(resolvedTui?.path, equals(tuiWin.path));
    });
  });
}
