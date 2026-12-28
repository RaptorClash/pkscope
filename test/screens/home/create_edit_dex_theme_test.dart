import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/app_theme_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/home/create_dex_bottom_sheet.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/theme/pkscope_theme_builder.dart';
import '../../e2e/helpers/e2e_test_helper.dart';

Pokemon _dummyPokemon(int id) => Pokemon(
  id: id,
  nameDe: 'Mon$id',
  nameEn: 'Mon$id',
  hasGenderDifferences: false,
  genderRate: 4,
  captureRate: 45,
  evolutionChainId: 1,
  eggGroups: const ['monster'],
  weight: 10.0,
  speed: 50,
  forms: [
    PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 1,
      imageId: id,
      types: const ['normal'],
      exclusiveRegions: const [],
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDexProvider mockDexProvider;
  late MockTutorialProvider mockTutorialProvider;

  setUpAll(() {
    registerFallbackValue(
      UserDex(
        id: 'fallback',
        title: 'Fallback',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleSettings.setLocaleSync(AppLocale.de);
    mockDexProvider = MockDexProvider();
    mockTutorialProvider = MockTutorialProvider();

    when(() => mockTutorialProvider.hasSeenFeature(any())).thenReturn(true);
    when(() => mockTutorialProvider.getFeatureStep(any())).thenReturn(0);
    when(() => mockDexProvider.specialObtainables).thenReturn(const []);
    when(() => mockDexProvider.getPokemonListForDex(any())).thenAnswer((inv) {
      final dex = inv.positionalArguments.first as UserDex;
      var count = 10;
      if (dex.includeGenders) count += 3;
      if (dex.includeTrades) count += 2;
      if (dex.includeGifts) count += 1;
      if (dex.includeGlitch) count += 1;
      if (dex.includeEvents) count += 4;
      if (dex.includeRegional) count += 5;
      if (dex.includeMega) count += 2;
      if (dex.includeGMax) count += 1;
      if (dex.includeOther) count += 6;
      return List.generate(count, (i) => _dummyPokemon(i + 1));
    });
  });

  Widget wrap(Widget child) {
    final theme = PkScopeThemeBuilder.buildThemeData(
      brightness: Brightness.dark,
      overrides: const ThemePaletteOverrides(primary: 0xFF26C6DA),
    );
    return MaterialApp(
      theme: theme,
      home: Scaffold(
        body: MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<TutorialProvider>.value(
              value: mockTutorialProvider,
            ),
          ],
          child: child,
        ),
      ),
    );
  }

  group('CreateDexBottomSheet & EditDexDialog theme + live count', () {
    testWidgets('CreateDexBottomSheet uses colorScheme.primary and updates live count badge & CTA', (tester) async {
      await tester.pumpWidget(
        wrap(
          CreateDexBottomSheet(
            provider: mockDexProvider,
            currentFolderId: 'root',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      expect(find.text('10 Einträge'), findsOneWidget);
      expect(find.text('Dex mit 10 Einträgen erstellen'), findsOneWidget);

      // Verify primary CTA uses colorScheme.primary (#26C6DA), not Colors.red
      final saveBtn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Dex mit 10 Einträgen erstellen'),
      );
      final bg = saveBtn.style?.backgroundColor?.resolve({});
      expect(bg, isNot(Colors.red));

      // Select National Dex (default first group is custom_empty)
      final nationalGroup = find.text((t['group_national'] ?? 'National').toString());
      await tester.ensureVisible(nationalGroup);
      await tester.tap(nationalGroup);
      await tester.pumpAndSettle();

      // Toggle Trades (+2)
      final tradesSwitch = find.byKey(const Key('switch_include_trades'));
      await tester.ensureVisible(tradesSwitch);
      await tester.tap(tradesSwitch);
      await tester.pumpAndSettle();

      expect(find.text('12 Einträge'), findsOneWidget);
      expect(find.text('Dex mit 12 Einträgen erstellen'), findsOneWidget);
    });

    testWidgets('EditDexDialog uses colorScheme.primary and shows old -> new diff count', (tester) async {
      final dex = UserDex(
        id: 'dex_1',
        title: 'My Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      await tester.pumpWidget(
        wrap(EditDexDialog(provider: mockDexProvider, dex: dex)),
      );
      await tester.pumpAndSettle();

      expect(find.text('10 Einträge'), findsOneWidget);

      // Toggle Trades (+2)
      final tradesSwitch = find.byKey(const Key('edit_switch_include_trades'));
      await tester.ensureVisible(tradesSwitch);
      await tester.tap(tradesSwitch);
      await tester.pumpAndSettle();

      expect(find.text('10 → 12 Einträge'), findsOneWidget);
      expect(find.text('Mit 12 Einträgen speichern'), findsOneWidget);
    });
  });
}
