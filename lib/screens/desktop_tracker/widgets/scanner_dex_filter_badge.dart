import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/user_dex.dart';
import '../../../services/scanner_core/models/scanner_settings.dart';
import '../../../utils/dex_logic_helper.dart';

Translations _resolveTranslations(BuildContext context) {
  try {
    return Translations.of(context);
  } catch (_) {
    return t;
  }
}

/// Shared status badge showing the active OCR Pokédex / generation filter mode.
///
/// Uses theme-aware high-contrast colors for both Light and Dark Mode.
class ScannerDexFilterBadge extends StatelessWidget {
  final ScannerDexFilterMode dexFilterMode;
  final int? allowedPokemonCount;
  final UserDex? activeDex;
  final bool isDark;

  const ScannerDexFilterBadge({
    super.key,
    required this.dexFilterMode,
    required this.allowedPokemonCount,
    required this.activeDex,
    required this.isDark,
  });

  /// Returns a [ScannerDexFilterBadge] when a visible badge applies, or `null`
  /// for unfiltered Dexes (e.g. National Dex) when mode is not [ScannerDexFilterMode.off].
  static Widget? buildOrNull({
    required BuildContext context,
    required Key badgeKey,
    required ScannerDexFilterMode dexFilterMode,
    required int? allowedPokemonCount,
    required UserDex? activeDex,
    required bool isDark,
  }) {
    final resolved = _resolveAppearance(
      context: context,
      dexFilterMode: dexFilterMode,
      allowedPokemonCount: allowedPokemonCount,
      activeDex: activeDex,
      isDark: isDark,
    );
    if (resolved == null) return null;

    return ScannerDexFilterBadge(
      key: badgeKey,
      dexFilterMode: dexFilterMode,
      allowedPokemonCount: allowedPokemonCount,
      activeDex: activeDex,
      isDark: isDark,
    );
  }

  static ({String label, Color color})? _resolveAppearance({
    required BuildContext context,
    required ScannerDexFilterMode dexFilterMode,
    required int? allowedPokemonCount,
    required UserDex? activeDex,
    required bool isDark,
  }) {
    final tr = _resolveTranslations(context);
    if (dexFilterMode == ScannerDexFilterMode.off) {
      return (
        label: tr.scanner_dex_filter_badge_off,
        color: isDark ? Colors.white54 : Colors.black54,
      );
    }
    if (dexFilterMode == ScannerDexFilterMode.upToTargetGeneration &&
        allowedPokemonCount != null &&
        activeDex != null) {
      final maxGen = DexLogicHelper.getMaxGenForDex(activeDex.region);
      return (
        label: tr.scanner_dex_filter_badge_gen.replaceAll('{gen}', '$maxGen'),
        color: isDark ? Colors.amber : Colors.amber.shade800,
      );
    }
    if (dexFilterMode == ScannerDexFilterMode.targetDexOnly &&
        allowedPokemonCount != null) {
      return (
        label: tr.scanner_dex_filter_badge_dex
            .replaceAll('{count}', '$allowedPokemonCount'),
        color: isDark ? Colors.tealAccent.shade400 : Colors.teal.shade700,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final appearance = _resolveAppearance(
      context: context,
      dexFilterMode: dexFilterMode,
      allowedPokemonCount: allowedPokemonCount,
      activeDex: activeDex,
      isDark: isDark,
    );
    if (appearance == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: appearance.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: appearance.color.withValues(alpha: 0.4)),
      ),
      child: Text(
        appearance.label,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: appearance.color,
        ),
      ),
    );
  }
}
