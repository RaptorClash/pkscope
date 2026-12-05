import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/dex_view_models.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/providers/dex_provider.dart';
import 'package:pokevault/providers/settings_provider.dart';
import 'package:pokevault/screens/pokemon_info/widgets/pokemon_info_widgets.dart';

class MockDexProvider extends Mock implements DexProvider {}

class MockSettingsProvider extends Mock implements SettingsProvider {}

void main() {
  group('Historical types UI (Variante A & Regionaldex)', () {
    late MockDexProvider mockProvider;
    late MockSettingsProvider mockSettingsProvider;

    final togepiForm = PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 2,
      imageId: 175,
      types: const ['fairy'],
      exclusiveRegions: const [],
      pastTypes: const [
        PastTypeEntry(maxGen: 5, types: ['normal']),
      ],
    );
    final togepi = Pokemon(
      id: 175,
      nameDe: 'Togepi',
      nameEn: 'Togepi',
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 190,
      evolutionChainId: 87,
      eggGroups: const ['no-eggs'],
      weight: 1.5,
      speed: 20,
      forms: [togepiForm],
    );
    final togepiEntry = DexDisplayEntry(
      pokemon: togepi,
      uniqueId: '175_normal',
      displaySuffix: '',
      imageUrl:
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/175.png',
      form: togepiForm,
    );

    setUp(() {
      mockProvider = MockDexProvider();
      mockSettingsProvider = MockSettingsProvider();
      when(() => mockSettingsProvider.currentLanguage).thenReturn('de');
      when(() => mockSettingsProvider.effectivePokemonLanguage).thenReturn('de');
      LocaleSettings.setLocaleSync(AppLocale.de);
    });

    Widget buildHost(Widget child) {
      return MaterialApp(
        home: Scaffold(
          body: MultiProvider(
            providers: [
              ChangeNotifierProvider<DexProvider>.value(value: mockProvider),
              ChangeNotifierProvider<SettingsProvider>.value(
                value: mockSettingsProvider,
              ),
            ],
            child: SingleChildScrollView(child: child),
          ),
        ),
      );
    }

    testWidgets(
      'HGSS Regionaldex renders only NORMAL badge and Normal header gradient, no past-type hint',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildHost(
            Column(
              children: [
                PokemonHeaderWidget(
                  entry: togepiEntry,
                  wantShiny: false,
                  onShinyToggled: () {},
                  shinyToggleKey: GlobalKey(),
                  currentForm: togepiForm,
                  effectiveTypes: const ['normal'],
                ),
                PokemonBasicInfoWidget(
                  entry: togepiEntry,
                  provider: mockProvider,
                  basicInfoKey: GlobalKey(),
                  currentForm: togepiForm,
                  effectiveTypes: const ['normal'],
                  showPastTypesHint: false,
                ),
              ],
            ),
          ),
        );

        expect(find.text('NORMAL'), findsOneWidget);
        expect(find.text('FEE'), findsNothing);
        expect(find.textContaining('Bis Gen 5'), findsNothing);

        final containerFinder = find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).gradient is LinearGradient,
        );
        final gradient = (tester.widget<Container>(containerFinder).decoration
                as BoxDecoration)
            .gradient as LinearGradient;
        expect(
          gradient.colors.first,
          pokemonTypeColors['normal']!.withValues(alpha: 0.5),
        );
      },
    );

    testWidgets(
      'Kalos Regionaldex renders only FEE badge and no past-type hint',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: togepiEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: togepiForm,
              effectiveTypes: const ['fairy'],
              showPastTypesHint: false,
            ),
          ),
        );

        expect(find.text('FEE'), findsOneWidget);
        expect(find.text('NORMAL'), findsNothing);
        expect(find.textContaining('Bis Gen 5'), findsNothing);
      },
    );

    testWidgets(
      'Nationaldex / Custom-Dex shows FEE and Variante A row (Bis Gen 5: NORMAL)',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: togepiEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: togepiForm,
              effectiveTypes: const ['fairy'],
              showPastTypesHint: true,
            ),
          ),
        );

        expect(find.text('FEE'), findsOneWidget);
        expect(find.text('Bis Gen 5:'), findsOneWidget);
        expect(find.text('NORMAL'), findsOneWidget);
      },
    );

    testWidgets(
      'Magnemite uses Gen 1: label (maxGen <= minGen) and Rotom-Heat uses Gen 4:',
      (WidgetTester tester) async {
        final magnemiteForm = PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 81,
          types: const ['electric', 'steel'],
          exclusiveRegions: const [],
          pastTypes: const [
            PastTypeEntry(maxGen: 1, types: ['electric']),
          ],
        );
        final magnemite = Pokemon(
          id: 81,
          nameDe: 'Magnetilo',
          nameEn: 'Magnemite',
          hasGenderDifferences: false,
          genderRate: -1,
          captureRate: 190,
          evolutionChainId: 33,
          eggGroups: const ['mineral'],
          weight: 6.0,
          speed: 45,
          forms: [magnemiteForm],
        );
        final magnemiteEntry = DexDisplayEntry(
          pokemon: magnemite,
          uniqueId: '81_normal',
          displaySuffix: '',
          imageUrl: '',
          form: magnemiteForm,
        );

        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: magnemiteEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: magnemiteForm,
              effectiveTypes: const ['electric', 'steel'],
              showPastTypesHint: true,
            ),
          ),
        );

        expect(find.text('Gen 1:'), findsOneWidget);
        expect(find.text('Bis Gen 1:'), findsNothing);
        expect(find.text('ELEKTRO'), findsNWidgets(2));
        expect(find.text('STAHL'), findsOneWidget);

        final rotomHeatForm = PokemonForm(
          name: 'heat',
          formType: 'other',
          minGen: 4,
          imageId: 10008,
          types: const ['electric', 'fire'],
          exclusiveRegions: const [],
          pastTypes: const [
            PastTypeEntry(maxGen: 4, types: ['electric', 'ghost']),
          ],
        );
        final rotom = Pokemon(
          id: 479,
          nameDe: 'Rotom',
          nameEn: 'Rotom',
          hasGenderDifferences: false,
          genderRate: -1,
          captureRate: 45,
          evolutionChainId: 243,
          eggGroups: const ['indeterminate'],
          weight: 0.3,
          speed: 91,
          forms: [rotomHeatForm],
        );
        final rotomEntry = DexDisplayEntry(
          pokemon: rotom,
          uniqueId: '479_heat',
          displaySuffix: ' (Hitze)',
          imageUrl: '',
          form: rotomHeatForm,
        );

        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: rotomEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: rotomHeatForm,
              effectiveTypes: const ['electric', 'fire'],
              showPastTypesHint: true,
            ),
          ),
        );

        expect(find.text('Gen 4:'), findsOneWidget);
        expect(find.text('GEIST'), findsOneWidget);
        expect(find.text('FEUER'), findsOneWidget);
      },
    );

    testWidgets(
      'Narrow viewport 320x480 with dual past types causes no RenderFlex overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final togekissForm = PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 4,
          imageId: 468,
          types: const ['fairy', 'flying'],
          exclusiveRegions: const [],
          pastTypes: const [
            PastTypeEntry(maxGen: 5, types: ['normal', 'flying']),
          ],
        );
        final togekiss = Pokemon(
          id: 468,
          nameDe: 'Togekiss',
          nameEn: 'Togekiss',
          hasGenderDifferences: false,
          genderRate: 1,
          captureRate: 30,
          evolutionChainId: 87,
          eggGroups: const ['flying', 'fairy'],
          weight: 38.0,
          speed: 80,
          forms: [togekissForm],
        );
        final togekissEntry = DexDisplayEntry(
          pokemon: togekiss,
          uniqueId: '468_normal',
          displaySuffix: '',
          imageUrl: '',
          form: togekissForm,
        );

        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: togekissEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: togekissForm,
              effectiveTypes: const ['fairy', 'flying'],
              showPastTypesHint: true,
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Bis Gen 5:'), findsOneWidget);
        expect(find.text('NORMAL'), findsOneWidget);
        expect(find.text('FLUG'), findsNWidgets(2));
      },
    );

    testWidgets(
      'Runtime language switch DE <-> EN updates Variante A label',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: togepiEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: togepiForm,
              effectiveTypes: const ['fairy'],
              showPastTypesHint: true,
            ),
          ),
        );
        expect(find.text('Bis Gen 5:'), findsOneWidget);

        when(() => mockSettingsProvider.currentLanguage).thenReturn('en');
        when(() => mockSettingsProvider.effectivePokemonLanguage).thenReturn('en');
        LocaleSettings.setLocaleSync(AppLocale.en);

        await tester.pumpWidget(
          buildHost(
            PokemonBasicInfoWidget(
              entry: togepiEntry,
              provider: mockProvider,
              basicInfoKey: GlobalKey(),
              currentForm: togepiForm,
              effectiveTypes: const ['fairy'],
              showPastTypesHint: true,
            ),
          ),
        );
        expect(find.text('Until Gen 5:'), findsOneWidget);
        expect(find.text('FAIRY'), findsOneWidget);
        expect(find.text(t.type_normal.toUpperCase()), findsOneWidget);
      },
    );
  });
}
