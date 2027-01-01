import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/api/local_api_server.dart';
import 'package:pkscope_core/pkscope_core.dart';

class _EventsTestBackend implements LocalApiBackend {
  final List<EventDistribution> events = [
    const EventDistribution(
      eventId: 'g6_mew',
      pokemonId: 151,
      generation: 6,
      category: 'MAIN_GEN6',
      regionCode: 'EU',
      distributionType: 'SERIAL_CODE',
      titleEn: '20th Mew',
      titleDe: '20. Mew',
      lifecycleStatus: 'expired',
    ),
    const EventDistribution(
      eventId: 'home_meloetta',
      pokemonId: 648,
      generation: 9,
      category: 'HOME',
      regionCode: 'GLOBAL',
      distributionType: 'HOME_GIFT',
      titleEn: 'HOME Meloetta',
      titleDe: 'HOME Meloetta',
      lifecycleStatus: 'permanent',
    ),
  ];
  final List<EventInstance> instances = [];

  @override
  Future<List<Map<String, dynamic>>> listEvents({Map<String, String>? query}) async {
    final q = query ?? const {};
    return events
        .where(
          (e) => e.matchesFilters(
            regions: q['region'] != null ? [q['region']!] : null,
            categories: q['category'] != null ? [q['category']!] : null,
            generationFilter: int.tryParse(q['generation'] ?? ''),
            searchQuery: q['q'],
          ),
        )
        .map((e) => e.toJson())
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> getEventById(String eventId) async =>
      events.where((e) => e.eventId == eventId).firstOrNull?.toJson();

  @override
  Future<List<Map<String, dynamic>>> listEventInstances(String dexId, {String? eventId}) async =>
      instances
          .where((i) => i.dexId == dexId && (eventId == null || i.eventId == eventId))
          .map((i) => i.toJson())
          .toList();

  @override
  Future<Map<String, dynamic>> createEventInstance(String dexId, Map<String, dynamic> body) async {
    final inst = EventInstance.fromMap({...body, 'dex_id': dexId});
    instances.add(inst);
    return inst.toJson();
  }

  @override
  Future<Map<String, dynamic>?> updateEventInstance(String dexId, String instanceId, Map<String, dynamic> body) async {
    final idx = instances.indexWhere((i) => i.dexId == dexId && i.id == instanceId);
    if (idx < 0) return null;
    final updated = EventInstance.fromMap({...instances[idx].toMap(), ...body, 'id': instanceId, 'dex_id': dexId});
    instances[idx] = updated;
    return updated.toJson();
  }

  @override
  Future<bool> deleteEventInstance(String dexId, String instanceId) async {
    final before = instances.length;
    instances.removeWhere((i) => i.dexId == dexId && i.id == instanceId);
    return instances.length < before;
  }

  // Unused stubs
  @override
  Future<Map<String, dynamic>> getStatus() async => {'ok': true};
  @override
  Future<List<Map<String, dynamic>>> listDexes() async => const [];
  @override
  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body) async => body;
  @override
  Future<Map<String, dynamic>?> updateDex(String dexId, Map<String, dynamic> body) async => null;
  @override
  Future<bool> deleteDex(String dexId) async => false;
  @override
  Future<Map<String, dynamic>?> getDexEntries(String dexId) async => null;
  @override
  Future<Map<String, dynamic>?> markPokemon(Map<String, dynamic> body) async => null;
  @override
  Future<Map<String, dynamic>?> markPokemonBatch(Map<String, dynamic> body) async => null;
  @override
  Future<Map<String, dynamic>> listFolders() async => const {'folders': [], 'structure': {}};
  @override
  Future<Map<String, dynamic>> createFolder(String title) async => const {};
  @override
  Future<bool> deleteFolder(String folderId, {bool recursive = false}) async => false;
  @override
  Future<List<Map<String, dynamic>>> searchPokemon(String query) async => const [];
  @override
  Future<List<Map<String, dynamic>>> listShinyHunts() async => const [];
  @override
  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body) async => const {};
  @override
  Future<Map<String, dynamic>?> updateShinyHunt(String id, Map<String, dynamic> body) async => null;
  @override
  Future<bool> deleteShinyHunt(String id) async => false;
  @override
  Future<Map<String, dynamic>?> incrementShinyHunt({String? huntId, String? instanceId, int step = 1}) async => null;
  @override
  Future<Map<String, dynamic>?> addShinyPhase({required String huntId, int? caughtPokemonId, String? caughtPokemonName, String? caughtFormName, String? caughtGender, bool removeFromTargetForms = false, int? encounters, bool caught = false}) async => null;
  @override
  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) async => const {};
  @override
  Future<Map<String, dynamic>> triggerSync() async => const {};
  @override
  Future<Map<String, dynamic>> getSettings() async => const {};
  @override
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) async => const {};
  @override
  Future<Map<String, dynamic>> getTrackerStatus() async => const {};
  @override
  Future<List<Map<String, dynamic>>> listTrackerWindows() async => const [];
  @override
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body) async => const {};
  @override
  Future<Map<String, dynamic>> stopTracker() async => const {};
  @override
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body) async => const {};
}

void main() {
  test('LocalApiServer + PKScopeApiClient support /api/events and /api/dexes/:dexId/event-instances CRUD', () async {
    final tempDir = Directory.systemTemp.createTempSync('pkscope_api_ev_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final backend = _EventsTestBackend();
    final server = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      requestedPort: 0,
      customToken: 'test_token_1234567890_abcdef',
    );
    await server.start();
    addTearDown(() => server.stop());

    final client = PKScopeApiClient(
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      token: 'test_token_1234567890_abcdef',
    );
    addTearDown(client.close);

    final allEvents = await client.listEvents();
    expect(allEvents.length, 2);

    final filtered = await client.listEvents(query: {'region': 'EU'});
    expect(filtered.single['event_id'], 'g6_mew');

    final detail = await client.getEventById('home_meloetta');
    expect(detail['category'], 'HOME');

    final created = await client.createEventInstance('dex_1', {
      'id': 'i1',
      'event_id': 'g6_mew',
      'language': 'GER',
      'notes': 'Self redeemed',
    });
    expect(created['id'], 'i1');

    final list = await client.listEventInstances('dex_1', eventId: 'g6_mew');
    expect(list.length, 1);

    final updated = await client.updateEventInstance('dex_1', 'i1', {
      'notes': 'Updated note',
    });
    expect(updated['notes'], 'Updated note');

    await client.deleteEventInstance('dex_1', 'i1');
    expect(await client.listEventInstances('dex_1'), isEmpty);
  });
}
