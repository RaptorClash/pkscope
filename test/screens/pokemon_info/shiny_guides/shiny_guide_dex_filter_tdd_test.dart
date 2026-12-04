import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/models/shiny_hunt.dart';
import 'package:pokevault/providers/dex_provider.dart';
import 'package:pokevault/providers/shiny_hunt_provider.dart';
import 'package:pokevault/screens/pokemon_info/shiny_guide_widget.dart';
import 'package:pokevault/screens/shiny_hunt/dialogs/create_edit_hunt_dialog.dart';
import 'package:pokevault/services/database_service.dart';
import '../../../e2e/helpers/e2e_test_helper.dart';

class _MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _MockPathProviderPlatform(this.tempDir);

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;
  @override
  Future<String?> getApplicationSupportPath() async => tempDir.path;
  @override
  Future<String?> getTemporaryPath() async => tempDir.path;
}

class _MockWakelockPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
  @override
  Future<bool> get enabled async => false;
  @override
  bool get isMock => true;
}

class _FakeHuntDb extends Fake implements DatabaseService {
  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async => [];
}

class _MockHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient extends Fake implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();
}

class _MockHttpClientRequest extends Fake implements HttpClientRequest {
  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();
}

class _MockHttpHeaders extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _MockHttpClientResponse extends Fake implements HttpClientResponse {
  @override
  int get statusCode => 200;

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
}

final Uint8List _kTransparentImage = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
  0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
  0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
  0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
  0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    HttpOverrides.global = _MockHttpOverrides();
    WakelockPlusPlatformInterface.instance = _MockWakelockPlatform();
    wakelockPlusPlatformInstance = _MockWakelockPlatform();

    tempDir = Directory.systemTemp.createTempSync('pokevault_shiny_dex_filter_test_');
    PathProviderPlatform.instance = _MockPathProviderPlatform(tempDir);

    final assetDb = File('assets/db/pokedex.sqlite');
    if (assetDb.existsSync()) {
      assetDb.copySync('${tempDir.path}/pokedex.sqlite');
    }
    SharedPreferences.setMockInitialValues({'app_db_version': 21});
    await DatabaseService.instance.appDatabase;
  });

  tearDownAll(() async {
    try {
      final appDb = await DatabaseService.instance.appDatabase;
      await appDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  late MockDexProvider mockDexProvider;
  late ShinyHuntProvider huntProvider;

  Pokemon makePokemon({
    required int id,
    required String nameDe,
    required String nameEn,
  }) {
    return Pokemon(
      id: id,
      nameDe: nameDe,
      nameEn: nameEn,
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: ['field'],
      weight: 7.9,
      speed: 65,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: id,
          types: ['fire'],
          exclusiveRegions: [],
        ),
      ],
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_db_version': 21});
    LocaleSettings.setLocaleSync(AppLocale.de);
    mockDexProvider = MockDexProvider();
    huntProvider = ShinyHuntProvider(
      databaseService: _FakeHuntDb(),
      enableTimer: false,
    );
    await huntProvider.initialized;

    when(() => mockDexProvider.allPokemon).thenReturn([
      makePokemon(id: 1, nameDe: 'Bisasam', nameEn: 'Bulbasaur'),
      makePokemon(id: 25, nameDe: 'Pikachu', nameEn: 'Pikachu'),
      makePokemon(id: 92, nameDe: 'Nebulak', nameEn: 'Gastly'),
      makePokemon(id: 155, nameDe: 'Feurigel', nameEn: 'Cyndaquil'),
      makePokemon(id: 403, nameDe: 'Sheinux', nameEn: 'Shinx'),
      makePokemon(id: 495, nameDe: 'Serpifeu', nameEn: 'Snivy'),
      makePokemon(id: 570, nameDe: 'Zorua', nameEn: 'Zorua'),
    ]);
    when(() => mockDexProvider.userDexes).thenReturn([
      createTestUserDex(id: 'hgss_dex', title: 'Johto HG/SS', region: 'updated_johto_regional'),
      createTestUserDex(id: 'sinnoh_dex', title: 'Sinnoh DPPt', region: 'sinnoh_regional'),
      createTestUserDex(id: 'kanto_dex', title: 'Kanto', region: 'kanto_regional'),
      createTestUserDex(id: 'bw_dex', title: 'Einall S/W', region: 'unova_regional'),
      createTestUserDex(id: 'b2w2_dex', title: 'Einall S2/W2', region: 'updated_unova_regional'),
      createTestUserDex(id: 'alola_dex', title: 'Alola S/M', region: 'alola_regional'),
      createTestUserDex(id: 'nat_dex', title: 'National', region: 'national_overall'),
    ]);
  });

  Future<void> waitForLoaded(WidgetTester tester) async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (DateTime.now().isBefore(deadline)) {
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        return;
      }
    }
    throw Exception('Timed out waiting for ShinyGuideWidget to load');
  }

  testWidgets('HGSS Dex shows only Gen 4 auto-expanded without Poke-Radar and toggles all gens', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final cyndaquil = makePokemon(id: 155, nameDe: 'Feurigel', nameEn: 'Cyndaquil');
    final entry = createTestEntry(pokemon: cyndaquil, uniqueId: '155');

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: mockDexProvider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShinyGuideWidget(entry: entry, dexId: 'hgss_dex'),
            ),
          ),
        ),
      ),
    );

    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));

    // Open main Shiny Guide card
    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));

    // Only Generation 4 should be rendered, and auto-expanded (so HGSS Starter text is already visible)
    expect(find.text('Generation 4'), findsOneWidget);
    expect(find.text('Generation 2'), findsNothing);
    expect(find.text('Generation 3'), findsNothing);
    expect(find.text('Generation 5'), findsNothing);
    expect(find.text(t.shiny_gen4_hgss_starter_title), findsOneWidget);
    // Poke-Radar must NOT appear for HGSS
    expect(find.text(t.shiny_gen4_radar_title), findsNothing);
    // DPPt CCG link must NOT appear for HGSS
    expect(find.text(t.shiny_gen4_ccg_link_dppt), findsNothing);
    expect(find.text(t.shiny_gen4_ccg_link_hgss), findsOneWidget);

    // Toggle button "Alle Generationen anzeigen" must be visible
    final showAllFinder = find.text(t.shiny_guide_show_all_gens);
    expect(showAllFinder, findsOneWidget);
    await tester.ensureVisible(showAllFinder);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(showAllFinder);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));

    // Now other generations should appear and toggle label switches
    expect(find.text('Generation 2'), findsOneWidget);
    expect(find.text('Generation 3'), findsOneWidget);
    expect(find.text(t.shiny_guide_show_only_dex.replaceAll('{dex}', 'HG/SS')), findsOneWidget);

    // Toggle back to HGSS-only
    await tester.tap(find.text(t.shiny_guide_show_only_dex.replaceAll('{dex}', 'HG/SS')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Generation 2'), findsNothing);
    expect(find.text('Generation 4'), findsOneWidget);

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('National Dex shows all generations and hides the regional toggle button', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final cyndaquil = makePokemon(id: 155, nameDe: 'Feurigel', nameEn: 'Cyndaquil');
    final entry = createTestEntry(pokemon: cyndaquil, uniqueId: '155');

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: mockDexProvider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShinyGuideWidget(entry: entry, dexId: 'nat_dex'),
            ),
          ),
        ),
      ),
    );

    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Generation 2'), findsOneWidget);
    expect(find.text('Generation 4'), findsOneWidget);
    expect(find.text(t.shiny_guide_show_all_gens), findsNothing);
  });

  testWidgets('Kanto Dex shows Gen 1 and Gen 3 only', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final bulbasaur = makePokemon(id: 1, nameDe: 'Bisasam', nameEn: 'Bulbasaur');
    final entry = createTestEntry(pokemon: bulbasaur, uniqueId: '1');

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: mockDexProvider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShinyGuideWidget(entry: entry, dexId: 'kanto_dex'),
            ),
          ),
        ),
      ),
    );

    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Generation 1'), findsOneWidget);
    expect(find.text('Generation 3'), findsOneWidget);
    expect(find.text('Generation 2'), findsNothing);
    expect(find.text('Generation 4'), findsNothing);
    expect(find.text(t.shiny_guide_show_all_gens), findsOneWidget);
  });

  testWidgets('Adversarial: 320x480 layout without overflow and DE <-> EN runtime locale switch', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final cyndaquil = makePokemon(id: 155, nameDe: 'Feurigel', nameEn: 'Cyndaquil');
    final entry = createTestEntry(pokemon: cyndaquil, uniqueId: '155');

    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Builder(
                  builder: (ctx) {
                    Translations.of(ctx);
                    return ShinyGuideWidget(
                      key: ValueKey('guide_${LocaleSettings.currentLocale.languageCode}'),
                      entry: entry,
                      dexId: 'hgss_dex',
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Alle Generationen anzeigen'), findsOneWidget);
    expect(tester.takeException(), isNull);

    LocaleSettings.setLocaleSync(AppLocale.en);
    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Show all generations'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CreateEditHuntDialog hides Poke-Radar for HGSS and hides Shiny Charm for BW1', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // 1. HGSS Dex -> no Poke-Radar in method dropdown
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CreateEditHuntDialog(
              key: ValueKey('dialog_hgss'),
              initialPokemonId: 155,
              initialPokemonName: 'Feurigel',
              initialDexId: 'hgss_dex',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final methodDropdown = find.byWidgetPredicate(
      (w) => w is DropdownButtonFormField<String> && (w.key?.toString().contains('method') ?? false),
    );
    expect(methodDropdown, findsOneWidget);
    await tester.tap(methodDropdown);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('HGSS Starter Soft Reset'), findsWidgets);
    expect(find.text('Poké-Radar (Kette 40+)'), findsNothing);

    // Close dropdown menu
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 300));

    // 2. BW1 Dex -> Shiny Charm switch is hidden
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CreateEditHuntDialog(
              key: ValueKey('dialog_bw1'),
              initialPokemonId: 495,
              initialPokemonName: 'Serpifeu',
              initialDexId: 'bw_dex',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(t.shiny_hunt_has_charm), findsNothing);

    // 3. B2W2 Dex -> Shiny Charm switch IS shown
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CreateEditHuntDialog(
              key: ValueKey('dialog_b2w2'),
              initialPokemonId: 495,
              initialPokemonName: 'Serpifeu',
              initialDexId: 'b2w2_dex',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(t.shiny_hunt_has_charm), findsOneWidget);

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets("Strict regional filter hides N's Zorua Gen 5 in Alola Dex until Show All is tapped", (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final zorua = makePokemon(id: 570, nameDe: 'Zorua', nameEn: 'Zorua');
    final nZoruaEntry = createTestEntry(
      pokemon: zorua,
      uniqueId: '570_special_336_n_unova_normal',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: mockDexProvider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShinyGuideWidget(entry: nZoruaEntry, dexId: 'alola_dex'),
            ),
          ),
        ),
      ),
    );

    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));

    // In Alola Dex (Gen 7), Gen 5 must NOT be displayed by default
    expect(find.text(t.shiny_guide_gen5), findsNothing);
    expect(find.text(t.shiny_guide_show_all_gens), findsOneWidget);

    // Tapping "Alle Generationen anzeigen" reveals Gen 5
    await tester.tap(find.text(t.shiny_guide_show_all_gens));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(t.shiny_guide_gen5), findsOneWidget);

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('CreateEditHuntDialog preserves explicit initialGame and initialGeneration over regional dex defaults', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Case A: kanto_regional + explicit Gen 1 Silph Scope must NOT be overwritten to FRLG (Gen 3)
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CreateEditHuntDialog(
              key: ValueKey('dialog_kanto_gen1'),
              initialPokemonId: 92,
              initialPokemonName: 'Nebulak',
              initialDexId: 'kanto_dex',
              initialGame: 'Rot / Blau / Gelb',
              initialGeneration: 1.0,
              initialMethod: 'Pokémon-Turm / Silph Scope',
              initialBaseOdds: 8192.0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(
        t.hunt_game_label
            .replaceAll('{game}', 'Rot / Blau / Gelb')
            .replaceAll('{gen}', '1'),
      ),
      findsOneWidget,
    );
    expect(find.text('Pokémon-Turm / Silph Scope'), findsOneWidget);

    // Case B: hgss_dex + explicit Gen 9 ("Show all generations") must NOT be overwritten to HGSS (Gen 4)
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CreateEditHuntDialog(
              key: ValueKey('dialog_hgss_gen9'),
              initialPokemonId: 25,
              initialPokemonName: 'Pikachu',
              initialDexId: 'hgss_dex',
              initialGame: 'Karmesin / Purpur',
              initialGeneration: 9.0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(
        t.hunt_game_label
            .replaceAll('{game}', 'Karmesin / Purpur')
            .replaceAll('{gen}', '9'),
      ),
      findsOneWidget,
    );

    // Case C: Regression — hgss_dex WITHOUT explicit initialGame/initialGeneration auto-selects HGSS (Gen 4)
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CreateEditHuntDialog(
              key: ValueKey('dialog_hgss_default'),
              initialPokemonId: 155,
              initialPokemonName: 'Feurigel',
              initialDexId: 'hgss_dex',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(
        t.hunt_game_label
            .replaceAll('{game}', 'HeartGold / SoulSilver')
            .replaceAll('{gen}', '4'),
      ),
      findsOneWidget,
    );

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('ShinyGuideWidget Unova toggle button updates short label on runtime locale switch DE <-> EN', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      LocaleSettings.setLocaleSync(AppLocale.de);
    });

    final snivy = makePokemon(id: 495, nameDe: 'Serpifeu', nameEn: 'Snivy');
    final entry = createTestEntry(pokemon: snivy, uniqueId: '495');

    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<DexProvider>.value(
          value: mockDexProvider,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Builder(
                  builder: (ctx) {
                    Translations.of(ctx);
                    return ShinyGuideWidget(
                      key: const ValueKey('unova_guide'),
                      entry: entry,
                      dexId: 'bw_dex',
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await waitForLoaded(tester);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(t.shiny_guide_title));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump(const Duration(milliseconds: 300));

    final showAllFinder = find.text(t.shiny_guide_show_all_gens);
    expect(showAllFinder, findsOneWidget);
    await tester.tap(showAllFinder);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Nur S/W anzeigen'), findsOneWidget);

    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Show only B/W'), findsOneWidget);

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump(const Duration(seconds: 15));
  });
}
