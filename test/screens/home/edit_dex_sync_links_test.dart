import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDb extends Mock implements DatabaseService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(
      UserDex(
        id: 'dummy',
        title: 'dummy',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
    registerFallbackValue(<String, List<String>>{});
  });

  testWidgets('EditDexDialog allows adding bidirectional link, saving symmetrically, and running backfill', (tester) async {
    LocaleSettings.setLocale(AppLocale.en);
    SharedPreferences.setMockInitialValues({});
    final mockDb = _MockDb();
    when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
    when(() => mockDb.getAllDexOrders()).thenAnswer(
      (_) async => {
        'hoenn': [25],
        'national_overall': [25],
      },
    );
    when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
    when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
    when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
    when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
    when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
    when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
    when(
      () => mockDb.savePokemonStatus(
        any(),
        any(),
        isCaught: any(named: 'isCaught'),
        isShiny: any(named: 'isShiny'),
        isIgnored: any(named: 'isIgnored'),
        isAlpha: any(named: 'isAlpha'),
      ),
    ).thenAnswer((_) async {});

    final provider = DexProvider(databaseService: mockDb);
    await provider.initialized;
    addTearDown(provider.dispose);

    final hoenn = UserDex(
      id: 'hoenn',
      title: 'Hoenn Dex',
      region: 'hoenn',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['25_normal'],
    );
    final nat = UserDex(
      id: 'nat',
      title: 'National Dex',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    provider.userDexes = [hoenn, nat];

    await tester.pumpWidget(
      ChangeNotifierProvider<DexProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => EditDexDialog(provider: provider, dex: hoenn),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Expand Auto-Sync section
    final sectionTitle = find.text('Auto-Sync / Linked Dexes');
    await tester.ensureVisible(sectionTitle);
    await tester.tap(sectionTitle);
    await tester.pumpAndSettle();

    // Add link to National Dex
    final addBtn = find.byKey(const Key('dex_sync_add_link_btn'));
    await tester.ensureVisible(addBtn);
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('National Dex'));
    await tester.pumpAndSettle();

    // Switch direction to bidirectional
    final dirDropdown = find.byKey(const Key('dex_sync_dir_nat'));
    await tester.ensureVisible(dirDropdown);
    await tester.tap(dirDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two-way (↔)').last);
    await tester.pumpAndSettle();

    // Run backfill
    final backfillBtn = find.byKey(const Key('dex_sync_backfill_btn'));
    await tester.ensureVisible(backfillBtn);
    await tester.tap(backfillBtn);
    await tester.pumpAndSettle();

    expect(nat.caughtIds.contains('25_normal'), isTrue);

    // Save dialog and verify symmetric link
    await tester.tap(find.textContaining(t.save));
    await tester.pumpAndSettle();

    expect(hoenn.syncLinks.any((l) => l.targetDexId == 'nat'), isTrue);
    expect(nat.syncLinks.any((l) => l.targetDexId == 'hoenn'), isTrue);
  });
}
