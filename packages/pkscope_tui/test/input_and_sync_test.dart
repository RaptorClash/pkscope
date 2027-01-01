import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:pkscope_tui/pkscope_tui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();

  group('InputParser (Keyboard & SGR Mouse)', () {
    test('parses arrow keys, vim keys, Enter, Tab, Space, Ctrl+C, and SGR mouse events', () {
      final parser = InputParser(enableWindowsScanCodes: true);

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

      // SGR press + release in one chunk emits only leftDown press
      final pressRelease = parser.parseBytes(utf8.encode('\x1b[<0;15;8M\x1b[<0;15;8m'));
      expect(pressRelease, hasLength(1));
      expect(pressRelease.first.mouseAction, TuiMouseAction.leftDown);
      expect(pressRelease.first.x, 14);
      expect(pressRelease.first.y, 7);

      // SGR left click with Ctrl modifier bit (16) and wheel with Shift modifier bit (4)
      final modClick = parser.parseBytes(utf8.encode('\x1b[<16;5;3M'));
      expect(modClick, hasLength(1));
      expect(modClick.first.mouseAction, TuiMouseAction.leftDown);
      expect(modClick.first.x, 4);
      expect(modClick.first.y, 2);

      final modWheel = parser.parseBytes(utf8.encode('\x1b[<68;5;3M'));
      expect(modWheel, hasLength(1));
      expect(modWheel.first.mouseAction, TuiMouseAction.wheelUp);

      // Shift+Tab, Home, End, Delete, modified xterm CSI arrows
      expect(parser.parseBytes(utf8.encode('\x1b[Z')), [const TuiInputEvent.key(TuiKey.shiftTab)]);
      expect(parser.parseBytes(utf8.encode('\x1b[H')), [const TuiInputEvent.key(TuiKey.home)]);
      expect(parser.parseBytes(utf8.encode('\x1b[F')), [const TuiInputEvent.key(TuiKey.end)]);
      expect(parser.parseBytes(utf8.encode('\x1b[3~')), [const TuiInputEvent.key(TuiKey.delete)]);
      expect(parser.parseBytes(utf8.encode('\x1b[1;5A')), [const TuiInputEvent.key(TuiKey.up)]);
      expect(parser.parseBytes([0xE0, 71]), [const TuiInputEvent.key(TuiKey.home)]);
      expect(parser.parseBytes([0xE0, 79]), [const TuiInputEvent.key(TuiKey.end)]);
      expect(parser.parseBytes([0xE0, 83]), [const TuiInputEvent.key(TuiKey.delete)]);

      // Fragmented escape sequence across multiple chunks does not emit spurious Escape
      expect(parser.parseBytes([27]), isEmpty);
      expect(parser.parseBytes([91]), isEmpty);
      expect(parser.parseBytes([65]), [const TuiInputEvent.key(TuiKey.up)]);

      // Standalone Escape flushes cleanly
      expect(parser.parseBytes([27]), isEmpty);
      expect(parser.hasPending, isTrue);
      expect(parser.flushPending(), [const TuiInputEvent.key(TuiKey.escape)]);
    });

    test('buffers chunk-split 2/3/4-byte UTF-8 and guards 0xE0 scan codes (#139)', () {
      final posix = InputParser(enableWindowsScanCodes: false);
      final win = InputParser(enableWindowsScanCodes: true);

      // 2-byte UTF-8: 'ä' = [0xC3, 0xA4], 'é' = [0xC3, 0xA9]
      expect(posix.parseBytes([0xC3]), isEmpty);
      expect(posix.parseBytes([0xA4]), [const TuiInputEvent.char('ä')]);
      expect(win.parseBytes([0xC3]), isEmpty);
      expect(win.parseBytes([0xA9]), [const TuiInputEvent.char('é')]);

      // 3-byte UTF-8: '★' = [0xE2, 0x98, 0x85]
      expect(posix.parseBytes([0xE2]), isEmpty);
      expect(posix.parseBytes([0x98]), isEmpty);
      expect(posix.parseBytes([0x85]), [const TuiInputEvent.char('★')]);

      // 3-byte UTF-8 starting with 0xE0: 'अ' = [0xE0, 0xA4, 0x85]
      expect(posix.parseBytes([0xE0]), isEmpty);
      expect(posix.parseBytes([0xA4]), isEmpty);
      expect(posix.parseBytes([0x85]), [const TuiInputEvent.char('अ')]);

      expect(win.parseBytes([0xE0]), isEmpty);
      expect(win.parseBytes([0xA4]), isEmpty);
      expect(win.parseBytes([0x85]), [const TuiInputEvent.char('अ')]);

      // 4-byte UTF-8: '🎮' = [0xF0, 0x9F, 0x8E, 0xAE]
      expect(posix.parseBytes([0xF0, 0x9F]), isEmpty);
      expect(posix.parseBytes([0x8E]), isEmpty);
      expect(posix.parseBytes([0xAE]), [const TuiInputEvent.char('🎮')]);

      // Windows scan code [0xE0, 72] only maps to Up when enableWindowsScanCodes is true
      expect(win.parseBytes([0xE0, 72]), [const TuiInputEvent.key(TuiKey.up)]);
      expect(posix.parseBytes([0xE0, 72]), isNot([const TuiInputEvent.key(TuiKey.up)]));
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
      addTearDown(() => app.dispose());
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

    test('supports filters, Shift+Tab, modals, runtime mouse callback, and extreme sizes', () async {
      final mouseEvents = <bool>[];
      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 110,
        height: 34,
        onMouseModeChanged: mouseEvents.add,
      );
      await app.initialize();
      addTearDown(() => app.dispose());
      addTearDown(app.dispose);

      // Empty state across all tabs & extreme terminal sizes renders cleanly
      for (final (w, h) in [(40, 12), (60, 18), (120, 40), (200, 60)]) {
        app.resize(w, h);
        for (var tab = 0; tab < 5; tab++) {
          app.handleInput(TuiInputEvent.char('${tab + 1}'));
          expect(app.renderFrameText(), isNotEmpty);
        }
      }
      app.resize(110, 34);

      // Create Dex via Home modal ([n] -> type name -> Enter)
      app.handleInput(const TuiInputEvent.char('2')); // Home
      app.handleInput(const TuiInputEvent.char('n'));
      expect(app.renderFrameText(), contains('Neuen Pokédex erstellen'));
      for (final ch in 'Modal Kanto'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.dexes.any((d) => d.title == 'Modal Kanto'), isTrue);

      // Rename Dex via modal ([r])
      app.handleInput(const TuiInputEvent.char('r'));
      app.handleInput(const TuiInputEvent.char('!'));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.dexes.any((d) => d.title == 'Modal Kanto!'), isTrue);

      // Create Folder via modal ([f])
      app.handleInput(const TuiInputEvent.char('f'));
      for (final ch in 'Favs'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.renderFrameText(), contains('Favs'));

      // Pokédex tab: catch, alpha toggle, filter cycling, Shift+Tab
      app.handleInput(const TuiInputEvent.char('1'));
      app.handleInput(const TuiInputEvent.char(' ')); // catch #25
      app.handleInput(const TuiInputEvent.char('a')); // toggle alpha #25
      expect(app.activeDex?.alphaIds, contains('25'));
      app.handleInput(const TuiInputEvent.char('f')); // caught -> shows Pikachu
      expect(app.renderFrameText(), contains('Pikachu'));
      app.handleInput(const TuiInputEvent.char('f')); // missing -> Pikachu hidden
      expect(app.renderFrameText(), isNot(contains('#025')));
      app.handleInput(const TuiInputEvent.char('f')); // shiny
      app.handleInput(const TuiInputEvent.char('f')); // all

      // Shift+Tab cycles backwards (0 -> 5 Analytics -> 4 Settings)
      app.handleInput(const TuiInputEvent.key(TuiKey.shiftTab));
      expect(app.renderFrameText(), contains('Statistik'));

      // Help overlay (?) shows 1-6 and Analytics instead of 1-5
      app.handleInput(const TuiInputEvent.char('?'));
      final helpText = app.renderFrameText();
      expect(helpText, contains('1-6'));
      expect(helpText, contains('Analytics'));
      expect(helpText, isNot(contains('1-5')));
      app.handleInput(const TuiInputEvent.char('?'));

      app.handleInput(const TuiInputEvent.key(TuiKey.shiftTab));
      expect(app.renderFrameText(), contains('Einstellungen'));

      // Settings: Mouse toggle fires onMouseModeChanged, Pixel-Art cycles emblem->sprites->off
      app.handleInput(const TuiInputEvent.key(TuiKey.down)); // row 1: Mouse
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter)); // toggle back ON
      expect(mouseEvents, [false, true]);
      app.handleInput(const TuiInputEvent.key(TuiKey.down)); // row 2: Pixel-Art
      app.handleInput(const TuiInputEvent.key(TuiKey.enter)); // emblem -> sprites
      expect(app.config.tuiPixelArtMode, TuiPixelArtMode.sprites);
      app.handleInput(const TuiInputEvent.key(TuiKey.enter)); // sprites -> off
      expect(app.config.tuiPixelArtMode, TuiPixelArtMode.off);

      // Shiny Hunt modal ([n] on Tab 3) & Tools Pokémon Picker ([p] on Tab 4)
      app.handleInput(const TuiInputEvent.char('3'));
      app.handleInput(const TuiInputEvent.char('n'));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.hunts, isNotEmpty);

      app.handleInput(const TuiInputEvent.char('4'));
      app.handleInput(const TuiInputEvent.char('p'));
      expect(app.renderFrameText(), contains('Pikachu'));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      expect(app.renderFrameText(), contains('Catch Calculator'));

      // End-to-end parsed mouse click on Tab 3 ([3] Shiny Hunt) & Tab 5 ([5] Settings)
      final parser = InputParser();
      app.renderFrameText();
      for (final ev in parser.parseBytes(utf8.encode('\x1b[<0;30;2M\x1b[<0;30;2m'))) {
        app.handleInput(ev);
      }
      expect(app.renderFrameText(), contains('Shiny Hunt Counter'));

      // Arrow keys navigate Hunt actions/list and Shift+Tab moves back to Home (Tab 2)
      final beforeEnc = app.activeHunt!.currentEncounters;
      app.handleInput(const TuiInputEvent.char('+'));
      expect(app.activeHunt!.currentEncounters, beforeEnc + 1);
      for (final ev in parser.parseBytes(utf8.encode('\x1b[Z'))) {
        app.handleInput(ev);
      }
      expect(app.renderFrameText(), contains('Folders & Pokédexes'));
    });

    test('supports dex switcher, search reset, form flags modal, phase modal, and tools sub-modes', () async {
      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 110,
        height: 36,
      );
      await app.initialize();
      addTearDown(() => app.dispose());
      addTearDown(app.dispose);

      await app.createQuickDex('Alpha Dex');
      // Create second dex with Regional form flag via modal
      app.handleInput(const TuiInputEvent.char('2')); // Home
      app.handleInput(const TuiInputEvent.char('n')); // Create Dex modal
      for (final ch in 'Beta Dex'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.down)); // Region
      app.handleInput(const TuiInputEvent.key(TuiKey.down)); // Form flags
      app.handleInput(const TuiInputEvent.char(' ')); // Toggle Regional
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      final beta = app.dexes.firstWhere((d) => d.title == 'Beta Dex');
      expect(beta.includeRegional, isTrue);

      // Pokédex tab: < / > switches dexes, / search + Esc resets search
      app.handleInput(const TuiInputEvent.char('1'));
      final firstTitle = app.activeDex!.title;
      app.handleInput(const TuiInputEvent.char('>'));
      final secondTitle = app.activeDex!.title;
      expect(secondTitle, isNot(firstTitle));
      app.handleInput(const TuiInputEvent.char('<'));
      expect(app.activeDex?.title, firstTitle);

      app.handleInput(const TuiInputEvent.char('/'));
      for (final ch in 'pika'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      expect(app.renderFrameText(), contains('Search: "pika"'));
      app.handleInput(const TuiInputEvent.key(TuiKey.escape));
      expect(app.searchQuery, isEmpty);

      // Shiny Hunt: step size [s], pause/resume [P], phase modal [p]
      await app.createQuickHunt(25);
      app.handleInput(const TuiInputEvent.char('3'));
      app.handleInput(const TuiInputEvent.char('s'));
      expect(app.activeHunt?.incrementStep, 2);
      app.handleInput(const TuiInputEvent.char('P'));
      expect(app.activeHunt?.status, 'paused');
      app.handleInput(const TuiInputEvent.char('P'));
      expect(app.activeHunt?.status, 'active');

      app.handleInput(const TuiInputEvent.char('p')); // Open phase Pokémon picker modal
      expect(app.renderFrameText(), contains('Pikachu'));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.activeHunt?.phase, 2);
      expect(app.activeHunt?.phaseHistory.last.caughtPokemonName, 'Pikachu');

      // Tools tab: switch sub-modes (Catch -> Odds -> Breed) & wrapped guide summary
      app.handleInput(const TuiInputEvent.char('4'));
      expect(app.renderFrameText(), contains('Catch Calculator'));
      app.handleInput(const TuiInputEvent.char('m'));
      expect(app.renderFrameText(), contains('Shiny Odds'));
      app.handleInput(const TuiInputEvent.char('m'));
      expect(app.renderFrameText(), contains('Breeding Chain'));
    });

    test('createDex modal isolates Region input, guards narrow terminals, coalesces reloads, clears search on dex switch, shows empty search hint & next shiny step, and memoizes entries', () async {
      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 110,
        height: 36,
      );
      await app.initialize();
      addTearDown(() => app.dispose());
      addTearDown(app.dispose);

      // 1. createDex modal section 1 (Region) must NOT leak letters/backspace into inputText
      app.handleInput(const TuiInputEvent.char('2')); // Home
      app.handleInput(const TuiInputEvent.char('n')); // Open createDex modal
      for (final ch in 'MyDex'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.down)); // Focus Region (section 1)
      app.handleInput(const TuiInputEvent.char('a'));
      app.handleInput(const TuiInputEvent.char('s'));
      app.handleInput(const TuiInputEvent.key(TuiKey.backspace));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.dexes.any((d) => d.title == 'MyDex'), isTrue);

      // 2. Narrow terminal (25x8) renders graceful notice without throwing
      app.resize(25, 8);
      final narrowFrame = app.renderFrameText();
      expect(narrowFrame, contains('Terminal too small'));
      app.resize(110, 36);

      // 3. Concurrent reloadData() calls coalesce safely
      await Future.wait([
        app.reloadData(redraw: false),
        app.reloadData(redraw: false),
        app.reloadData(redraw: false),
      ]);
      expect(app.dexes, isNotEmpty);

      // 4. Switching Dex (< / >) clears searchQuery & resets slot index; empty search shows Esc hint
      await app.createQuickDex('Second Dex');
      app.handleInput(const TuiInputEvent.char('1'));
      app.handleInput(const TuiInputEvent.char('/'));
      for (final ch in 'zzznomatch'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      final emptySearchFrame = app.renderFrameText();
      expect(emptySearchFrame, contains('Esc'));

      app.handleInput(const TuiInputEvent.char('>'));
      expect(app.searchQuery, isEmpty);

      // 5. Memoized filtered entries return identical list until invalidated
      final firstEntries = app.activeFilteredEntries;
      final secondEntries = app.activeFilteredEntries;
      expect(identical(firstEntries, secondEntries), isTrue);
      app.handleInput(const TuiInputEvent.char('f')); // Change filter
      final filteredAfter = app.activeFilteredEntries;
      expect(identical(firstEntries, filteredAfter), isFalse);
      app.handleInput(const TuiInputEvent.char('f'));
      app.handleInput(const TuiInputEvent.char('f'));
      app.handleInput(const TuiInputEvent.char('f'));

      // 6. ShinyView displays next step cycle value on [s] badge
      await app.createQuickHunt(25);
      app.handleInput(const TuiInputEvent.char('3'));
      final shinyFrame = app.renderFrameText();
      expect(shinyFrame, contains('+1->+2'));
    });

    test('supports g jump-to-ID/box modal, 13-language UI rendering, and live-sync status toast', () async {
      // Seed #132 Ditto so Dex has multiple entries (#25, #132)
      final pdb = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'pokedex.sqlite'),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await pdb.insert('pokemon', {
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
      await pdb.close();

      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 110,
        height: 36,
      );
      await app.initialize();
      addTearDown(() => app.dispose());
      addTearDown(app.dispose);

      await app.createQuickDex('Jump Dex');
      app.handleInput(const TuiInputEvent.char('1'));
      expect(app.selectedSlotIndex, 0);

      // Jump to #132 via [g]
      app.handleInput(const TuiInputEvent.char('g'));
      expect(app.renderFrameText(), contains('Springe zu'));
      for (final ch in '#132'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      expect(app.selectedSlotIndex, 1);

      // Jump back to box 1 via [g] -> "b1"
      app.handleInput(const TuiInputEvent.char('g'));
      for (final ch in 'b1'.split('')) {
        app.handleInput(TuiInputEvent.char(ch));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      expect(app.selectedSlotIndex, 0);

      // 13-language rendering (Japanese)
      app.config.uiLanguage = 'ja';
      app.handleInput(const TuiInputEvent.char('5'));
      expect(app.renderFrameText(), contains('設定'));

      // Live-sync mode transition toast
      app.notifyLiveSyncTransition(true);
      expect(app.statusMessage, CoreI18n.tr('ja', 'toast_live_connected'));
      app.notifyLiveSyncTransition(false);
      expect(app.statusMessage, CoreI18n.tr('ja', 'toast_direct_mode'));
    });

    test('TuiLiveSync reconnects cleanly across WebSocket drop and server restart', () async {
      final store = ServerSessionStore(databaseDirectory: tempDir.path);
      final received = <ApiEvent>[];
      final reconnected = Completer<void>();

      Future<HttpServer> startWsServer(String token, String eventId, {bool second = false}) async {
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
            if (second && !reconnected.isCompleted) {
              reconnected.complete();
            }
            ws.add(
              ApiEvent(
                type: ApiEventType.dexUpdated,
                timestamp: DateTime.now().toUtc(),
                payload: {'dexId': eventId},
              ).toJsonString(),
            );
            if (!second) {
              await Future<void>.delayed(const Duration(milliseconds: 30));
              await ws.close();
            }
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

      final srv1 = await startWsServer('tui_tok_1', 'first_dex');
      final sync = TuiLiveSync(
        databaseDirectory: tempDir.path,
        pollInterval: const Duration(milliseconds: 5000),
      );
      addTearDown(sync.dispose);

      final sub = sync.changes.listen(received.add);
      addTearDown(sub.cancel);

      await sync.start();
      expect(sync.isLiveGuiConnected, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(received.any((e) => e.payload['dexId'] == 'first_dex'), isTrue);
      await srv1.close(force: true);

      final srv2 = await startWsServer('tui_tok_2', 'second_dex', second: true);
      addTearDown(() => srv2.close(force: true));

      await reconnected.future.timeout(const Duration(seconds: 4));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(received.any((e) => e.payload['dexId'] == 'second_dex'), isTrue);
    });

    test('TuiLiveSync falls back to SQLite WAL after GUI server shutdown and detects writes (#139)', () async {
      final store = ServerSessionStore(databaseDirectory: tempDir.path);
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
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await ws.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      await store.writeSession(
        ServerSessionInfo(
          host: '127.0.0.1',
          port: server.port,
          token: 'fallback_tok',
          pid: pid,
          startedAt: DateTime.now().toUtc(),
        ),
      );

      final sync = TuiLiveSync(
        databaseDirectory: tempDir.path,
        pollInterval: const Duration(milliseconds: 50),
        maxReconnectAttempts: 2,
      );
      addTearDown(sync.dispose);

      await sync.start();
      expect(sync.isLiveGuiConnected, isTrue);

      // Simulate GUI exit: close server and keep it down.
      await server.close(force: true);

      // Wait for fallback to Direct SQLite WAL (Windows refused loopback takes ~2s per attempt).
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (sync.isLiveGuiConnected && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(sync.isLiveGuiConnected, isFalse);

      // Give unawaited(_startSqliteWatcher()) a moment to open user_data.sqlite and capture baseline data_version.
      await Future<void>.delayed(const Duration(milliseconds: 250));

      // Verify SQLite WAL polling is active and picks up external writes from a separate connection.
      final changeSeen = Completer<void>();
      final sub = sync.changes.listen((_) {
        if (!changeSeen.isCompleted) changeSeen.complete();
      });
      addTearDown(sub.cancel);

      final dbExt = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'user_data.sqlite'),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await dbExt.rawQuery('PRAGMA busy_timeout = 5000;');
      await dbExt.insert('folders', {
        'id': 'folder_wal_fb',
        'title': 'WAL Fallback',
        'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        'deleted_at': 0,
      });
      await dbExt.close();
      await changeSeen.future.timeout(const Duration(seconds: 3));
      expect(changeSeen.isCompleted, isTrue);
    });

    test('TuiApp._recordPhase shows incremented phase returned by live API (#139)', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        final key = '${req.method} ${req.uri.path}';
        req.response.headers.contentType = ContentType.json;
        if (key == 'GET /api/status') {
          req.response.write('{"ok":true}');
        } else if (key == 'GET /api/dexes') {
          req.response.write('{"dexes":[]}');
        } else if (key == 'GET /api/folders') {
          req.response.write('{"folders":[],"structure":{"root":[]}}');
        } else if (key == 'GET /api/shiny/hunts') {
          req.response.write(jsonEncode({
            'hunts': [
              {
                'id': 'hunt_live_phase',
                'title': 'Live Pikachu',
                'pokemon_id': 25,
                'pokemon_name': 'Pikachu',
                'game': 'Emerald',
                'generation': 3.0,
                'method': 'Soft Reset',
                'base_odds': 8192.0,
                'current_encounters': 42,
                'increment_step': 1,
                'phase': 1,
                'status': 'active',
                'created_at': DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
                'updated_at': DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
              },
            ],
          }));
        } else if (key == 'POST /api/shiny/phase') {
          req.response.write(jsonEncode({
            'id': 'hunt_live_phase',
            'phase': 2,
            'current_encounters': 0,
          }));
        } else if (req.uri.path == '/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
          await WebSocketTransformer.upgrade(req);
          return;
        } else {
          req.response.statusCode = 404;
          req.response.write('{}');
        }
        await req.response.close();
      });

      final app = TuiApp(
        databaseDirectory: tempDir.path,
        overrideApiUri: Uri.parse('http://127.0.0.1:${server.port}'),
        overrideToken: 'phase_tok',
        width: 100,
        height: 30,
      );
      await app.initialize();
      addTearDown(app.dispose);

      expect(app.isLiveConnected, isTrue);
      app.handleInput(const TuiInputEvent.char('3')); // Shiny tab
      app.handleInput(const TuiInputEvent.char('p')); // Open logPhaseShiny modal
      app.handleInput(const TuiInputEvent.key(TuiKey.enter)); // Confirm phase
      await app.flushPendingWrites();

      expect(app.statusMessage, contains('Phase 2'));
    });

    test('Settings Pokédex-DB action reports staged/locked when reloadAppDatabase defers swap', () async {
      final rawBytes = await File(p.join(tempDir.path, 'pokedex.sqlite')).readAsBytes();
      final gzBytes = gzip.encode(rawBytes);
      final shaRaw = _sha256Hex(rawBytes);
      final shaGz = _sha256Hex(gzBytes);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        if (req.uri.path == '/manifest.json') {
          req.response.statusCode = 200;
          req.response.write(
            jsonEncode({
              'manifest_version': 1,
              'schema_version': 1,
              'latest_version': '2026.12.15',
              'checked_at': '2026-12-15T00:00:00Z',
              'versions': [
                {
                  'version': '2026.12.15',
                  'published_at': '2026-12-15T00:00:00Z',
                  'schema_version': 1,
                  'asset_name': 'pokedex-2026.12.15.sqlite.gz',
                  'download_url':
                      'http://127.0.0.1:${server.port}/pokedex-2026.12.15.sqlite.gz',
                  'sha256_gzip': shaGz,
                  'sha256_sqlite': shaRaw,
                  'content_hash': 'h_tui',
                  'size_bytes_gzip': gzBytes.length,
                  'size_bytes_sqlite': rawBytes.length,
                  'diff_summary': 'Test update',
                },
              ],
            }),
          );
        } else if (req.uri.path == '/pokedex-2026.12.15.sqlite.gz') {
          req.response.statusCode = 200;
          req.response.add(gzBytes);
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 100,
        height: 30,
        dbManifestUrlOverride: 'http://127.0.0.1:${server.port}/manifest.json',
      );
      await app.initialize();
      addTearDown(() => app.dispose());
      addTearDown(() async {
        CoreDatabaseService.applyPendingOverride = null;
        await app.dispose();
      });

      CoreDatabaseService.applyPendingOverride = (_) async {
        throw const FileSystemException('Simulated Windows file lock');
      };

      app.handleInput(const TuiInputEvent.char('5')); // Settings tab
      for (var i = 0; i < 6; i++) {
        app.handleInput(const TuiInputEvent.char('j')); // Select row 6 (Pokédex-DB)
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();

      expect(app.statusMessage.toLowerCase(), contains('staged'));
      expect(app.statusMessage.toLowerCase(), contains('locked'));
      expect(app.statusMessage.toLowerCase(), isNot(contains('updated to')));
    });

    test('TUI guards Settings rows 5/6 from Left/Right keys, serializes DB updates, applies pre-staged .pending, and skips render after dispose', () async {
      final rawV1 = await File(p.join(tempDir.path, 'pokedex.sqlite')).readAsBytes();
      final gzV1 = gzip.encode(rawV1);
      final shaRaw = _sha256Hex(rawV1);
      final shaGz = _sha256Hex(gzV1);

      var manifestRequests = 0;
      final allowManifest = Completer<void>();
      final manifestRequested = Completer<void>();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        if (req.uri.path == '/manifest.json') {
          manifestRequests++;
          if (!manifestRequested.isCompleted) {
            manifestRequested.complete();
          }
          await allowManifest.future;
          req.response.statusCode = 200;
          req.response.write(
            jsonEncode({
              'manifest_version': 1,
              'schema_version': 1,
              'latest_version': '2026.12.20',
              'checked_at': '2026-12-20T00:00:00Z',
              'versions': [
                {
                  'version': '2026.12.20',
                  'published_at': '2026-12-20T00:00:00Z',
                  'schema_version': 1,
                  'asset_name': 'pokedex-2026.12.20.sqlite.gz',
                  'download_url':
                      'http://127.0.0.1:${server.port}/pokedex-2026.12.20.sqlite.gz',
                  'sha256_gzip': shaGz,
                  'sha256_sqlite': shaRaw,
                  'content_hash': 'h_tui_2',
                  'size_bytes_gzip': gzV1.length,
                  'size_bytes_sqlite': rawV1.length,
                  'diff_summary': 'Test update',
                },
              ],
            }),
          );
        } else if (req.uri.path == '/pokedex-2026.12.20.sqlite.gz') {
          req.response.statusCode = 200;
          req.response.add(gzV1);
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      var isDisposed = false;
      var renderedAfterDispose = false;
      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 100,
        height: 30,
        dbManifestUrlOverride: 'http://127.0.0.1:${server.port}/manifest.json',
        onAnsiFrame: (_) {
          if (isDisposed) renderedAfterDispose = true;
        },
      );
      await app.initialize();
      addTearDown(() => app.dispose());

      app.handleInput(const TuiInputEvent.char('5')); // Settings tab
      for (var i = 0; i < 6; i++) {
        app.handleInput(const TuiInputEvent.char('j')); // Select row 6 (Pokédex-DB)
      }

      // 1. Left/Right arrows must NOT trigger DB update on row 6
      app.handleInput(const TuiInputEvent.key(TuiKey.right));
      app.handleInput(const TuiInputEvent.key(TuiKey.left));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(manifestRequests, 0);

      // 2. Pre-stage 2026.12.20 as .pending -> Enter must apply it instead of reporting "up to date"
      await File(p.join(tempDir.path, 'pokedex.sqlite.pending')).writeAsBytes(rawV1);
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: 'bundled',
          pendingVersion: '2026.12.20',
          pendingSchemaVersion: 1,
        ),
      );
      svc.dispose();

      allowManifest.complete();
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.statusMessage.toLowerCase(), contains('2026.12.20'));
      expect(app.statusMessage.toLowerCase(), isNot(contains('up to date')));
      expect(File(p.join(tempDir.path, 'pokedex.sqlite.pending')).existsSync(), isFalse);

      // 3. Disposing while update is in flight must not render after dispose
      // and concurrent presses must not launch duplicate requests
      final app2 = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 100,
        height: 30,
        dbManifestUrlOverride: 'http://127.0.0.1:${server.port}/manifest.json',
        onAnsiFrame: (_) {
          if (isDisposed) renderedAfterDispose = true;
        },
      );
      await app2.initialize();
      await app.dispose();

      // Re-use a fresh completer to hold manifest request open
      final server2 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server2.close(force: true));
      var reqs2 = 0;
      final req2Started = Completer<void>();
      final req2Finish = Completer<void>();
      server2.listen((req) async {
        reqs2++;
        if (!req2Started.isCompleted) req2Started.complete();
        await req2Finish.future;
        req.response.statusCode = 500;
        await req.response.close();
      });

      final app3 = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 100,
        height: 30,
        dbManifestUrlOverride: 'http://127.0.0.1:${server2.port}/manifest.json',
        onAnsiFrame: (_) {
          if (isDisposed) renderedAfterDispose = true;
        },
      );
      await app3.initialize();
      await app2.dispose();

      app3.handleInput(const TuiInputEvent.char('5'));
      for (var i = 0; i < 6; i++) {
        app3.handleInput(const TuiInputEvent.char('j'));
      }
      app3.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await req2Started.future;
      // Second Enter while in flight must be ignored
      app3.handleInput(const TuiInputEvent.key(TuiKey.enter));
      expect(reqs2, 1);

      isDisposed = true;
      final disposeFuture = app3.dispose();
      req2Finish.complete();
      await disposeFuture;
      expect(renderedAfterDispose, isFalse);
    });

    test('TUI ignores stale older/incompatible .pending on Enter and awaits concurrent reloadData cleanly', () async {
      final rawV1 = await File(p.join(tempDir.path, 'pokedex.sqlite')).readAsBytes();
      final gzV1 = gzip.encode(rawV1);
      final shaRaw = _sha256Hex(rawV1);
      final shaGz = _sha256Hex(gzV1);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        if (req.uri.path == '/manifest.json') {
          req.response.statusCode = 200;
          req.response.write(
            jsonEncode({
              'manifest_version': 1,
              'schema_version': 1,
              'latest_version': '2026.12.20',
              'checked_at': '2026-12-20T00:00:00Z',
              'versions': [
                {
                  'version': '2026.12.20',
                  'published_at': '2026-12-20T00:00:00Z',
                  'schema_version': 1,
                  'asset_name': 'pokedex-2026.12.20.sqlite.gz',
                  'download_url':
                      'http://127.0.0.1:${server.port}/pokedex-2026.12.20.sqlite.gz',
                  'sha256_gzip': shaGz,
                  'sha256_sqlite': shaRaw,
                  'content_hash': 'h_tui_3',
                  'size_bytes_gzip': gzV1.length,
                  'size_bytes_sqlite': rawV1.length,
                },
              ],
            }),
          );
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 100,
        height: 30,
        dbManifestUrlOverride: 'http://127.0.0.1:${server.port}/manifest.json',
      );
      await app.initialize();
      addTearDown(() => app.dispose());

      // Stale older .pending when active DB is already latest (2026.12.20) must NOT downgrade
      await File(p.join(tempDir.path, 'pokedex.sqlite.pending')).writeAsBytes(rawV1);
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await svc.saveLocalState(
        DbUpdateLocalState(
          activeVersion: '2026.12.20',
          activeSha256: shaRaw,
          pendingVersion: '2026.11.01',
          pendingSchemaVersion: 1,
        ),
      );
      svc.dispose();

      app.handleInput(const TuiInputEvent.char('5'));
      for (var i = 0; i < 6; i++) {
        app.handleInput(const TuiInputEvent.char('j'));
      }
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();
      expect(app.statusMessage.toLowerCase(), contains('up to date'));
      expect(app.statusMessage.toLowerCase(), isNot(contains('2026.11.01')));

      // Concurrent reloadData calls wait until queued reload finishes
      final f1 = app.reloadData(redraw: false);
      final f2 = app.reloadData(redraw: false);
      final results = await Future.wait([f1, f2]);
      expect(results, [isTrue, isTrue]);
    });

    test('offline rename preserves specialGames and event metadata in SQLite', () async {
      final seedDb = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await seedDb.userDexDao.saveUserDex(
        UserDex(
          id: 'td_rename',
          title: 'Trades',
          region: 'trades_dex',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          includeEvents: true,
          eventRegions: const ['EU'],
          eventCategories: const ['MAIN_GEN9'],
          eventTypes: const ['WIFI'],
          eventViewMode: 'by_pokemon',
          specialGames: const ['rby', 'sv'],
          isShinyDex: false,
        ),
      );
      await seedDb.close();

      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        width: 110,
        height: 34,
      );
      await app.initialize();
      addTearDown(() => app.dispose());

      app.handleInput(const TuiInputEvent.char('2')); // Home
      app.handleInput(const TuiInputEvent.char('r')); // Rename modal
      app.handleInput(const TuiInputEvent.char('!'));
      app.handleInput(const TuiInputEvent.key(TuiKey.enter));
      await app.flushPendingWrites();

      final verifyDb = CoreDatabaseService(
        databaseDirectory: tempDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      final persisted = (await verifyDb.userDexDao.getAllUserDexes())
          .firstWhere((d) => d.id == 'td_rename');
      await verifyDb.close();

      expect(persisted.title, 'Trades!');
      expect(persisted.specialGames, const ['rby', 'sv']);
      expect(persisted.includeEvents, isTrue);
      expect(persisted.eventRegions, const ['EU']);
      expect(persisted.eventCategories, const ['MAIN_GEN9']);
      expect(persisted.eventTypes, const ['WIFI']);
      expect(persisted.eventViewMode, 'by_pokemon');
    });
  });

  group('resolveTuiConnectionOptions', () {
    test('prefers explicit --token over POKEVAULT_TOKEN and falls back to env var', () {
      final envWithToken = {AppIdentity.tokenEnvVar: 'env_secret_123'};

      // Explicit --token beats POKEVAULT_TOKEN
      final explicit = resolveTuiConnectionOptions(
        hostOpt: '192.168.1.50',
        portOpt: '60000',
        tokenOpt: 'cli_token_456',
        environment: envWithToken,
      );
      expect(explicit.overrideUri.toString(), 'http://192.168.1.50:60000');
      expect(explicit.overrideToken, 'cli_token_456');

      // Empty/null --token falls back to POKEVAULT_TOKEN
      final fromEnv = resolveTuiConnectionOptions(
        hostOpt: '192.168.1.50',
        portOpt: null,
        tokenOpt: '  ',
        environment: envWithToken,
      );
      expect(
        fromEnv.overrideUri.toString(),
        'http://192.168.1.50:${AppIdentity.defaultApiPort}',
      );
      expect(fromEnv.overrideToken, 'env_secret_123');

      // Port-only override defaults host to AppIdentity.defaultApiHost
      final portOnly = resolveTuiConnectionOptions(
        portOpt: '61234',
        environment: const {},
      );
      expect(
        portOnly.overrideUri.toString(),
        'http://${AppIdentity.defaultApiHost}:61234',
      );
      expect(portOnly.overrideToken, isNull);

      // No overrides -> null URI & null token (uses session discovery)
      final autoDiscover = resolveTuiConnectionOptions(environment: const {});
      expect(autoDiscover.overrideUri, isNull);
      expect(autoDiscover.overrideToken, isNull);
    });
  });
}

String _sha256Hex(List<int> data) {
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final bitLen = data.length * 8;
  final padLen = ((data.length + 8) ~/ 64 + 1) * 64;
  final padded = Uint8List(padLen)..setAll(0, data);
  padded[data.length] = 0x80;
  final bd = ByteData.view(padded.buffer);
  bd.setUint64(padLen - 8, bitLen, Endian.big);

  int rotr(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);
  final w = List<int>.filled(64, 0);
  for (var off = 0; off < padLen; off += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(off + i * 4, Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e) & g);
      final t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      hh = g; g = f; f = e; e = (d + t1) & 0xffffffff;
      d = c; c = b; b = a; a = (t1 + t2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff; h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff; h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff; h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff; h[7] = (h[7] + hh) & 0xffffffff;
  }
  return h.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
}
