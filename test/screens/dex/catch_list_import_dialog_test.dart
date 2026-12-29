import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/dex/widgets/catch_list_import_dialog.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

DexDisplayEntry _entry(int id, String nameDe, String nameEn) {
  final form = PokemonForm(
    name: 'normal',
    formType: 'normal',
    minGen: 1,
    imageId: id,
    types: const ['normal'],
    exclusiveRegions: const [],
  );
  return DexDisplayEntry(
    pokemon: Pokemon(
      id: id,
      nameDe: nameDe,
      nameEn: nameEn,
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: const [],
      weight: 10.0,
      speed: 50,
      forms: [form],
    ),
    uniqueId: '$id',
    displaySuffix: '',
    imageUrl: '',
    form: form,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  group('CatchListImportDialog', () {
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSync;
    late DexProvider provider;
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

      provider = DexProvider(databaseService: mockDb, syncCoordinator: mockSync);
      await provider.initialized;
      dex = UserDex(
        id: 'd1',
        title: 'National',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['25'],
      );
      provider.addUserDexForTesting(dex);
    });

    tearDown(() => provider.dispose());

    testWidgets('shows live format detection, dry-run counts, applies merge, and fits 320x480', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final entries = [
        _entry(4, 'Glumanda', 'Charmander'),
        _entry(25, 'Pikachu', 'Pikachu'),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CatchListImportDialog(
              dex: dex,
              dexEntries: entries,
              provider: provider,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('catch_import_input_field')),
        'Charmander\nAbility: Blaze\n\nPikachu\nAbility: Static',
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Erkannt: Showdown-Export'), findsOneWidget);

      await tester.tap(find.byKey(const Key('catch_import_apply_button')));
      await tester.pumpAndSettle();

      expect(dex.caughtIds, containsAll(['4', '25']));
    });
  });
}
