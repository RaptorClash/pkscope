import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/floating_overlay_hud.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';

void main() {
  group('FloatingOverlayHud Widget Tests (TDD)', () {
    testWidgets('Renders HUD with waiting state when latestEvent is null', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(),
          ),
        ),
      );

      expect(find.text('PKScope HUD'), findsOneWidget);
      expect(find.textContaining('Warte auf Spiel'), findsOneWidget);
    });

    testWidgets('Renders detected Pokémon with shiny badge and triggers mark caught', (tester) async {
      bool caughtTriggered = false;

      final event = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Glumanda',
        pokemonId: 4,
        isShiny: true,
        rawText: 'Ein wildes schillerndes Glumanda erscheint!',
        timestamp: DateTime.now(),
      );

      final userDex = UserDex(
        id: 'dex_test',
        title: 'Nationaldex',
        region: 'national',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: event,
              activeDex: userDex,
              onMarkCaught: () => caughtTriggered = true,
            ),
          ),
        ),
      );

      expect(find.textContaining('Glumanda'), findsOneWidget);
      expect(find.textContaining('SHINY'), findsOneWidget);
      expect(find.textContaining('Fehlt im Ziel-Dex'), findsOneWidget);

      final catchBtn = find.byKey(const Key('btn_hud_mark_caught'));
      expect(catchBtn, findsOneWidget);
      await tester.tap(catchBtn);
      await tester.pump();

      expect(caughtTriggered, isTrue);
    });

    testWidgets('Toggles compact mode and adjusts opacity slider', (tester) async {
      double? changedOpacity;
      bool compactMode = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              home: Scaffold(
                body: FloatingOverlayHud(
                  isCompact: compactMode,
                  onCompactChanged: (val) => setState(() => compactMode = val),
                  onOpacityChanged: (val) => changedOpacity = val,
                ),
              ),
            );
          },
        ),
      );

      // Initially expanded: Opacity slider visible
      expect(find.byKey(const Key('hud_opacity_slider')), findsOneWidget);
      await tester.tap(find.byKey(const Key('hud_opacity_slider')));
      await tester.pump();
      expect(changedOpacity, isNotNull);

      // Tap compact toggle button
      final toggleCompactBtn = find.byKey(const Key('btn_hud_toggle_compact'));
      expect(toggleCompactBtn, findsOneWidget);
      await tester.tap(toggleCompactBtn);
      await tester.pumpAndSettle();

      expect(compactMode, isTrue);
      // In compact mode, opacity slider is hidden
      expect(find.byKey(const Key('hud_opacity_slider')), findsNothing);
    });

    testWidgets('Renders evolution status badge and multi-instance badge without overflow', (tester) async {
      final event = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Flampion',
        pokemonId: 554,
        rawText: 'Ein wildes Flampion erscheint!',
        timestamp: DateTime.now(),
        instanceIndex: 2,
        instanceColorHex: 0xFFEC4899,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: event,
              evolutionSummary: 'Entw.: Flampivian fehlt!',
              hasMissingEvolutions: true,
            ),
          ),
        ),
      );

      expect(find.textContaining('Flampion'), findsOneWidget);
      expect(find.textContaining('#2'), findsOneWidget);
      expect(find.textContaining('Flampivian fehlt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Renders multi-encounter enemies with encounterCount and per-enemy + Dex actions', (tester) async {
      final markedIds = <int>[];
      final userDex = UserDex(
        id: 'dex_test',
        title: 'Nationaldex',
        region: 'national',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: const ['88'],
      );
      final sleima = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Sleima',
        pokemonId: 88,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime.now(),
      );
      final zubat = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Zubat',
        pokemonId: 41,
        encounterCount: 3,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: zubat,
              focusEvents: [sleima, zubat],
              activeDex: userDex,
              onMarkEventCaught: (ev) {
                if (ev.pokemonId != null) markedIds.add(ev.pokemonId!);
              },
            ),
          ),
        ),
      );

      expect(find.textContaining('2 Gegner'), findsOneWidget);
      expect(find.textContaining('Sleima'), findsOneWidget);
      expect(find.textContaining('Zubat'), findsOneWidget);
      expect(find.textContaining('×3'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_hud_mark_caught_41')));
      await tester.pump();
      expect(markedIds, [41]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Renders inactive (fainted/missing) multi-encounter entry grayed out with Opacity 0.45 and grayscale ColorFiltered', (tester) async {
      final userDex = UserDex(
        id: 'dex_hud_gray',
        title: 'Test Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: false,
        includeGifts: false,
        isShinyDex: false,
        caughtIds: const [],
      );
      final sleima = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Sleima',
        pokemonId: 88,
        isInactive: true,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime.now(),
      );
      final zubat = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Zubat',
        pokemonId: 41,
        isInactive: false,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: zubat,
              focusEvents: [sleima, zubat],
              activeDex: userDex,
            ),
          ),
        ),
      );

      final sleimaFinder = find.byKey(const Key('hud_focus_item_88'));
      expect(sleimaFinder, findsOneWidget);
      final opacityWidget = tester.widget<Opacity>(sleimaFinder);
      expect(opacityWidget.opacity, closeTo(0.45, 0.01));
      expect(
        find.descendant(of: sleimaFinder, matching: find.byType(ColorFiltered)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Issue #67: shows unmark controls in single & multi-encounter caught states', (tester) async {
      final userDex = UserDex(
        id: 'dex_hud_unmark',
        title: 'Test Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: const ['4', '88'],
      );
      final charmander = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Glumanda',
        pokemonId: 4,
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );
      bool singleUnmarked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: charmander,
              activeDex: userDex,
              onUnmarkCaught: () => singleUnmarked = true,
            ),
          ),
        ),
      );

      final singleBtn = find.byKey(const Key('btn_hud_unmark_caught'));
      expect(singleBtn, findsOneWidget);
      await tester.tap(singleBtn);
      await tester.pump();
      expect(singleUnmarked, isTrue);

      final sleima = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Sleima',
        pokemonId: 88,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime(2026),
      );
      final zubat = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Zubat',
        pokemonId: 41,
        rawText: 'Sleima\nZubat',
        timestamp: DateTime(2026),
      );
      final unmarkedIds = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: zubat,
              focusEvents: [sleima, zubat],
              activeDex: userDex,
              onMarkEventCaught: (_) {},
              onUnmarkEventCaught: (ev) {
                if (ev.pokemonId != null) unmarkedIds.add(ev.pokemonId!);
              },
            ),
          ),
        ),
      );

      final multiBtn = find.byKey(const Key('btn_hud_unmark_caught_88'));
      expect(multiBtn, findsOneWidget);
      await tester.tap(multiBtn);
      await tester.pump();
      expect(unmarkedIds, [88]);
      expect(find.byKey(const Key('btn_hud_mark_caught_41')), findsOneWidget);
    });

    testWidgets('Single-focus unmark prioritizes onUnmarkEventCaught with displayed focusEvent over onUnmarkCaught', (tester) async {
      final userDex = UserDex(
        id: 'dex_hud_priority',
        title: 'Kanto Dex',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: ['4', '25'],
      );
      final charmander = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Glumanda',
        pokemonId: 4,
        rawText: 'Glumanda',
        timestamp: DateTime(2026),
      );
      final pikachu = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Pikachu',
        pokemonId: 25,
        rawText: 'Pikachu',
        timestamp: DateTime(2026),
      );
      bool legacyCalled = false;
      final eventUnmarkedIds = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: pikachu,
              focusEvents: [charmander],
              activeDex: userDex,
              onUnmarkCaught: () => legacyCalled = true,
              onUnmarkEventCaught: (ev) {
                if (ev.pokemonId != null) eventUnmarkedIds.add(ev.pokemonId!);
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('btn_hud_unmark_caught')));
      await tester.pump();
      expect(legacyCalled, isFalse);
      expect(eventUnmarkedIds, [4]);
    });

    testWidgets('Issue #76: renders duplicate Roselia focus entries with unique keys and inactive state', (tester) async {
      final userDex = UserDex(
        id: 'dex_hud_dup',
        title: 'Hoenn Dex',
        region: 'hoenn',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: [],
      );
      final r1 = ScannerEvent(
        type: ScannerEventType.encounter,
        matchedName: 'Roselia',
        pokemonId: 315,
        rawText: 'Roselia\nRoselia',
        timestamp: DateTime(2026),
      );
      final r2 = r1.copyWith(isInactive: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FloatingOverlayHud(
              latestEvent: r1,
              focusEvents: [r1, r2],
              activeDex: userDex,
              onMarkEventCaught: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('2 Gegner'), findsOneWidget);
      expect(find.byKey(const Key('hud_focus_item_315')), findsOneWidget);
      expect(find.byKey(const Key('hud_focus_item_315_dup_1')), findsOneWidget);
      expect(find.byKey(const Key('btn_hud_mark_caught_315')), findsOneWidget);
      expect(find.byKey(const Key('btn_hud_mark_caught_315_dup_1')), findsOneWidget);
      expect(
        tester.widget<Opacity>(find.byKey(const Key('hud_focus_item_315_dup_1'))).opacity,
        0.45,
      );
    });
  });
}
