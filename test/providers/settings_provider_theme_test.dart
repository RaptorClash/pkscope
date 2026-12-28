import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/providers/settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsProvider ThemeMode & Active Theme Sync', () {
    test('defaults to ThemeMode.system and syncActiveTheme=true', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = SettingsProvider();
      await provider.initialized;

      expect(provider.themeMode, ThemeMode.system);
      expect(provider.syncActiveTheme, isTrue);
    });

    test('setThemeMode persists system, light and dark modes', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = SettingsProvider();
      await provider.initialized;

      await provider.setThemeMode(ThemeMode.light);
      expect(provider.themeMode, ThemeMode.light);
      final prefs1 = await SharedPreferences.getInstance();
      expect(prefs1.getString('themeMode'), 'light');

      await provider.setThemeMode(ThemeMode.dark);
      expect(provider.themeMode, ThemeMode.dark);
      expect(prefs1.getString('themeMode'), 'dark');

      await provider.setThemeMode(ThemeMode.system);
      expect(provider.themeMode, ThemeMode.system);
      expect(prefs1.getString('themeMode'), 'system');
    });

    test('toggleTheme remains backward-compatible between light and dark', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'light'});
      final provider = SettingsProvider();
      await provider.initialized;

      provider.toggleTheme();
      expect(provider.themeMode, ThemeMode.dark);
      provider.toggleTheme();
      expect(provider.themeMode, ThemeMode.light);
    });

    test('setSyncActiveTheme persists device-local toggle', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = SettingsProvider();
      await provider.initialized;

      await provider.setSyncActiveTheme(false);
      expect(provider.syncActiveTheme, isFalse);

      final reloaded = SettingsProvider();
      await reloaded.initialized;
      expect(reloaded.syncActiveTheme, isFalse);
    });
  });
}
