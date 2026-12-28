import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDb extends Mock implements DatabaseService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(
      UserDex(
        id: 'dummy',
        title: 'dummy',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
    registerFallbackValue(<String, List<String>>{});
  });

  testWidgets('EditDexDialog allows adding bidirectional link, saving symmetrically, and running backfill', (tester) async {
    LocaleSettings.setLocale(AppLocale.en);
    SharedPreferences.setMockInitialValues({});
    final mockDb = _MockDb();
    when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
    when(() => mockDb.getAllDexOrders()).thenAnswer(
      (_) async => {
        'hoenn': [25],
        'national_overall': [25],
      },
    );
    when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
    when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
    when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
    when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
    when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
    when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
    when(
      () => mockDb.savePokemonStatus(
        any(),
        any(),
        isCaught: any(named: 'isCaught'),
        isShiny: any(named: 'isShiny'),
        isIgnored: any(named: 'isIgnored'),
        isAlpha: any(named: 'isAlpha'),
      ),
    ).thenAnswer((_) async {});

    final provider = DexProvider(databaseService: mockDb);
    await provider.initialized;
    addTearDown(provider.dispose);

    final hoenn = UserDex(
      id: 'hoenn',
      title: 'Hoenn Dex',
      region: 'hoenn',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['25_normal'],
    );
    final nat = UserDex(
      id: 'nat',
      title: 'National Dex',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    provider.userDexes = [hoenn, nat];

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => EditDexDialog(provider: provider, dex: hoenn),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Expand Auto-Sync section
    final sectionTitle = find.text('Auto-Sync / Linked Dexes');
    await tester.ensureVisible(sectionTitle);
    await tester.tap(sectionTitle);
    await tester.pumpAndSettle();

    // Add link to National Dex
    final addBtn = find.byKey(const Key('dex_sync_add_link_btn'));
    await tester.ensureVisible(addBtn);
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('National Dex'));
    await tester.pumpAndSettle();

    // Switch direction to bidirectional
    final dirDropdown = find.byKey(const Key('dex_sync_dir_nat'));
    await tester.ensureVisible(dirDropdown);
    await tester.tap(dirDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two-way (↔)').last);
    await tester.pumpAndSettle();

    // Run backfill
    final backfillBtn = find.byKey(const Key('dex_sync_backfill_btn'));
    await tester.ensureVisible(backfillBtn);
    await tester.tap(backfillBtn);
    await tester.pumpAndSettle();

    expect(nat.caughtIds.contains('25_normal'), isTrue);

    // Save dialog and verify symmetric link
    await tester.tap(find.textContaining(t.save));
    await tester.pumpAndSettle();

    expect(hoenn.syncLinks.any((l) => l.targetDexId == 'nat'), isTrue);
    expect(nat.syncLinks.any((l) => l.targetDexId == 'hoenn'), isTrue);
  });

  Future<DexProvider> createMultiDexProvider({
    List<UserDex> dexes = const [],
    List<DexFolder> folders = const [],
    Map<String, List<String>> structure = const {'root': []},
  }) async {
    SharedPreferences.setMockInitialValues({});
    final mockDb = _MockDb();
    when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
    when(() => mockDb.getAllDexOrders()).thenAnswer(
      (_) async => {
        'kanto': [25],
        'hoenn': [25],
        'sinnoh': [25],
        'national_overall': [25],
      },
    );
    when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
    when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
    when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
    when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
    when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
    when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
    when(
      () => mockDb.savePokemonStatus(
        any(),
        any(),
        isCaught: any(named: 'isCaught'),
        isShiny: any(named: 'isShiny'),
        isIgnored: any(named: 'isIgnored'),
        isAlpha: any(named: 'isAlpha'),
      ),
    ).thenAnswer((_) async {});

    final provider = DexProvider(databaseService: mockDb);
    await provider.initialized;
    provider.userDexes = dexes;
    provider.folders = folders;
    provider.structure = structure;
    return provider;
  }

  testWidgets('Searchable Dex link picker filters by folder/title/region, shows empty state, clears, and updates count badge', (tester) async {
    LocaleSettings.setLocale(AppLocale.en);
    final kanto = UserDex(
      id: 'kanto',
      title: 'Kanto Living',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    final emerald = UserDex(
      id: 'emerald',
      title: 'Emerald Run',
      region: 'hoenn',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    final sinnohShiny = UserDex(
      id: 'sinnoh',
      title: 'Platinum Shiny',
      region: 'sinnoh',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
    );
    final provider = await createMultiDexProvider(
      dexes: [kanto, emerald, sinnohShiny],
      folders: [DexFolder(id: 'folder_g3', title: 'Gen 3')],
      structure: {
        'root': ['kanto', 'sinnoh', 'folder_g3'],
        'folder_g3': ['emerald'],
      },
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => EditDexDialog(provider: provider, dex: kanto),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Expand Auto-Sync section
    final sectionTitle = find.text('Auto-Sync / Linked Dexes');
    await tester.ensureVisible(sectionTitle);
    await tester.tap(sectionTitle);
    await tester.pumpAndSettle();

    // No count badge before links exist
    expect(find.byKey(const Key('dex_sync_links_count_badge')), findsNothing);

    // Open searchable picker
    final addBtn = find.byKey(const Key('dex_sync_add_link_btn'));
    await tester.ensureVisible(addBtn);
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    final searchField = find.byKey(const Key('dex_sync_picker_search'));
    expect(searchField, findsOneWidget);
    expect(find.text('Emerald Run'), findsOneWidget);
    expect(find.text('Platinum Shiny'), findsOneWidget);

    // Filter by folder name
    await tester.enterText(searchField, 'Gen 3');
    await tester.pumpAndSettle();
    expect(find.text('Emerald Run'), findsOneWidget);
    expect(find.text('Platinum Shiny'), findsNothing);

    // Non-matching query shows empty state
    await tester.enterText(searchField, 'zzzzzz');
    await tester.pumpAndSettle();
    expect(find.text(t.dex_sync_picker_no_matches), findsOneWidget);
    expect(find.text('Emerald Run'), findsNothing);

    // Clear search restores candidates
    await tester.tap(find.byKey(const Key('dex_sync_picker_clear_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Emerald Run'), findsOneWidget);
    expect(find.text('Platinum Shiny'), findsOneWidget);

    // Select candidate -> link added and count badge shows 1
    await tester.tap(find.text('Emerald Run'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dex_sync_links_count_badge')), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('EditDexDialog shows incoming one-way links when another Dex syncs into current Dex', (tester) async {
    LocaleSettings.setLocale(AppLocale.en);
    final dexA = UserDex(
      id: 'dex_a',
      title: 'Master National',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    final dexB = UserDex(
      id: 'dex_b',
      title: 'Hoenn Feeder',
      region: 'hoenn',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      syncLinks: const [DexSyncLink(targetDexId: 'dex_a')],
    );
    final provider = await createMultiDexProvider(dexes: [dexA, dexB]);
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => EditDexDialog(provider: provider, dex: dexA),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final sectionTitle = find.text('Auto-Sync / Linked Dexes');
    await tester.ensureVisible(sectionTitle);
    await tester.tap(sectionTitle);
    await tester.pumpAndSettle();

    expect(find.textContaining(t.dex_sync_incoming_label), findsOneWidget);
    expect(find.textContaining('Hoenn Feeder'), findsOneWidget);
  });

  testWidgets('DexSyncLinksSection and searchable picker render without overflow at 320x480', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    LocaleSettings.setLocale(AppLocale.de);
    final dexA = UserDex(
      id: 'dex_a',
      title: 'National Living Dex Ultra Long Title',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      syncLinks: const [DexSyncLink(targetDexId: 'dex_b')],
    );
    final dexB = UserDex(
      id: 'dex_b',
      title: 'Hoenn Shiny Living Dex Very Long Name',
      region: 'hoenn',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
    );
    final dexC = UserDex(
      id: 'dex_c',
      title: 'Kanto Classic Dex',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    final provider = await createMultiDexProvider(
      dexes: [dexA, dexB, dexC],
      folders: [DexFolder(id: 'folder_1', title: 'Meine Sammlung')],
      structure: {
        'root': ['dex_a', 'dex_b', 'folder_1'],
        'folder_1': ['dex_c'],
      },
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => EditDexDialog(provider: provider, dex: dexA),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final sectionTitle = find.text(t.dex_sync_links_title);
    await tester.ensureVisible(sectionTitle);
    await tester.tap(sectionTitle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final addBtn = find.byKey(const Key('dex_sync_add_link_btn'));
    await tester.ensureVisible(addBtn);
    await tester.tap(addBtn);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('dex_sync_picker_search')), findsOneWidget);
  });
}
