import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../services/desktop_tracker/evolution_chain_helper.dart';
import '../../../services/mobile_scanner/camera_scan_region.dart';
import '../../../services/scanner_core/models/scanner_event.dart';
import '../../../services/scanner_core/models/scanner_form_sprite_helper.dart';
import '../../../services/scanner_core/models/scanner_settings.dart';
import '../../../utils/dex_logic_helper.dart';

Translations _resolveTranslations(BuildContext context) {
  try {
    return Translations.of(context);
  } catch (_) {
    return t;
  }
}

/// Horizontal brush selector bar shown when drawing custom scan/focus/multi-instance rectangles.
class MobileDrawBrushBar extends StatelessWidget {
  final CameraBrushTarget activeBrushTarget;
  final List<int> multiSlotIds;
  final bool isEditingRegions;
  final ValueChanged<CameraBrushTarget> onSelectBrushTarget;
  final VoidCallback onAddMultiSlot;
  final ValueChanged<bool> onEditingChanged;
  final VoidCallback? onOpenTemplates;
  final int templateCount;

  const MobileDrawBrushBar({
    super.key,
    required this.activeBrushTarget,
    required this.multiSlotIds,
    required this.isEditingRegions,
    required this.onSelectBrushTarget,
    required this.onAddMultiSlot,
    required this.onEditingChanged,
    this.onOpenTemplates,
    this.templateCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('mobile_draw_brush_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (onOpenTemplates != null) ...[
              ActionChip(
                key: const Key('chip_mobile_templates'),
                avatar: const Icon(Icons.layers_outlined, size: 14),
                label: Text(
                  _resolveTranslations(context)
                      .scanner_tpl_chip_label
                      .replaceAll('{count}', '$templateCount'),
                  style: const TextStyle(fontSize: 10),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: onOpenTemplates,
              ),
              const SizedBox(width: 4),
            ],
            ChoiceChip(
              label: const Text('Zone A', style: TextStyle(fontSize: 10)),
              selected: activeBrushTarget == CameraBrushTarget.zoneA(),
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onSelectBrushTarget(CameraBrushTarget.zoneA()),
            ),
            const SizedBox(width: 4),
            ChoiceChip(
              label: const Text('Zone B (Fokus)', style: TextStyle(fontSize: 10)),
              selected: activeBrushTarget == CameraBrushTarget.zoneB(),
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onSelectBrushTarget(CameraBrushTarget.zoneB()),
            ),
            for (final slotId in multiSlotIds) ...[
              const SizedBox(width: 4),
              ChoiceChip(
                label: Text('#$slotId Scan', style: const TextStyle(fontSize: 10)),
                selected:
                    activeBrushTarget == CameraBrushTarget.multiScan(slotId),
                visualDensity: VisualDensity.compact,
                onSelected: (_) =>
                    onSelectBrushTarget(CameraBrushTarget.multiScan(slotId)),
              ),
              const SizedBox(width: 4),
              ChoiceChip(
                label: Text('#$slotId Fokus', style: const TextStyle(fontSize: 10)),
                selected:
                    activeBrushTarget == CameraBrushTarget.multiFocus(slotId),
                visualDensity: VisualDensity.compact,
                onSelected: (_) =>
                    onSelectBrushTarget(CameraBrushTarget.multiFocus(slotId)),
              ),
            ],
            const SizedBox(width: 4),
            ActionChip(
              avatar: const Icon(Icons.add, size: 14),
              label: Text(
                t.scanner_mob_instance_btn,
                style: const TextStyle(fontSize: 10),
              ),
              visualDensity: VisualDensity.compact,
              onPressed: onAddMultiSlot,
            ),
            const SizedBox(width: 6),
            FilterChip(
              label: Text(
                isEditingRegions
                    ? t.scanner_mob_editing
                    : t.scanner_mob_locked,
                style: const TextStyle(fontSize: 10),
              ),
              selected: isEditingRegions,
              visualDensity: VisualDensity.compact,
              onSelected: onEditingChanged,
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating compact status pill displayed at the bottom of the fullscreen camera feed.
class MobileCompactFocusPill extends StatelessWidget {
  final ScannerEvent event;
  final bool isCaught;
  final EvolutionCheckStatus? evolutionStatus;
  final VoidCallback? onMarkCaught;
  final VoidCallback? onUnmarkCaught;
  final Pokemon? pokemon;
  final Future<void> Function(
    ScannerEvent event,
    String? newFormName,
    int? newImageId,
  )? onSelectForm;

  const MobileCompactFocusPill({
    super.key,
    required this.event,
    required this.isCaught,
    required this.evolutionStatus,
    this.onMarkCaught,
    this.onUnmarkCaught,
    this.pokemon,
    this.onSelectForm,
  });

  @override
  Widget build(BuildContext context) {
    final pid = event.pokemonId;
    final lang = LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';
    final formLabel = ScannerFormSpriteHelper.resolveFormDisplayLabel(
      event,
      languageCode: lang,
    );
    final formOpts = pokemon != null
        ? ScannerFormSpriteHelper.availableFormsFor(
            pokemon,
            languageCode: lang,
            isShiny: event.isShiny,
          )
        : const <ScannerFormOption>[];
    final spriteUrl = pid != null && pid > 0
        ? ScannerFormSpriteHelper.resolveImageUrl(event, pokemon)
        : '';

    return Material(
      color: Colors.black.withValues(alpha: 0.78),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            if (spriteUrl.isNotEmpty) ...[
              SizedBox(
                width: 30,
                height: 30,
                child: Image.network(
                  spriteUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.catching_pokemon,
                    size: 18,
                    color: Colors.white54,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${event.isShiny ? '✨ ' : ''}${event.isAlpha ? '🔥 ' : ''}${event.matchedName}${pid != null ? ' (#$pid)' : ''}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (formOpts.length > 1) ...[
                        const SizedBox(width: 6),
                        PopupMenuButton<ScannerFormOption>(
                          key: const Key('btn_mobile_pill_form_switcher'),
                          enabled: onSelectForm != null,
                          padding: EdgeInsets.zero,
                          onSelected: (opt) => onSelectForm?.call(
                            event,
                            opt.formName,
                            opt.imageId,
                          ),
                          itemBuilder: (_) => formOpts
                              .map(
                                (opt) => PopupMenuItem<ScannerFormOption>(
                                  value: opt,
                                  child: Text(
                                    opt.label,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.purpleAccent.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formLabel.isNotEmpty
                                      ? formLabel
                                      : t.scanner_form_default,
                                  style: const TextStyle(
                                    color: Colors.purpleAccent,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_drop_down,
                                  size: 13,
                                  color: Colors.purpleAccent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ] else if (formLabel.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Text(
                          formLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.purpleAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (evolutionStatus != null && evolutionStatus!.hasEvolutions)
                    Text(
                      evolutionStatus!.summaryLabel,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
            if (pid != null && isCaught && onUnmarkCaught != null)
              TextButton(
                key: const Key('btn_mobile_pill_unmark_caught'),
                onPressed: onUnmarkCaught,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: Colors.redAccent,
                ),
                child: Text(
                  t.scanner_dock_remove_caught,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else if (pid != null && onMarkCaught != null)
              TextButton(
                onPressed: onMarkCaught,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor:
                      isCaught ? Colors.greenAccent : Colors.cyanAccent,
                ),
                child: Text(
                  isCaught
                      ? t.scanner_caught_badge_short
                      : t.scanner_dock_add_caught,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Collapsible fullscreen bottom bar / expanded tabbed drawer for focus, zones, and feed.
class MobileFullscreenBottomPanel extends StatelessWidget {
  final GlobalKey tutorialKey;
  final bool isExpanded;
  final int eventCount;
  final UserDex? activeDex;
  final double maxHeight;
  final ValueChanged<bool> onExpandedChanged;
  final Widget Function(Widget headerAction) buildTabbedPanel;
  final ScannerDexFilterMode dexFilterMode;
  final int? allowedPokemonCount;

  const MobileFullscreenBottomPanel({
    super.key,
    required this.tutorialKey,
    required this.isExpanded,
    required this.eventCount,
    required this.activeDex,
    required this.maxHeight,
    required this.onExpandedChanged,
    required this.buildTabbedPanel,
    this.dexFilterMode = ScannerDexFilterMode.targetDexOnly,
    this.allowedPokemonCount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (!isExpanded) {
      return KeyedSubtree(
        key: tutorialKey,
        child: InkWell(
          onTap: () => onExpandedChanged(true),
          child: Container(
            key: const Key('mobile_collapsed_bottom_bar'),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.keyboard_arrow_up, color: colors.primary, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t.scanner_mob_drawer_header
                        .replaceAll('{count}', '$eventCount'),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onSurface, fontSize: 12),
                  ),
                ),
                if (_buildFilterBadge(context) case final badge?) ...[
                  const SizedBox(width: 6),
                  Flexible(child: badge),
                ],
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    activeDex?.title ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return KeyedSubtree(
      key: tutorialKey,
      child: SizedBox(
        height: maxHeight,
        child: buildTabbedPanel(
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down, size: 18),
            visualDensity: VisualDensity.compact,
            onPressed: () => onExpandedChanged(false),
          ),
        ),
      ),
    );
  }

  Widget? _buildFilterBadge(BuildContext context) {
    final tr = _resolveTranslations(context);
    final colors = Theme.of(context).colorScheme;
    final String label;
    final Color color;
    if (dexFilterMode == ScannerDexFilterMode.off) {
      label = tr.scanner_dex_filter_badge_off;
      color = colors.onSurfaceVariant;
    } else if (dexFilterMode == ScannerDexFilterMode.upToTargetGeneration &&
        allowedPokemonCount != null &&
        activeDex != null) {
      final maxGen = DexLogicHelper.getMaxGenForDex(activeDex!.region);
      label = tr.scanner_dex_filter_badge_gen.replaceAll('{gen}', '$maxGen');
      color = Colors.amber.shade700;
    } else if (dexFilterMode == ScannerDexFilterMode.targetDexOnly &&
        allowedPokemonCount != null) {
      label = tr.scanner_dex_filter_badge_dex
          .replaceAll('{count}', '$allowedPokemonCount');
      color = Colors.teal;
    } else {
      return null;
    }

    return Container(
      key: const Key('badge_mobile_dex_filter'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
