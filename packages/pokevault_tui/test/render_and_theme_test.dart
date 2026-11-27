import 'package:pokevault_core/pokevault_core.dart';
import 'package:pokevault_tui/pokevault_tui.dart';
import 'package:test/test.dart';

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
  });
}
