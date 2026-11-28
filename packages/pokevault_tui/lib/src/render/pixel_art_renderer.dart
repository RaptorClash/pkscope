import 'package:pokevault_core/pokevault_core.dart';
import 'sprite_pixel_decoder.dart';
import 'tui_theme.dart';

/// Renders configurable detail-panel art (`off`, `emblem`, or `sprites`) and big counter digits.
class PixelArtRenderer {
  PixelArtRenderer._();

  static List<String> renderSprite({
    required int pokemonId,
    required List<String> types,
    required bool shiny,
    required TuiTheme theme,
    required bool enabled,
    TuiPixelArtMode? mode,
    String? databaseDirectory,
  }) {
    final effectiveMode = mode ?? (enabled ? TuiPixelArtMode.emblem : TuiPixelArtMode.off);
    if (effectiveMode == TuiPixelArtMode.off) return const [];
    if (!theme.useTrueColor) {
      return [
        shiny ? '  .---. * ' : '  .---.   ',
        ' /  o  \\  ',
        '|---O---| ',
        ' \\_____/  ',
      ];
    }

    final grid = renderColoredArt(
      pokemonId: pokemonId,
      types: types,
      shiny: shiny,
      theme: theme,
      mode: effectiveMode,
      databaseDirectory: databaseDirectory,
    );
    return grid
        .map((row) => row.map((cell) => cell.glyph).join())
        .toList();
  }

  static List<List<HalfBlockCell>> renderColoredArt({
    required int pokemonId,
    required List<String> types,
    required bool shiny,
    required TuiTheme theme,
    required TuiPixelArtMode mode,
    String? databaseDirectory,
    int width = 16,
    int height = 6,
  }) {
    if (mode == TuiPixelArtMode.off) return const [];

    if (mode == TuiPixelArtMode.sprites &&
        theme.useTrueColor &&
        databaseDirectory != null) {
      final cached = SpritePixelDecoder.loadCachedSprite(
        databaseDirectory,
        pokemonId,
        shiny: shiny,
        targetWidth: width,
        targetHeight: height,
      );
      if (cached != null) return cached;
    }

    return _buildTypeEmblem(
      types: types,
      shiny: shiny,
      theme: theme,
    );
  }

  static List<List<HalfBlockCell>> _buildTypeEmblem({
    required List<String> types,
    required bool shiny,
    required TuiTheme theme,
  }) {
    final primary = types.isNotEmpty ? theme.typeColor(types.first) : theme.accent;
    final secondary = types.length > 1
        ? theme.typeColor(types[1])
        : (shiny ? theme.gold : theme.fg);
    final core = shiny ? theme.gold : const RgbColor(240, 244, 248, ansi16Code: 97);
    const ring = RgbColor(30, 36, 44, ansi16Code: 30);

    // 14x10 pixel Pokéball / dual-type emblem -> 14x5 half-block cells
    const mask = [
      '    PPPPPP    ',
      '  PPPPPPPPPP  ',
      ' PPPPPSSPPPPP ',
      'PPPPSSCCSSPPPP',
      'RRRRRRCCRRRRRR',
      'RRRRRRCCRRRRRR',
      'SSSSSSCCSSSSSS',
      ' SSSSSSSSSSSS ',
      '  SSSSSSSSSS  ',
      '    SSSSSS    ',
    ];

    RgbColor? colorFor(String ch) => switch (ch) {
      'P' => primary,
      'S' => secondary,
      'C' => core,
      'R' => ring,
      _ => null,
    };

    return List.generate(mask.length ~/ 2, (row) {
      final topRow = mask[row * 2];
      final botRow = mask[row * 2 + 1];
      return List.generate(topRow.length, (col) {
        return HalfBlockCell(
          top: colorFor(topRow[col]),
          bottom: colorFor(botRow[col]),
        );
      });
    });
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
