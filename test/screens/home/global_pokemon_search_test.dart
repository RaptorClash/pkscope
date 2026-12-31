import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/home/widgets/global_pokemon_search_section.dart';
import 'package:pkscope/screens/home/widgets/home_dex_tree_view.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope/widgets/universal_poke_image.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDb extends Mock implements DatabaseService {}

class _FakeTutorialProvider extends ChangeNotifier implements TutorialProvider {
  @override
  bool hasSeenFeature(String featureId) => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Pokemon _makePokemon(int id, String de, String en) => Pokemon(
      id: id,
      nameDe: de,
      nameEn: en,
      names: {'de': de, 'en': en},
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 190,
      evolutionChainId: id,
      eggGroups: const ['field'],
      weight: 60,
      speed: 90,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: id,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
      ],
    );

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
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  Future<DexProvider> createSeededProvider() async {
    SharedPreferences.setMockInitialValues({});
    final mockDb = _MockDb();
    when(() => mockDb.getAllPokemon()).thenAnswer(
      (_) async => [
        _makePokemon(25, 'Pikachu', 'Pikachu'),
        _makePokemon(252, 'Geckarbor', 'Treecko'),
      ],
    );
    when(() => mockDb.getAllDexOrders()).thenAnswer(
      (_) async => {
        'hoenn': [25, 252],
        'national_overall': [25, 252],
      },
    );
    when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
    when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
    when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
    when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
    when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
    when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
    when(() => mockDb.saveStructure(any())).thenAnswer((_) async {});
    when(() => mockDb.saveMultiplePokemonStatuses(any(), any()))
        .thenAnswer((_) async {});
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
    provider.userDexes = [
      UserDex(
        id: 'hoenn',
        title: 'Hoenn Dex',
        region: 'hoenn',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        syncLinks: const [DexSyncLink(targetDexId: 'nat')],
      ),
      UserDex(
        id: 'nat',
        title: 'National Dex',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    ];
    provider.structure = {
      'root': ['hoenn', 'nat'],
    };
    return provider;
  }

  testWidgets('Global search shows Pokémon across all dexes even inside empty subfolder and quick-toggles linked dex', (tester) async {
    LocaleSettings.setLocale(AppLocale.de);
    final provider = await createSeededProvider();
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DexProvider>.value(value: provider),
          ChangeNotifierProvider<TutorialProvider>(create: (_) => _FakeTutorialProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeDexTreeView(
              currentFolderId: 'empty_sub_folder',
              searchQuery: 'Pikachu',
              currentSort: 'manual',
              selectedItemIds: const {},
              onOpenDex: (_) {},
              onOpenFolder: (_) {},
              onToggleSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GlobalPokemonSearchSection), findsOneWidget);
    expect(find.text('Pikachu'), findsOneWidget);
    expect(find.text('Hoenn Dex'), findsOneWidget);
    expect(find.text('National Dex'), findsOneWidget);

    // Quick toggle Hoenn Dex -> auto-syncs to National Dex
    final toggleFinder = find.byKey(const Key('global_search_toggle_25_hoenn'));
    expect(toggleFinder, findsOneWidget);
    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();

    expect(DexLogicHelper.isPokemonCaught(provider.userDexes.firstWhere((d) => d.id == 'hoenn'), '25_normal'), isTrue);
    expect(DexLogicHelper.isPokemonCaught(provider.userDexes.firstWhere((d) => d.id == 'nat'), '25_normal'), isTrue);
  });

  testWidgets('GlobalPokemonSearchSection renders without overflow at 320x480 and updates on DE <-> EN switch', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    LocaleSettings.setLocale(AppLocale.de);
    final provider = await createSeededProvider();
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GlobalPokemonSearchSection(
                searchQuery: '#25',
                provider: provider,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Pokémon in deinen Dexen'), findsOneWidget);

    LocaleSettings.setLocale(AppLocale.en);
    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GlobalPokemonSearchSection(
                searchQuery: '#25',
                provider: provider,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Pokémon in your Dexes'), findsOneWidget);
  });

  testWidgets('GlobalPokemonSearchSection renders sprite, ratio pill, tooltips, and alpha badge', (tester) async {
    LocaleSettings.setLocale(AppLocale.en);
    final provider = await createSeededProvider();
    provider.userDexes[0].alphaIds.add('25_normal');
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GlobalPokemonSearchSection(
                searchQuery: 'Pikachu',
                provider: provider,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(UniversalPokeImage), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    expect(find.byKey(const Key('global_search_alpha_25_hoenn')), findsOneWidget);

    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message).toList();
    expect(tooltips, contains(t.cross_dex_switch_tooltip(dex: 'Hoenn Dex')));
    expect(tooltips, contains(t.cross_dex_quick_toggle_tooltip(dex: 'Hoenn Dex')));

    // Quick toggle Hoenn -> syncs to National Dex -> ratio updates to 2/2
    await tester.tap(find.byKey(const Key('global_search_toggle_25_hoenn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2/2'), findsOneWidget);
  });

  testWidgets('HomeDexTreeView shows localized empty search text and DexCard shows sync badge only when linked', (tester) async {
    final provider = await createSeededProvider();
    addTearDown(provider.dispose);

    LocaleSettings.setLocale(AppLocale.en);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DexProvider>.value(value: provider),
          ChangeNotifierProvider<TutorialProvider>(create: (_) => _FakeTutorialProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeDexTreeView(
              currentFolderId: 'root',
              searchQuery: 'zzznomatchzzz',
              currentSort: 'manual',
              selectedItemIds: const {},
              onOpenDex: (_) {},
              onOpenFolder: (_) {},
              onToggleSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No results found'), findsOneWidget);

    LocaleSettings.setLocale(AppLocale.de);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DexProvider>.value(value: provider),
          ChangeNotifierProvider<TutorialProvider>(create: (_) => _FakeTutorialProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeDexTreeView(
              currentFolderId: 'root',
              searchQuery: 'zzznomatchzzz',
              currentSort: 'manual',
              selectedItemIds: const {},
              onOpenDex: (_) {},
              onOpenFolder: (_) {},
              onToggleSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Keine Ergebnisse gefunden'), findsOneWidget);

    // Clear search -> DexCards render; hoenn has syncLinks, nat does not
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DexProvider>.value(value: provider),
          ChangeNotifierProvider<TutorialProvider>(create: (_) => _FakeTutorialProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeDexTreeView(
              currentFolderId: 'root',
              searchQuery: '',
              currentSort: 'manual',
              selectedItemIds: const {},
              onOpenDex: (_) {},
              onOpenFolder: (_) {},
              onToggleSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dex_card_sync_badge_hoenn')), findsOneWidget);
    expect(find.byKey(const Key('dex_card_sync_badge_nat')), findsNothing);
  });
}
