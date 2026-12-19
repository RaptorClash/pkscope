import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_event_feed_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_target_focus_card.dart';
import 'package:pkscope/screens/mobile_scanner/widgets/mobile_scanner_bottom_panel.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';

Pokemon _poke(
  int id,
  String nameDe,
  String nameEn, {
  bool hasGender = false,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: hasGender,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10,
    speed: 60,
    forms: forms,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final charmander = _poke(4, 'Glumanda', 'Charmander', forms: [
    PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 1,
      imageId: 4,
      types: const ['fire'],
      exclusiveRegions: const [],
    ),
  ]);

  final deerling = _poke(585, 'Sesokitz', 'Deerling', forms: [
    PokemonForm(
      name: 'spring',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
    PokemonForm(
      name: 'summer',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
    PokemonForm(
      name: 'autumn',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
    PokemonForm(
      name: 'winter',
      formType: 'other',
      minGen: 5,
      imageId: 585,
      types: const ['normal', 'grass'],
      exclusiveRegions: const [],
    ),
  ]);

  final formDex = UserDex(
    id: 'form_dex',
    title: 'Living Form Dex',
    region: 'national_overall',
    includeGenders: true,
    includeRegional: true,
    includeMega: true,
    includeGMax: true,
    includeOther: true,
    isShinyDex: false,
    caughtIds: ['585_spring'],
  );

  final lookupMap = {4: charmander, 585: deerling};

  tearDown(() {
    LocaleSettings.setLocale(AppLocale.de);
  });

  group('Scanner Form UI & Adversarial Layout Tests', () {
    testWidgets('hides form switcher for single-form Pokemon and shows 1-click switcher for multi-form Pokemon', (tester) async {
      LocaleSettings.setLocale(AppLocale.de);

      // 1. Single-form Pokemon (Glumanda): NO form switcher chip
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: ScannerEvent(
                  type: ScannerEventType.encounter,
                  pokemonId: 4,
                  rawText: 'Ein wildes Glumanda erscheint!',
                  matchedName: 'Glumanda',
                  timestamp: DateTime(2026),
                ),
                activeFocusEvents: const [],
                activeEvolutionStatus: null,
                activeDex: formDex,
                isDark: true,
                pokemonLookup: (id) => lookupMap[id],
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                onSelectForm: (_, _, _) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_focus_form_switcher')), findsNothing);

      // 2. Multi-form Pokemon (Sesokitz): shows form switcher chip + updates on 1-click pick
      String? pickedForm;
      int? pickedImgId;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: ScannerEvent(
                  type: ScannerEventType.encounter,
                  pokemonId: 585,
                  rawText: 'Ein wildes Sesokitz erscheint!',
                  matchedName: 'Sesokitz',
                  formName: 'spring',
                  formImageId: 585,
                  timestamp: DateTime(2026),
                ),
                activeFocusEvents: const [],
                activeEvolutionStatus: null,
                activeDex: formDex,
                isDark: true,
                pokemonLookup: (id) => lookupMap[id],
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
                onSelectForm: (_, newForm, newImgId) async {
                  pickedForm = newForm;
                  pickedImgId = newImgId;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_focus_form_switcher')), findsOneWidget);
      expect(find.text('✓ Im Ziel-Dex gefangen'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_focus_form_switcher')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('menu_form_option_autumn')));
      await tester.pumpAndSettle();

      expect(pickedForm, 'autumn');
      expect(pickedImgId, 585);
    });

    testWidgets('shows missing badge when another form is caught in Living Form Dex', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopTargetFocusCard(
                latestEvent: ScannerEvent(
                  type: ScannerEventType.encounter,
                  pokemonId: 585,
                  rawText: 'Ein wildes Sesokitz erscheint!',
                  matchedName: 'Sesokitz',
                  formName: 'autumn',
                  formImageId: 585,
                  timestamp: DateTime(2026),
                ),
                activeFocusEvents: const [],
                activeEvolutionStatus: null,
                activeDex: formDex,
                isDark: true,
                pokemonLookup: (id) => lookupMap[id],
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('★ Fehlt im Ziel-Dex!'), findsOneWidget);
    });

    testWidgets('adversarial: 320x480 narrow, 480x320 landscape, and DE <-> EN locale switch render with 0 overflows', (tester) async {
      final originalOnError = FlutterError.onError;
      final errors = <FlutterErrorDetails>[];
      FlutterError.onError = errors.add;
      try {
        for (final size in const [Size(320, 480), Size(480, 320)]) {
          await tester.binding.setSurfaceSize(size);
          for (final locale in const [AppLocale.de, AppLocale.en]) {
            LocaleSettings.setLocale(locale);
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: DesktopEventFeedCard(
                          tutorialKey: GlobalKey(),
                          events: [
                            ScannerEvent(
                              type: ScannerEventType.caught,
                              pokemonId: 585,
                              rawText: 'Sesokitz wurde gefangen!',
                              matchedName: 'Sesokitz',
                              formName: 'autumn',
                              formImageId: 585,
                              timestamp: DateTime(2026),
                            ),
                          ],
                          activeDex: formDex,
                          isDark: true,
                          pokemonLookup: (id) => lookupMap[id],
                          onClearEvents: () {},
                          onEditEvent: (_) {},
                          onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: MobileCompactFocusPill(
                          event: ScannerEvent(
                            type: ScannerEventType.encounter,
                            pokemonId: 585,
                            rawText: 'Sesokitz',
                            matchedName: 'Sesokitz',
                            formName: 'autumn',
                            formImageId: 585,
                            timestamp: DateTime(2026),
                          ),
                          pokemon: deerling,
                          isCaught: false,
                          evolutionStatus: null,
                          onMarkCaught: () {},
                          onSelectForm: (_, _, _) async {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump();
          }
        }
      } finally {
        FlutterError.onError = originalOnError;
        await tester.binding.setSurfaceSize(null);
      }

      expect(errors, isEmpty);
      expect(find.byKey(const Key('btn_mobile_pill_form_switcher')), findsOneWidget);
    });
  });
}
