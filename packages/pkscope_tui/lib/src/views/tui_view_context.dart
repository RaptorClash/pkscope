import '../render/terminal_buffer.dart';
import '../render/tui_theme.dart';

class TuiHitbox {
  final int x;
  final int y;
  final int w;
  final int h;
  final void Function() onClick;

  const TuiHitbox(this.x, this.y, this.w, this.h, this.onClick);

  bool contains(int px, int py) =>
      px >= x && px < x + w && py >= y && py < y + h;
}

class TuiViewContext {
  final TerminalBuffer buffer;
  final TuiTheme theme;
  final String uiLanguage;
  final String pokeLanguage;
  final void Function(TuiHitbox hitbox) addHitbox;

  const TuiViewContext({
    required this.buffer,
    required this.theme,
    required this.uiLanguage,
    required this.pokeLanguage,
    required this.addHitbox,
  });
}
