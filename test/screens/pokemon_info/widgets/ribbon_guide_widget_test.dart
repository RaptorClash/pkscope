import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/ribbon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/pokemon_info/widgets/marks_widget.dart';
import 'package:pkscope/screens/pokemon_info/widgets/ribbon_detail_dialog.dart';
import 'package:pkscope/screens/pokemon_info/widgets/ribbon_guide_banner.dart';
import 'package:pkscope/screens/pokemon_info/widgets/ribbons_widget.dart';
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/ribbon_handbook_helper.dart';

class MockDexProvider extends Mock implements DexProvider {}

class MockSettingsProvider extends Mock implements SettingsProvider {}

class _MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => Directory.systemTemp.path;

  @override
  Future<String?> getApplicationSupportPath() async => Directory.systemTemp.path;

  @override
  Future<String?> getTemporaryPath() async => Directory.systemTemp.path;

  @override
  Future<String?> getLibraryPath() async => Directory.systemTemp.path;

  @override
  Future<String?> getDownloadsPath() async => Directory.systemTemp.path;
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

  late Directory isolatedDbRoot;

  setUpAll(() {
    HttpOverrides.global = _MockHttpOverrides();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    PathProviderPlatform.instance = _MockPathProviderPlatform();
    isolatedDbRoot = Directory.systemTemp.createTempSync('ribbon_guide_widget_test_');
    File('${isolatedDbRoot.path}${Platform.pathSeparator}pubspec.yaml')
        .writeAsStringSync('name: pkscope_test\n');
    DatabasePathHelper.overrideCurrentDirectory = isolatedDbRoot;
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await DatabaseService.instance.closeAppDatabaseForTesting();
    DatabasePathHelper.resetOverrides();
    if (isolatedDbRoot.existsSync()) {
      try {
        isolatedDbRoot.deleteSync(recursive: true);
      } catch (_) {}
    }
    HttpOverrides.global = null;
  });

  setUp(() {
    LocaleSettings.setLocale(AppLocale.en);
  });

  group('RibbonGuideBanner', () {
    testWidgets('renders region target, handles tap, and switches locale cleanly', (tester) async {
      String? launchedUrl;
      const target = RibbonHandbookTarget(
        slug: 'hoenn',
        url: 'https://sites.google.com/view/athis-ribbon-handbook/hoenn',
        regionKey: 'ribbon_region_hoenn',
      );

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: RibbonGuideBanner(
                target: target,
                onLaunchUrl: (url) async {
                  launchedUrl = url;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Ribbon Master Guide'), findsOneWidget);
      expect(find.textContaining('Hoenn (Gen 3)'), findsOneWidget);
      expect(find.byIcon(Icons.open_in_new), findsOneWidget);

      await tester.tap(find.byType(RibbonGuideBanner));
      await tester.pump();
      expect(launchedUrl, target.url);

      // Runtime locale switch EN -> DE
      LocaleSettings.setLocale(AppLocale.de);
      await tester.pumpAndSettle();
      expect(find.text('Ribbon-Master-Guide'), findsOneWidget);
      expect(find.textContaining('Start: Hoenn (Gen 3)'), findsOneWidget);
    });

    testWidgets('renders home fallback cleanly without overflow on narrow 320x480 and landscape 480x320',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RibbonGuideBanner(
                  target: RibbonHandbookHelper.homeTarget,
                  onLaunchUrl: (_) async {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text("Athi's Ribbon Handbook (Step-by-Step Guide)"), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(480, 320));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('RibbonDetailDialog', () {
    testWidgets('hides placeholder description, renders chips, sanitized location, and opens handbook URL',
        (tester) async {
      String? launchedUrl;
      final ribbon = Ribbon(
        id: 'champion-ribbon',
        nameEn: 'Champion Ribbon',
        nameDe: 'Band des Champs',
        descEn: 'No description available.',
        descDe: 'No description available.',
        titleDe: 'Champ',
        locationDe: 'Prachtpolis City | / | Indigo Plateau',
        imageUrl: 'https://example.com/champion.png',
        isMark: 0,
        minGen: 3,
        availableGames: const ['ruby', 'sapphire', 'emerald'],
      );

      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => RibbonDetailDialog.show(
                    ctx,
                    ribbon: ribbon,
                    lang: 'en',
                    onLaunchUrl: (url) async {
                      launchedUrl = url;
                    },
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
      expect(tester.takeException(), isNull);

      expect(find.text('Champion Ribbon'), findsOneWidget);
      expect(find.text('No description available.'), findsNothing);
      expect(find.text('From Gen 3'), findsOneWidget);
      expect(find.text('Ruby'), findsOneWidget);
      expect(find.text('Sapphire'), findsOneWidget);
      expect(find.text('Emerald'), findsOneWidget);
      expect(find.text('Champ'), findsNothing);
      expect(find.text('Prachtpolis City / Indigo Plateau'), findsNothing);

      await tester.tap(find.text('Open in Handbook'));
      await tester.pump();
      expect(launchedUrl, 'https://sites.google.com/view/athis-ribbon-handbook/hoenn');
    });

    testWidgets('shows German title and sanitized location for de and de-DE locales',
        (tester) async {
      final ribbon = Ribbon(
        id: 'champion-ribbon',
        nameEn: 'Champion Ribbon',
        nameDe: 'Band des Champs',
        descEn: 'No description available.',
        descDe: 'No description available.',
        titleDe: 'Champ',
        locationDe: 'Prachtpolis City | / | Indigo Plateau',
        imageUrl: 'https://example.com/champion.png',
        isMark: 0,
        minGen: 3,
        availableGames: const ['ruby', 'sapphire', 'emerald'],
      );

      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final lang in ['de', 'de-DE']) {
        await tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => RibbonDetailDialog.show(
                      ctx,
                      ribbon: ribbon,
                      lang: lang,
                      onLaunchUrl: (_) async {},
                    ),
                    child: Text('Open_$lang'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open_$lang'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Champ'), findsOneWidget);
        expect(find.text('Prachtpolis City / Indigo Plateau'), findsOneWidget);

        await tester.tap(find.text(t.close));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('shows localized Japanese description and falls back to English for nl', (tester) async {
      final ribbon = Ribbon(
        id: 'partner-mark',
        nameEn: 'Partner Mark',
        nameDe: 'Partner-Zeichen',
        descEn: 'A mark for a friendly Pokémon.',
        descDe: 'Zeichen eines zutraulichen Pokémon.',
        titleDe: 'Verlässlicher Partner',
        locationDe: 'Paldea',
        imageUrl: 'https://example.com/partner.png',
        isMark: 1,
        minGen: 9,
        availableGames: const ['scar', 'vio'],
        names: const {
          'en': 'Partner Mark',
          'ja': 'あいぼうのあかし',
        },
        descs: const {
          'en': 'A mark for a friendly Pokémon.',
          'ja': 'いつも いっしょに いる あかし。',
        },
      );

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => RibbonDetailDialog.show(
                    ctx,
                    ribbon: ribbon,
                    lang: 'ja',
                    onLaunchUrl: (_) async {},
                  ),
                  child: const Text('OpenJA'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OpenJA'));
      await tester.pumpAndSettle();
      expect(find.text('あいぼうのあかし'), findsOneWidget);
      expect(find.text('いつも いっしょに いる あかし。'), findsOneWidget);
      expect(find.text('Verlässlicher Partner'), findsNothing);

      await tester.tap(find.text(t.close));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => RibbonDetailDialog.show(
                    ctx,
                    ribbon: ribbon,
                    lang: 'nl',
                    onLaunchUrl: (_) async {},
                  ),
                  child: const Text('OpenNL'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OpenNL'));
      await tester.pumpAndSettle();
      expect(find.text('Partner Mark'), findsOneWidget);
      expect(find.text('A mark for a friendly Pokémon.'), findsOneWidget);
      expect(find.text('Verlässlicher Partner'), findsNothing);
    });

    testWidgets('hides Available Games header when minGen <= 0 and availableGames is empty',
        (tester) async {
      final ribbon = Ribbon(
        id: 'mystery-ribbon',
        nameEn: 'Mystery Ribbon',
        nameDe: 'Mysteriöses Band',
        descEn: 'A rare ribbon.',
        descDe: 'Ein seltenes Band.',
        titleDe: '',
        locationDe: '',
        imageUrl: 'https://example.com/mystery.png',
        isMark: 0,
        minGen: 0,
        availableGames: const [],
      );

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => RibbonDetailDialog.show(
                    ctx,
                    ribbon: ribbon,
                    lang: 'en',
                    onLaunchUrl: (_) async {},
                  ),
                  child: const Text('OpenMystery'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OpenMystery'));
      await tester.pumpAndSettle();
      expect(find.text('Mystery Ribbon'), findsOneWidget);
      expect(find.text('Available Games'), findsNothing);
    });

    testWidgets('uses high-contrast amber accent color in light and dark themes',
        (tester) async {
      final ribbon = Ribbon(
        id: 'contrast-ribbon',
        nameEn: 'Contrast Ribbon',
        nameDe: 'Kontrast-Band',
        descEn: 'A readable ribbon.',
        descDe: 'Ein gut lesbares Band.',
        titleDe: '',
        locationDe: '',
        imageUrl: 'https://example.com/contrast.png',
        isMark: 0,
        minGen: 3,
        availableGames: const ['ruby'],
      );
      const target = RibbonHandbookTarget(
        slug: 'hoenn',
        url: 'https://sites.google.com/view/athis-ribbon-handbook/hoenn',
        regionKey: 'ribbon_region_hoenn',
      );

      // Light mode
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: Column(
                children: [
                  RibbonGuideBanner(target: target, onLaunchUrl: (_) async {}),
                  RibbonDetailDialog(
                    ribbon: ribbon,
                    lang: 'en',
                    onLaunchUrl: (_) async {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final lightBannerIcon = tester.widget<Icon>(find.byIcon(Icons.open_in_new));
      expect(lightBannerIcon.color, Colors.amber.shade900);
      final lightDialogText = tester.widget<Text>(find.text('Open in Handbook'));
      expect(lightDialogText.style?.color, Colors.amber.shade900);

      // Dark mode
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: Column(
                children: [
                  RibbonGuideBanner(target: target, onLaunchUrl: (_) async {}),
                  RibbonDetailDialog(
                    ribbon: ribbon,
                    lang: 'en',
                    onLaunchUrl: (_) async {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final darkBannerIcon = tester.widget<Icon>(find.byIcon(Icons.open_in_new));
      expect(darkBannerIcon.color, Colors.amber.shade400);
      final darkDialogText = tester.widget<Text>(find.text('Open in Handbook'));
      expect(darkDialogText.style?.color, Colors.amber.shade400);
    });
  });

  group('RibbonsWidget & MarksWidget integration', () {
    testWidgets('both widgets display RibbonGuideBanner above search field when expanded', (tester) async {
      final mockDexProvider = MockDexProvider();
      when(() => mockDexProvider.userDexes).thenReturn([
        UserDex.fallback('national_overall'),
      ]);

      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['Field', 'Fairy'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );
      final entry = DexDisplayEntry(
        pokemon: pikachu,
        uniqueId: '25',
        displaySuffix: '',
        imageUrl: 'https://example.com/25.png',
      );

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: ChangeNotifierProvider<DexProvider>.value(
                value: mockDexProvider,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      RibbonsWidget(
                        entry: entry,
                        dexId: 'national_overall',
                        ribbonsKey: GlobalKey(),
                      ),
                      MarksWidget(
                        entry: entry,
                        dexId: 'national_overall',
                        marksKey: GlobalKey(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        if (find.byType(ExpansionTile).evaluate().length >= 2) {
          break;
        }
      }

      // Expand Ribbons tile and verify banner appears above search TextField
      await tester.tap(find.text(t.ribbons));
      await tester.pumpAndSettle();
      expect(find.byType(RibbonGuideBanner), findsOneWidget);

      final bannerTop = tester.getTopLeft(find.byType(RibbonGuideBanner).first).dy;
      final searchTop = tester.getTopLeft(find.byType(TextField).first).dy;
      expect(bannerTop, lessThan(searchTop));

      // Long-press a ribbon tile inside the GridView to open RibbonDetailDialog
      final ribbonGestures = find.descendant(
        of: find.descendant(
          of: find.byType(RibbonsWidget),
          matching: find.byType(GridView),
        ),
        matching: find.byType(GestureDetector),
      );
      await tester.ensureVisible(ribbonGestures.first);
      await tester.pumpAndSettle();
      await tester.longPress(ribbonGestures.first);
      await tester.pumpAndSettle();
      expect(find.byType(RibbonDetailDialog), findsOneWidget);
      await tester.tap(find.text(t.close));
      await tester.pumpAndSettle();

      // Scroll to Marks tile, expand it, and verify banner appears there too
      await tester.ensureVisible(find.text(t.marks));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.marks));
      await tester.pumpAndSettle();
      expect(find.byType(RibbonGuideBanner), findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('RibbonsWidget respects SettingsProvider.effectivePokemonLanguage over app locale',
        (tester) async {
      final mockDexProvider = MockDexProvider();
      final mockSettingsProvider = MockSettingsProvider();
      when(() => mockDexProvider.userDexes).thenReturn([
        UserDex.fallback('national_overall'),
      ]);
      when(() => mockSettingsProvider.effectivePokemonLanguage).thenReturn('ja');

      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['Field', 'Fairy'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );
      final entry = DexDisplayEntry(
        pokemon: pikachu,
        uniqueId: '25',
        displaySuffix: '',
        imageUrl: 'https://example.com/25.png',
      );

      LocaleSettings.setLocale(AppLocale.en);

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: MultiProvider(
                providers: [
                  ChangeNotifierProvider<DexProvider>.value(
                    value: mockDexProvider,
                  ),
                  ChangeNotifierProvider<SettingsProvider>.value(
                    value: mockSettingsProvider,
                  ),
                ],
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      RibbonsWidget(
                        entry: entry,
                        dexId: 'national_overall',
                        ribbonsKey: GlobalKey(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        if (find.byType(ExpansionTile).evaluate().isNotEmpty) {
          break;
        }
      }

      await tester.tap(find.text(t.ribbons));
      await tester.pumpAndSettle();

      // Search for Japanese Champion Ribbon name while app UI locale is EN.
      await tester.enterText(find.byType(TextField).first, 'チャンプリ');
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(GridView),
          matching: find.text('チャンプリボン'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(GridView),
          matching: find.text('Champion Ribbon'),
        ),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
