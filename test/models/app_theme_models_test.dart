import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/models/app_theme_models.dart';

void main() {
  group('ThemePaletteOverrides', () {
    test('defaults to all null (auto harmonization)', () {
      const overrides = ThemePaletteOverrides();
      expect(overrides.isEmpty, isTrue);
      expect(overrides.primary, isNull);
      expect(overrides.onPrimary, isNull);
      expect(overrides.secondary, isNull);
      expect(overrides.tertiary, isNull);
      expect(overrides.scaffoldBackground, isNull);
      expect(overrides.surface, isNull);
      expect(overrides.appBarBackground, isNull);
      expect(overrides.onSurface, isNull);
      expect(overrides.outline, isNull);
      expect(overrides.error, isNull);
      expect(overrides.toJson(), isEmpty);
    });

    test('JSON round-trip preserves all overridden tokens', () {
      const overrides = ThemePaletteOverrides(
        primary: 0xFF9575CD,
        onPrimary: 0xFF121218,
        secondary: 0xFF7E57C2,
        tertiary: 0xFF26A69A,
        scaffoldBackground: 0xFF000000,
        surface: 0xFF0C0C10,
        appBarBackground: 0xFF050507,
        onSurface: 0xFFF5F7FA,
        outline: 0xFF2A2A35,
        error: 0xFFFF5252,
        primaryButton: 0xFF00BCD4,
        fab: 0xFFFF9800,
        activeToggle: 0xFF4CAF50,
        progressBar: 0xFFE91E63,
        selectedChip: 0xFF673AB7,
      );

      final restored = ThemePaletteOverrides.fromJson(overrides.toJson());
      expect(restored, equals(overrides));
      expect(restored.isEmpty, isFalse);
    });

    test('copyWithToken updates single token and clears with null', () {
      const initial = ThemePaletteOverrides(primary: 0xFFE53935);
      final updated = initial.copyWithToken(ThemeColorToken.surface, 0xFF111111);
      expect(updated.primary, 0xFFE53935);
      expect(updated.surface, 0xFF111111);

      final cleared = updated.copyWithToken(ThemeColorToken.primary, null);
      expect(cleared.primary, isNull);
      expect(cleared.surface, 0xFF111111);
    });

    test('fromJson ignores invalid/non-numeric token values', () {
      final parsed = ThemePaletteOverrides.fromJson({
        'primary': 'not-an-int',
        'surface': 0xFF101014,
        'error': 3.14,
        'outline': null,
      });
      expect(parsed.primary, isNull);
      expect(parsed.surface, 0xFF101014);
      expect(parsed.error, isNull);
      expect(parsed.outline, isNull);
    });
  });

  group('SemanticColorOverrides', () {
    test('JSON round-trip preserves caught, shiny, alpha overrides', () {
      const semantic = SemanticColorOverrides(
        caught: 0xFF2E7D32,
        shiny: 0xFFFFD54F,
        alpha: 0xFFD50000,
      );
      expect(SemanticColorOverrides.fromJson(semantic.toJson()), semantic);
    });

    test('defaults to empty', () {
      const semantic = SemanticColorOverrides();
      expect(semantic.isEmpty, isTrue);
      expect(semantic.toJson(), isEmpty);
    });
  });

  group('CustomThemePreset & BuiltInThemePresets', () {
    test('contains all 6 built-in presets with unique ids', () {
      const presets = BuiltInThemePresets.all;
      expect(presets.length, 6);
      final ids = presets.map((p) => p.id).toSet();
      expect(ids.length, 6);
      expect(ids, containsAll([
        'masterball',
        'pokeball',
        'amoled',
        'rotom',
        'emerald',
        'ocean',
      ]));
      for (final p in presets) {
        expect(p.builtIn, isTrue);
        expect(p.name.trim(), isNotEmpty);
      }
      final amoled = BuiltInThemePresets.findById('amoled');
      expect(amoled?.dark.scaffoldBackground, 0xFF000000);
    });

    test('JSON round-trip preserves full preset metadata and overrides', () {
      const preset = CustomThemePreset(
        id: 'custom_test_1',
        name: 'Midnight Umbreon',
        updatedAt: '2026-12-27T20:00:00.000Z',
        isDeleted: false,
        light: ThemePaletteOverrides(
          primary: 0xFF1E88E5,
          scaffoldBackground: 0xFFF0F6FC,
        ),
        dark: ThemePaletteOverrides(
          primary: 0xFFFFD54F,
          scaffoldBackground: 0xFF0A0E17,
          surface: 0xFF141B2D,
        ),
        semantic: SemanticColorOverrides(shiny: 0xFF00E5FF),
        schemeVariant: 'vibrant',
        contrastLevel: 0.5,
      );

      final restored = CustomThemePreset.fromJson(preset.toJson());
      expect(restored.id, preset.id);
      expect(restored.name, preset.name);
      expect(restored.updatedAt, preset.updatedAt);
      expect(restored.isDeleted, isFalse);
      expect(restored.light, preset.light);
      expect(restored.dark, preset.dark);
      expect(restored.semantic, preset.semantic);
      expect(restored.schemeVariant, 'vibrant');
      expect(restored.contrastLevel, 0.5);
      expect(restored.builtIn, isFalse);
    });

    test('fromJson sanitizes invalid schemeVariant and out-of-range contrastLevel', () {
      final restored = CustomThemePreset.fromJson({
        'id': 'sanitized',
        'name': 'Bad',
        'schemeVariant': 'unknown_variant',
        'contrastLevel': 99.0,
      });
      expect(restored.schemeVariant, 'tonalSpot');
      expect(restored.contrastLevel, 1.0);
      expect(restored.updatedAt, isNotEmpty);
    });
  });

  group('ThemeShareCodec', () {
    const sample = CustomThemePreset(
      id: 'share_1',
      name: 'Rotom Custom',
      updatedAt: '2026-12-27T21:00:00.000Z',
      light: ThemePaletteOverrides(primary: 0xFFFF7043),
      dark: ThemePaletteOverrides(
        primary: 0xFFFF8A65,
        scaffoldBackground: 0xFF0F172A,
      ),
      semantic: SemanticColorOverrides(caught: 0xFF00C853),
      schemeVariant: 'expressive',
      contrastLevel: 0.5,
    );

    test('encodePreset produces pktheme1 share code that decodes back accurately', () {
      final code = ThemeShareCodec.encodePreset(sample);
      expect(code, startsWith('pktheme1:'));
      final decoded = ThemeShareCodec.decodePreset(code);
      expect(decoded.name, sample.name);
      expect(decoded.light, sample.light);
      expect(decoded.dark, sample.dark);
      expect(decoded.semantic, sample.semantic);
      expect(decoded.schemeVariant, 'expressive');
      expect(decoded.contrastLevel, 0.5);
      expect(decoded.builtIn, isFalse);
      expect(decoded.isDeleted, isFalse);
    });

    test('decodePreset also accepts raw JSON object with optional whitespace', () {
      final rawJson = '  ${ThemeShareCodec.encodePresetJson(sample)}  ';
      final decoded = ThemeShareCodec.decodePreset(rawJson);
      expect(decoded.name, sample.name);
      expect(decoded.dark.scaffoldBackground, 0xFF0F172A);
    });

    test('decodePreset throws FormatException on invalid inputs', () {
      expect(() => ThemeShareCodec.decodePreset(''), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('   '), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('pktheme1:!!!invalid!!!'), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('pktheme2:abc'), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('{bad json'), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('[1,2,3]'), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('{"v": 99, "name": "Future"}'), throwsFormatException);
      expect(() => ThemeShareCodec.decodePreset('{"v": 1}'), throwsFormatException);
    });
  });

  group('ColorInputParser', () {
    test('parses valid HEX formats (#RGB, #RRGGBB, #AARRGGBB, without #)', () {
      expect(ColorInputParser.tryParse('#9575CD'), const Color(0xFF9575CD));
      expect(ColorInputParser.tryParse('9575cd'), const Color(0xFF9575CD));
      expect(ColorInputParser.tryParse('#f0a'), const Color(0xFFFF00AA));
      expect(ColorInputParser.tryParse('#80112233'), const Color(0x80112233));
      expect(ColorInputParser.tryParse('  #FFFFFF  '), const Color(0xFFFFFFFF));
    });

    test('parses valid rgb() and rgba() formats', () {
      expect(ColorInputParser.tryParse('rgb(229, 57, 53)'), const Color(0xFFE53935));
      expect(ColorInputParser.tryParse('rgba(255, 0, 128, 1)'), const Color(0xFFFF0080));
      expect(ColorInputParser.tryParse('rgba(0, 0, 0, 0.5)'), const Color(0x80000000));
      expect(ColorInputParser.tryParse('rgba(255,255,255,0)'), const Color(0x00FFFFFF));
    });

    test('rejects invalid HEX and out-of-range RGBA inputs', () {
      expect(ColorInputParser.tryParse(''), isNull);
      expect(ColorInputParser.tryParse('#ZZZZZZ'), isNull);
      expect(ColorInputParser.tryParse('#12345'), isNull);
      expect(ColorInputParser.tryParse('rgb(300, 0, 0)'), isNull);
      expect(ColorInputParser.tryParse('rgba(10, 20, 30, 1.5)'), isNull);
      expect(ColorInputParser.tryParse('rgba(-1, 20, 30, 1)'), isNull);
      expect(ColorInputParser.tryParse('not-a-color'), isNull);
    });

    test('formats Color to HEX and RGBA strings', () {
      expect(ColorInputParser.toHex(const Color(0xFF9575CD)), '#9575CD');
      expect(
        ColorInputParser.toHex(const Color(0x809575CD), includeAlpha: true),
        '#809575CD',
      );
      expect(
        ColorInputParser.toRgba(const Color(0x80FF0080)),
        'rgba(255, 0, 128, 0.50)',
      );
    });
  });
}
