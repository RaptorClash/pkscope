import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../models/pokemon.dart';
import '../../../../models/user_dex.dart';
import '../../../../providers/dex_provider.dart';
import '../../../../services/desktop_tracker/evolution_chain_helper.dart';
import '../../../../services/scanner_core/models/scanner_event.dart';
import '../../../../services/scanner_core/models/scanner_event_presentation.dart';
import '../../../../services/scanner_core/models/scanner_form_sprite_helper.dart';
import '../../../../services/scanner_core/models/scanner_settings.dart';
import '../../../../services/scanner_core/scanner_pokemon_navigation_helper.dart';
import '../../../../utils/dex_logic_helper.dart';
import '../../../../widgets/universal_poke_image.dart';
import '../../../desktop_tracker/controllers/desktop_tracker_dex_controller.dart';
/// Tab 1: Active target Pokédex, Live-Fokus cards, evolution chain check, and buddy ignore filter.
class MobileFocusDexTab extends StatelessWidget {
  final UserDex? activeDex;
  final List<ScannerEvent> activeFocusEvents;
  final ScannerEvent? latestEvent;
  final EvolutionCheckStatus? evolutionStatus;
  final Map<int, Pokemon> pokemonById;
  final List<int> ignoredPokemonIds;
  final bool Function(int pokemonId) isPokemonCaught;
  final bool Function(ScannerEvent event)? isEventCaught;
  final VoidCallback onSelectDex;
  final VoidCallback onOpenStarterFilterInfo;
  final ValueChanged<int> onUnignorePokemon;
  final void Function(int pokemonId, {String? displayName}) onIgnorePokemon;
  final void Function(int pokemonId, {bool isShiny, bool isAlpha}) onMarkCaught;
  final Future<void> Function(ScannerEvent event)? onMarkEventCaught;
  final void Function(int pokemonId)? onUnmarkCaught;
  final Future<void> Function(ScannerEvent event)? onUnmarkEventCaught;
  final Future<void> Function(
    ScannerEvent event,
    String? newFormName,
    int? newImageId,
  )? onSelectForm;
  final ValueChanged<ScannerEvent>? onOpenPokemonInfo;
  final Widget? routeTrackerCard;

  const MobileFocusDexTab({
    super.key,
    required this.activeDex,
    required this.activeFocusEvents,
    required this.latestEvent,
    required this.evolutionStatus,
    required this.pokemonById,
    required this.ignoredPokemonIds,
    required this.isPokemonCaught,
    this.isEventCaught,
    required this.onSelectDex,
    required this.onOpenStarterFilterInfo,
    required this.onUnignorePokemon,
    required this.onIgnorePokemon,
    required this.onMarkCaught,
    this.onMarkEventCaught,
    this.onUnmarkCaught,
    this.onUnmarkEventCaught,
    this.onSelectForm,
    this.onOpenPokemonInfo,
    this.routeTrackerCard,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dex = activeDex;
    TrackerDexProgress? stats;
    if (dex != null) {
      try {
        stats = context.read<DexProvider>().getDexProgress(dex);
      } catch (_) {
        stats = DexLogicHelper.computeDexProgress(dex);
      }
    }
    final focusEvent =
        activeFocusEvents.isNotEmpty ? activeFocusEvents.first : latestEvent;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _buildTargetDexCard(context, dex, stats, theme),
        const SizedBox(height: 10),
        if (activeFocusEvents.length > 1)
          _buildMultiFocusGrid(context, activeFocusEvents, theme)
        else
          _buildLiveFocusCard(context, focusEvent, theme),
        if (routeTrackerCard != null) ...[
          const SizedBox(height: 10),
          routeTrackerCard!,
        ],
        if (ignoredPokemonIds.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildIgnoredSection(theme),
        ],
      ],
    );
  }

  Widget _buildMultiFocusGrid(
    BuildContext context,
    List<ScannerEvent> events,
    ThemeData theme,
  ) {
    return LayoutBuilder(
      key: const Key('mobile_multi_focus_grid'),
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 340;
        final itemWidth =
            twoCols ? (constraints.maxWidth - 8) / 2 : constraints.maxWidth;
        final seenSlotCounts = <int, int>{};
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: events
              .map(
                (ev) {
                  final slotId = ev.instanceIndex ?? 1;
                  final occ = seenSlotCounts[slotId] ?? 0;
                  seenSlotCounts[slotId] = occ + 1;
                  final dupSuffix = occ == 0 ? '' : '_dup_$occ';
                  return SizedBox(
                    width: itemWidth,
                    child: _buildLiveFocusCard(
                      context,
                      ev,
                      theme,
                      showInstanceBadge: true,
                      compact: twoCols,
                      keySuffix: dupSuffix,
                    ),
                  );
                },
              )
              .toList(growable: false),
        );
      },
    );
  }

  Widget _buildTargetDexCard(
    BuildContext context,
    UserDex? dex,
    TrackerDexProgress? stats,
    ThemeData theme,
  ) {
    final colors = theme.colorScheme;
    return Card(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        key: const Key('btn_mobile_select_dex'),
        borderRadius: BorderRadius.circular(14),
        onTap: onSelectDex,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book, size: 18, color: Color(0xFFEF5350)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      dex?.title ?? t.scanner_mob_no_target_dex,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onSelectDex,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      t.scanner_mob_switch,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
              if (stats != null) ...[
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: stats.percent.clamp(0.0, 1.0),
                  borderRadius: BorderRadius.circular(6),
                  minHeight: 6,
                ),
                const SizedBox(height: 4),
                Text(
                  t.scanner_mob_dex_progress
                      .replaceAll('{caught}', '${stats.caughtCount}')
                      .replaceAll('{total}', '${stats.totalCount}')
                      .replaceAll(
                        '{pct}',
                        (stats.percent * 100).toStringAsFixed(1),
                      ),
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveFocusCard(
    BuildContext context,
    ScannerEvent? ev,
    ThemeData theme, {
    bool showInstanceBadge = false,
    bool compact = false,
    String keySuffix = '',
  }) {
    final colors = theme.colorScheme;
    if (ev == null) {
      return Card(
        elevation: 0,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.center_focus_weak, color: colors.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t.scanner_mob_no_focus_pokemon,
                  style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final pid = ev.pokemonId;
    final poke = pid != null ? pokemonById[pid] : null;
    final lang = LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';
    final formLabel = ScannerFormSpriteHelper.resolveFormDisplayLabel(
      ev,
      languageCode: lang,
    );
    final formOpts = poke != null
        ? ScannerFormSpriteHelper.availableFormsFor(
            poke,
            languageCode: lang,
            isShiny: ev.isShiny,
          )
        : const <ScannerFormOption>[];
    final spriteUrl = pid != null && pid > 0
        ? ScannerFormSpriteHelper.resolveImageUrl(ev, poke)
        : '';
    final progress = (activeDex != null && pid != null)
        ? DesktopTrackerDexController.evaluateEventCaughtProgress(
            activeDex,
            poke,
            ev,
          )
        : null;
    final caught = pid != null &&
        (isEventCaught != null
            ? isEventCaught!(ev)
            : (progress?.isCaught ?? isPokemonCaught(pid)));
    final evo = compact ? null : evolutionStatus;
    final slotColor = ev.instanceColorHex != null
        ? Color(ev.instanceColorHex!)
        : (ev.instanceIndex != null
            ? Color(
                MultiInstanceGridHelper.colorForIndex(
                  ev.instanceIndex! > 0 ? ev.instanceIndex! - 1 : 0,
                ),
              )
            : colors.primary);

    final canOpenInfo = onOpenPokemonInfo != null && pid != null && pid > 0;
    return Opacity(
      opacity: ev.isInactive ? 0.45 : 1.0,
      child: Card(
        key: showInstanceBadge
            ? Key('mobile_live_focus_card_${ev.instanceIndex ?? 1}$keySuffix')
            : const Key('mobile_live_focus_card'),
        elevation: 0,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: ev.isShiny
                ? const Color(0xFFFBC02D)
                : (caught ? Colors.green : slotColor.withValues(alpha: 0.7)),
            width: ev.isShiny ? 1.8 : 1.2,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(compact ? 10 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showInstanceBadge) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: slotColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    t.scanner_multi_instance_title.replaceAll(
                      '{label}',
                      '#${ev.instanceIndex ?? 1}',
                    ),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: slotColor,
                    ),
                  ),
                ),
              ],
              Material(
                color: Colors.transparent,
                child: Tooltip(
                  message: canOpenInfo
                      ? ScannerPokemonNavigationHelper.resolveOpenInfoTooltip(
                          context,
                        )
                      : '',
                  child: InkWell(
                    key: showInstanceBadge
                        ? Key(
                            'btn_mobile_focus_info_${ev.instanceIndex ?? 1}$keySuffix',
                          )
                        : const Key('btn_mobile_focus_info'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: canOpenInfo ? () => onOpenPokemonInfo!(ev) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 2,
                      ),
                      child: Row(
                        children: [
                          if (spriteUrl.isNotEmpty) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: compact ? 34 : 42,
                                height: compact ? 34 : 42,
                                color: colors.surfaceContainerHighest,
                                child: UniversalPokeImage(
                                  imageUrl: spriteUrl,
                                  fit: BoxFit.contain,
                                  errorIconSize: 18,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (ev.isShiny)
                            const Padding(
                              padding: EdgeInsets.only(right: 4),
                              child: Text('✨', style: TextStyle(fontSize: 16)),
                            ),
                          if (ev.isAlpha)
                            const Padding(
                              padding: EdgeInsets.only(right: 4),
                              child: Text('🔥', style: TextStyle(fontSize: 15)),
                            ),
                          Expanded(
                            child: Text(
                              '${ev.matchedName}${pid != null ? ' (#$pid)' : ''}',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: compact ? 13 : 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: (caught ? Colors.green : Colors.orange)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              caught
                                  ? t.scanner_caught_badge_short
                                  : t.scanner_mob_missing,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: caught ? Colors.green : Colors.orange,
                              ),
                            ),
                          ),
                          if (canOpenInfo) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right,
                              size: compact ? 16 : 18,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ScannerEventPresentation.badge(
                    ev.type,
                    showIcon: true,
                    fontSize: 9.5,
                  ),
                  if (formOpts.length > 1)
                    PopupMenuButton<ScannerFormOption>(
                      key: showInstanceBadge
                          ? Key(
                              'btn_mobile_focus_form_switcher_${ev.instanceIndex ?? 1}$keySuffix',
                            )
                          : const Key('btn_mobile_focus_form_switcher'),
                      enabled: onSelectForm != null,
                      padding: EdgeInsets.zero,
                      onSelected: (opt) =>
                          onSelectForm?.call(ev, opt.formName, opt.imageId),
                      itemBuilder: (_) => formOpts
                          .map(
                            (opt) => PopupMenuItem<ScannerFormOption>(
                              value: opt,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: UniversalPokeImage(
                                      imageUrl: opt.previewImageUrl,
                                      width: 22,
                                      height: 22,
                                      fit: BoxFit.contain,
                                      errorIconSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      opt.label,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.purpleAccent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.purpleAccent.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              formLabel.isNotEmpty
                                  ? formLabel
                                  : t.scanner_form_default,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Colors.purpleAccent,
                              ),
                            ),
                            const Icon(
                              Icons.arrow_drop_down,
                              size: 14,
                              color: Colors.purpleAccent,
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (formLabel.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.purpleAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        formLabel,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.purpleAccent,
                        ),
                      ),
                    ),
                  if (progress != null && progress.isPartiallyCaught)
                    Container(
                      key: showInstanceBadge
                          ? Key(
                              'mobile_focus_partial_badge_${ev.instanceIndex ?? 1}$keySuffix',
                            )
                          : const Key('mobile_focus_partial_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        t.scanner_focus_partial_forms
                            .replaceAll('{caught}', '${progress.caughtCount}')
                            .replaceAll('{total}', '${progress.totalCount}'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange,
                        ),
                      ),
                    ),
                ],
              ),
              if (evo != null && evo.hasEvolutions) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (evo.hasMissingEvolutions ? Colors.amber : Colors.green)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    evo.summaryLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: evo.hasMissingEvolutions
                          ? Colors.amber.shade700
                          : Colors.green,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (pid != null)
                    (caught &&
                            (onUnmarkEventCaught != null ||
                                onUnmarkCaught != null))
                        ? OutlinedButton.icon(
                            key: showInstanceBadge
                                ? Key(
                                    'btn_mobile_focus_unmark_caught_${ev.instanceIndex ?? 1}$keySuffix',
                                  )
                                : const Key('btn_mobile_focus_unmark_caught'),
                            onPressed: () {
                              if (onUnmarkEventCaught != null) {
                                onUnmarkEventCaught!(ev);
                              } else {
                                onUnmarkCaught!(pid);
                              }
                            },
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              size: 16,
                            ),
                            label: Text(
                              t.scanner_mob_remove_from_dex,
                              style: const TextStyle(fontSize: 12),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              side: BorderSide(
                                color: Colors.redAccent.withValues(alpha: 0.55),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                        : ElevatedButton.icon(
                            key: showInstanceBadge
                                ? Key(
                                    'btn_mobile_focus_mark_caught_${ev.instanceIndex ?? 1}$keySuffix',
                                  )
                                : const Key('btn_mobile_focus_mark_caught'),
                            onPressed: () {
                              if (onMarkEventCaught != null) {
                                onMarkEventCaught!(ev);
                              } else {
                                onMarkCaught(
                                  pid,
                                  isShiny: ev.isShiny,
                                  isAlpha: ev.isAlpha,
                                );
                              }
                            },
                            icon: Icon(
                              caught ? Icons.check_circle : Icons.catching_pokemon,
                              size: 16,
                            ),
                            label: Text(
                              caught
                                  ? t.scanner_mob_mark_again
                                  : t.scanner_mob_mark_in_dex,
                              style: const TextStyle(fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                  if (pid != null && !compact)
                    OutlinedButton.icon(
                      onPressed: () =>
                          onIgnorePokemon(pid, displayName: ev.matchedName),
                      icon: const Icon(Icons.visibility_off_outlined, size: 15),
                      label: Text(
                        t.scanner_mob_ignore_starter,
                        style: const TextStyle(fontSize: 11),
                      ),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIgnoredSection(ThemeData theme) {
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, size: 14, color: Colors.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t.scanner_mob_ignored_starters,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.help_outline, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed: onOpenStarterFilterInfo,
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: ignoredPokemonIds.map((id) {
              final name = pokemonById[id]?.nameDe ?? '#$id';
              return InputChip(
                label: Text('$name (#$id)', style: const TextStyle(fontSize: 11)),
                onDeleted: () => onUnignorePokemon(id),
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// Grouped camera hardware state for [MobileZonesCameraTab].
