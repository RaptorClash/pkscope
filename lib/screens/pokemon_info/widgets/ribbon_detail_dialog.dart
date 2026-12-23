import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/ribbon.dart';
import '../../../utils/ribbon_handbook_helper.dart';
import '../../../widgets/universal_poke_image.dart';
import 'ribbon_guide_banner.dart';

/// Shared detail dialog for a single ribbon or mark.
class RibbonDetailDialog extends StatelessWidget {
  final Ribbon ribbon;
  final String lang;
  final Future<void> Function(String url)? onLaunchUrl;

  const RibbonDetailDialog({
    super.key,
    required this.ribbon,
    required this.lang,
    this.onLaunchUrl,
  });

  static Future<void> show(
    BuildContext context, {
    required Ribbon ribbon,
    required String lang,
    Future<void> Function(String url)? onLaunchUrl,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => RibbonDetailDialog(
        ribbon: ribbon,
        lang: lang,
        onLaunchUrl: onLaunchUrl,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localeData = context
        .dependOnInheritedWidgetOfExactType<InheritedLocaleData<AppLocale, Translations>>();
    final tr = localeData?.translations ?? t;
    final colorScheme = Theme.of(context).colorScheme;

    final rawDesc = ribbon.getDesc(lang);
    final showDesc = RibbonHandbookHelper.hasMeaningfulDescription(rawDesc);
    final isGerman = lang.trim().toLowerCase().startsWith('de');
    final cleanedLocation = RibbonHandbookHelper.sanitizeLocationText(ribbon.locationDe);
    final gameCodes = ribbon.availableGames
        .map((g) => g.trim())
        .where((g) => g.isNotEmpty)
        .toList();
    final handbookTarget = RibbonHandbookHelper.resolveRibbonTarget(ribbon);
    final accentColor = Theme.of(context).brightness == Brightness.dark
        ? Colors.amber.shade400
        : Colors.amber.shade900;

    return AlertDialog(
      title: Row(
        children: [
          UniversalPokeImage(
            imageUrl: ribbon.imageUrl,
            width: 40,
            height: 40,
            placeholder: (context, url) => const SizedBox(width: 40, height: 40),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              ribbon.getName(lang),
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showDesc) ...[
              Text(
                rawDesc,
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 16),
            ],
            if (ribbon.minGen > 0 || gameCodes.isNotEmpty) ...[
              Text(
                tr.ribbon_info_available_games,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (ribbon.minGen > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        tr.ribbon_info_min_gen.replaceAll(
                          '{gen}',
                          ribbon.minGen.toString(),
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  for (final code in gameCodes)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        RibbonHandbookHelper.formatGameCode(code, lang),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                ],
              ),
            ],
            if (isGerman && ribbon.titleDe.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                tr.title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
              const SizedBox(height: 2),
              Text(ribbon.titleDe),
            ],
            if (isGerman && cleanedLocation.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                tr.location,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
              const SizedBox(height: 2),
              Text(cleanedLocation),
            ],
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsOverflowDirection: VerticalDirection.down,
      actions: [
        TextButton.icon(
          onPressed: () => RibbonGuideBanner.launchHandbookUrl(
            handbookTarget.url,
            errorPrefix: tr.error_launch_url,
            overrideLauncher: onLaunchUrl,
          ),
          icon: Icon(
            Icons.menu_book_rounded,
            size: 16,
            color: accentColor,
          ),
          label: Text(
            tr.ribbon_guide_open_handbook,
            style: TextStyle(color: accentColor),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr.close),
        ),
      ],
    );
  }
}
