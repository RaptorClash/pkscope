import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/pokemon_info/widgets/collector_metadata_card.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/utils/region_game_helper.dart';

class MockDexProvider extends Mock implements DexProvider {
  final List<VoidCallback> _listeners = [];

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  @override
  void notifyListeners() {
    for (final listener in List<VoidCallback>.from(_listeners)) {
      listener();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDexProvider mockProvider;
  late UserDex dex;
  late List<PokemonEntryMetadata> savedMetadata;

  final pikachu = Pokemon(
    id: 25,
    nameDe: 'Pikachu',
    nameEn: 'Pikachu',
    hasGenderDifferences: true,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: 10,
    eggGroups: ['field', 'fairy'],
    weight: 6.0,
    speed: 90,
    forms: [],
  );

  final entry = DexDisplayEntry(
    pokemon: pikachu,
    uniqueId: '25',
    displaySuffix: '',
    imageUrl: '',
  );

  setUpAll(() {
    registerFallbackValue(const PokemonEntryMetadata.empty());
  });

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
    mockProvider = MockDexProvider();
    savedMetadata = [];
    dex = UserDex.fallback('dex_1');

    when(() => mockProvider.userDexes).thenAnswer((_) => [dex]);
    when(() => mockProvider.ballUrls).thenReturn({
      'poke_ball': '',
      'moon_ball': '',
      'luxury_ball': '',
    });
    when(
      () => mockProvider.updatePokemonMetadata(any(), any(), any()),
    ).thenAnswer((invocation) async {
      final meta = invocation.positionalArguments[2] as PokemonEntryMetadata;
      savedMetadata.add(meta);
      if (meta.isEmpty) {
        dex.entryMetadata.remove('25');
      } else {
        dex.entryMetadata['25'] = meta;
      }
      mockProvider.notifyListeners();
    });
  });

  Widget buildSubject({Size size = const Size(480, 900)}) {
    return TranslationProvider(
      child: Builder(
        builder: (context) => ChangeNotifierProvider<DexProvider>.value(
          value: mockProvider,
          child: MaterialApp(
            locale: TranslationProvider.of(context).flutterLocale,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: size.width,
                  child: CollectorMetadataCard(entry: entry, dexId: 'dex_1'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('CollectorMetadataCard', () {
    testWidgets('renders empty hint when collapsed with no metadata', (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      expect(find.text(t.collector_metadata_title), findsOneWidget);
      expect(find.text(t.collector_metadata_empty_hint), findsOneWidget);
    });

    testWidgets('renders preview chips in collapsed header when metadata exists', (tester) async {
      dex.entryMetadata['25'] = PokemonEntryMetadata(
        ball: 'moon_ball',
        caughtDate: '2026-08-14',
        originGame: 'emerald',
        notes: '6IV Ribbon Master',
      );

      await tester.pumpWidget(buildSubject());
      await tester.pump();

      expect(find.text(t.ball_moon_ball), findsOneWidget);
      expect(find.text(RegionGameHelper.getTranslatedGameName('emerald')), findsOneWidget);
      expect(find.text('2026-08-14'), findsOneWidget);
      expect(find.text(t.collector_metadata_note_badge), findsOneWidget);
    });

    testWidgets('selects Poké Ball, predefined/custom Origin Game, Today date, debounced note, and resets', (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      // Expand card
      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();

      // 1. Select Poké Ball
      await tester.tap(find.byKey(const Key('collector_metadata_ball_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.ball_moon_ball));
      await tester.pumpAndSettle();
      expect(dex.entryMetadata['25']?.ball, equals('moon_ball'));

      // 2. Select custom Origin Game free text
      await tester.tap(find.byKey(const Key('collector_metadata_game_picker')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('collector_metadata_game_search')),
        'Pokémon Box RS',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('collector_metadata_game_custom_option')));
      await tester.pumpAndSettle();
      expect(dex.entryMetadata['25']?.originGame, equals('Pokémon Box RS'));

      // 3. Set Today's date
      await tester.tap(find.byKey(const Key('collector_metadata_date_today')));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      final expectedDate =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      expect(dex.entryMetadata['25']?.caughtDate, equals(expectedDate));

      // 4. Enter note and verify debounced save
      await tester.enterText(
        find.byKey(const Key('collector_metadata_notes_field')),
        '6IV shiny from Bank',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(dex.entryMetadata['25']?.notes, equals('6IV shiny from Bank'));

      // 5. Reset all fields
      await tester.tap(find.byKey(const Key('collector_metadata_reset_button')));
      await tester.pumpAndSettle();
      expect(dex.entryMetadata.containsKey('25'), isFalse);
      expect(savedMetadata.last.isEmpty, isTrue);
    });

    testWidgets('renders without overflow on 320x480 narrow and 640x320 landscape viewports', (tester) async {
      dex.entryMetadata['25'] = PokemonEntryMetadata(
        ball: 'luxury_ball',
        caughtDate: '2026-08-14',
        originGame: 'pokemon_home',
        notes: 'Very long collector note to verify wrapping on tiny screens.',
      );

      // Narrow 320x480
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildSubject(size: const Size(320, 480)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Landscape 640x320
      tester.view.physicalSize = const Size(640, 320);
      await tester.pumpWidget(buildSubject(size: const Size(640, 320)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('stays visible when entry is uncaught and switches DE <-> EN at runtime', (tester) async {
      dex.caughtIds.remove('25');
      dex.entryMetadata['25'] = PokemonEntryMetadata(
        ball: 'moon_ball',
        originGame: 'pokemon_go',
      );

      LocaleSettings.setLocaleSync(AppLocale.de);
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();
      expect(find.text('Sammler-Metadaten'), findsOneWidget);
      expect(find.text('Pokémon GO'), findsOneWidget);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpAndSettle();
      expect(find.text('Collector Metadata'), findsOneWidget);
      expect(find.text('Pokémon GO'), findsOneWidget);
    });

    testWidgets('preserves pending debounced note when selecting a Poké Ball', (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('collector_metadata_notes_field')),
        'Keep me on ball pick',
      );
      // Do NOT wait for the 400ms debounce timer — open modal immediately.
      await tester.tap(find.byKey(const Key('collector_metadata_ball_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.ball_moon_ball));
      await tester.pumpAndSettle();

      expect(dex.entryMetadata['25']?.ball, equals('moon_ball'));
      expect(dex.entryMetadata['25']?.notes, equals('Keep me on ball pick'));
    });

    testWidgets('preserves pending debounced note when tapping Today button', (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('collector_metadata_notes_field')),
        'Keep me on today tap',
      );
      // Do NOT wait for the 400ms debounce timer — tap Today immediately.
      await tester.tap(find.byKey(const Key('collector_metadata_date_today')));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final expectedDate =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      expect(dex.entryMetadata['25']?.caughtDate, equals(expectedDate));
      expect(dex.entryMetadata['25']?.notes, equals('Keep me on today tap'));
    });

    testWidgets('highlights saved custom origin game in game picker and filters it', (tester) async {
      dex.entryMetadata['25'] = PokemonEntryMetadata(
        originGame: 'Pokémon Crystal VC',
      );

      await tester.pumpWidget(buildSubject());
      await tester.pump();

      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('collector_metadata_game_picker')));
      await tester.pumpAndSettle();

      final customTileFinder = find.byKey(
        const Key('collector_metadata_game_current_custom'),
      );
      expect(customTileFinder, findsOneWidget);
      expect(
        find.descendant(
          of: customTileFinder,
          matching: find.text('Pokémon Crystal VC'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: customTileFinder,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      // Matching query keeps custom tile visible and avoids duplicate "Use custom" entry.
      await tester.enterText(
        find.byKey(const Key('collector_metadata_game_search')),
        'pokémon crystal vc',
      );
      await tester.pumpAndSettle();
      expect(customTileFinder, findsOneWidget);
      expect(
        find.byKey(const Key('collector_metadata_game_custom_option')),
        findsNothing,
      );

      // Non-matching query hides custom tile.
      await tester.enterText(
        find.byKey(const Key('collector_metadata_game_search')),
        'zzzznonexistent',
      );
      await tester.pumpAndSettle();
      expect(customTileFinder, findsNothing);

      // Partial matching query brings it back and tapping preserves the saved value.
      await tester.enterText(
        find.byKey(const Key('collector_metadata_game_search')),
        'crystal',
      );
      await tester.pumpAndSettle();
      expect(customTileFinder, findsOneWidget);
      await tester.tap(customTileFinder);
      await tester.pumpAndSettle();

      expect(dex.entryMetadata['25']?.originGame, equals('Pokémon Crystal VC'));
    });

    testWidgets('closing ball and game pickers via X button does not persist', (tester) async {
      dex.entryMetadata['25'] = PokemonEntryMetadata(
        ball: 'moon_ball',
        originGame: 'emerald',
      );
      savedMetadata.clear();

      await tester.pumpWidget(buildSubject());
      await tester.pump();

      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('collector_metadata_ball_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('collector_metadata_game_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(savedMetadata, isEmpty);
    });

    testWidgets('flushes pending debounced note safely on dispose', (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      await tester.tap(find.text(t.collector_metadata_title));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('collector_metadata_notes_field')),
        'Flushed on dispose',
      );
      // Immediately unmount while debounce timer is still active.
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(dex.entryMetadata['25']?.notes, equals('Flushed on dispose'));
    });

    testWidgets('clamps out-of-range caughtDate when opening date picker', (tester) async {
      for (final date in ['1990-01-01', '2200-01-01']) {
        dex.entryMetadata['25'] = PokemonEntryMetadata(caughtDate: date);
        await tester.pumpWidget(buildSubject());
        await tester.pump();

        if (find.byKey(const Key('collector_metadata_date_picker')).evaluate().isEmpty) {
          await tester.tap(find.text(t.collector_metadata_title));
          await tester.pumpAndSettle();
        }

        await tester.tap(find.byKey(const Key('collector_metadata_date_picker')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(DatePickerDialog), findsOneWidget);

        // Dismiss the date picker dialog.
        await tester.tap(find.text('Cancel').first);
        await tester.pumpAndSettle();
      }
    });

    test('RegionGameHelper.getTranslatedGameName preserves custom free-text verbatim', () {
      LocaleSettings.setLocaleSync(AppLocale.de);
      expect(RegionGameHelper.getTranslatedGameName('pokemon_go'), equals('Pokémon GO'));
      expect(RegionGameHelper.getTranslatedGameName('pokemon_bank'), equals('Pokémon Bank'));
      expect(RegionGameHelper.getTranslatedGameName('pokemon_home'), equals('Pokémon HOME'));
      expect(RegionGameHelper.getTranslatedGameName('legends-arceus'), isNotEmpty);
      expect(RegionGameHelper.getTranslatedGameName('My custom hack'), equals('My custom hack'));
      expect(
        RegionGameHelper.collectorOriginGames,
        containsAll(['colosseum', 'xd', 'pokemon_go', 'pokemon_bank', 'pokemon_home', 'scarlet']),
      );
    });

    test('GoogleDriveSyncService.mergeForUpload preserves collector metadata fields', () {
      final local = <String, dynamic>{
        'format_version': 2,
        'user_pokemon': [
          {
            'dex_id': 'dex_1',
            'unique_id': '25',
            'is_caught': 1,
            'caught_ball': 'moon_ball',
            'caught_date': '2026-08-14',
            'origin_game': 'emerald',
            'notes': '6IV Ribbon Master',
            'updated_at': 200,
          },
        ],
      };
      final remote = <String, dynamic>{
        'format_version': 2,
        'user_pokemon': [
          {
            'dex_id': 'dex_1',
            'unique_id': '25',
            'is_caught': 1,
            'caught_ball': 'poke_ball',
            'future_field': 'keep_me',
            'updated_at': 100,
          },
        ],
      };

      final merged = GoogleDriveSyncService.mergeForUpload(local, remote);
      final row = (merged['user_pokemon'] as List).single as Map<String, dynamic>;
      expect(row['caught_ball'], equals('moon_ball'));
      expect(row['caught_date'], equals('2026-08-14'));
      expect(row['origin_game'], equals('emerald'));
      expect(row['notes'], equals('6IV Ribbon Master'));
      expect(row['future_field'], equals('keep_me'));
    });
  });
}
