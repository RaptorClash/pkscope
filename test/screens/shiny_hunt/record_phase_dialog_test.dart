import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/screens/shiny_hunt/dialogs/record_phase_dialog.dart';
import 'package:pkscope/services/database_service.dart';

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

class _FakeDatabaseService extends Fake implements DatabaseService {
  final Map<String, ShinyHunt> hunts = {};
  int saveCount = 0;
  Completer<void>? saveGate;
  Object? saveError;

  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async =>
      hunts.values.where((h) => includeDeleted || h.deletedAt == 0).toList();

  @override
  Future<ShinyHunt?> getShinyHunt(String id) async => hunts[id];

  @override
  Future<void> saveShinyHunt(ShinyHunt hunt) async {
    saveCount++;
    if (saveGate != null) {
      await saveGate!.future;
    }
    if (saveError != null) {
      throw saveError!;
    }
    hunts[hunt.id] = hunt;
  }
}

class _FakeDexProvider extends ChangeNotifier implements DexProvider {
  final List<UserDex> _userDexes;
  final List<Pokemon> _allPokemon;
  final List<(String dexId, String uniqueId)> markedShiny = [];

  _FakeDexProvider({
    List<UserDex>? userDexes,
    List<Pokemon>? allPokemon,
  })  : _userDexes = userDexes ?? const [],
        _allPokemon = allPokemon ?? const [];

  @override
  List<UserDex> get userDexes => _userDexes;

  @override
  List<Pokemon> get allPokemon => _allPokemon;

  @override
  Future<void> markPokemonCaughtAndShiny(
    String dexId,
    String uniqueId, {
    bool propagateSync = true,
  }) async {
    markedShiny.add((dexId, uniqueId));
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSettingsProvider extends ChangeNotifier implements SettingsProvider {
  @override
  String get effectivePokemonLanguage => 'de';

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeDatabaseService fakeDb;
  late ShinyHuntProvider huntProvider;
  late _FakeDexProvider dexProvider;
  late List<Pokemon> samplePokemon;
  late UserDex sampleDex;

  setUpAll(() {
    HttpOverrides.global = _MockHttpOverrides();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_db_version': 21});
    LocaleSettings.setLocaleSync(AppLocale.de);
    fakeDb = _FakeDatabaseService();
    huntProvider = ShinyHuntProvider(
      databaseService: fakeDb,
      enableTimer: false,
    );
    await huntProvider.initialized;

    samplePokemon = [
      Pokemon(
        id: 41,
        nameDe: 'Zubat',
        nameEn: 'Zubat',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 255,
        evolutionChainId: 17,
        eggGroups: const ['Flying'],
        weight: 7.5,
        speed: 55,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 41,
            types: const ['poison', 'flying'],
            exclusiveRegions: const [],
          ),
        ],
      ),
      Pokemon(
        id: 16,
        nameDe: 'Taubsi',
        nameEn: 'Pidgey',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 255,
        evolutionChainId: 6,
        eggGroups: const ['Flying'],
        weight: 1.8,
        speed: 56,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 16,
            types: const ['normal', 'flying'],
            exclusiveRegions: const [],
          ),
        ],
      ),
    ];
    sampleDex = UserDex(
      id: 'dex-living-1',
      title: 'Living Dex',
      region: 'national',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
    );
    dexProvider = _FakeDexProvider(
      userDexes: [sampleDex],
      allPokemon: samplePokemon,
    );
  });

  tearDown(() {
    huntProvider.dispose();
  });

  ShinyHunt makeHunt({
    String id = 'hunt-phase-test',
    List<String> targetForms = const [],
  }) {
    final now = DateTime.now();
    return ShinyHunt(
      id: id,
      title: 'Test Hunt',
      pokemonId: 41,
      pokemonName: 'Zubat',
      game: 'Smaragd',
      generation: 3.0,
      method: 'Standard Wild',
      baseOdds: 8192.0,
      currentEncounters: 250,
      targetDexId: sampleDex.id,
      targetForms: targetForms,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> pumpView(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  Widget buildHost({
    required ShinyHunt hunt,
    required void Function(bool? result) onResult,
  }) {
    return TranslationProvider(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                final res = await showDialog<bool>(
                  context: ctx,
                  builder: (_) => MultiProvider(
                    providers: [
                      ChangeNotifierProvider<ShinyHuntProvider>.value(
                        value: huntProvider,
                      ),
                      ChangeNotifierProvider<DexProvider>.value(
                        value: dexProvider,
                      ),
                      ChangeNotifierProvider<SettingsProvider>.value(
                        value: _FakeSettingsProvider(),
                      ),
                    ],
                    child: RecordPhaseDialog(hunt: hunt),
                  ),
                );
                onResult(res);
              },
              child: const Text('Open Phase Dialog'),
            ),
          ),
        ),
      ),
    );
  }

  group('RecordPhaseDialog Issue #137 tests', () {
    testWidgets(
      'Dex sync checkbox is disabled with hint when no Pokemon is selected and resets when edited after selection',
      (tester) async {
        final hunt = makeHunt();
        await huntProvider.createHunt(hunt);
        final results = <bool?>[];

        await tester.pumpWidget(buildHost(hunt: hunt, onResult: results.add));
        await tester.tap(find.text('Open Phase Dialog'));
        await pumpView(tester);

        // Initially no Pokemon selected -> checkbox disabled & subtitle shown
        final initialCheckbox =
            tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
        expect(initialCheckbox.value, isFalse);
        expect(initialCheckbox.onChanged, isNull);
        expect(find.text(t.shiny_hunt_phase_select_pokemon_for_dex), findsOneWidget);

        // Search & select Zubat from autocomplete
        final field = find.byType(TextField);
        await tester.enterText(field, 'Zub');
        await pumpView(tester);
        await tester.tap(find.text('Zubat').last);
        await pumpView(tester);

        // Checkbox is now enabled & hint disappears
        final enabledCheckbox =
            tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
        expect(enabledCheckbox.onChanged, isNotNull);
        expect(find.text(t.shiny_hunt_phase_select_pokemon_for_dex), findsNothing);

        // Enable "save phase to dex"
        await tester.tap(find.byType(CheckboxListTile));
        await pumpView(tester);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isTrue,
        );
        expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);

        // Now edit the text manually without selecting from suggestions
        await tester.enterText(field, 'Taubsi');
        await pumpView(tester);

        final resetCheckbox =
            tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
        expect(resetCheckbox.value, isFalse);
        expect(resetCheckbox.onChanged, isNull);
        expect(find.text(t.shiny_hunt_phase_select_pokemon_for_dex), findsOneWidget);
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);

        // Confirm -> Zubat MUST NOT be marked shiny in Dex
        await tester.tap(find.widgetWithText(ElevatedButton, t.confirm));
        await pumpView(tester);

        expect(results, equals([true]));
        expect(dexProvider.markedShiny, isEmpty);
        final updated = huntProvider.getHuntById(hunt.id)!;
        expect(updated.phaseHistory, hasLength(1));
        expect(updated.phaseHistory.last.caughtPokemonId, isNull);
        expect(updated.phaseHistory.last.caughtPokemonName, 'Taubsi');
      },
    );

    testWidgets(
      'Selecting valid Pokemon from autocomplete syncs that exact Pokemon to Dex',
      (tester) async {
        final hunt = makeHunt();
        await huntProvider.createHunt(hunt);
        final results = <bool?>[];

        await tester.pumpWidget(buildHost(hunt: hunt, onResult: results.add));
        await tester.tap(find.text('Open Phase Dialog'));
        await pumpView(tester);

        await tester.enterText(find.byType(TextField), 'Taub');
        await pumpView(tester);
        await tester.tap(find.text('Taubsi').last);
        await pumpView(tester);

        await tester.tap(find.byType(CheckboxListTile));
        await pumpView(tester);

        await tester.tap(find.widgetWithText(ElevatedButton, t.confirm));
        await pumpView(tester);

        expect(results, equals([true]));
        expect(dexProvider.markedShiny, equals([(sampleDex.id, '16_normal')]));
      },
    );

    testWidgets(
      'Double-tap on confirm only submits once, disables buttons, shows spinner, and blocks PopScope',
      (tester) async {
        final hunt = makeHunt();
        await huntProvider.createHunt(hunt);
        final results = <bool?>[];

        await tester.pumpWidget(buildHost(hunt: hunt, onResult: results.add));
        await tester.tap(find.text('Open Phase Dialog'));
        await pumpView(tester);

        final gate = Completer<void>();
        fakeDb.saveGate = gate;
        final savesBefore = fakeDb.saveCount;

        final confirmFinder = find.widgetWithText(ElevatedButton, t.confirm);
        await tester.tap(confirmFinder);
        await tester.pump();

        // While submitting: buttons disabled, spinner shown, PopScope blocks pop
        final confirmBtn = tester.widget<ElevatedButton>(
          find.byType(ElevatedButton).last,
        );
        final cancelBtn = tester.widget<TextButton>(find.byType(TextButton));
        expect(confirmBtn.onPressed, isNull);
        expect(cancelBtn.onPressed, isNull);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final popScope = tester.widget<PopScope>(find.byType(PopScope));
        expect(popScope.canPop, isFalse);

        // Attempt a second tap while awaiting
        await tester.tap(find.byType(ElevatedButton).last, warnIfMissed: false);
        await tester.pump();

        gate.complete();
        await pumpView(tester);

        expect(fakeDb.saveCount - savesBefore, equals(1));
        expect(results, equals([true]));
        expect(huntProvider.getHuntById(hunt.id)!.phaseHistory, hasLength(1));
      },
    );

    testWidgets(
      'Error during submit resets submitting state so dialog remains usable',
      (tester) async {
        final hunt = makeHunt();
        await huntProvider.createHunt(hunt);
        final results = <bool?>[];

        await tester.pumpWidget(buildHost(hunt: hunt, onResult: results.add));
        await tester.tap(find.text('Open Phase Dialog'));
        await pumpView(tester);

        final gate = Completer<void>();
        fakeDb.saveGate = gate;
        fakeDb.saveError = StateError('DB write failed');

        await tester.tap(find.widgetWithText(ElevatedButton, t.confirm));
        await tester.pump();

        gate.complete();
        await pumpView(tester);

        expect(tester.takeException(), isNull);
        // Dialog must remain open and buttons/PopScope re-enabled
        expect(find.byType(RecordPhaseDialog), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        final cancelBtn = tester.widget<TextButton>(find.byType(TextButton));
        final confirmBtn = tester.widget<ElevatedButton>(
          find.byType(ElevatedButton).last,
        );
        final popScope = tester.widget<PopScope>(find.byType(PopScope));
        expect(cancelBtn.onPressed, isNotNull);
        expect(confirmBtn.onPressed, isNotNull);
        expect(popScope.canPop, isTrue);
        expect(results, isEmpty);
      },
    );

    testWidgets(
      'Renders without overflow at 320x480 and updates subtitle on runtime DE <-> EN locale switch',
      (tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final hunt = makeHunt();
        await huntProvider.createHunt(hunt);

        await tester.pumpWidget(buildHost(hunt: hunt, onResult: (_) {}));
        await tester.tap(find.text('Open Phase Dialog'));
        await pumpView(tester);

        expect(
          find.text('Wähle ein Pokémon aus den Vorschlägen, um es im Dex einzutragen'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        LocaleSettings.setLocaleSync(AppLocale.en);
        await pumpView(tester);

        expect(
          find.text('Select a Pokémon from the suggestions to sync to Dex'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Multi-form hunt pre-selects target species with enabled Dex checkbox until user edits text',
      (tester) async {
        final hunt = makeHunt(
          id: 'hunt-multiform',
          targetForms: const ['normal', 'other'],
        );
        await huntProvider.createHunt(hunt);

        await tester.pumpWidget(buildHost(hunt: hunt, onResult: (_) {}));
        await tester.tap(find.text('Open Phase Dialog'));
        await pumpView(tester);

        // Pre-selected target Pokemon -> Dex sync checkbox enabled
        final dexCheckboxFinder = find.widgetWithText(
          CheckboxListTile,
          t.shiny_hunt_save_phase_to_dex,
        );
        final initialCheckbox =
            tester.widget<CheckboxListTile>(dexCheckboxFinder);
        expect(initialCheckbox.onChanged, isNotNull);

        await tester.tap(dexCheckboxFinder);
        await pumpView(tester);
        expect(
          tester.widget<CheckboxListTile>(dexCheckboxFinder).value,
          isTrue,
        );

        // Edit text -> clears selection & disables/unchecks Dex checkbox
        await tester.enterText(find.byType(TextField), 'Taubsi');
        await pumpView(tester);

        final resetCheckbox =
            tester.widget<CheckboxListTile>(dexCheckboxFinder);
        expect(resetCheckbox.value, isFalse);
        expect(resetCheckbox.onChanged, isNull);
        expect(find.text(t.shiny_hunt_phase_select_pokemon_for_dex), findsOneWidget);
      },
    );
  });

  group('RecordPhaseDialog Sammel-Hunt & species selection', () {
    List<Pokemon> makeCollectionPokemon() => [
          Pokemon(
            id: 201,
            nameDe: 'Icognito',
            nameEn: 'Unown',
            hasGenderDifferences: false,
            genderRate: -1,
            captureRate: 225,
            evolutionChainId: 1,
            eggGroups: const ['no-eggs'],
            weight: 5.0,
            speed: 48,
            forms: [
              for (final f in ['a', 'b', 'c'])
                PokemonForm(
                  name: f,
                  formType: 'other',
                  minGen: 2,
                  imageId: 201,
                  types: const ['psychic'],
                  exclusiveRegions: const [],
                ),
            ],
          ),
          Pokemon(
            id: 41,
            nameDe: 'Zubat',
            nameEn: 'Zubat',
            hasGenderDifferences: true,
            genderRate: 4,
            captureRate: 255,
            evolutionChainId: 17,
            eggGroups: const ['flying'],
            weight: 7.5,
            speed: 55,
            forms: [
              PokemonForm(
                name: 'normal',
                formType: 'normal',
                minGen: 1,
                imageId: 41,
                types: const ['poison', 'flying'],
                exclusiveRegions: const [],
              ),
            ],
          ),
        ];

    testWidgets(
      'RecordPhaseDialog checks off target form in Sammel-Hunt mode',
      (tester) async {
        LocaleSettings.setLocaleSync(AppLocale.de);
        final db = _FakeDatabaseService();
        final now = DateTime.utc(2026, 12, 28);
        final hunt = ShinyHunt(
          id: 'unown-collection',
          title: 'Unown Collection',
          pokemonId: 201,
          pokemonName: 'Icognito',
          game: 'HeartGold / SoulSilver',
          generation: 4.0,
          method: 'Wild',
          baseOdds: 8192.0,
          currentEncounters: 321,
          targetForms: const ['a', 'b', 'c'],
          createdAt: now,
          updatedAt: now,
        );
        await db.saveShinyHunt(hunt);

        final localHuntProvider = ShinyHuntProvider(
          databaseService: db,
          enableTimer: false,
        );
        addTearDown(localHuntProvider.dispose);
        await localHuntProvider.loadHunts();
        final localDexProvider = _FakeDexProvider(
          allPokemon: makeCollectionPokemon(),
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<ShinyHuntProvider>.value(
                value: localHuntProvider,
              ),
              ChangeNotifierProvider<DexProvider>.value(
                value: localDexProvider,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: RecordPhaseDialog(
                  hunt: localHuntProvider.getHuntById(hunt.id)!,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final tf = tester.widget<TextField>(find.byType(TextField).first);
        expect(tf.controller?.text, 'Icognito');
        expect(find.textContaining('Ziel-Form'), findsWidgets);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Bestätigen'));
        await tester.pumpAndSettle();

        final updated = localHuntProvider.getHuntById(hunt.id)!;
        expect(updated.phase, 2);
        expect(updated.targetForms, ['b', 'c']);
        expect(updated.phaseHistory.first.caughtFormName, 'a');
      },
    );

    testWidgets(
      'RecordPhaseDialog selecting different species clears target form and syncs correct Pokémon',
      (tester) async {
        LocaleSettings.setLocaleSync(AppLocale.de);
        final db = _FakeDatabaseService();
        final now = DateTime.utc(2026, 12, 28);
        final dex = UserDex(
          id: 'dex_shiny',
          title: 'Shiny Dex',
          region: 'national',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: true,
          caughtIds: <String>[],
          shinyIds: <String>[],
        );
        final hunt = ShinyHunt(
          id: 'unown-collection-2',
          title: 'Unown Collection',
          pokemonId: 201,
          pokemonName: 'Icognito',
          targetDexId: 'dex_shiny',
          game: 'HeartGold / SoulSilver',
          generation: 4.0,
          method: 'Wild',
          baseOdds: 8192.0,
          currentEncounters: 450,
          targetForms: const ['a', 'b', 'c'],
          createdAt: now,
          updatedAt: now,
        );
        await db.saveShinyHunt(hunt);

        final localHuntProvider = ShinyHuntProvider(
          databaseService: db,
          enableTimer: false,
        );
        addTearDown(localHuntProvider.dispose);
        await localHuntProvider.loadHunts();
        final localDexProvider = _FakeDexProvider(
          userDexes: [dex],
          allPokemon: makeCollectionPokemon(),
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<ShinyHuntProvider>.value(
                value: localHuntProvider,
              ),
              ChangeNotifierProvider<DexProvider>.value(
                value: localDexProvider,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: RecordPhaseDialog(
                  hunt: localHuntProvider.getHuntById(hunt.id)!,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Zubat');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Zubat').last);
        await tester.pumpAndSettle();

        expect(find.textContaining('Ziel-Form'), findsNothing);

        await tester.tap(find.byType(CheckboxListTile).last);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Bestätigen'));
        await tester.pumpAndSettle();

        final updated = localHuntProvider.getHuntById(hunt.id)!;
        expect(updated.phase, 2);
        expect(updated.targetForms, ['a', 'b', 'c']);
        expect(updated.phaseHistory.first.caughtPokemonId, 41);
        expect(updated.phaseHistory.first.caughtFormName, isNull);
        expect(localDexProvider.markedShiny, equals([('dex_shiny', '41_normal')]));
      },
    );
  });
}
