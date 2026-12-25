import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import 'scanner_event.dart';

/// Visual presentation metadata (localized label, accent color, icon)
/// for every [ScannerEventType] across Desktop and Mobile tracker UIs.
class ScannerEventPresentation {
  const ScannerEventPresentation._();

  /// Editable event types shown in event correction dialogs across Desktop and Mobile.
  static const List<ScannerEventType> editableTypes = [
    ScannerEventType.caught,
    ScannerEventType.encounter,
    ScannerEventType.trainerBattle,
    ScannerEventType.gift,
    ScannerEventType.trade,
    ScannerEventType.evolved,
  ];

  static ({String label, Color color, IconData icon}) of(
    ScannerEventType type,
  ) {
    switch (type) {
      case ScannerEventType.caught:
        return (
          label: t.scanner_event_type_caught,
          color: Colors.green,
          icon: Icons.catching_pokemon,
        );
      case ScannerEventType.encounter:
        return (
          label: t.scanner_event_type_encounter,
          color: Colors.blue,
          icon: Icons.visibility,
        );
      case ScannerEventType.trainerBattle:
        return (
          label: t.scanner_event_type_trainer_battle,
          color: Colors.deepOrange,
          icon: Icons.shield_outlined,
        );
      case ScannerEventType.gift:
        return (
          label: t.scanner_event_type_gift,
          color: Colors.pinkAccent,
          icon: Icons.card_giftcard,
        );
      case ScannerEventType.trade:
        return (
          label: t.scanner_event_type_trade,
          color: Colors.indigoAccent,
          icon: Icons.swap_horiz,
        );
      case ScannerEventType.evolved:
        return (
          label: t.scanner_event_type_evolved,
          color: Colors.purple,
          icon: Icons.auto_awesome,
        );
      case ScannerEventType.shinyDetected:
        return (
          label: t.scanner_event_type_shiny,
          color: Colors.amber,
          icon: Icons.auto_awesome,
        );
      case ScannerEventType.alphaDetected:
        return (
          label: t.scanner_event_type_alpha,
          color: Colors.red,
          icon: Icons.local_fire_department,
        );
      case ScannerEventType.eggHatched:
        return (
          label: t.scanner_event_egg_hatched_badge,
          color: Colors.teal,
          icon: Icons.egg_outlined,
        );
      case ScannerEventType.softReset:
      case ScannerEventType.customReset:
        return (
          label: t.scanner_event_type_reset,
          color: Colors.orange,
          icon: Icons.restart_alt,
        );
      case ScannerEventType.routeEntered:
        return (
          label: t.scanner_event_type_route,
          color: Colors.amber,
          icon: Icons.place_outlined,
        );
      case ScannerEventType.unknown:
        return (
          label: t.scanner_event_type_info,
          color: Colors.grey,
          icon: Icons.info_outline,
        );
    }
  }

  /// Human-readable title-cased label for selection chips and pattern studio pills.
  static String chipLabel(ScannerEventType type) {
    final raw = of(type).label;
    if (raw.isEmpty) return raw;
    return raw
        .split('-')
        .map(
          (segment) => segment.isEmpty
              ? segment
              : segment
                  .split(' ')
                  .map(
                    (word) => word.isEmpty
                        ? word
                        : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
                  )
                  .join(' '),
        )
        .join('-');
  }

  /// Compact localized origin/event badge widget shared across feeds and focus cards.
  static Widget badge(
    ScannerEventType type, {
    bool showIcon = true,
    double fontSize = 9,
  }) {
    final meta = of(type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: meta.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(meta.icon, size: fontSize + 2, color: meta.color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              meta.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
                color: meta.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
