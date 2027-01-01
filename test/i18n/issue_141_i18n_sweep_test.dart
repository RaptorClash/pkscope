import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_card_models.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/dex/pokemon_search_selection.dart';
import 'package:pkscope/screens/dex/widgets/completion_card/completion_card_appearance_section.dart';
import 'package:pkscope/screens/dex/widgets/completion_card/completion_card_toggles_section.dart';
import 'package:pkscope/screens/home/widgets/home_dialogs.dart';
import 'package:pkscope/screens/shiny_hunt/dialogs/record_phase_dialog.dart';
import 'package:pkscope/screens/shiny_hunt/dialogs/shiny_catch_dialog.dart';
import 'package:pkscope/screens/shiny_hunt/dialogs/shiny_hunt_timeline_dialog.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope/utils/dex_progress_helper.dart';

class _FakeDexProvider extends ChangeNotifier implements DexProvider {
  @override
  final List<Pokemon> allPokemon;
  @override
  final List<UserDex> userDexes;
  @override
  final List<DexFolder> folders;
  @override
  final Map<String, List<String>> structure;

  _FakeDexProvider({
    this.allPokemon = const [],
    this.userDexes = const [],
    this.folders = const [],
    this.structure = const {'root': []},
  });

  @override
  bool isDescendant(String ancestorId, String potentialDescendantId) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSettingsProvider extends ChangeNotifier implements SettingsProvider {
  @override
  String get effectivePokemonLanguage => LocaleSettings.currentLocale.languageCode;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Pokemon _makePokemon(int id, String nameEn, {List<String> types = const ['fire']}) {
  return Pokemon(
    id: id,
    nameDe: nameEn,
    nameEn: nameEn,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: 1,
    eggGroups: const ['Monster'],
    weight: 10.0,
    speed: 50,
    forms: [
      PokemonForm(
        name: 'normal',
        types: types,
        formType: 'normal',
        minGen: 1,
        imageId: id,
        exclusiveRegions: const [],
      ),
    ],
  );
}

ShinyHunt _makeHunt({String? targetDexId}) {
  final now = DateTime(2026, 1, 1, 10, 0);
  return ShinyHunt(
    id: 'hunt_1',
    title: 'Pikachu Hunt',
    pokemonId: 25,
    pokemonName: 'Pikachu',
    targetDexId: targetDexId,
    game: 'heartgold',
    generation: 4,
    method: 'random_encounter',
    baseOdds: 8192,
    currentEncounters: 42,
    phase: 1,
    createdAt: now,
    updatedAt: now,
    pauseHistory: [
      ShinyPauseInterval(
        pausedAt: DateTime(2026, 1, 1, 12, 0),
        resumedAt: DateTime(2026, 1, 1, 13, 30),
      ),
      ShinyPauseInterval(
        pausedAt: DateTime(2026, 1, 1, 15, 0),
      ),
    ],
  );
}

UserDex _makeDex({
  required String id,
  required String title,
  String region = 'kanto',
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  group('Issue #141: Binary DE/EN checks & utility localization', () {
    test('DexProgressHelper.calculate localizes types and regions for FR', () {
      final poke = _makePokemon(495, 'Snivy', types: ['fire', 'water']);
      final dex = _makeDex(
        id: 'dex_1',
        title: 'Test',
        region: 'national_overall',
      );
      final entries = [
        DexDisplayEntry(
          pokemon: poke,
          uniqueId: '495_normal',
          displaySuffix: '',
          imageUrl: '',
        ),
      ];

      final stats = DexProgressHelper.calculate(dex, entries, language: 'fr');
      final fireStat = stats.typeStats.firstWhere((e) => e.key == 'fire');
      final waterStat = stats.typeStats.firstWhere((e) => e.key == 'water');
      final gen5Stat = stats.generationStats.firstWhere((e) => e.key == 'gen_5');

      expect(fireStat.name, equals('Feu'));
      expect(waterStat.name.toLowerCase(), equals('eau'));
      expect(gen5Stat.name, equals('Gen 5: Ounova'));
    });

    test('DexLogicHelper.getFormDisplayName uses currentLocale.languageCode (FR)', () {
      LocaleSettings.setLocaleSync(AppLocale.fr);
      expect(DexLogicHelper.getFormDisplayName('mega'), equals('Méga'));
    });

    test('DexBoxPacker and DexEntryBuilder use currentLocale.languageCode (FR)', () {
      LocaleSettings.setLocaleSync(AppLocale.fr);
      final poke = _makePokemon(1, 'Bulbasaur', types: ['grass']);
      final dex = _makeDex(id: 'dex_1', title: 'Test');
      final entries = DexEntryBuilder.buildDisplayEntries(dex, [poke], const []);
      final boxes = DexBoxPacker.generateBoxes(entries, false, dex);

      expect(entries, isNotEmpty);
      expect(boxes, isNotEmpty);
    });
  });

  group('Issue #141: ShinyHuntTimelineDialog localization', () {
    test('formatPauseIntervalRange omits German words in EN and FR', () {
      final closed = ShinyPauseInterval(
        pausedAt: DateTime(2026, 1, 1, 12, 0),
        resumedAt: DateTime(2026, 1, 1, 13, 30),
      );
      final open = ShinyPauseInterval(
        pausedAt: DateTime(2026, 1, 1, 15, 0),
      );

      for (final locale in [AppLocale.en, AppLocale.fr]) {
        LocaleSettings.setLocaleSync(locale);
        final closedText = ShinyHuntTimelineDialog.formatPauseIntervalRange(closed);
        final openText = ShinyHuntTimelineDialog.formatPauseIntervalRange(open);
        expect(closedText, isNot(contains('Uhr')));
        expect(openText, isNot(contains('Uhr')));
        expect(openText, isNot(contains('Seit')));
      }
    });

    testWidgets('ShinyHuntTimelineDialog renders no German tokens in EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      final hunt = _makeHunt();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ShinyHuntTimelineDialog(hunt: hunt),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Uhr'), findsNothing);
      expect(find.textContaining('Std.'), findsNothing);
      expect(find.textContaining('Min.'), findsNothing);
      expect(find.textContaining('Seit '), findsNothing);
    });
  });

  group('Issue #141: CompletionCardAppearanceSection & TogglesSection', () {
    testWidgets('Appearance section shows no German strings in EN & handles 320x480', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CompletionCardAppearanceSection(
                config: DexCardConfig(style: DexCardStyle.mosaic),
                isEn: true,
                onConfigChanged: (_) {},
                allPokemon: [_makePokemon(25, 'Pikachu')],
                onWatermarkPokemonChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining('16:9 Querformat'), findsNothing);
      expect(find.textContaining('1:1 Quadrat'), findsNothing);
      expect(find.textContaining('2. Zertifikat'), findsNothing);
      expect(find.textContaining('3. Mosaik'), findsNothing);
      expect(find.textContaining('DESIGN & STIL'), findsNothing);
    });

    testWidgets('Toggles section reads active locale (t.*) even when isEn is false', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CompletionCardTogglesSection(
                config: DexCardConfig(),
                isEn: false,
                onConfigChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('Karten-Inhalte anpassen'), findsNothing);
      expect(find.textContaining('Generationen-Abdeckung'), findsNothing);
      expect(find.textContaining('Formen & Varianten'), findsNothing);
    });
  });

  group('Issue #141: HomeDialogs localization in EN', () {
    testWidgets('Create, Rename, Move, and Delete Folder dialogs show no German', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      final folder = DexFolder(id: 'folder_1', title: 'My Folder');
      final dex = _makeDex(id: 'dex_1', title: 'Dex 1');
      final provider = _FakeDexProvider(
        userDexes: [dex],
        folders: [folder],
        structure: {
          'root': ['folder_1'],
          'folder_1': ['dex_1'],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => HomeDialogs.showCreateFolderDialog(context, provider, 'root'),
                    child: const Text('open_create'),
                  ),
                  TextButton(
                    onPressed: () => HomeDialogs.showRenameFolderDialog(context, provider, folder),
                    child: const Text('open_rename'),
                  ),
                  TextButton(
                    onPressed: () => HomeDialogs.showMoveDialog(context, provider, {'dex_1'}, () {}),
                    child: const Text('open_move'),
                  ),
                  TextButton(
                    onPressed: () => HomeDialogs.confirmDeleteFolder(context, provider, folder),
                    child: const Text('open_delete'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open_create'));
      await tester.pumpAndSettle();
      expect(find.text('Neuer Ordner'), findsNothing);
      expect(find.text('Ordnername'), findsNothing);
      await tester.tap(find.text(t.cancel));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open_rename'));
      await tester.pumpAndSettle();
      expect(find.text('Ordner umbenennen'), findsNothing);
      await tester.tap(find.text(t.cancel));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open_move'));
      await tester.pumpAndSettle();
      expect(find.text('Verschieben nach...'), findsNothing);
      expect(find.text('Hauptverzeichnis'), findsNothing);
      await tester.tap(find.text(t.cancel));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open_delete'));
      await tester.pumpAndSettle();
      expect(find.text('Inhalt rekursiv löschen'), findsNothing);
      await tester.tap(find.text(t.cancel));
      await tester.pumpAndSettle();
    });
  });

  group('Issue #141: RecordPhaseDialog & ShinyCatchDialog in EN', () {
    testWidgets('RecordPhaseDialog shows no hardcoded German text in EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      final dexProvider = _FakeDexProvider(allPokemon: [_makePokemon(25, 'Pikachu')]);
      final settingsProvider = _FakeSettingsProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: RecordPhaseDialog(hunt: _makeHunt()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Begegnungen werden in der Chronik'), findsNothing);
      expect(find.textContaining('Z. B. Taubsi'), findsNothing);
    });

    testWidgets('ShinyCatchDialog shows no hardcoded German text in EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      final targetDex = _makeDex(id: 'dex_1', title: 'Kanto Living');
      final dexProvider = _FakeDexProvider(
        allPokemon: [_makePokemon(25, 'Pikachu')],
        userDexes: [targetDex],
      );
      final hunt = _makeHunt(targetDexId: 'dex_1');

      await tester.pumpWidget(
        ChangeNotifierProvider<DexProvider>.value(
          value: dexProvider,
          child: MaterialApp(
            home: Scaffold(
              body: ShinyCatchDialog(hunt: hunt),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('wird im verknüpften Dex aktualisiert'), findsNothing);
      expect(find.textContaining('Z. B. Mäßig'), findsNothing);
    });
  });

  group('Issue #141: PokemonSearchSelectionScreen region chips in FR', () {
    testWidgets('Uses localized region_name_unova in FR instead of binary DE/EN', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.fr);
      final settingsProvider = _FakeSettingsProvider();
      final dexProvider = _FakeDexProvider(allPokemon: [_makePokemon(25, 'Pikachu')]);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
            ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
          ],
          child: MaterialApp(
            home: PokemonSearchSelectionScreen(
              allAvailableEntries: [
                DexDisplayEntry(
                  pokemon: _makePokemon(25, 'Pikachu'),
                  uniqueId: '25_normal',
                  displaySuffix: '',
                  imageUrl: '',
                ),
              ],
              initialShiny: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ounova'), findsOneWidget);
      expect(find.text('Einall'), findsNothing);
      expect(find.text('Unova'), findsNothing);
    });
  });
}
