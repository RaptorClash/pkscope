import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_filter_state.dart';
import 'package:pkscope/screens/dex/widgets/dex_filter_bar.dart';

void main() {
  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  Widget buildTestWidget({
    required TextEditingController controller,
    String searchQuery = '',
    DexFilterState filterState = DexFilterState.empty,
    ValueChanged<String>? onSearchChanged,
    VoidCallback? onClearSearch,
    VoidCallback? onSearchHelp,
    ValueChanged<DexFilterState>? onFilterStateChanged,
    int? filteredCount = 10,
    int? totalCount = 151,
    double screenWidth = 390,
    double screenHeight = 800,
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(screenWidth, screenHeight)),
        child: Scaffold(
          body: DexFilterBar(
            searchBarKey: const Key('_searchBarKey'),
            searchController: controller,
            searchQuery: searchQuery,
            filterState: filterState,
            onSearchChanged: onSearchChanged ?? (_) {},
            onClearSearch: onClearSearch ?? () {},
            onSearchHelp: onSearchHelp ?? () {},
            onFilterStateChanged: onFilterStateChanged ?? (_) {},
            filteredCount: filteredCount,
            totalCount: totalCount,
          ),
        ),
      ),
    );
  }

  group('DexFilterBar Mobile (<760px)', () {
    testWidgets('Renders filled search field with clear & help icons and starts collapsed', (tester) async {
      final controller = TextEditingController(text: 'Pikachu');
      bool cleared = false;
      bool helpOpened = false;

      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        searchQuery: 'Pikachu',
        screenWidth: 390,
        onClearSearch: () => cleared = true,
        onSearchHelp: () => helpOpened = true,
      ));

      final textField = tester.widget<TextField>(find.byKey(const Key('_searchBarKey')));
      expect(textField.decoration?.filled, isTrue);
      expect(find.byIcon(Icons.clear), findsOneWidget);
      expect(find.byIcon(Icons.help_outline), findsOneWidget);

      // Chips start collapsed on mobile
      expect(find.text(t.filter_missing), findsNothing);
      expect(find.text(t.dex_filter_button), findsOneWidget);

      // Result counter IS visible because searchQuery is non-empty
      expect(find.text(t.dex_filter_results_count(shown: 10, total: 151)), findsOneWidget);

      await tester.tap(find.byIcon(Icons.clear));
      expect(cleared, isTrue);

      await tester.tap(find.byIcon(Icons.help_outline));
      expect(helpOpened, isTrue);
    });

    testWidgets('Expands chips on Filter toggle tap and renders badge count on 320px without overflow', (tester) async {
      final controller = TextEditingController();
      DexFilterState? latest;

      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 320,
        filterState: const DexFilterState(
          caughtFilter: DexCaughtFilter.missing,
          shinyOnly: true,
        ),
        onFilterStateChanged: (next) => latest = next,
      ));

      expect(tester.takeException(), isNull);
      // Badge shows 2 active filter dimensions
      expect(find.text('2'), findsOneWidget);

      // Expand
      await tester.tap(find.byKey(const Key('dex_filter_toggle_button')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(t.filter_missing), findsOneWidget);
      expect(find.text(t.filter_caught), findsOneWidget);
      expect(find.text(t.dex_filter_shiny), findsOneWidget);

      // Tapping Caught replaces Missing (mutually exclusive)
      await tester.tap(find.text(t.filter_caught));
      await tester.pump();
      expect(latest?.caughtFilter, DexCaughtFilter.caught);
      expect(latest?.shinyOnly, isTrue);
    });

    testWidgets('Opens Type multi-select bottom sheet on mobile and updates filter state', (tester) async {
      final controller = TextEditingController();
      DexFilterState? latest;

      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 390,
        onFilterStateChanged: (next) => latest = next,
      ));

      // Expand mobile chips
      await tester.tap(find.byKey(const Key('dex_filter_toggle_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.dex_filter_type));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.type_fire));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.type_water));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_done));
      await tester.pumpAndSettle();

      expect(latest?.types, {'fire', 'water'});
    });

    testWidgets('Preserves multi-select picker draft across MediaQuery rebuilds', (tester) async {
      final controller = TextEditingController();
      DexFilterState? latest;
      final sizeNotifier = ValueNotifier<Size>(const Size(390, 800));
      addTearDown(sizeNotifier.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<Size>(
          valueListenable: sizeNotifier,
          builder: (context, size, _) => MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: size),
              child: Scaffold(
                body: DexFilterBar(
                  searchBarKey: const Key('_searchBarKey'),
                  searchController: controller,
                  searchQuery: '',
                  filterState: DexFilterState.empty,
                  onSearchChanged: (_) {},
                  onClearSearch: () {},
                  onSearchHelp: () {},
                  onFilterStateChanged: (next) => latest = next,
                  filteredCount: 10,
                  totalCount: 151,
                ),
              ),
            ),
          ),
        ),
      );

      // Expand mobile chips and open Type picker bottom sheet
      await tester.tap(find.byKey(const Key('dex_filter_toggle_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_type));
      await tester.pumpAndSettle();

      // Select Fire, then simulate resize/rotation/keyboard inset rebuild
      await tester.tap(find.text(t.type_fire));
      await tester.pump();
      sizeNotifier.value = const Size(390, 700);
      await tester.pump();

      // Confirm selection is still preserved when tapping Done
      await tester.tap(find.text(t.dex_filter_done));
      await tester.pumpAndSettle();

      expect(latest?.types, {'fire'});
    });

    testWidgets('Shiny-Lock picker is scrollable without overflow on short landscape viewports', (tester) async {
      tester.view.physicalSize = const Size(480, 260);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = TextEditingController();
      DexFilterState? latest;

      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 480,
        screenHeight: 260,
        onFilterStateChanged: (next) => latest = next,
      ));

      await tester.tap(find.byKey(const Key('dex_filter_toggle_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(t.dex_filter_shiny_lock));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_shiny_lock));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text(t.dex_filter_shiny_lock_only));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_shiny_lock_only));
      await tester.pumpAndSettle();

      expect(latest?.shinyLockFilter, DexShinyLockFilter.lockedOnly);
    });
  });

  group('DexFilterBar Desktop (>=760px)', () {
    testWidgets('Shows chips inline, hides counter when inactive, shows counter & Reset when active', (tester) async {
      final controller = TextEditingController();

      // Inactive state: chips visible inline, counter & Reset hidden
      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 1280,
        searchQuery: '',
        filterState: DexFilterState.empty,
      ));

      expect(tester.takeException(), isNull);
      expect(find.text(t.filter_missing), findsOneWidget);
      expect(find.text(t.filter_caught), findsOneWidget);
      expect(find.text(t.dex_filter_shiny), findsOneWidget);
      expect(find.text(t.dex_filter_type), findsOneWidget);
      expect(find.text(t.dex_filter_gen), findsOneWidget);
      expect(find.text(t.dex_filter_forms), findsOneWidget);
      expect(find.text(t.dex_filter_shiny_lock), findsOneWidget);
      expect(find.text(t.dex_filter_reset), findsNothing);
      expect(find.text(t.dex_filter_results_count(shown: 10, total: 151)), findsNothing);

      // Active state: counter & Reset visible, dynamic chip labels formatted
      bool cleared = false;
      DexFilterState? resetState;
      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 1280,
        searchQuery: '',
        filterState: const DexFilterState(
          types: {'fire', 'water'},
          generations: {1, 2, 3},
          formCategories: {DexFormFilterCategory.mega},
          shinyLockFilter: DexShinyLockFilter.unlockedOnly,
        ),
        onClearSearch: () => cleared = true,
        onFilterStateChanged: (next) => resetState = next,
      ));

      expect(find.text('${t.dex_filter_type}: ${t.type_fire} (+1)'), findsOneWidget);
      expect(find.text('${t.dex_filter_gen} 1, 2 (+1)'), findsOneWidget);
      expect(find.text('${t.dex_filter_forms}: ${t.dex_filter_form_mega}'), findsOneWidget);
      expect(find.text(t.dex_filter_shiny_lock_unlocked), findsOneWidget);
      expect(find.text(t.dex_filter_results_count(shown: 10, total: 151)), findsOneWidget);

      await tester.tap(find.text(t.dex_filter_reset));
      await tester.pump();
      expect(cleared, isTrue);
      expect(resetState, DexFilterState.empty);
    });

    testWidgets('Opens Gen, Forms, and Shiny-Lock pickers on desktop', (tester) async {
      final controller = TextEditingController();
      DexFilterState? latest;

      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 1280,
        onFilterStateChanged: (next) => latest = next,
      ));

      // Gen picker
      await tester.tap(find.text(t.dex_filter_gen));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gen 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_done));
      await tester.pumpAndSettle();
      expect(latest?.generations, {1});

      // Forms picker
      await tester.tap(find.text(t.dex_filter_forms));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_form_regional));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_done));
      await tester.pumpAndSettle();
      expect(latest?.formCategories, {DexFormFilterCategory.regional});

      // Shiny-Lock 3-state picker
      await tester.tap(find.text(t.dex_filter_shiny_lock));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.dex_filter_shiny_lock_only));
      await tester.pumpAndSettle();
      expect(latest?.shinyLockFilter, DexShinyLockFilter.lockedOnly);
    });

    testWidgets('Localizes chip labels when switching locale to EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

      final controller = TextEditingController();
      await tester.pumpWidget(buildTestWidget(
        controller: controller,
        screenWidth: 1280,
      ));

      expect(find.text('Missing'), findsOneWidget);
      expect(find.text('Caught'), findsOneWidget);
      expect(find.text('Type'), findsOneWidget);
      expect(find.text('Forms'), findsOneWidget);
    });
  });
}
