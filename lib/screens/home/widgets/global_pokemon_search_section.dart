import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/dex_view_models.dart';
import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../theme/pkscope_theme_builder.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../utils/notification_helper.dart';
import '../../pokemon_info/pokemon_info_screen.dart';

/// Displays global Pokémon search results across ALL user Dexes (regardless of
/// the currently opened folder) with interactive Caught/Shiny badges and
/// tap-to-open navigation into [PokemonInfoScreen].
class GlobalPokemonSearchSection extends StatelessWidget {
  final String searchQuery;
  final DexProvider provider;
  final int maxResults;

  const GlobalPokemonSearchSection({
    super.key,
    required this.searchQuery,
    required this.provider,
    this.maxResults = 20,
  });

  String _resolveLang(BuildContext context) {
    try {
      return context.read<SettingsProvider>().effectivePokemonLanguage;
    } catch (_) {
      return LocaleSettings.currentLocale.languageCode;
    }
  }

  DexDisplayEntry _buildEntry(Pokemon pokemon, UserDex dex, String uniqueId) {
    final form = DexLogicHelper.getEntryForm(pokemon, uniqueId) ??
        pokemon.forms.firstOrNull;
    final imageId = form?.imageId ?? pokemon.id;
    return DexDisplayEntry(
      pokemon: pokemon,
      uniqueId: uniqueId,
      displaySuffix: '',
      imageUrl:
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/$imageId.png',
      form: form,
    );
  }

  void _quickToggle(
    BuildContext context,
    UserDex dex,
    String uniqueId,
  ) {
    if (dex.isShinyDex) {
      provider.toggleShiny(dex.id, uniqueId);
    } else {
      provider.togglePokemon(dex.id, uniqueId);
    }
    final syncedCount = provider.lastSyncedDexIds.length;
    if (syncedCount > 0) {
      NotificationHelper.showSuccess(
        t.cross_dex_synced_toast(count: syncedCount),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = provider.searchPokemonAcrossDexes(
      searchQuery,
      limit: maxResults,
    );
    if (results.isEmpty) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final lang = _resolveLang(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Icon(Icons.travel_explore, size: 18, color: cs.primary),
              Text(
                t.home_search_pokemon_section,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${results.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
              Text(
                t.home_search_global_badge,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final item in results)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            elevation: 0,
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '#${item.pokemon.id.toString().padLeft(3, '0')}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: cs.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.pokemon.getName(lang),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              t.home_search_in_dexes_count(
                                count: item.memberships.length,
                              ),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final m in item.memberships)
                        _GlobalSearchDexChip(
                          pokemonId: item.pokemon.id,
                          dexId: m.dex.id,
                          dexTitle: m.dex.title,
                          isCaught: m.isCaught,
                          isShiny: m.isShiny,
                          isLinked: m.dex.syncLinks.isNotEmpty,
                          caughtColor: sem.caught,
                          shinyColor: sem.shiny,
                          onTap: () {
                            final entry = _buildEntry(
                              item.pokemon,
                              m.dex,
                              m.resolvedUniqueId,
                            );
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PokemonInfoScreen(
                                  entries: [entry],
                                  initialIndex: 0,
                                  dexId: m.dex.id,
                                ),
                              ),
                            );
                          },
                          onQuickToggle: () => _quickToggle(
                            context,
                            m.dex,
                            m.resolvedUniqueId,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _GlobalSearchDexChip extends StatelessWidget {
  final int pokemonId;
  final String dexId;
  final String dexTitle;
  final bool isCaught;
  final bool isShiny;
  final bool isLinked;
  final Color caughtColor;
  final Color shinyColor;
  final VoidCallback onTap;
  final VoidCallback onQuickToggle;

  const _GlobalSearchDexChip({
    required this.pokemonId,
    required this.dexId,
    required this.dexTitle,
    required this.isCaught,
    required this.isShiny,
    required this.isLinked,
    required this.caughtColor,
    required this.shinyColor,
    required this.onTap,
    required this.onQuickToggle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color bgColor;
    final Color borderColor;
    final IconData statusIcon;
    final Color iconColor;

    if (isShiny) {
      bgColor = shinyColor.withValues(alpha: 0.16);
      borderColor = shinyColor.withValues(alpha: 0.6);
      statusIcon = Icons.auto_awesome;
      iconColor = shinyColor;
    } else if (isCaught) {
      bgColor = caughtColor.withValues(alpha: 0.16);
      borderColor = caughtColor.withValues(alpha: 0.55);
      statusIcon = Icons.check_circle;
      iconColor = caughtColor;
    } else {
      bgColor = cs.surfaceContainerHigh;
      borderColor = cs.outlineVariant.withValues(alpha: 0.6);
      statusIcon = Icons.radio_button_unchecked;
      iconColor = cs.onSurfaceVariant;
    }

    return Material(
      color: bgColor,
      shape: StadiumBorder(side: BorderSide(color: borderColor)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    dexTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (isLinked) ...[
                const SizedBox(width: 4),
                Icon(Icons.link, size: 13, color: cs.primary),
              ],
              const SizedBox(width: 4),
              InkResponse(
                key: Key('global_search_toggle_${pokemonId}_$dexId'),
                radius: 16,
                onTap: onQuickToggle,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(statusIcon, size: 18, color: iconColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
