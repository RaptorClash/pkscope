import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/app_theme_models.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/theme_provider.dart';
import 'package:pkscope/screens/settings/theme_studio_screen.dart';
import 'package:pkscope/screens/settings/widgets/advanced_color_picker_dialog.dart';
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

  Future<ThemeProvider> pumpStudio(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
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
          child: Consumer<ThemeProvider>(
            builder: (context, tp, _) => MaterialApp(
              theme: tp.buildThemeData(Brightness.light),
              darkTheme: tp.buildThemeData(Brightness.dark),
              themeMode: ThemeMode.dark,
              home: const ThemeStudioScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return themeProvider;
  }

  group('ThemeStudioScreen & AdvancedColorPickerDialog', () {
    testWidgets('edits a token via HEX input and resets to Auto', (tester) async {
      final tp = await pumpStudio(tester);

      final surfaceTile = find.byKey(const Key('studio_token_surface'));
      await tester.ensureVisible(surfaceTile);
      await tester.tap(surfaceTile);
      await tester.pumpAndSettle();

      expect(find.byType(AdvancedColorPickerDialog), findsOneWidget);

      await tester.tap(find.byKey(const Key('picker_tab_values')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('picker_hex_field')), '#112233');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('picker_apply_btn')));
      await tester.pumpAndSettle();

      expect(tp.darkOverrides.surface, 0xFF112233);

      // Reset to Auto
      final resetBtn = find.byKey(const Key('studio_reset_surface'));
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      expect(tp.darkOverrides.surface, isNull);
    });

    testWidgets('edits RGBA values inside AdvancedColorPickerDialog', (tester) async {
      final tp = await pumpStudio(tester);

      await tester.tap(find.byKey(const Key('studio_token_primary')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('picker_tab_values')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('picker_rgba_paste_field')),
        'rgba(38, 198, 218, 1)',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('picker_apply_btn')));
      await tester.pumpAndSettle();

      expect(tp.darkOverrides.primary, 0xFF26C6DA);
    });

    testWidgets('saves named custom preset and imports valid share code', (tester) async {
      final tp = await pumpStudio(tester);

      await tester.tap(find.byKey(const Key('studio_save_preset_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('studio_preset_name_field')),
        'Midnight Umbreon',
      );
      await tester.tap(find.byKey(const Key('studio_preset_confirm_save')));
      await tester.pumpAndSettle();

      expect(tp.activePresets.map((p) => p.name), contains('Midnight Umbreon'));

      // Import a share code
      const incoming = CustomThemePreset(
        id: 'incoming_1',
        name: 'Emerald Import',
        updatedAt: '2026-12-27T21:00:00.000Z',
        dark: ThemePaletteOverrides(
          primary: 0xFF43A047,
          scaffoldBackground: 0xFF0D1512,
        ),
      );
      final code = ThemeShareCodec.encodePreset(incoming);

      await tester.tap(find.byKey(const Key('studio_import_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('studio_import_field')), code);
      await tester.tap(find.byKey(const Key('studio_import_confirm_btn')));
      await tester.pumpAndSettle();

      expect(tp.activePresets.map((p) => p.name), contains('Emerald Import'));
      expect(tp.darkOverrides.primary, 0xFF43A047);
    });

    testWidgets('shows error message when importing invalid share code', (tester) async {
      await pumpStudio(tester);

      await tester.tap(find.byKey(const Key('studio_import_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('studio_import_field')),
        'pktheme1:broken!!!',
      );
      await tester.tap(find.byKey(const Key('studio_import_confirm_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('studio_import_error_text')), findsOneWidget);
    });

    testWidgets('drags native HSV picker smoothly with zero ErrorWidget and applies color', (tester) async {
      final tp = await pumpStudio(tester);

      await tester.tap(find.byKey(const Key('studio_token_primary')));
      await tester.pumpAndSettle();

      expect(find.byType(AdvancedColorPickerDialog), findsOneWidget);
      expect(find.byType(ErrorWidget), findsNothing);

      final svArea = find.byKey(const Key('picker_sv_area'));
      expect(svArea, findsOneWidget);

      await tester.drag(svArea, const Offset(60, -40));
      await tester.pump();
      expect(find.byType(ErrorWidget), findsNothing);
      expect(tester.takeException(), isNull);

      final hueBar = find.byKey(const Key('picker_hue_bar'));
      await tester.drag(hueBar, const Offset(80, 0));
      await tester.pump();
      expect(find.byType(ErrorWidget), findsNothing);

      await tester.tap(find.byKey(const Key('picker_apply_btn')));
      await tester.pumpAndSettle();
      expect(tp.darkOverrides.primary, isNotNull);
    });

    testWidgets('switches all 4 preview tabs without overflow on narrow mobile (320x480)', (tester) async {
      await pumpStudio(tester, size: const Size(320, 480));
      for (final tabKey in const [
        'preview_tab_home',
        'preview_tab_dex',
        'preview_tab_hunt',
        'preview_tab_controls',
      ]) {
        final tab = find.byKey(Key(tabKey));
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorWidget), findsNothing);
      }
    });

    testWidgets('expands Buttons & Components section and overrides fab token', (tester) async {
      final tp = await pumpStudio(tester, size: const Size(1280, 800));

      final exp = find.byKey(const Key('studio_components_expansion'));
      await tester.ensureVisible(exp);
      await tester.tap(exp);
      await tester.pumpAndSettle();

      final fabTile = find.byKey(const Key('studio_token_fab'));
      await tester.ensureVisible(fabTile);
      await tester.tap(fabTile);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('picker_tab_values')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('picker_hex_field')), '#FF9800');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker_apply_btn')));
      await tester.pumpAndSettle();

      expect(tp.darkOverrides.fab, 0xFFFF9800);
    });

    testWidgets('renders without overflow on narrow mobile (320x480)', (tester) async {
      await pumpStudio(tester, size: const Size(320, 480));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders without overflow on wide desktop (1280x800)', (tester) async {
      await pumpStudio(tester, size: const Size(1280, 800));
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdvancedColorPickerDialog renders and responds to drag without overflow at 320x480', (tester) async {
      SharedPreferences.setMockInitialValues({'language': 'de'});
      LocaleSettings.setLocaleSync(AppLocale.de);

      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open_picker_btn'),
                  onPressed: () {
                    showDialog<Color>(
                      context: context,
                      builder: (_) => const AdvancedColorPickerDialog(
                        initialColor: Color(0xFF7E57C2),
                        title: 'Color',
                        isDarkMode: true,
                        showAlpha: true,
                        contrastAgainst: Colors.black,
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_picker_btn')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final svFinder = find.byKey(const Key('picker_sv_area'));
      final hueFinder = find.byKey(const Key('picker_hue_bar'));
      final alphaFinder = find.byKey(const Key('picker_alpha_bar'));

      expect(svFinder, findsOneWidget);
      expect(hueFinder, findsOneWidget);
      expect(alphaFinder, findsOneWidget);

      final svSize = tester.getSize(svFinder);
      final hueSize = tester.getSize(hueFinder);
      final alphaSize = tester.getSize(alphaFinder);
      expect(svSize.width, inInclusiveRange(1.0, 260.0));
      expect(hueSize.width, inInclusiveRange(1.0, 260.0));
      expect(alphaSize.width, inInclusiveRange(1.0, 260.0));

      await tester.ensureVisible(svFinder);
      await tester.pumpAndSettle();
      await tester.drag(svFinder, const Offset(30, 20));
      await tester.pumpAndSettle();
      await tester.ensureVisible(hueFinder);
      await tester.pumpAndSettle();
      await tester.drag(hueFinder, const Offset(40, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
