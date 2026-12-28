import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart' show ShinyTargetOddsHelper;
import 'package:provider/provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/shiny_hunt.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/shiny_hunt_provider.dart';
import '../../../services/shiny_auto_counter/shiny_auto_counter_config.dart';
import '../../../services/shiny_auto_counter/shiny_auto_counter_service.dart';
import '../../../services/shiny_auto_counter/shiny_slot_state_machine.dart';
import '../../../utils/shiny_hunt_odds_helper.dart';
import '../../../utils/shiny_hunt_sprite_helper.dart';
import '../../../widgets/shiny_hunt_sprite.dart';
import 'dialogs/create_edit_hunt_dialog.dart';
import 'dialogs/record_phase_dialog.dart';
import 'dialogs/shiny_auto_counter_setup_sheet.dart';
import 'dialogs/shiny_catch_dialog.dart';
import 'controllers/multi_hunt_dashboard_tutorial_controller.dart';
import 'shiny_hunt_counter_screen.dart';
import 'widgets/shiny_auto_counter_bar.dart';

/// Responsive multi-hunt dashboard showing active shiny hunts side-by-side
/// with full manual controls, per-hunt auto-counter rules, direct hunt creation,
/// and an optional toggle to view/resume paused hunts.
class MultiHuntDashboardScreen extends StatefulWidget {
  final ShinyAutoCounterService? autoCounterService;

  const MultiHuntDashboardScreen({
    super.key,
    this.autoCounterService,
  });

  @override
  State<MultiHuntDashboardScreen> createState() =>
      _MultiHuntDashboardScreenState();
}

class _MultiHuntDashboardScreenState extends State<MultiHuntDashboardScreen> {
  bool _showPaused = false;
  final MultiHuntDashboardTutorialController _tutorialController =
      MultiHuntDashboardTutorialController();

  ShinyAutoCounterService get _service =>
      widget.autoCounterService ?? ShinyAutoCounterService.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_service.ensureSettingsLoaded());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
      final active = huntProvider.activeHunts;
      final paused = huntProvider.pausedHunts;
      _tutorialController.showIfNeeded(
        context: context,
        isMounted: mounted,
        hasActiveHunts: active.isNotEmpty,
        hasPausedHunts: paused.isNotEmpty,
        hasVisibleCard: active.isNotEmpty || (_showPaused && paused.isNotEmpty),
      );
    });
  }

  void _openCreateHuntDialog() {
    showDialog<ShinyHunt?>(
      context: context,
      builder: (_) => const CreateEditHuntDialog(),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('multi_hunt_help_dialog'),
        title: Text(t.multi_hunt_help_title),
        content: SingleChildScrollView(
          child: Text(
            t.multi_hunt_help_body,
            style: const TextStyle(fontSize: 13, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final huntProvider = Provider.of<ShinyHuntProvider>(context);
    final activeHunts = huntProvider.activeHunts;
    final pausedHunts = huntProvider.pausedHunts;
    final hasAnyVisible =
        activeHunts.isNotEmpty || (_showPaused && pausedHunts.isNotEmpty);

    String? resolveHuntName(String id) {
      final h = huntProvider.getHuntById(id);
      if (h == null) return null;
      return h.title.isNotEmpty ? h.title : h.pokemonName;
    }

    final isCompactAppBar = MediaQuery.sizeOf(context).width < 600;
    ShinyHunt resolveSetupTargetHunt() {
      final defId = _service.defaultHuntId;
      if (defId != null) {
        final match = huntProvider.getHuntById(defId);
        if (match != null && !match.isCompleted && !match.isPaused) {
          return match;
        }
      }
      return activeHunts.first;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.multi_hunt_dashboard_title),
        actions: [
          if (pausedHunts.isNotEmpty)
            KeyedSubtree(
              key: _tutorialController.pausedToggleBtnKey,
              child: isCompactAppBar
                  ? IconButton(
                      key: const Key('multi_hunt_toggle_paused_btn'),
                      tooltip: _showPaused
                          ? t.multi_hunt_hide_paused
                          : t.multi_hunt_show_paused.replaceAll(
                              '{count}',
                              pausedHunts.length.toString(),
                            ),
                      icon: Badge.count(
                        count: pausedHunts.length,
                        child: Icon(
                          _showPaused
                              ? Icons.visibility_off
                              : Icons.pause_circle_outline,
                        ),
                      ),
                      onPressed: () => setState(() => _showPaused = !_showPaused),
                    )
                  : TextButton.icon(
                      key: const Key('multi_hunt_toggle_paused_btn'),
                      icon: Icon(
                        _showPaused
                            ? Icons.visibility_off
                            : Icons.pause_circle_outline,
                        size: 18,
                      ),
                      label: Text(
                        _showPaused
                            ? t.multi_hunt_hide_paused
                            : t.multi_hunt_show_paused.replaceAll(
                                '{count}',
                                pausedHunts.length.toString(),
                              ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => setState(() => _showPaused = !_showPaused),
                    ),
            ),
          KeyedSubtree(
            key: _tutorialController.helpBtnKey,
            child: IconButton(
              key: const Key('multi_hunt_help_btn'),
              icon: const Icon(Icons.help_outline_rounded),
              tooltip: t.multi_hunt_help_tooltip,
              onPressed: () => _showHelpDialog(context),
            ),
          ),
          KeyedSubtree(
            key: _tutorialController.addHuntBtnKey,
            child: IconButton(
              key: const Key('multi_hunt_add_hunt_btn'),
              icon: const Icon(Icons.add_circle_outline),
              tooltip: t.multi_hunt_add_hunt,
              onPressed: _openCreateHuntDialog,
            ),
          ),
          if (activeHunts.isNotEmpty)
            KeyedSubtree(
              key: _tutorialController.autoSetupBtnKey,
              child: IconButton(
                key: const Key('multi_hunt_setup_btn'),
                icon: const Icon(Icons.center_focus_strong),
                tooltip: t.shiny_auto_btn_tooltip,
                onPressed: () => ShinyAutoCounterSetupSheet.show(
                  context,
                  hunt: resolveSetupTargetHunt(),
                  service: _service,
                  preserveDefaultHuntId: true,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ShinyAutoCounterBar(
              service: _service,
              compact: true,
              resolveHuntName: resolveHuntName,
              onOpenSetup: activeHunts.isNotEmpty
                  ? () => ShinyAutoCounterSetupSheet.show(
                        context,
                        hunt: resolveSetupTargetHunt(),
                        service: _service,
                        preserveDefaultHuntId: true,
                      )
                  : null,
              onMarkShinyCaught: (huntId, slotId) async {
                final target = huntProvider.getHuntById(huntId);
                if (target == null) return;
                final caught = await showDialog<bool>(
                  context: context,
                  builder: (_) => ShinyCatchDialog(hunt: target),
                );
                if (caught == true) {
                  _service.resumeShinyPausedSlot(slotId);
                }
              },
            ),
            Expanded(
              child: !hasAnyVisible
                  ? Center(
                      key: const Key('multi_hunt_empty_state'),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.grid_view_rounded,
                              size: 52,
                              color: Colors.grey,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              t.multi_hunt_empty_title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              t.multi_hunt_empty_desc,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.icon(
                                  icon: const Icon(Icons.add),
                                  label: Text(t.multi_hunt_add_hunt),
                                  onPressed: _openCreateHuntDialog,
                                ),
                                if (pausedHunts.isNotEmpty)
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.pause_circle_outline),
                                    label: Text(
                                      t.multi_hunt_show_paused.replaceAll(
                                        '{count}',
                                        pausedHunts.length.toString(),
                                      ),
                                    ),
                                    onPressed: () =>
                                        setState(() => _showPaused = true),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final cols = w >= 1100 ? 3 : (w >= 650 ? 2 : 1);
                        const spacing = 12.0;
                        final cardWidth =
                            ((w - 24 - (cols - 1) * spacing) / cols)
                                .clamp(0.0, double.infinity);

                        return SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (activeHunts.isNotEmpty)
                                Wrap(
                                  spacing: spacing,
                                  runSpacing: spacing,
                                  children: [
                                    for (int i = 0; i < activeHunts.length; i++)
                                      SizedBox(
                                        width: cardWidth,
                                        child: _MultiHuntCard(
                                          hunt: activeHunts[i],
                                          huntProvider: huntProvider,
                                          service: _service,
                                          counterKey: i == 0
                                              ? _tutorialController
                                                  .firstCardCounterKey
                                              : null,
                                          rulesKey: i == 0
                                              ? _tutorialController
                                                  .firstCardRulesKey
                                              : null,
                                          slotsKey: i == 0
                                              ? _tutorialController
                                                  .firstCardSlotsKey
                                              : null,
                                        ),
                                      ),
                                  ],
                                ),
                              if (_showPaused && pausedHunts.isNotEmpty) ...[
                                if (activeHunts.isNotEmpty)
                                  const SizedBox(height: 20),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.pause_circle_outline,
                                        size: 18,
                                        color: Colors.amber,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        t.multi_hunt_paused_section.replaceAll(
                                          '{count}',
                                          pausedHunts.length.toString(),
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Wrap(
                                  spacing: spacing,
                                  runSpacing: spacing,
                                  children: [
                                    for (int i = 0; i < pausedHunts.length; i++)
                                      SizedBox(
                                        width: cardWidth,
                                        child: _MultiHuntCard(
                                          hunt: pausedHunts[i],
                                          huntProvider: huntProvider,
                                          service: _service,
                                          counterKey:
                                              activeHunts.isEmpty && i == 0
                                                  ? _tutorialController
                                                      .firstCardCounterKey
                                                  : null,
                                          rulesKey:
                                              activeHunts.isEmpty && i == 0
                                                  ? _tutorialController
                                                      .firstCardRulesKey
                                                  : null,
                                          slotsKey:
                                              activeHunts.isEmpty && i == 0
                                                  ? _tutorialController
                                                      .firstCardSlotsKey
                                                  : null,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiHuntCard extends StatelessWidget {
  final ShinyHunt hunt;
  final ShinyHuntProvider huntProvider;
  final ShinyAutoCounterService service;
  final GlobalKey? counterKey;
  final GlobalKey? rulesKey;
  final GlobalKey? slotsKey;

  const _MultiHuntCard({
    required this.hunt,
    required this.huntProvider,
    required this.service,
    this.counterKey,
    this.rulesKey,
    this.slotsKey,
  });

  String _slotPhaseLabel(ShinySlotPhase phase) {
    return switch (phase) {
      ShinySlotPhase.armed => t.shiny_auto_slot_armed,
      ShinySlotPhase.counted => t.shiny_auto_slot_counted,
      ShinySlotPhase.rearmPending => t.shiny_auto_slot_rearm,
      ShinySlotPhase.pausedByShiny => t.shiny_auto_slot_shiny,
      ShinySlotPhase.pausedManual => t.shiny_auto_slot_paused,
    };
  }

  String _shortRuleSummary(ShinyAutoCounterSettings rule) {
    final modeText = switch (rule.detectionMode) {
      ShinyHuntDetectionMode.wildEncounter => t.shiny_auto_mode_wild,
      ShinyHuntDetectionMode.softReset => t.shiny_auto_mode_soft_reset,
      ShinyHuntDetectionMode.eggHatch => t.shiny_auto_mode_egg,
      ShinyHuntDetectionMode.screenTransitionOnly =>
        t.shiny_auto_mode_transition,
    };
    final filterText = rule.matchFilter == ShinyMatchFilter.allPokemon
        ? t.shiny_auto_filter_all
        : t.shiny_auto_filter_target;
    return '$modeText · $filterText';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      key: Key('multi_hunt_card_${hunt.id}'),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: hunt.isPaused
              ? Colors.amber.withValues(alpha: 0.45)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Sprite + Name + Rules + Edit + Open Counter
            Row(
              children: [
                Builder(
                  builder: (context) {
                    DexProvider? dp;
                    try {
                      dp = Provider.of<DexProvider>(context, listen: false);
                    } catch (_) {}
                    final poke = dp?.allPokemon
                        .where((p) => p.id == hunt.pokemonId)
                        .firstOrNull;
                    return ShinyHuntSprite(
                      sprites: ShinyHuntSpriteHelper.resolveSprites(
                        pokemonId: hunt.pokemonId,
                        pokemon: poke,
                        targetGender: hunt.targetGender,
                        targetForms: hunt.targetForms,
                        pokemonFormId: hunt.pokemonFormId,
                        isShiny: true,
                      ),
                      size: 44,
                    );
                  },
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hunt.title.isNotEmpty ? hunt.title : hunt.pokemonName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Builder(
                        builder: (context) {
                          int? genderRate;
                          try {
                            final dp = Provider.of<DexProvider>(context, listen: false);
                            genderRate = dp.allPokemon
                                .where((p) => p.id == hunt.pokemonId)
                                .firstOrNull
                                ?.genderRate;
                          } catch (_) {}
                          final hasTargetMod = ShinyTargetOddsHelper.hasActiveTargetModifier(
                            hunt,
                            genderRate: genderRate,
                          );
                          final targetOdds = ShinyHuntOddsHelper.calculateTargetOdds(
                            hunt,
                            genderRate: genderRate,
                          );
                          final oddsText = hasTargetMod
                              ? '1:${targetOdds.round()} (1:${hunt.baseOdds.round()})'
                              : '1:${hunt.baseOdds.round()}';
                          return Text(
                            '${hunt.game} · ${hunt.method} · $oddsText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                KeyedSubtree(
                  key: rulesKey,
                  child: IconButton(
                    key: Key('multi_hunt_rules_${hunt.id}'),
                    visualDensity: VisualDensity.compact,
                    tooltip: t.multi_hunt_edit_rules_tooltip,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    onPressed: () => ShinyAutoCounterSetupSheet.show(
                      context,
                      hunt: hunt,
                      service: service,
                      perHuntOverride: true,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('multi_hunt_edit_${hunt.id}'),
                  visualDensity: VisualDensity.compact,
                  tooltip: t.multi_hunt_edit_hunt_tooltip,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => CreateEditHuntDialog(existingHunt: hunt),
                    );
                  },
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: t.multi_hunt_open_counter,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            ShinyHuntCounterScreen(huntId: hunt.id),
                      ),
                    );
                  },
                ),
              ],
            ),

            // Per-hunt rule badge + Assigned scan slot badges + quick assign menu
            ValueListenableBuilder<ShinyAutoCounterSettings>(
              valueListenable: service.settingsNotifier,
              builder: (context, _, _) {
                final rule = service.settingsForHunt(hunt);
                final isCustomized =
                    service.settings.huntSettingsOverrides.containsKey(hunt.id);
                return ValueListenableBuilder<List<ShinySlotSnapshot>>(
                  valueListenable: service.slotStatesNotifier,
                  builder: (context, slots, _) {
                    final assigned = slots
                        .where((s) => s.assignedHuntId == hunt.id)
                        .toList();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: KeyedSubtree(
                        key: slotsKey,
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => ShinyAutoCounterSetupSheet.show(
                              context,
                              hunt: hunt,
                              service: service,
                              perHuntOverride: true,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isCustomized
                                    ? theme.colorScheme.primary
                                        .withValues(alpha: 0.16)
                                    : theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isCustomized
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                _shortRuleSummary(rule),
                                style: const TextStyle(fontSize: 10.5),
                              ),
                            ),
                          ),
                          ...assigned.map((s) {
                            final color = Color(s.colorHex);
                            final isShiny =
                                s.phase == ShinySlotPhase.pausedByShiny;
                            final isCounted =
                                s.phase == ShinySlotPhase.counted;
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => service.togglePauseSlot(s.slotId),
                              onLongPress: () => service.rearmSlot(s.slotId),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isShiny
                                      ? Colors.amber.withValues(alpha: 0.25)
                                      : color.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isShiny ? Colors.amber : color,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '#${s.slotId} · ${_slotPhaseLabel(s.phase)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: isShiny
                                            ? Colors.amber.shade700
                                            : null,
                                      ),
                                    ),
                                    if (isCounted) ...[
                                      const SizedBox(width: 4),
                                      InkWell(
                                        key: Key(
                                          'multi_hunt_slot_rearm_${hunt.id}_${s.slotId}',
                                        ),
                                        onTap: () =>
                                            service.rearmSlot(s.slotId),
                                        child: Tooltip(
                                          message: t
                                              .shiny_auto_rearm_single_tooltip
                                              .replaceAll(
                                            '{slot}',
                                            s.slotId.toString(),
                                          ),
                                          child: const Icon(
                                            Icons.refresh_rounded,
                                            size: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          }),
                          if (slots.isNotEmpty)
                            PopupMenuButton<int>(
                              key: Key('multi_hunt_slot_assign_${hunt.id}'),
                              tooltip: t.multi_hunt_slot_assign_label,
                              onSelected: (slotId) {
                                final explicit =
                                    service.settings.slotToHuntOverrides[slotId];
                                if (explicit == hunt.id) {
                                  service.assignSlotToHunt(slotId, null);
                                } else {
                                  service.assignSlotToHunt(slotId, hunt.id);
                                }
                              },
                              itemBuilder: (_) => slots.map((s) {
                                final explicitHuntId =
                                    service.settings.slotToHuntOverrides[s.slotId];
                                final isExplicitHere = explicitHuntId == hunt.id;
                                final isDefaultHere = explicitHuntId == null &&
                                    s.assignedHuntId == hunt.id;
                                return PopupMenuItem<int>(
                                  value: s.slotId,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isExplicitHere
                                            ? Icons.check_box
                                            : isDefaultHere
                                                ? Icons.indeterminate_check_box_outlined
                                                : Icons.check_box_outline_blank,
                                        size: 16,
                                        color: Color(s.colorHex),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${t.multi_hunt_slot_number.replaceAll('{slot}', s.slotId.toString())}${isDefaultHere ? t.multi_hunt_slot_default_suffix : ''}',
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                                ),
                                child: Text(
                                  '+ ${t.multi_hunt_slot_assign_label}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                        ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 10),

            // Counter Display
            KeyedSubtree(
              key: counterKey,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      hunt.currentEncounters.toString(),
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    Text(
                      t.multi_hunt_phase_status
                          .replaceAll('{phase}', hunt.phase.toString())
                          .replaceAll(
                            '{status}',
                            hunt.isPaused
                                ? t.shiny_hunt_paused
                                : t.shiny_hunt_status_active,
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: hunt.isPaused ? Colors.amber : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Manual Controls (-1, +1, Pause/Resume)
            Row(
              children: [
                OutlinedButton(
                  key: Key('multi_hunt_dec_${hunt.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => huntProvider.decrement(hunt.id),
                  child: Text('-${hunt.incrementStep}'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: Key('multi_hunt_inc_${hunt.id}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: () => huntProvider.increment(hunt.id),
                    child: Text(
                      '+${hunt.incrementStep}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: Key('multi_hunt_pause_${hunt.id}'),
                  tooltip: hunt.isPaused
                      ? t.shiny_hunt_resume
                      : t.shiny_hunt_pause,
                  icon: Icon(
                    hunt.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                  ),
                  onPressed: () {
                    if (hunt.isPaused) {
                      huntProvider.resumeHunt(hunt.id);
                    } else {
                      huntProvider.pauseHunt(hunt.id);
                    }
                  },
                ),
              ],
            ),

            const SizedBox(height: 6),

            // Phase & Catch quick actions
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: Text(
                    t.shiny_hunt_record_phase_btn,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => RecordPhaseDialog(hunt: hunt),
                    );
                  },
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.amber.shade700,
                  ),
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: Text(
                    t.shiny_hunt_caught_btn,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => ShinyCatchDialog(hunt: hunt),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
