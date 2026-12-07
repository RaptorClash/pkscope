import 'dart:io';
import 'dart:typed_data';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:pokevault_tui/pokevault_tui.dart';
import 'package:pokevault_tui/src/views/settings_view.dart';
import 'package:pokevault_tui/src/views/tui_view_context.dart';
import 'package:test/test.dart';

Uint8List _buildTestRgbaPng(int width, int height, List<int> rgbaPixels) {
  final crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    return c;
  });

  int crc32(List<int> data) {
    var c = 0xffffffff;
    for (final b in data) {
      c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
    }
    return (c ^ 0xffffffff) & 0xffffffff;
  }

  List<int> chunk(String type, List<int> data) {
    final typeBytes = type.codeUnits;
    final lenBytes = ByteData(4)..setUint32(0, data.length);
    final crcVal = crc32([...typeBytes, ...data]);
    final crcBytes = ByteData(4)..setUint32(0, crcVal);
    return [
      ...lenBytes.buffer.asUint8List(),
      ...typeBytes,
      ...data,
      ...crcBytes.buffer.asUint8List(),
    ];
  }

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6) // RGBA
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);

  final scanlines = <int>[];
  for (var y = 0; y < height; y++) {
    scanlines.add(0); // filter None
    final rowStart = y * width * 4;
    scanlines.addAll(rgbaPixels.sublist(rowStart, rowStart + width * 4));
  }
  final compressed = zlib.encode(scanlines);

  return Uint8List.fromList([
    137, 80, 78, 71, 13, 10, 26, 10,
    ...chunk('IHDR', ihdr.buffer.asUint8List()),
    ...chunk('IDAT', compressed),
    ...chunk('IEND', const []),
  ]);
}

void main() {
  group('TerminalBuffer Double-Buffering & Diff Rendering', () {
    test('emits only changed cells on subsequent frames and handles out-of-bounds safely', () {
      final buf = TerminalBuffer(width: 20, height: 6);
      buf.drawText(0, 0, 'Hello PokéVault');
      buf.drawText(-5, 100, 'ClippedSafely');

      final frame1 = buf.flushDiff(forceFullRedraw: true);
      expect(frame1, contains('Hello PokéVault'));

      // Identical redraw emits nothing
      buf.clear();
      buf.drawText(0, 0, 'Hello PokéVault');
      final frameNoChange = buf.flushDiff();
      expect(frameNoChange, isEmpty);

      // Single character change emits only minimal cursor move + update
      buf.clear();
      buf.drawText(0, 0, 'Hello PokéVault!');
      final frame2 = buf.flushDiff();
      expect(frame2, contains('!'));
      expect(frame2.length, lessThan(frame1.length));
    });

    test('renders cleanly across extreme terminal sizes (40x12, 80x24, 160x50)', () {
      for (final (w, h) in [(40, 12), (80, 24), (160, 50), (10, 4)]) {
        final buf = TerminalBuffer(width: w, height: h);
        final theme = TuiTheme.forStyle(TuiStyle.modern);
        buf.drawBox(0, 0, w, h, title: 'Box', theme: theme);
        buf.drawText(2, 1, 'Very long text that exceeds small terminal widths cleanly', maxWidth: w - 4);
        final out = buf.flushDiff(forceFullRedraw: true);
        expect(out, isNotEmpty);
      }
    });
  });

  group('TuiTheme Profiles & NO_COLOR', () {
    test('provides distinct glyphs/colors for all 4 styles and respects NO_COLOR', () {
      final modern = TuiTheme.forStyle(TuiStyle.modern);
      final purist = TuiTheme.forStyle(TuiStyle.purist);
      final classic = TuiTheme.forStyle(TuiStyle.classic);
      final highContrast = TuiTheme.forStyle(TuiStyle.highContrast);

      expect(modern.topLeft, '╭');
      expect(purist.topLeft, '┌');
      expect(classic.topLeft, '+');
      expect(classic.useTrueColor, isFalse);
      expect(highContrast.useTrueColor, isTrue);

      final noColor = TuiTheme.forStyle(TuiStyle.modern, noColor: true);
      expect(noColor.useColor, isFalse);
      final buf = TerminalBuffer(width: 12, height: 3);
      buf.drawText(0, 0, 'Test', fg: const RgbColor(255, 0, 0));
      final ansi = buf.flushDiff(forceFullRedraw: true, useColor: noColor.useColor);
      expect(ansi, isNot(contains('\x1b[38;')));
    });

    test('half-block pixel art renders in modern/highContrast and degrades in classic/disabled', () {
      final modernArt = PixelArtRenderer.renderSprite(
        pokemonId: 25,
        types: ['electric'],
        shiny: true,
        theme: TuiTheme.forStyle(TuiStyle.modern),
        enabled: true,
      );
      expect(modernArt, isNotEmpty);

      final disabledArt = PixelArtRenderer.renderSprite(
        pokemonId: 25,
        types: ['electric'],
        shiny: false,
        theme: TuiTheme.forStyle(TuiStyle.modern),
        enabled: false,
      );
      expect(disabledArt, isEmpty);

      final classicArt = PixelArtRenderer.renderSprite(
        pokemonId: 25,
        types: ['electric'],
        shiny: false,
        theme: TuiTheme.forStyle(TuiStyle.classic),
        enabled: true,
      );
      expect(classicArt.every((line) => !line.contains('▀')), isTrue);
    });

    test('TerminalBuffer handles CJK wide glyphs without misaligning box borders', () {
      final buf = TerminalBuffer(width: 24, height: 4);
      final theme = TuiTheme.forStyle(TuiStyle.modern);
      buf.drawBox(0, 0, 24, 4, theme: theme, title: 'Dex');
      buf.drawText(2, 1, 'ピカチュウ', maxWidth: 20);
      buf.drawText(2, 2, '피카츄', maxWidth: 20);

      final plain = buf.toPlainText().split('\n');
      expect(plain[1].endsWith('│'), isTrue);
      expect(plain[2].endsWith('│'), isTrue);
      expect(TerminalBuffer.runeDisplayWidth('ピ'.runes.first), 2);
      expect(TerminalBuffer.runeDisplayWidth('A'.runes.first), 1);

      buf.drawProgressBar(2, 3, 10, 0.5, fillFg: theme.success, emptyFg: theme.muted);
      expect(buf.toPlainText(), contains('█████░░░░░'));

      final wrapped = TerminalBuffer.wrapText('Hello PokéVault world from terminal', 14);
      expect(wrapped.length, greaterThanOrEqualTo(3));
      expect(wrapped.every((l) => TerminalBuffer.textDisplayWidth(l) <= 14), isTrue);

      final cjkWrapped = TerminalBuffer.wrapText('ピカチュウ ピカチュウ', 10);
      expect(cjkWrapped, ['ピカチュウ', 'ピカチュウ']);

      final nlWrapped = TerminalBuffer.wrapText('Line 1\nLine 2', 20);
      expect(nlWrapped, ['Line 1', 'Line 2']);
    });

    test('TuiTheme exposes surface colors and all 18 Pokémon type colors', () {
      final theme = TuiTheme.forStyle(TuiStyle.modern);
      expect(theme.bg, isNotNull);
      expect(theme.surfaceBg, isNotNull);
      expect(theme.surfaceAltBg, isNotNull);
      expect(theme.borderFocus, isNotNull);
      expect(theme.danger, isNotNull);

      const types = [
        'normal', 'fire', 'water', 'grass', 'electric', 'ice',
        'fighting', 'poison', 'ground', 'flying', 'psychic', 'bug',
        'rock', 'ghost', 'dragon', 'dark', 'steel', 'fairy',
      ];
      for (final t in types) {
        expect(theme.typeColor(t), isNot(equals(theme.fg)));
        expect(theme.typeFgColor(t), isNotNull);
      }
    });

    test('SpritePixelDecoder decodes valid PNGs into half-block grids and rejects corrupt bytes', () {
      // 2x2 RGBA PNG: top row red/blue, bottom row green/transparent
      final png = _buildTestRgbaPng(2, 2, [
        255, 0, 0, 255, 0, 0, 255, 255,
        0, 255, 0, 255, 0, 0, 0, 0,
      ]);
      final grid = SpritePixelDecoder.decodePng(png, targetWidth: 2, targetHeight: 1);
      expect(grid, isNotNull);
      expect(grid!, hasLength(1));
      expect(grid[0], hasLength(2));
      expect(grid[0][0].top?.r, 255);
      expect(grid[0][0].bottom?.g, 255);
      expect(grid[0][1].top?.b, 255);
      expect(grid[0][1].bottom, isNull);

      expect(SpritePixelDecoder.decodePng(Uint8List.fromList([1, 2, 3])), isNull);
    });

    test('PixelArtRenderer supports off, emblem, and sprites modes with fallback', () {
      final theme = TuiTheme.forStyle(TuiStyle.modern);
      expect(
        PixelArtRenderer.renderColoredArt(
          pokemonId: 25,
          types: ['electric'],
          shiny: true,
          theme: theme,
          mode: TuiPixelArtMode.off,
        ),
        isEmpty,
      );

      final emblem = PixelArtRenderer.renderColoredArt(
        pokemonId: 6,
        types: ['fire', 'flying'],
        shiny: false,
        theme: theme,
        mode: TuiPixelArtMode.emblem,
      );
      expect(emblem, isNotEmpty);

      final tempDir = Directory.systemTemp.createTempSync('pokevault_sprite_test_');
      try {
        // Without cached sprite -> falls back to emblem cleanly
        final fallback = PixelArtRenderer.renderColoredArt(
          pokemonId: 25,
          types: ['electric'],
          shiny: false,
          theme: theme,
          mode: TuiPixelArtMode.sprites,
          databaseDirectory: tempDir.path,
        );
        expect(fallback, isNotEmpty);

        // Write cached PNG -> uses decoded sprite pixels
        final cachePath = SpritePixelDecoder.cachePathFor(tempDir.path, 25, shiny: false);
        File(cachePath)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(_buildTestRgbaPng(2, 2, [
            255, 210, 0, 255, 255, 210, 0, 255,
            255, 100, 0, 255, 255, 100, 0, 255,
          ]));
        final fromCache = PixelArtRenderer.renderColoredArt(
          pokemonId: 25,
          types: ['electric'],
          shiny: false,
          theme: theme,
          mode: TuiPixelArtMode.sprites,
          databaseDirectory: tempDir.path,
        );
        expect(fromCache, isNotEmpty);
        expect(fromCache.first.any((c) => c.top?.r == 255 && c.top?.g == 210), isTrue);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('TuiModalState renders cleanly on very narrow terminal (25x8) without negative bounds', () {
      final buf = TerminalBuffer(width: 25, height: 8);
      final theme = TuiTheme.forStyle(TuiStyle.modern);
      final modal = TuiModalState(
        kind: TuiModalKind.createDex,
        title: 'Create Dex',
        inputText: 'Kanto',
      );
      expect(
        () => modal.render(
          buf,
          theme,
          uiLang: 'en',
          pokeLang: 'en',
          catalog: const [],
        ),
        returnsNormally,
      );
    });

    test('TerminalBuffer.runeDisplayWidth handles modern emojis (2) and zero-width marks/ZWJ (0)', () {
      expect(TerminalBuffer.runeDisplayWidth(0x1F9E0), 2);
      expect(TerminalBuffer.runeDisplayWidth(0x1FA75), 2);
      expect(TerminalBuffer.runeDisplayWidth(0x2728), 2);
      expect(TerminalBuffer.runeDisplayWidth(0x2B50), 2);
      expect(TerminalBuffer.runeDisplayWidth(0x0301), 0);
      expect(TerminalBuffer.runeDisplayWidth(0xFE0F), 0);
      expect(TerminalBuffer.runeDisplayWidth(0x200D), 0);
      expect(TerminalBuffer.textDisplayWidth('e\u0301✨'), 3);

      final buf = TerminalBuffer(width: 10, height: 2);
      buf.drawText(0, 0, 'e\u0301A');
      expect(buf.toPlainText().split('\n').first.trimRight(), 'e\u0301A');
    });

    test('SettingsView paints Pokédex-DB row with active version and auto-update status', () {
      final buf = TerminalBuffer(width: 115, height: 20);
      final theme = TuiTheme.forStyle(TuiStyle.modern);
      final ctx = TuiViewContext(
        buffer: buf,
        theme: theme,
        uiLanguage: 'de',
        pokeLanguage: 'de',
        addHitbox: (_) {},
      );
      SettingsView.paint(
        ctx,
        y: 0,
        h: 20,
        config: CliConfig(),
        selectedRow: 6,
        isLiveConnected: false,
        dbState: const DbUpdateLocalState(
          activeVersion: '2026.12.05',
          autoUpdateEnabled: true,
          pinnedVersion: '2026.12.05',
          pendingVersion: '2026.12.12',
        ),
        onActivateRow: (_) {},
      );
      final rendered = buf.toPlainText();
      expect(rendered, contains('Pokédex-DB'));
      expect(rendered, contains('2026.12.05'));
      expect(rendered, contains('PIN: 2026.12.05'));
      expect(rendered, contains('PENDING: 2026.12.12'));
      expect(rendered, contains('[Enter] Apply'));
      expect(CoreI18n.tr('ja', 'settings_pokedex_db'), isNot('settings_pokedex_db'));
      expect(CoreI18n.tr('de', 'settings_cloud_sync'), isNot('settings_cloud_sync'));
    });
  });
}
