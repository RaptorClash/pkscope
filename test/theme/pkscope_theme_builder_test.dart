import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/models/app_theme_models.dart';
import 'package:pkscope/theme/pkscope_theme_builder.dart';

void main() {
  group('PkScopeSemanticColors', () {
    test('defaults match classic Pokemon game colors', () {
      expect(PkScopeSemanticColors.lightDefaults.caught, const Color(0xFF4CAF50));
      expect(PkScopeSemanticColors.lightDefaults.shiny, const Color(0xFFFFB300));
      expect(PkScopeSemanticColors.lightDefaults.alpha, const Color(0xFFE53935));

      expect(PkScopeSemanticColors.darkDefaults.caught, const Color(0xFF4CAF50));
      expect(PkScopeSemanticColors.darkDefaults.shiny, const Color(0xFFFFB300));
      expect(PkScopeSemanticColors.darkDefaults.alpha, const Color(0xFFE53935));
    });

    test('copyWith and lerp work cleanly', () {
      const a = PkScopeSemanticColors.darkDefaults;
      final b = a.copyWith(caught: const Color(0xFF00E5FF));
      expect(b.caught, const Color(0xFF00E5FF));
      expect(b.shiny, a.shiny);

      final mid = a.lerp(b, 0.5);
      expect(mid.caught, Color.lerp(a.caught, b.caught, 0.5));
      expect(a.lerp(null, 0.5), a);
    });
  });

  group('PkScopeThemeBuilder', () {
    test('harmonizes AMOLED pure black surfaces across cards, dialogs, sheets and AppBar', () {
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: const ThemePaletteOverrides(
          primary: 0xFF26C6DA,
          scaffoldBackground: 0xFF000000,
        ),
      );

      expect(theme.useMaterial3, isTrue);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.colorScheme.surface, const Color(0xFF000000));
      expect(theme.cardTheme.color!.computeLuminance(), lessThan(0.01));
      expect(theme.dialogTheme.backgroundColor!.computeLuminance(), lessThan(0.02));
      expect(theme.bottomSheetTheme.backgroundColor!.computeLuminance(), lessThan(0.02));
      expect(theme.appBarTheme.backgroundColor!.computeLuminance(), lessThan(0.01));
      expect(theme.colorScheme.surfaceContainerHigh.computeLuminance(), lessThan(0.03));
    });

    test('harmonizes light mode cards and appBar smoothly with tinted background', () {
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.light,
        overrides: const ThemePaletteOverrides(
          primary: 0xFF1E88E5,
          scaffoldBackground: 0xFFF0F6FC,
        ),
      );

      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF0F6FC));
      expect(theme.cardTheme.color, isNotNull);
      expect(theme.cardTheme.color!.computeLuminance(), greaterThan(0.9));
      expect(theme.appBarTheme.backgroundColor, isNotNull);
    });

    test('applies explicit overrides for all tokens and auto-computes WCAG onPrimary', () {
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: const ThemePaletteOverrides(
          primary: 0xFFFFEB3B, // Very bright yellow -> dark onPrimary
          secondary: 0xFF00E5FF,
          tertiary: 0xFFFF4081,
          scaffoldBackground: 0xFF0A0A0A,
          surface: 0xFF141418,
          appBarBackground: 0xFF101015,
          onSurface: 0xFFF8FAFC,
          outline: 0xFF334155,
          error: 0xFFFF5252,
        ),
        semantic: const SemanticColorOverrides(
          caught: 0xFF00E676,
          shiny: 0xFFFFD600,
          alpha: 0xFFFF1744,
        ),
      );

      expect(theme.colorScheme.primary, const Color(0xFFFFEB3B));
      expect(theme.colorScheme.onPrimary.computeLuminance(), lessThan(0.1));
      expect(theme.colorScheme.secondary, const Color(0xFF00E5FF));
      expect(theme.colorScheme.tertiary, const Color(0xFFFF4081));
      expect(theme.scaffoldBackgroundColor, const Color(0xFF0A0A0A));
      expect(theme.cardTheme.color, const Color(0xFF141418));
      expect(theme.appBarTheme.backgroundColor, const Color(0xFF101015));
      expect(theme.colorScheme.onSurface, const Color(0xFFF8FAFC));
      expect(theme.colorScheme.outline, const Color(0xFF334155));
      expect(theme.colorScheme.error, const Color(0xFFFF5252));

      final ext = theme.extension<PkScopeSemanticColors>()!;
      expect(ext.caught, const Color(0xFF00E676));
      expect(ext.shiny, const Color(0xFFFFD600));
      expect(ext.alpha, const Color(0xFFFF1744));
    });

    test('honors explicit onPrimary override', () {
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: const ThemePaletteOverrides(
          primary: 0xFF9575CD,
          onPrimary: 0xFF000000,
        ),
      );
      expect(theme.colorScheme.onPrimary, const Color(0xFF000000));
    });

    test('supports DynamicSchemeVariant and contrastLevel', () {
      final tonal = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: const ThemePaletteOverrides(primary: 0xFF9575CD),
        variant: DynamicSchemeVariant.tonalSpot,
        contrastLevel: 0.0,
      );
      final mono = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: const ThemePaletteOverrides(primary: 0xFF9575CD),
        variant: DynamicSchemeVariant.monochrome,
        contrastLevel: 1.0,
      );
      expect(mono.colorScheme.primary, isNot(equals(tonal.colorScheme.primary)));
    });

    test('computes accurate WCAG contrast ratios', () {
      final bw = PkScopeThemeBuilder.contrastRatio(Colors.black, Colors.white);
      expect(bw, closeTo(21.0, 0.1));
      final same = PkScopeThemeBuilder.contrastRatio(Colors.red, Colors.red);
      expect(same, closeTo(1.0, 0.001));
    });

    test('applies optional granular component & button overrides', () {
      final theme = PkScopeThemeBuilder.buildThemeData(
        brightness: Brightness.dark,
        overrides: const ThemePaletteOverrides(
          primaryButton: 0xFF00BCD4,
          fab: 0xFFFF9800,
          activeToggle: 0xFF4CAF50,
          progressBar: 0xFFE91E63,
          selectedChip: 0xFF673AB7,
        ),
      );

      expect(
        theme.elevatedButtonTheme.style?.backgroundColor?.resolve({}),
        const Color(0xFF00BCD4),
      );
      expect(
        theme.floatingActionButtonTheme.backgroundColor,
        const Color(0xFFFF9800),
      );
      expect(
        theme.switchTheme.trackColor?.resolve({WidgetState.selected}),
        const Color(0xFF4CAF50),
      );
      expect(
        theme.checkboxTheme.fillColor?.resolve({WidgetState.selected}),
        const Color(0xFF4CAF50),
      );
      expect(theme.progressIndicatorTheme.color, const Color(0xFFE91E63));
      expect(theme.chipTheme.selectedColor, const Color(0xFF673AB7));
    });
  });
}
