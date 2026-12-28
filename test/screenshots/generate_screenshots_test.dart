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
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/providers/theme_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/desktop_tracker/desktop_tracker_screen.dart';
import 'package:pkscope/screens/dex/box_edit_screen.dart';
import 'package:pkscope/screens/dex/dex_screen.dart';
import 'package:pkscope/screens/dex/widgets/box_view/dex_box_slot_item.dart';
import 'package:pkscope/screens/home/create_dex_bottom_sheet.dart';
import 'package:pkscope/screens/home/home_screen.dart';
import 'package:pkscope/screens/mobile_scanner/mobile_camera_tracker_screen.dart';
import 'package:pkscope/screens/pokemon_info/pokemon_info_screen.dart';
import 'package:pkscope/screens/pokemon_info/widgets/breeding_info_widget.dart';
import 'package:pkscope/screens/settings/settings_screen.dart';
import 'package:pkscope/screens/shiny_hunt/multi_hunt_dashboard_screen.dart';
import 'package:pkscope/screens/shiny_hunt/shiny_hunts_hub_screen.dart';
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/mobile_scanner/mobile_ocr_driver.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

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
    'monospace': [
      r'C:\Windows\Fonts\consola.ttf',
      r'C:\Windows\Fonts\consolab.ttf',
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
  for (var i = 0; i < 85; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 90)));
    await tester.pump(const Duration(milliseconds: 40));
    if (i >= 6 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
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

    // Seed rich realistic user data modeled after real collections
    const nationalCaughtSubset = <String>[
      '2', '5', '6', '7', '8', '9', '10', '11', '12',
      '13', '14', '15', '17', '18', '19_normal_m', '21', '22',
      '23', '24', '25_normal_m', '25', '26_normal_m', '26', '27', '29',
      '133', '149', '150', '151', '249', '384', '448', '700', '887', '1007',
    ];
    final nationalDex = UserDex(
      id: 'dex_national',
      title: 'Nationaldex',
      region: 'national_overall',
      includeGenders: true,
      includeRegional: true,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: nationalCaughtSubset,
      shinyIds: ['6', '25', '25_normal_m', '150', '384', '700'],
      viewMode: 'box',
    );
    final nationalShinyDex = UserDex(
      id: 'dex_national_shiny',
      title: 'National Dex Shiny',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
      caughtIds: [for (int i = 1; i <= 20; i++) '$i', '150', '384', '448'],
      shinyIds: [for (int i = 1; i <= 20; i++) '$i', '150', '384', '448'],
      viewMode: 'box',
    );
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
      caughtIds: ['2', '5', '6', '7', '8', '9', '10', '11', '12', '25', '26', '150', '151'],
      shinyIds: ['6', '25'],
      viewMode: 'box',
    );
    final alolaDex = UserDex(
      id: 'dex_alola',
      title: 'Alola',
      region: 'alola_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: const [],
      shinyIds: const [],
      viewMode: 'box',
    );
    final kalosCentralDex = UserDex(
      id: 'dex_kalos_central',
      title: 'Kalos (Central)',
      region: 'kalos_central_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['650', '651', '652', '653', '654', '655', '656', '657', '658'],
      shinyIds: ['658'],
      viewMode: 'box',
    );
    final kalosCoastalDex = UserDex(
      id: 'dex_kalos_coastal',
      title: 'Kalos (Coastal)',
      region: 'kalos_coastal_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['659', '660', '661', '662', '663'],
      shinyIds: const [],
      viewMode: 'box',
    );
    final kalosMountainDex = UserDex(
      id: 'dex_kalos_mountain',
      title: 'Kalos (Mountain)',
      region: 'kalos_mountain_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: true,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['700', '701', '702', '703'],
      shinyIds: ['700'],
      viewMode: 'box',
    );
    final zaDex = UserDex(
      id: 'dex_legends_za',
      title: 'Legends: Z-A',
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

    final folderNational = DexFolder(id: 'folder_national', title: 'Nationaldex');
    final folderKanto = DexFolder(id: 'folder_kanto', title: 'Kanto');
    final folderKalos = DexFolder(id: 'folder_kalos', title: 'Kalos');
    final folderXY = DexFolder(id: 'folder_xy', title: 'XY');
    final folderZA = DexFolder(id: 'folder_za', title: 'Z-A');

    await tester.runAsync(() async {
      final dbSvc = DatabaseService.instance;
      await dbSvc.saveUserDexWithPokemon(nationalDex);
      await dbSvc.saveUserDexWithPokemon(nationalShinyDex);
      await dbSvc.saveUserDexWithPokemon(kantoDex);
      await dbSvc.saveUserDexWithPokemon(alolaDex);
      await dbSvc.saveUserDexWithPokemon(kalosCentralDex);
      await dbSvc.saveUserDexWithPokemon(kalosCoastalDex);
      await dbSvc.saveUserDexWithPokemon(kalosMountainDex);
      await dbSvc.saveUserDexWithPokemon(zaDex);
      await dbSvc.saveFolder(folderNational);
      await dbSvc.saveFolder(folderKanto);
      await dbSvc.saveFolder(folderKalos);
      await dbSvc.saveFolder(folderXY);
      await dbSvc.saveFolder(folderZA);
      await dbSvc.saveStructure({
        'root': ['folder_national', 'folder_kanto', 'dex_alola', 'folder_kalos'],
        'folder_national': ['dex_national', 'dex_national_shiny'],
        'folder_kanto': ['dex_kanto'],
        'folder_kalos': ['folder_xy', 'folder_za'],
        'folder_xy': ['dex_kalos_central', 'dex_kalos_coastal', 'dex_kalos_mountain'],
        'folder_za': ['dex_legends_za'],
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
          targetDexId: 'dex_national',
          currentEncounters: 1920,
          incrementStep: 1,
          status: 'paused',
          createdAt: DateTime.utc(2026, 10, 5),
          updatedAt: DateTime.utc(2026, 11, 15),
        ),
      );
      final completedHunts = [
        ShinyHunt(
          id: 'hunt_dialga',
          title: 'Dialga (Diamond / Pearl)',
          pokemonId: 483,
          pokemonName: 'Dialga',
          game: 'Diamond / Pearl',
          generation: 4.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          ballUsed: 'quick-ball',
          targetDexId: 'dex_national',
          currentEncounters: 6520,
          incrementStep: 1,
          status: 'completed',
          completedAt: DateTime.utc(2026, 10, 23),
          createdAt: DateTime.utc(2026, 10, 19),
          updatedAt: DateTime.utc(2026, 10, 23),
        ),
        ShinyHunt(
          id: 'hunt_palkia',
          title: 'Palkia (Diamond / Pearl)',
          pokemonId: 484,
          pokemonName: 'Palkia',
          game: 'Diamond / Pearl',
          generation: 4.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          ballUsed: 'heal-ball',
          targetDexId: 'dex_national',
          currentEncounters: 9430,
          incrementStep: 1,
          status: 'completed',
          completedAt: DateTime.utc(2026, 10, 25),
          createdAt: DateTime.utc(2026, 10, 23),
          updatedAt: DateTime.utc(2026, 10, 25),
        ),
        ShinyHunt(
          id: 'hunt_shaymin',
          title: 'Shaymin (Platinum)',
          pokemonId: 492,
          pokemonName: 'Shaymin',
          game: 'Platinum',
          generation: 4.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          ballUsed: 'nest-ball',
          targetDexId: 'dex_national',
          currentEncounters: 1270,
          incrementStep: 1,
          status: 'completed',
          completedAt: DateTime.utc(2026, 10, 25),
          createdAt: DateTime.utc(2026, 10, 25),
          updatedAt: DateTime.utc(2026, 10, 25),
        ),
        ShinyHunt(
          id: 'hunt_darkrai',
          title: 'Darkrai (Platinum)',
          pokemonId: 491,
          pokemonName: 'Darkrai',
          game: 'Platinum',
          generation: 4.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          ballUsed: 'master-ball',
          targetDexId: 'dex_national',
          currentEncounters: 9670,
          incrementStep: 1,
          status: 'completed',
          completedAt: DateTime.utc(2026, 10, 27),
          createdAt: DateTime.utc(2026, 10, 25),
          updatedAt: DateTime.utc(2026, 10, 27),
        ),
        ShinyHunt(
          id: 'hunt_uxie',
          title: 'Uxie (Diamond / Pearl)',
          pokemonId: 480,
          pokemonName: 'Uxie',
          game: 'Diamond / Pearl',
          generation: 4.0,
          method: 'Soft Reset',
          baseOdds: 8192.0,
          ballUsed: 'repeat-ball',
          targetDexId: 'dex_national',
          currentEncounters: 2823,
          priorPhaseEncounters: 1528,
          phase: 2,
          phaseHistory: [
            ShinyPhaseEntry(
              phaseNumber: 1,
              encounters: 1528,
              caughtPokemonId: 480,
              caughtPokemonName: 'Uxie',
              completedAt: DateTime.utc(2026, 10, 28),
            ),
          ],
          incrementStep: 1,
          status: 'completed',
          completedAt: DateTime.utc(2026, 10, 28),
          createdAt: DateTime.utc(2026, 10, 27),
          updatedAt: DateTime.utc(2026, 10, 28),
        ),
      ];
      for (final h in completedHunts) {
        await dbSvc.shinyHuntDao.saveShinyHunt(h);
      }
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
      p.join(repoRoot, 'test', 'screenshots', 'fixtures', 'ds_battle_sample.png'),
    );
    expect(
      ocrEncounterFile.existsSync(),
      isTrue,
      reason: 'DS battle fixture image must exist at test/screenshots/fixtures/ds_battle_sample.png',
    );
    final Uint8List ocrPreviewBytes = ocrEncounterFile.readAsBytesSync();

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
      final nationalEntries = DexEntryBuilder.buildDisplayEntries(
        nationalDex,
        dexProvider.allPokemon,
        const [],
        language: effectivePokeLang,
      );
      expect(nationalEntries, isNotEmpty, reason: 'Nationaldex entries must load');
      late List<BoxData> nationalBoxes;
      await tester.runAsync(() async {
        nationalBoxes = await DexLogicHelper.generateBoxesInBackground(
          nationalEntries,
          true,
          nationalDex,
          langCode,
        );
      });

      Future<void> setSize(double w, double h) async {
        tester.view.physicalSize = Size(w, h);
        tester.view.devicePixelRatio = 1.0;
        await tester.pump();
      }

      // 1. HOME SCREEN (nested folders expanded cleanly)
      await setSize(820, 1060);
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
      for (final folderTitle in ['Nationaldex', 'Kalos', 'XY']) {
        final f = find.text(folderTitle);
        if (f.evaluate().isNotEmpty) {
          await tester.tap(f.first, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
        }
      }
      await _captureBoundary(tester, homeKey, p.join(outDir, 'home.png'));

      // 2. PC BOX VIEW (6x5 = 30 slots on Nationaldex)
      await setSize(880, 1040);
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
            initialDex: nationalDex.copyWith(viewMode: 'box'),
            pokemonList: dexProvider.allPokemon,
          ),
        ),
      );
      await _captureBoundary(tester, boxKey, p.join(outDir, 'dex_box.png'));

      // 3. BOX EDIT MODE (4 selected slots + bottom action bar)
      final toolsBtn = find.text(t.dex_tools_button);
      if (toolsBtn.evaluate().isNotEmpty) {
        await tester.tap(toolsBtn.first);
        await tester.pump(const Duration(milliseconds: 250));
        final editItem = find.text(t.box_edit_manage_content);
        if (editItem.evaluate().isNotEmpty) {
          await tester.tap(editItem.first);
          await tester.pump(const Duration(milliseconds: 220));
          final slotItems = find.byType(DexBoxSlotItem);
          for (final idx in [3, 4, 5, 9]) {
            if (slotItems.evaluate().length > idx) {
              await tester.tap(slotItems.at(idx), warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 80));
            }
          }
        }
      }
      await _captureBoundary(tester, boxKey, p.join(outDir, 'dex_edit.png'));

      // 4. BOX MANAGEMENT & GRID SIZE DIALOG
      await setSize(880, 1040);
      final boxManageKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: boxManageKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: BoxEditScreen(
            key: ValueKey('box_manage_$slug'),
            dex: nationalDex.copyWith(customBoxes: const []),
            initialBoxes: nationalBoxes,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 220));
      final gridBtn = find.byIcon(Icons.grid_view);
      if (gridBtn.evaluate().isNotEmpty) {
        await tester.tap(gridBtn.first);
        await tester.pump(const Duration(milliseconds: 250));
      }
      await _captureBoundary(tester, boxManageKey, p.join(outDir, 'box_manage.png'));

      // 5. LIST VIEW (6-column Nationaldex List)
      await setSize(880, 1040);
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
            initialDex: nationalDex.copyWith(viewMode: 'list'),
            pokemonList: dexProvider.allPokemon,
          ),
        ),
      );
      await _captureBoundary(tester, listKey, p.join(outDir, 'dex_list.png'));

      // 6. POKEMON DETAIL SCREEN (#003 Venusaur / Bisaflor with expanded Breeding Info & Hero artwork intact)
      await setSize(880, 1260);
      final detailIdx = nationalEntries.indexWhere((e) => e.pokemon.id == 3);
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
            entries: nationalEntries,
            initialIndex: detailIdx >= 0 ? detailIdx : 0,
            dexId: nationalDex.id,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      final breedingTile = find.descendant(
        of: find.byType(BreedingInfoWidget),
        matching: find.byType(ExpansionTile),
      );
      if (breedingTile.evaluate().isNotEmpty) {
        await tester.tap(breedingTile.first, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));
      }
      await _captureBoundary(tester, detailKey, p.join(outDir, 'pokemon_detail.png'));

      // 7. DEX CREATION & FILTERS
      await setSize(640, 860);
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

      // 8. SHINY HUNTS HUB (Completed tab with Dialga, Palkia, Shaymin, Darkrai, Uxie & Pokéballs)
      await setSize(880, 1040);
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
            initialTabIndex: 2,
          ),
        ),
      );
      await _captureBoundary(
        tester,
        huntHubKey,
        p.join(outDir, 'shiny_hunts_overview.png'),
      );

      // 9. SHINY HUNTS HUB + START NEW SHINY HUNT DIALOG
      await setSize(880, 1040);
      final huntCreateKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: huntCreateKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: ShinyHuntsHubScreen(
            key: ValueKey('hunt_create_$slug'),
            initialTabIndex: 0,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      final addHuntFab = find.byType(FloatingActionButton);
      if (addHuntFab.evaluate().isNotEmpty) {
        await tester.tap(addHuntFab.first);
        await tester.pump(const Duration(milliseconds: 250));
      }
      await _captureBoundary(
        tester,
        huntCreateKey,
        p.join(outDir, 'shiny_hunt_create.png'),
      );

      // 10. SHINY HUNTS - MULTI-HUNT DASHBOARD (active hunts + rules)
      await setSize(980, 760);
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
      await _captureBoundary(
        tester,
        huntDashKey,
        p.join(outDir, 'shiny_hunts_active.png'),
      );

      // 11a. DESKTOP OCR TRACKER (DesktopTrackerScreen wide 2-column layout)
      await setSize(1180, 880);
      final joltik = dexProvider.allPokemon.firstWhere(
        (p) => p.id == 595,
        orElse: () => Pokemon(
          id: 595,
          nameDe: 'Wattzapf',
          nameEn: 'Joltik',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 190,
          evolutionChainId: 303,
          eggGroups: const ['bug'],
          weight: 0.6,
          speed: 65,
          forms: const [],
        ),
      );
      final joltikLocalized = joltik.getName(effectivePokeLang);
      final pikachu = dexProvider.allPokemon.firstWhere(
        (p) => p.id == 25,
        orElse: () => Pokemon(
          id: 25,
          nameDe: 'Pikachu',
          nameEn: 'Pikachu',
          hasGenderDifferences: true,
          genderRate: 4,
          captureRate: 190,
          evolutionChainId: 10,
          eggGroups: const ['field', 'fairy'],
          weight: 6.0,
          speed: 90,
          forms: const [],
        ),
      );
      final pikachuLocalized = pikachu.getName(effectivePokeLang);
      const mockEmulatorWindow = DesktopWindowInfo(
        id: 1,
        hwnd: 1001,
        title: 'melonDS 0.9.5 - Pokémon Black 2',
        processName: 'melonDS.exe',
        emulatorType: EmulatorType.melonds,
        width: 1280,
        height: 960,
      );
      final desktopWindowSource = DesktopWindowSource(
        captureDriver: const DefaultDesktopCaptureDriver(),
        ocrDriver: DefaultDesktopOcrDriver(),
      );
      final desktopCoordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([
          PokemonMatcherEntry(
            id: 595,
            name: joltikLocalized,
            language: effectivePokeLang,
          ),
          PokemonMatcherEntry(
            id: 25,
            name: pikachuLocalized,
            language: effectivePokeLang,
          ),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
      );
      DesktopTrackerService.instance.updateHudTarget(
        window: mockEmulatorWindow,
        screenRegion: ScreenRegion(x: 120, y: 80, width: 659, height: 492),
        snippetPreview: ocrPreviewBytes,
      );
      final ocrDesktopKey = GlobalKey();
      await tester.pumpWidget(
        _buildScreenshotApp(
          boundaryKey: ocrDesktopKey,
          dexProvider: dexProvider,
          huntProvider: huntProvider,
          settingsProvider: settingsProvider,
          themeProvider: themeProvider,
          tutorialProvider: tutorialProvider,
          home: DesktopTrackerScreen(
            key: ValueKey('ocr_desktop_$slug'),
            coordinator: desktopCoordinator,
            detectedWindows: const [mockEmulatorWindow],
            windowSource: desktopWindowSource,
            initialDexId: nationalDex.id,
            disableHardwareCamera: true,
            availableCamerasOverride: const <CameraDescription>[],
          ),
        ),
      );
      await tester.runAsync(() async {
        await desktopCoordinator.processFrameText(
          'Wild $pikachuLocalized appeared! Lv. 24',
        );
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await desktopCoordinator.processFrameText(
          'Wild $joltikLocalized appeared! Lv. 26',
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 250));
      await _captureBoundary(
        tester,
        ocrDesktopKey,
        p.join(outDir, 'ocr_desktop.png'),
      );
      DesktopTrackerService.instance.updateHudTarget(
        window: null,
        screenRegion: null,
      );
      await tester.runAsync(() async {
        await desktopCoordinator.dispose();
        await desktopWindowSource.dispose();
      });

      // 11b. MOBILE CAMERA OCR SCANNER (MobileCameraTrackerScreen smartphone portrait split view)
      await setSize(430, 880);
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries([
          PokemonMatcherEntry(
            id: 595,
            name: joltikLocalized,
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
          customRecognizer: (_, _) async => ['$joltikLocalized Lv. 26'],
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
            initialDexId: nationalDex.id,
            disableHardwareCamera: true,
            initialSplitView: true,
            availableCamerasOverride: const <CameraDescription>[],
            staticPreviewBytes: ocrPreviewBytes,
          ),
        ),
      );
      await tester.runAsync(() async {
        await coordinator.processFrameText('Wild $joltikLocalized appeared! Lv. 26');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, ocrKey, p.join(outDir, 'ocr_scanner.png'));

      // 12. SETTINGS SCREEN
      await setSize(880, 1040);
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

    // Drain any pending flutter_cache_manager cleanup timers (10s) before test invariants check
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 15));

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
