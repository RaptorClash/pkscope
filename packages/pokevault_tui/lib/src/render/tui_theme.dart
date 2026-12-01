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

  final RgbColor bg;
  final RgbColor surfaceBg;
  final RgbColor surfaceAltBg;
  final RgbColor fg;
  final RgbColor muted;
  final RgbColor accent;
  final RgbColor success;
  final RgbColor gold;
  final RgbColor danger;
  final RgbColor border;
  final RgbColor borderFocus;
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
    required this.bg,
    required this.surfaceBg,
    required this.surfaceAltBg,
    required this.fg,
    required this.muted,
    required this.accent,
    required this.success,
    required this.gold,
    required this.danger,
    required this.border,
    required this.borderFocus,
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
          bg: const RgbColor(13, 17, 23, ansi16Code: 40),
          surfaceBg: const RgbColor(22, 27, 34, ansi16Code: 40),
          surfaceAltBg: const RgbColor(31, 38, 48, ansi16Code: 40),
          fg: const RgbColor(230, 237, 243, ansi16Code: 37),
          muted: const RgbColor(139, 148, 158, ansi16Code: 90),
          accent: const RgbColor(255, 83, 80, ansi16Code: 91),
          success: const RgbColor(63, 185, 80, ansi16Code: 92),
          gold: const RgbColor(245, 197, 66, ansi16Code: 93),
          danger: const RgbColor(248, 81, 73, ansi16Code: 91),
          border: const RgbColor(48, 54, 61, ansi16Code: 90),
          borderFocus: const RgbColor(88, 166, 255, ansi16Code: 94),
          headerBg: const RgbColor(22, 27, 34, ansi16Code: 40),
          selectionBg: const RgbColor(38, 51, 69, ansi16Code: 44),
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
          bg: const RgbColor(46, 52, 64, ansi16Code: 40),
          surfaceBg: const RgbColor(59, 66, 82, ansi16Code: 40),
          surfaceAltBg: const RgbColor(67, 76, 94, ansi16Code: 40),
          fg: const RgbColor(216, 222, 233, ansi16Code: 37),
          muted: const RgbColor(129, 140, 156, ansi16Code: 90),
          accent: const RgbColor(136, 192, 208, ansi16Code: 96),
          success: const RgbColor(163, 190, 140, ansi16Code: 92),
          gold: const RgbColor(235, 203, 139, ansi16Code: 93),
          danger: const RgbColor(191, 97, 106, ansi16Code: 91),
          border: const RgbColor(76, 86, 106, ansi16Code: 90),
          borderFocus: const RgbColor(136, 192, 208, ansi16Code: 96),
          headerBg: const RgbColor(46, 52, 64, ansi16Code: 40),
          selectionBg: const RgbColor(76, 86, 106, ansi16Code: 44),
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
          bg: const RgbColor(0, 0, 0, ansi16Code: 40),
          surfaceBg: const RgbColor(0, 0, 0, ansi16Code: 40),
          surfaceAltBg: const RgbColor(20, 20, 20, ansi16Code: 40),
          fg: const RgbColor(204, 204, 204, ansi16Code: 37),
          muted: const RgbColor(128, 128, 128, ansi16Code: 90),
          accent: const RgbColor(255, 85, 85, ansi16Code: 91),
          success: const RgbColor(85, 255, 85, ansi16Code: 92),
          gold: const RgbColor(255, 255, 85, ansi16Code: 93),
          danger: const RgbColor(255, 85, 85, ansi16Code: 91),
          border: const RgbColor(170, 170, 170, ansi16Code: 37),
          borderFocus: const RgbColor(255, 255, 255, ansi16Code: 97),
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
          bg: const RgbColor(0, 0, 0, ansi16Code: 40),
          surfaceBg: const RgbColor(16, 16, 16, ansi16Code: 40),
          surfaceAltBg: const RgbColor(28, 28, 28, ansi16Code: 40),
          fg: const RgbColor(255, 255, 255, ansi16Code: 97),
          muted: const RgbColor(195, 195, 195, ansi16Code: 37),
          accent: const RgbColor(255, 102, 102, ansi16Code: 91),
          success: const RgbColor(0, 230, 118, ansi16Code: 92),
          gold: const RgbColor(255, 214, 0, ansi16Code: 93),
          danger: const RgbColor(255, 82, 82, ansi16Code: 91),
          border: const RgbColor(255, 255, 255, ansi16Code: 97),
          borderFocus: const RgbColor(255, 214, 0, ansi16Code: 93),
          headerBg: const RgbColor(20, 20, 20, ansi16Code: 40),
          selectionBg: const RgbColor(0, 95, 175, ansi16Code: 44),
        );
    }
  }

  RgbColor typeColor(String type) {
    return switch (type.toLowerCase()) {
      'normal' => const RgbColor(168, 167, 122, ansi16Code: 37),
      'fire' => const RgbColor(238, 129, 48, ansi16Code: 91),
      'water' => const RgbColor(99, 144, 240, ansi16Code: 94),
      'grass' => const RgbColor(122, 199, 76, ansi16Code: 92),
      'electric' => const RgbColor(247, 208, 44, ansi16Code: 93),
      'ice' => const RgbColor(150, 217, 214, ansi16Code: 96),
      'fighting' => const RgbColor(194, 46, 40, ansi16Code: 31),
      'poison' => const RgbColor(163, 62, 161, ansi16Code: 35),
      'ground' => const RgbColor(226, 191, 101, ansi16Code: 33),
      'flying' => const RgbColor(169, 143, 243, ansi16Code: 95),
      'psychic' => const RgbColor(249, 85, 135, ansi16Code: 95),
      'bug' => const RgbColor(166, 185, 26, ansi16Code: 32),
      'rock' => const RgbColor(182, 161, 54, ansi16Code: 33),
      'ghost' => const RgbColor(115, 87, 151, ansi16Code: 35),
      'dragon' => const RgbColor(111, 53, 252, ansi16Code: 34),
      'dark' => const RgbColor(112, 87, 70, ansi16Code: 90),
      'steel' => const RgbColor(183, 183, 206, ansi16Code: 37),
      'fairy' => const RgbColor(214, 133, 173, ansi16Code: 95),
      _ => fg,
    };
  }

  RgbColor typeFgColor(String type) {
    return switch (type.toLowerCase()) {
      'normal' ||
      'electric' ||
      'ice' ||
      'grass' ||
      'ground' ||
      'flying' ||
      'bug' ||
      'steel' ||
      'fairy' => const RgbColor(15, 18, 24, ansi16Code: 30),
      _ => const RgbColor(255, 255, 255, ansi16Code: 97),
    };
  }
}
