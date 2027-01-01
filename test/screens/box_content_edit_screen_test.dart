import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/screens/dex/box_content_edit_screen.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Pokemon makePokemon(int id, String name) => Pokemon(
    id: id,
    nameDe: name,
    nameEn: name,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: 1,
    eggGroups: const ['monster'],
    weight: 10.0,
    speed: 50,
    forms: const [],
  );

  UserDex makeDex(List<String> pokemonIds, {int columns = 2, int rows = 1}) => UserDex(
    id: 'dex_full_box_test',
    title: 'Test Dex',
    region: 'kanto_regional',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    customBoxes: [
      CustomBoxState(
        title: 'Box 1',
        pokemonIds: pokemonIds,
        columns: columns,
        rows: rows,
      ),
    ],
  );

  group('BoxContentEditScreen - Issue #135 full box placeholder safety', () {
    setUp(() {
      LocaleSettings.setLocaleSync(AppLocale.en);
    });

    testWidgets('does not overwrite Slot 0 and shows SnackBar warning when box is full', (
      WidgetTester tester,
    ) async {
      final p1 = makePokemon(1, 'Bulbasaur');
      final p2 = makePokemon(4, 'Charmander');
      final entries = [
        DexDisplayEntry(pokemon: p1, uniqueId: '1_normal', displaySuffix: '', imageUrl: ''),
        DexDisplayEntry(pokemon: p2, uniqueId: '4_normal', displaySuffix: '', imageUrl: ''),
      ];
      final dex = makeDex(['1_normal__1', '4_normal__2'], columns: 2, rows: 1);

      await tester.pumpWidget(
        MaterialApp(
          home: BoxContentEditScreen(
            dex: dex,
            boxIndex: 0,
            allAvailableEntries: entries,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('box_content_insert_placeholder')));
      await tester.pumpAndSettle();

      // Slot 0 and Slot 1 must remain completely untouched
      expect(dex.customBoxes[0].pokemonIds[0], equals('1_normal__1'));
      expect(dex.customBoxes[0].pokemonIds[1], equals('4_normal__2'));
      expect(DexLogicHelper.isPlaceholder(dex.customBoxes[0].pokemonIds[0]), isFalse);
      // Warning feedback must be shown to the user
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(t.box_edit_box_full), findsOneWidget);
    });

    testWidgets('shows localized DE warning on full box and renders cleanly on 320x480 viewport', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      LocaleSettings.setLocaleSync(AppLocale.de);
      final p1 = makePokemon(1, 'Bisasam');
      final entries = [
        DexDisplayEntry(pokemon: p1, uniqueId: '1_normal', displaySuffix: '', imageUrl: ''),
      ];
      final dex = makeDex(['1_normal__1'], columns: 1, rows: 1);

      await tester.pumpWidget(
        MaterialApp(
          home: BoxContentEditScreen(
            dex: dex,
            boxIndex: 0,
            allAvailableEntries: entries,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('box_content_insert_placeholder')));
      await tester.pumpAndSettle();

      expect(dex.customBoxes[0].pokemonIds[0], equals('1_normal__1'));
      expect(find.text(t.box_edit_box_full), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('inserts placeholder into first empty slot when box has free space', (
      WidgetTester tester,
    ) async {
      final p1 = makePokemon(1, 'Bulbasaur');
      final entries = [
        DexDisplayEntry(pokemon: p1, uniqueId: '1_normal', displaySuffix: '', imageUrl: ''),
      ];
      final dex = makeDex(['1_normal__1', ''], columns: 2, rows: 1);

      await tester.pumpWidget(
        MaterialApp(
          home: BoxContentEditScreen(
            dex: dex,
            boxIndex: 0,
            allAvailableEntries: entries,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('box_content_insert_placeholder')));
      await tester.pumpAndSettle();

      expect(dex.customBoxes[0].pokemonIds[0], equals('1_normal__1'));
      expect(DexLogicHelper.isPlaceholder(dex.customBoxes[0].pokemonIds[1]), isTrue);
    });
  });
}
