import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pokevault_core/pokevault_core.dart';
import 'package:pokevault_tui/pokevault_tui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();

  group('InputParser (Keyboard & SGR Mouse)', () {
    test('parses arrow keys, vim keys, Enter, Tab, Space, Ctrl+C, and SGR mouse events', () {
      final parser = InputParser();

      expect(parser.parseBytes([27, 91, 65]), [const TuiInputEvent.key(TuiKey.up)]);
      expect(parser.parseBytes([27, 91, 66]), [const TuiInputEvent.key(TuiKey.down)]);
      expect(parser.parseBytes([27, 91, 67]), [const TuiInputEvent.key(TuiKey.right)]);
      expect(parser.parseBytes([27, 91, 68]), [const TuiInputEvent.key(TuiKey.left)]);
      // SS3 sequences (Windows cmd.exe / application cursor mode)
      expect(parser.parseBytes([27, 79, 65]), [const TuiInputEvent.key(TuiKey.up)]);
      expect(parser.parseBytes([27, 79, 66]), [const TuiInputEvent.key(TuiKey.down)]);
      expect(parser.parseBytes([27, 79, 67]), [const TuiInputEvent.key(TuiKey.right)]);
      expect(parser.parseBytes([27, 79, 68]), [const TuiInputEvent.key(TuiKey.left)]);
      // Windows raw console scan codes (0xE0 / 0x00 + scan code)
      expect(parser.parseBytes([0xE0, 72]), [const TuiInputEvent.key(TuiKey.up)]);
      expect(parser.parseBytes([0xE0, 80]), [const TuiInputEvent.key(TuiKey.down)]);
      expect(parser.parseBytes([0x00, 75]), [const TuiInputEvent.key(TuiKey.left)]);
      expect(parser.parseBytes([0x00, 77]), [const TuiInputEvent.key(TuiKey.right)]);
      expect(parser.parseBytes([9]), [const TuiInputEvent.key(TuiKey.tab)]);
      expect(parser.parseBytes([13]), [const TuiInputEvent.key(TuiKey.enter)]);
      expect(parser.parseBytes([3]), [const TuiInputEvent.key(TuiKey.ctrlC)]);
      expect(parser.parseBytes(utf8.encode(' ')), [const TuiInputEvent.char(' ')]);
      expect(parser.parseBytes(utf8.encode('s')), [const TuiInputEvent.char('s')]);

      // SGR mouse left click at col=15, row=8 (1-based on wire -> 14, 7 zero-based)
      final mouseClick = parser.parseBytes(utf8.encode('\x1b[<0;15;8M'));
      expect(mouseClick, hasLength(1));
      expect(mouseClick.first.mouseAction, TuiMouseAction.leftDown);
      expect(mouseClick.first.x, 14);
      expect(mouseClick.first.y, 7);

      // SGR mouse wheel down (button 65)
      final wheel = parser.parseBytes(utf8.encode('\x1b[<65;10;5M'));
      expect(wheel.first.mouseAction, TuiMouseAction.wheelDown);
    });
  });

  group('TuiLiveSync & Headless TuiApp', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pokevault_tui_test_');
      final db = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'pokedex.sqlite'),
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 1,
          onCreate: (db, version) async {
            await db.execute('CREATE TABLE pokemon (id INTEGER PRIMARY KEY, name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT, name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT, has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER, evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER, catch_rate_tags TEXT);');
            await db.execute('CREATE TABLE forms (pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT);');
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
          },
        ),
      );
      await db.close();
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('detects external SQLite WAL writes via PRAGMA data_version polling', () async {
      final sync = TuiLiveSync(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        pollInterval: const Duration(milliseconds: 50),
      );
      await sync.start();
      addTearDown(sync.dispose);

      final changeCompleter = Completer<void>();
      final sub = sync.changes.listen((_) {
        if (!changeCompleter.isCompleted) changeCompleter.complete();
      });
      addTearDown(sub.cancel);

      // Simulate external CLI process modifying user_data.sqlite
      final dbExt = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'user_data.sqlite'),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await dbExt.rawQuery('PRAGMA busy_timeout = 5000;');
      await dbExt.insert('folders', {
        'id': 'f_cli',
        'title': 'From CLI',
        'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        'deleted_at': 0,
      });
      await dbExt.close();

      await changeCompleter.future.timeout(const Duration(seconds: 3));
    });

    test('headless TuiApp renders all 5 tabs, switches styles & languages at runtime, and toggles caught/shiny', () async {
      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 100,
        height: 30,
      );
      await app.initialize();
      addTearDown(app.dispose);

      // Create a dex and a shiny hunt directly so tabs have rich state
      await app.createQuickDex('Kanto Test');
      await app.createQuickHunt(25);

      // Render Tab 0 (Pokédex) in Box & List views
      final boxFrame = app.renderFrameText();
      expect(boxFrame, contains('Kanto Test'));
      app.handleInput(const TuiInputEvent.char('v')); // Toggle List View
      app.handleInput(const TuiInputEvent.char(' ')); // Toggle caught
      app.handleInput(const TuiInputEvent.char('s')); // Toggle shiny
      expect(app.activeDex?.caughtIds, isNotEmpty);
      expect(app.activeDex?.shinyIds, isNotEmpty);

      // Switch tabs 1..4 and verify zero exceptions and expected sections
      app.handleInput(const TuiInputEvent.char('2')); // Home
      expect(app.renderFrameText(), contains('Kanto Test'));

      // Verify collapsible folder/dex tree & body mouse clicks
      await app.seedFolderAndTreeForTest('Kalos', 'kanto_child');
      app.handleInput(const TuiInputEvent.char('2')); // Home
      final treeFrame = app.renderFrameText();
      expect(treeFrame, contains('Kalos'));
      expect(treeFrame, isNot(contains('📁'))); // No emoji tofu in cmd.exe
      expect(treeFrame, contains('Kanto Test'));
      // Collapse folder with Enter / Left on row 0
      app.handleInput(const TuiInputEvent.key(TuiKey.left));
      final collapsedFrame = app.renderFrameText();
      expect(collapsedFrame, contains('Kalos'));
      expect(collapsedFrame, isNot(contains('Kanto Test')));
      // Expand again with Right
      app.handleInput(const TuiInputEvent.key(TuiKey.right));
      expect(app.renderFrameText(), contains('Kanto Test'));

      // Mouse click on Tab 3 ([3] Shiny Hunt) in header row y=1
      app.handleInput(const TuiInputEvent.mouse(mouseAction: TuiMouseAction.leftDown, x: 34, y: 1));
      app.handleInput(const TuiInputEvent.char('+')); // +1 encounter
      expect(app.renderFrameText(), contains('Pikachu'));

      app.handleInput(const TuiInputEvent.char('4')); // Tools & Guides
      expect(app.renderFrameText(), contains('Tools & Guides'));

      app.handleInput(const TuiInputEvent.char('5')); // Settings
      final deSettings = app.renderFrameText();
      expect(deSettings, contains('Einstellungen'));

      // Switch style & language at runtime
      app.cycleStyle();
      expect(app.config.tuiStyle, TuiStyle.purist);
      app.cycleUiLanguage();
      expect(app.config.uiLanguage, isNot('de'));
      final nextSettings = app.renderFrameText();
      expect(nextSettings, contains('Settings'));
    });
  });
}
