import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_filter_state.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/dex/dex_list_view.dart';
import 'package:pkscope/screens/dex/widgets/box_view/dex_box_header.dart';
import 'package:pkscope/screens/dex/widgets/dex_batch_action_bar.dart';
import 'package:pkscope/screens/dex/widgets/dex_filter_bar.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

DexDisplayEntry _buildEntry(int id, String name, {int chainId = 1}) {
  final form = PokemonForm(
    name: 'normal',
    formType: 'normal',
    minGen: 1,
    imageId: id,
    types: const ['normal'],
    exclusiveRegions: const [],
  );
  return DexDisplayEntry(
    pokemon: Pokemon(
      id: id,
      nameDe: name,
      nameEn: name,
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 45,
      evolutionChainId: chainId,
      eggGroups: const [],
      weight: 10.0,
      speed: 50,
      forms: [form],
    ),
    uniqueId: '$id',
    displaySuffix: '',
    imageUrl: '',
    form: form,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  group('Batch Multi-Select UI widgets', () {
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSync;
    late DexProvider dexProvider;
    late SettingsProvider settingsProvider;
    late UserDex dex;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      LocaleSettings.setLocale(AppLocale.de);
      mockDb = MockDatabaseService();
      mockSync = MockSyncCoordinator();

      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockSync.triggerAutoUpload()).thenReturn(null);
      when(() => mockSync.dispose()).thenReturn(null);
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any())).thenAnswer((_) async {});

      dexProvider = DexProvider(databaseService: mockDb, syncCoordinator: mockSync);
      await dexProvider.initialized;
      settingsProvider = SettingsProvider();

      dex = UserDex(
        id: 'nat',
        title: 'National',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      dexProvider.addUserDexForTesting(dex);
    });

    tearDown(() {
      dexProvider.dispose();
    });

    testWidgets('DexListView toggles batch selection on tap in batch mode', (tester) async {
      final entries = [_buildEntry(1, 'Bisasam'), _buildEntry(2, 'Bisaknosp')];
      final toggled = <String>[];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DexListView(
                displayList: entries,
                liveDex: dex,
                provider: dexProvider,
                isBatchSelectMode: true,
                selectedBatchIds: const {'1'},
                onToggleBatchSelect: (uid, {required bool isRangeSelect}) {
                  toggled.add(uid);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('batch_check_1')), findsOneWidget);
      await tester.tap(find.text('Bisaknosp'));
      await tester.pump();
      expect(toggled, ['2']);
    });

    testWidgets('DexBoxHeader selects box in batch mode instead of toggling caught status', (tester) async {
      final box = BoxData('Box 1', 'kanto', [_buildEntry(1, 'Bisasam'), _buildEntry(2, 'Bisaknosp')], 6);
      bool boxSelected = false;
      final pageController = PageController();
      addTearDown(pageController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                DexBoxHeader(
                  box: box,
                  boxIndex: 0,
                  totalBoxes: 1,
                  liveDex: dex,
                  provider: dexProvider,
                  pageController: pageController,
                  separateForms: true,
                  isSearchActive: false,
                  matchIndices: const [],
                  isDragging: false,
                  isBatchSelectMode: true,
                  selectedBatchIds: const {},
                  onTriggerPageTurn: (_) {},
                  onQuickNavPressed: () {},
                  onToggleBoxBatchSelect: (_, _) => boxSelected = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(IconButton).at(1));
      await tester.pump();
      expect(boxSelected, isTrue);
      expect(dex.caughtIds, isEmpty);
    });

    testWidgets('DexBatchActionBar fits cleanly on 320x480 narrow screen and switches locale', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      int expandCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: DexBatchActionBar(
              selectedCount: 3,
              showShinyAction: true,
              showAlphaAction: true,
              onSelectAllVisible: () {},
              onClearSelection: () {},
              onExpandEvoLine: () => expandCalls++,
              onMarkCaught: () {},
              onUnmarkCaught: () {},
              onMarkShiny: () {},
              onMarkAlpha: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('3'), findsWidgets);
      await tester.ensureVisible(find.byKey(const Key('batch_expand_evo_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('batch_expand_evo_button')));
      expect(expandCalls, 1);

      LocaleSettings.setLocale(AppLocale.en);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: DexBatchActionBar(
              selectedCount: 3,
              showShinyAction: true,
              showAlphaAction: true,
              onSelectAllVisible: () {},
              onClearSelection: () {},
              onExpandEvoLine: () => expandCalls++,
              onMarkCaught: () {},
              onUnmarkCaught: () {},
              onMarkShiny: () {},
              onMarkAlpha: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 selected'), findsOneWidget);
    });

    testWidgets('DexFilterBar shows quick-action menu when filter is active on narrow viewport', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = TextEditingController(text: 'glu');
      addTearDown(ctrl.dispose);
      bool checkCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DexFilterBar(
              searchController: ctrl,
              searchQuery: 'glu',
              filterState: DexFilterState.empty,
              filteredCount: 3,
              totalCount: 100,
              onSearchChanged: (_) {},
              onClearSearch: () {},
              onSearchHelp: () {},
              onFilterStateChanged: (_) {},
              onToggleBatchSelectMode: () {},
              onQuickCheckFiltered: () => checkCalled = true,
              onQuickUncheckFiltered: () {},
              onQuickSelectFiltered: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('dex_filtered_quick_actions_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dex_filtered_quick_actions_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle 3 gefilterten abhaken'));
      await tester.pumpAndSettle();
      expect(checkCalled, isTrue);
    });
  });
}
