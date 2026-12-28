import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:pkscope_core/pkscope_core.dart' show CrossDexMembership;
import '../../../i18n/strings.g.dart';
import '../../../models/dex_view_models.dart';
import '../../../providers/dex_provider.dart';
import '../../../theme/pkscope_theme_builder.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../utils/notification_helper.dart';
import '../pokemon_info_screen.dart';

/// Compact cross-Dex status bar rendered beneath the status toggles on
/// `PokemonInfoPage`. Hidden automatically when the species only appears in
/// a single user Dex.
class CrossDexStatusBar extends StatelessWidget {
  final DexDisplayEntry entry;
  final String currentDexId;

  const CrossDexStatusBar({
    super.key,
    required this.entry,
    required this.currentDexId,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DexProvider>();
    final List<CrossDexMembership> memberships;
    try {
      memberships = provider.getCrossDexMemberships(
        entry.pokemon,
        uniqueId: entry.uniqueId,
        currentDexId: currentDexId,
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
    if (memberships.length <= 1) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final hasAnyLink = memberships.any((m) => m.isLinked);
    final caughtCount = memberships.where((m) => m.isCaught || m.isShiny).length;
    final allCaught = caughtCount == memberships.length;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${t.cross_dex_status_title} (${memberships.length})',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.onSurfaceVariant,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: allCaught
                      ? sem.caught.withValues(alpha: 0.2)
                      : cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$caughtCount/${memberships.length}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: allCaught ? sem.caught : cs.onSurfaceVariant,
                  ),
                ),
              ),
              if (hasAnyLink)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.link, size: 12, color: cs.onPrimaryContainer),
                      const SizedBox(width: 4),
                      Text(
                        t.cross_dex_auto_sync_active,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onPrimaryContainer,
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
              for (final m in memberships)
                Builder(
                  builder: (context) {
                    final isCurrent = m.dex.id == currentDexId;
                    final String? arrow = m.isBidirectional
                        ? '↔'
                        : m.isLinkedFromCurrent
                            ? '→'
                            : m.isLinkedToCurrent
                                ? '←'
                                : null;
                    final String? arrowTooltip = m.isBidirectional
                        ? t.dex_sync_dir_bidirectional
                        : m.isLinkedFromCurrent
                            ? t.dex_sync_dir_outgoing
                            : m.isLinkedToCurrent
                                ? t.dex_sync_dir_incoming
                                : null;

                    final Color bgColor;
                    final Color borderColor;
                    final IconData statusIcon;
                    final Color iconColor;

                    if (m.isShiny) {
                      bgColor = sem.shiny.withValues(alpha: 0.16);
                      borderColor = isCurrent ? cs.primary : sem.shiny.withValues(alpha: 0.6);
                      statusIcon = Icons.auto_awesome;
                      iconColor = sem.shiny;
                    } else if (m.isCaught) {
                      bgColor = sem.caught.withValues(alpha: 0.16);
                      borderColor = isCurrent ? cs.primary : sem.caught.withValues(alpha: 0.55);
                      statusIcon = Icons.check_circle;
                      iconColor = sem.caught;
                    } else {
                      bgColor = cs.surfaceContainerHigh;
                      borderColor = isCurrent ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6);
                      statusIcon = Icons.radio_button_unchecked;
                      iconColor = cs.onSurfaceVariant;
                    }

                    final chipBody = InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: isCurrent
                          ? null
                          : () {
                              final form = DexLogicHelper.getEntryForm(
                                    entry.pokemon,
                                    m.resolvedUniqueId,
                                  ) ??
                                  entry.form;
                              final targetEntry = DexDisplayEntry(
                                pokemon: entry.pokemon,
                                uniqueId: m.resolvedUniqueId,
                                displaySuffix: '',
                                imageUrl: entry.imageUrl,
                                form: form,
                              );
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => PokemonInfoScreen(
                                    entries: [targetEntry],
                                    initialIndex: 0,
                                    dexId: m.dex.id,
                                  ),
                                ),
                              );
                            },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 160),
                                child: Text(
                                  m.dex.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isCurrent
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            if (m.isAlpha) ...[
                              const SizedBox(width: 4),
                              Container(
                                key: Key('cross_dex_alpha_${m.dex.id}'),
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
                            if (arrow != null && arrowTooltip != null) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message: arrowTooltip,
                                child: Text(
                                  arrow,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            Tooltip(
                              message: t.cross_dex_quick_toggle_tooltip(
                                dex: m.dex.title,
                              ),
                              child: InkResponse(
                                key: Key('cross_dex_toggle_${m.dex.id}'),
                                radius: 16,
                                onTap: () {
                                  if (m.dex.isShinyDex) {
                                    provider.toggleShiny(
                                      m.dex.id,
                                      m.resolvedUniqueId,
                                    );
                                  } else {
                                    provider.togglePokemon(
                                      m.dex.id,
                                      m.resolvedUniqueId,
                                    );
                                  }
                                  final synced =
                                      provider.lastSyncedDexIds.length;
                                  if (synced > 0) {
                                    NotificationHelper.showSuccess(
                                      t.cross_dex_synced_toast(count: synced),
                                    );
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    statusIcon,
                                    size: 18,
                                    color: iconColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );

                    return Material(
                      color: bgColor,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: borderColor,
                          width: isCurrent ? 2 : 1,
                        ),
                      ),
                      child: isCurrent
                          ? chipBody
                          : Tooltip(
                              message: t.cross_dex_switch_tooltip(
                                dex: m.dex.title,
                              ),
                              child: chipBody,
                            ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
