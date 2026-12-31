import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/special_dex_models.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/dex_selection_modal.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/persistent_tracker_dock.dart';
import 'package:pkscope/screens/ignored_list/ignored_list_screen.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../e2e/helpers/e2e_test_helper.dart'
    show MockSettingsProvider, MockTutorialProvider;

class _MockDatabaseService extends Mock implements DatabaseService {}

Pokemon _makePokemon(
  int id, {
  String name = 'TestMon',
  bool hasGenderDifferences = false,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: '$name$id',
    nameEn: '$name$id',
    hasGenderDifferences: hasGenderDifferences,
    genderRate: hasGenderDifferences ? 4 : -1,
    captureRate: 45,
    evolutionChainId: id,
    eggGroups: const ['monster'],
    weight: 10.0,
    speed: 50,
    forms: forms,
  );
}

UserDex _makeDex({
  String id = 'test_dex',
  String title = 'Test Dex',
  String region = 'kanto',
  bool includeGenders = false,
  bool includeRegional = false,
  bool includeMega = false,
  bool includeGMax = false,
  bool includeOther = false,
  bool includeTrades = false,
  bool includeGifts = false,
  bool includeGlitch = false,
  bool isShinyDex = false,
  List<String> caughtIds = const [],
  List<String> ignoredIds = const [],
  List<CustomBoxState> customBoxes = const [],
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: includeGenders,
    includeRegional: includeRegional,
    includeMega: includeMega,
    includeGMax: includeGMax,
    includeOther: includeOther,
    includeTrades: includeTrades,
    includeGifts: includeGifts,
    includeGlitch: includeGlitch,
    isShinyDex: isShinyDex,
    caughtIds: List<String>.from(caughtIds),
    ignoredIds: List<String>.from(ignoredIds),
    customBoxes: List<CustomBoxState>.from(customBoxes),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_makeDex());
    registerFallbackValue(<String, List<String>>{});
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  group('Issue #23 — DexLogicHelper ID normalization & ignored precision', () {
    test('does not double-count dual IDs like 1_normal and 1', () {
      final dex = _makeDex(
        caughtIds: ['1_normal', '1', '4_normal', '4'],
      );

      expect(DexLogicHelper.getCaughtCount(dex), equals(2));
      expect(DexLogicHelper.computeDexProgress(dex).caughtCount, equals(2));
    });

    test('deduplicates canonical base forms while keeping secondary and gender forms distinct', () {
      final canonicalDex = _makeDex(
        caughtIds: ['487_altered', '487'],
      );
      expect(DexLogicHelper.getCaughtCount(canonicalDex), equals(1));

      final regionalDex = _makeDex(
        caughtIds: ['25_normal', '25', '25_alola'],
      );
      expect(DexLogicHelper.getCaughtCount(regionalDex), equals(2));

      final genderDex = _makeDex(
        caughtIds: ['25_m', '25_f'],
      );
      expect(DexLogicHelper.getCaughtCount(genderDex), equals(2));
    });

    test('normalizeCanonicalId reduces canonical forms and preserves special/secondary forms', () {
      expect(DexLogicHelper.normalizeCanonicalId('1_normal'), equals('1'));
      expect(DexLogicHelper.normalizeCanonicalId('shiny:1_normal__123_0'), equals('1'));
      expect(DexLogicHelper.normalizeCanonicalId('487_altered'), equals('487'));
      expect(DexLogicHelper.normalizeCanonicalId('25_alola'), equals('25_alola'));
      expect(DexLogicHelper.normalizeCanonicalId('25_m'), equals('25_m'));
      expect(DexLogicHelper.normalizeCanonicalId('25_f'), equals('25_f'));
      expect(DexLogicHelper.normalizeCanonicalId('move_10'), equals('move_10'));
      expect(DexLogicHelper.normalizeCanonicalId('ability_5'), equals('ability_5'));
    });

    test('isEntryIgnored ignores dual base IDs without accidentally ignoring secondary forms', () {
      final dex = _makeDex(
        caughtIds: ['1_normal', '1', '25_normal', '25', '25_alola'],
        ignoredIds: ['1_normal', '25'],
      );

      expect(DexLogicHelper.isEntryIgnored(dex, '1_normal'), isTrue);
      expect(DexLogicHelper.isEntryIgnored(dex, '1'), isTrue);
      expect(DexLogicHelper.isEntryIgnored(dex, '25_normal'), isTrue);
      expect(DexLogicHelper.isEntryIgnored(dex, '25'), isTrue);
      expect(DexLogicHelper.isEntryIgnored(dex, '25_alola'), isFalse);

      expect(DexLogicHelper.getCaughtCount(dex), equals(1));
      expect(DexLogicHelper.computeDexProgress(dex).caughtCount, equals(1));
    });

    test('counts moves_dex and abilities_dex entries accurately and respects ignoredIds', () {
      final movesDex = _makeDex(
        region: 'moves_dex',
        caughtIds: ['move_1', 'move_2', '1_normal', 'move_3'],
        ignoredIds: ['move_3'],
      );
      expect(DexLogicHelper.getCaughtCount(movesDex), equals(2));
      expect(DexLogicHelper.computeDexProgress(movesDex).caughtCount, equals(2));

      final abilitiesDex = _makeDex(
        region: 'abilities_dex',
        caughtIds: ['ability_1', 'ability_2', 'move_1'],
        ignoredIds: ['ability_2'],
      );
      expect(DexLogicHelper.getCaughtCount(abilitiesDex), equals(1));
      expect(DexLogicHelper.computeDexProgress(abilitiesDex).caughtCount, equals(1));
    });
  });

  group('Issue #23 — Single Source of Truth (DexProvider == DexScreen)', () {
    late _MockDatabaseService mockDb;
    late DexProvider provider;

    final pokemonList = [
      _makePokemon(1, name: 'Bisasam'),
      _makePokemon(4, name: 'Glumanda'),
      _makePokemon(
        25,
        name: 'Pikachu',
        hasGenderDifferences: true,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 25,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'alola',
            formType: 'regional',
            minGen: 7,
            imageId: 10099,
            types: const ['electric'],
            exclusiveRegions: const ['alola'],
          ),
        ],
      ),
      _makePokemon(152, name: 'Endivie'),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockDb = _MockDatabaseService();
      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => pokemonList);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {
            'kanto': [1, 4, 25],
            'national_overall': [1, 4, 25, 152],
          });
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getSpecialObtainables()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any()))
          .thenAnswer((_) async {});
      when(() => mockDb.savePokemonStatus(any(), any(), isCaught: any(named: 'isCaught')))
          .thenAnswer((_) async {});

      provider = DexProvider(databaseService: mockDb);
      await provider.initialized;
    });

    tearDown(() {
      provider.dispose();
    });

    test('Home count matches DexScreen entries for regional dex with stale/extra caughtIds', () {
      // Simulate toggling Bulbasaur (#1 -> '1_normal' + '1'), plus disabled Alola form,
      // disabled gender form, and an out-of-region Pokémon (#152) in caughtIds.
      final kantoDex = _makeDex(
        id: 'kanto_1',
        region: 'kanto',
        includeRegional: false,
        includeGenders: false,
        caughtIds: ['1_normal', '1', '25_alola', '25_f', '152_normal', '152'],
      );
      provider.addUserDexForTesting(kantoDex);

      final regionPokemon = provider.getPokemonListForDex(kantoDex);
      final screenEntries = DexLogicHelper.buildDisplayEntries(
        kantoDex,
        regionPokemon,
        provider.specialObtainables,
      ).where((e) => !DexLogicHelper.isEntryIgnored(kantoDex, e.uniqueId)).toList();
      final screenCaught = screenEntries
          .where((e) => DexLogicHelper.isPokemonCaught(kantoDex, e.uniqueId))
          .length;

      final progress = provider.getDexProgress(kantoDex);
      expect(screenCaught, equals(1));
      expect(provider.getCaughtCount(kantoDex), equals(screenCaught));
      expect(progress.totalCount, equals(screenEntries.length));
      expect(progress.totalCount, equals(3));
    });

    test('Home count matches DexScreen for customBoxes with duplicates, placeholders, and ignored slots', () {
      final customDex = _makeDex(
        id: 'custom_1',
        region: 'kanto',
        caughtIds: ['1_normal__a', '1_normal__b', '4_normal__a', '1_normal', '4_normal'],
        ignoredIds: ['4_normal'],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            pokemonIds: [
              '1_normal__a',
              '1_normal__b',
              'placeholder__1',
              '4_normal__a',
              '25_normal__a',
              '',
            ],
          ),
        ],
      );
      provider.addUserDexForTesting(customDex);

      final regionPokemon = provider.getPokemonListForDex(customDex);
      final baseEntries = DexLogicHelper.buildDisplayEntries(
        customDex,
        regionPokemon,
        provider.specialObtainables,
      ).where((e) => !DexLogicHelper.isEntryIgnored(customDex, e.uniqueId)).toList();

      final boxes = DexLogicHelper.generateBoxes(baseEntries, true, customDex);
      final boxScreenEntries = boxes
          .expand((b) => b.entries)
          .where((e) => e.uniqueId.isNotEmpty && !e.isPlaceholder)
          .toList();
      final boxScreenCaught = boxScreenEntries
          .where((e) => DexLogicHelper.isPokemonCaught(customDex, e.uniqueId))
          .length;

      final progress = provider.getDexProgress(customDex);
      expect(boxScreenCaught, equals(2));
      expect(provider.getCaughtCount(customDex), equals(boxScreenCaught));
      expect(progress.totalCount, equals(boxScreenEntries.length));
    });

    test('DexProvider progress cache invalidates on togglePokemon, updateDex, and forceRefresh', () {
      final kantoDex = _makeDex(
        id: 'cache_dex',
        region: 'kanto',
        caughtIds: ['1_normal', '1'],
      );
      provider.addUserDexForTesting(kantoDex);

      expect(provider.getCaughtCount(kantoDex), equals(1));

      // Catch #4 via togglePokemon -> cache must invalidate immediately
      provider.togglePokemon('cache_dex', '4_normal');
      expect(provider.getCaughtCount(kantoDex), equals(2));

      // Mutate caughtIds + forceRefresh -> cache must invalidate
      kantoDex.caughtIds.addAll(['25_normal', '25']);
      provider.forceRefresh();
      expect(provider.getCaughtCount(kantoDex), equals(3));

      // Toggle includeGenders via updateDex -> totalCount expands (Pikachu has gender diffs)
      provider.updateDex(
        'cache_dex',
        'Test Dex',
        true,
        false,
        false,
        false,
        false,
        false,
      );
      final updatedDex = provider.userDexes.firstWhere((d) => d.id == 'cache_dex');
      expect(provider.getDexProgress(updatedDex).totalCount, equals(4));
    });

    test('restorePokemon removes legacy ignored aliases like 25 when restoring 25_normal', () {
      final kantoDex = _makeDex(
        id: 'restore_dex',
        region: 'kanto',
        ignoredIds: ['25'],
      );
      provider.addUserDexForTesting(kantoDex);

      when(
        () => mockDb.savePokemonStatus(
          any(),
          any(),
          isIgnored: any(named: 'isIgnored'),
        ),
      ).thenAnswer((_) async {});

      expect(DexLogicHelper.isEntryIgnored(kantoDex, '25_normal'), isTrue);

      provider.restorePokemon('restore_dex', '25_normal');

      expect(kantoDex.ignoredIds, isEmpty);
      expect(DexLogicHelper.isEntryIgnored(kantoDex, '25_normal'), isFalse);
      verify(
        () => mockDb.savePokemonStatus('restore_dex', '25', isIgnored: false),
      ).called(1);
    });

    test('moves_dex and abilities_dex compute real totalCount and percent instead of 100%', () async {
      final mockDbWithTotals = _MockDatabaseService();
      when(() => mockDbWithTotals.getAllPokemon()).thenAnswer((_) async => pokemonList);
      when(() => mockDbWithTotals.getAllDexOrders()).thenAnswer((_) async => {
            'kanto': [1, 4, 25],
            'national_overall': [1, 4, 25, 152],
          });
      when(() => mockDbWithTotals.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDbWithTotals.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDbWithTotals.getSpecialObtainables()).thenAnswer((_) async => []);
      when(() => mockDbWithTotals.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDbWithTotals.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDbWithTotals.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDbWithTotals.saveUserDex(any())).thenAnswer((_) async {});
      when(() => mockDbWithTotals.getAllMoves()).thenAnswer(
        (_) async => List.generate(
          10,
          (i) => PokeMove(
            id: i + 1,
            nameDe: 'Attacke ${i + 1}',
            nameEn: 'Move ${i + 1}',
            type: 'normal',
            power: 40,
            accuracy: 100,
            pp: 35,
            damageClass: 'physical',
            descDe: '',
            descEn: '',
          ),
        ),
      );
      when(() => mockDbWithTotals.getAllAbilities()).thenAnswer(
        (_) async => List.generate(
          8,
          (i) => PokeAbility(
            id: i + 1,
            nameDe: 'Fähigkeit ${i + 1}',
            nameEn: 'Ability ${i + 1}',
            descDe: '',
            descEn: '',
          ),
        ),
      );

      final providerWithTotals = DexProvider(databaseService: mockDbWithTotals);
      addTearDown(providerWithTotals.dispose);
      await providerWithTotals.initialized;

      final movesDex = _makeDex(
        id: 'moves_1',
        region: 'moves_dex',
        caughtIds: ['move_1', 'move_2'],
      );
      final abilitiesDex = _makeDex(
        id: 'abilities_1',
        region: 'abilities_dex',
        caughtIds: ['ability_1', 'ability_2'],
      );
      providerWithTotals.addUserDexForTesting(movesDex);
      providerWithTotals.addUserDexForTesting(abilitiesDex);

      final movesProgress = providerWithTotals.getDexProgress(movesDex);
      expect(movesProgress.caughtCount, equals(2));
      expect(movesProgress.totalCount, equals(10));
      expect(movesProgress.percent, closeTo(0.2, 0.0001));

      final abilitiesProgress = providerWithTotals.getDexProgress(abilitiesDex);
      expect(abilitiesProgress.caughtCount, equals(2));
      expect(abilitiesProgress.totalCount, equals(8));
      expect(abilitiesProgress.percent, closeTo(0.25, 0.0001));
    });

    test('getDexProgress isolates cache for detached preview UserDex with same ID', () {
      final localDex = _makeDex(
        id: 'same_id',
        region: 'kanto',
        caughtIds: ['1_normal'],
      );
      provider.addUserDexForTesting(localDex);

      expect(provider.getDexProgress(localDex).caughtCount, equals(1));

      final detachedPreviewDex = _makeDex(
        id: 'same_id',
        region: 'kanto',
        caughtIds: ['1_normal', '4_normal'],
      );

      expect(provider.getDexProgress(detachedPreviewDex).caughtCount, equals(2));
      expect(provider.getDexProgress(localDex).caughtCount, equals(1));
    });
  });

  group('Issue #23 — Widget Consistency Fixes', () {
    testWidgets('IgnoredListScreen displays and restores legacy ignored IDs like 25 via 25_normal', (tester) async {
      SharedPreferences.setMockInitialValues({});
      LocaleSettings.setLocaleSync(AppLocale.de);

      final mockDb = _MockDatabaseService();
      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => [
            _makePokemon(25, name: 'Pikachu'),
          ]);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {
            'kanto': [25],
            'national_overall': [25],
          });
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getSpecialObtainables()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
      when(
        () => mockDb.savePokemonStatus(
          any(),
          any(),
          isIgnored: any(named: 'isIgnored'),
        ),
      ).thenAnswer((_) async {});

      final realProvider = DexProvider(databaseService: mockDb);
      addTearDown(realProvider.dispose);
      await realProvider.initialized;

      final dex = _makeDex(
        id: 'ign_widget_dex',
        region: 'kanto',
        ignoredIds: ['25'],
      );
      realProvider.addUserDexForTesting(dex);

      final mockSettings = MockSettingsProvider();
      when(() => mockSettings.currentLanguage).thenReturn('de');
      when(() => mockSettings.pokemonLanguage).thenReturn('auto');
      when(() => mockSettings.effectivePokemonLanguage).thenReturn('de');

      final mockTutorial = MockTutorialProvider();
      when(() => mockTutorial.hasSeenFeature(any())).thenReturn(true);

      final entry = DexDisplayEntry(
        pokemon: _makePokemon(25, name: 'Pikachu'),
        uniqueId: '25_normal',
        displaySuffix: '',
        imageUrl: '',
      );

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<DexProvider>.value(value: realProvider),
              ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
              ChangeNotifierProvider<TutorialProvider>.value(value: mockTutorial),
            ],
            child: MaterialApp(
              home: IgnoredListScreen(
                dexId: dex.id,
                allRawEntries: [entry],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Pikachu25'), findsOneWidget);
      expect(find.text(t.restore_pokemon), findsOneWidget);

      await tester.tap(find.text(t.restore_pokemon));
      await tester.pump();

      expect(dex.ignoredIds, isEmpty);
      expect(find.text(t.empty_ignored), findsOneWidget);
    });

    testWidgets('PersistentTrackerDock shows deduplicated caughtCount instead of raw caughtIds.length', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      final dex = _makeDex(
        id: 'dock_dex',
        title: 'Kanto Dock',
        region: 'kanto',
        caughtIds: ['1_normal', '1'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: PersistentTrackerDock(
              activeDex: dex,
              isScanningActive: true,
              onOpenHud: () {},
              onOpenSetup: () {},
              onTogglePause: () {},
            ),
          ),
        ),
      );

      final expectedText = t.scanner_dock_target_dex
          .replaceAll('{title}', 'Kanto Dock')
          .replaceAll('{count}', '1');
      expect(find.text(expectedText), findsOneWidget);
    });

    testWidgets('DexSelectionModal filters out moves_dex and abilities_dex', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      final dexes = [
        _makeDex(id: 'd_kanto', title: 'Kanto Dex', region: 'kanto'),
        _makeDex(id: 'd_moves', title: 'Attacken Dex', region: 'moves_dex'),
        _makeDex(id: 'd_abilities', title: 'Fähigkeiten Dex', region: 'abilities_dex'),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DexSelectionModal(
              userDexes: dexes,
              selectedDexId: 'd_kanto',
              onDexSelected: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Kanto Dex'), findsOneWidget);
      expect(find.text('Attacken Dex'), findsNothing);
      expect(find.text('Fähigkeiten Dex'), findsNothing);
    });
  });
}
