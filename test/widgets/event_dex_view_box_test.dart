import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/dex/dex_box_view.dart';
import 'package:pkscope/screens/dex/dex_screen.dart';
import 'package:pkscope/widgets/event_dex/event_dex_view.dart';
import 'package:pkscope_core/models.dart' show EventDistribution;
import 'package:provider/provider.dart';

class _FakeDexProvider extends DexProvider {
  _FakeDexProvider() : super();

  final List<UserDex> _fakeDexes = [];
  final List<UserDex> savedDexes = [];

  @override
  List<UserDex> get userDexes => _fakeDexes;

  @override
  Future<void> saveUserDexAndSync(UserDex dex) async {
    savedDexes.add(dex);
    final idx = _fakeDexes.indexWhere((d) => d.id == dex.id);
    if (idx >= 0) {
      _fakeDexes[idx] = dex;
    } else {
      _fakeDexes.add(dex);
    }
    notifyListeners();
  }
}

Pokemon _makePoke(int id, String nameDe, String nameEn) => Pokemon(
  id: id,
  nameDe: nameDe,
  nameEn: nameEn,
  hasGenderDifferences: false,
  genderRate: -1,
  captureRate: 45,
  evolutionChainId: id,
  eggGroups: const [],
  weight: 10,
  speed: 60,
  forms: [
    PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 1,
      imageId: id,
      types: const ['normal'],
      exclusiveRegions: const [],
    ),
  ],
);

EventDistribution _makeEvent(int index, {int pokemonId = 25, String category = 'MAIN_GEN9'}) {
  return EventDistribution(
    eventId: 'ev_$index',
    pokemonId: pokemonId,
    form: 'normal',
    generation: 9,
    category: category,
    regionCode: 'GLOBAL',
    distributionType: 'WIFI',
    titleDe: 'Event $index',
    titleEn: 'Event $index',
    otName: 'PKScope',
    trainerId: '00001',
    level: 50,
    pokeball: 'cherish',
    shinyType: 'shiny_possible',
    gameVersions: 'SV',
    lifecycleStatus: 'active',
  );
}

void main() {
  final samplePokemon = [
    _makePoke(25, 'Pikachu', 'Pikachu'),
    _makePoke(151, 'Mew', 'Mew'),
  ];

  Widget wrap(Widget child, {DexProvider? provider, Size size = const Size(800, 600)}) {
    final settings = SettingsProvider();
    final content = MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(home: Scaffold(body: child)),
    );
    return TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          if (provider != null)
            ChangeNotifierProvider<DexProvider>.value(value: provider),
        ],
        child: content,
      ),
    );
  }

  group('EventDexView.buildEventBoxes', () {
    test('packs events into 30-slot boxes with crossAxisCount 6 grouped by category or pokemon', () {
      final events = List.generate(35, (i) => _makeEvent(i + 1, pokemonId: i.isEven ? 25 : 151));
      final pokemonById = {for (final p in samplePokemon) p.id: p};

      final byEventDex = UserDex.fallback('ev-1').copyWith(
        region: 'event_dex',
        eventViewMode: 'by_event',
      );
      final boxesByEvent = EventDexView.buildEventBoxes(
        events: events,
        pokemonById: pokemonById,
        dex: byEventDex,
        languageCode: 'en',
        hasActiveAdHocFilters: false,
      );
      expect(boxesByEvent.length, 2);
      expect(boxesByEvent[0].crossAxisCount, 6);
      expect(boxesByEvent[0].entries.length, 30);
      expect(boxesByEvent[1].entries.length, 5);
      expect(boxesByEvent[0].title, contains('1/2'));
      expect(boxesByEvent[1].title, contains('2/2'));

      final byPokeDex = byEventDex.copyWith(eventViewMode: 'by_pokemon');
      final boxesByPoke = EventDexView.buildEventBoxes(
        events: events,
        pokemonById: pokemonById,
        dex: byPokeDex,
        languageCode: 'de',
        hasActiveAdHocFilters: false,
      );
      expect(boxesByPoke.length, 2);
      expect(boxesByPoke[0].title, contains('#25 Pikachu'));
      expect(boxesByPoke[1].title, contains('#151 Mew'));
    });

    test('resolves saved customBoxes when no ad-hoc filters are active', () {
      final ev1 = _makeEvent(1, pokemonId: 25);
      final ev2 = _makeEvent(2, pokemonId: 151);
      final pokemonById = {for (final p in samplePokemon) p.id: p};
      final dex = UserDex.fallback('ev-custom').copyWith(
        region: 'event_dex',
        customBoxes: [
          CustomBoxState(
            title: 'My Event Vault',
            regionKey: 'event_custom',
            columns: 6,
            rows: 5,
            pokemonIds: [ev2.dexUniqueId, '', ev1.dexUniqueId],
          ),
        ],
      );

      final customBoxes = EventDexView.buildEventBoxes(
        events: [ev1, ev2],
        pokemonById: pokemonById,
        dex: dex,
        languageCode: 'en',
        hasActiveAdHocFilters: false,
      );
      expect(customBoxes.length, 1);
      expect(customBoxes.single.title, 'My Event Vault');
      expect(customBoxes.single.entries[0].uniqueId, ev2.dexUniqueId);
      expect(customBoxes.single.entries[1].uniqueId, isEmpty);
      expect(customBoxes.single.entries[2].uniqueId, ev1.dexUniqueId);

      // With active ad-hoc filters, fall back to dynamic packing of filtered events
      final filteredBoxes = EventDexView.buildEventBoxes(
        events: [ev1],
        pokemonById: pokemonById,
        dex: dex,
        languageCode: 'en',
        hasActiveAdHocFilters: true,
      );
      expect(filteredBoxes.single.title, contains('Event Box'));
      expect(filteredBoxes.single.entries.length, 1);
    });
  });

  group('EventDexView real DexBoxView widget integration', () {
    testWidgets('renders real DexBoxView with PageView when Box layout is toggled', (tester) async {
      await LocaleSettings.setLocale(AppLocale.de);
      final provider = _FakeDexProvider();
      addTearDown(provider.dispose);
      final events = List.generate(32, (i) => _makeEvent(i + 1, pokemonId: i.isEven ? 25 : 151));
      final dex = UserDex.fallback('ev-box').copyWith(
        region: 'event_dex',
        eventViewMode: 'by_event',
      );

      await tester.pumpWidget(
        wrap(
          EventDexView(
            dex: dex,
            events: events,
            allPokemon: samplePokemon,
            instances: const [],
            showEventsGalleryLinks: true,
            languageCode: 'de',
            provider: provider,
            onToggleCaught: (_) {},
            onToggleShiny: (_) {},
            onToggleLanguage: (_, _) {},
            onChangeViewMode: (_) {},
            onUpdateFilters: ({regions, categories, types}) {},
            onRefreshFeed: () async {},
            onOpenInstances: (_) {},
          ),
          provider: provider,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(DexBoxView), findsNothing);
      await tester.tap(find.byKey(const Key('event_layout_box_btn')));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(DexBoxView), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.textContaining('Event Box 1/2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly at 320x480 and landscape 800x400 with zero overflow and empty state', (tester) async {
      await LocaleSettings.setLocale(AppLocale.de);
      final provider = _FakeDexProvider();
      addTearDown(provider.dispose);
      final events = [_makeEvent(1, pokemonId: 25), _makeEvent(2, pokemonId: 151)];
      final dex = UserDex.fallback('ev-resp').copyWith(region: 'event_dex');

      for (final size in const [Size(320, 480), Size(800, 400)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          wrap(
            EventDexView(
              dex: dex,
              events: events,
              allPokemon: samplePokemon,
              instances: const [],
              showEventsGalleryLinks: false,
              languageCode: 'de',
              provider: provider,
              onToggleCaught: (_) {},
              onToggleShiny: (_) {},
              onToggleLanguage: (_, _) {},
              onChangeViewMode: (_) {},
              onUpdateFilters: ({regions, categories, types}) {},
              onRefreshFeed: () async {},
              onOpenInstances: (_) {},
            ),
            provider: provider,
            size: size,
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byKey(const Key('event_layout_box_btn')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(DexBoxView), findsOneWidget);
        expect(tester.takeException(), isNull);

        await LocaleSettings.setLocale(AppLocale.en);
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        await LocaleSettings.setLocale(AppLocale.de);
      }

      // Empty state
      await tester.pumpWidget(
        wrap(
          EventDexView(
            dex: dex,
            events: const [],
            allPokemon: samplePokemon,
            instances: const [],
            showEventsGalleryLinks: false,
            languageCode: 'de',
            provider: provider,
            onToggleCaught: (_) {},
            onToggleShiny: (_) {},
            onToggleLanguage: (_, _) {},
            onChangeViewMode: (_) {},
            onUpdateFilters: ({regions, categories, types}) {},
            onRefreshFeed: () async {},
            onOpenInstances: (_) {},
          ),
          provider: provider,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(t.event_dex_empty), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves saved customBoxes when permanent dex-level filters are set', (tester) async {
      await LocaleSettings.setLocale(AppLocale.en);
      final provider = _FakeDexProvider();
      addTearDown(provider.dispose);
      const euEvent = EventDistribution(
        eventId: 'ev_eu_1',
        pokemonId: 25,
        form: 'normal',
        generation: 9,
        category: 'MAIN_GEN9',
        regionCode: 'EU',
        distributionType: 'WIFI',
        titleDe: 'EU Event 1',
        titleEn: 'EU Event 1',
        otName: 'PKScope',
        trainerId: '00001',
        level: 50,
        pokeball: 'cherish',
        shinyType: 'shiny_possible',
        gameVersions: 'SV',
        lifecycleStatus: 'active',
      );
      final dex = UserDex.fallback('ev-eu-custom').copyWith(
        region: 'event_dex',
        eventRegions: const ['EU'],
        eventCategories: const ['MAIN_GEN9'],
        customBoxes: [
          CustomBoxState(
            title: 'Custom EU Box',
            regionKey: 'event_dex',
            columns: 6,
            rows: 5,
            pokemonIds: [euEvent.dexUniqueId, ...List.filled(29, '')],
          ),
        ],
      );

      await tester.pumpWidget(
        wrap(
          EventDexView(
            dex: dex,
            events: const [euEvent],
            allPokemon: samplePokemon,
            instances: const [],
            showEventsGalleryLinks: false,
            languageCode: 'en',
            provider: provider,
            onToggleCaught: (_) {},
            onToggleShiny: (_) {},
            onToggleLanguage: (_, _) {},
            onChangeViewMode: (_) {},
            onUpdateFilters: ({regions, categories, types}) {},
            onRefreshFeed: () async {},
            onOpenInstances: (_) {},
          ),
          provider: provider,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('event_layout_box_btn')));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(DexBoxView), findsOneWidget);
      expect(find.text('Custom EU Box'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('initializes directly in box view when dex viewMode is box', (tester) async {
      await LocaleSettings.setLocale(AppLocale.en);
      final provider = _FakeDexProvider();
      addTearDown(provider.dispose);
      final events = [_makeEvent(1, pokemonId: 25), _makeEvent(2, pokemonId: 151)];
      final dex = UserDex.fallback('ev-initial-box').copyWith(
        region: 'event_dex',
        viewMode: 'box',
      );

      await tester.pumpWidget(
        wrap(
          EventDexView(
            dex: dex,
            events: events,
            allPokemon: samplePokemon,
            instances: const [],
            showEventsGalleryLinks: false,
            languageCode: 'en',
            provider: provider,
            onToggleCaught: (_) {},
            onToggleShiny: (_) {},
            onToggleLanguage: (_, _) {},
            onChangeViewMode: (_) {},
            onUpdateFilters: ({regions, categories, types}) {},
            onRefreshFeed: () async {},
            onOpenInstances: (_) {},
          ),
          provider: provider,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(DexBoxView), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('appends newly added unplaced events when customBoxes is non-empty', () {
      final ev1 = _makeEvent(1, pokemonId: 25);
      final ev2 = _makeEvent(2, pokemonId: 151);
      final ev3 = _makeEvent(3, pokemonId: 25);
      final pokemonById = {for (final p in samplePokemon) p.id: p};
      final dex = UserDex.fallback('ev-unplaced').copyWith(
        region: 'event_dex',
        customBoxes: [
          CustomBoxState(
            title: 'My Event Vault',
            regionKey: 'event_custom',
            columns: 6,
            rows: 5,
            pokemonIds: [ev2.dexUniqueId, '', ev1.dexUniqueId],
          ),
        ],
      );

      final boxes = EventDexView.buildEventBoxes(
        events: [ev1, ev2, ev3],
        pokemonById: pokemonById,
        dex: dex,
        languageCode: 'en',
        hasActiveAdHocFilters: false,
      );

      expect(boxes.length, 2);
      expect(boxes[0].title, 'My Event Vault');
      expect(boxes[0].entries[0].uniqueId, ev2.dexUniqueId);
      expect(boxes[0].entries[1].uniqueId, isEmpty);
      expect(boxes[0].entries[2].uniqueId, ev1.dexUniqueId);
      expect(boxes[1].entries.map((e) => e.uniqueId), [ev3.dexUniqueId]);
    });

    testWidgets('disables edit mode and guards move/swap when ad-hoc filter is active', (tester) async {
      await LocaleSettings.setLocale(AppLocale.en);
      final provider = _FakeDexProvider();
      addTearDown(provider.dispose);
      final ev1 = _makeEvent(1, pokemonId: 25);
      final ev2 = _makeEvent(2, pokemonId: 151);
      final dex = UserDex.fallback('ev-filter-guard').copyWith(
        region: 'event_dex',
        viewMode: 'box',
      );
      final savedBoxesCalls = <List<CustomBoxState>>[];

      await tester.pumpWidget(
        wrap(
          EventDexView(
            dex: dex,
            events: [ev1, ev2],
            allPokemon: samplePokemon,
            instances: const [],
            showEventsGalleryLinks: false,
            languageCode: 'en',
            provider: provider,
            isEditMode: true,
            onSaveCustomBoxes: savedBoxesCalls.add,
            onToggleCaught: (_) {},
            onToggleShiny: (_) {},
            onToggleLanguage: (_, _) {},
            onChangeViewMode: (_) {},
            onUpdateFilters: ({regions, categories, types}) {},
            onRefreshFeed: () async {},
            onOpenInstances: (_) {},
          ),
          provider: provider,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Out-of-bounds sourceSlotIndex with no ad-hoc filter must not throw RangeError
      final unfilteredBoxView = tester.widget<DexBoxView>(find.byType(DexBoxView));
      expect(unfilteredBoxView.isEditMode, isTrue);
      expect(unfilteredBoxView.isSearchActive, isFalse);
      expect(
        () => unfilteredBoxView.actionDelegate.onMovePokemonWithSource(
          ev1.dexUniqueId,
          0,
          1,
          0,
          999,
        ),
        returnsNormally,
      );
      expect(
        () => unfilteredBoxView.actionDelegate.onSwapPokemonWithSource(
          ev1.dexUniqueId,
          0,
          1,
          0,
          999,
        ),
        returnsNormally,
      );
      expect(savedBoxesCalls, isEmpty);

      // Enter an ad-hoc search query so only Event 1 matches
      await tester.enterText(find.byKey(const Key('event_filter_search')), 'Event 1');
      await tester.pump(const Duration(milliseconds: 200));

      final filteredBoxView = tester.widget<DexBoxView>(find.byType(DexBoxView));
      expect(filteredBoxView.isEditMode, isFalse);
      expect(filteredBoxView.isSearchActive, isTrue);

      filteredBoxView.actionDelegate.onMovePokemonWithSource(
        ev1.dexUniqueId,
        0,
        1,
        0,
        0,
      );
      filteredBoxView.actionDelegate.onSwapPokemonWithSource(
        ev1.dexUniqueId,
        0,
        1,
        0,
        0,
      );
      expect(savedBoxesCalls, isEmpty);
      expect(provider.savedDexes, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DexScreen persists event_dex viewMode when toggling layout chips', (tester) async {
      await LocaleSettings.setLocale(AppLocale.en);
      final provider = _FakeDexProvider();
      addTearDown(provider.dispose);
      final settings = SettingsProvider();
      addTearDown(settings.dispose);

      final ev1 = _makeEvent(1, pokemonId: 25);
      final dex = UserDex.fallback('ev-persist-view').copyWith(
        region: 'event_dex',
        title: 'Event Dex Persist',
        viewMode: 'list',
      );
      provider.userDexes.add(dex);
      provider.eventDistributions.add(ev1);
      provider.allPokemon.addAll(samplePokemon);

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<DexProvider>.value(value: provider),
            ],
            child: MaterialApp(
              home: DexScreen(
                initialDex: dex,
                pokemonList: samplePokemon,
              ),
            ),
          ),
        ),
      );
      // Let DexScreen._initializeDataAsync settle cleanly (no real DB in this test)
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      await tester.tap(find.byKey(const Key('event_layout_box_btn')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(provider.savedDexes, isNotEmpty);
      expect(provider.savedDexes.last.viewMode, 'box');

      await tester.tap(find.byKey(const Key('event_layout_grid_btn')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(provider.savedDexes.last.viewMode, 'list');
      expect(tester.takeException(), isNull);
    });
  });
}
