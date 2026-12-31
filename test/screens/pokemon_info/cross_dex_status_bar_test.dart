import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/pokemon_info/widgets/cross_dex_status_bar.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDb extends Mock implements DatabaseService {}

Pokemon _makePikachu() => Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      names: const {'de': 'Pikachu', 'en': 'Pikachu'},
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 190,
      evolutionChainId: 25,
      eggGroups: const ['field'],
      weight: 60,
      speed: 90,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 25,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  Future<DexProvider> createProvider({required List<UserDex> dexes}) async {
    SharedPreferences.setMockInitialValues({});
    final mockDb = _MockDb();
    when(() => mockDb.getAllPokemon()).thenAnswer((_) async => [_makePikachu()]);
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
    provider.userDexes = dexes;
    return provider;
  }

  testWidgets('CrossDexStatusBar hides when species exists in only 1 Dex', (tester) async {
    LocaleSettings.setLocale(AppLocale.en);
    final provider = await createProvider(
      dexes: [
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
        ),
      ],
    );
    addTearDown(provider.dispose);

    final entry = DexDisplayEntry(
      pokemon: _makePikachu(),
      uniqueId: '25_normal',
      displaySuffix: '',
      imageUrl: '',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: CrossDexStatusBar(entry: entry, currentDexId: 'hoenn'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hoenn Dex'), findsNothing);
  });

  testWidgets('CrossDexStatusBar shows multiple dexes, link indicator, quick toggle, and no overflow at 320x480', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    LocaleSettings.setLocale(AppLocale.en);
    final provider = await createProvider(
      dexes: [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn Living Dex',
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
          title: 'National Living Dex',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [DexSyncLink(targetDexId: 'hoenn')],
        ),
      ],
    );
    addTearDown(provider.dispose);

    final entry = DexDisplayEntry(
      pokemon: _makePikachu(),
      uniqueId: '25_normal',
      displaySuffix: '',
      imageUrl: '',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: CrossDexStatusBar(entry: entry, currentDexId: 'hoenn'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Hoenn Living Dex'), findsOneWidget);
    expect(find.text('National Living Dex'), findsOneWidget);
    expect(find.text('↔'), findsWidgets);

    // Quick toggle on National Living Dex propagates back to Hoenn
    await tester.tap(find.byKey(const Key('cross_dex_toggle_nat')));
    await tester.pumpAndSettle();

    expect(DexLogicHelper.isPokemonCaught(provider.userDexes.firstWhere((d) => d.id == 'nat'), '25_normal'), isTrue);
    expect(DexLogicHelper.isPokemonCaught(provider.userDexes.firstWhere((d) => d.id == 'hoenn'), '25_normal'), isTrue);
  });

  testWidgets('CrossDexStatusBar shows ratio pill, tooltips, alpha badge, and switches DE <-> EN at 320x480', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    LocaleSettings.setLocale(AppLocale.en);
    final provider = await createProvider(
      dexes: [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn Living Dex',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          alphaIds: ['25_normal'],
          syncLinks: const [DexSyncLink(targetDexId: 'nat')],
        ),
        UserDex(
          id: 'nat',
          title: 'National Living Dex',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [DexSyncLink(targetDexId: 'hoenn')],
        ),
      ],
    );
    addTearDown(provider.dispose);

    final entry = DexDisplayEntry(
      pokemon: _makePikachu(),
      uniqueId: '25_normal',
      displaySuffix: '',
      imageUrl: '',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: CrossDexStatusBar(entry: entry, currentDexId: 'hoenn'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('0/2'), findsOneWidget);
    expect(find.byKey(const Key('cross_dex_alpha_hoenn')), findsOneWidget);

    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message).toList();
    expect(tooltips, contains(t.cross_dex_switch_tooltip(dex: 'National Living Dex')));
    expect(tooltips, contains(t.cross_dex_quick_toggle_tooltip(dex: 'National Living Dex')));
    expect(tooltips, contains(t.dex_sync_dir_bidirectional));

    // Toggle National -> propagates to Hoenn -> ratio becomes 2/2
    await tester.tap(find.byKey(const Key('cross_dex_toggle_nat')));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);

    // Switch locale to DE and ensure no overflow
    LocaleSettings.setLocale(AppLocale.de);
    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: CrossDexStatusBar(entry: entry, currentDexId: 'hoenn'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('In deinen Dexen'), findsOneWidget);
  });
}
