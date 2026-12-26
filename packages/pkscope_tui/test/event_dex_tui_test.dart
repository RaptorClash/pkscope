import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

void main() {
  test('CoreDexEntryBuilder expands event_dex in both by_event and by_pokemon modes', () {
    final basePokemon = [
      Pokemon(
        id: 151,
        nameDe: 'Mew',
        nameEn: 'Mew',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 45,
        evolutionChainId: 1,
        eggGroups: const [],
        weight: 4,
        speed: 100,
        forms: const [],
      ),
      Pokemon(
        id: 801,
        nameDe: 'Magearna',
        nameEn: 'Magearna',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 3,
        evolutionChainId: 2,
        eggGroups: const [],
        weight: 80,
        speed: 65,
        forms: const [],
      ),
    ];
    const events = [
      EventDistribution(
        eventId: 'g7_magearna',
        pokemonId: 801,
        generation: 7,
        category: 'MAIN_GEN7',
        regionCode: 'EU',
        distributionType: 'QR_CODE',
        titleEn: 'QR Magearna',
        titleDe: 'QR Magearna',
        lifecycleStatus: 'permanent',
      ),
      EventDistribution(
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
    ];

    final dexByEvent = UserDex(
      id: 'ev_1',
      title: 'Events',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      caughtIds: ['event_g6_mew'],
      eventViewMode: 'by_event',
      isShinyDex: false,
    );

    final listByEvent = CoreDexEntryBuilder.buildEntries(
      dexByEvent,
      basePokemon,
      eventDistributions: events,
      language: 'en',
    );
    expect(listByEvent.map((e) => e.uniqueId).toList(), [
      'event_g7_magearna',
      'event_g6_mew',
    ]);
    expect(listByEvent.last.isCaughtIn(dexByEvent), isTrue);

    final dexByPokemon = dexByEvent.copyWith(eventViewMode: 'by_pokemon');
    final listByPokemon = CoreDexEntryBuilder.buildEntries(
      dexByPokemon,
      basePokemon,
      eventDistributions: events,
      language: 'en',
    );
    expect(listByPokemon.map((e) => e.uniqueId).toList(), [
      'event_g6_mew',
      'event_g7_magearna',
    ]);
    expect(listByPokemon.first.isCaughtIn(dexByPokemon), isTrue);
  });
}
