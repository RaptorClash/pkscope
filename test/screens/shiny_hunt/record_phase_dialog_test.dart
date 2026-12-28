import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/screens/shiny_hunt/dialogs/record_phase_dialog.dart';
import 'package:pkscope/services/database_service.dart';

class _FakeDb extends Fake implements DatabaseService {
  final Map<String, ShinyHunt> hunts = {};

  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async =>
      hunts.values.toList();

  @override
  Future<ShinyHunt?> getShinyHunt(String id) async => hunts[id];

  @override
  Future<void> saveShinyHunt(ShinyHunt hunt) async {
    hunts[hunt.id] = hunt;
  }
}

class _FakeDexProvider extends ChangeNotifier implements DexProvider {
  final List<UserDex> dexes;
  final List<String> markedDexEntries = [];

  _FakeDexProvider({this.dexes = const []});

  @override
  List<UserDex> get userDexes => dexes;

  @override
  Future<void> markPokemonCaughtAndShiny(
    String dexId,
    String uniqueId, {
    bool propagateSync = true,
  }) async {
    markedDexEntries.add('$dexId::$uniqueId');
  }

  @override
  List<Pokemon> get allPokemon => [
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

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  testWidgets('RecordPhaseDialog checks off target form in Sammel-Hunt mode', (tester) async {
    final db = _FakeDb();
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

    final huntProvider = ShinyHuntProvider(databaseService: db);
    addTearDown(huntProvider.dispose);
    await huntProvider.loadHunts();
    final dexProvider = _FakeDexProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: RecordPhaseDialog(hunt: huntProvider.getHuntById(hunt.id)!),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Prefilled hunt Pokémon name must be visible inside the Autocomplete TextField
    final tf = tester.widget<TextField>(find.byType(TextField).first);
    expect(tf.controller?.text, 'Icognito');

    // Collection form cross-off section must be visible for targetForms.length > 1
    expect(find.textContaining('Ziel-Form'), findsWidgets);

    // Confirm with default selected first remaining form ('a')
    await tester.tap(find.widgetWithText(ElevatedButton, 'Bestätigen'));
    await tester.pumpAndSettle();

    final updated = huntProvider.getHuntById(hunt.id)!;
    expect(updated.phase, 2);
    expect(updated.targetForms, ['b', 'c']);
    expect(updated.phaseHistory.first.caughtFormName, 'a');
  });

  testWidgets('RecordPhaseDialog selecting different species clears target form and syncs correct Pokémon', (tester) async {
    final db = _FakeDb();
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

    final huntProvider = ShinyHuntProvider(databaseService: db);
    addTearDown(huntProvider.dispose);
    await huntProvider.loadHunts();
    final dexProvider = _FakeDexProvider(dexes: [dex]);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: RecordPhaseDialog(hunt: huntProvider.getHuntById(hunt.id)!),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Type and select Zubat (#41) instead of Unown
    await tester.enterText(find.byType(TextField).first, 'Zubat');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zubat').last);
    await tester.pumpAndSettle();

    // Target form cross-off dropdown should be hidden for a different species
    expect(find.textContaining('Ziel-Form'), findsNothing);

    // Enable Dex-Sync checkbox
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Bestätigen'));
    await tester.pumpAndSettle();

    final updated = huntProvider.getHuntById(hunt.id)!;
    expect(updated.phase, 2);
    expect(updated.targetForms, ['a', 'b', 'c']);
    expect(updated.phaseHistory.first.caughtPokemonId, 41);
    expect(updated.phaseHistory.first.caughtFormName, isNull);
    expect(dexProvider.markedDexEntries, ['dex_shiny::41_normal']);
  });
}
