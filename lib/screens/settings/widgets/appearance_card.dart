import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../models/app_theme_models.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../providers/theme_provider.dart';
import '../theme_studio_screen.dart';
import 'advanced_color_picker_dialog.dart';
import 'settings_helper.dart';

class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key});

  static const List<Color> _accentPresets = [
    Color(0xFF9575CD),
    Color(0xFFE53935),
    Color(0xFF1E88E5),
    Color(0xFF43A047),
    Color(0xFFFF7043),
    Color(0xFF26C6DA),
    Color(0xFFFFB300),
    Color(0xFFD81B60),
  ];

  static const List<Color> _darkBgPresets = [
    Color(0xFF121212),
    Color(0xFF000000), // AMOLED Pure Black
    Color(0xFF0F172A),
    Color(0xFF18181B),
    Color(0xFF0D1512),
    Color(0xFF1C1917),
  ];

  static const List<Color> _lightBgPresets = [
    Color(0xFFF7F7F8),
    Color(0xFFFFFFFF),
    Color(0xFFF0F6FC),
    Color(0xFFFFF8F3),
    Color(0xFFF3F8F4),
    Color(0xFFF3F4F6),
  ];

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final settingsProvider = context.watch<SettingsProvider>();
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final allPresets = [
      ...BuiltInThemePresets.all,
      ...themeProvider.activePresets,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsHelper.buildSectionHeader(
          context,
          t.appearance,
          Icons.palette,
        ),
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ThemeMode selector (System / Light / Dark)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.theme_mode_label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.theme_mode_subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SegmentedButton<ThemeMode>(
                        key: const Key('segmented_theme_mode'),
                        segments: [
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.system,
                            label: Text(t.theme_mode_system),
                            icon: const Icon(Icons.brightness_auto, size: 16),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.light,
                            label: Text(t.theme_mode_light),
                            icon: const Icon(Icons.light_mode, size: 16),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.dark,
                            label: Text(t.theme_mode_dark),
                            icon: const Icon(Icons.dark_mode, size: 16),
                          ),
                        ],
                        selected: {settingsProvider.themeMode},
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            settingsProvider.setThemeMode(selection.first);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // 1-Click Theme Presets
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.theme_presets_title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in allPresets)
                          _PresetChip(
                            preset: preset,
                            isDarkMode: isDarkMode,
                            isActive: themeProvider.activePresetId == preset.id,
                            onTap: () => themeProvider.applyPreset(preset),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Accent Color Swatches
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.choose_accent_color,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildColorList(
                      context,
                      themeProvider,
                      isDarkMode,
                      isBackground: false,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Background Color Swatches (separate Light/Dark palettes)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.choose_bg_color,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.theme_bg_harmonize_hint,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildColorList(
                      context,
                      themeProvider,
                      isDarkMode,
                      isBackground: true,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Material 3 Scheme Variant & Contrast
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.theme_style_title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.theme_style_subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SegmentedButton<AppSchemeVariant>(
                        segments: [
                          ButtonSegment(
                            value: AppSchemeVariant.tonalSpot,
                            label: Text(t.theme_style_tonal),
                          ),
                          ButtonSegment(
                            value: AppSchemeVariant.vibrant,
                            label: Text(t.theme_style_vibrant),
                          ),
                          ButtonSegment(
                            value: AppSchemeVariant.expressive,
                            label: Text(t.theme_style_expressive),
                          ),
                          ButtonSegment(
                            value: AppSchemeVariant.monochrome,
                            label: Text(t.theme_style_monochrome),
                          ),
                        ],
                        selected: {themeProvider.schemeVariant},
                        onSelectionChanged: (sel) {
                          if (sel.isNotEmpty) {
                            themeProvider.setSchemeVariant(sel.first);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      t.theme_contrast_title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SegmentedButton<double>(
                        segments: [
                          ButtonSegment(
                            value: 0.0,
                            label: Text(t.theme_contrast_normal),
                          ),
                          ButtonSegment(
                            value: 0.5,
                            label: Text(t.theme_contrast_medium),
                          ),
                          ButtonSegment(
                            value: 1.0,
                            label: Text(t.theme_contrast_high),
                          ),
                        ],
                        selected: {themeProvider.contrastLevel},
                        onSelectionChanged: (sel) {
                          if (sel.isNotEmpty) {
                            themeProvider.setContrastLevel(sel.first);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Active-theme sync toggle (presets always sync)
              SwitchListTile(
                key: const Key('switch_sync_active_theme'),
                title: Text(t.theme_sync_active_title),
                subtitle: Text(
                  t.theme_sync_active_subtitle,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                value: settingsProvider.syncActiveTheme,
                onChanged: (val) => settingsProvider.setSyncActiveTheme(val),
              ),
              const Divider(height: 1),

              // Bottom actions: Theme Studio + Reset
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 12.0,
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      key: const Key('btn_open_theme_studio'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ThemeStudioScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.tune),
                      label: Text(t.theme_open_studio),
                    ),
                    TextButton.icon(
                      onPressed: () => themeProvider.resetToDefault(),
                      icon: const Icon(Icons.restore),
                      label: Text(t.reset_theme),
                      style: TextButton.styleFrom(
                        foregroundColor: cs.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildColorList(
    BuildContext context,
    ThemeProvider themeProvider,
    bool isDarkMode, {
    required bool isBackground,
  }) {
    final cs = Theme.of(context).colorScheme;
    final activeColor = isBackground
        ? (isDarkMode
              ? themeProvider.darkBackgroundColor
              : themeProvider.lightBackgroundColor)
        : (isDarkMode
              ? themeProvider.darkPrimaryColor
              : themeProvider.lightPrimaryColor);

    final builtIns = isBackground
        ? (isDarkMode ? _darkBgPresets : _lightBgPresets)
        : _accentPresets;
    final customs = isBackground
        ? themeProvider.customBackgroundColors
        : themeProvider.customAccentColors;

    final entries = <({Color color, bool isCustom})>[
      for (final c in builtIns) (color: c, isCustom: false),
      for (final c in customs)
        if (!builtIns.any((b) => b.toARGB32() == c.toARGB32()))
          (color: c, isCustom: true),
    ];

    return Wrap(
      spacing: 10.0,
      runSpacing: 10.0,
      children: [
        for (final entry in entries)
          _SwatchItem(
            color: entry.color,
            isActive: activeColor.toARGB32() == entry.color.toARGB32(),
            isCustom: entry.isCustom,
            isBackground: isBackground,
            onTap: () {
              if (isBackground) {
                themeProvider.updateBackgroundColor(entry.color, isDarkMode);
              } else {
                themeProvider.updateThemeColor(entry.color, isDarkMode);
              }
            },
            onRemove: entry.isCustom
                ? () {
                    if (isBackground) {
                      themeProvider.removeCustomBackgroundColor(entry.color);
                    } else {
                      themeProvider.removeCustomAccentColor(entry.color);
                    }
                  }
                : null,
          ),
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => _showColorPickerDialog(
            context,
            themeProvider,
            isDarkMode,
            isBackground,
          ),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              shape: BoxShape.circle,
              border: Border.all(color: cs.outlineVariant, width: 1.5),
            ),
            child: Icon(Icons.add, color: cs.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Future<void> _showColorPickerDialog(
    BuildContext context,
    ThemeProvider themeProvider,
    bool isDarkMode,
    bool isBackground,
  ) async {
    final initial = isBackground
        ? (isDarkMode
              ? themeProvider.darkBackgroundColor
              : themeProvider.lightBackgroundColor)
        : (isDarkMode
              ? themeProvider.darkPrimaryColor
              : themeProvider.lightPrimaryColor);

    final picked = await AdvancedColorPickerDialog.show(
      context,
      title: isBackground ? t.choose_bg_color : t.choose_accent_color,
      initialColor: initial,
      isDarkMode: isDarkMode,
      showAlpha: false,
    );
    if (picked == null) return;
    if (isBackground) {
      await themeProvider.addCustomBackgroundColor(picked);
      await themeProvider.updateBackgroundColor(picked, isDarkMode);
    } else {
      await themeProvider.addCustomAccentColor(picked);
      await themeProvider.updateThemeColor(picked, isDarkMode);
    }
  }
}

class _PresetChip extends StatelessWidget {
  final CustomThemePreset preset;
  final bool isDarkMode;
  final bool isActive;
  final VoidCallback onTap;

  const _PresetChip({
    required this.preset,
    required this.isDarkMode,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final modePalette = isDarkMode ? preset.dark : preset.light;
    final dotPrimary = Color(
      modePalette.primary ??
          (isDarkMode
              ? ThemeProvider.defaultDarkPrimary.toARGB32()
              : ThemeProvider.defaultLightPrimary.toARGB32()),
    );
    final dotBg = Color(
      modePalette.scaffoldBackground ??
          (isDarkMode
              ? ThemeProvider.defaultDarkBg.toARGB32()
              : ThemeProvider.defaultLightBg.toARGB32()),
    );

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? cs.primaryContainer.withValues(alpha: 0.65)
              : cs.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? cs.primary : cs.outlineVariant,
            width: isActive ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: dotPrimary,
                shape: BoxShape.circle,
                border: Border.all(color: cs.outlineVariant),
              ),
            ),
            const SizedBox(width: 4),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: dotBg,
                shape: BoxShape.circle,
                border: Border.all(color: cs.outlineVariant),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              preset.name,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? cs.onPrimaryContainer : cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwatchItem extends StatelessWidget {
  final Color color;
  final bool isActive;
  final bool isCustom;
  final bool isBackground;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _SwatchItem({
    required this.color,
    required this.isActive,
    required this.isCustom,
    required this.isBackground,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hexKey = color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();
    final kind = isBackground ? 'bg' : 'accent';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          onLongPress: onRemove,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: isActive ? cs.onSurface : cs.outlineVariant,
                width: isActive ? 3 : 1,
              ),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: isActive
                ? Icon(
                    Icons.check,
                    size: 20,
                    color: color.computeLuminance() > 0.5
                        ? Colors.black
                        : Colors.white,
                  )
                : null,
          ),
        ),
        if (isCustom && onRemove != null)
          Positioned(
            top: -4,
            right: -4,
            child: Tooltip(
              message: t.theme_remove_custom_color,
              child: InkWell(
                key: Key('remove_${kind}_color_$hexKey'),
                onTap: onRemove,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: cs.error,
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.surface, width: 1.5),
                  ),
                  child: Icon(Icons.close, size: 11, color: cs.onError),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
