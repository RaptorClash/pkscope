import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/theme_provider.dart';
import 'package:pkscope/screens/settings/theme_studio_screen.dart';
import 'package:pkscope/screens/settings/widgets/appearance_card.dart';
import 'package:pkscope/services/secure_secret_store.dart';

class _MemorySecretStore implements SecureSecretStore {
  final Map<String, String> _data = {};
  @override
  Future<String?> read(String key) async => _data[key];
  @override
  Future<bool> write(String key, String value) async {
    _data[key] = value;
    return true;
  }
  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<({ThemeProvider theme, SettingsProvider settings})> pumpCard(
    WidgetTester tester, {
    Size size = const Size(420, 900),
    AppLocale locale = AppLocale.de,
  }) async {
    SharedPreferences.setMockInitialValues({'language': locale.languageCode});
    LocaleSettings.setLocaleSync(locale);
    final themeProvider = ThemeProvider();
    final settingsProvider = SettingsProvider(secretStore: _MemorySecretStore());
    await tester.runAsync(() async {
      await themeProvider.initialized;
      await settingsProvider.initialized;
    });

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: themeProvider),
            ChangeNotifierProvider.value(value: settingsProvider),
          ],
          child: Consumer2<ThemeProvider, SettingsProvider>(
            builder: (context, tp, sp, _) => MaterialApp(
              theme: tp.buildThemeData(Brightness.light),
              darkTheme: tp.buildThemeData(Brightness.dark),
              themeMode: sp.themeMode,
              home: const Scaffold(
                body: SingleChildScrollView(child: AppearanceCard()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (theme: themeProvider, settings: settingsProvider);
  }

  group('AppearanceCard Widget Tests', () {
    testWidgets('switches ThemeMode via SegmentedButton (System / Light / Dark)', (tester) async {
      final res = await pumpCard(tester);
      expect(res.settings.themeMode, ThemeMode.system);

      await tester.tap(find.text('Hell'));
      await tester.pumpAndSettle();
      expect(res.settings.themeMode, ThemeMode.light);

      await tester.tap(find.text('Dunkel'));
      await tester.pumpAndSettle();
      expect(res.settings.themeMode, ThemeMode.dark);

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(res.settings.themeMode, ThemeMode.system);
    });

    testWidgets('applies 1-click AMOLED preset and toggles syncActiveTheme', (tester) async {
      final res = await pumpCard(tester);

      final amoledFinder = find.text('AMOLED Stealth');
      await tester.ensureVisible(amoledFinder);
      await tester.tap(amoledFinder);
      await tester.pumpAndSettle();
      expect(res.theme.activePresetId, 'amoled');
      expect(res.theme.darkBackgroundColor, const Color(0xFF000000));

      final syncSwitch = find.byKey(const Key('switch_sync_active_theme'));
      await tester.ensureVisible(syncSwitch);
      await tester.tap(syncSwitch);
      await tester.pumpAndSettle();
      expect(res.settings.syncActiveTheme, isFalse);
    });

    testWidgets('opens ThemeStudioScreen from AppearanceCard button', (tester) async {
      await pumpCard(tester);

      final btn = find.byKey(const Key('btn_open_theme_studio'));
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(find.byType(ThemeStudioScreen), findsOneWidget);
    });

    testWidgets('allows removing a custom accent color swatch', (tester) async {
      final res = await pumpCard(tester);
      await res.theme.addCustomAccentColor(const Color(0xFFEC4899));
      await tester.pumpAndSettle();

      final delBtn = find.byKey(const Key('remove_accent_color_FFEC4899'));
      await tester.ensureVisible(delBtn);
      await tester.tap(delBtn);
      await tester.pumpAndSettle();

      expect(res.theme.customAccentColors, isEmpty);
    });

    testWidgets('renders without overflow on narrow 320x480 viewport and supports EN/DE switch', (tester) async {
      final res = await pumpCard(tester, size: const Size(320, 480), locale: AppLocale.en);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
      expect(tester.takeException(), isNull);

      res.settings.setLanguage('de');
      await tester.pumpAndSettle();
      expect(find.text('Hell'), findsOneWidget);
      expect(find.text('Dunkel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
