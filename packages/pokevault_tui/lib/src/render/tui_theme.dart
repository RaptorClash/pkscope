import 'package:pokevault_core/pokevault_core.dart';

/// 24-bit RGB color descriptor used by the TUI buffer.
class RgbColor {
  final int r;
  final int g;
  final int b;
  final int ansi16Code;

  const RgbColor(this.r, this.g, this.b, {this.ansi16Code = 37});

  @override
  bool operator ==(Object other) =>
      other is RgbColor &&
      other.r == r &&
      other.g == g &&
      other.b == b &&
      other.ansi16Code == ansi16Code;

  @override
  int get hashCode => Object.hash(r, g, b, ansi16Code);
}

/// Visual rendering profile governing borders, colors, TrueColor support, and contrast.
class TuiTheme {
  final TuiStyle style;
  final bool useColor;
  final bool useTrueColor;
  final String topLeft;
  final String topRight;
  final String bottomLeft;
  final String bottomRight;
  final String horizontal;
  final String vertical;

  final RgbColor fg;
  final RgbColor muted;
  final RgbColor accent;
  final RgbColor success;
  final RgbColor gold;
  final RgbColor border;
  final RgbColor headerBg;
  final RgbColor selectionBg;

  const TuiTheme({
    required this.style,
    required this.useColor,
    required this.useTrueColor,
    required this.topLeft,
    required this.topRight,
    required this.bottomLeft,
    required this.bottomRight,
    required this.horizontal,
    required this.vertical,
    required this.fg,
    required this.muted,
    required this.accent,
    required this.success,
    required this.gold,
    required this.border,
    required this.headerBg,
    required this.selectionBg,
  });

  factory TuiTheme.forStyle(TuiStyle style, {bool noColor = false}) {
    final colorOn = !noColor;
    switch (style) {
      case TuiStyle.modern:
        return TuiTheme(
          style: style,
          useColor: colorOn,
          useTrueColor: true,
          topLeft: '╭',
          topRight: '╮',
          bottomLeft: '╰',
          bottomRight: '╯',
          horizontal: '─',
          vertical: '│',
          fg: const RgbColor(230, 237, 243, ansi16Code: 37),
          muted: const RgbColor(139, 148, 158, ansi16Code: 90),
          accent: const RgbColor(255, 83, 80, ansi16Code: 91),
          success: const RgbColor(63, 185, 80, ansi16Code: 92),
          gold: const RgbColor(245, 197, 66, ansi16Code: 93),
          border: const RgbColor(72, 79, 88, ansi16Code: 90),
          headerBg: const RgbColor(33, 38, 45, ansi16Code: 40),
          selectionBg: const RgbColor(48, 54, 61, ansi16Code: 44),
        );
      case TuiStyle.purist:
        return TuiTheme(
          style: style,
          useColor: colorOn,
          useTrueColor: true,
          topLeft: '┌',
          topRight: '┐',
          bottomLeft: '└',
          bottomRight: '┘',
          horizontal: '─',
          vertical: '│',
          fg: const RgbColor(216, 222, 233, ansi16Code: 37),
          muted: const RgbColor(129, 140, 156, ansi16Code: 90),
          accent: const RgbColor(136, 192, 208, ansi16Code: 96),
          success: const RgbColor(163, 190, 140, ansi16Code: 92),
          gold: const RgbColor(235, 203, 139, ansi16Code: 93),
          border: const RgbColor(76, 86, 106, ansi16Code: 90),
          headerBg: const RgbColor(46, 52, 64, ansi16Code: 40),
          selectionBg: const RgbColor(59, 66, 82, ansi16Code: 44),
        );
      case TuiStyle.classic:
        return TuiTheme(
          style: style,
          useColor: colorOn,
          useTrueColor: false,
          topLeft: '+',
          topRight: '+',
          bottomLeft: '+',
          bottomRight: '+',
          horizontal: '-',
          vertical: '|',
          fg: const RgbColor(204, 204, 204, ansi16Code: 37),
          muted: const RgbColor(128, 128, 128, ansi16Code: 90),
          accent: const RgbColor(255, 85, 85, ansi16Code: 91),
          success: const RgbColor(85, 255, 85, ansi16Code: 92),
          gold: const RgbColor(255, 255, 85, ansi16Code: 93),
          border: const RgbColor(170, 170, 170, ansi16Code: 37),
          headerBg: const RgbColor(0, 0, 170, ansi16Code: 44),
          selectionBg: const RgbColor(0, 0, 170, ansi16Code: 44),
        );
      case TuiStyle.highContrast:
        return TuiTheme(
          style: style,
          useColor: colorOn,
          useTrueColor: true,
          topLeft: '┏',
          topRight: '┓',
          bottomLeft: '┗',
          bottomRight: '┛',
          horizontal: '━',
          vertical: '┃',
          fg: const RgbColor(255, 255, 255, ansi16Code: 97),
          muted: const RgbColor(195, 195, 195, ansi16Code: 37),
          accent: const RgbColor(255, 102, 102, ansi16Code: 91),
          success: const RgbColor(0, 230, 118, ansi16Code: 92),
          gold: const RgbColor(255, 214, 0, ansi16Code: 93),
          border: const RgbColor(255, 255, 255, ansi16Code: 97),
          headerBg: const RgbColor(20, 20, 20, ansi16Code: 40),
          selectionBg: const RgbColor(0, 95, 175, ansi16Code: 44),
        );
    }
  }

  RgbColor typeColor(String type) {
    return switch (type.toLowerCase()) {
      'fire' => const RgbColor(240, 128, 48, ansi16Code: 91),
      'water' => const RgbColor(104, 144, 240, ansi16Code: 94),
      'grass' => const RgbColor(120, 200, 80, ansi16Code: 92),
      'electric' => const RgbColor(248, 208, 48, ansi16Code: 93),
      'psychic' => const RgbColor(248, 88, 136, ansi16Code: 95),
      'ice' => const RgbColor(152, 216, 216, ansi16Code: 96),
      'dragon' => const RgbColor(112, 56, 248, ansi16Code: 34),
      'dark' => const RgbColor(140, 110, 90, ansi16Code: 90),
      'fairy' => const RgbColor(238, 153, 172, ansi16Code: 95),
      _ => fg,
    };
  }
}
