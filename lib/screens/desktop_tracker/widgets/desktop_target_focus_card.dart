import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../services/desktop_tracker/evolution_chain_helper.dart';
import '../../../services/scanner_core/models/scanner_event.dart';
import '../../../services/scanner_core/models/scanner_event_presentation.dart';
import '../../../services/scanner_core/models/scanner_form_sprite_helper.dart';
import '../../../services/scanner_core/scanner_pokemon_navigation_helper.dart';
import '../../../utils/dex_logic_helper.dart';
import '../controllers/desktop_tracker_dex_controller.dart';

/// Displays the currently focused single or multi-encounter Pokémon card with
/// dex status badge, evolution status summary, smart alternatives, and catch button.
class DesktopTargetFocusCard extends StatelessWidget {
  static const ColorFilter inactiveGrayscaleFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  final ScannerEvent? latestEvent;
  final List<ScannerEvent> activeFocusEvents;
  final EvolutionCheckStatus? activeEvolutionStatus;
  final UserDex? activeDex;
  final bool isDark;
  final Pokemon? Function(int pokemonId)? pokemonLookup;
  final String? languageCode;
  final Future<void> Function(
    int pokemonId, {
    required bool isShiny,
    required bool isAlpha,
  }) onMarkCaught;
  final Future<void> Function(ScannerEvent event)? onMarkEventCaught;
  final Future<void> Function(int pokemonId)? onUnmarkCaught;
  final Future<void> Function(ScannerEvent event)? onUnmarkEventCaught;
  final Future<void> Function(
    ScannerEvent event,
    String? newFormName,
    int? newImageId,
  )? onSelectForm;
  final Future<void> Function({
    required int pokemonId,
    required String pokemonName,
  }) onSelectAlternative;
  final ValueChanged<ScannerEvent>? onOpenPokemonInfo;

  const DesktopTargetFocusCard({
    super.key,
    required this.latestEvent,
    required this.activeFocusEvents,
    required this.activeEvolutionStatus,
    required this.activeDex,
    required this.isDark,
    required this.onMarkCaught,
    required this.onSelectAlternative,
    this.pokemonLookup,
    this.languageCode,
    this.onMarkEventCaught,
    this.onUnmarkCaught,
    this.onUnmarkEventCaught,
    this.onSelectForm,
    this.onOpenPokemonInfo,
  });

  String _effectiveLang() {
    if (languageCode != null && languageCode!.isNotEmpty) return languageCode!;
    return LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';
  }

  Widget _buildFormSwitcherChip(
    BuildContext context,
    ScannerEvent event,
    Pokemon pokemon,
    List<ScannerFormOption> options,
    String lang,
  ) {
    final activeLabel = event.formName != null && event.formName!.isNotEmpty
        ? ScannerFormSpriteHelper.resolveFormDisplayLabel(
            event,
            languageCode: lang,
          )
        : t.scanner_form_default;
    final hasNonDefault = event.formName != null &&
        event.formName!.isNotEmpty &&
        event.formName != 'normal';
    final accent = hasNonDefault
        ? Colors.purpleAccent
        : (isDark ? Colors.white70 : Colors.black54);

    return PopupMenuButton<ScannerFormOption>(
      key: const Key('btn_focus_form_switcher'),
      tooltip: '${t.scanner_form_label}: $activeLabel',
      padding: EdgeInsets.zero,
      enabled: onSelectForm != null,
      onSelected: (option) {
        onSelectForm?.call(event, option.formName, option.imageId);
      },
      itemBuilder: (ctx) => options
          .map(
            (opt) => PopupMenuItem<ScannerFormOption>(
              key: Key('menu_form_option_${opt.formName ?? "default"}'),
              value: opt,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Image.network(
                      opt.previewImageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.catching_pokemon, size: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      opt.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: (event.formName ?? 'normal') == opt.formName
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                activeLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.arrow_drop_down, size: 14, color: accent),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = _effectiveLang();
    final focusEvents = activeFocusEvents.isNotEmpty
        ? activeFocusEvents
        : (latestEvent != null ? [latestEvent!] : const <ScannerEvent>[]);
    final isMultiEncounter = focusEvents.length > 1;
    final singleEvent = focusEvents.length == 1 ? focusEvents.first : latestEvent;
    final id = singleEvent?.pokemonId;
    final singlePokemon = id != null ? pokemonLookup?.call(id) : null;
    final name = singleEvent?.matchedName ?? 'Warte auf Spiel...';
    final singleProgress = activeDex != null && id != null && singleEvent != null
        ? DesktopTrackerDexController.evaluateEventCaughtProgress(
            activeDex,
            singlePokemon,
            singleEvent,
          )
        : null;
    final isCaught = singleProgress != null
        ? singleProgress.isCaught
        : (activeDex != null &&
            id != null &&
            DexLogicHelper.isPokemonCaught(activeDex!, id.toString()));
    final isShiny = singleEvent?.isShiny ?? false;
    final singleFormOptions = singlePokemon != null
        ? ScannerFormSpriteHelper.availableFormsFor(
            singlePokemon,
            languageCode: lang,
            isShiny: isShiny,
          )
        : const <ScannerFormOption>[];

    return Card(
      elevation: 0,
      color: isDark ? const Color(0xFF1B1B24) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark ? const Color(0xFF2C2C3C) : Colors.grey.shade300,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Aktueller Live-Fokus',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                if (isMultiEncounter) ...[
                  Container(
                    key: const Key('badge_multi_encounter'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.cyanAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'MEHRFACHBEGEGNUNG (${focusEvents.length})',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.cyanAccent,
                      ),
                    ),
                  ),
                  if (focusEvents.any(
                    (e) => e.type == ScannerEventType.trainerBattle,
                  ))
                    ScannerEventPresentation.badge(
                      ScannerEventType.trainerBattle,
                      showIcon: true,
                      fontSize: 9.5,
                    ),
                ] else if (singleEvent != null)
                  ScannerEventPresentation.badge(
                    singleEvent.type,
                    showIcon: true,
                    fontSize: 10,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (isMultiEncounter)
              LayoutBuilder(
                builder: (context, constraints) {
                  final cardWidth = constraints.maxWidth >= 290
                      ? (constraints.maxWidth - 8) / 2
                      : constraints.maxWidth;
                  final seenPidCounts = <int, int>{};
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: focusEvents.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final ev = entry.value;
                      final enemyId = ev.pokemonId;
                      final occ = enemyId != null
                          ? (seenPidCounts[enemyId] ?? 0)
                          : 0;
                      if (enemyId != null) {
                        seenPidCounts[enemyId] = occ + 1;
                      }
                      final dupSuffix = occ == 0 ? '' : '_dup_$occ';
                      final enemyPokemon =
                          enemyId != null ? pokemonLookup?.call(enemyId) : null;
                      final enemyProgress = activeDex != null && enemyId != null
                          ? DesktopTrackerDexController
                              .evaluateEventCaughtProgress(
                              activeDex,
                              enemyPokemon,
                              ev,
                            )
                          : null;
                      final enemyCaught = enemyProgress?.isCaught ?? false;
                      final enemyFormLabel = ScannerFormSpriteHelper
                          .resolveFormDisplayLabel(ev, languageCode: lang);
                      final isInactive = ev.isInactive;
                      final enemySpriteUrl = enemyId != null && enemyId > 0
                          ? ScannerFormSpriteHelper.resolveImageUrl(
                              ev,
                              enemyPokemon,
                            )
                          : '';
                      final spriteWidget = enemySpriteUrl.isNotEmpty
                          ? Image.network(
                              enemySpriteUrl,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.pets,
                                size: 18,
                              ),
                            )
                          : const Icon(
                              Icons.search,
                              size: 18,
                              color: Colors.grey,
                            );
                      return SizedBox(
                        width: cardWidth,
                        child: Opacity(
                          opacity: isInactive ? 0.45 : 1.0,
                          child: Container(
                            key: Key(
                              'focus_enemy_card_${enemyId != null ? '$enemyId$dupSuffix' : idx}',
                            ),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF242432)
                                  : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isInactive
                                    ? Colors.grey.withValues(alpha: 0.35)
                                    : (enemyCaught
                                        ? Colors.green.withValues(alpha: 0.35)
                                        : Colors.amber.withValues(alpha: 0.35)),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Material(
                                  color: Colors.transparent,
                                  child: Tooltip(
                                    message: (onOpenPokemonInfo != null &&
                                            enemyId != null &&
                                            enemyId > 0)
                                        ? ScannerPokemonNavigationHelper
                                            .resolveOpenInfoTooltip(context)
                                        : '',
                                    child: InkWell(
                                      key: Key(
                                        'btn_focus_enemy_info_${idx}_${enemyId ?? 'unknown'}',
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: (onOpenPokemonInfo != null &&
                                              enemyId != null &&
                                              enemyId > 0)
                                          ? () => onOpenPokemonInfo!(ev)
                                          : null,
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? const Color(0xFF1B1B24)
                                                  : Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Center(
                                              child: isInactive
                                                  ? ColorFiltered(
                                                      colorFilter:
                                                          inactiveGrayscaleFilter,
                                                      child: spriteWidget,
                                                    )
                                                  : spriteWidget,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        ev.matchedName,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                    if (ev.encounterCount >
                                                        1) ...[
                                                      const SizedBox(width: 4),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 4,
                                                          vertical: 1,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors
                                                              .cyanAccent
                                                              .withValues(
                                                            alpha: 0.16,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(4),
                                                        ),
                                                        child: Text(
                                                          '×${ev.encounterCount}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 9,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: Colors
                                                                .cyanAccent,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    if (ev.isShiny) ...[
                                                      const SizedBox(width: 3),
                                                      const Text(
                                                        '✨',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                if (enemyId != null)
                                                  Text(
                                                    enemyFormLabel.isNotEmpty
                                                        ? '#${enemyId.toString().padLeft(3, '0')} · $enemyFormLabel'
                                                        : '#${enemyId.toString().padLeft(3, '0')}',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 4,
                                runSpacing: 3,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: enemyCaught
                                          ? Colors.green.withValues(alpha: 0.14)
                                          : Colors.amber.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      enemyCaught ? '✓ Im Dex' : '★ Fehlt!',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: enemyCaught
                                            ? Colors.green
                                            : Colors.amber,
                                      ),
                                    ),
                                  ),
                                  if (enemyProgress != null &&
                                      enemyProgress.isPartiallyCaught)
                                    Container(
                                      key: Key(
                                        'focus_enemy_partial_badge_${enemyId ?? idx}$dupSuffix',
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.orange
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${enemyProgress.caughtCount}/${enemyProgress.totalCount}',
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.orange,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (enemyId != null) ...[
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: double.infinity,
                                  child: (enemyCaught &&
                                          (onUnmarkEventCaught != null ||
                                              onUnmarkCaught != null))
                                      ? FilledButton.tonalIcon(
                                          key: Key(
                                            'btn_unmark_focus_caught_$enemyId$dupSuffix',
                                          ),
                                          onPressed: () {
                                            if (onUnmarkEventCaught != null) {
                                              onUnmarkEventCaught!(ev);
                                            } else {
                                              onUnmarkCaught!(enemyId);
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.remove_circle_outline,
                                            size: 13,
                                          ),
                                          label: Text(
                                            t.scanner_focus_remove_short,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10,
                                            ),
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Colors.redAccent
                                                .withValues(alpha: 0.16),
                                            foregroundColor: Colors.redAccent,
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                        )
                                      : FilledButton.icon(
                                          key: Key(
                                            'btn_mark_focus_caught_$enemyId$dupSuffix',
                                          ),
                                          onPressed: () {
                                            if (onMarkEventCaught != null) {
                                              onMarkEventCaught!(ev);
                                            } else {
                                              onMarkCaught(
                                                enemyId,
                                                isShiny: ev.isShiny,
                                                isAlpha: ev.isAlpha,
                                              );
                                            }
                                          },
                                          icon: const Icon(Icons.add, size: 13),
                                          label: Text(
                                            t.scanner_focus_add_short,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 10),
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                Colors.green.shade700,
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                    }).toList(),
                  );
                },
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      isDark ? const Color(0xFF242432) : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF343444)
                        : Colors.grey.shade200,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: Tooltip(
                        message: (onOpenPokemonInfo != null &&
                                singleEvent != null &&
                                id != null &&
                                id > 0)
                            ? ScannerPokemonNavigationHelper
                                .resolveOpenInfoTooltip(context)
                            : '',
                        child: InkWell(
                          key: const Key('btn_focus_open_info'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: (onOpenPokemonInfo != null &&
                                  singleEvent != null &&
                                  id != null &&
                                  id > 0)
                              ? () => onOpenPokemonInfo!(singleEvent)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Row(
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1B1B24)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Center(
                                    child: singleEvent != null &&
                                            id != null &&
                                            id > 0
                                        ? Image.network(
                                            ScannerFormSpriteHelper
                                                .resolveImageUrl(
                                              singleEvent,
                                              singlePokemon,
                                            ),
                                            errorBuilder: (_, _, _) =>
                                                const Icon(
                                              Icons.pets,
                                              size: 28,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.search,
                                            size: 28,
                                            color: Colors.grey,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              name,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          if (isShiny) ...[
                                            const SizedBox(width: 4),
                                            const Text(
                                              '✨',
                                              style: TextStyle(fontSize: 14),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (id != null)
                                        Text(
                                          '#${id.toString().padLeft(3, '0')}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (id != null &&
                              singleEvent != null &&
                              ((singlePokemon != null &&
                                      singleFormOptions.length > 1) ||
                                  (singleEvent.formName != null &&
                                      singleEvent.formName!.isNotEmpty))) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (singlePokemon != null &&
                                    singleFormOptions.length > 1)
                                  _buildFormSwitcherChip(
                                    context,
                                    singleEvent,
                                    singlePokemon,
                                    singleFormOptions,
                                    lang,
                                  )
                                else if (singleEvent.formName != null &&
                                    singleEvent.formName!.isNotEmpty)
                                  Text(
                                    '· ${ScannerFormSpriteHelper.resolveFormDisplayLabel(singleEvent, languageCode: lang)}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.purpleAccent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                          ],
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isCaught
                                      ? Colors.green.withValues(alpha: 0.15)
                                      : Colors.amber.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isCaught
                                        ? Colors.green.withValues(alpha: 0.4)
                                        : Colors.amber.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Text(
                                  isCaught
                                      ? '✓ Im Ziel-Dex gefangen'
                                      : '★ Fehlt im Ziel-Dex!',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isCaught ? Colors.green : Colors.amber,
                                  ),
                                ),
                              ),
                              if (singleProgress != null &&
                                  singleProgress.isPartiallyCaught)
                                Container(
                                  key: const Key('focus_partial_forms_badge'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color:
                                          Colors.orange.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    t.scanner_focus_partial_forms
                                        .replaceAll(
                                          '{caught}',
                                          '${singleProgress.caughtCount}',
                                        )
                                        .replaceAll(
                                          '{total}',
                                          '${singleProgress.totalCount}',
                                        ),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (singleEvent != null &&
                              singleEvent.instanceIndex != null) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Color(
                                  singleEvent.instanceColorHex ?? 0xFFA855F7,
                                ).withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Instanz #${singleEvent.instanceIndex}',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                          if (activeEvolutionStatus != null &&
                              activeEvolutionStatus!.hasEvolutions &&
                              activeEvolutionStatus!.pokemonId == id) ...[
                            const SizedBox(height: 4),
                            Container(
                              key: const Key('focus_evolution_status_badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (activeEvolutionStatus!
                                            .hasMissingEvolutions
                                        ? Colors.cyanAccent
                                        : Colors.greenAccent)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                activeEvolutionStatus!.summaryLabel,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  color: activeEvolutionStatus!
                                          .hasMissingEvolutions
                                      ? Colors.cyanAccent
                                      : Colors.greenAccent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (singleEvent != null &&
                  singleEvent.alternatives.length > 1) ...[
                const Text(
                  'SMART-ALTERNATIVEN (ANTIPPEN ZUM WECHSELN)',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Colors.lightBlueAccent,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: singleEvent.alternatives.map((alt) {
                    final isCurrent = alt.pokemonId == id;
                    return ActionChip(
                      avatar: Icon(
                        isCurrent ? Icons.check_circle : Icons.swap_horiz,
                        size: 13,
                      ),
                      label: Text(
                        '${alt.canonicalName} ${(alt.confidence * 100).round()}%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              isCurrent ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: isCurrent
                          ? null
                          : () => onSelectAlternative(
                                pokemonId: alt.pokemonId,
                                pokemonName: alt.canonicalName,
                              ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
              ],
              if (id != null)
                SizedBox(
                  width: double.infinity,
                  child: (isCaught &&
                          (onUnmarkEventCaught != null ||
                              onUnmarkCaught != null))
                      ? FilledButton.tonalIcon(
                          key: const Key('btn_unmark_caught_in_dex'),
                          onPressed: () {
                            if (singleEvent != null &&
                                onUnmarkEventCaught != null) {
                              onUnmarkEventCaught!(singleEvent);
                            } else if (onUnmarkCaught != null) {
                              onUnmarkCaught!(id);
                            }
                          },
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            size: 16,
                          ),
                          label: Text(
                            t.scanner_focus_remove_from_dex.replaceAll(
                              '{title}',
                              activeDex?.title ?? 'Dex',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                Colors.redAccent.withValues(alpha: 0.16),
                            foregroundColor: Colors.redAccent,
                            side: BorderSide(
                              color: Colors.redAccent.withValues(alpha: 0.45),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        )
                      : FilledButton.icon(
                          key: const Key('btn_mark_caught_in_dex'),
                          onPressed: () {
                            if (singleEvent != null &&
                                onMarkEventCaught != null) {
                              onMarkEventCaught!(singleEvent);
                            } else {
                              onMarkCaught(
                                id,
                                isShiny: isShiny,
                                isAlpha: singleEvent?.isAlpha ?? false,
                              );
                            }
                          },
                          icon: const Icon(Icons.check, size: 16),
                          label: Text(
                            t.scanner_focus_add_to_dex.replaceAll(
                              '{title}',
                              activeDex?.title ?? 'Dex',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
