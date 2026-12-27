import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../services/scanner_core/models/scanner_settings.dart';

/// Zone-C route/location banner preset selector bar for [DesktopTrackerScreen].
class DesktopRouteZoneBar extends StatelessWidget {
  final RouteZonePreset currentPreset;
  final bool isDark;
  final VoidCallback onStartCustomSnipping;
  final ValueChanged<RouteZonePreset> onSelectPreset;

  const DesktopRouteZoneBar({
    super.key,
    required this.currentPreset,
    required this.isDark,
    required this.onStartCustomSnipping,
    required this.onSelectPreset,
  });

  @override
  Widget build(BuildContext context) {
    Translations i18n;
    try {
      i18n = Translations.of(context);
    } catch (_) {
      i18n = t;
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF222230) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: currentPreset != RouteZonePreset.disabled
              ? Colors.amber.withValues(alpha: 0.45)
              : (isDark ? const Color(0xFF2F2F42) : Colors.grey.shade300),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 15, color: Colors.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  i18n.scanner_route_zone_c_label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final preset in const [
                RouteZonePreset.disabled,
                RouteZonePreset.topLeft,
                RouteZonePreset.topCenter,
                RouteZonePreset.topBanner,
                RouteZonePreset.customRegion,
              ])
                ChoiceChip(
                  key: Key('chip_route_zone_${preset.name}'),
                  label: Text(
                    switch (preset) {
                      RouteZonePreset.disabled =>
                        i18n.scanner_route_zone_c_preset_disabled,
                      RouteZonePreset.topLeft =>
                        i18n.scanner_route_zone_c_preset_top_left,
                      RouteZonePreset.topCenter =>
                        i18n.scanner_route_zone_c_preset_top_center,
                      RouteZonePreset.topBanner =>
                        i18n.scanner_route_zone_c_preset_top_banner,
                      RouteZonePreset.customRegion =>
                        i18n.scanner_route_zone_c_preset_custom,
                    },
                    style: const TextStyle(fontSize: 10),
                  ),
                  selected: currentPreset == preset,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    if (preset == RouteZonePreset.customRegion) {
                      onStartCustomSnipping();
                      return;
                    }
                    onSelectPreset(preset);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Right-hand column combining the live event feed and optional webcam stage.
class DesktopTrackerRightColumn extends StatelessWidget {
  final Widget feedCard;
  final Widget? webcamStage;
  final bool isWide;

  const DesktopTrackerRightColumn({
    super.key,
    required this.feedCard,
    required this.webcamStage,
    required this.isWide,
  });

  @override
  Widget build(BuildContext context) {
    final stage = webcamStage;
    if (stage == null) {
      return isWide ? feedCard : SizedBox(height: 360, child: feedCard);
    }

    if (isWide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          stage,
          const SizedBox(height: 12),
          Expanded(child: feedCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        stage,
        const SizedBox(height: 12),
        SizedBox(height: 360, child: feedCard),
      ],
    );
  }
}

/// Responsive two-column (wide >= 820px) / single-column (narrow) layout shell
/// for [DesktopTrackerScreen].
class DesktopTrackerResponsiveLayout extends StatelessWidget {
  final Widget windowControlCard;
  final Widget targetFocusCard;
  final Widget? routeTrackerCard;
  final Widget Function(bool isWide) rightColumnBuilder;

  const DesktopTrackerResponsiveLayout({
    super.key,
    required this.windowControlCard,
    required this.targetFocusCard,
    this.routeTrackerCard,
    required this.rightColumnBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;

        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 380,
                      child: RepaintBoundary(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              windowControlCard,
                              const SizedBox(height: 14),
                              targetFocusCard,
                              if (routeTrackerCard != null) ...[
                                const SizedBox(height: 14),
                                routeTrackerCard!,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(child: rightColumnBuilder(true)),
                  ],
                )
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      windowControlCard,
                      const SizedBox(height: 14),
                      targetFocusCard,
                      if (routeTrackerCard != null) ...[
                        const SizedBox(height: 14),
                        routeTrackerCard!,
                      ],
                      const SizedBox(height: 14),
                      rightColumnBuilder(false),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
