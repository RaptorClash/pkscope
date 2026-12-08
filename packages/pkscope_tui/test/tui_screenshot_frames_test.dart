import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:pkscope_tui/pkscope_tui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

final bool _renderTuiFrames =
    Platform.environment['RENDER_TUI_FRAMES'] == 'true';
final String _onlyLangsRaw =
    Platform.environment['SCREENSHOT_LANGS'] ?? '';

const List<String> _allLanguages = [
  'de',
  'en',
  'fr',
  'es',
  'it',
  'ja',
  'ko',
  'zh-Hans',
  'zh-Hant',
  'pt',
  'nl',
  'pl',
  'ru',
];

String _rgbHex(RgbColor? c, String fallback) {
  if (c == null) return fallback;
  String h(int v) => v.clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${h(c.r)}${h(c.g)}${h(c.b)}';
}

void main() {
  if (!_renderTuiFrames) {
    test('tui screenshot frame renderer is disabled unless --dart-define=RENDER_TUI_FRAMES=true', () {});
    return;
  }

  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('render TUI Modern Dashboard frames for screenshots', () async {
    final repoRoot = Directory.current.parent.parent.path;
    final refDbSrc = File(p.join(repoRoot, 'assets', 'db', 'pokedex.sqlite'));
    expect(refDbSrc.existsSync(), isTrue, reason: 'assets/db/pokedex.sqlite must exist');

    final tempDir = await Directory.systemTemp.createTemp('pkscope_tui_frames_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    await refDbSrc.copy(p.join(tempDir.path, 'pokedex.sqlite'));

    final coreDb = CoreDatabaseService(databaseDirectory: tempDir.path);
    final kantoDex = UserDex(
      id: 'dex_a_kanto',
      title: 'Kanto Living Dex',
      region: 'kanto_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: [
        for (int i = 1; i <= 25; i++) '$i',
        '384',
      ],
      shinyIds: ['6', '25', '384'],
      viewMode: 'box',
    );
    final natDex = UserDex(
      id: 'dex_b_national',
      title: 'National Living Dex',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: [for (int i = 1; i <= 45; i++) '$i'],
      shinyIds: ['25', '150'],
      viewMode: 'box',
    );
    await coreDb.userDexDao.saveUserDexWithPokemon(kantoDex);
    await coreDb.userDexDao.saveUserDexWithPokemon(natDex);
    await coreDb.shinyHuntDao.saveShinyHunt(
      ShinyHunt(
        id: 'hunt_rayquaza',
        title: 'Sky Pillar Rayquaza',
        pokemonId: 384,
        pokemonName: 'Rayquaza',
        game: 'Emerald',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        targetDexId: 'dex_kanto',
        currentEncounters: 2847,
        incrementStep: 1,
        createdAt: DateTime.utc(2026, 11, 1),
        updatedAt: DateTime.utc(2026, 12, 8),
      ),
    );
    await coreDb.close();

    final filterSet = _onlyLangsRaw.trim().isEmpty
        ? null
        : _onlyLangsRaw
              .split(',')
              .map((s) => s.trim().toLowerCase())
              .where((s) => s.isNotEmpty)
              .toSet();

    final targetLangs = _allLanguages
        .where((l) => filterSet == null || filterSet.contains(l.toLowerCase()))
        .toList();

    for (final lang in targetLangs) {
      final cfg = CliConfig(
        tuiStyle: TuiStyle.modern,
        tuiMouseEnabled: true,
        tuiPixelArtMode: TuiPixelArtMode.emblem,
        defaultOutputJson: false,
        uiLanguage: lang,
        pokemonLanguage: 'auto',
      );
      await cfg.saveToDirectory(tempDir.path);

      final app = TuiApp(
        databaseDirectory: tempDir.path,
        forceOffline: true,
        styleOverride: TuiStyle.modern,
        pixelArtOverride: TuiPixelArtMode.emblem,
        width: 112,
        height: 32,
      );
      await app.initialize();
      // Ensure Kanto Living Dex is active and select Charizard (#6)
      while (app.activeDex != null && app.activeDex!.id != 'dex_a_kanto') {
        app.handleInput(const TuiInputEvent.char('>'));
        if (app.activeDex!.id == 'dex_a_kanto') break;
      }
      for (int i = 0; i < 8; i++) {
        app.handleInput(const TuiInputEvent.key(TuiKey.right));
      }
      app.render();

      final bgDefault = _rgbHex(app.theme.bg, '#11131C');
      final fgDefault = _rgbHex(app.theme.fg, '#E5E9F0');

      final rows = <List<Map<String, dynamic>>>[];
      for (int y = 0; y < app.buffer.height; y++) {
        final row = <Map<String, dynamic>>[];
        for (int x = 0; x < app.buffer.width; x++) {
          final cell = app.buffer.cellAt(x, y);
          row.add({
            'c': cell.isContinuation ? '' : cell.char,
            'fg': _rgbHex(cell.fg, fgDefault),
            'bg': _rgbHex(cell.bg, bgDefault),
            'b': cell.bold,
            'd': cell.dim,
            'cont': cell.isContinuation,
          });
        }
        rows.add(row);
      }

      final slug = lang.toLowerCase();
      final outDir = Directory(p.join(repoRoot, 'build', 'screenshot_raw', slug));
      await outDir.create(recursive: true);
      final outFile = File(p.join(outDir.path, 'tui.json'));
      await outFile.writeAsString(
        jsonEncode({
          'width': app.buffer.width,
          'height': app.buffer.height,
          'defaultBg': bgDefault,
          'defaultFg': fgDefault,
          'rows': rows,
        }),
      );

      await app.dispose();
    }
  });
}
