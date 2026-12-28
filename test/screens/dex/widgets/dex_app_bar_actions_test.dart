import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/screens/dex/widgets/dex_app_bar_actions.dart';

class _FakeShinyHuntProvider extends ChangeNotifier implements ShinyHuntProvider {
  final List<ShinyHunt> _active;
  _FakeShinyHuntProvider(this._active);

  @override
  List<ShinyHunt> get activeHunts => _active;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ShinyHunt _makeActiveHunt(int id) {
  final now = DateTime(2026, 1, 1);
  return ShinyHunt(
    id: 'hunt_$id',
    title: 'Hunt $id',
    pokemonId: id,
    pokemonName: 'Test$id',
    targetDexId: 'dex_1',
    targetUniqueId: '${id}_normal',
    game: 'sv',
    generation: 9,
    method: 'random_encounter',
    baseOdds: 4096,
    currentEncounters: 10,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  Widget buildTestWidget({
    bool isEditMode = false,
    int selectedCount = 0,
    bool isBoxView = false,
    bool separateForms = false,
    String title = 'National Living Dex',
    double screenWidth = 390,
    List<ShinyHunt> activeHunts = const [],
    bool provideHuntProvider = false,
    VoidCallback? onDeleteSelected,
    VoidCallback? onAddPokemon,
    VoidCallback? onCancelEditMode,
    VoidCallback? onSaveEditMode,
    VoidCallback? onToggleEditMode,
    VoidCallback? onOpenStats,
    VoidCallback? onShareCard,
    VoidCallback? onOpenBoxSettings,
    VoidCallback? onOpenRouteTracker,
    VoidCallback? onOpenShinyHunts,
    VoidCallback? onOpenDesktopTracker,
    VoidCallback? onOpenMobileScanner,
    VoidCallback? onToggleView,
    VoidCallback? onToggleSeparateForms,
    VoidCallback? onOpenSortSettings,
    VoidCallback? onOpenIgnoredList,
    VoidCallback? onDownloadDexImages,
    VoidCallback? onDeleteDex,
  }) {
    final appBar = AppBar(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        DexAppBarActions(
          isEditMode: isEditMode,
          selectedCount: selectedCount,
          isBoxView: isBoxView,
          separateForms: separateForms,
          viewToggleActionKey: const Key('_viewToggleActionKey'),
          statsActionKey: const Key('_statsActionKey'),
          toolsMenuKey: const Key('_toolsMenuKey'),
          onDeleteSelected: onDeleteSelected,
          onAddPokemon: onAddPokemon,
          onCancelEditMode: onCancelEditMode,
          onSaveEditMode: onSaveEditMode,
          onToggleEditMode: onToggleEditMode,
          onOpenStats: onOpenStats,
          onShareCard: onShareCard,
          onOpenBoxSettings: onOpenBoxSettings,
          onOpenRouteTracker: onOpenRouteTracker,
          onOpenShinyHunts: onOpenShinyHunts,
          onOpenDesktopTracker: onOpenDesktopTracker,
          onOpenMobileScanner: onOpenMobileScanner,
          onToggleView: onToggleView,
          onToggleSeparateForms: onToggleSeparateForms,
          onOpenSortSettings: onOpenSortSettings,
          onOpenIgnoredList: onOpenIgnoredList,
          onDownloadDexImages: onDownloadDexImages,
          onDeleteDex: onDeleteDex,
        ),
      ],
    );

    Widget content = MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(screenWidth, 800)),
        child: Scaffold(appBar: appBar),
      ),
    );

    if (provideHuntProvider) {
      content = ChangeNotifierProvider<ShinyHuntProvider>.value(
        value: _FakeShinyHuntProvider(activeHunts),
        child: content,
      );
    }
    return content;
  }

  group('DexAppBarActions Mobile (<760px)', () {
    testWidgets('Shows exactly 3 compact actions and no overflow on 320px & 390px', (tester) async {
      for (final width in [320.0, 390.0]) {
        bool viewToggled = false;
        bool statsOpened = false;

        await tester.pumpWidget(buildTestWidget(
          screenWidth: width,
          isBoxView: false,
          onToggleView: () => viewToggled = true,
          onOpenStats: () => statsOpened = true,
          onShareCard: () {},
          onToggleEditMode: () {},
          onOpenBoxSettings: () {},
          onOpenRouteTracker: () {},
          onOpenShinyHunts: () {},
          onOpenMobileScanner: () {},
          onToggleSeparateForms: () {},
          onOpenSortSettings: () {},
          onOpenIgnoredList: () {},
          onDownloadDexImages: () {},
        ));

        expect(tester.takeException(), isNull, reason: 'Overflow at width=$width');

        // Only 3 direct AppBar action buttons
        expect(find.byKey(const Key('_viewToggleActionKey')), findsOneWidget);
        expect(find.byKey(const Key('_statsActionKey')), findsOneWidget);
        expect(find.byKey(const Key('_toolsMenuKey')), findsOneWidget);

        // Old crowded buttons must NOT sit directly in the AppBar
        expect(find.byIcon(Icons.share), findsNothing);
        expect(find.byIcon(Icons.checklist), findsNothing);
        expect(find.byIcon(Icons.edit_note), findsNothing);
        expect(find.byIcon(Icons.location_on), findsNothing);
        expect(find.byIcon(Icons.auto_awesome), findsNothing);
        expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);

        await tester.tap(find.byKey(const Key('_viewToggleActionKey')));
        expect(viewToggled, isTrue);

        await tester.tap(find.byKey(const Key('_statsActionKey')));
        expect(statsOpened, isTrue);
      }
    });

    testWidgets('Tools button shows active Shiny Hunt badge and opens grouped bottom sheet', (tester) async {
      final called = <String>[];

      await tester.pumpWidget(buildTestWidget(
        screenWidth: 390,
        provideHuntProvider: true,
        activeHunts: [_makeActiveHunt(1), _makeActiveHunt(2)],
        onToggleSeparateForms: () => called.add('forms'),
        onOpenSortSettings: () => called.add('sort'),
        onOpenIgnoredList: () => called.add('ignored'),
        onShareCard: () => called.add('share'),
        onOpenRouteTracker: () => called.add('route'),
        onOpenShinyHunts: () => called.add('hunts'),
        onOpenMobileScanner: () => called.add('mobile_scanner'),
        onDownloadDexImages: () => called.add('offline_images'),
        onToggleEditMode: () => called.add('edit_content'),
        onOpenBoxSettings: () => called.add('box_editor'),
      ));

      // Badge on Tools button shows '2'
      final toolsFinder = find.byKey(const Key('_toolsMenuKey'));
      expect(find.descendant(of: toolsFinder, matching: find.text('2')), findsOneWidget);

      // Open Bottom Sheet
      await tester.tap(toolsFinder);
      await tester.pumpAndSettle();

      // Header + 3 grouped sections
      expect(find.text(t.dex_tools_sheet_title), findsOneWidget);
      expect(find.text(t.dex_tools_group_view), findsOneWidget);
      expect(find.text(t.dex_tools_group_tools), findsOneWidget);
      expect(find.text(t.dex_tools_group_manage), findsOneWidget);

      // Tap Shiny Hunts entry (badge visible inside sheet too)
      await tester.ensureVisible(find.text(t.shiny_hunt_badge_tooltip));
      await tester.tap(find.text(t.shiny_hunt_badge_tooltip));
      await tester.pumpAndSettle();
      expect(called, contains('hunts'));

      // Re-open and tap Box Content Edit
      await tester.tap(toolsFinder);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(t.box_edit_manage_content));
      await tester.tap(find.text(t.box_edit_manage_content));
      await tester.pumpAndSettle();
      expect(called, contains('edit_content'));

      // Re-open and tap Ignored List
      await tester.tap(toolsFinder);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(t.ignored_list_title));
      await tester.tap(find.text(t.ignored_list_title));
      await tester.pumpAndSettle();
      expect(called, contains('ignored'));
    });

    testWidgets('View toggle switches icon when isBoxView is true', (tester) async {
      await tester.pumpWidget(buildTestWidget(
        screenWidth: 390,
        isBoxView: true,
        onToggleView: () {},
        onOpenStats: () {},
      ));
      expect(find.byIcon(Icons.list), findsOneWidget);
      expect(find.byIcon(Icons.grid_view), findsNothing);
    });
  });

  group('DexAppBarActions Desktop (>=760px)', () {
    testWidgets('Shows compact labeled actions and grouped Tools popup menu', (tester) async {
      final called = <String>[];

      await tester.pumpWidget(buildTestWidget(
        screenWidth: 1280,
        isBoxView: false,
        provideHuntProvider: true,
        activeHunts: [_makeActiveHunt(25)],
        onToggleView: () => called.add('view'),
        onOpenStats: () => called.add('stats'),
        onToggleSeparateForms: () => called.add('forms'),
        onOpenSortSettings: () => called.add('sort'),
        onOpenIgnoredList: () => called.add('ignored'),
        onShareCard: () => called.add('share'),
        onOpenRouteTracker: () => called.add('route'),
        onOpenShinyHunts: () => called.add('hunts'),
        onOpenDesktopTracker: () => called.add('desktop_tracker'),
        onDownloadDexImages: () => called.add('offline_images'),
        onToggleEditMode: () => called.add('edit_content'),
        onOpenBoxSettings: () => called.add('box_editor'),
      ));

      expect(tester.takeException(), isNull);
      expect(find.text(t.dex_view_box_short), findsOneWidget);
      expect(find.text(t.dex_stats_short), findsOneWidget);
      expect(find.text(t.dex_tools_button), findsOneWidget);
      expect(find.descendant(
        of: find.byKey(const Key('_toolsMenuKey')),
        matching: find.text('1'),
      ), findsOneWidget);

      await tester.tap(find.text(t.dex_view_box_short));
      expect(called, contains('view'));

      await tester.tap(find.text(t.dex_stats_short));
      expect(called, contains('stats'));

      await tester.tap(find.byKey(const Key('_toolsMenuKey')));
      await tester.pumpAndSettle();

      expect(find.text(t.dex_tools_group_view), findsOneWidget);
      expect(find.text(t.dex_tools_group_tools), findsOneWidget);
      expect(find.text(t.dex_tools_group_manage), findsOneWidget);

      await tester.tap(find.text(t.scanner_home_desktop_only));
      await tester.pumpAndSettle();
      expect(called, contains('desktop_tracker'));
    });

    testWidgets('Localizes labels dynamically on runtime locale switch DE <-> EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

      bool mobileClicked = false;
      await tester.pumpWidget(buildTestWidget(
        screenWidth: 1280,
        onToggleView: () {},
        onOpenStats: () {},
        onOpenMobileScanner: () => mobileClicked = true,
      ));

      expect(find.text('Box View'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('Tools'), findsOneWidget);

      await tester.tap(find.byKey(const Key('_toolsMenuKey')));
      await tester.pumpAndSettle();

      final cameraFinder = find.text('Camera tracker');
      expect(cameraFinder, findsOneWidget);
      await tester.tap(cameraFinder);
      await tester.pumpAndSettle();
      expect(mobileClicked, isTrue);
    });
  });

  group('DexAppBarActions Edit Mode', () {
    testWidgets('Renders edit mode actions and dispatches clicks', (tester) async {
      bool deleteClicked = false;
      bool addClicked = false;
      bool cancelClicked = false;
      bool saveClicked = false;

      await tester.pumpWidget(buildTestWidget(
        isEditMode: true,
        selectedCount: 3,
        onDeleteSelected: () => deleteClicked = true,
        onAddPokemon: () => addClicked = true,
        onCancelEditMode: () => cancelClicked = true,
        onSaveEditMode: () => saveClicked = true,
      ));

      await tester.tap(find.byIcon(Icons.delete));
      expect(deleteClicked, isTrue);
      await tester.tap(find.byIcon(Icons.add));
      expect(addClicked, isTrue);
      await tester.tap(find.byIcon(Icons.close));
      expect(cancelClicked, isTrue);
      await tester.tap(find.byIcon(Icons.check));
      expect(saveClicked, isTrue);
    });

    testWidgets('Does not show delete icon in edit mode when selectedCount is 0', (tester) async {
      await tester.pumpWidget(buildTestWidget(
        isEditMode: true,
        selectedCount: 0,
      ));

      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });
  });
}
