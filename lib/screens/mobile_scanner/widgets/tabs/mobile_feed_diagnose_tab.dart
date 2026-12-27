import 'package:material_ui/material_ui.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../models/pokemon.dart';
import '../../../../services/desktop_tracker/desktop_window_source.dart';
import '../../../../services/mobile_scanner/mobile_camera_source.dart';
import '../../../../services/scanner_core/models/scanner_event.dart';
import '../../../../services/scanner_core/models/scanner_event_presentation.dart';
import '../../../../services/scanner_core/models/scanner_form_sprite_helper.dart';
import '../../../../widgets/universal_poke_image.dart';
class MobileFeedDiagnoseTab extends StatelessWidget {
  final List<ScannerEvent> events;
  final MobileCameraSource cameraSource;
  final ValueChanged<int> onCorrectEvent;
  final ValueChanged<int> onDeleteEvent;
  final void Function(int pokemonId, {bool isShiny, bool isAlpha}) onMarkCaught;
  final Map<int, Pokemon> pokemonById;
  final Future<void> Function(ScannerEvent event)? onMarkEventCaught;
  final bool Function(ScannerEvent event)? isEventCaught;
  final void Function(int pokemonId)? onUnmarkCaught;
  final Future<void> Function(ScannerEvent event)? onUnmarkEventCaught;
  final ValueChanged<ScannerEvent>? onOpenPokemonInfo;

  const MobileFeedDiagnoseTab({
    super.key,
    required this.events,
    required this.cameraSource,
    required this.onCorrectEvent,
    required this.onDeleteEvent,
    required this.onMarkCaught,
    this.pokemonById = const {},
    this.onMarkEventCaught,
    this.isEventCaught,
    this.onUnmarkCaught,
    this.onUnmarkEventCaught,
    this.onOpenPokemonInfo,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lang = LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          t.scanner_mob_events_header,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        if (events.isEmpty)
          Card(
            elevation: 0,
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                t.scanner_mob_no_events,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
          )
        else
          ...List.generate(events.length, (i) {
            final ev = events[i];
            final pid = ev.pokemonId;
            final poke = pid != null ? pokemonById[pid] : null;
            final formLabel = ScannerFormSpriteHelper.resolveFormDisplayLabel(
              ev,
              languageCode: lang,
            );
            final spriteUrl = pid != null && pid > 0
                ? ScannerFormSpriteHelper.resolveImageUrl(ev, poke)
                : '';
            final meta = ScannerEventPresentation.of(ev.type);
            final canOpenInfo =
                onOpenPokemonInfo != null && pid != null && pid > 0;
            return Card(
              elevation: 0,
              color: colors.surface,
              margin: const EdgeInsets.only(bottom: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: ev.isShiny
                      ? const Color(0xFFFBC02D)
                      : colors.outlineVariant,
                ),
              ),
              child: ListTile(
                key: Key('mobile_feed_tile_$i'),
                dense: true,
                onTap: canOpenInfo ? () => onOpenPokemonInfo!(ev) : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: spriteUrl.isNotEmpty
                    ? SizedBox(
                        width: 30,
                        height: 30,
                        child: UniversalPokeImage(
                          imageUrl: spriteUrl,
                          width: 30,
                          height: 30,
                          fit: BoxFit.contain,
                          errorIconSize: 16,
                        ),
                      )
                    : CircleAvatar(
                        radius: 14,
                        backgroundColor: meta.color.withValues(alpha: 0.2),
                        child: Icon(
                          meta.icon,
                          size: 16,
                          color: meta.color,
                        ),
                      ),
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${ev.isShiny ? '✨ ' : ''}${ev.isAlpha ? '🔥 ' : ''}${ev.matchedName}${formLabel.isNotEmpty ? ' ($formLabel)' : ''}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (canOpenInfo) ...[
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right,
                        size: 14,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  '${meta.label} · ${ev.rawText}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pid != null)
                      ((isEventCaught?.call(ev) ?? false) &&
                              (onUnmarkEventCaught != null ||
                                  onUnmarkCaught != null))
                          ? IconButton(
                              key: Key('btn_mobile_feed_unmark_$i'),
                              tooltip: t.scanner_mob_remove_from_dex,
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                size: 17,
                                color: Colors.redAccent,
                              ),
                              onPressed: () {
                                if (onUnmarkEventCaught != null) {
                                  onUnmarkEventCaught!(ev);
                                } else {
                                  onUnmarkCaught!(pid);
                                }
                              },
                            )
                          : IconButton(
                              tooltip: t.scanner_mob_mark_in_dex,
                              icon: const Icon(Icons.add_task, size: 17),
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
                            ),
                    IconButton(
                      tooltip: t.scanner_mob_correct_tooltip,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      onPressed: () => onCorrectEvent(i),
                    ),
                    IconButton(
                      tooltip: t.scanner_remove_btn,
                      icon: const Icon(Icons.delete_outline, size: 16),
                      onPressed: () => onDeleteEvent(i),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 10),
        ValueListenableBuilder<List<OcrScanLogEntry>>(
          valueListenable: cameraSource.scanLogsNotifier,
          builder: (context, logs, _) {
            return ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                t.scanner_mob_live_ocr_diagnose
                    .replaceAll('{count}', '${logs.length}'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              children: logs.take(12).map((log) {
                final textSummary = log.rawLines.isEmpty
                    ? (log.errorHint ?? '–')
                    : log.rawLines.join(' | ');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '[#${log.scanNumber} · ${log.ocrDurationMs}ms] ${log.targetDescription}: $textSummary',
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}
