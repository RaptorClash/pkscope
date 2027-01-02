import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/data/dex_groups_data.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/home/create_dex_bottom_sheet.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/screens/pokemon_info/widgets/special_obtainable_card.dart';
import 'package:pkscope/widgets/special_dex/special_games_filter_chips_section.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../e2e/helpers/e2e_test_helper.dart';

class _MockHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  static const List<int> _kTransparentImage = <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
    0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
    0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
    0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
    0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
    0x60, 0x82,
  ];

  @override
  int get statusCode => HttpStatus.ok;

  @override
  int get contentLength => _kTransparentImage.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_kTransparentImage]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeSettingsProvider extends ChangeNotifier implements SettingsProvider {
  String _lang;
  _FakeSettingsProvider(this._lang);

  @override
  String get currentLanguage => _lang;

  void setLang(String next) {
    _lang = next;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDexProvider mockDexProvider;
  late MockTutorialProvider mockTutorialProvider;
  late _FakeSettingsProvider fakeSettings;

  final sampleSpecials = <Map<String, dynamic>>[
    {
      'id': 42,
      'pokemon_id': 373,
      'obtain_type': 'underleveled',
      'game_version': 'Sonne / Mond',
      'location': 'Route 3',
      'npc_name': '',
      'nickname': '',
      'ot_name': '',
      'level': 9,
      'level_max': 12,
      'regular_evo_level': 50,
      'method': 'sos',
      'category': 'sos',
      'item': '',
      'is_n_pokemon': 0,
      'notes': 'Hilferuf von Kindwurm (1 %)',
      'form': 'normal',
    },
    {
      'id': 43,
      'pokemon_id': 17,
      'obtain_type': 'underleveled',
      'game_version': 'Gelb',
      'location': 'Vertania-Wald',
      'npc_name': '',
      'nickname': '',
      'ot_name': '',
      'level': 9,
      'level_max': 0,
      'regular_evo_level': 18,
      'method': 'wild',
      'category': 'wild',
      'item': '',
      'is_n_pokemon': 0,
      'notes': '',
      'form': 'normal',
    },
  ];

  setUpAll(() {
    HttpOverrides.global = _MockHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleSettings.setLocaleSync(AppLocale.de);
    mockDexProvider = MockDexProvider();
    mockTutorialProvider = MockTutorialProvider();
    fakeSettings = _FakeSettingsProvider('de');

    when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);
    when(() => mockTutorialProvider.getFeatureStep(any())).thenReturn(0);
    when(() => mockDexProvider.specialObtainables).thenReturn(sampleSpecials);
    when(() => mockDexProvider.userDexes).thenReturn([]);
    when(() => mockDexProvider.allPokemon).thenReturn([
      Pokemon(
        id: 373,
        nameDe: 'Brutalanda',
        nameEn: 'Salamence',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 45,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 1026,
        speed: 100,
        forms: const [],
      ),
    ]);
  });

  Widget wrap(Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ChangeNotifierProvider<TutorialProvider>.value(value: mockTutorialProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: fakeSettings),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }

  test('group_special contains underleveled_dex', () {
    final special = DexGroupsData.groups.firstWhere((g) => g.nameKey == 'group_special');
    expect(special.dexKeys, contains('underleveled_dex'));
  });

  testWidgets('CreateDexBottomSheet shows includeUnderleveled toggle for regular dex without overflow on 320x480', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        CreateDexBottomSheet(
          provider: mockDexProvider,
          currentFolderId: 'root',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final natGroup = DexGroupsData.groups.firstWhere((g) => g.nameKey == 'group_national');
    final groupFinder = find.text((t[natGroup.nameKey] ?? natGroup.nameKey).toString());
    if (groupFinder.evaluate().isNotEmpty) {
      await tester.tap(groupFinder.first);
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const Key('switch_include_underleveled')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EditDexDialog exposes game filter chips for underleveled_dex and persists selection', (tester) async {
    final dex = UserDex.fallback('ul-1').copyWith(
      title: 'Underleveled-Dex',
      region: 'underleveled_dex',
      specialGames: const [],
    );

    when(
      () => mockDexProvider.updateDex(
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        includeTrades: any(named: 'includeTrades'),
        includeGifts: any(named: 'includeGifts'),
        includeGlitch: any(named: 'includeGlitch'),
        includeEvents: any(named: 'includeEvents'),
        includeUnderleveled: any(named: 'includeUnderleveled'),
        eventRegions: any(named: 'eventRegions'),
        eventCategories: any(named: 'eventCategories'),
        eventTypes: any(named: 'eventTypes'),
        eventViewMode: any(named: 'eventViewMode'),
        specialGames: any(named: 'specialGames'),
      ),
    ).thenAnswer((_) async {});

    await tester.pumpWidget(wrap(EditDexDialog(provider: mockDexProvider, dex: dex)));
    await tester.pumpAndSettle();

    expect(find.byType(SpecialGamesFilterChipsSection), findsOneWidget);
    expect(find.byKey(const Key('special_game_chip_sm')), findsOneWidget);
    expect(find.byKey(const Key('special_game_chip_rby')), findsOneWidget);
    expect(find.byKey(const Key('special_game_chip_sv')), findsNothing);

    await tester.tap(find.byKey(const Key('special_game_chip_sm')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.save));
    await tester.pumpAndSettle();

    verify(
      () => mockDexProvider.updateDex(
        'ul-1',
        'Underleveled-Dex',
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        includeTrades: any(named: 'includeTrades'),
        includeGifts: any(named: 'includeGifts'),
        includeGlitch: any(named: 'includeGlitch'),
        includeEvents: any(named: 'includeEvents'),
        includeUnderleveled: any(named: 'includeUnderleveled'),
        eventRegions: any(named: 'eventRegions'),
        eventCategories: any(named: 'eventCategories'),
        eventTypes: any(named: 'eventTypes'),
        eventViewMode: any(named: 'eventViewMode'),
        specialGames: ['sm'],
      ),
    ).called(1);
  });

  testWidgets('EditDexDialog shows includeUnderleveled toggle for regular dex and switches locale DE <-> EN', (tester) async {
    final dex = UserDex.fallback('kanto-1').copyWith(
      title: 'Kanto',
      region: 'kanto_regional',
      includeUnderleveled: false,
    );

    await tester.pumpWidget(wrap(EditDexDialog(provider: mockDexProvider, dex: dex)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit_switch_include_underleveled')), findsOneWidget);
    expect(find.text('Unterlevelte Pokémon'), findsOneWidget);

    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpWidget(wrap(EditDexDialog(provider: mockDexProvider, dex: dex)));
    await tester.pumpAndSettle();
    expect(find.text('Underleveled Pokémon'), findsOneWidget);
  });

  testWidgets('SpecialObtainableCard renders underleveled details without trade/OT fields', (tester) async {
    await tester.pumpWidget(
      wrap(
        SpecialObtainableCard(
          uniqueId: '373_special_42_underleveled_alola_normal',
          specialObtainablesOverride: sampleSpecials,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unterleveltes Pokémon'), findsOneWidget);
    expect(find.text('Lv. 9–12'), findsOneWidget);
    expect(find.textContaining('50'), findsWidgets);
    expect(find.text('SOS-Kampf'), findsOneWidget);
    expect(find.text('Sonne / Mond'), findsOneWidget);
    expect(find.text('Route 3'), findsOneWidget);
    expect(find.text('Hilferuf von Kindwurm (1 %)'), findsOneWidget);
    expect(find.text('Original Trainer (OT):'), findsNothing);
  });

  testWidgets('SpecialObtainableCard localizes underleveled labels in FR without DE/EN literals', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.fr);
    fakeSettings.setLang('fr');

    await tester.pumpWidget(
      wrap(
        SpecialObtainableCard(
          uniqueId: '373_special_42_underleveled_alola_normal',
          specialObtainablesOverride: sampleSpecials,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Spiel:'), findsNothing);
    expect(find.text('Game:'), findsNothing);
    expect(find.text('Ort:'), findsNothing);
    expect(find.text('Location:'), findsNothing);
    expect(find.text('SOS-Kampf'), findsNothing);
    expect(find.text('SOS Battle'), findsNothing);
    expect(find.text('Combat SOS'), findsOneWidget);
    expect(find.text('${t.shiny_hunt_game}:'), findsOneWidget);
    expect(find.text('${t.encounter_location}:'), findsOneWidget);
    expect(find.text('${t.level}:'), findsOneWidget);
  });

  testWidgets('SpecialGamesFilterChipsSection spans full width and aligns left with few chips', (tester) async {
    tester.view.physicalSize = const Size(600, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 600,
          child: Column(
            children: [
              SpecialGamesFilterChipsSection(
                selectedGames: const [],
                availableGameKeys: const {'rby'},
                onGamesChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sectionBox = tester.getRect(find.byType(SpecialGamesFilterChipsSection));
    final chipBox = tester.getRect(find.byKey(const Key('special_game_chip_rby')));
    expect(sectionBox.width, closeTo(600, 1.0));
    expect(chipBox.left, lessThan(40));
  });

  testWidgets('CreateDexBottomSheet shows only Shiny and Gender switches for glitch_dex on 320x480', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        CreateDexBottomSheet(
          provider: mockDexProvider,
          currentFolderId: 'root',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final specialGroup = DexGroupsData.groups.firstWhere((g) => g.nameKey == 'group_special');
    final specialFinder = find.text((t[specialGroup.nameKey] ?? specialGroup.nameKey).toString());
    await tester.ensureVisible(specialFinder.first);
    await tester.tap(specialFinder.first);
    await tester.pumpAndSettle();

    final dropdown = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(dropdown.first);
    await tester.tap(dropdown.first);
    await tester.pumpAndSettle();

    final glitchItem = find.text((t['region_glitch_dex'] ?? 'glitch_dex').toString()).last;
    await tester.tap(glitchItem);
    await tester.pumpAndSettle();

    expect(find.text(t.tutorial_create_step6_title), findsOneWidget);
    expect(find.text(t.tutorial_create_step7_title), findsOneWidget);
    expect(find.byKey(const Key('switch_include_trades')), findsNothing);
    expect(find.byKey(const Key('switch_include_gifts')), findsNothing);
    expect(find.byKey(const Key('switch_include_glitch')), findsNothing);
    expect(find.byKey(const Key('switch_include_underleveled')), findsNothing);
    expect(find.byKey(const Key('switch_include_events')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EditDexDialog shows only Shiny and Gender switches for glitch_dex', (tester) async {
    final dex = UserDex.fallback('glitch-1').copyWith(
      title: 'Glitch Dex',
      region: 'glitch_dex',
      includeGenders: false,
    );

    await tester.pumpWidget(wrap(EditDexDialog(provider: mockDexProvider, dex: dex)));
    await tester.pumpAndSettle();

    expect(find.text(t.shiny_dex), findsOneWidget);
    expect(find.text(t.include_genders), findsOneWidget);
    expect(find.byKey(const Key('edit_switch_include_trades')), findsNothing);
    expect(find.byKey(const Key('edit_switch_include_gifts')), findsNothing);
    expect(find.byKey(const Key('edit_switch_include_glitch')), findsNothing);
    expect(find.byKey(const Key('edit_switch_include_underleveled')), findsNothing);
    expect(find.byKey(const Key('edit_switch_include_events')), findsNothing);
    expect(find.byType(SpecialGamesFilterChipsSection), findsNothing);
  });

  testWidgets('SpecialObtainableCard does NOT mark fossil/odd egg as Guaranteed Shiny when notes mention shiny', (tester) async {
    final override = [
      {
        'id': 245,
        'pokemon_id': 142,
        'obtain_type': 'gift',
        'game_version': 'Pokémon Legends: Z-A',
        'location': 'Pokémon Research Lab 2F',
        'level': 20,
        'ot_name': 'Spieler',
        'nickname': '',
        'item': '',
        'is_n_pokemon': 0,
        'is_shiny_locked': 0,
        'is_guaranteed_shiny': 0,
        'notes': 'First revival. Repeat attempts can be Shiny and/or alpha.',
      },
    ];

    await tester.pumpWidget(
      wrap(
        SpecialObtainableCard(
          uniqueId: '142_special_245_gift_lumiose_normal',
          specialObtainablesOverride: override,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shiny'), findsNothing);
    expect(find.text(t.shiny_lock_banner), findsNothing);
    expect(find.text(t.shiny_lock_badge), findsNothing);
  });

  testWidgets('SpecialObtainableCard shows Guaranteed Shiny badge only when is_guaranteed_shiny == 1', (tester) async {
    final override = [
      {
        'id': 446,
        'pokemon_id': 446,
        'obtain_type': 'gift',
        'game_version': 'Pokémon Scarlet and Violet',
        'location': 'Kitakami Hall',
        'level': 1,
        'ot_name': 'Spieler',
        'nickname': '',
        'item': '',
        'is_n_pokemon': 0,
        'is_shiny_locked': 0,
        'is_guaranteed_shiny': 1,
        'notes': "Reward for clearing Ogre Oustin' on Hard.",
      },
    ];

    await tester.pumpWidget(
      wrap(
        SpecialObtainableCard(
          uniqueId: '446_special_446_gift_paldea_normal',
          specialObtainablesOverride: override,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shiny'), findsOneWidget);
    expect(find.text(t.shiny_lock_banner), findsNothing);
  });

  testWidgets('SpecialObtainableCard shows Shiny-Lock badge & banner for locked gifts and underleveled entries', (tester) async {
    final override = [
      {
        'id': 906,
        'pokemon_id': 906,
        'obtain_type': 'gift',
        'game_version': 'Pokémon Scarlet and Violet',
        'location': 'Cabo Poco',
        'level': 5,
        'ot_name': 'Spieler',
        'nickname': '',
        'item': '',
        'is_n_pokemon': 0,
        'is_shiny_locked': 1,
        'is_guaranteed_shiny': 0,
        'notes': 'First partner Pokémon',
      },
      {
        'id': 581,
        'pokemon_id': 68,
        'obtain_type': 'underleveled',
        'game_version': 'Schwarz / Weiß',
        'location': 'Event',
        'method': 'event',
        'level': 15,
        'level_max': 0,
        'regular_evo_level': 28,
        'is_n_pokemon': 0,
        'is_shiny_locked': 1,
        'is_guaranteed_shiny': 0,
        'notes': 'Event-Machomei',
      },
    ];

    await tester.pumpWidget(
      wrap(
        SingleChildScrollView(
          child: Column(
            children: [
              SpecialObtainableCard(
                uniqueId: '906_special_906_gift_paldea_normal',
                specialObtainablesOverride: override,
              ),
              SpecialObtainableCard(
                uniqueId: '68_special_581_underleveled_unova_normal',
                specialObtainablesOverride: override,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.shiny_lock_badge), findsNWidgets(2));
    expect(find.text(t.shiny_lock_banner), findsNWidgets(2));
    expect(find.text('Shiny'), findsNothing);
  });
}
