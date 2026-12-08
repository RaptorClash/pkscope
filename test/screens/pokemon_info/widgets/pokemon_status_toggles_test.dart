import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/pokemon_info/widgets/pokemon_info_widgets.dart';
import 'package:pkscope/i18n/strings.g.dart';

class MockDexProvider extends Mock implements DexProvider {}

void main() {
  group('PokemonStatusTogglesWidget Tests - Multi-Language', () {
    late MockDexProvider mockProvider;

    setUp(() {
      mockProvider = MockDexProvider();
      when(() => mockProvider.togglePokemon(any(), any(), targetState: any(named: 'targetState'))).thenAnswer((_) {});
      when(() => mockProvider.toggleShiny(any(), any(), targetState: any(named: 'targetState'))).thenAnswer((_) {});
    });

    final expectedTranslations = {
      'de': 'Gefangen Status',
      'en': 'Caught Status',
    };

    for (var entry in expectedTranslations.entries) {
      final lang = entry.key;
      final expectedText = entry.value;

      testWidgets(
        'Rendert korrekte Strings und reagiert auf Klick in Sprache: $lang',
        (WidgetTester tester) async {
          LocaleSettings.setLocaleSync(lang == 'en' ? AppLocale.en : AppLocale.de);

          final dummyPokemon = Pokemon(
            id: 1,
            nameDe: 'Bisasam',
            nameEn: 'Bulbasaur',
            hasGenderDifferences: false,
            genderRate: 1,
            captureRate: 45,
            evolutionChainId: 1,
            eggGroups: [],
            weight: 6.9,
            speed: 45,
            forms: [],
          );
          final dummyEntry = DexDisplayEntry(
            pokemon: dummyPokemon,
            uniqueId: '1_normal',
            displaySuffix: '',
            imageUrl: '',
          );

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PokemonStatusTogglesWidget(
                  dexId: 'dex_123',
                  entry: dummyEntry,
                  isCaught: false,
                  isShiny: true,
                  provider: mockProvider,
                  caughtStatusKey: GlobalKey(),
                  shinyStatusKey: GlobalKey(),
                  isAlpha: false,
                  alphaToggleKey: GlobalKey(),
                ),
              ),
            ),
          );

          expect(find.text(expectedText), findsOneWidget);

          await tester.tap(find.text(expectedText));
          await tester.pumpAndSettle();

          verify(
            () => mockProvider.togglePokemon('dex_123', '1_normal', targetState: any(named: 'targetState')),
          ).called(1);

          clearInteractions(mockProvider);
        },
      );
    }
  });
}
