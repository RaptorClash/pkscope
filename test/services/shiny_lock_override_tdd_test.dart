import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/dex_view_models.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/providers/dex_provider.dart';
import 'package:pokevault/providers/settings_provider.dart';
import 'package:pokevault/providers/tutorial_provider.dart';
import 'package:pokevault/screens/dex/dex_box_view.dart';
import 'package:pokevault/screens/dex/dex_list_view.dart';
import 'package:pokevault/screens/dex/widgets/box_view/dex_box_slot_item.dart';
import 'package:pokevault/screens/pokemon_info/widgets/pokemon_info_widgets.dart';
import 'package:pokevault/screens/settings/widgets/misc_settings_cards.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:pokevault/services/shiny_lock_service.dart';
import 'package:pokevault/utils/dex_logic_helper.dart';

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

class _MockDexProvider extends Mock implements DexProvider {}

class _TestBoxActionDelegate extends BoxActionDelegate {
  @override
  void onSelectionChanged(int boxIndex, int itemIndex) {}

  @override
  void onInsertPokemon(int boxIndex, int insertIndex) {}

  @override
  void onMovePokemon(String sourceUniqueId, int targetBoxIndex, int targetIndex) {}

  @override
  void onSwapPokemon(String sourceUniqueId, int targetBoxIndex, int targetIndex) {}

  @override
  void onMovePokemonWithSource(String sourceUniqueId, int targetBoxIndex, int targetIndex, int? sourceBoxIndex, int? sourceSlotIndex) {}

  @override
  void onSwapPokemonWithSource(String sourceUniqueId, int targetBoxIndex, int targetIndex, int? sourceBoxIndex, int? sourceSlotIndex) {}

  @override
  void onMoveMultiplePokemon(List<String> sourceUniqueIds, int targetBoxIndex, int targetIndex) {}

  @override
  void onInfoScreenReturned() {}
}

class _TestHttpClient extends Fake implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _TestHttpClientRequest();
}

class _TestHttpClientRequest extends Fake implements HttpClientRequest {
  @override
  final HttpHeaders headers = _TestHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _TestHttpClientResponse();
}

class _TestHttpHeaders extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _TestHttpClientResponse extends Fake implements HttpClientResponse {
  @override
  int get statusCode => 200;

  @override
  int get contentLength => _transparentPng.length;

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
    return Stream<List<int>>.fromIterable([_transparentPng]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

final Uint8List _transparentPng = Uint8List.fromList(<int>[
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
    tempDir = Directory.systemTemp.createTempSync('shiny_lock_override_tdd_');
    PathProviderPlatform.instance = _MockPathProviderPlatform(tempDir);
    SharedPreferences.setMockInitialValues({
      'app_db_version': DatabaseService.currentAppDbVersion,
    });
    final assetDb = File('assets/db/pokedex.sqlite');
    if (assetDb.existsSync()) {
      assetDb.copySync('${tempDir.path}/pokedex.sqlite');
    }
    await DatabaseService.instance.appDatabase;
  });

  tearDownAll(() async {
    try {
      final db = await DatabaseService.instance.appDatabase;
      await db.close();
      final userDb = await DatabaseService.instance.userDatabase;
      await userDb.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() {
    ShinyLockService.allowOverride = false;
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  tearDown(() {
    ShinyLockService.allowOverride = false;
  });

  Pokemon buildSpikyPichu() {
    return Pokemon(
      id: 172,
      nameDe: 'Pichu',
      nameEn: 'Pichu',
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['no-eggs'],
      weight: 2.0,
      speed: 60,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 2,
          imageId: 172,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'spiky-eared',
          formType: 'other',
          minGen: 4,
          imageId: 172,
          types: const ['electric'],
          exclusiveRegions: const ['updated_johto_regional'],
        ),
      ],
    );
  }

  group('ShinyLockService Spiky-eared Pichu & Override Logic (TDD)', () {
    test('172_spiky-eared is shiny-locked by default and lock status stays true even when allowOverride is enabled', () {
      final pichu = buildSpikyPichu();
      final spikyEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_spiky-eared',
        displaySuffix: ' (Strubbelohr)',
        imageUrl: 'https://example.com/172-spiky-eared.png',
        form: pichu.forms[1],
      );
      final normalEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_normal',
        displaySuffix: '',
        imageUrl: 'https://example.com/172.png',
        form: pichu.forms[0],
      );

      expect(ShinyLockService.isShinyLocked(normalEntry, dexRegion: 'updated_johto_regional'), isFalse);
      expect(ShinyLockService.isShinyLocked(spikyEntry, dexRegion: 'updated_johto_regional'), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked('172_spiky-eared', dexRegion: 'updated_johto_regional'), isTrue);

      final reasonDe = ShinyLockService.getShinyLockReason(
        spikyEntry,
        dexRegion: 'updated_johto_regional',
        lang: 'de',
      );
      final reasonEn = ShinyLockService.getShinyLockReason(
        spikyEntry,
        dexRegion: 'updated_johto_regional',
        lang: 'en',
      );
      expect(reasonDe.toLowerCase(), contains('strubbelohr'));
      expect(reasonEn.toLowerCase(), contains('spiky-eared'));

      // Blocking checks respect allowOverride
      expect(ShinyLockService.isBlockingShinyLock(spikyEntry, dexRegion: 'updated_johto_regional'), isTrue);
      expect(ShinyLockService.isUniqueIdBlockingShinyLock('172_spiky-eared', dexRegion: 'updated_johto_regional'), isTrue);

      ShinyLockService.allowOverride = true;
      expect(ShinyLockService.isShinyLocked(spikyEntry, dexRegion: 'updated_johto_regional'), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked('172_spiky-eared', dexRegion: 'updated_johto_regional'), isTrue);
      expect(ShinyLockService.isBlockingShinyLock(spikyEntry, dexRegion: 'updated_johto_regional'), isFalse);
      expect(ShinyLockService.isUniqueIdBlockingShinyLock('172_spiky-eared', dexRegion: 'updated_johto_regional'), isFalse);
    });
  });

  group('DexProvider Toggle Enforcement vs Override (TDD)', () {
    test('DexProvider blocks locked shiny toggles by default and allows them when allowOverride is true', () async {
      SharedPreferences.setMockInitialValues({
        'app_db_version': DatabaseService.currentAppDbVersion,
      });
      final dexProvider = DexProvider();
      await dexProvider.initialized;

      final shinyDex = dexProvider.createDex(
        'HGSS Shiny',
        'updated_johto_regional',
        false,
        false,
        false,
        false,
        true,
        true,
        'root',
      );

      // 1. Default: allowOverride = false -> blocked
      ShinyLockService.allowOverride = false;
      dexProvider.togglePokemon(shinyDex.id, '172_spiky-eared');
      dexProvider.toggleShiny(shinyDex.id, '494_normal');
      expect(DexLogicHelper.isPokemonCaught(shinyDex, '172_spiky-eared'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(shinyDex, '494_normal'), isFalse);

      // 2. Override enabled: allowOverride = true -> allowed and removable
      ShinyLockService.allowOverride = true;
      dexProvider.togglePokemon(shinyDex.id, '172_spiky-eared');
      dexProvider.toggleShiny(shinyDex.id, '494_normal');
      dexProvider.toggleShiny(shinyDex.id, '25_cosplay');

      expect(DexLogicHelper.isPokemonCaught(shinyDex, '172_spiky-eared'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(shinyDex, '494_normal'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(shinyDex, '25_cosplay'), isTrue);

      // Uncheck again cleanly
      dexProvider.togglePokemon(shinyDex.id, '172_spiky-eared');
      dexProvider.toggleShiny(shinyDex.id, '494_normal');
      expect(DexLogicHelper.isPokemonCaught(shinyDex, '172_spiky-eared'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(shinyDex, '494_normal'), isFalse);
    });
  });

  group('SettingsProvider Shiny-Lock Override Persistence (TDD)', () {
    test('defaults to false, updates ShinyLockService.allowOverride, and persists to SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsProvider();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(settings.allowShinyLockOverride, isFalse);
      expect(ShinyLockService.allowOverride, isFalse);

      await settings.setAllowShinyLockOverride(true);
      expect(settings.allowShinyLockOverride, isTrue);
      expect(ShinyLockService.allowOverride, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('allowShinyLockOverride'), isTrue);

      // Re-initialize a fresh SettingsProvider from persisted SharedPreferences
      ShinyLockService.allowOverride = false;
      final reloaded = SettingsProvider();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(reloaded.allowShinyLockOverride, isTrue);
      expect(ShinyLockService.allowOverride, isTrue);
    });
  });

  group('UI Widget Tests for Shiny-Lock Override (TDD)', () {
    testWidgets('GeneralCard renders Shiny-Lock override switch without overflow at 320x480 and toggles DE/EN', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsProvider();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      final tutorial = TutorialProvider(prefs);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<TutorialProvider>.value(value: tutorial),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: GeneralCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final overrideSwitch = find.byKey(const Key('settings_allow_shiny_lock_override_switch'));
      expect(overrideSwitch, findsOneWidget);
      expect(settings.allowShinyLockOverride, isFalse);

      await tester.ensureVisible(overrideSwitch);
      await tester.tap(overrideSwitch);
      await tester.pumpAndSettle();

      expect(settings.allowShinyLockOverride, isTrue);
      expect(ShinyLockService.allowOverride, isTrue);

      // Switch locale DE -> EN and verify no overflow
      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('PokemonStatusTogglesWidget keeps lock badge visible while enabling shiny switch when override is true', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'allowShinyLockOverride': true,
        'language': 'de',
      });
      final settings = SettingsProvider();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

      final mockDex = _MockDexProvider();
      final dex = UserDex(
        id: 'hgss_dex',
        title: 'HGSS',
        region: 'updated_johto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: false,
      );
      when(() => mockDex.userDexes).thenReturn([dex]);
      when(() => mockDex.toggleShiny(any(), any(), targetState: any(named: 'targetState')))
          .thenReturn(null);

      final pichu = buildSpikyPichu();
      final spikyEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_spiky-eared',
        displaySuffix: ' (Strubbelohr)',
        imageUrl: 'https://example.com/172-spiky-eared.png',
        form: pichu.forms[1],
      );

      final caughtKey = GlobalKey();
      final shinyKey = GlobalKey();
      final alphaKey = GlobalKey();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PokemonStatusTogglesWidget(
                  dexId: dex.id,
                  entry: spikyEntry,
                  isCaught: true,
                  isShiny: false,
                  isAlpha: false,
                  provider: mockDex,
                  caughtStatusKey: caughtKey,
                  shinyStatusKey: shinyKey,
                  alphaToggleKey: alphaKey,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Badge & lock reason remain visible!
      expect(find.text(t.shiny_lock_badge), findsOneWidget);
      expect(find.textContaining('Strubbelohr'), findsOneWidget);

      // Shiny switch MUST be enabled when override is active
      final shinySwitchFinder = find.descendant(
        of: find.byKey(shinyKey),
        matching: find.byType(SwitchListTile),
      );
      final switchWidget = tester.widget<SwitchListTile>(shinySwitchFinder);
      expect(switchWidget.onChanged, isNotNull);

      await tester.tap(shinySwitchFinder);
      await tester.pumpAndSettle();
      verify(() => mockDex.toggleShiny('hgss_dex', '172_spiky-eared', targetState: true)).called(1);
    });

    testWidgets('PokemonStatusTogglesWidget allows unchecking an already-shiny locked entry when override is false', (tester) async {
      SharedPreferences.setMockInitialValues({
        'allowShinyLockOverride': false,
        'language': 'de',
      });
      final settings = SettingsProvider();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

      final mockDex = _MockDexProvider();
      final dex = UserDex(
        id: 'hgss_dex',
        title: 'HGSS',
        region: 'updated_johto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: false,
      );
      when(() => mockDex.userDexes).thenReturn([dex]);
      when(() => mockDex.toggleShiny(any(), any(), targetState: any(named: 'targetState')))
          .thenReturn(null);

      final pichu = buildSpikyPichu();
      final spikyEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_spiky-eared',
        displaySuffix: ' (Strubbelohr)',
        imageUrl: 'https://example.com/172-spiky-eared.png',
        form: pichu.forms[1],
      );

      final caughtKey = GlobalKey();
      final shinyKey = GlobalKey();
      final alphaKey = GlobalKey();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PokemonStatusTogglesWidget(
                  dexId: dex.id,
                  entry: spikyEntry,
                  isCaught: true,
                  isShiny: true,
                  isAlpha: false,
                  provider: mockDex,
                  caughtStatusKey: caughtKey,
                  shinyStatusKey: shinyKey,
                  alphaToggleKey: alphaKey,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shinySwitchFinder = find.descendant(
        of: find.byKey(shinyKey),
        matching: find.byType(SwitchListTile),
      );
      final switchWidget = tester.widget<SwitchListTile>(shinySwitchFinder);
      expect(switchWidget.value, isTrue);
      expect(switchWidget.onChanged, isNotNull);

      await tester.tap(shinySwitchFinder);
      await tester.pumpAndSettle();
      verify(() => mockDex.toggleShiny('hgss_dex', '172_spiky-eared', targetState: false)).called(1);
    });

    testWidgets('PokemonStatusTogglesWidget disables Caught switch in Shiny Dex when locked & uncaught, but allows unchecking when already caught', (tester) async {
      SharedPreferences.setMockInitialValues({
        'allowShinyLockOverride': false,
        'language': 'de',
      });
      final settings = SettingsProvider();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

      final mockDex = _MockDexProvider();
      final shinyDex = UserDex(
        id: 'hgss_shiny_dex',
        title: 'HGSS Shiny',
        region: 'updated_johto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: true,
      );
      when(() => mockDex.userDexes).thenReturn([shinyDex]);
      when(() => mockDex.togglePokemon(any(), any(), targetState: any(named: 'targetState')))
          .thenReturn(null);

      final pichu = buildSpikyPichu();
      final spikyEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_spiky-eared',
        displaySuffix: ' (Strubbelohr)',
        imageUrl: 'https://example.com/172-spiky-eared.png',
        form: pichu.forms[1],
      );

      // Case 1: uncaught & blocked -> Caught switch disabled
      final caughtKey1 = GlobalKey();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PokemonStatusTogglesWidget(
                  dexId: shinyDex.id,
                  entry: spikyEntry,
                  isCaught: false,
                  isShiny: false,
                  isAlpha: false,
                  provider: mockDex,
                  caughtStatusKey: caughtKey1,
                  shinyStatusKey: GlobalKey(),
                  alphaToggleKey: GlobalKey(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final caughtSwitch1 = tester.widget<SwitchListTile>(
        find.descendant(of: find.byKey(caughtKey1), matching: find.byType(SwitchListTile)),
      );
      expect(caughtSwitch1.onChanged, isNull);

      // Case 2: already caught & override disabled -> Caught switch enabled to uncheck
      final caughtKey2 = GlobalKey();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PokemonStatusTogglesWidget(
                  dexId: shinyDex.id,
                  entry: spikyEntry,
                  isCaught: true,
                  isShiny: true,
                  isAlpha: false,
                  provider: mockDex,
                  caughtStatusKey: caughtKey2,
                  shinyStatusKey: GlobalKey(),
                  alphaToggleKey: GlobalKey(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final caughtSwitchFinder2 = find.descendant(
        of: find.byKey(caughtKey2),
        matching: find.byType(SwitchListTile),
      );
      final caughtSwitch2 = tester.widget<SwitchListTile>(caughtSwitchFinder2);
      expect(caughtSwitch2.value, isTrue);
      expect(caughtSwitch2.onChanged, isNotNull);

      await tester.tap(caughtSwitchFinder2);
      await tester.pumpAndSettle();
      verify(() => mockDex.togglePokemon('hgss_shiny_dex', '172_spiky-eared', targetState: false)).called(1);
    });

    testWidgets('DexListView & DexBoxSlotItem allow unchecking already-caught locked entries in Shiny Dex when override is false', (tester) async {
      await HttpOverrides.runZoned(() async {
        SharedPreferences.setMockInitialValues({
          'allowShinyLockOverride': false,
          'language': 'de',
        });
        final settings = SettingsProvider();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

        final mockDex = _MockDexProvider();
        when(() => mockDex.togglePokemon(any(), any(), targetState: any(named: 'targetState')))
            .thenReturn(null);

        final pichu = buildSpikyPichu();
        final spikyEntry = DexDisplayEntry(
          pokemon: pichu,
          uniqueId: '172_spiky-eared',
          displaySuffix: ' (Strubbelohr)',
          imageUrl: 'https://example.com/172-spiky-eared.png',
          form: pichu.forms[1],
        );

        final shinyDexWithCaught = UserDex(
          id: 'hgss_shiny_caught',
          title: 'HGSS Shiny',
          region: 'updated_johto_regional',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: true,
          isShinyDex: true,
          caughtIds: ['172_spiky-eared'],
          shinyIds: ['172_spiky-eared'],
        );

        // 1. DexListView: caught locked entry CAN be tapped to uncheck
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DexProvider>.value(value: mockDex),
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: DexListView(
                  displayList: [spikyEntry],
                  liveDex: shinyDexWithCaught,
                  provider: mockDex,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byType(InkWell).first);
        await tester.pump();
        verify(() => mockDex.togglePokemon('hgss_shiny_caught', '172_spiky-eared')).called(1);

        // 2. DexBoxSlotItem: caught locked entry CAN be tapped to uncheck
        final box = BoxData('Box 1', 'updated_johto_regional', [spikyEntry], 6);
        final pageController = PageController();
        addTearDown(pageController.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DexProvider>.value(value: mockDex),
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 120,
                  height: 120,
                  child: DexBoxSlotItem(
                    entry: spikyEntry,
                    index: 0,
                    boxIndex: 0,
                    box: box,
                    boxes: [box],
                    boxOrderedEntries: [spikyEntry],
                    liveDex: shinyDexWithCaught,
                    provider: mockDex,
                    pageController: pageController,
                    isEditMode: false,
                    selectedForEdit: const {},
                    highlightedIds: const {},
                    isSearchActive: false,
                    actionDelegate: _TestBoxActionDelegate(),
                    isDragging: false,
                    draggedMultiIds: const [],
                    hoveredSlotIndex: null,
                    hoveredBoxIndex: null,
                    hoveredIsEdge: false,
                    onHoverChanged: (_, _, _) {},
                    onDragStateChanged: (_, _) {},
                    onStopEdgeScroll: () {},
                    getSelectedPokemonIds: () => const [],
                    screenWidth: 400,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byType(InkWell).first);
        await tester.pump();
        verify(() => mockDex.togglePokemon('hgss_shiny_caught', '172_spiky-eared')).called(1);
      }, createHttpClient: (_) => _TestHttpClient());
    });
  });

  group('DB Deployment Version & Spiky-eared Pichu Alpha Exclusion (TDD)', () {
    test('DatabaseService.currentAppDbVersion is bumped to at least 31 for updated pokedex.sqlite', () {
      expect(DatabaseService.currentAppDbVersion, greaterThanOrEqualTo(31));
    });

    test('DexLogicHelper.isAlphaEligible returns false for 172_spiky-eared and true for normal 172 Pichu', () async {
      final pichu = buildSpikyPichu();
      final normalEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_normal',
        displaySuffix: '',
        imageUrl: 'https://example.com/172.png',
        form: pichu.forms[0],
      );
      final spikyEntry = DexDisplayEntry(
        pokemon: pichu,
        uniqueId: '172_spiky-eared',
        displaySuffix: ' (Strubbelohr)',
        imageUrl: 'https://example.com/172-spiky-eared.png',
        form: pichu.forms[1],
      );

      expect(await DexLogicHelper.isAlphaEligible(normalEntry), isTrue);
      expect(await DexLogicHelper.isAlphaEligible(spikyEntry), isFalse);
    });
  });
}
