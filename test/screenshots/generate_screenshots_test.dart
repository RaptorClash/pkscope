import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:universal_io/io.dart' as io;

import 'package:pkscope/i18n/language_registry.g.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/providers/theme_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/dex/dex_screen.dart';
import 'package:pkscope/screens/home/create_dex_bottom_sheet.dart';
import 'package:pkscope/screens/home/home_screen.dart';
import 'package:pkscope/screens/mobile_scanner/mobile_camera_tracker_screen.dart';
import 'package:pkscope/screens/pokemon_info/pokemon_info_screen.dart';
import 'package:pkscope/screens/settings/settings_screen.dart';
import 'package:pkscope/screens/shiny_hunt/multi_hunt_dashboard_screen.dart';
import 'package:pkscope/screens/shiny_hunt/shiny_hunts_hub_screen.dart';
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/mobile_scanner/mobile_ocr_driver.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/utils/dex_entry_builder.dart';

final bool _generateScreenshots =
    io.Platform.environment['GENERATE_SCREENSHOTS'] == 'true';
final String _onlyLangsRaw =
    io.Platform.environment['SCREENSHOT_LANGS'] ?? '';

/// Minimal 1x1 transparent PNG fallback when a sprite isn't pre-cached.
final Uint8List _transparent1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeHttpHeaders implements io.HttpHeaders {
  @override
  io.ContentType? get contentType => io.ContentType('image', 'png');

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  void forEach(void Function(String name, List<String> values) action) {
    action('content-type', const ['image/png']);
  }

  @override
  List<String>? operator [](String name) =>
      name.toLowerCase() == 'content-type' ? const ['image/png'] : null;

  @override
  String? value(String name) =>
      name.toLowerCase() == 'content-type' ? 'image/png' : null;
}

class _LocalSpriteHttpResponse extends Stream<List<int>>
    implements io.HttpClientResponse {
  final Uint8List _bytes;

  _LocalSpriteHttpResponse(this._bytes);

  @override
  final int statusCode = 200;

  @override
  int get contentLength => _bytes.length;

  @override
  io.HttpClientResponseCompressionState get compressionState =>
      io.HttpClientResponseCompressionState.notCompressed;

  @override
  io.HttpHeaders get headers => _FakeHttpHeaders();

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => 'OK';

  @override
  List<io.RedirectInfo> get redirects => const [];

  @override
  Future<io.Socket> detachSocket() async =>
      throw UnsupportedError('detachSocket');

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_bytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _LocalSpriteHttpRequest implements io.HttpClientRequest {
  @override
  final Uri uri;
  final String cacheRoot;

  _LocalSpriteHttpRequest(this.uri, this.cacheRoot);

  @override
  io.HttpHeaders get headers => _FakeHttpHeaders();

  @override
  int contentLength = -1;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = false;

  @override
  void add(List<int> data) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {}

  @override
  Future<io.HttpClientResponse> close() async {
    final pathStr = uri.path;
    const prefix = '/PokeAPI/sprites/master/sprites/';
    Uint8List bytes = _transparent1x1Png;
    final idx = pathStr.indexOf(prefix);
    if (idx != -1) {
      final rel = pathStr.substring(idx + prefix.length);
      final localFile = io.File(p.joinAll([cacheRoot, ...rel.split('/')]));
      if (localFile.existsSync()) {
        bytes = localFile.readAsBytesSync();
      }
    }
    return _LocalSpriteHttpResponse(bytes);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _LocalSpriteHttpClient implements io.HttpClient {
  final String cacheRoot;

  _LocalSpriteHttpClient(this.cacheRoot);

  @override
  bool autoUncompress = true;

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  int? maxConnectionsPerHost;

  @override
  String? userAgent;

  @override
  Future<io.HttpClientRequest> getUrl(Uri url) async =>
      _LocalSpriteHttpRequest(url, cacheRoot);

  @override
  Future<io.HttpClientRequest> openUrl(String method, Uri url) async =>
      _LocalSpriteHttpRequest(url, cacheRoot);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _LocalSpriteHttpOverrides extends io.HttpOverrides {
  final String cacheRoot;

  _LocalSpriteHttpOverrides(this.cacheRoot);

  @override
  io.HttpClient createHttpClient(io.SecurityContext? context) =>
      _LocalSpriteHttpClient(cacheRoot);
}

Future<void> _loadSystemFonts() async {
  final flutterRoot =
      io.Platform.environment['FLUTTER_ROOT'] ?? r'C:\src\flutter';
  final fontSpecs = <String, List<String>>{
    'MaterialIcons': [
      p.join(
        flutterRoot,
        'bin',
        'cache',
        'artifacts',
        'material_fonts',
        'MaterialIcons-Regular.otf',
      ),
    ],
    'PKScopeUI': [
      r'C:\Windows\Fonts\segoeui.ttf',
      r'C:\Windows\Fonts\segoeuib.ttf',
      r'C:\Windows\Fonts\segoeuii.ttf',
    ],
    'PKScopeJP': [
      r'C:\Windows\Fonts\YuGothR.ttc',
      r'C:\Windows\Fonts\msgothic.ttc',
    ],
    'PKScopeKR': [
      r'C:\Windows\Fonts\malgun.ttf',
      r'C:\Windows\Fonts\malgunbd.ttf',
    ],
    'PKScopeSC': [
      r'C:\Windows\Fonts\msyh.ttc',
      r'C:\Windows\Fonts\msyhbd.ttc',
    ],
    'PKScopeTC': [
      r'C:\Windows\Fonts\msjh.ttc',
      r'C:\Windows\Fonts\msjhbd.ttc',
    ],
    'PKScopeSym': [
      r'C:\Windows\Fonts\seguisym.ttf',
      r'C:\Windows\Fonts\seguiemj.ttf',
    ],
  };

  for (final entry in fontSpecs.entries) {
    final loader = FontLoader(entry.key);
    var loaded = false;
    for (final filePath in entry.value) {
      final f = io.File(filePath);
      if (f.existsSync()) {
        final bytes = await f.readAsBytes();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
        loaded = true;
      }
    }
    if (loaded) {
      try {
        await loader.load();
      } catch (e) {
        debugPrint('Font load warning for ${entry.key}: $e');
      }
    }
  }
}

Future<void> _captureBoundary(
  WidgetTester tester,
  GlobalKey key,
  String outPath,
) async {
  // Wait for async isolates (DexEntryBuilder/BoxGenerator) and cached sprite decoding
  for (var i = 0; i < 45; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 90)));
    await tester.pump(const Duration(milliseconds: 40));
    if (i >= 5 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  // Advance FakeAsync clock past CachedNetworkImage fadeInDuration (150ms+)
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 120));

  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = boundary.toImageSync(pixelRatio: 1.25);
  final bytes = await tester.runAsync(() async {
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });

  final outFile = io.File(outPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsBytesSync(bytes!, flush: true);
  debugPrint('[shot] wrote $outPath (${bytes.length} bytes)');
}

Widget _buildScreenshotApp({
  required GlobalKey boundaryKey,
  required DexProvider dexProvider,
  required ShinyHuntProvider huntProvider,
  required SettingsProvider settingsProvider,
  required ThemeProvider themeProvider,
  required TutorialProvider tutorialProvider,
  required Widget home,
}) {
  final darkTheme = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: themeProvider.darkPrimaryColor,
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: themeProvider.darkBackgroundColor,
    fontFamily: 'PKScopeUI',
    fontFamilyFallback: const [
      'PKScopeJP',
      'PKScopeKR',
      'PKScopeSC',
      'PKScopeTC',
      'PKScopeSym',
    ],
    useMaterial3: true,
  );

  return RepaintBoundary(
    key: boundaryKey,
    child: TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
          ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
          ChangeNotifierProvider<TutorialProvider>.value(value: tutorialProvider),
          ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
        ],
        child: MaterialApp(
          key: ValueKey('app_${identityHashCode(boundaryKey)}'),
          title: 'PKScope',
          debugShowCheckedModeBanner: false,
          locale: LocaleSettings.currentLocale.flutterLocale,
          supportedLocales: AppLocaleUtils.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: darkTheme,
          darkTheme: darkTheme,
          themeMode: ThemeMode.dark,
          home: home,
        ),
      ),
    ),
  );
}

void main() {
  if (!_generateScreenshots) {
    test(
      'screenshot generator is disabled unless GENERATE_SCREENSHOTS=true',
      () {},
    );
    return;
  }

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('generate multi-language screenshots', (tester) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    PackageInfo.setMockInitialValues(
      appName: 'PKScope',
      packageName: 'com.raptorclash.pkscope',
      version: '1.7.0',
      buildNumber: '9',
      buildSignature: '',
    );

    final repoRoot = io.Directory.current.path;
    final spriteCacheDir = p.join(repoRoot, 'build', 'screenshot_cache', 'sprites');
    io.HttpOverrides.global = _LocalSpriteHttpOverrides(spriteCacheDir);

    debugPrint('[shot] loading system fonts...');
    await tester.runAsync(_loadSystemFonts);
    debugPrint('[shot] system fonts loaded.');

    final refDbBytes =
        io.File(p.join(repoRoot, 'assets', 'db', 'pokedex.sqlite')).readAsBytesSync();
    DatabaseService.bundledPokedexBytesLoaderOverride = () async => refDbBytes;

    final demoDbRoot =
        io.Directory.systemTemp.createTempSync('pkscope_screenshots_db_');
    debugPrint('[shot] temp db root: ${demoDbRoot.path}');
    final cacheTmpDir = io.Directory(p.join(demoDbRoot.path, 'cache'))
      ..createSync(recursive: true);
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      return cacheTmpDir.path;
    });
    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
      await DatabaseService.instance.closeAppDatabaseForTesting();
      await DatabaseService.instance.closeUserDatabase();
      DatabasePathHelper.resetOverrides();
      DatabaseService.bundledPokedexBytesLoaderOverride = null;
      if (demoDbRoot.existsSync()) {
        demoDbRoot.deleteSync(recursive: true);
      }
    });

    // Ensure DatabasePathHelper points cleanly to our isolated demo folder
    io.File(p.join(demoDbRoot.path, 'pubspec.yaml')).writeAsStringSync('name: demo\n');
    final dbDir = io.Directory(p.join(demoDbRoot.path, 'database'))
      ..createSync(recursive: true);
    io.File(p.join(dbDir.path, 'pokedex.sqlite')).writeAsBytesSync(refDbBytes);
    DatabasePathHelper.overrideCurrentDirectory = demoDbRoot;

    SharedPreferences.setMockInitialValues({
      'language': 'en',
      'pokemonLanguage': 'auto',
      'themeMode': 'dark',
      'skip_all_tutorials': true,
      'completed_tutorial_version': 3,
      'v1_6_update_announced': true,
      'scanner_update_announced': true,
    });
    final prefs = await SharedPreferences.getInstance();
    debugPrint('[shot] prefs initialized, seeding user_data...');

    // Seed rich realistic user data
    final kantoDex = UserDex(
      id: 'dex_kanto',
      title: 'Kanto Living Dex',
      region: 'kanto_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: [
        '1', '2', '3', '4', '5', '6', '7', '8', '9',
        '10', '11', '12', '16', '17', '18', '25', '26',
        '133', '149', '150', '151',
      ],
      shinyIds: ['6', '25', '150'],
      viewMode: 'box',
    );
    final nationalDex = UserDex(
      id: 'dex_national',
      title: 'National Living Dex',
      region: 'national_overall',
      includeGenders: true,
      includeRegional: true,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: [
        for (int i = 1; i <= 25; i++) '$i',
        '133', '150', '249', '384', '448', '700', '887', '1007',
      ],
      shinyIds: ['6', '25', '150', '384', '700'],
      viewMode: 'box',
    );
    final shinyDex = UserDex(
      id: 'dex_shiny_kalos',
      title: 'Kalos Shiny Dex',
      region: 'kalos_central_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
      caughtIds: ['650', '653', '656', '700'],
      shinyIds: ['650', '653', '656', '700'],
      viewMode: 'box',
    );
    final zaDex = UserDex(
      id: 'dex_legends_za',
      title: 'Legends: Z-A Living Dex',
      region: 'lumiose_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['152', '155', '158', '448'],
      shinyIds: ['448'],
      viewMode: 'box',
    );

    final folderLiving = DexFolder(id: 'folder_living', title: 'Living Dex Collection');
    final folderShiny = DexFolder(id: 'folder_shiny', title: 'Shiny Challenges');

    await tester.runAsync(() async {
      final dbSvc = DatabaseService.instance;
      await dbSvc.saveUserDexWithPokemon(kantoDex);
      await dbSvc.saveUserDexWithPokemon(nationalDex);
      await dbSvc.saveUserDexWithPokemon(shinyDex);
      await dbSvc.saveUserDexWithPokemon(zaDex);
      await dbSvc.saveFolder(folderLiving);
      await dbSvc.saveFolder(folderShiny);
      await dbSvc.saveStructure({
        'root': ['folder_living', 'folder_shiny', 'dex_legends_za'],
        'folder_living': ['dex_kanto', 'dex_national'],
        'folder_shiny': ['dex_shiny_kalos'],
      });
      await dbSvc.shinyHuntDao.saveShinyHunt(
        ShinyHunt(
          id: 'hunt_rayquaza',
          title: 'Sky Pillar Rayquaza',
          pokemonId: 384,
          pokemonName: 'Rayquaza',
          game: 'Emerald',
          generation: 3.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          targetDexId: 'dex_national',
          currentEncounters: 2847,
          priorPhaseEncounters: 1210,
          phase: 2,
          incrementStep: 1,
          phaseHistory: [
            ShinyPhaseEntry(
              phaseNumber: 1,
              encounters: 1210,
              caughtPokemonId: 42,
              caughtPokemonName: 'Golbat',
              completedAt: DateTime.utc(2026, 11, 20),
            ),
          ],
          createdAt: DateTime.utc(2026, 11, 10),
          updatedAt: DateTime.utc(2026, 12, 8),
        ),
      );
      await dbSvc.shinyHuntDao.saveShinyHunt(
        ShinyHunt(
          id: 'hunt_eevee',
          title: 'Masuda Moon Ball Eevee',
          pokemonId: 133,
          pokemonName: 'Eevee',
          game: 'Scarlet / Violet',
          generation: 9.0,
          method: 'Masuda Method',
          baseOdds: 683.0,
          targetDexId: 'dex_national',
          currentEncounters: 412,
          incrementStep: 1,
          createdAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 8),
        ),
      );
      await dbSvc.shinyHuntDao.saveShinyHunt(
        ShinyHunt(
          id: 'hunt_mewtwo',
          title: 'Cerulean Cave Mewtwo',
          pokemonId: 150,
          pokemonName: 'Mewtwo',
          game: 'FireRed',
          generation: 3.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          targetDexId: 'dex_kanto',
          currentEncounters: 1920,
          incrementStep: 1,
          status: 'paused',
          createdAt: DateTime.utc(2026, 10, 5),
          updatedAt: DateTime.utc(2026, 11, 15),
        ),
      );
      await dbSvc.shinyHuntDao.saveShinyHunt(
        ShinyHunt(
          id: 'hunt_charizard',
          title: 'Charmander Masuda',
          pokemonId: 4,
          pokemonName: 'Charmander',
          game: 'Sword / Shield',
          generation: 8.0,
          method: 'Masuda Method',
          baseOdds: 512.0,
          targetDexId: 'dex_kanto',
          currentEncounters: 318,
          incrementStep: 1,
          status: 'completed',
          completedAt: DateTime.utc(2026, 11, 25),
          createdAt: DateTime.utc(2026, 11, 1),
          updatedAt: DateTime.utc(2026, 11, 25),
        ),
      );
    });

    debugPrint('[shot] seeding demo DB & initializing providers...');
    late ThemeProvider themeProvider;
    late SettingsProvider settingsProvider;
    late TutorialProvider tutorialProvider;
    late DexProvider dexProvider;
    late ShinyHuntProvider huntProvider;

    await tester.runAsync(() async {
      themeProvider = ThemeProvider();
      settingsProvider = SettingsProvider();
      tutorialProvider = TutorialProvider(prefs);
      dexProvider = DexProvider();
      await dexProvider.initialized;
      huntProvider = ShinyHuntProvider(
        dexProvider: dexProvider,
        enableTimer: false,
      );
      await huntProvider.initialized;
    });
    debugPrint('[shot] providers ready (${dexProvider.allPokemon.length} pokemon).');

    final ocrEncounterFile = io.File(
      p.join(repoRoot, 'build', 'screenshot_cache', 'ocr_encounter.png'),
    );
    final Uint8List? ocrPreviewBytes = ocrEncounterFile.existsSync()
        ? ocrEncounterFile.readAsBytesSync()
        : null;

    final filterSet = _onlyLangsRaw.trim().isEmpty
        ? null
        : _onlyLangsRaw
              .split(',')
              .map((s) => s.trim().toLowerCase())
              .where((s) => s.isNotEmpty)
              .toSet();

    final langs = LanguageRegistry.supportedAppLanguages
        .where((l) => filterSet == null || filterSet.contains(l.code.toLowerCase()))
        .toList();

    for (final langCfg in langs) {
      final langCode = langCfg.code;
      final slug = langCode.toLowerCase();
      final outDir = p.join(repoRoot, 'build', 'screenshot_raw', slug);

      settingsProvider.setLanguage(langCode);
      settingsProvider.setPokemonLanguage('auto');
      if (settingsProvider.themeMode != ThemeMode.dark) {
        settingsProvider.toggleTheme();
      }
      await tester.pump();

      final effectivePokeLang = settingsProvider.effectivePokemonLanguage;
      final kantoOrder = dexProvider.allAvailableDexes['kanto_regional'];
      final kantoEntries = DexEntryBuilder.buildDisplayEntries(
        kantoDex,
        dexProvider.allPokemon,
        const [],
        language: effectivePokeLang,
      );
      expect(kantoEntries, isNotEmpty, reason: 'Kanto entries must load');
      expect(kantoOrder, isNotEmpty);

      Future<void> setSize(double w, double h) async {
        tester.view.physicalSize = Size(w, h);
        tester.view.devicePixelRatio = 1.0;
        await tester.pump();
      }

      // 1. HOME SCREEN (expanded folder + dex cards)
      await setSize(920, 680);
      final homeKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: homeKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: const HomeScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      // Expand first folder so inner dexes are visible
      final livingFolderText = find.text('Living Dex Collection');
      if (livingFolderText.evaluate().isNotEmpty) {
        await tester.tap(livingFolderText.first);
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));
      }
      await _captureBoundary(tester, homeKey, p.join(outDir, 'home.png'));

      // 2. PC BOX VIEW
      await setSize(980, 680);
      final boxKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: boxKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: DexScreen(
            key: ValueKey('box_$slug'),
            initialDex: kantoDex.copyWith(viewMode: 'box'),
            pokemonList: dexProvider.allPokemon,
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, boxKey, p.join(outDir, 'dex_box.png'));

      // 3. BOX EDIT MODE
      final editBtn = find.byIcon(Icons.checklist);
      if (editBtn.evaluate().isNotEmpty) {
        await tester.tap(editBtn.first);
        await tester.pump(const Duration(milliseconds: 200));
        // Select first two Pokémon slots so the bottom edit action bar appears
        final gridCards = find.descendant(
          of: find.byType(GridView),
          matching: find.byType(InkWell),
        );
        if (gridCards.evaluate().length >= 2) {
          await tester.tap(gridCards.at(0), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(gridCards.at(1), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 150));
        }
      }
      await _captureBoundary(tester, boxKey, p.join(outDir, 'dex_edit.png'));

      // 4. LIST VIEW
      await setSize(980, 680);
      final listKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: listKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: DexScreen(
            key: ValueKey('list_$slug'),
            initialDex: kantoDex.copyWith(viewMode: 'list'),
            pokemonList: dexProvider.allPokemon,
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, listKey, p.join(outDir, 'dex_list.png'));

      // 5. POKEMON DETAIL SCREEN (Charizard #6)
      await setSize(920, 740);
      final detailIdx = kantoEntries.indexWhere((e) => e.pokemon.id == 6);
      final detailKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: detailKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: PokemonInfoScreen(
            key: ValueKey('detail_$slug'),
            entries: kantoEntries,
            initialIndex: detailIdx >= 0 ? detailIdx : 0,
            dexId: kantoDex.id,
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump(const Duration(milliseconds: 250));
      await _captureBoundary(tester, detailKey, p.join(outDir, 'pokemon_detail.png'));

      // 6. DEX CREATION & FILTERS
      await setSize(560, 740);
      final createKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: createKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: Scaffold(
            body: CreateDexBottomSheet(
              key: ValueKey('create_$slug'),
              provider: dexProvider,
              currentFolderId: 'root',
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, createKey, p.join(outDir, 'dex_creation.png'));

      // 7. SHINY HUNTS - MULTI-HUNT DASHBOARD (active hunts + rules)
      await setSize(980, 680);
      final huntDashKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: huntDashKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: MultiHuntDashboardScreen(key: ValueKey('hunt_dash_$slug')),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(
        tester,
        huntDashKey,
        p.join(outDir, 'shiny_hunts_active.png'),
      );

      // 8. SHINY HUNTS HUB (3 tabs: Active / Paused / Completed)
      await setSize(920, 680);
      final huntHubKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: huntHubKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: ShinyHuntsHubScreen(
            key: ValueKey('hunt_hub_$slug'),
            initialTabIndex: 0,
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(
        tester,
        huntHubKey,
        p.join(outDir, 'shiny_hunts_overview.png'),
      );

      // 9. OCR SCANNER (MobileCameraTrackerScreen split view with static encounter)
      await setSize(880, 660);
      final rayquaza = dexProvider.allPokemon.firstWhere(
        (p) => p.id == 384,
        orElse: () => Pokemon(
          id: 384,
          nameDe: 'Rayquaza',
          nameEn: 'Rayquaza',
          hasGenderDifferences: false,
          genderRate: -1,
          captureRate: 45,
          evolutionChainId: 199,
          eggGroups: const ['no-eggs'],
          weight: 206.5,
          speed: 95,
          forms: const [],
        ),
      );
      final rayquazaLocalized = rayquaza.getName(effectivePokeLang);
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([
          PokemonMatcherEntry(
            id: 384,
            name: rayquazaLocalized,
            language: effectivePokeLang,
          ),
        ]),
        settings: ScannerSettings.defaults().copyWith(
          preprocessProfile: OcrPreprocessProfile.cameraDisplay,
        ),
        encounterCooldown: Duration.zero,
      );
      final cameraSource = MobileCameraSource(
        ocrDriver: MobileOcrDriver(
          customRecognizer: (_, _) async => ['Wild $rayquazaLocalized appeared!'],
        ),
      );
      final ocrKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: ocrKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: MobileCameraTrackerScreen(
            key: ValueKey('ocr_$slug'),
            coordinator: coordinator,
            cameraSource: cameraSource,
            initialDexId: kantoDex.id,
            disableHardwareCamera: true,
            initialSplitView: true,
            availableCamerasOverride: const <CameraDescription>[],
            staticPreviewBytes: ocrPreviewBytes,
          ),
        ),
      );
      await tester.runAsync(() async {
        await coordinator.processFrameText('Wild $rayquazaLocalized appeared! Lv. 70');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, ocrKey, p.join(outDir, 'ocr_scanner.png'));

      // 10. SETTINGS SCREEN
      await setSize(880, 740);
      final settingsKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: settingsKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: SettingsScreen(key: ValueKey('settings_$slug')),
        ),
      );
      await tester.runAsync(() async {
        await coordinator.dispose();
        await cameraSource.dispose();
      });
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, settingsKey, p.join(outDir, 'settings.png'));
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
