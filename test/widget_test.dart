import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/main.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/theme_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/i18n/strings.g.dart';

class MockDexProvider extends Mock implements DexProvider {}
class MockSettingsProvider extends Mock implements SettingsProvider {}
class MockTutorialProvider extends Mock implements TutorialProvider {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PokedexApp Smoke Tests', () {
    late MockDexProvider mockDexProvider;
    late MockSettingsProvider mockSettingsProvider;
    late MockTutorialProvider mockTutorialProvider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      LocaleSettings.setLocaleSync(AppLocale.de);

      mockDexProvider = MockDexProvider();
      mockSettingsProvider = MockSettingsProvider();
      mockTutorialProvider = MockTutorialProvider();

      when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);
      when(() => mockTutorialProvider.shouldShowV16UpdatePrompt).thenReturn(false);
      when(() => mockTutorialProvider.isDeltaTourActive).thenReturn(false);
      when(() => mockDexProvider.isInitialized).thenReturn(true);
      when(() => mockDexProvider.userDexes).thenReturn([]);
      when(() => mockDexProvider.folders).thenReturn([]);
      when(() => mockDexProvider.structure).thenReturn({'root': []});
      when(() => mockDexProvider.isMigrating).thenReturn(false);
      when(() => mockSettingsProvider.themeMode).thenReturn(ThemeMode.system);
      when(() => mockSettingsProvider.autoSyncEnabled).thenReturn(false);
      when(() => mockSettingsProvider.googleClientId).thenReturn('');
      when(() => mockSettingsProvider.googleClientSecret).thenReturn('');
      when(() => mockSettingsProvider.initialized).thenAnswer((_) async {});
    });

    testWidgets('Bootstraps PokedexApp and renders home screen', (WidgetTester tester) async {
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => ThemeProvider()),
              ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
              ChangeNotifierProvider<TutorialProvider>.value(value: mockTutorialProvider),
              ChangeNotifierProvider<SettingsProvider>.value(value: mockSettingsProvider),
            ],
            child: const PokedexApp(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(PokedexApp), findsOneWidget);
      expect(find.byType(MaterialApp), findsOneWidget);
    });
  });
}
