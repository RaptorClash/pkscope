import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/floating_overlay_hud.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/live_route_tracker_card.dart';
import 'package:pkscope/services/scanner_core/models/route_detection_event.dart';

Pokemon _poke(int id, String de, String en) => Pokemon(
      id: id,
      nameDe: de,
      nameEn: en,
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 255,
      evolutionChainId: id,
      eggGroups: const [],
      weight: 5.0,
      speed: 50,
      forms: const [],
    );

ActiveRouteState _sampleRoute() => ActiveRouteState(
      canonicalLocation: 'Route 201',
      displayName: 'Route 201',
      detectedAt: DateTime(2026, 12, 25),
      availableVersions: const ['diamond', 'pearl', 'platinum'],
      selectedVersions: const ['platinum'],
      encounters: [
        RouteEncounterPokemon(
          pokemonId: 401,
          pokemon: _poke(401, 'Zirpurze', 'Kricketot'),
          methods: const ['walk'],
          versions: const ['platinum'],
          isCaughtInDex: false,
        ),
        RouteEncounterPokemon(
          pokemonId: 396,
          pokemon: _poke(396, 'Staralili', 'Starly'),
          methods: const ['walk'],
          versions: const ['diamond', 'pearl', 'platinum'],
          isCaughtInDex: true,
        ),
      ],
    );

void main() {
  setUp(() {
    LocaleSettings.setLocale(AppLocale.de);
  });

  tearDown(() {
    LocaleSettings.setLocale(AppLocale.de);
  });

  group('LiveRouteTrackerCard', () {
    testWidgets('renders waiting state and opens manual route search', (tester) async {
      RouteMatchResult? selected;
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: LiveRouteTrackerCard(
                routeState: null,
                onSearchLocations: (q) => const [
                  RouteMatchResult(
                    canonicalLocation: 'Route 201',
                    displayName: 'Route 201',
                    matchedLanguage: 'de',
                    confidence: 1.0,
                    rawText: 'Route 201',
                  ),
                  RouteMatchResult(
                    canonicalLocation: 'Viridian Forest',
                    displayName: 'Vertania-Wald',
                    matchedLanguage: 'de',
                    confidence: 1.0,
                    rawText: 'Vertania-Wald',
                  ),
                ].where((e) => e.displayName.toLowerCase().contains(q.toLowerCase())).toList(),
                onSelectManualRoute: (r) => selected = r,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Aktuelle Route'), findsOneWidget);
      expect(find.textContaining('Warte auf Orts-Banner'), findsOneWidget);

      await tester.tap(find.text('Route wählen'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'vertania');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vertania-Wald'));
      await tester.pumpAndSettle();

      expect(selected?.canonicalLocation, 'Viridian Forest');
    });

    testWidgets('displays encounters, toggles only-missing, edition, caught, collapse, clear', (tester) async {
      int? markedId;
      List<String>? lastVersions;
      bool cleared = false;

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LiveRouteTrackerCard(
                  routeState: _sampleRoute(),
                  onToggleGameVersion: (v) {
                    lastVersions = [v];
                  },
                  onMarkCaught: (id) => markedId = id,
                  onClearRoute: () => cleared = true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Route 201'), findsOneWidget);
      expect(find.text('1 fehlen'), findsOneWidget);
      expect(find.text('Zirpurze'), findsOneWidget);
      expect(find.text('Staralili'), findsOneWidget);

      // Toggle "Nur fehlende" -> Staralili (caught) hides
      await tester.tap(find.text('Nur fehlende'));
      await tester.pumpAndSettle();
      expect(find.text('Zirpurze'), findsOneWidget);
      expect(find.text('Staralili'), findsNothing);

      // 1-Tap mark caught on Zirpurze
      await tester.tap(find.byTooltip('Als gefangen markieren'));
      await tester.pumpAndSettle();
      expect(markedId, 401);

      // Edition chip callback
      await tester.tap(find.textContaining('Diamant'));
      await tester.pumpAndSettle();
      expect(lastVersions, ['diamond']);

      // Collapse & expand
      await tester.tap(find.byKey(const Key('route_card_collapse_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Zirpurze'), findsNothing);

      await tester.tap(find.byKey(const Key('route_card_collapse_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Zirpurze'), findsOneWidget);

      // Clear route
      await tester.tap(find.byTooltip('Aktuelle Route leeren'));
      await tester.pumpAndSettle();
      expect(cleared, isTrue);
    });

    testWidgets('renders cleanly at 320x480 and 640x320 without overflow', (tester) async {
      for (final size in [const Size(320, 480), const Size(640, 320)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: LiveRouteTrackerCard(
                    routeState: _sampleRoute(),
                    onMarkCaught: (_) {},
                    onClearRoute: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Overflow at $size');
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('updates labels on runtime locale switch DE <-> EN', (tester) async {
      LocaleSettings.setLocale(AppLocale.de);
      final route = ActiveRouteState(
        canonicalLocation: 'Route 201',
        displayName: 'Route 201',
        detectedAt: DateTime(2026, 12, 25),
        availableVersions: const ['diamond', 'pearl', 'platinum'],
        selectedVersions: const ['platinum'],
        encounters: [
          RouteEncounterPokemon(
            pokemonId: 401,
            pokemon: _poke(401, 'Zirpurze', 'Kricketot'),
            methods: const ['walk', 'old-rod'],
            versions: const ['platinum'],
            isCaughtInDex: false,
          ),
        ],
      );
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: LiveRouteTrackerCard(
                routeState: route,
              ),
            ),
          ),
        ),
      );
      expect(find.text('1 fehlen'), findsOneWidget);
      expect(find.text('Nur fehlende'), findsOneWidget);
      expect(find.text('Gras · Angel'), findsOneWidget);

      LocaleSettings.setLocale(AppLocale.en);
      await tester.pumpAndSettle();
      expect(find.text('1 missing'), findsOneWidget);
      expect(find.text('Only missing'), findsOneWidget);
      expect(find.text('Grass · Old Rod'), findsOneWidget);
    });

    testWidgets('expands game filter chips beyond 8 versions without overflow at 320x480', (tester) async {
      String? toggled;
      const manyGames = [
        'red',
        'blue',
        'yellow',
        'gold',
        'silver',
        'crystal',
        'ruby',
        'sapphire',
        'emerald',
        'diamond',
        'pearl',
        'scarlet',
      ];
      final route = ActiveRouteState(
        canonicalLocation: 'Route 1',
        displayName: 'Route 1',
        detectedAt: DateTime(2026, 12, 25),
        availableVersions: manyGames,
        selectedVersions: const ['scarlet'],
        encounters: [
          RouteEncounterPokemon(
            pokemonId: 16,
            pokemon: _poke(16, 'Taubsi', 'Pidgey'),
            methods: const ['walk'],
            versions: manyGames,
            isCaughtInDex: false,
          ),
        ],
      );

      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LiveRouteTrackerCard(
                  routeState: route,
                  onToggleGameVersion: (v) => toggled = v,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final expandBtn = find.byKey(const Key('route_card_toggle_all_games'));
      expect(expandBtn, findsOneWidget);
      await tester.tap(expandBtn);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final scarletChip = find.textContaining('Karmesin');
      expect(scarletChip, findsOneWidget);
      await tester.tap(scarletChip);
      await tester.pumpAndSettle();
      expect(toggled, 'scarlet');
    });
  });

  group('FloatingOverlayHud route badge', () {
    testWidgets('shows compact route badge in normal and compact modes', (tester) async {
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: FloatingOverlayHud(
                activeRoute: _sampleRoute(),
                isCompact: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Route 201'), findsOneWidget);
      expect(find.textContaining('1 fehlen'), findsOneWidget);

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: FloatingOverlayHud(
                activeRoute: _sampleRoute(),
                isCompact: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Route 201'), findsOneWidget);
    });
  });
}
