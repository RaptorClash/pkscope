import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../i18n/strings.g.dart';
import '../../../utils/notification_helper.dart';
import '../../../utils/ribbon_handbook_helper.dart';

/// Compact clickable banner linking to Athi's Ribbon Handbook, automatically
/// targeting the resolved regional page for the current Dex and Pokémon.
class RibbonGuideBanner extends StatelessWidget {
  final RibbonHandbookTarget target;
  final Future<void> Function(String url)? onLaunchUrl;

  const RibbonGuideBanner({
    super.key,
    required this.target,
    this.onLaunchUrl,
  });

  static String resolveRegionLabel(Translations tr, String regionKey) {
    return switch (regionKey) {
      'ribbon_region_orre' => tr.ribbon_region_orre,
      'ribbon_region_hoenn' => tr.ribbon_region_hoenn,
      'ribbon_region_hoenn_remake' => tr.ribbon_region_hoenn_remake,
      'ribbon_region_sinnoh' => tr.ribbon_region_sinnoh,
      'ribbon_region_sinnoh_remake' => tr.ribbon_region_sinnoh_remake,
      'ribbon_region_johto_remake' => tr.ribbon_region_johto_remake,
      'ribbon_region_kalos' => tr.ribbon_region_kalos,
      'ribbon_region_alola' => tr.ribbon_region_alola,
      'ribbon_region_galar' => tr.ribbon_region_galar,
      'ribbon_region_hisui' => tr.ribbon_region_hisui,
      'ribbon_region_paldea' => tr.ribbon_region_paldea,
      _ => '',
    };
  }

  static Future<void> launchHandbookUrl(
    String urlString, {
    required String errorPrefix,
    Future<void> Function(String url)? overrideLauncher,
  }) async {
    if (overrideLauncher != null) {
      await overrideLauncher(urlString);
      return;
    }
    try {
      final uri = Uri.parse(urlString);
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        NotificationHelper.showError('$errorPrefix $urlString');
      }
    } catch (e) {
      NotificationHelper.showError('$errorPrefix $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final localeData = context
        .dependOnInheritedWidgetOfExactType<InheritedLocaleData<AppLocale, Translations>>();
    final tr = localeData?.translations ?? t;
    final regionLabel = resolveRegionLabel(tr, target.regionKey);
    final subtitle = target.isHome || regionLabel.isEmpty
        ? tr.ribbon_guide_banner_subtitle_home
        : tr.ribbon_guide_banner_subtitle.replaceAll('{region}', regionLabel);

    final accentColor = Theme.of(context).brightness == Brightness.dark
        ? Colors.amber.shade400
        : Colors.amber.shade900;
    final borderRadius = BorderRadius.circular(12);

    return Material(
      color: Colors.amber.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: Colors.amber.withValues(alpha: 0.45)),
      ),
      child: InkWell(
        borderRadius: borderRadius,
        onTap: () => launchHandbookUrl(
          target.url,
          errorPrefix: tr.error_launch_url,
          overrideLauncher: onLaunchUrl,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.menu_book_rounded,
                  color: accentColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr.ribbon_guide_banner_title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.open_in_new,
                size: 18,
                color: accentColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
