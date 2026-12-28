import 'package:pkscope_core/pkscope_core.dart';
import 'package:pkscope_tui/pkscope_tui.dart';
import 'package:pkscope_tui/src/views/shiny_view.dart';
import 'package:pkscope_tui/src/views/tui_view_context.dart';
import 'package:test/test.dart';

void main() {
  test('ShinyView renders dual odds and target badge when target modifier is active', () {
    final buf = TerminalBuffer(width: 110, height: 24);
    final hitboxes = <TuiHitbox>[];
    final ctx = TuiViewContext(
      buffer: buf,
      theme: TuiTheme.forStyle(TuiStyle.modern),
      uiLanguage: 'en',
      pokeLanguage: 'en',
      addHitbox: hitboxes.add,
    );

    final hunt = ShinyHunt(
      id: 'tui-target-1',
      title: 'Sinistea Antique',
      pokemonId: 854,
      pokemonName: 'Sinistea',
      game: 'Sword',
      generation: 8.0,
      method: 'Wild',
      baseOdds: 4096.0,
      currentEncounters: 4096,
      targetForms: const ['antique'],
      status: 'active',
      createdAt: DateTime.utc(2026, 12, 28),
      updatedAt: DateTime.utc(2026, 12, 28),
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
    expect(rendered, contains('Target: 1:409600'));
    expect(rendered, contains('Any: 1:4096'));
    expect(rendered, contains('antique'));
  });
}
