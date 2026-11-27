import 'tui_theme.dart';

/// Renders compact half-block (`▀▄`) or ASCII Pokéball/type badge art for the TUI detail panel.
class PixelArtRenderer {
  PixelArtRenderer._();

  static List<String> renderSprite({
    required int pokemonId,
    required List<String> types,
    required bool shiny,
    required TuiTheme theme,
    required bool enabled,
  }) {
    if (!enabled) return const [];
    if (!theme.useTrueColor) {
      // Graceful degradation for classic 16-color terminals
      return [
        shiny ? '  .---. * ' : '  .---.   ',
        ' /  o  \\  ',
        '|---O---| ',
        ' \\_____/  ',
      ];
    }

    final star = shiny ? '★' : ' ';
    return [
      '  ▄▄████▄▄  $star',
      '▄█▀██████▀█▄ ',
      '████▀██▀████ ',
      '▀▀▀▀▄██▄▀▀▀▀ ',
      '  ▀▀████▀▀   ',
    ];
  }

  /// Big 3-row ASCII digits for the Shiny Hunt live counter.
  static List<String> renderBigNumber(int value) {
    const glyphs = <String, List<String>>{
      '0': ['┌─┐', '│ │', '└─┘'],
      '1': [' ┐ ', ' │ ', ' ┴ '],
      '2': ['┌─┐', '┌─┘', '└─┘'],
      '3': ['┌─┐', ' ─┤', '└─┘'],
      '4': ['┬ ┬', '└─┤', '  ┴'],
      '5': ['┌─┐', '└─┐', '└─┘'],
      '6': ['┌─┐', '├─┐', '└─┘'],
      '7': ['┌─┐', '  │', '  ┴'],
      '8': ['┌─┐', '├─┤', '└─┘'],
      '9': ['┌─┐', '└─┤', '└─┘'],
      ',': ['   ', '   ', ' , '],
    };

    final text = value.toString();
    final rows = [StringBuffer(), StringBuffer(), StringBuffer()];
    for (var i = 0; i < text.length; i++) {
      final g = glyphs[text[i]] ?? glyphs['0']!;
      for (var r = 0; r < 3; r++) {
        rows[r].write(g[r]);
        if (i < text.length - 1) rows[r].write(' ');
      }
    }
    return rows.map((b) => b.toString()).toList();
  }
}
