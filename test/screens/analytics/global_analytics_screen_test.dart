import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/screens/analytics/global_analytics_screen.dart';
import 'package:pkscope/screens/dex/widgets/dex_progress_dialog.dart';
import 'package:pkscope/screens/shiny_hunt/shiny_hunts_hub_screen.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDatabaseService extends Fake implements DatabaseService {
  final Map<String, ShinyHunt> _hunts;

  _FakeDatabaseService([List<ShinyHunt> initial = const []])
    : _hunts = {for (final h in initial) h.id: h};

  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async =>
      _hunts.values.where((h) => includeDeleted || h.deletedAt == 0).toList();

  @override
  Future<ShinyHunt?> getShinyHunt(String id) async => _hunts[id];

  @override
  Future<void> saveShinyHunt(ShinyHunt hunt) async {
    _hunts[hunt.id] = hunt;
  }

  @override
  Future<void> deleteShinyHunt(String id, {bool softDelete = true}) async {
    _hunts.remove(id);
  }
}

class _FakeDexProvider extends ChangeNotifier implements DexProvider {
  @override
  final List<UserDex> userDexes;
  @override
  final List<Pokemon> allPokemon;

  _FakeDexProvider({required this.userDexes, required this.allPokemon});

  @override
  bool get isInitialized => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Pokemon _makePokemon(int id, String nameDe, String nameEn, {int genderRate = 4}) =>
    Pokemon(
      id: id,
      nameDe: nameDe,
      nameEn: nameEn,
      hasGenderDifferences: false,
      genderRate: genderRate,
      captureRate: 45,
      evolutionChainId: id,
      eggGroups: const [],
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  final catalog = [
    _makePokemon(1, 'Bisasam', 'Bulbasaur'),
    _makePokemon(4, 'Glumanda', 'Charmander'),
    _makePokemon(25, 'Pikachu', 'Pikachu'),
    _makePokemon(150, 'Mewtu', 'Mewtwo'),
  ];

  final sampleDex = UserDex(
    id: 'dex_1',
    title: 'National Living Dex',
    region: 'national',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    caughtIds: const ['1_normal', '25_normal'],
    shinyIds: const ['25_normal'],
    alphaIds: const ['25_normal'],
  );

  final sampleHunts = [
    ShinyHunt(
      id: 'h1',
      title: 'Glumanda Masuda',
      pokemonId: 4,
      pokemonName: 'Glumanda',
      game: 'Scarlet',
      generation: 9.0,
      method: 'Masuda',
      baseOdds: 512.0,
      currentEncounters: 256,
      totalTimeSeconds: 900,
      status: 'completed',
      completedAt: DateTime.utc(2026, 3, 10),
      createdAt: DateTime.utc(2026, 3, 1),
      updatedAt: DateTime.utc(2026, 3, 10),
      phaseHistory: [
        ShinyPhaseEntry(
          phaseNumber: 1,
          encounters: 100,
          caughtPokemonId: 1,
          caughtPokemonName: 'Bisasam',
          completedAt: DateTime.utc(2026, 3, 5),
        ),
      ],
    ),
  ];

  Future<Widget> buildApp({
    required Widget child,
    List<UserDex>? dexes,
    List<ShinyHunt>? hunts,
  }) async {
    final dexProvider = _FakeDexProvider(
      userDexes: dexes ?? [sampleDex],
      allPokemon: catalog,
    );
    final huntProvider = ShinyHuntProvider(
      databaseService: _FakeDatabaseService(hunts ?? sampleHunts),
      enableTimer: false,
    );
    await huntProvider.initialized;
    return TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<DexProvider>.value(value: dexProvider),
          ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
        ],
        child: MaterialApp(home: child),
      ),
    );
  }

  group('GlobalAnalyticsScreen', () {
    testWidgets('renders all 3 tabs and toggles 12 Months <-> Calendar heatmap', (
      tester,
    ) async {
      await tester.pumpWidget(
        await buildApp(child: const GlobalAnalyticsScreen()),
      );
      await tester.pumpAndSettle();

      // Tab 0: Collector Overview (1, 25, 4 => 3 species / 4)
      expect(find.text('Globale Statistiken'), findsOneWidget);
      expect(find.text('3'), findsWidgets);
      expect(find.text('National Living Dex'), findsOneWidget);

      // Tab 1: Shiny Luck
      await tester.tap(find.text('Shiny-Luck'));
      await tester.pumpAndSettle();
      expect(find.textContaining('0.50x'), findsWidgets);
      expect(find.textContaining('Glumanda'), findsWidgets);

      // Tab 2: Activity + toggle
      await tester.tap(find.text('Aktivität'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('analytics_monthly_chart')), findsOneWidget);
      expect(find.byKey(const Key('analytics_calendar_heatmap')), findsNothing);

      await tester.tap(find.byKey(const Key('analytics_mode_heatmap_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('analytics_calendar_heatmap')), findsOneWidget);
      expect(find.byKey(const Key('analytics_monthly_chart')), findsNothing);
    });

    testWidgets('renders safely on narrow (320x480) and landscape (800x360) without overflow', (
      tester,
    ) async {
      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = oldHandler);

      final app = await buildApp(child: const GlobalAnalyticsScreen());
      for (final size in [const Size(320, 480), const Size(800, 360)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(app);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Shiny-Luck'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Aktivität'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('analytics_mode_heatmap_btn')));
        await tester.pumpAndSettle();
      }

      expect(
        errors.where((e) => e.toString().contains('overflowed')),
        isEmpty,
      );
    });

    testWidgets('renders empty state and partial empty state cleanly', (tester) async {
      await tester.pumpWidget(
        await buildApp(
          child: const GlobalAnalyticsScreen(key: Key('empty_analytics')),
          dexes: const [],
          hunts: const [],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Noch keine Daten vorhanden'), findsOneWidget);

      await tester.pumpWidget(
        await buildApp(
          child: const GlobalAnalyticsScreen(
            key: Key('partial_analytics'),
            initialTabIndex: 1,
          ),
          dexes: [sampleDex],
          hunts: const [],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Schließe eine Shiny Hunt ab, um Luck-Ratio und Rekorde zu sehen.'),
        findsOneWidget,
      );
    });

    testWidgets('switches locale dynamically DE <-> EN at runtime', (tester) async {
      await tester.pumpWidget(
        await buildApp(child: const GlobalAnalyticsScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Globale Statistiken'), findsOneWidget);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpAndSettle();
      expect(find.text('Global Statistics'), findsOneWidget);
      expect(find.text('Collector'), findsOneWidget);
    });

    testWidgets('ShinyHuntsHubScreen opens GlobalAnalyticsScreen on Shiny Luck tab', (
      tester,
    ) async {
      await tester.pumpWidget(
        await buildApp(child: const ShinyHuntsHubScreen()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('hub_analytics_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(GlobalAnalyticsScreen), findsOneWidget);
      expect(find.textContaining('0.50x'), findsWidgets);
    });

    testWidgets('DexProgressDialog button opens GlobalAnalyticsScreen when providers exist', (
      tester,
    ) async {
      final entry = DexDisplayEntry(
        pokemon: catalog.first,
        uniqueId: '1_normal',
        displaySuffix: '',
        imageUrl: 'https://example.com/1.png',
        form: catalog.first.forms.first,
      );
      await tester.pumpWidget(
        await buildApp(
          child: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => DexProgressDialog.show(
                  ctx,
                  liveDex: sampleDex,
                  entries: [entry],
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dex_progress_global_analytics_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dex_progress_global_analytics_button')));
      await tester.pumpAndSettle();
      expect(find.byType(GlobalAnalyticsScreen), findsOneWidget);
    });
  });
}
