import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pokevault_cli/pokevault_cli.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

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
    final code = await runPokeVaultCli(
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

      final code = await runPokeVaultCli(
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
}
