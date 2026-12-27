import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/models/app_theme_models.dart';
import 'package:pkscope/providers/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeProvider Legacy Compatibility Tests', () {
    late ThemeProvider themeProvider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      themeProvider = ThemeProvider();
      await themeProvider.initialized;
    });

    test('Initialzustand besitzt die korrekten Standardfarben für Light und Dark', () {
      expect(themeProvider.lightPrimaryColor, equals(const Color(0xFFE53935)));
      expect(themeProvider.darkPrimaryColor, equals(const Color(0xFF9575CD)));
      expect(themeProvider.customColors, isEmpty);
    });

    test('updateThemeColor ändert die Primärfarbe für Light/Dark Mode', () async {
      await themeProvider.updateThemeColor(Colors.blue, false);
      expect(themeProvider.lightPrimaryColor.toARGB32(), equals(Colors.blue.toARGB32()));

      await themeProvider.updateThemeColor(Colors.purple, true);
      expect(themeProvider.darkPrimaryColor.toARGB32(), equals(Colors.purple.toARGB32()));
    });

    test('addCustomColor fügt neue Farbe hinzu und vermeidet Duplikate', () async {
      const customColor = Color(0xFF123456);
      await themeProvider.addCustomColor(customColor);
      expect(themeProvider.customColors.length, equals(1));
      await themeProvider.addCustomColor(customColor);
      expect(themeProvider.customColors.length, equals(1));
    });

    test('resetToDefault setzt aktive Farbe zurück, behält aber die Custom-Palette', () async {
      await themeProvider.updateThemeColor(Colors.green, false);
      await themeProvider.addCustomColor(const Color(0xFF123456));
      await themeProvider.resetToDefault();
      expect(themeProvider.lightPrimaryColor, equals(const Color(0xFFE53935)));
      expect(themeProvider.customColors, contains(const Color(0xFF123456)));
    });
  });

  group('ThemeProvider Extended Customization & Sync', () {
    test('loads legacy SharedPreferences keys and migrates customColors', () async {
      SharedPreferences.setMockInitialValues({
        'lightPrimary': 0xFF1E88E5,
        'darkPrimary': 0xFF26C6DA,
        'lightBg': 0xFFF0F6FC,
        'darkBg': 0xFF000000,
        'customColors': [0xFFEC4899.toString()],
      });

      final provider = ThemeProvider();
      await provider.initialized;

      expect(provider.lightPrimaryColor, const Color(0xFF1E88E5));
      expect(provider.darkPrimaryColor, const Color(0xFF26C6DA));
      expect(provider.lightBackgroundColor, const Color(0xFFF0F6FC));
      expect(provider.darkBackgroundColor, const Color(0xFF000000));
      expect(provider.customAccentColors, contains(const Color(0xFFEC4899)));
      expect(provider.customColors, contains(const Color(0xFFEC4899)));
    });

    test('supports separate custom accent & background colors with removal', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await provider.initialized;

      await provider.addCustomAccentColor(const Color(0xFFAA00FF));
      await provider.addCustomBackgroundColor(const Color(0xFF0D1117));
      expect(provider.customAccentColors, [const Color(0xFFAA00FF)]);
      expect(provider.customBackgroundColors, [const Color(0xFF0D1117)]);

      await provider.removeCustomAccentColor(const Color(0xFFAA00FF));
      await provider.removeCustomBackgroundColor(const Color(0xFF0D1117));
      expect(provider.customAccentColors, isEmpty);
      expect(provider.customBackgroundColors, isEmpty);
    });

    test('updates and resets individual tokens per brightness and semantic colors', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await provider.initialized;

      await provider.setTokenOverride(
        isDarkMode: true,
        token: ThemeColorToken.surface,
        color: const Color(0xFF112233),
      );
      expect(provider.darkOverrides.surface, 0xFF112233);
      expect(provider.activePresetId, isNull);

      await provider.setTokenOverride(
        isDarkMode: true,
        token: ThemeColorToken.surface,
        color: null,
      );
      expect(provider.darkOverrides.surface, isNull);

      await provider.setSemanticOverride(
        SemanticColorToken.shiny,
        const Color(0xFF00E5FF),
      );
      expect(provider.semanticOverrides.shiny, 0xFF00E5FF);

      await provider.setSchemeVariant(AppSchemeVariant.vibrant);
      await provider.setContrastLevel(0.5);
      expect(provider.schemeVariant, AppSchemeVariant.vibrant);
      expect(provider.contrastLevel, 0.5);
    });

    test('custom preset CRUD with tombstones and applyPreset', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await provider.initialized;

      var mutationCount = 0;
      provider.onThemeMutation = () => mutationCount++;

      await provider.applyPreset(BuiltInThemePresets.findById('amoled')!);
      expect(provider.activePresetId, 'amoled');
      expect(provider.darkBackgroundColor, const Color(0xFF000000));
      expect(mutationCount, greaterThan(0));

      final saved = await provider.saveCustomPreset(name: 'My Stealth');
      expect(provider.activePresets.length, 1);
      expect(saved.name, 'My Stealth');
      expect(provider.activePresetId, saved.id);

      await provider.renameCustomPreset(saved.id, 'Night Stealth');
      expect(provider.activePresets.first.name, 'Night Stealth');

      await provider.deleteCustomPreset(saved.id);
      expect(provider.activePresets, isEmpty);
      // Tombstone retained for sync
      expect(provider.allPresetsIncludingDeleted.first.isDeleted, isTrue);
    });

    test('mergeSyncPayload always merges presets and respects applyActiveTheme flag', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await provider.initialized;

      await provider.updateThemeColor(const Color(0xFFE53935), true);

      final remotePayload = {
        'custom_presets': [
          {
            'id': 'remote_p1',
            'name': 'Remote Theme',
            'updatedAt': '2026-12-27T22:00:00.000Z',
            'isDeleted': false,
            'light': {'primary': 0xFF1E88E5},
            'dark': {'primary': 0xFF42A5F5, 'scaffoldBackground': 0xFF0D1624},
            'semantic': {},
            'schemeVariant': 'expressive',
            'contrastLevel': 0.5,
          },
        ],
        'active_theme': {
          'updatedAt': '2099-01-01T00:00:00.000Z',
          'activePresetId': 'ocean',
          'light': {'primary': 0xFF1E88E5},
          'dark': {'primary': 0xFF42A5F5, 'scaffoldBackground': 0xFF0D1624},
          'semantic': {},
          'schemeVariant': 'expressive',
          'contrastLevel': 0.5,
        },
      };

      // When applyActiveTheme is false, presets still merge but active colors stay local
      await provider.mergeSyncPayload(remotePayload, applyActiveTheme: false);
      expect(provider.activePresets.map((p) => p.id), contains('remote_p1'));
      expect(provider.darkPrimaryColor, const Color(0xFFE53935));

      // When applyActiveTheme is true and remote is newer, active theme updates
      await provider.mergeSyncPayload(remotePayload, applyActiveTheme: true);
      expect(provider.darkPrimaryColor, const Color(0xFF42A5F5));
      expect(provider.darkBackgroundColor, const Color(0xFF0D1624));
      expect(provider.schemeVariant, AppSchemeVariant.expressive);
      expect(provider.contrastLevel, 0.5);

      // Tombstone with newer timestamp deletes preset
      await provider.mergeSyncPayload({
        'custom_presets': [
          {
            'id': 'remote_p1',
            'name': 'Remote Theme',
            'updatedAt': '2099-01-01T00:00:00.000Z',
            'isDeleted': true,
          },
        ],
      }, applyActiveTheme: false);
      expect(provider.activePresets, isEmpty);
    });

    test('exportSyncPayload omits active_theme when includeActiveTheme is false', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await provider.initialized;

      await provider.saveCustomPreset(name: 'Sync Test');
      final withoutActive = provider.exportSyncPayload(includeActiveTheme: false);
      expect(withoutActive.containsKey('custom_presets'), isTrue);
      expect(withoutActive.containsKey('active_theme'), isFalse);

      final withActive = provider.exportSyncPayload(includeActiveTheme: true);
      expect(withActive.containsKey('custom_presets'), isTrue);
      expect(withActive.containsKey('active_theme'), isTrue);
    });

    test('mergeSyncPayload awaits initialization before merging so saved local state is preserved', () async {
      SharedPreferences.setMockInitialValues({
        'themeCustomPresets': jsonEncode([
          {
            'id': 'p_local',
            'name': 'Local Preset',
            'updatedAt': '2026-12-27T20:00:00.000Z',
            'isDeleted': false,
          },
        ]),
        'themeDarkOverrides': jsonEncode({'primary': 0xFF00BCD4}),
        'themeActiveUpdatedAt': '2026-12-27T20:00:00.000Z',
      });

      final provider = ThemeProvider();
      await provider.mergeSyncPayload({
        'custom_presets': [
          {
            'id': 'p_remote',
            'name': 'Remote',
            'updatedAt': '2026-12-27T21:00:00.000Z',
            'isDeleted': false,
          },
        ],
        'active_theme': {
          'updatedAt': '2026-12-27T10:00:00.000Z',
          'dark': {'primary': 0xFFE53935},
        },
      }, applyActiveTheme: true);

      expect(
        provider.activePresets.map((p) => p.id),
        containsAll(['p_local', 'p_remote']),
      );
      expect(provider.darkOverrides.primary, 0xFF00BCD4);
    });

    test('setTokenOverride awaits initialization and does not wipe saved overrides', () async {
      SharedPreferences.setMockInitialValues({
        'themeDarkOverrides': jsonEncode({'surface': 0xFF112233}),
      });

      final provider = ThemeProvider();
      await provider.setTokenOverride(
        isDarkMode: true,
        token: ThemeColorToken.primary,
        color: const Color(0xFF42A5F5),
      );

      expect(provider.darkOverrides.surface, 0xFF112233);
      expect(provider.darkOverrides.primary, 0xFF42A5F5);
    });
  });
}
