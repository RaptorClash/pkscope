import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:pkscope_core/pkscope_core.dart' show ShinyTargetOddsHelper;
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../models/shiny_hunt.dart';
import '../../models/tutorial_step.dart';
import '../../providers/dex_provider.dart';
import '../../providers/shiny_hunt_provider.dart';
import '../../providers/tutorial_provider.dart';
import '../../utils/shiny_hunt_odds_helper.dart';
import '../../utils/shiny_hunt_sprite_helper.dart';
import '../../utils/dex_logic_helper.dart';
import '../../i18n/strings.g.dart';
import '../../services/shiny_auto_counter/shiny_auto_counter_service.dart';
import '../../widgets/shiny_hunt_sprite.dart';
import '../../widgets/universal_poke_image.dart';
import '../../widgets/tutorial/tutorial_overlay.dart';
import 'dialogs/create_edit_hunt_dialog.dart';
import 'dialogs/record_phase_dialog.dart';
import 'dialogs/shiny_auto_counter_setup_sheet.dart';
import 'dialogs/shiny_catch_dialog.dart';
import 'dialogs/shiny_hunt_timeline_dialog.dart';
import 'multi_hunt_dashboard_screen.dart';
import 'widgets/hunt_odds_card.dart';
import 'widgets/hunt_counter_controls.dart';
import 'widgets/shiny_auto_counter_bar.dart';

class ShinyHuntCounterScreen extends StatefulWidget {
  final String huntId;

  const ShinyHuntCounterScreen({super.key, required this.huntId});

  @override
  State<ShinyHuntCounterScreen> createState() => _ShinyHuntCounterScreenState();
}

class _ShinyHuntCounterScreenState extends State<ShinyHuntCounterScreen> {
  final FocusNode _keyboardFocusNode = FocusNode();
  ShinyHuntProvider? _huntProvider;

  bool _isLockMode = false;
  bool _showShinySprite = true;
  bool _hapticsEnabled = true;
  bool _wakelockEnabled = true;
  int? _customStep;

  final GlobalKey _counterAreaKey = GlobalKey();
  final GlobalKey _buttonsKey = GlobalKey();
  final GlobalKey _phasesActionsKey = GlobalKey();
  final GlobalKey _autoCounterBtnKey = GlobalKey();
  final GlobalKey _dashboardBtnKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
        huntProvider.setActiveCounterHunt(widget.huntId);
        _applyWakelock();
        _showTutorialIfNeeded();
      }
    });
  }

  void _showTutorialIfNeeded() {
    final TutorialProvider tutProvider;
    try {
      tutProvider = Provider.of<TutorialProvider>(context, listen: false);
    } catch (_) {
      return;
    }

    ShinyHuntProvider? huntProvider;
    try {
      huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
    } catch (_) {
      huntProvider = null;
    }
    final hunt = huntProvider?.getHuntById(widget.huntId);
    if (hunt == null || hunt.isCompleted || _isLockMode) return;

    if (!tutProvider.hasSeenFeature('shiny_hunt_counter')) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'shiny_hunt_counter',
          nameKey: 'tutorial_chapter_shiny_hunt_title',
          steps: [
            TutorialStep(
              targetKey: _counterAreaKey,
              titleKey: 'tutorial_shiny_counter_title',
              textKey: 'tutorial_shiny_counter_text',
              rotomMood: RotomMood.explaining,
            ),
            TutorialStep(
              targetKey: _buttonsKey,
              titleKey: 'tutorial_shiny_buttons_title',
              textKey: 'tutorial_shiny_buttons_text',
              rotomMood: RotomMood.thinking,
            ),
            TutorialStep(
              targetKey: _phasesActionsKey,
              titleKey: 'tutorial_shiny_phases_actions_title',
              textKey: 'tutorial_shiny_phases_actions_text',
              rotomMood: RotomMood.happy,
            ),
            TutorialStep(
              targetKey: _autoCounterBtnKey,
              titleKey: 'tutorial_shiny_counter_auto_title',
              textKey: 'tutorial_shiny_counter_auto_text',
              rotomMood: RotomMood.explaining,
            ),
            TutorialStep(
              targetKey: _dashboardBtnKey,
              titleKey: 'tutorial_shiny_counter_dashboard_title',
              textKey: 'tutorial_shiny_counter_dashboard_text',
              rotomMood: RotomMood.happy,
            ),
          ],
        ),
        () {
          tutProvider.markFeatureAsSeen('shiny_hunt_counter');
          tutProvider.markFeatureAsSeen('shiny_hunt_counter_v17_delta');
        },
      );
    } else if (!tutProvider.hasSeenFeature('shiny_hunt_counter_v17_delta')) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'shiny_hunt_counter_v17_delta',
          nameKey: 'tutorial_chapter_shiny_hunt_title',
          steps: [
            TutorialStep(
              targetKey: _autoCounterBtnKey,
              titleKey: 'tutorial_shiny_counter_auto_title',
              textKey: 'tutorial_shiny_counter_auto_text',
              rotomMood: RotomMood.explaining,
            ),
            TutorialStep(
              targetKey: _dashboardBtnKey,
              titleKey: 'tutorial_shiny_counter_dashboard_title',
              textKey: 'tutorial_shiny_counter_dashboard_text',
              rotomMood: RotomMood.happy,
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('shiny_hunt_counter_v17_delta'),
      );
    }
  }

  @override
  void dispose() {
    _keyboardFocusNode.dispose();
    _huntProvider?.clearActiveCounterHunt(widget.huntId);
    _huntProvider?.flushPendingWrites();
    if (_wakelockEnabled) {
      try {
        WakelockPlus.disable();
      } catch (_) {}
    }
    super.dispose();
  }

  void _applyWakelock() async {
    try {
      if (_wakelockEnabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {}
  }

  void _triggerHaptic() {
    if (_hapticsEnabled) {
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
    }
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusedWidget is EditableText) return;

    final huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.arrowUp) {
      huntProvider.increment(widget.huntId);
      _triggerHaptic();
    } else if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.minus) {
      if (!_isLockMode) {
        huntProvider.decrement(widget.huntId);
        _triggerHaptic();
      }
    } else if (key == LogicalKeyboardKey.keyP) {
      if (!_isLockMode) {
        final hunt = huntProvider.getHuntById(widget.huntId);
        if (hunt != null) {
          if (hunt.isActive) {
            huntProvider.pauseHunt(widget.huntId);
          } else if (hunt.isPaused) {
            huntProvider.resumeHunt(widget.huntId);
          }
        }
      }
    }
  }

  double _calculatePacePerHour(int encounters, int totalSeconds) {
    if (totalSeconds < 10 || encounters <= 0) return 0.0;
    return (encounters / totalSeconds) * 3600.0;
  }

  void _showManualCountDialog(ShinyHunt hunt) {
    showDialog(
      context: context,
      builder: (_) => _ManualCountDialog(
        huntId: hunt.id,
        initialCount: hunt.currentEncounters,
      ),
    );
  }

  void _showCustomStepDialog(ShinyHunt hunt) {
    showDialog(
      context: context,
      builder: (_) => _CustomStepDialog(
        huntId: hunt.id,
        initialStep: hunt.incrementStep,
        onStepSaved: (parsed) {
          if (mounted) setState(() => _customStep = parsed);
        },
      ),
    );
  }

  void _showShortcutsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.keyboard, color: Colors.amber),
            const SizedBox(width: 8),
            Text(t.shiny_hunt_shortcuts_title),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.space_bar),
              title: Text(t.shiny_hunt_shortcut_space),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.arrow_downward),
              title: Text(t.shiny_hunt_shortcut_down),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.pause),
              title: Text(t.shiny_hunt_shortcut_pause),
            ),
          ],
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

  void _showFinishDialog(ShinyHunt hunt) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.flag_rounded, color: Colors.amber),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.shiny_hunt_finish_dialog_title,
              ),
            ),
          ],
        ),
        content: Text(
          t.shiny_hunt_finish_dialog_desc,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t.cancel),
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await Provider.of<ShinyHuntProvider>(context, listen: false).completeHunt(hunt.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      t.shiny_hunt_completed_banner,
                    ),
                  ),
                );
              }
            },
            child: Text(t.shiny_hunt_finish_archive_only),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.auto_awesome, size: 16),
            onPressed: () {
              Navigator.of(ctx).pop();
              showDialog(
                context: context,
                builder: (_) => ShinyCatchDialog(hunt: hunt),
              );
            },
            label: Text(t.shiny_hunt_finish_as_caught),
          ),
        ],
      ),
    );
  }

  Widget _buildPhaseHistory(ShinyHunt hunt, bool isDark) {
    if (hunt.phaseHistory.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey.shade900 : Colors.amber.shade50.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade300, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history_toggle_off, size: 16, color: Colors.amber),
              const SizedBox(width: 6),
              Text(
                t.shiny_hunt_phase_history_card_title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const Spacer(),
              Text(
                (hunt.phaseHistory.length == 1
                        ? t.shiny_hunt_phase_count_singular
                        : t.shiny_hunt_phase_count_plural)
                    .replaceAll('{count}', '${hunt.phaseHistory.length}'),
                style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: hunt.phaseHistory.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final phase = hunt.phaseHistory[index];
                final name = phase.caughtPokemonName ?? 'Phase ${phase.phaseNumber}';
                return Chip(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  avatar: phase.caughtPokemonId != null
                      ? UniversalPokeImage(
                          imageUrl: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/${phase.caughtPokemonId}.png',
                          width: 20,
                          height: 20,
                        )
                      : const Icon(Icons.star, size: 14, color: Colors.amber),
                  label: Text(
                    t.shiny_hunt_phase_badge
                        .replaceAll('{phase}', phase.phaseNumber.toString())
                        .replaceAll('{name}', name)
                        .replaceAll('{encounters}', phase.encounters.toString()),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContextChips(ShinyHunt hunt, bool isDark) {
    final effectiveHuntingType = hunt.huntingType ?? ShinyHuntOddsHelper.inferHuntingTypeFromMethod(hunt.method);

    DexProvider? dexProvider;
    try {
      dexProvider = Provider.of<DexProvider>(context, listen: false);
    } catch (_) {}

    String? targetDexTitle;
    int? genderRate;
    if (dexProvider != null) {
      if (hunt.targetDexId != null) {
        targetDexTitle = dexProvider.userDexes.where((d) => d.id == hunt.targetDexId).firstOrNull?.title;
      }
      genderRate = dexProvider.allPokemon.where((p) => p.id == hunt.pokemonId).firstOrNull?.genderRate;
    }
    final hasTargetMod = ShinyTargetOddsHelper.hasActiveTargetModifier(hunt, genderRate: genderRate);
    final targetOdds = ShinyHuntOddsHelper.calculateTargetOdds(hunt, genderRate: genderRate);
    final gProb = genderRate != null
        ? ShinyTargetOddsHelper.genderProbability(
            genderRate,
            hunt.targetGender,
            useCuteCharm: hunt.useCuteCharm,
            generation: hunt.generation,
            huntingType: hunt.huntingType,
          )
        : 1.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Spiel
            Chip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.videogame_asset_outlined, size: 16),
              label: Text(hunt.game, style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 6),
            // Methode
            Chip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.track_changes_outlined, size: 16),
              label: Text(
                hasTargetMod
                    ? '${hunt.method} (1/${targetOdds.round()} · 1/${hunt.baseOdds.toInt()})'
                    : '${hunt.method} (1/${hunt.baseOdds.toInt()})',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(width: 6),
            // Ziel-Geschlecht
            if (hunt.targetGender != null) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  hunt.targetGender == 'female' ? Icons.female_rounded : Icons.male_rounded,
                  size: 16,
                  color: hunt.targetGender == 'female' ? Colors.pinkAccent : Colors.lightBlueAccent,
                ),
                label: Text(
                  '${hunt.targetGender == 'female' ? t.shiny_hunt_gender_female : t.shiny_hunt_gender_male} (${(gProb * 100.0).toStringAsFixed(1)}%)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
            ],
            // Charmebolzen
            if (hunt.useCuteCharm && hunt.targetGender != null) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.favorite_rounded, size: 15, color: Colors.pinkAccent),
                label: Text(
                  t.shiny_hunt_cute_charm_label,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
            ],
            // Sammel-Hunt oder einzelne Ziel-Form
            if (hunt.targetForms.length > 1) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.collections_bookmark_outlined, size: 15, color: Colors.amber),
                label: Text(
                  t.shiny_hunt_collection_badge.replaceAll('{remaining}', '${hunt.targetForms.length}'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
            ] else if (hunt.targetForms.length == 1) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.style_outlined, size: 16, color: Colors.amber),
                label: Text(
                  DexLogicHelper.getFormDisplayName(hunt.targetForms.first),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
            ],
            // Zeiten & Pausen (Timeline)
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.access_time_rounded, size: 16, color: Colors.amber),
              label: Text(
                hunt.pauseHistory.isNotEmpty
                    ? '${t.shiny_hunt_timeline_chip} (${hunt.pauseHistory.length})'
                    : t.shiny_hunt_timeline_chip,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              onPressed: () => ShinyHuntTimelineDialog.show(context, hunt),
            ),
            const SizedBox(width: 6),
            // Jagdart / Herkunft
            if (effectiveHuntingType.isNotEmpty) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(ShinyHuntOddsHelper.getHuntingTypeIcon(effectiveHuntingType), size: 16),
                label: Text(ShinyHuntOddsHelper.getLocalizedHuntingType(effectiveHuntingType), style: const TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 6),
            ],
            // Ziel-Dex
            if (targetDexTitle != null) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.book_outlined, size: 16),
                label: Text(targetDexTitle, style: const TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 6),
            ],
            // Schillerpin
            if (hunt.hasShinyCharm) ...[
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.auto_awesome, size: 16, color: Colors.amber),
                label: Text(
                  t.shiny_hunt_charm_badge,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 6),
            ],
            // Form falls vorhanden (nur wenn keine explizite targetForms-Auswahl aktiv)
            if (hunt.targetForms.isEmpty && hunt.pokemonFormId != null) ...[
              Builder(
                builder: (context) {
                  String label = '${t.shiny_hunt_form_label} #${hunt.pokemonFormId}';
                  if (dexProvider != null && hunt.pokemonFormId! > 0) {
                    final pokemon = dexProvider.allPokemon.where((p) => p.id == hunt.pokemonId).firstOrNull;
                    final form = pokemon?.forms.where((f) => (f.imageId > 0 ? f.imageId : pokemon.id) == hunt.pokemonFormId).firstOrNull;
                    if (form != null) {
                      label = DexLogicHelper.getFormDisplayName(form.name);
                    }
                  }
                  return Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.style_outlined, size: 16),
                    label: Text(label, style: const TextStyle(fontSize: 12)),
                  );
                },
              ),
              const SizedBox(width: 6),
            ],
            // Notizen falls vorhanden
            if (hunt.notes != null && hunt.notes!.trim().isNotEmpty) ...[
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.notes_rounded, size: 16),
                label: Text(
                  hunt.notes!.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                ),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Row(
                        children: [
                          const Icon(Icons.notes_rounded, color: Colors.amber),
                          const SizedBox(width: 8),
                          Text(t.notes),
                        ],
                      ),
                      content: Text(hunt.notes!.trim()),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('OK'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCatchDetailsCard(ShinyHunt hunt, bool isDark, ShinyHuntProvider huntProvider) {
    Map<String, String> ballUrls = const {};
    try {
      ballUrls = Provider.of<DexProvider>(context, listen: false).ballUrls;
    } catch (_) {}

    final ballImgUrl = hunt.ballUsed != null ? ballUrls[hunt.ballUsed] : null;

    String? dateLabel;
    if (hunt.completedAt != null) {
      final d = hunt.completedAt!;
      final dateStr = '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
      dateLabel = hunt.ballUsed != null
          ? t.shiny_hunt_caught_on.replaceAll('{date}', dateStr)
          : t.shiny_hunt_archived_on.replaceAll('{date}', dateStr);
    }

    final effectiveHuntingType = hunt.huntingType ?? ShinyHuntOddsHelper.inferHuntingTypeFromMethod(hunt.method);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey.shade900 : Colors.green.shade50.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.green.shade400, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hunt.ballUsed != null ? Icons.emoji_events_rounded : Icons.check_circle_rounded,
                color: hunt.ballUsed != null ? Colors.amber.shade700 : Colors.green,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.shiny_hunt_catch_details_title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      t.shiny_hunt_completed_banner,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.green.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.amber),
                tooltip: t.shiny_hunt_reopen_btn,
                onPressed: () async {
                  await huntProvider.reopenHunt(hunt.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          t.shiny_hunt_reopened_toast,
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          const Divider(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (dateLabel != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_today_outlined, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(
                      dateLabel,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              if (hunt.ballUsed != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ballImgUrl != null) ...[
                      UniversalPokeImage(
                        imageUrl: ballImgUrl,
                        width: 18,
                        height: 18,
                      ),
                      const SizedBox(width: 4),
                    ] else ...[
                      const Text('⚾ ', style: TextStyle(fontSize: 12)),
                    ],
                    Text(
                      ShinyHuntOddsHelper.getLocalizedBallName(hunt.ballUsed),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.play_circle_outline, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    '${t.shiny_hunt_started_label}: ${hunt.createdAt.day.toString().padLeft(2, '0')}.${hunt.createdAt.month.toString().padLeft(2, '0')}.${hunt.createdAt.year}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => ShinyHuntTimelineDialog.show(context, hunt),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.access_time_rounded, size: 14, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text(
                        '${hunt.pauseHistory.length} ${hunt.pauseHistory.length == 1 ? t.shiny_hunt_pause_label : t.shiny_hunt_pauses_label}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right, size: 14, color: Colors.amber),
                    ],
                  ),
                ),
              ),
              if (effectiveHuntingType.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(ShinyHuntOddsHelper.getHuntingTypeIcon(effectiveHuntingType), size: 14),
                    const SizedBox(width: 4),
                    Text(
                      ShinyHuntOddsHelper.getLocalizedHuntingType(effectiveHuntingType),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
            ],
          ),
          if (hunt.notes != null && hunt.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.notes_rounded, size: 14, color: Colors.grey),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hunt.notes!.trim(),
                      style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CounterSettingsSheet(
        initialHapticsEnabled: _hapticsEnabled,
        initialWakelockEnabled: _wakelockEnabled,
        onHapticsChanged: (val) => setState(() => _hapticsEnabled = val),
        onWakelockChanged: (val) => setState(() {
          _wakelockEnabled = val;
          _applyWakelock();
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final huntProvider = Provider.of<ShinyHuntProvider>(context);
    final hunt = huntProvider.getHuntById(widget.huntId);

    if (hunt == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t.shiny_hunt_hub_title)),
        body: const Center(child: Text('Hunt nicht gefunden.')),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final pace = _calculatePacePerHour(
      hunt.totalEncounters,
      hunt.effectiveTotalTimeSeconds(),
    );

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactAppBar = constraints.maxWidth < 600;
          return Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hunt.title.isNotEmpty ? hunt.title : hunt.pokemonName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18),
              ),
              if (hunt.title.isNotEmpty && hunt.title != hunt.pokemonName)
                Text(
                  hunt.pokemonName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
            ],
          ),
          actions: [
            // 🔒 Tap-Only-Lock Toggle
            IconButton(
              icon: Icon(
                _isLockMode ? Icons.lock_rounded : Icons.lock_open_rounded,
                color: _isLockMode ? Colors.amber : null,
              ),
              tooltip: t.shiny_hunt_lock_mode_title,
              onPressed: () {
                setState(() => _isLockMode = !_isLockMode);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    duration: const Duration(milliseconds: 1500),
                    content: Text(
                      _isLockMode
                          ? '🔒 Tap-Only Modus aktiviert (Schutz vor Fehlklicks)'
                          : '🔓 Tap-Only Modus deaktiviert',
                    ),
                  ),
                );
              },
            ),
            if (!_isLockMode && !hunt.isCompleted) ...[
              KeyedSubtree(
                key: _autoCounterBtnKey,
                child: ValueListenableBuilder<bool>(
                  valueListenable: ShinyAutoCounterService.instance.isRunningNotifier,
                  builder: (context, isAutoRunning, _) => IconButton(
                    key: const Key('counter_auto_scanner_btn'),
                    icon: Icon(
                      Icons.center_focus_strong,
                      color: isAutoRunning ? Colors.greenAccent : null,
                    ),
                    tooltip: t.shiny_auto_btn_tooltip,
                    onPressed: () => ShinyAutoCounterSetupSheet.show(
                      context,
                      hunt: hunt,
                    ),
                  ),
                ),
              ),
              if (!isCompactAppBar)
                KeyedSubtree(
                  key: _dashboardBtnKey,
                  child: IconButton(
                    icon: const Icon(Icons.grid_view_rounded),
                    tooltip: t.multi_hunt_dashboard_tooltip,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const MultiHuntDashboardScreen(),
                        ),
                      );
                    },
                  ),
                ),
              if (isCompactAppBar)
                IconButton(
                  icon: const Icon(Icons.flag_rounded, color: Colors.redAccent),
                  tooltip: t.shiny_hunt_finish_btn,
                  onPressed: () => _showFinishDialog(hunt),
                )
              else ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent, width: 1),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  ),
                  icon: const Icon(Icons.flag_rounded, size: 16),
                  label: Text(
                    t.shiny_hunt_finish_btn,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () => _showFinishDialog(hunt),
                ),
                const SizedBox(width: 4),
              ],
            ],
            if (!_isLockMode && !isCompactAppBar) ...[
              IconButton(
                icon: const Icon(Icons.info_outline),
                tooltip: t.shiny_hunt_shortcuts_title,
                onPressed: _showShortcutsDialog,
              ),
              IconButton(
                icon: const Icon(Icons.settings),
                tooltip: t.shiny_hunt_settings_title,
                onPressed: _showSettingsSheet,
              ),
              IconButton(
                icon: const Icon(Icons.edit),
                tooltip: t.multi_hunt_edit_hunt_tooltip,
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => CreateEditHuntDialog(existingHunt: hunt),
                  );
                },
              ),
            ] else if (!_isLockMode && isCompactAppBar)
              KeyedSubtree(
                key: _dashboardBtnKey,
                child: PopupMenuButton<String>(
                  key: const Key('counter_appbar_more_menu'),
                onSelected: (value) {
                  switch (value) {
                    case 'dashboard':
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const MultiHuntDashboardScreen(),
                        ),
                      );
                    case 'shortcuts':
                      _showShortcutsDialog();
                    case 'settings':
                      _showSettingsSheet();
                    case 'edit':
                      showDialog(
                        context: context,
                        builder: (_) => CreateEditHuntDialog(existingHunt: hunt),
                      );
                  }
                },
                itemBuilder: (_) => [
                  if (!hunt.isCompleted)
                    PopupMenuItem(
                      value: 'dashboard',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.grid_view_rounded, size: 20),
                        title: Text(t.multi_hunt_dashboard_tooltip),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'shortcuts',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline, size: 20),
                      title: Text(t.shiny_hunt_shortcuts_title),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.settings, size: 20),
                      title: Text(t.shiny_hunt_settings_title),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit, size: 20),
                      title: Text(t.multi_hunt_edit_hunt_tooltip),
                    ),
                  ),
                ],
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // 1. Wahrscheinlichkeits-Cockpit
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
                  return HuntOddsCard(
                    hunt: hunt,
                    genderRate: genderRate,
                    pace: pace,
                    onTogglePause: () {
                      if (hunt.isPaused) {
                        huntProvider.resumeHunt(hunt.id);
                      } else {
                        huntProvider.pauseHunt(hunt.id);
                      }
                    },
                  );
                },
              ),

              // Kontext-Info Chips
              _buildContextChips(hunt, isDark),

              // Fang-Details wenn abgeschlossen
              if (hunt.isCompleted)
                _buildCatchDetailsCard(hunt, isDark, huntProvider),

              // Phasen-Historie
              _buildPhaseHistory(hunt, isDark),

              // Live Auto-Counter Status Bar (when active or pending)
              if (!hunt.isCompleted)
                ShinyAutoCounterBar(
                  service: ShinyAutoCounterService.instance,
                  currentHuntId: hunt.id,
                  resolveHuntName: (id) {
                    final h = huntProvider.getHuntById(id);
                    if (h == null) return null;
                    return h.title.isNotEmpty ? h.title : h.pokemonName;
                  },
                  onOpenSetup: () => ShinyAutoCounterSetupSheet.show(
                    context,
                    hunt: hunt,
                  ),
                  onMarkShinyCaught: (huntId, slotId) async {
                    final target = huntProvider.getHuntById(huntId);
                    if (target == null) return;
                    final caught = await showDialog<bool>(
                      context: context,
                      builder: (_) => ShinyCatchDialog(hunt: target),
                    );
                    if (caught == true) {
                      ShinyAutoCounterService.instance
                          .resumeShinyPausedSlot(slotId);
                    }
                  },
                ),

              // 2. Große Tap-Zone & Sprite-Bereich
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final maxH = constraints.maxHeight;
                    final spriteSize = (maxH * 0.38).clamp(60.0, 160.0);
                    final numberFontSize = (maxH * 0.18).clamp(36.0, 72.0);
                    final spacing = (maxH * 0.02).clamp(2.0, 12.0);

                    return GestureDetector(
                      key: _counterAreaKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: hunt.isCompleted
                          ? null
                          : () {
                              huntProvider.increment(hunt.id);
                              _triggerHaptic();
                            },
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Sprite mit Shiny/Normal Toggle
                              Stack(
                                alignment: Alignment.bottomRight,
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
                                          isShiny: _showShinySprite,
                                          useArtwork: true,
                                        ),
                                        size: spriteSize,
                                      );
                                    },
                                  ),
                                  if (!_isLockMode)
                                    Positioned(
                                      bottom: 0,
                                      right: 0,
                                      child: InkWell(
                                        onTap: () => setState(() => _showShinySprite = !_showShinySprite),
                                        borderRadius: BorderRadius.circular(16),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: _showShinySprite ? Colors.amber : Colors.grey.shade600,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            _showShinySprite
                                                ? t.shiny_hunt_sprite_toggle_shiny
                                                : t.shiny_hunt_sprite_toggle_normal,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(height: spacing),

                              // Riesige Encounter-Anzeige (antippbar für manuelle Zahl)
                              InkWell(
                                onTap: (_isLockMode || hunt.isCompleted) ? null : () => _showManualCountDialog(hunt),
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                  child: Column(
                                    children: [
                                      Text(
                                        hunt.currentEncounters.toString(),
                                        style: TextStyle(
                                          fontSize: numberFontSize,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -1,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                      Text(
                                        hunt.priorPhaseEncounters > 0
                                            ? 'Phase ${hunt.phase} • Gesamt: ${hunt.totalEncounters} (${hunt.totalRolls} ${t.shiny_hunt_rolls_label})'
                                            : '${t.shiny_hunt_total_label}: ${hunt.totalEncounters} (${hunt.totalRolls} ${t.shiny_hunt_rolls_label})',
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SizedBox(height: spacing),

                              // Tippen-Hinweis oder Fertig-Hinweis
                              if (hunt.isCompleted)
                                Text(
                                  hunt.ballUsed != null
                                      ? '🎉 Gefangen (${hunt.totalEncounters} Encounters)'
                                      : '🏁 Archiviert (${hunt.totalEncounters} Encounters)',
                                  style: TextStyle(
                                    color: Colors.amber.shade700,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              else
                                Text(
                                  t.shiny_hunt_tap_to_count,
                                  style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // 3. Schrittweiten & Buttons (ausgeblendet im Lock-Modus)
              if (!_isLockMode) ...[
                if (hunt.isCompleted)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(Icons.arrow_back),
                            label: Text(
                              t.shiny_hunt_back_to_hub,
                            ),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(
                              t.shiny_hunt_reopen_btn,
                            ),
                            onPressed: () async {
                              await huntProvider.reopenHunt(hunt.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      t.shiny_hunt_reopened_toast,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  HuntCounterControls(
                    currentEncounters: hunt.currentEncounters,
                    incrementStep: hunt.incrementStep,
                    customStep: _customStep,
                    buttonsKey: _buttonsKey,
                    phasesActionsKey: _phasesActionsKey,
                    onStepSelected: (step) => huntProvider.setStep(hunt.id, step),
                    onCustomStepPressed: () => _showCustomStepDialog(hunt),
                    onDecrement: () {
                      huntProvider.decrement(hunt.id);
                      _triggerHaptic();
                    },
                    onIncrement: () {
                      huntProvider.increment(hunt.id);
                      _triggerHaptic();
                    },
                    onRecordPhase: () {
                      showDialog(
                        context: context,
                        builder: (_) => RecordPhaseDialog(hunt: hunt),
                      );
                    },
                    onCaught: () async {
                      final caught = await showDialog<bool>(
                        context: context,
                        builder: (_) => ShinyCatchDialog(hunt: hunt),
                      );
                      if (caught == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.amber.shade800,
                            content: Text(
                              '🎉 Glückwunsch! ${hunt.pokemonName} wurde gefangen und der Hunt beendet!',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ],
            ],
          ),
        ),
      );
        },
      ),
    );
  }
}

class _ManualCountDialog extends StatefulWidget {
  final String huntId;
  final int initialCount;

  const _ManualCountDialog({
    required this.huntId,
    required this.initialCount,
  });

  @override
  State<_ManualCountDialog> createState() => _ManualCountDialogState();
}

class _ManualCountDialogState extends State<_ManualCountDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialCount.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed != null) {
      Provider.of<ShinyHuntProvider>(context, listen: false)
          .setManualCount(widget.huntId, parsed);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.shiny_hunt_manual_count_title),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(
          labelText: t.shiny_hunt_manual_count_hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(t.save),
        ),
      ],
    );
  }
}

class _CustomStepDialog extends StatefulWidget {
  final String huntId;
  final int initialStep;
  final ValueChanged<int> onStepSaved;

  const _CustomStepDialog({
    required this.huntId,
    required this.initialStep,
    required this.onStepSaved,
  });

  @override
  State<_CustomStepDialog> createState() => _CustomStepDialogState();
}

class _CustomStepDialogState extends State<_CustomStepDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialStep.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed != null && parsed > 0 && parsed <= 99999) {
      widget.onStepSaved(parsed);
      Provider.of<ShinyHuntProvider>(context, listen: false)
          .setStep(widget.huntId, parsed);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.tune_rounded, color: Colors.amber),
          const SizedBox(width: 8),
          Expanded(child: Text(t.shiny_hunt_step_custom_title)),
        ],
      ),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(
          labelText: t.shiny_hunt_step_custom_hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(t.save),
        ),
      ],
    );
  }
}

class _CounterSettingsSheet extends StatefulWidget {
  final bool initialHapticsEnabled;
  final bool initialWakelockEnabled;
  final ValueChanged<bool> onHapticsChanged;
  final ValueChanged<bool> onWakelockChanged;

  const _CounterSettingsSheet({
    required this.initialHapticsEnabled,
    required this.initialWakelockEnabled,
    required this.onHapticsChanged,
    required this.onWakelockChanged,
  });

  @override
  State<_CounterSettingsSheet> createState() => _CounterSettingsSheetState();
}

class _CounterSettingsSheetState extends State<_CounterSettingsSheet> {
  static const List<int> _presets = [5, 10, 15, 30, 60];

  late bool _hapticsEnabled;
  late bool _wakelockEnabled;
  late final TextEditingController _minutesController;

  @override
  void initState() {
    super.initState();
    _hapticsEnabled = widget.initialHapticsEnabled;
    _wakelockEnabled = widget.initialWakelockEnabled;
    final huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
    _minutesController = TextEditingController(
      text: huntProvider.afkAutoPauseMinutes.toString(),
    );
  }

  @override
  void dispose() {
    _minutesController.dispose();
    super.dispose();
  }

  void _applyCustomMinutes(ShinyHuntProvider provider, String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return;
    final clamped = parsed.clamp(
      ShinyHuntProvider.minAfkAutoPauseMinutes,
      ShinyHuntProvider.maxAfkAutoPauseMinutes,
    );
    provider.setAfkAutoPause(minutes: clamped);
    if (clamped.toString() != raw.trim()) {
      _minutesController.text = clamped.toString();
      _minutesController.selection = TextSelection.fromPosition(
        TextPosition(offset: _minutesController.text.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Consumer<ShinyHuntProvider>(
      builder: (ctx, provider, _) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.shiny_hunt_settings_title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t.shiny_hunt_setting_haptics),
                secondary: const Icon(Icons.vibration),
                value: _hapticsEnabled,
                onChanged: (val) {
                  setState(() => _hapticsEnabled = val);
                  widget.onHapticsChanged(val);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t.shiny_hunt_setting_wakelock),
                secondary: const Icon(Icons.screen_lock_portrait),
                value: _wakelockEnabled,
                onChanged: (val) {
                  setState(() => _wakelockEnabled = val);
                  widget.onWakelockChanged(val);
                },
              ),
              const Divider(),
              SwitchListTile(
                key: const Key('shiny_afk_pause_switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(t.shiny_hunt_setting_afk_pause),
                subtitle: Text(t.shiny_hunt_setting_afk_pause_subtitle),
                secondary: const Icon(Icons.timer_off_outlined),
                value: provider.afkAutoPauseEnabled,
                onChanged: (val) {
                  provider.setAfkAutoPause(enabled: val);
                },
              ),
              if (provider.afkAutoPauseEnabled) ...[
                const SizedBox(height: 8),
                Text(
                  t.shiny_hunt_setting_afk_minutes_label,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _presets.map((m) {
                    final selected = provider.afkAutoPauseMinutes == m;
                    return ChoiceChip(
                      key: Key('shiny_afk_preset_$m'),
                      label: Text('$m min'),
                      selected: selected,
                      onSelected: (_) {
                        provider.setAfkAutoPause(minutes: m);
                        _minutesController.text = m.toString();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('shiny_afk_minutes_input'),
                  controller: _minutesController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    isDense: true,
                    border: const OutlineInputBorder(),
                    labelText: t.shiny_hunt_setting_afk_custom_hint,
                    suffixText: 'min',
                  ),
                  onChanged: (raw) => _applyCustomMinutes(provider, raw),
                  onSubmitted: (raw) => _applyCustomMinutes(provider, raw),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
