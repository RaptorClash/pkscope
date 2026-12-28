import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/app_theme_models.dart';

/// Theme extension providing game-status colors (caught, shiny, alpha).
///
/// Defaults match classic Pokémon indicators in normal mode and can be
/// optionally overridden inside the Advanced Theme Studio.
class PkScopeSemanticColors extends ThemeExtension<PkScopeSemanticColors> {
  final Color caught;
  final Color shiny;
  final Color alpha;

  const PkScopeSemanticColors({
    required this.caught,
    required this.shiny,
    required this.alpha,
  });

  static const PkScopeSemanticColors lightDefaults = PkScopeSemanticColors(
    caught: Color(0xFF4CAF50),
    shiny: Color(0xFFFFB300),
    alpha: Color(0xFFE53935),
  );

  static const PkScopeSemanticColors darkDefaults = PkScopeSemanticColors(
    caught: Color(0xFF4CAF50),
    shiny: Color(0xFFFFB300),
    alpha: Color(0xFFE53935),
  );

  static PkScopeSemanticColors of(BuildContext context) {
    final ext = Theme.of(context).extension<PkScopeSemanticColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? darkDefaults
        : lightDefaults;
  }

  static PkScopeSemanticColors fromOverrides(
    SemanticColorOverrides overrides,
    Brightness brightness,
  ) {
    final base =
        brightness == Brightness.dark ? darkDefaults : lightDefaults;
    return PkScopeSemanticColors(
      caught: overrides.caught != null ? Color(overrides.caught!) : base.caught,
      shiny: overrides.shiny != null ? Color(overrides.shiny!) : base.shiny,
      alpha: overrides.alpha != null ? Color(overrides.alpha!) : base.alpha,
    );
  }

  @override
  PkScopeSemanticColors copyWith({
    Color? caught,
    Color? shiny,
    Color? alpha,
  }) {
    return PkScopeSemanticColors(
      caught: caught ?? this.caught,
      shiny: shiny ?? this.shiny,
      alpha: alpha ?? this.alpha,
    );
  }

  @override
  PkScopeSemanticColors lerp(
    covariant ThemeExtension<PkScopeSemanticColors>? other,
    double t,
  ) {
    if (other is! PkScopeSemanticColors) return this;
    return PkScopeSemanticColors(
      caught: Color.lerp(caught, other.caught, t) ?? caught,
      shiny: Color.lerp(shiny, other.shiny, t) ?? shiny,
      alpha: Color.lerp(alpha, other.alpha, t) ?? alpha,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PkScopeSemanticColors &&
            other.caught == caught &&
            other.shiny == shiny &&
            other.alpha == alpha;
  }

  @override
  int get hashCode => Object.hash(caught, shiny, alpha);
}

/// Builds harmonized Material 3 [ThemeData] from PKScope overrides and presets.
abstract final class PkScopeThemeBuilder {
  static const Color defaultLightPrimary = Color(0xFFE53935);
  static const Color defaultDarkPrimary = Color(0xFF9575CD);
  static const Color defaultLightBg = Color(0xFFF7F7F8);
  static const Color defaultDarkBg = Color(0xFF121212);

  /// Computes the WCAG 2.1 contrast ratio between two opaque colors (1.0 – 21.0).
  static double contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Picks the higher-contrast foreground color (near-black vs white) for [bg].
  static Color bestOnColor(Color bg) {
    const darkInk = Color(0xFF121218);
    const lightInk = Color(0xFFFFFFFF);
    return contrastRatio(bg, darkInk) >= contrastRatio(bg, lightInk)
        ? darkInk
        : lightInk;
  }

  static Color _mix(Color base, Color target, double amount) {
    return Color.lerp(base, target, amount.clamp(0.0, 1.0)) ?? base;
  }

  static ThemeData buildThemeData({
    required Brightness brightness,
    ThemePaletteOverrides overrides = const ThemePaletteOverrides(),
    SemanticColorOverrides semantic = const SemanticColorOverrides(),
    DynamicSchemeVariant variant = DynamicSchemeVariant.tonalSpot,
    double contrastLevel = 0.0,
  }) {
    final isDark = brightness == Brightness.dark;
    final clampedContrast = contrastLevel.clamp(0.0, 1.0);

    final seedPrimary = Color(
      overrides.primary ??
          (isDark ? defaultDarkPrimary.toARGB32() : defaultLightPrimary.toARGB32()),
    );
    final scaffoldBg = Color(
      overrides.scaffoldBackground ??
          (isDark ? defaultDarkBg.toARGB32() : defaultLightBg.toARGB32()),
    );

    final baseScheme = ColorScheme.fromSeed(
      seedColor: seedPrimary,
      brightness: brightness,
      dynamicSchemeVariant: variant,
      contrastLevel: clampedContrast,
    );

    // Harmonize container/card/dialog/appBar tones with scaffoldBackground.
    final isAmoled = isDark && scaffoldBg.computeLuminance() < 0.002;
    final mixTarget = isDark ? Colors.white : Colors.black;

    final autoSurface = isDark
        ? (isAmoled
              ? const Color(0xFF0A0A0E)
              : _mix(scaffoldBg, mixTarget, 0.05))
        : _mix(scaffoldBg, Colors.white, 0.92);

    final effectiveCardSurface = overrides.surface != null
        ? Color(overrides.surface!)
        : autoSurface;

    final effectiveAppBar = overrides.appBarBackground != null
        ? Color(overrides.appBarBackground!)
        : (isDark
              ? (isAmoled
                    ? const Color(0xFF050507)
                    : _mix(scaffoldBg, mixTarget, 0.03))
              : _mix(scaffoldBg, Colors.white, 0.72));

    final useDerivedPrimary =
        variant == DynamicSchemeVariant.monochrome || clampedContrast > 0.0;
    final effectivePrimary = (overrides.primary != null && !useDerivedPrimary)
        ? Color(overrides.primary!)
        : baseScheme.primary;
    final effectiveOnPrimary = overrides.onPrimary != null
        ? Color(overrides.onPrimary!)
        : ((overrides.primary != null && !useDerivedPrimary)
              ? bestOnColor(effectivePrimary)
              : baseScheme.onPrimary);

    final effectiveSecondary = overrides.secondary != null
        ? Color(overrides.secondary!)
        : baseScheme.secondary;
    final effectiveOnSecondary = overrides.secondary != null
        ? bestOnColor(effectiveSecondary)
        : baseScheme.onSecondary;

    final effectiveTertiary = overrides.tertiary != null
        ? Color(overrides.tertiary!)
        : baseScheme.tertiary;
    final effectiveOnTertiary = overrides.tertiary != null
        ? bestOnColor(effectiveTertiary)
        : baseScheme.onTertiary;

    final effectiveOnSurface = overrides.onSurface != null
        ? Color(overrides.onSurface!)
        : baseScheme.onSurface;

    final effectiveOutline = overrides.outline != null
        ? Color(overrides.outline!)
        : (isAmoled ? const Color(0xFF22242C) : baseScheme.outline);

    final effectiveError =
        overrides.error != null ? Color(overrides.error!) : baseScheme.error;
    final effectiveOnError = overrides.error != null
        ? bestOnColor(effectiveError)
        : baseScheme.onError;

    final containerLowest = isDark ? scaffoldBg : Colors.white;
    final containerLow = isDark
        ? _mix(scaffoldBg, mixTarget, isAmoled ? 0.03 : 0.04)
        : _mix(scaffoldBg, Colors.white, 0.55);
    final container = effectiveCardSurface;
    final containerHigh = isDark
        ? _mix(effectiveCardSurface, mixTarget, isAmoled ? 0.06 : 0.06)
        : _mix(scaffoldBg, mixTarget, 0.04);
    final containerHighest = isDark
        ? _mix(effectiveCardSurface, mixTarget, isAmoled ? 0.10 : 0.10)
        : _mix(scaffoldBg, mixTarget, 0.08);

    final scheme = baseScheme.copyWith(
      primary: effectivePrimary,
      onPrimary: effectiveOnPrimary,
      secondary: effectiveSecondary,
      onSecondary: effectiveOnSecondary,
      tertiary: effectiveTertiary,
      onTertiary: effectiveOnTertiary,
      surface: scaffoldBg,
      onSurface: effectiveOnSurface,
      surfaceContainerLowest: containerLowest,
      surfaceContainerLow: containerLow,
      surfaceContainer: container,
      surfaceContainerHigh: containerHigh,
      surfaceContainerHighest: containerHighest,
      outline: effectiveOutline,
      outlineVariant: isAmoled
          ? const Color(0xFF1A1C23)
          : baseScheme.outlineVariant,
      error: effectiveError,
      onError: effectiveOnError,
    );

    final semanticExt =
        PkScopeSemanticColors.fromOverrides(semantic, brightness);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: AppBarTheme(
        backgroundColor: effectiveAppBar,
        foregroundColor: effectiveOnSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: effectiveCardSurface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? containerHigh : effectiveCardSurface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? containerHigh : effectiveCardSurface,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: effectiveAppBar,
        surfaceTintColor: Colors.transparent,
      ),
      elevatedButtonTheme: overrides.primaryButton != null
          ? ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: Color(overrides.primaryButton!),
                foregroundColor: bestOnColor(Color(overrides.primaryButton!)),
              ),
            )
          : null,
      floatingActionButtonTheme: overrides.fab != null
          ? FloatingActionButtonThemeData(
              backgroundColor: Color(overrides.fab!),
              foregroundColor: bestOnColor(Color(overrides.fab!)),
            )
          : null,
      switchTheme: overrides.activeToggle != null
          ? SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return bestOnColor(Color(overrides.activeToggle!));
                }
                return null;
              }),
              trackColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return Color(overrides.activeToggle!);
                }
                return null;
              }),
            )
          : null,
      checkboxTheme: overrides.activeToggle != null
          ? CheckboxThemeData(
              fillColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return Color(overrides.activeToggle!);
                }
                return null;
              }),
              checkColor: WidgetStateProperty.all(
                bestOnColor(Color(overrides.activeToggle!)),
              ),
            )
          : null,
      progressIndicatorTheme: overrides.progressBar != null
          ? ProgressIndicatorThemeData(
              color: Color(overrides.progressBar!),
            )
          : null,
      chipTheme: overrides.selectedChip != null
          ? ChipThemeData(
              selectedColor: Color(overrides.selectedChip!),
              secondaryLabelStyle: TextStyle(
                color: bestOnColor(Color(overrides.selectedChip!)),
              ),
              checkmarkColor: bestOnColor(Color(overrides.selectedChip!)),
            )
          : null,
      extensions: [semanticExt],
    );
  }
}
