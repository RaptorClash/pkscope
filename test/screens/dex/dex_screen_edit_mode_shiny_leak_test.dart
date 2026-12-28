import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/dex/dex_screen.dart';
import 'package:pkscope/screens/dex/widgets/search/pokemon_search_tile.dart';
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

class _MockDexProvider extends Mock implements DexProvider {
  @override
  DexStatusIndex getStatusIndex(UserDex dex) => DexStatusIndex.fromDex(dex);

  @override
  void invalidateStatusIndex([String? dexId]) {}
}

class _MockSettingsProvider extends Mock implements SettingsProvider {}

class _MockTutorialProvider extends Mock implements TutorialProvider {}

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
  @override
  Future<String?> getLibraryPath() async => tempDir.path;
  @override
  Future<String?> getDownloadsPath() async => tempDir.path;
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
  late Database userDb;
  late _MockDexProvider mockDexProvider;
  late _MockSettingsProvider mockSettingsProvider;
  late _MockTutorialProvider mockTutorialProvider;

  final testPokemon = [
    Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: ['Ground', 'Fairy'],
      weight: 6.0,
      speed: 90,
      forms: [],
    ),
  ];

  setUpAll(() async {
    HttpOverrides.global = _MockHttpOverrides();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    registerFallbackValue(UserDex(
      id: 'dummy',
      title: 'dummy',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      includeTrades: false,
      includeGifts: false,
      isShinyDex: false,
    ));

    tempDir = Directory.systemTemp.createTempSync('dex_edit_shiny_leak_');
    PathProviderPlatform.instance = _MockPathProviderPlatform(tempDir);
    DatabasePathHelper.overrideCurrentDirectory = tempDir;
    DatabasePathHelper.overrideIsDesktop = true;

    final dbDir = Directory(p.join(tempDir.path, 'database'));
    if (!dbDir.existsSync()) dbDir.createSync(recursive: true);
    final appDbPath = p.join(dbDir.path, 'pokedex.sqlite');
    File('assets/db/pokedex.sqlite').copySync(appDbPath);
    final appDb = await databaseFactory.openDatabase(
      appDbPath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    DatabaseService.setAppDatabaseForTesting(appDb);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_db_version': 21});
    LocaleSettings.setLocaleSync(AppLocale.de);

    userDb = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 13,
        onCreate: DatabaseService.createUserDataTables,
      ),
    );
    DatabaseService.setUserDatabaseForTesting(userDb);

    mockDexProvider = _MockDexProvider();
    mockSettingsProvider = _MockSettingsProvider();
    mockTutorialProvider = _MockTutorialProvider();

    when(() => mockSettingsProvider.currentLanguage).thenReturn('de');
    when(() => mockSettingsProvider.effectivePokemonLanguage).thenReturn('de');
    when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);
    when(() => mockTutorialProvider.getFeatureStep(any())).thenReturn(0);

    when(() => mockDexProvider.allPokemon).thenReturn(testPokemon);
    when(() => mockDexProvider.ballUrls).thenReturn({});
    when(() => mockDexProvider.allRibbons).thenReturn([]);
    when(() => mockDexProvider.folders).thenReturn([]);
    when(() => mockDexProvider.allAvailableDexes).thenReturn({'kanto': [25]});
    when(() => mockDexProvider.saveUserDexAndSync(any())).thenAnswer((inv) async {
      final dex = inv.positionalArguments.first as UserDex;
      await DatabaseService.instance.saveUserDex(dex);
    });
  });

  tearDown(() async {
    await userDb.close();
    DatabaseService.setUserDatabaseForTesting(null);
  });

  tearDownAll(() async {
    DatabaseService.setAppDatabaseForTesting(null);
    DatabasePathHelper.resetOverrides();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  UserDex createBoxDex({
    required String id,
    List<String>? caughtIds,
    List<String>? shinyIds,
    List<String>? alphaIds,
    List<CustomBoxState>? customBoxes,
  }) {
    return UserDex(
      id: id,
      title: 'Test Box Dex',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      includeTrades: false,
      includeGifts: false,
      isShinyDex: false,
      caughtIds: caughtIds ?? [],
      shinyIds: shinyIds ?? [],
      alphaIds: alphaIds ?? [],
      viewMode: 'box',
      customBoxes: customBoxes ??
          [
            CustomBoxState(
              title: 'Box 1',
              regionKey: 'kanto',
              columns: 6,
              rows: 5,
              pokemonIds: ['25_normal', ...List.filled(29, '')],
              autoFlow: false,
            ),
          ],
    );
  }

  Future<void> pumpDexScreen(WidgetTester tester, UserDex dex) async {
    await tester.runAsync(() async {
      await DatabaseService.instance.saveUserDex(dex);
    });
    when(() => mockDexProvider.userDexes).thenReturn([dex]);
    when(() => mockDexProvider.structure).thenReturn({'root': [dex.id]});

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
          ChangeNotifierProvider<SettingsProvider>.value(value: mockSettingsProvider),
          ChangeNotifierProvider<TutorialProvider>.value(value: mockTutorialProvider),
        ],
        child: MaterialApp(
          home: DexScreen(
            initialDex: dex,
            pokemonList: testPokemon,
          ),
        ),
      ),
    );
    for (int i = 0; i < 30; i++) {
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 25));
      });
      await tester.pump();
      if (find.byIcon(Icons.bar_chart).evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
    for (int i = 0; i < count; i++) {
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 25));
      });
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<List<Map<String, Object?>>> queryUserPokemon(
    WidgetTester tester,
    String dexId,
  ) async {
    return (await tester.runAsync(() async {
          return userDb.query(
            'user_pokemon',
            where: 'dex_id = ?',
            whereArgs: [dexId],
          );
        })) ??
        [];
  }

  Future<void> selectShinyPikachu(WidgetTester tester) async {
    // Toggle shiny mode in PokemonSearchSelectionScreen
    await tester.tap(find.byKey(const Key('toggle_shiny_button')));
    await pumpFrames(tester, count: 4);

    // Tap Pikachu tile
    final tiles = find.byType(PokemonSearchTile);
    expect(tiles, findsWidgets);
    await tester.tap(tiles.first);
    await pumpFrames(tester, count: 6);
  }

  group('Box-Edit-Mode Shiny Leak & Deferred Persistence (#108)', () {
    test('ensurePrimaryInstancePersisted with persistToDb=false updates memory only', () async {
      final dex = createBoxDex(
        id: 'dex_helper_defer',
        caughtIds: ['25_normal'],
        shinyIds: ['25_normal'],
        alphaIds: ['25_normal'],
      );
      await DatabaseService.instance.saveUserDex(dex);

      DexLogicHelper.ensurePrimaryInstancePersisted(
        dex,
        '25_normal',
        DatabaseService.instance,
        false,
      );

      expect(dex.caughtIds, contains('25_normal'));
      final rows = await userDb.query(
        'user_pokemon',
        where: 'dex_id = ?',
        whereArgs: ['dex_helper_defer'],
      );
      expect(rows, isEmpty);
    });

    testWidgets('adding shiny in Edit Mode defers DB write and Cancel leaves no leak', (tester) async {
      final dex = createBoxDex(
        id: 'dex_edit_cancel',
        caughtIds: ['25_normal'],
        shinyIds: ['25_normal'],
        alphaIds: ['25_normal'],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            regionKey: 'kanto',
            columns: 6,
            rows: 5,
            pokemonIds: ['25_normal__existing', ...List.filled(29, '')],
            autoFlow: false,
          ),
        ],
      );
      await pumpDexScreen(tester, dex);

      // Enter Edit Mode via Tools menu
      await tester.tap(find.text(t.dex_tools_button));
      await pumpFrames(tester, count: 4);
      await tester.tap(find.text(t.box_edit_manage_content));
      await pumpFrames(tester, count: 4);

      final baselineRows = await queryUserPokemon(tester, 'dex_edit_cancel');
      final baselineCaught = List<String>.from(dex.caughtIds);
      final baselineShiny = List<String>.from(dex.shinyIds);
      final baselineAlpha = List<String>.from(dex.alphaIds);

      // Add shiny Pikachu via AppBar + button (_handleAddPokemonInEditMode)
      await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.add)));
      await pumpFrames(tester, count: 6);
      await selectShinyPikachu(tester);

      // Before Save: NO new user_pokemon row should have been written to SQLite
      final rowsBeforeCancel = await queryUserPokemon(tester, 'dex_edit_cancel');
      expect(rowsBeforeCancel, equals(baselineRows));

      // Cancel Edit Mode
      await tester.tap(find.byIcon(Icons.close));
      await pumpFrames(tester, count: 4);
      await tester.tap(find.text(t.discard));
      await pumpFrames(tester, count: 6);

      // After Cancel: NO leaked shinyIds or primary instance flags in memory or SQLite
      expect(dex.shinyIds, equals(baselineShiny));
      expect(dex.caughtIds, equals(baselineCaught));
      expect(dex.alphaIds, equals(baselineAlpha));
      final rowsAfterCancel = await queryUserPokemon(tester, 'dex_edit_cancel');
      expect(rowsAfterCancel, equals(baselineRows));
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('adding shiny in Edit Mode and saving persists shinyIds and primary instance flags to SQLite', (tester) async {
      final dex = createBoxDex(
        id: 'dex_edit_save',
        caughtIds: ['25_normal'],
        shinyIds: [],
        alphaIds: ['25_normal'],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            regionKey: 'kanto',
            columns: 6,
            rows: 5,
            pokemonIds: ['25_normal__existing', ...List.filled(29, '')],
            autoFlow: false,
          ),
        ],
      );
      await pumpDexScreen(tester, dex);

      // Enter Edit Mode via Tools menu
      await tester.tap(find.text(t.dex_tools_button));
      await pumpFrames(tester, count: 4);
      await tester.tap(find.text(t.box_edit_manage_content));
      await pumpFrames(tester, count: 4);

      final baselineRows = await queryUserPokemon(tester, 'dex_edit_save');

      // Add shiny Pikachu via AppBar + button
      await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.add)));
      await pumpFrames(tester, count: 6);
      await selectShinyPikachu(tester);

      // Before Save: still zero new DB writes
      final rowsBeforeSave = await queryUserPokemon(tester, 'dex_edit_save');
      expect(rowsBeforeSave, equals(baselineRows));

      // Save Edit Mode
      await tester.tap(find.byIcon(Icons.check));
      await pumpFrames(tester, count: 4);
      await tester.tap(find.text(t.yes));
      await pumpFrames(tester, count: 8);

      // After Save: new shiny instance AND primary instance flags persisted
      final newShinyIds = dex.shinyIds.where((id) => id.startsWith('25_normal__') && id != '25_normal__existing').toList();
      expect(newShinyIds, hasLength(1));

      final rowsAfterSave = await queryUserPokemon(tester, 'dex_edit_save');
      final newRow = rowsAfterSave.firstWhere((r) => r['unique_id'] == newShinyIds.first);
      expect(newRow['is_shiny'], equals(1));

      final primaryRow = rowsAfterSave.firstWhere((r) => r['unique_id'] == '25_normal__existing');
      expect(primaryRow['is_caught'], equals(1));
      expect(primaryRow['is_alpha'], equals(1));
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('inserting shiny in Edit Mode then deleting it before Save leaves no orphaned DB row', (tester) async {
      final dex = createBoxDex(
        id: 'dex_edit_add_remove',
        caughtIds: [],
        shinyIds: [],
        alphaIds: [],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            regionKey: 'kanto',
            columns: 6,
            rows: 5,
            pokemonIds: ['25_normal__existing', ...List.filled(29, '')],
            autoFlow: false,
          ),
        ],
      );
      await pumpDexScreen(tester, dex);

      // Enter Edit Mode via Tools menu
      await tester.tap(find.text(t.dex_tools_button));
      await pumpFrames(tester, count: 4);
      await tester.tap(find.text(t.box_edit_manage_content));
      await pumpFrames(tester, count: 4);

      // Add shiny Pikachu (goes into slot 1)
      await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.add)));
      await pumpFrames(tester, count: 6);
      await selectShinyPikachu(tester);
      expect(dex.shinyIds.where((id) => id.startsWith('25_normal__')), hasLength(1));

      // Remove the newly added slot directly in memory (simulating Edit Mode deletion) and save
      dex.customBoxes[0].pokemonIds[1] = '';

      await tester.tap(find.byIcon(Icons.check));
      await pumpFrames(tester, count: 4);
      await tester.tap(find.text(t.yes));
      await pumpFrames(tester, count: 8);

      expect(dex.shinyIds, isEmpty);
      final rowsAfterSave = await queryUserPokemon(tester, 'dex_edit_add_remove');
      expect(rowsAfterSave, isEmpty);
      await tester.pump(const Duration(seconds: 15));
    });
  });
}
