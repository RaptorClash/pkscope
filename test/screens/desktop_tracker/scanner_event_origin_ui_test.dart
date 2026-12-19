import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_dex_controller.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_event_feed_card.dart';
import 'package:pkscope/screens/desktop_tracker/widgets/desktop_target_focus_card.dart';
import 'package:pkscope/screens/mobile_scanner/widgets/mobile_scanner_dialogs.dart';
import 'package:pkscope/screens/mobile_scanner/widgets/mobile_tracker_tabs.dart';
import 'package:pkscope/services/desktop_tracker/desktop_window_source.dart';
import 'package:pkscope/services/mobile_scanner/mobile_camera_source.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _MockMobileCameraSource extends Mock implements MobileCameraSource {}

class _FakeUserDex extends Fake implements UserDex {}

Pokemon _testPokemon(int id, String nameDe, String nameEn) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 6.0,
    speed: 55,
    forms: const [],
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeUserDex());
  });

  group('DesktopTrackerDexController Origin Acquisition Semantics (TDD)', () {
    late _MockDexProvider mockDexProvider;
    late UserDex dex;

    setUp(() {
      mockDexProvider = _MockDexProvider();
      dex = UserDex(
        id: 'dex_kanto',
        title: 'Kanto',
        region: 'kanto',
        isShinyDex: false,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        caughtIds: [],
      );
      when(() => mockDexProvider.userDexes).thenReturn([dex]);
      when(() => mockDexProvider.allPokemon).thenReturn(<Pokemon>[]);
      when(() => mockDexProvider.saveUserDexAndSync(any()))
          .thenAnswer((_) async {});
    });

    test('prepareIncomingEvent marks autoAdded flags for caught, gift, trade; NEVER for trainerBattle or encounter', () {
      for (final type in [
        ScannerEventType.caught,
        ScannerEventType.gift,
        ScannerEventType.trade,
      ]) {
        final ev = ScannerEvent(
          type: type,
          pokemonId: 133,
          rawText: 'Evoli',
          matchedName: 'Evoli',
          isShiny: true,
          timestamp: DateTime(2026, 12, 19),
        );
        final prepared = DesktopTrackerDexController.prepareIncomingEvent(
          ev,
          targetDex: dex,
          autoMarkCaught: true,
        );
        expect(
          prepared.autoAddedCaught,
          isTrue,
          reason: '$type should auto-mark caught in target dex',
        );
        expect(prepared.autoAddedShiny, isTrue);
      }

      for (final type in [
        ScannerEventType.trainerBattle,
        ScannerEventType.encounter,
      ]) {
        final ev = ScannerEvent(
          type: type,
          pokemonId: 19,
          rawText: 'Rattfratz',
          matchedName: 'Rattfratz',
          isShiny: true,
          timestamp: DateTime(2026, 12, 19),
        );
        final prepared = DesktopTrackerDexController.prepareIncomingEvent(
          ev,
          targetDex: dex,
          autoMarkCaught: true,
        );
        expect(
          prepared.autoAddedCaught,
          isFalse,
          reason: '$type must NEVER auto-mark caught in target dex',
        );
        expect(prepared.autoAddedShiny, isFalse);
      }
    });

    test('deleteEventAt rolls back gift and trade auto-added dex entries cleanly', () async {
      dex.caughtIds.addAll(['133', '93']);
      final events = [
        ScannerEvent(
          type: ScannerEventType.gift,
          pokemonId: 133,
          rawText: 'Du hast Evoli erhalten!',
          matchedName: 'Evoli',
          timestamp: DateTime(2026, 12, 19),
          autoAddedCaught: true,
        ),
        ScannerEvent(
          type: ScannerEventType.trade,
          pokemonId: 93,
          rawText: 'Kümmere dich gut um Alpollo!',
          matchedName: 'Alpollo',
          timestamp: DateTime(2026, 12, 19),
          autoAddedCaught: true,
        ),
      ];

      await DesktopTrackerDexController.deleteEventAt(
        events: events,
        index: 0,
        dexProvider: mockDexProvider,
        targetDex: dex,
      );
      expect(dex.caughtIds, isNot(contains('133')));
      expect(dex.caughtIds, contains('93'));

      await DesktopTrackerDexController.deleteEventAt(
        events: events,
        index: 0,
        dexProvider: mockDexProvider,
        targetDex: dex,
      );
      expect(dex.caughtIds, isNot(contains('93')));
    });

    test('correctEventAt supports switching newType from gift to trainerBattle with dex rollback', () async {
      dex.caughtIds.add('133');
      final events = [
        ScannerEvent(
          type: ScannerEventType.gift,
          pokemonId: 133,
          rawText: 'Du hast Evoli erhalten!',
          matchedName: 'Evoli',
          timestamp: DateTime(2026, 12, 19),
          autoAddedCaught: true,
        ),
      ];

      final updated = await DesktopTrackerDexController.correctEventAt(
        events: events,
        index: 0,
        newPokemonId: 133,
        newPokemonName: 'Evoli',
        newType: ScannerEventType.trainerBattle,
        dexProvider: mockDexProvider,
        targetDex: dex,
        autoMarkCaught: true,
      );

      expect(updated.type, ScannerEventType.trainerBattle);
      expect(updated.autoAddedCaught, isFalse);
      expect(dex.caughtIds, isNot(contains('133')));
    });

    test('insertOrUpgradeFeedEvent upgrades recent encounter in-place to trainerBattle and preserves flags', () {
      final t0 = DateTime(2026, 12, 19, 12, 0, 0);
      final events = <ScannerEvent>[
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 19,
          rawText: 'Rattfratz Lv. 5',
          matchedName: 'Rattfratz',
          isShiny: true,
          timestamp: t0,
          instanceIndex: 1,
        ),
      ];

      final upgraded = DesktopTrackerDexController.insertOrUpgradeFeedEvent(
        events,
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 19,
          rawText: 'Teenager Joey schickt Rattfratz in den Kampf!',
          matchedName: 'Rattfratz',
          isAlpha: true,
          timestamp: t0.add(const Duration(seconds: 2)),
          instanceIndex: 1,
        ),
      );

      expect(upgraded, isTrue);
      expect(events, hasLength(1));
      expect(events.single.type, ScannerEventType.trainerBattle);
      expect(events.single.isShiny, isTrue);
      expect(events.single.isAlpha, isTrue);

      final expired = DesktopTrackerDexController.insertOrUpgradeFeedEvent(
        events,
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 16,
          rawText: 'Teenager Joey schickt Taubsi in den Kampf!',
          matchedName: 'Taubsi',
          timestamp: t0.add(const Duration(seconds: 20)),
          instanceIndex: 1,
        ),
      );
      expect(expired, isFalse);
      expect(events, hasLength(2));
      expect(events.first.pokemonId, 16);

      // Different instance or outside 10s window inserts as separate entry
      final staleEvents = <ScannerEvent>[
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 10,
          rawText: 'Raupy Lv. 4',
          matchedName: 'Raupy',
          timestamp: t0,
          instanceIndex: 1,
        ),
      ];
      final tooLate = DesktopTrackerDexController.insertOrUpgradeFeedEvent(
        staleEvents,
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 10,
          rawText: 'Käfersammler schickt Raupy in den Kampf!',
          matchedName: 'Raupy',
          timestamp: t0.add(const Duration(seconds: 15)),
          instanceIndex: 1,
        ),
      );
      expect(tooLate, isFalse);
      expect(staleEvents, hasLength(2));

      final diffInstance = DesktopTrackerDexController.insertOrUpgradeFeedEvent(
        staleEvents,
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 10,
          rawText: 'Käfersammler schickt Raupy in den Kampf!',
          matchedName: 'Raupy',
          timestamp: t0.add(const Duration(seconds: 1)),
          instanceIndex: 2,
        ),
      );
      expect(diffInstance, isFalse);
      expect(staleEvents, hasLength(3));
    });
  });

  group('Origin UI Badges, Runtime Locale Switch & Narrow Viewport (TDD)', () {
    late List<ScannerEvent> sampleEvents;
    late _MockMobileCameraSource mockCameraSource;
    late ValueNotifier<List<OcrScanLogEntry>> scanLogsNotifier;

    setUp(() {
      LocaleSettings.setLocale(AppLocale.de);
      sampleEvents = [
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 19,
          rawText: 'Teenager Joey schickt Rattfratz in den Kampf!',
          matchedName: 'Rattfratz',
          timestamp: DateTime(2026, 12, 19, 12, 0),
        ),
        ScannerEvent(
          type: ScannerEventType.gift,
          pokemonId: 133,
          rawText: 'Du hast Evoli erhalten!',
          matchedName: 'Evoli',
          timestamp: DateTime(2026, 12, 19, 12, 1),
        ),
        ScannerEvent(
          type: ScannerEventType.trade,
          pokemonId: 93,
          rawText: 'Kümmere dich gut um Alpollo!',
          matchedName: 'Alpollo',
          timestamp: DateTime(2026, 12, 19, 12, 2),
        ),
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 16,
          rawText: 'Ein wildes Taubsi erscheint!',
          matchedName: 'Taubsi',
          timestamp: DateTime(2026, 12, 19, 12, 3),
        ),
      ];
      mockCameraSource = _MockMobileCameraSource();
      scanLogsNotifier = ValueNotifier(const <OcrScanLogEntry>[]);
      when(() => mockCameraSource.scanLogsNotifier).thenReturn(scanLogsNotifier);
    });

    tearDown(() {
      LocaleSettings.setLocale(AppLocale.de);
      scanLogsNotifier.dispose();
    });

    testWidgets('DesktopEventFeedCard renders localized origin badges in DE and switches live to EN', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 600,
              child: DesktopEventFeedCard(
                tutorialKey: GlobalKey(),
                events: sampleEvents,
                activeDex: null,
                isDark: true,
                onClearEvents: () {},
                onEditEvent: (_) {},
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TRAINER-KAMPF'), findsOneWidget);
      expect(find.text('GESCHENK'), findsOneWidget);
      expect(find.text('TAUSCH'), findsOneWidget);
      expect(find.text('BEGEGNUNG'), findsOneWidget);

      LocaleSettings.setLocale(AppLocale.en);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 600,
              child: DesktopEventFeedCard(
                tutorialKey: GlobalKey(),
                events: sampleEvents,
                activeDex: null,
                isDark: true,
                onClearEvents: () {},
                onEditEvent: (_) {},
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TRAINER BATTLE'), findsOneWidget);
      expect(find.text('GIFT'), findsOneWidget);
      expect(find.text('TRADE'), findsOneWidget);
      expect(find.text('ENCOUNTER'), findsOneWidget);
    });

    testWidgets('DesktopTargetFocusCard shows localized TRAINER-KAMPF badge instead of raw enum name', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopTargetFocusCard(
              latestEvent: sampleEvents.first,
              activeFocusEvents: [sampleEvents.first],
              activeEvolutionStatus: null,
              activeDex: null,
              isDark: true,
              onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TRAINER-KAMPF'), findsOneWidget);
      expect(find.text('TRAINERBATTLE'), findsNothing);
    });

    testWidgets('DesktopTargetFocusCard shows localized TRAINER-KAMPF badge in multi-trainer battle', (tester) async {
      final multiTrainerEvents = [
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 19,
          rawText: 'Zwillinge schicken Rattfratz und Taubsi in den Kampf!',
          matchedName: 'Rattfratz',
          timestamp: DateTime(2026, 12, 19, 12, 0),
        ),
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 16,
          rawText: 'Zwillinge schicken Rattfratz und Taubsi in den Kampf!',
          matchedName: 'Taubsi',
          timestamp: DateTime(2026, 12, 19, 12, 0),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: DesktopTargetFocusCard(
                latestEvent: multiTrainerEvents.first,
                activeFocusEvents: multiTrainerEvents,
                activeEvolutionStatus: null,
                activeDex: null,
                isDark: true,
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('badge_multi_encounter')), findsOneWidget);
      expect(find.text('TRAINER-KAMPF'), findsOneWidget);

      LocaleSettings.setLocale(AppLocale.en);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: DesktopTargetFocusCard(
                latestEvent: multiTrainerEvents.first,
                activeFocusEvents: multiTrainerEvents,
                activeEvolutionStatus: null,
                activeDex: null,
                isDark: true,
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
                onSelectAlternative: ({required pokemonId, required pokemonName}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('TRAINER BATTLE'), findsOneWidget);
    });

    testWidgets('MobileFeedDiagnoseTab displays localized origin badges in DE and EN', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MobileFeedDiagnoseTab(
              events: sampleEvents,
              cameraSource: mockCameraSource,
              onCorrectEvent: (_) {},
              onDeleteEvent: (_) {},
              onMarkCaught: (_, {isShiny = false, isAlpha = false}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('TRAINER-KAMPF ·'), findsOneWidget);
      expect(find.textContaining('GESCHENK ·'), findsOneWidget);
      expect(find.textContaining('TAUSCH ·'), findsOneWidget);
      expect(find.textContaining('BEGEGNUNG ·'), findsOneWidget);
    });

    testWidgets('320x480 narrow viewport: DesktopEventFeedCard & MobileEventCorrectionDialog render with zero overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: DesktopEventFeedCard(
                tutorialKey: GlobalKey(),
                events: sampleEvents,
                activeDex: null,
                isDark: false,
                onClearEvents: () {},
                onEditEvent: (_) {},
                onMarkCaught: (_, {required isShiny, required isAlpha}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final allPokemon = [_testPokemon(19, 'Rattfratz', 'Rattata')];
      ScannerEvent? updatedResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showMobileEventCorrectionDialog(
                  context: ctx,
                  event: sampleEvents.first,
                  allPokemon: allPokemon,
                  onEventUpdated: (ev) => updatedResult = ev,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Trainer-Kampf'), findsWidgets);
      expect(find.text('Geschenk'), findsWidgets);
      expect(find.text('Tausch'), findsWidgets);

      await tester.ensureVisible(find.text('Rattfratz (#19)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rattfratz (#19)'));
      await tester.pumpAndSettle();
      expect(updatedResult?.type, ScannerEventType.trainerBattle);
    });
  });
}
