import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../models/dex_view_models.dart';
import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../utils/notification_helper.dart';
import '../shiny_guide_widget.dart';
import 'catch_rate_calculator.dart';
import 'breeding_info_widget.dart';
import 'pokemon_info_widgets.dart';
import 'encounters_widget.dart';
import './tera_type_widget.dart';
import './ribbons_widget.dart';
import './marks_widget.dart';
import './matching_balls_widget.dart';
import 'language_widget.dart';
import 'special_obtainable_card.dart';
import 'pokemon_shiny_hunts_card.dart';
import 'gender_differences_card.dart';
import 'cross_dex_status_bar.dart';
import 'collector_metadata_card.dart';
import 'lazy_expansion_card.dart';
import '../../../utils/dex_logic_helper.dart';
import 'evolution_line_batch_button.dart';

class PokemonInfoPage extends StatelessWidget {
  final DexDisplayEntry entry;
  final String dexId;
  final List<DexDisplayEntry> allEntries;
  final String? selectionActionLabel;
  final ValueChanged<String>? onSelectionAction;
  final bool? manualShinyToggle;
  final VoidCallback onShinyToggled;
  final VoidCallback onIgnore;
  final void Function(String targetGender)? onNavigateToGender;

  final GlobalKey shinyToggleKey;
  final GlobalKey alphaToggleKey;
  final GlobalKey basicInfoKey;
  final GlobalKey caughtStatusKey;
  final GlobalKey shinyStatusKey;
  final GlobalKey breedingKey;
  final GlobalKey catchCalcKey;
  final GlobalKey matchingBallsKey;
  final GlobalKey languageKey;
  final GlobalKey teraKey;
  final GlobalKey ribbonsKey;
  final GlobalKey marksKey;
  final GlobalKey encountersKey;
  final GlobalKey shinyGuideKey;
  final GlobalKey ignoreBtnKey;
  final GlobalKey? genderDifferencesKey;
  final GlobalKey? specialObtainableKey;
  final GlobalKey? shinyHuntBtnKey;
  final GlobalKey? collectorMetadataKey;

  const PokemonInfoPage({
    super.key,
    required this.entry,
    required this.dexId,
    this.allEntries = const [],
    this.selectionActionLabel,
    this.onSelectionAction,
    required this.manualShinyToggle,
    required this.onShinyToggled,
    required this.onIgnore,
    required this.shinyToggleKey,
    required this.alphaToggleKey,
    required this.basicInfoKey,
    required this.caughtStatusKey,
    required this.shinyStatusKey,
    required this.breedingKey,
    required this.catchCalcKey,
    required this.matchingBallsKey,
    required this.teraKey,
    required this.ribbonsKey,
    required this.marksKey,
    required this.encountersKey,
    required this.shinyGuideKey,
    required this.ignoreBtnKey,
    required this.languageKey,
    this.onNavigateToGender,
    this.genderDifferencesKey,
    this.specialObtainableKey,
    this.shinyHuntBtnKey,
    this.collectorMetadataKey,
  });

  @override
  Widget build(BuildContext context) {
    try {
      final provider = context.watch<DexProvider>();
      final liveDex = provider.userDexes.firstWhere(
        (d) => d.id == dexId,
        orElse: () => UserDex.fallback(dexId),
      );
      final isCaught = DexLogicHelper.isPokemonCaught(liveDex, entry.uniqueId);
      final isShiny = DexLogicHelper.isPokemonShiny(liveDex, entry.uniqueId);
      final isAlpha = DexLogicHelper.isPokemonAlpha(liveDex, entry.uniqueId);

      final bool isSpecial = entry.uniqueId.contains('_special_');
      final wantShiny = manualShinyToggle ?? liveDex.isShinyDex;

      final PokemonForm? currentForm = entry.resolvedForm;
      final List<String> effectiveTypes = DexLogicHelper.getTypesForDex(
        currentForm,
        liveDex.region,
      );
      final bool showPastTypesHint = DexLogicHelper.isCrossGenDex(
        liveDex.region,
      );

      return SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: PokemonHeaderWidget(
                entry: entry,
                wantShiny: wantShiny,
                currentForm: currentForm,
                effectiveTypes: effectiveTypes,
                shinyToggleKey: shinyToggleKey,
                onShinyToggled: onShinyToggled,
              ),
            ),

            const SizedBox(height: 24),
            PokemonBasicInfoWidget(
              entry: entry,
              provider: provider,
              basicInfoKey: basicInfoKey,
              currentForm: currentForm,
              effectiveTypes: effectiveTypes,
              showPastTypesHint: showPastTypesHint,
            ),
            const SizedBox(height: 32),

            PokemonStatusTogglesWidget(
              dexId: dexId,
              entry: entry,
              isCaught: isCaught,
              isShiny: isShiny,
              isAlpha: isAlpha,
              provider: provider,
              caughtStatusKey: caughtStatusKey,
              shinyStatusKey: shinyStatusKey,
              alphaToggleKey: alphaToggleKey,
            ),

            EvolutionLineBatchButton(
              entry: entry,
              allEntries: allEntries,
              liveDex: liveDex,
              provider: provider,
            ),

            CrossDexStatusBar(
              entry: entry,
              currentDexId: dexId,
            ),

            CollectorMetadataCard(
              key: collectorMetadataKey,
              entry: entry,
              dexId: dexId,
            ),

            if (isSpecial)
              SpecialObtainableCard(
                key: specialObtainableKey,
                uniqueId: entry.uniqueId,
              ),

            const SizedBox(height: 32),
            Container(
              key: breedingKey,
              child: BreedingInfoWidget(
                pokemon: entry.pokemon,
                currentForm: currentForm,
              ),
            ),

            if (entry.pokemon.hasGenderDifferences)
              GenderDifferencesCard(
                key: genderDifferencesKey,
                entry: entry,
                wantShiny: wantShiny,
                onNavigateToGender: onNavigateToGender,
              ),

            if (!isSpecial) ...[
              LazyExpansionCard(
                key: catchCalcKey,
                leading: const Icon(
                  Icons.calculate_outlined,
                  color: Colors.purple,
                ),
                title: Text(
                  t.catch_calculator_title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                builder: (context) => CatchRateCalculator(
                  pokemon: entry.pokemon,
                  currentForm: currentForm,
                ),
              ),
              MatchingBallsWidget(
                entry: entry,
                matchingBallsKey: matchingBallsKey,
              ),
            ],

            Container(
              key: languageKey,
              child: LanguageWidget(entry: entry, dexId: dexId),
            ),
            Container(
              key: teraKey,
              child: TeraTypeWidget(entry: entry, dexId: dexId),
            ),
            RibbonsWidget(
              entry: entry,
              dexId: dexId,
              ribbonsKey: ribbonsKey,
            ),
            MarksWidget(
              entry: entry,
              dexId: dexId,
              marksKey: marksKey,
            ),

            if (!isSpecial) ...[
              EncountersWidget(
                pokemonId: entry.pokemon.id,
                encountersKey: encountersKey,
              ),
            ],

            Container(
              key: shinyGuideKey,
              child: ShinyGuideWidget(entry: entry, dexId: dexId),
            ),

            PokemonShinyHuntsCard(
              key: shinyHuntBtnKey,
              entry: entry,
              dexId: dexId,
            ),

            const SizedBox(height: 16),
            if (selectionActionLabel != null && onSelectionAction != null)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(selectionActionLabel!),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                  onPressed: () {
                    final idToReturn = wantShiny ? 'shiny:${entry.uniqueId}' : entry.uniqueId;
                    onSelectionAction!(idToReturn);
                  },
                ),
              )
            else
              IgnorePokemonButton(ignoreBtnKey: ignoreBtnKey, onIgnore: onIgnore),
            const SizedBox(height: 32),
          ],
        ),
      );
    } catch (e) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationHelper.showError(
          "${t.error_page_load} $e",
        );
      });
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Icon(Icons.error_outline, color: Colors.red, size: 50),
        ),
      );
    }
  }
}
