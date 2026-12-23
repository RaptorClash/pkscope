import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_event_feed_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_target_focus_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/persistent_tracker_dock.dart';
import 'package:pkscope/screens/mobile_scanner/widgets/mobile_tracker_tabs.dart';
import 'package:pkscope/screens/pokemon_info/pokemon_info_screen.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/scanner_pokemon_navigation_helper.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _MockTutorialProvider extends Mock implements TutorialProvider {}

class _FakeOcrDriver implements DesktopOcrDriver {
  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async => const [];
}

Pokemon _makePokemon(
  int id,
  String nameDe,
  String nameEn, {
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10,
    speed: 60,
    forms: forms,
  );
}

ScannerEvent _makeEvent({
  int? pokemonId = 25,
  String matchedName = 'Pikachu',
  String rawText = 'Ein wildes Pikachu',
  String? formName,
  bool isShiny = false,
  int? instanceIndex,
}) {
  return ScannerEvent(
    type: ScannerEventType.encounter,
    pokemonId: pokemonId,
    rawText: rawText,
    matchedName: matchedName,
    formName: formName,
    isShiny: isShiny,
    instanceIndex: instanceIndex,
    timestamp: DateTime(2026, 12, 23, 12, 0),
  );
}

UserDex _makeDex({
  String id = 'nat_dex',
  String title = 'Nationaldex',
  String region = 'national_overall',
  List<String> caughtIds = const [],
  bool includeRegional = true,
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: false,
    includeRegional: includeRegional,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    caughtIds: caughtIds,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(UserDex.fallback());
  });

  late Pokemon bulbasaur;
  late Pokemon pikachu;
  late Pokemon vulpix;
  late Map<int, Pokemon> pokemonById;
  late UserDex dex;

  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.de);
    bulbasaur = _makePokemon(1, 'Bisasam', 'Bulbasaur');
    pikachu = _makePokemon(25, 'Pikachu', 'Pikachu');
    vulpix = _makePokemon(
      37,
      'Vulpix',
      'Vulpix',
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 37,
          types: const ['fire'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'alola',
          formType: 'regional',
          minGen: 7,
          imageId: 10103,
          types: const ['ice'],
          exclusiveRegions: const [],
        ),
      ],
    );
    pokemonById = {1: bulbasaur, 25: pikachu, 37: vulpix};
    dex = _makeDex();
  });

  Widget wrap(Widget child) {
    return TranslationProvider(
      child: MaterialApp(
        home: Scaffold(body: child),
      ),
    );
  }

  group('DesktopEventFeedCard click-to-open info', () {
    testWidgets('tapping Pokémon area invokes onOpenPokemonInfo, action buttons do not', (tester) async {
      final opened = <ScannerEvent>[];
      int editCalls = 0;
      int markCalls = 0;
      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          DesktopEventFeedCard(
            tutorialKey: GlobalKey(),
            events: [ev],
            activeDex: dex,
            isDark: true,
            pokemonLookup: (id) => pokemonById[id],
            onClearEvents: () {},
            onEditEvent: (_) => editCalls++,
            onMarkCaught: (_, {required isShiny, required isAlpha}) async =>
                markCalls++,
            onOpenPokemonInfo: opened.add,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('event_tile_info_0')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 25);

      await tester.tap(find.byKey(const Key('btn_edit_event_0')));
      await tester.pump();
      expect(editCalls, 1);
      expect(opened, hasLength(1));

      await tester.tap(find.text(t.scanner_dock_add_caught));
      await tester.pump();
      expect(markCalls, 1);
      expect(opened, hasLength(1));
    });

    testWidgets('event with null pokemonId is not clickable', (tester) async {
      final opened = <ScannerEvent>[];
      final unknownEv = _makeEvent(pokemonId: null, matchedName: 'Unbekannt');

      await tester.pumpWidget(
        wrap(
          DesktopEventFeedCard(
            tutorialKey: GlobalKey(),
            events: [unknownEv],
            activeDex: dex,
            isDark: true,
            pokemonLookup: (id) => pokemonById[id],
            onClearEvents: () {},
            onEditEvent: (_) {},
            onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
            onOpenPokemonInfo: opened.add,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('event_tile_info_0')));
      await tester.pump();
      expect(opened, isEmpty);
    });

    testWidgets('renders cleanly at 320x480 and updates tooltip on runtime locale switch', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');
      await tester.pumpWidget(
        wrap(
          DesktopEventFeedCard(
            tutorialKey: GlobalKey(),
            events: [ev],
            activeDex: dex,
            isDark: true,
            pokemonLookup: (id) => pokemonById[id],
            onClearEvents: () {},
            onEditEvent: (_) {},
            onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
            onOpenPokemonInfo: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Pokémon-Infos öffnen'), findsOneWidget);

      await LocaleSettings.setLocale(AppLocale.en);
      await tester.pump();
      expect(find.byTooltip('Open Pokémon details'), findsOneWidget);
    });
  });

  group('DesktopTargetFocusCard click-to-open info', () {
    testWidgets('single encounter header opens info while form switcher and catch stay separate', (tester) async {
      final opened = <ScannerEvent>[];
      int markCalls = 0;
      final ev = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'alola',
      );

      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: DesktopTargetFocusCard(
              latestEvent: ev,
              activeFocusEvents: [ev],
              activeEvolutionStatus: null,
              activeDex: dex,
              isDark: true,
              pokemonLookup: (id) => pokemonById[id],
              onMarkCaught: (_, {required isShiny, required isAlpha}) async =>
                  markCalls++,
              onMarkEventCaught: (_) async => markCalls++,
              onSelectForm: (_, _, _) async {},
              onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              onOpenPokemonInfo: opened.add,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_focus_open_info')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 37);

      // Tapping form switcher must not trigger onOpenPokemonInfo.
      await tester.tap(find.byKey(const Key('btn_focus_form_switcher')));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // Catch button must not trigger onOpenPokemonInfo.
      await tester.tap(find.byKey(const Key('btn_mark_caught_in_dex')));
      await tester.pump();
      expect(markCalls, 1);
      expect(opened, hasLength(1));
    });

    testWidgets('multi encounter enemy header opens info without triggering catch', (tester) async {
      final opened = <ScannerEvent>[];
      int markCalls = 0;
      final ev1 = _makeEvent(pokemonId: 1, matchedName: 'Bisasam');
      final ev2 = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: DesktopTargetFocusCard(
              latestEvent: ev1,
              activeFocusEvents: [ev1, ev2],
              activeEvolutionStatus: null,
              activeDex: dex,
              isDark: true,
              pokemonLookup: (id) => pokemonById[id],
              onMarkCaught: (_, {required isShiny, required isAlpha}) async =>
                  markCalls++,
              onMarkEventCaught: (_) async => markCalls++,
              onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              onOpenPokemonInfo: opened.add,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_focus_enemy_info_1_25')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 25);

      await tester.tap(find.byKey(const Key('btn_mark_focus_caught_25')));
      await tester.pump();
      expect(markCalls, 1);
      expect(opened, hasLength(1));
    });

    testWidgets('multi encounter with duplicate species uses unique index-qualified keys and preserves form', (tester) async {
      final opened = <ScannerEvent>[];
      final ev1 = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'normal',
      );
      final ev2 = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'alola',
      );

      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: DesktopTargetFocusCard(
              latestEvent: ev1,
              activeFocusEvents: [ev1, ev2],
              activeEvolutionStatus: null,
              activeDex: dex,
              isDark: true,
              pokemonLookup: (id) => pokemonById[id],
              onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              onMarkEventCaught: (_) async {},
              onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              onOpenPokemonInfo: opened.add,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_focus_enemy_info_0_37')), findsOneWidget);
      expect(find.byKey(const Key('btn_focus_enemy_info_1_37')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_focus_enemy_info_0_37')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('btn_focus_enemy_info_1_37')));
      await tester.pump();

      expect(opened, hasLength(2));
      expect(opened[0].formName, 'normal');
      expect(opened[1].formName, 'alola');
    });

    testWidgets('updates tooltip on runtime locale switch DE <-> EN', (tester) async {
      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: DesktopTargetFocusCard(
              latestEvent: ev,
              activeFocusEvents: [ev],
              activeEvolutionStatus: null,
              activeDex: dex,
              isDark: true,
              pokemonLookup: (id) => pokemonById[id],
              onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              onOpenPokemonInfo: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Pokémon-Infos öffnen'), findsOneWidget);

      await LocaleSettings.setLocale(AppLocale.en);
      await tester.pump();
      expect(find.byTooltip('Open Pokémon details'), findsOneWidget);
    });
  });

  group('MobileFocusDexTab & MobileFeedDiagnoseTab click-to-open info', () {
    testWidgets('MobileFocusDexTab single and multi focus headers open info', (tester) async {
      final opened = <ScannerEvent>[];
      final ev1 = _makeEvent(pokemonId: 1, matchedName: 'Bisasam', instanceIndex: 1);
      final ev2 = _makeEvent(pokemonId: 25, matchedName: 'Pikachu', instanceIndex: 2);

      // Single focus
      await tester.pumpWidget(
        wrap(
          MobileFocusDexTab(
            activeDex: dex,
            activeFocusEvents: [ev1],
            latestEvent: ev1,
            evolutionStatus: null,
            pokemonById: pokemonById,
            ignoredPokemonIds: const [],
            isPokemonCaught: (_) => false,
            onSelectDex: () {},
            onOpenStarterFilterInfo: () {},
            onUnignorePokemon: (_) {},
            onIgnorePokemon: (_, {displayName}) {},
            onMarkCaught: (_, {isShiny = false, isAlpha = false}) {},
            onOpenPokemonInfo: opened.add,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_mobile_focus_info')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 1);

      // Multi focus
      await tester.pumpWidget(
        wrap(
          MobileFocusDexTab(
            activeDex: dex,
            activeFocusEvents: [ev1, ev2],
            latestEvent: ev2,
            evolutionStatus: null,
            pokemonById: pokemonById,
            ignoredPokemonIds: const [],
            isPokemonCaught: (_) => false,
            onSelectDex: () {},
            onOpenStarterFilterInfo: () {},
            onUnignorePokemon: (_) {},
            onIgnorePokemon: (_, {displayName}) {},
            onMarkCaught: (_, {isShiny = false, isAlpha = false}) {},
            onOpenPokemonInfo: opened.add,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_mobile_focus_info_2')));
      await tester.pump();
      expect(opened, hasLength(2));
      expect(opened.last.pokemonId, 25);
    });

    testWidgets('MobileFeedDiagnoseTab tile tap opens info, trailing icons do not, 320x480 clean', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final opened = <ScannerEvent>[];
      int correctCalls = 0;
      int deleteCalls = 0;
      int markCalls = 0;
      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');
      final cameraSource = MobileCameraSource(ocrDriver: _FakeOcrDriver());
      addTearDown(cameraSource.dispose);

      await tester.pumpWidget(
        wrap(
          MobileFeedDiagnoseTab(
            events: [ev],
            cameraSource: cameraSource,
            pokemonById: pokemonById,
            onCorrectEvent: (_) => correctCalls++,
            onDeleteEvent: (_) => deleteCalls++,
            onMarkCaught: (_, {isShiny = false, isAlpha = false}) => markCalls++,
            onOpenPokemonInfo: opened.add,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Pikachu'));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 25);

      await tester.tap(find.byIcon(Icons.add_task));
      await tester.pump();
      expect(markCalls, 1);
      expect(opened, hasLength(1));

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pump();
      expect(correctCalls, 1);
      expect(opened, hasLength(1));

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pump();
      expect(deleteCalls, 1);
      expect(opened, hasLength(1));
    });

    testWidgets('MobileFocusDexTab shows chevron cue at 320x480 and updates tooltip on runtime locale switch', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          MobileFocusDexTab(
            activeDex: dex,
            activeFocusEvents: [ev],
            latestEvent: ev,
            evolutionStatus: null,
            pokemonById: pokemonById,
            ignoredPokemonIds: const [],
            isPokemonCaught: (_) => false,
            onSelectDex: () {},
            onOpenStarterFilterInfo: () {},
            onUnignorePokemon: (_) {},
            onIgnorePokemon: (_, {displayName}) {},
            onMarkCaught: (_, {isShiny = false, isAlpha = false}) {},
            onOpenPokemonInfo: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.byTooltip('Pokémon-Infos öffnen'), findsOneWidget);

      await LocaleSettings.setLocale(AppLocale.en);
      await tester.pump();
      expect(find.byTooltip('Open Pokémon details'), findsOneWidget);

      // Unknown pokemonId omits chevron cue.
      final unknownEv = _makeEvent(pokemonId: null, matchedName: 'Unbekannt');
      await tester.pumpWidget(
        wrap(
          MobileFocusDexTab(
            activeDex: dex,
            activeFocusEvents: [unknownEv],
            latestEvent: unknownEv,
            evolutionStatus: null,
            pokemonById: pokemonById,
            ignoredPokemonIds: const [],
            isPokemonCaught: (_) => false,
            onSelectDex: () {},
            onOpenStarterFilterInfo: () {},
            onUnignorePokemon: (_) {},
            onIgnorePokemon: (_, {displayName}) {},
            onMarkCaught: (_, {isShiny = false, isAlpha = false}) {},
            onOpenPokemonInfo: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('MobileFeedDiagnoseTab shows chevron cue only for valid pokemonId', (tester) async {
      final validEv = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');
      final unknownEv = _makeEvent(pokemonId: null, matchedName: 'Unbekannt');
      final cameraSource = MobileCameraSource(ocrDriver: _FakeOcrDriver());
      addTearDown(cameraSource.dispose);

      await tester.pumpWidget(
        wrap(
          MobileFeedDiagnoseTab(
            events: [validEv, unknownEv],
            cameraSource: cameraSource,
            pokemonById: pokemonById,
            onCorrectEvent: (_) {},
            onDeleteEvent: (_) {},
            onMarkCaught: (_, {isShiny = false, isAlpha = false}) {},
            onOpenPokemonInfo: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });
  });

  group('PersistentTrackerDock click-to-open info', () {
    testWidgets('single encounter opens info while controls stay separate', (tester) async {
      final opened = <ScannerEvent>[];
      int pauseCalls = 0;
      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          Align(
            alignment: Alignment.bottomCenter,
            child: PersistentTrackerDock(
              latestEvent: ev,
              focusEvents: [ev],
              activeDex: dex,
              isScanningActive: true,
              pokemonLookup: (id) => pokemonById[id],
              onOpenHud: () {},
              onOpenSetup: () {},
              onTogglePause: () => pauseCalls++,
              onOpenPokemonInfo: opened.add,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_dock_open_info')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 25);

      await tester.tap(find.byTooltip(t.scanner_dock_pause_tooltip));
      await tester.pump();
      expect(pauseCalls, 1);
      expect(opened, hasLength(1));
    });

    testWidgets('multi encounter chip label opens info without triggering quick-catch', (tester) async {
      final opened = <ScannerEvent>[];
      final marked = <int>[];
      final ev1 = _makeEvent(pokemonId: 1, matchedName: 'Bisasam');
      final ev2 = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          Align(
            alignment: Alignment.bottomCenter,
            child: PersistentTrackerDock(
              latestEvent: ev1,
              focusEvents: [ev1, ev2],
              activeDex: dex,
              isScanningActive: true,
              pokemonLookup: (id) => pokemonById[id],
              onOpenHud: () {},
              onOpenSetup: () {},
              onTogglePause: () {},
              onMarkEventCaught: (ev) => marked.add(ev.pokemonId!),
              onOpenPokemonInfo: opened.add,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_dock_open_info_1_25')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.first.pokemonId, 25);
      expect(marked, isEmpty);

      await tester.tap(find.byKey(const Key('btn_dock_mark_caught_25')));
      await tester.pump();
      expect(marked, [25]);
      expect(opened, hasLength(1));
    });

    testWidgets('multi encounter with duplicate species uses unique index-qualified keys and preserves form', (tester) async {
      final opened = <ScannerEvent>[];
      final ev1 = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'normal',
      );
      final ev2 = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'alola',
      );

      await tester.pumpWidget(
        wrap(
          Align(
            alignment: Alignment.bottomCenter,
            child: PersistentTrackerDock(
              latestEvent: ev1,
              focusEvents: [ev1, ev2],
              activeDex: dex,
              isScanningActive: true,
              pokemonLookup: (id) => pokemonById[id],
              onOpenHud: () {},
              onOpenSetup: () {},
              onTogglePause: () {},
              onOpenPokemonInfo: opened.add,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_dock_open_info_0_37')), findsOneWidget);
      expect(find.byKey(const Key('btn_dock_open_info_1_37')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_dock_open_info_0_37')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('btn_dock_open_info_1_37')));
      await tester.pump();

      expect(opened, hasLength(2));
      expect(opened[0].formName, 'normal');
      expect(opened[1].formName, 'alola');
    });

    testWidgets('updates tooltip on runtime locale switch DE <-> EN', (tester) async {
      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      await tester.pumpWidget(
        wrap(
          Align(
            alignment: Alignment.bottomCenter,
            child: PersistentTrackerDock(
              latestEvent: ev,
              focusEvents: [ev],
              activeDex: dex,
              isScanningActive: true,
              pokemonLookup: (id) => pokemonById[id],
              onOpenHud: () {},
              onOpenSetup: () {},
              onTogglePause: () {},
              onOpenPokemonInfo: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Pokémon-Infos öffnen'), findsOneWidget);

      await LocaleSettings.setLocale(AppLocale.en);
      await tester.pump();
      expect(find.byTooltip('Open Pokémon details'), findsOneWidget);
    });
  });

  group('End-to-end navigation to PokemonInfoScreen', () {
    testWidgets('tapping event pushes PokemonInfoScreen at target index and pop returns cleanly', (tester) async {
      final mockDexProvider = _MockDexProvider();
      final mockTutorialProvider = _MockTutorialProvider();
      final pokemonList = [bulbasaur, pikachu, vulpix];

      when(() => mockDexProvider.allPokemon).thenReturn(pokemonList);
      when(() => mockDexProvider.specialObtainables).thenReturn(const []);
      when(() => mockDexProvider.getPokemonListForDex(any())).thenReturn(pokemonList);
      when(() => mockDexProvider.userDexes).thenReturn([dex]);
      when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);

      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');
      ScannerPokemonNavTarget? capturedTarget;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<TutorialProvider>.value(
              value: mockTutorialProvider,
            ),
          ],
          child: TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => DesktopEventFeedCard(
                    tutorialKey: GlobalKey(),
                    events: [ev],
                    activeDex: dex,
                    isDark: true,
                    pokemonLookup: (id) => pokemonById[id],
                    onClearEvents: () {},
                    onEditEvent: (_) {},
                    onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                    onOpenPokemonInfo: (event) {
                      ScannerPokemonNavigationHelper.openPokemonInfo(
                        ctx,
                        event: event,
                        activeDex: dex,
                        pageBuilder: (target) {
                          capturedTarget = target;
                          return const Scaffold(
                            key: Key('pushed_pokemon_info_route'),
                            body: Center(child: Text('Mock Info Route')),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('event_tile_info_0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('pushed_pokemon_info_route')), findsOneWidget);
      expect(capturedTarget, isNotNull);

      final screen =
          ScannerPokemonNavigationHelper.buildPokemonInfoScreen(capturedTarget!);
      expect(screen, isA<PokemonInfoScreen>());
      expect(screen.dexId, dex.id);
      expect(screen.entries[screen.initialIndex].pokemon.id, 25);
      expect(screen.entries.length, greaterThan(1));

      final navState = tester.state<NavigatorState>(find.byType(Navigator));
      navState.pop();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pushed_pokemon_info_route')), findsNothing);
      expect(find.byType(DesktopEventFeedCard), findsOneWidget);
    });

    testWidgets('rapid double-tap pushes route only once and works again after pop', (tester) async {
      final mockDexProvider = _MockDexProvider();
      final mockTutorialProvider = _MockTutorialProvider();
      final pokemonList = [bulbasaur, pikachu, vulpix];

      when(() => mockDexProvider.allPokemon).thenReturn(pokemonList);
      when(() => mockDexProvider.specialObtainables).thenReturn(const []);
      when(() => mockDexProvider.getPokemonListForDex(any())).thenReturn(pokemonList);
      when(() => mockDexProvider.userDexes).thenReturn([dex]);
      when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);

      final ev = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');
      int pushCount = 0;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<TutorialProvider>.value(
              value: mockTutorialProvider,
            ),
          ],
          child: TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => DesktopEventFeedCard(
                    tutorialKey: GlobalKey(),
                    events: [ev],
                    activeDex: dex,
                    isDark: true,
                    pokemonLookup: (id) => pokemonById[id],
                    onClearEvents: () {},
                    onEditEvent: (_) {},
                    onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                    onOpenPokemonInfo: (event) {
                      ScannerPokemonNavigationHelper.openPokemonInfo(
                        ctx,
                        event: event,
                        activeDex: dex,
                        pageBuilder: (_) {
                          pushCount++;
                          return const Scaffold(
                            key: Key('pushed_pokemon_info_route'),
                            body: Center(child: Text('Mock Info Route')),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Back-to-back taps before transition completes.
      await tester.tap(find.byKey(const Key('event_tile_info_0')));
      await tester.tap(find.byKey(const Key('event_tile_info_0')), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(pushCount, 1);
      expect(find.byKey(const Key('pushed_pokemon_info_route')), findsOneWidget);

      final navState = tester.state<NavigatorState>(find.byType(Navigator));
      navState.pop();
      await tester.pumpAndSettle();

      // Tapping again after pop pushes cleanly.
      await tester.tap(find.byKey(const Key('event_tile_info_0')));
      await tester.pumpAndSettle();
      expect(pushCount, 2);
      expect(find.byKey(const Key('pushed_pokemon_info_route')), findsOneWidget);
    });
  });
}
