import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/ribbon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/screens/settings/widgets/misc_settings_cards.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/dex_storage_service.dart';
import 'package:pkscope/services/shiny_lock_service.dart';
import 'package:pkscope_core/models.dart' show EventDistribution, EventInstance;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDexProvider extends ChangeNotifier implements DexProvider {
  @override
  List<UserDex> get userDexes => const [];

  @override
  List<EventInstance> get eventInstances => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeEventRestoreDb extends Fake implements DatabaseService {
  final List<EventInstance> savedInstances = [];
  final List<UserDex> savedDexes = [];
  final List<String> deletedDexIds = [];
  List<EventDistribution> eventDistributions = const [];

  @override
  Future<List<Pokemon>> getAllPokemon() async => const [];

  @override
  Future<List<Ribbon>> getAllRibbons() async => const [];

  @override
  Future<void> deleteUserDex(String dexId) async {
    deletedDexIds.add(dexId);
    savedDexes.removeWhere((d) => d.id == dexId);
    savedInstances.removeWhere((i) => i.dexId == dexId);
  }

  @override
  Future<List<UserDex>> getAllUserDexes() async => List.of(savedDexes);

  @override
  Future<List<EventDistribution>> getAllEventDistributions({
    bool forceRefresh = false,
  }) async =>
      List.of(eventDistributions);

  @override
  Future<List<DexFolder>> getAllFolders() async => const [];

  @override
  Future<Map<String, List<String>>> getStructure() async => {'root': []};

  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getScannerTemplates({
    String? kind,
    bool includeDeleted = false,
  }) async =>
      const [];

  @override
  Future<List<EventInstance>> getAllEventInstances({
    bool includeDeleted = false,
  }) async =>
      List.of(savedInstances);

  @override
  Future<void> saveEventInstance(EventInstance instance) async {
    savedInstances.removeWhere((i) => i.id == instance.id);
    savedInstances.add(instance);
  }

  @override
  Future<void> saveUserDexWithPokemon(UserDex dex) async {
    savedDexes.removeWhere((d) => d.id == dex.id);
    savedDexes.add(dex);
  }

  @override
  Future<void> saveStructure(Map<String, List<String>> structure) async {}

  @override
  Future<void> clearUserData() async {
    savedDexes.clear();
    savedInstances.clear();
  }

  @override
  Future<void> restoreFullBackupTransactionally({
    required List<DexFolder> folders,
    required List<UserDex> dexes,
    required Map<String, List<String>> structure,
    List<ShinyHunt> shinyHunts = const [],
    List<Map<String, dynamic>> scannerTemplates = const [],
    List<EventInstance> eventInstances = const [],
  }) async {
    savedDexes
      ..clear()
      ..addAll(dexes);
    savedInstances
      ..clear()
      ..addAll(eventInstances);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName;
    if (name == #getAllPokemon ||
        name == #getAllRibbons ||
        name == #getAllMoves ||
        name == #getAllAbilities ||
        name == #getAllEventDistributions ||
        name == #getSpecialObtainables) {
      return Future.value(const []);
    }
    if (name == #getMovesCount || name == #getAbilitiesCount) {
      return Future.value(0);
    }
    if (name == #getAllDexOrders) return Future.value(<String, List<int>>{});
    if (name == #getBallUrls) return Future.value(<String, String>{});
    return Future<void>.value();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('shouldAutoRefreshEventFeed respects toggle and 24h cooldown', () {
    final now = DateTime.utc(2026, 12, 26, 12, 0).millisecondsSinceEpoch;
    const dayMs = 24 * 60 * 60 * 1000;

    expect(
      DexProvider.shouldAutoRefreshEventFeed(
        enabled: false,
        lastRefreshMs: 0,
        nowMs: now,
      ),
      isFalse,
    );
    expect(
      DexProvider.shouldAutoRefreshEventFeed(
        enabled: true,
        lastRefreshMs: 0,
        nowMs: now,
      ),
      isTrue,
    );
    expect(
      DexProvider.shouldAutoRefreshEventFeed(
        enabled: true,
        lastRefreshMs: now - (dayMs - 1000),
        nowMs: now,
      ),
      isFalse,
    );
    expect(
      DexProvider.shouldAutoRefreshEventFeed(
        enabled: true,
        lastRefreshMs: now - dayMs,
        nowMs: now,
      ),
      isTrue,
    );
  });

  test('restoreFromJsonData restores active event_instances and exportJsonFromDatabaseService includes them', () async {
    final fakeDb = _FakeEventRestoreDb();
    final provider = DexProvider(databaseService: fakeDb);
    final dex = UserDex(
      id: 'dex_restore_ev',
      title: 'Event Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );

    const active = EventInstance(
      id: 'inst_active_1',
      dexId: 'dex_restore_ev',
      eventId: 'ev_1',
      language: 'GER',
      notes: 'Self redeemed',
      createdAt: 100,
      updatedAt: 100,
      deletedAt: 0,
    );
    const deleted = EventInstance(
      id: 'inst_deleted_2',
      dexId: 'dex_restore_ev',
      eventId: 'ev_1',
      language: 'ENG',
      notes: 'Should be skipped',
      createdAt: 100,
      updatedAt: 200,
      deletedAt: 200,
    );

    await provider.restoreFromJsonData({
      'dexes': [dex.toJson()],
      'folders': const [],
      'structure': {'root': [dex.id]},
      'shiny_hunts': const [],
      'event_instances': [active.toMap(), deleted.toMap()],
    });

    expect(provider.eventInstances.any((i) => i.id == 'inst_active_1'), isTrue);
    expect(provider.eventInstances.any((i) => i.id == 'inst_deleted_2'), isFalse);
    expect(fakeDb.savedInstances.map((i) => i.id).toList(), ['inst_active_1']);

    String? exportedJson;
    await DexStorageService.exportJsonFromDatabaseService(
      dbService: fakeDb,
      saveOverride: (name, jsonStr) async {
        exportedJson = jsonStr;
        return name;
      },
    );
    expect(exportedJson, isNotNull);
    expect(exportedJson, contains('inst_active_1'));
    expect(exportedJson, isNot(contains('inst_deleted_2')));
  });

  testWidgets('DataManagementCard exposes ZIP backup export and import tiles', (tester) async {
    await LocaleSettings.setLocale(AppLocale.en);
    final provider = _FakeDexProvider();
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<DexProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: DataManagementCard()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_export_zip_tile')), findsOneWidget);
    expect(find.byKey(const Key('settings_import_zip_tile')), findsOneWidget);
  });

  testWidgets('EditDexDialog hides non-event switches for event_dex and shows localized filter chips', (tester) async {
    await LocaleSettings.setLocale(AppLocale.de);
    final provider = _FakeDexProvider();
    final eventDex = UserDex(
      id: 'ev_dlg',
      title: 'Event Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: EditDexDialog(dex: eventDex, provider: provider),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Irrelevant switches hidden
    expect(find.byKey(const Key('edit_switch_include_trades')), findsNothing);
    expect(find.byKey(const Key('edit_switch_include_gifts')), findsNothing);
    expect(find.byKey(const Key('edit_switch_include_glitch')), findsNothing);
    expect(find.text(t.include_genders), findsNothing);
    expect(find.text(t.include_forms), findsNothing);

    // Shiny Dex kept + localized labels shown instead of raw enums
    expect(find.text(t.shiny_dex), findsOneWidget);
    expect(find.text('Gen 9'), findsOneWidget);
    expect(find.text('MAIN_GEN9'), findsNothing);
    expect(find.text('LOCAL_IN_LIFE'), findsNothing);
    expect(find.text(t.event_type_local_in_life), findsOneWidget);
  });

  test('reloadFromDatabase reloads eventInstances and eventDistributions and registers shiny locks', () async {
    final fakeDb = _FakeEventRestoreDb();
    final provider = DexProvider(databaseService: fakeDb);

    // Simulate cloud sync inserting rows directly into SQLite after initial load.
    const syncedInstance = EventInstance(
      id: 'inst_cloud_1',
      dexId: 'dex_cloud',
      eventId: 'ev_cloud_locked',
      language: 'JPN',
      notes: 'Synced from another device',
    );
    const syncedDistribution = EventDistribution(
      eventId: 'ev_cloud_locked',
      pokemonId: 151,
      generation: 9,
      category: 'MAIN_GEN9',
      shinyType: 'shiny_locked',
      titleEn: 'Cloud Locked Mew',
    );
    fakeDb.savedInstances.add(syncedInstance);
    fakeDb.eventDistributions = [syncedDistribution];

    await provider.reloadFromDatabase();

    expect(provider.eventInstances.map((i) => i.id), ['inst_cloud_1']);
    expect(provider.eventDistributions.map((e) => e.eventId), ['ev_cloud_locked']);
    expect(ShinyLockService.getEventShinyType('ev_cloud_locked'), 'shiny_locked');
  });

  test('restoreFromJsonData clears pre-existing event_instances for both full and legacy backups', () async {
    final fakeDb = _FakeEventRestoreDb();
    final provider = DexProvider(databaseService: fakeDb);
    final dex = UserDex(
      id: 'dex_legacy_ev',
      title: 'Legacy Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );

    const staleInstance = EventInstance(
      id: 'inst_stale',
      dexId: 'dex_legacy_ev',
      eventId: 'ev_old',
      language: 'GER',
    );
    fakeDb.savedInstances.add(staleInstance);
    provider.eventInstances = [staleInstance];

    // Legacy backup payload without event_instances key
    await provider.restoreFromJsonData({
      'dexes': [dex.toJson()],
      'folders': const [],
      'structure': {'root': [dex.id]},
      'shiny_hunts': const [],
    });

    expect(fakeDb.savedInstances, isEmpty);
    expect(provider.eventInstances, isEmpty);

    // Now seed stale again and restore with a replacement instance
    fakeDb.savedInstances.add(staleInstance);
    provider.eventInstances = [staleInstance];
    const replacement = EventInstance(
      id: 'inst_new',
      dexId: 'dex_legacy_ev',
      eventId: 'ev_new',
      language: 'ENG',
    );
    await provider.restoreFromJsonData({
      'dexes': [dex.toJson()],
      'folders': const [],
      'structure': {'root': [dex.id]},
      'shiny_hunts': const [],
      'event_instances': [replacement.toMap()],
    });

    expect(fakeDb.savedInstances.map((i) => i.id).toList(), ['inst_new']);
    expect(provider.eventInstances.map((i) => i.id).toList(), ['inst_new']);
  });

  test('deleteDex removes eventInstances belonging to deleted dex only', () async {
    final fakeDb = _FakeEventRestoreDb();
    final provider = DexProvider(databaseService: fakeDb);
    final dexA = UserDex(
      id: 'dex_del_a',
      title: 'Delete A',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    final dexB = UserDex(
      id: 'dex_keep_b',
      title: 'Keep B',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );

    const instA = EventInstance(
      id: 'inst_del_a1',
      dexId: 'dex_del_a',
      eventId: 'ev_1',
      language: 'GER',
    );
    const instB = EventInstance(
      id: 'inst_keep_b1',
      dexId: 'dex_keep_b',
      eventId: 'ev_1',
      language: 'ENG',
    );
    provider.eventInstances = [instA, instB];
    await provider.restoreFromJsonData({
      'dexes': [dexA.toJson(), dexB.toJson()],
      'folders': const [],
      'structure': {'root': [dexA.id, dexB.id]},
      'shiny_hunts': const [],
      'event_instances': [instA.toMap(), instB.toMap()],
    });

    await provider.deleteDex(dexA.id);

    expect(fakeDb.deletedDexIds, [dexA.id]);
    expect(provider.eventInstances.map((i) => i.id).toList(), ['inst_keep_b1']);
  });
}
