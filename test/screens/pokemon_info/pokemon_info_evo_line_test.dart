import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/pokemon_info/widgets/evolution_line_batch_button.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

DexDisplayEntry _entry({
  required int id,
  required String name,
  required int chainId,
  String uniqueId = '',
  String formName = 'normal',
  String formType = 'normal',
}) {
  final form = PokemonForm(
    name: formName,
    formType: formType,
    minGen: 1,
    imageId: id,
    types: const ['fire'],
    exclusiveRegions: const [],
  );
  return DexDisplayEntry(
    pokemon: Pokemon(
      id: id,
      nameDe: name,
      nameEn: name,
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 45,
      evolutionChainId: chainId,
      eggGroups: const [],
      weight: 10.0,
      speed: 50,
      forms: [form],
    ),
    uniqueId: uniqueId.isEmpty ? '$id' : uniqueId,
    displaySuffix: formName == 'normal' ? '' : formName,
    imageUrl: '',
    form: form,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  group('EvolutionLineBatchButton', () {
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSync;
    late DexProvider dexProvider;
    late UserDex dex;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      LocaleSettings.setLocale(AppLocale.de);
      mockDb = MockDatabaseService();
      mockSync = MockSyncCoordinator();
      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockSync.triggerAutoUpload()).thenReturn(null);
      when(() => mockSync.dispose()).thenReturn(null);
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any())).thenAnswer((_) async {});

      dexProvider = DexProvider(databaseService: mockDb, syncCoordinator: mockSync);
      await dexProvider.initialized;

      dex = UserDex(
        id: 'd1',
        title: 'National',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      dexProvider.addUserDexForTesting(dex);
    });

    tearDown(() => dexProvider.dispose());

    testWidgets('toggles only Alolan evo line, offers Undo, and hides button for single-stage', (tester) async {
      final kVulpix = _entry(id: 37, name: 'Vulpix', chainId: 15);
      final kNinetales = _entry(id: 38, name: 'Vulnona', chainId: 15);
      final aVulpix = _entry(id: 37, name: 'Vulpix', chainId: 15, uniqueId: '37_alola', formName: 'alola', formType: 'regional');
      final aNinetales = _entry(id: 38, name: 'Vulnona', chainId: 15, uniqueId: '38_alola', formName: 'alola', formType: 'regional');
      final ditto = _entry(id: 132, name: 'Ditto', chainId: 66);
      final all = [kVulpix, kNinetales, aVulpix, aNinetales, ditto];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EvolutionLineBatchButton(
              entry: aVulpix,
              allEntries: all,
              liveDex: dex,
              provider: dexProvider,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btn = find.byKey(const Key('evo_line_batch_toggle_btn'));
      expect(btn, findsOneWidget);

      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(dex.caughtIds, containsAll(['37_alola', '38_alola']));
      expect(dex.caughtIds, isNot(contains('37')));
      expect(dex.caughtIds, isNot(contains('38')));
      expect(find.text('Rückgängig'), findsOneWidget);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(dex.caughtIds, isEmpty);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EvolutionLineBatchButton(
              entry: ditto,
              allEntries: all,
              liveDex: dex,
              provider: dexProvider,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('evo_line_batch_toggle_btn')), findsNothing);
    });
  });
}
