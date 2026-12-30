import 'package:pkscope_core/pkscope_core.dart';
import 'package:pkscope_tui/pkscope_tui.dart';
import 'package:pkscope_tui/src/views/analytics_view.dart';
import 'package:pkscope_tui/src/views/tui_view_context.dart';
import 'package:test/test.dart';

void main() {
  test('AnalyticsView renders populated snapshot on wide terminal', () {
    final buf = TerminalBuffer(width: 110, height: 26);
    final hitboxes = <TuiHitbox>[];
    final ctx = TuiViewContext(
      buffer: buf,
      theme: TuiTheme.forStyle(TuiStyle.modern),
      uiLanguage: 'en',
      pokeLanguage: 'en',
      addHitbox: hitboxes.add,
    );

    final snapshot = GlobalAnalyticsCalculator.calculate(
      dexes: [
        UserDex(
          id: 'd1',
          title: 'Living Dex',
          region: 'national',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: const ['1_normal', '25_normal'],
          shinyIds: const ['25_normal'],
          alphaIds: const ['25_normal'],
        ),
      ],
      hunts: [
        ShinyHunt(
          id: 'h1',
          title: 'Charmander',
          pokemonId: 4,
          pokemonName: 'Charmander',
          game: 'Scarlet',
          generation: 9.0,
          method: 'Masuda',
          baseOdds: 512.0,
          currentEncounters: 256,
          totalTimeSeconds: 900,
          status: 'completed',
          completedAt: DateTime.utc(2026, 3, 10),
          createdAt: DateTime.utc(2026, 3, 1),
          updatedAt: DateTime.utc(2026, 3, 10),
        ),
      ],
      catalog: [
        Pokemon(
          id: 1,
          nameDe: 'Bisasam',
          nameEn: 'Bulbasaur',
          hasGenderDifferences: false,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: 1,
          eggGroups: const [],
          weight: 6.9,
          speed: 45,
          forms: const [],
        ),
        Pokemon(
          id: 4,
          nameDe: 'Glumanda',
          nameEn: 'Charmander',
          hasGenderDifferences: false,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: 2,
          eggGroups: const [],
          weight: 8.5,
          speed: 65,
          forms: const [],
        ),
        Pokemon(
          id: 25,
          nameDe: 'Pikachu',
          nameEn: 'Pikachu',
          hasGenderDifferences: true,
          genderRate: 4,
          captureRate: 190,
          evolutionChainId: 10,
          eggGroups: const [],
          weight: 6.0,
          speed: 90,
          forms: const [],
        ),
      ],
      now: DateTime.utc(2026, 3, 15),
    );

    AnalyticsView.paint(ctx, y: 0, h: 24, snapshot: snapshot);
    final rendered = buf.toPlainText();
    expect(rendered, contains('3 / 3'));
    expect(rendered, contains('0.50x'));
    expect(rendered, contains('Charmander'));
    expect(rendered, contains('Masuda'));
  });

  test('AnalyticsView renders empty state and narrow terminal safely', () {
    final buf = TerminalBuffer(width: 45, height: 15);
    final ctx = TuiViewContext(
      buffer: buf,
      theme: TuiTheme.forStyle(TuiStyle.modern),
      uiLanguage: 'de',
      pokeLanguage: 'de',
      addHitbox: (_) {},
    );

    final empty = GlobalAnalyticsCalculator.calculate(
      dexes: const [],
      hunts: const [],
      catalog: const [],
      now: DateTime.utc(2026, 3, 15),
    );

    AnalyticsView.paint(ctx, y: 0, h: 12, snapshot: empty);
    final rendered = buf.toPlainText();
    expect(rendered, isNotEmpty);
  });

  test('AnalyticsView localizes headings and labels for non-DE/EN locales (fr and ja)', () {
    final snapshot = GlobalAnalyticsCalculator.calculate(
      dexes: [
        UserDex(
          id: 'd1',
          title: 'Living Dex',
          region: 'national',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: const ['1_normal'],
          shinyIds: const ['1_normal'],
          alphaIds: const [],
        ),
      ],
      hunts: [
        ShinyHunt(
          id: 'h1',
          title: 'Charmander',
          pokemonId: 4,
          pokemonName: 'Charmander',
          game: 'Scarlet',
          generation: 9.0,
          method: 'Masuda',
          baseOdds: 512.0,
          currentEncounters: 256,
          totalTimeSeconds: 900,
          status: 'completed',
          completedAt: DateTime.utc(2026, 3, 10),
          createdAt: DateTime.utc(2026, 3, 1),
          updatedAt: DateTime.utc(2026, 3, 10),
        ),
      ],
      catalog: [
        Pokemon(
          id: 1,
          nameDe: 'Bisasam',
          nameEn: 'Bulbasaur',
          hasGenderDifferences: false,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: 1,
          eggGroups: const [],
          weight: 6.9,
          speed: 45,
          forms: const [],
        ),
      ],
      now: DateTime.utc(2026, 3, 15),
    );

    final bufFr = TerminalBuffer(width: 110, height: 26);
    final ctxFr = TuiViewContext(
      buffer: bufFr,
      theme: TuiTheme.forStyle(TuiStyle.modern),
      uiLanguage: 'fr',
      pokeLanguage: 'fr',
      addHitbox: (_) {},
    );
    AnalyticsView.paint(ctxFr, y: 0, h: 24, snapshot: snapshot);
    final renderedFr = bufFr.toPlainText();
    expect(renderedFr, contains(CoreI18n.tr('fr', 'analytics_collector')));
    expect(renderedFr, contains(CoreI18n.tr('fr', 'analytics_shiny_luck')));
    expect(renderedFr, contains(CoreI18n.tr('fr', 'analytics_activity_12m')));
    expect(renderedFr, contains(CoreI18n.tr('fr', 'analytics_species')));
    expect(renderedFr, contains(CoreI18n.tr('fr', 'analytics_methods')));

    final bufJa = TerminalBuffer(width: 110, height: 26);
    final ctxJa = TuiViewContext(
      buffer: bufJa,
      theme: TuiTheme.forStyle(TuiStyle.modern),
      uiLanguage: 'ja',
      pokeLanguage: 'ja',
      addHitbox: (_) {},
    );
    AnalyticsView.paint(ctxJa, y: 0, h: 24, snapshot: snapshot);
    final renderedJa = bufJa.toPlainText();
    expect(renderedJa, contains(CoreI18n.tr('ja', 'analytics_collector')));
    expect(renderedJa, contains(CoreI18n.tr('ja', 'analytics_shiny_luck')));
    expect(renderedJa, contains(CoreI18n.tr('ja', 'analytics_activity_12m')));
    expect(renderedJa, contains(CoreI18n.tr('ja', 'analytics_species')));
    expect(renderedJa, contains(CoreI18n.tr('ja', 'analytics_methods')));
  });
}
