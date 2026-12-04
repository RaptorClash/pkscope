import 'dart:io';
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
  });
}
