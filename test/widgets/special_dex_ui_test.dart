import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/data/dex_groups_data.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/home/create_dex_bottom_sheet.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/widgets/special_dex/special_games_filter_chips_section.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../e2e/helpers/e2e_test_helper.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDexProvider mockDexProvider;
  late MockTutorialProvider mockTutorialProvider;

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

    when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);
    when(() => mockTutorialProvider.getFeatureStep(any())).thenReturn(0);
    when(() => mockDexProvider.specialObtainables).thenReturn([
      {'id': 1, 'pokemon_id': 915, 'obtain_type': 'trade', 'game_version': 'Pokémon Scarlet and Violet'},
      {'id': 2, 'pokemon_id': 122, 'obtain_type': 'trade', 'game_version': 'Rot/Blau/Gelb'},
      {'id': 3, 'pokemon_id': 133, 'obtain_type': 'gift', 'game_version': 'Pokémon Yellow'},
    ]);
  });

  Widget wrap(Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ChangeNotifierProvider<TutorialProvider>.value(value: mockTutorialProvider),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }

  test('group_special contains trades_dex and gifts_dex', () {
    final special = DexGroupsData.groups.firstWhere((g) => g.nameKey == 'group_special');
    expect(special.dexKeys, containsAll(['trades_dex', 'gifts_dex']));
  });

  testWidgets('CreateDexBottomSheet shows filter chips and hides irrelevant toggles for trades_dex', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    List<String>? capturedGames;
    String? capturedRegion;
    when(
      () => mockDexProvider.createDex(
        any(),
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
        includeUnderleveled: any(named: 'includeUnderleveled'),
        includeEvents: any(named: 'includeEvents'),
        eventRegions: any(named: 'eventRegions'),
        eventCategories: any(named: 'eventCategories'),
        eventTypes: any(named: 'eventTypes'),
        eventViewMode: any(named: 'eventViewMode'),
        specialGames: any(named: 'specialGames'),
      ),
    ).thenAnswer((inv) {
      capturedRegion = inv.positionalArguments[1] as String;
      capturedGames = List<String>.from(inv.namedArguments[#specialGames] as List);
      return UserDex.fallback('new_trades');
    });

    await tester.pumpWidget(
      wrap(CreateDexBottomSheet(provider: mockDexProvider, currentFolderId: 'root')),
    );
    await tester.pumpAndSettle();

    // Scroll horizontal group selector and tap Special group
    final specialLabel = find.text(t.group_special);
    await tester.ensureVisible(specialLabel);
    await tester.tap(specialLabel);
    await tester.pumpAndSettle();

    // Open dropdown and select trades_dex
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.region_trades_dex).last);
    await tester.pumpAndSettle();

    expect(find.byType(SpecialGamesFilterChipsSection), findsOneWidget);
    expect(find.byKey(const Key('switch_include_trades')), findsNothing);
    expect(find.byKey(const Key('switch_include_gifts')), findsNothing);
    expect(find.byKey(const Key('switch_include_glitch')), findsNothing);

    // Select Karmesin / Purpur chip and create
    final svChip = find.byKey(const Key('special_game_chip_sv'));
    await tester.ensureVisible(svChip);
    await tester.tap(svChip);
    await tester.pumpAndSettle();

    final createBtn = find.text(t.create_dex_btn);
    await tester.ensureVisible(createBtn);
    await tester.tap(createBtn);
    await tester.pumpAndSettle();

    expect(capturedRegion, 'trades_dex');
    expect(capturedGames, ['sv']);
  });

  testWidgets('EditDexDialog loads persisted specialGames, resets, and saves updated selection', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    List<String>? savedGames;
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
        includeUnderleveled: any(named: 'includeUnderleveled'),
        includeEvents: any(named: 'includeEvents'),
        eventRegions: any(named: 'eventRegions'),
        eventCategories: any(named: 'eventCategories'),
        eventTypes: any(named: 'eventTypes'),
        eventViewMode: any(named: 'eventViewMode'),
        specialGames: any(named: 'specialGames'),
      ),
    ).thenAnswer((inv) async {
      savedGames = List<String>.from(inv.namedArguments[#specialGames] as List);
    });

    final dex = UserDex(
      id: 'trades_1',
      title: 'Mein Tausch-Dex',
      region: 'trades_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      specialGames: const ['sv'],
    );

    await tester.pumpWidget(wrap(EditDexDialog(provider: mockDexProvider, dex: dex)));
    await tester.pumpAndSettle();

    expect(find.byType(SpecialGamesFilterChipsSection), findsOneWidget);
    expect(find.byKey(const Key('edit_switch_include_trades')), findsNothing);

    // Reset button should clear selection to []
    final resetBtn = find.byKey(const Key('special_games_reset_btn'));
    expect(resetBtn, findsOneWidget);
    await tester.tap(resetBtn);
    await tester.pumpAndSettle();

    // Select rby chip
    await tester.tap(find.byKey(const Key('special_game_chip_rby')));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.save));
    await tester.pumpAndSettle();

    expect(savedGames, ['rby']);
  });

  testWidgets('SpecialGamesFilterChipsSection renders without overflow at 320x480 and updates on locale switch', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    List<String> selected = [];
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return wrap(
            SingleChildScrollView(
              child: SpecialGamesFilterChipsSection(
                selectedGames: selected,
                onGamesChanged: (next) => setState(() => selected = next),
              ),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Alle'), findsWidgets);

    // Switch locale dynamically to EN
    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpWidget(
      wrap(
        SingleChildScrollView(
          child: SpecialGamesFilterChipsSection(
            selectedGames: const ['sv'],
            onGamesChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Reset'), findsOneWidget);
  });

  testWidgets('SpecialGamesFilterChipsSection localizes game chip labels across non-DE/EN locales at 320x480', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final expectations = <(AppLocale, String, String, String)>[
      (AppLocale.fr, 'Rouge / Bleu / Jaune', 'Écarlate / Violet', 'Légendes : Z-A'),
      (AppLocale.ja, '赤 / 緑 / 青 / ピカチュウ', 'スカーレット / バイオレット', 'LEGENDS Z-A'),
      (AppLocale.zhHans, '红 / 绿 / 蓝 / 皮卡丘', '朱 / 紫', '传说 Z-A'),
      (AppLocale.ru, 'Красный / Синий / Жёлтый', 'Алый / Фиолетовый', 'Легенды: Z-A'),
    ];

    for (final (locale, rbyLabel, svLabel, zaLabel) in expectations) {
      LocaleSettings.setLocaleSync(locale);
      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: SpecialGamesFilterChipsSection(
              selectedGames: const ['sv'],
              onGamesChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(rbyLabel), findsOneWidget, reason: 'rby for $locale');
      expect(find.text(svLabel), findsOneWidget, reason: 'sv for $locale');
      expect(find.text(zaLabel), findsOneWidget, reason: 'za for $locale');
    }
  });
}
