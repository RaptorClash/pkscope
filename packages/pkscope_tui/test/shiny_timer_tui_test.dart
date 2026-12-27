import 'package:pkscope_core/pkscope_core.dart';
import 'package:pkscope_tui/pkscope_tui.dart';
import 'package:pkscope_tui/src/views/shiny_view.dart';
import 'package:pkscope_tui/src/views/tui_view_context.dart';
import 'package:test/test.dart';

void main() {
  test('ShinyView renders formatted elapsed Time for active hunt', () {
    final buf = TerminalBuffer(width: 100, height: 24);
    final hitboxes = <TuiHitbox>[];
    final ctx = TuiViewContext(
      buffer: buf,
      theme: TuiTheme.forStyle(TuiStyle.modern),
      uiLanguage: 'en',
      pokeLanguage: 'en',
      addHitbox: hitboxes.add,
    );

    final hunt = ShinyHunt(
      id: 'tui-timer-1',
      title: 'TUI Timer Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'Scarlet',
      generation: 9.0,
      method: 'Wild',
      baseOdds: 4096.0,
      totalTimeSeconds: 3723,
      status: 'active',
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      timerStartedAt: DateTime.now().toUtc(),
    );

    ShinyView.paint(
      ctx,
      y: 0,
      h: 20,
      hunts: [hunt],
      selectedHuntIndex: 0,
      activeHunt: hunt,
      onSelectHunt: (_) {},
      onNewHunt: () {},
      onActionChar: (_) {},
    );

    final rendered = buf.toPlainText();
    expect(rendered, contains('Time: 01:02:03'));
  });
}
