import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart' show CrossDexMembership;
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
import '../../../widgets/universal_poke_image.dart';
import '../../pokemon_info/pokemon_info_screen.dart';

/// Displays global Pokémon search results across ALL user Dexes (regardless of
/// the currently opened folder) with interactive Caught/Shiny badges and
/// tap-to-open navigation into [PokemonInfoScreen].
class GlobalPokemonSearchSection extends StatelessWidget {
  final String searchQuery;
  final DexProvider provider;
  final int maxResults;
  final List<({Pokemon pokemon, List<CrossDexMembership> memberships})>?
      precomputedResults;

  const GlobalPokemonSearchSection({
    super.key,
    required this.searchQuery,
    required this.provider,
    this.maxResults = 20,
    this.precomputedResults,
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
    if (precomputedResults != null) {
      return _buildContent(context, precomputedResults!);
    }
    return ListenableBuilder(
      listenable: provider,
      builder: (context, _) => _buildContent(
        context,
        provider.searchPokemonAcrossDexes(
          searchQuery,
          limit: maxResults,
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<({Pokemon pokemon, List<CrossDexMembership> memberships})> results,
  ) {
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
          Builder(
            builder: (context) {
              final caughtCount = item.memberships
                  .where((m) => m.isCaught || m.isShiny)
                  .length;
              final allCaught = caughtCount == item.memberships.length &&
                  item.memberships.isNotEmpty;
              final numLabel = '#${item.pokemon.id.toString().padLeft(3, '0')}';

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                elevation: 0,
                color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.center,
                            child: UniversalPokeImage(
                              imageUrl:
                                  'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/${item.pokemon.id}.png',
                              width: 40,
                              height: 40,
                              errorIconSize: 20,
                              placeholder: (_, _) => Center(
                                child: Text(
                                  numLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              errorWidget: Center(
                                child: Text(
                                  numLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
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
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cs.surfaceContainerHigh,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        numLabel,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: allCaught
                                            ? sem.caught.withValues(alpha: 0.2)
                                            : cs.surfaceContainerHigh,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '$caughtCount/${item.memberships.length}',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: allCaught
                                              ? sem.caught
                                              : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  t.home_search_in_dexes_count(
                                    count: item.memberships.length,
                                  ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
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
                              isAlpha: m.isAlpha,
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
              );
            },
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
  final bool isAlpha;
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
    required this.isAlpha,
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
      child: Tooltip(
        message: t.cross_dex_switch_tooltip(dex: dexTitle),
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
                if (isAlpha) ...[
                  const SizedBox(width: 4),
                  Container(
                    key: Key('global_search_alpha_${pokemonId}_$dexId'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: cs.tertiaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'α',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: cs.onTertiaryContainer,
                        height: 1.0,
                      ),
                    ),
                  ),
                ],
                if (isLinked) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.link, size: 13, color: cs.primary),
                ],
                const SizedBox(width: 4),
                Tooltip(
                  message: t.cross_dex_quick_toggle_tooltip(dex: dexTitle),
                  child: InkResponse(
                    key: Key('global_search_toggle_${pokemonId}_$dexId'),
                    radius: 16,
                    onTap: onQuickToggle,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(statusIcon, size: 18, color: iconColor),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
