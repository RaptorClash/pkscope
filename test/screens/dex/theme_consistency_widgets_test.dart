import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/app_theme_models.dart';
import 'package:pkscope/models/dex_card_models.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/screens/dex/widgets/completion_card/completion_card_appearance_section.dart';
import 'package:pkscope/screens/dex/widgets/dex_progress_dialog.dart';
import 'package:pkscope/theme/pkscope_theme_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Theme consistency audit widgets', () {
    testWidgets('DexProgressDialog uses colorScheme.primary for active tab underline instead of hardcoded red', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      const customPrimary = Color(0xFF26C6DA);
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: ThemePaletteOverrides(primary: customPrimary.toARGB32()),
      );
      final dex = UserDex(
        id: 'd1',
        title: 'Test Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final poke = Pokemon(
        id: 1,
        nameDe: 'Bisasam',
        nameEn: 'Bulbasaur',
        hasGenderDifferences: false,
        genderRate: 1,
        captureRate: 45,
        evolutionChainId: 1,
        eggGroups: const ['monster'],
        weight: 6.9,
        speed: 45,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 1,
            types: const ['grass'],
            exclusiveRegions: const [],
          ),
        ],
      );
      final entry = DexDisplayEntry(
        pokemon: poke,
        form: poke.forms.first,
        uniqueId: '1_normal',
        displaySuffix: '',
        imageUrl: '',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: DexProgressDialog(
              liveDex: dex,
              entries: [entry],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure no hardcoded #EF4444 active tab indicator remains
      final containers = tester.widgetList<Container>(find.byType(Container));
      final hasHardcodedRedTab = containers.any((c) {
        final dec = c.decoration;
        if (dec is BoxDecoration && dec.border is Border) {
          final b = dec.border as Border;
          return b.bottom.color == const Color(0xFFEF4444);
        }
        return false;
      });
      expect(hasHardcodedRedTab, isFalse);

      final hasPrimaryTab = containers.any((c) {
        final dec = c.decoration;
        if (dec is BoxDecoration && dec.border is Border) {
          final b = dec.border as Border;
          return b.bottom.color == theme.colorScheme.primary;
        }
        return false;
      });
      expect(hasPrimaryTab, isTrue);
    });

    testWidgets('CompletionCardAppearanceSection uses theme-aware readable colors in Light Mode', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.light,
        overrides: const ThemePaletteOverrides(primary: 0xFF1E88E5),
      );
      final config = DexCardConfig(style: DexCardStyle.analyst);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CompletionCardAppearanceSection(
                config: config,
                isEn: false,
                allPokemon: const [],
                onConfigChanged: (_) {},
                onWatermarkPokemonChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final chip = tester.widget<ChoiceChip>(find.byKey(const Key('tab_analyst')));
      // Must NOT force pale dark-mode lavender #A5B4FC in Light Mode
      expect(chip.labelStyle?.color, isNot(const Color(0xFFA5B4FC)));
      expect(chip.labelStyle?.color, equals(theme.colorScheme.onPrimaryContainer));
    });
  });
}
