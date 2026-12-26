import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_entry_builder.dart';
import 'package:pkscope_core/models.dart' show EventDistribution;

void main() {
  final samplePokemon = [
    Pokemon(
      id: 151,
      nameDe: 'Mew',
      nameEn: 'Mew',
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: const [],
      weight: 4.0,
      speed: 100,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 151,
          types: const ['psychic'],
          exclusiveRegions: const [],
        ),
      ],
    ),
    Pokemon(
      id: 721,
      nameDe: 'Volcanion',
      nameEn: 'Volcanion',
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 3,
      evolutionChainId: 2,
      eggGroups: const [],
      weight: 195.0,
      speed: 70,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 6,
          imageId: 721,
          types: const ['fire', 'water'],
          exclusiveRegions: const [],
        ),
      ],
    ),
    Pokemon(
      id: 649,
      nameDe: 'Genesect',
      nameEn: 'Genesect',
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 3,
      evolutionChainId: 3,
      eggGroups: const [],
      weight: 82.5,
      speed: 99,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 5,
          imageId: 649,
          types: const ['bug', 'steel'],
          exclusiveRegions: const [],
        ),
      ],
    ),
  ];

  final sampleEvents = [
    const EventDistribution(
      eventId: 'g5_plasma_genesect',
      pokemonId: 649,
      generation: 5,
      category: 'MAIN_GEN5',
      regionCode: 'GLOBAL',
      distributionType: 'WIFI',
      titleEn: 'Team Plasma Genesect',
      titleDe: 'Team Plasma Genesect',
      lifecycleStatus: 'expired',
    ),
    const EventDistribution(
      eventId: 'g6_helen_volcanion',
      pokemonId: 721,
      generation: 6,
      category: 'MAIN_GEN6',
      regionCode: 'EU',
      distributionType: 'SERIAL_CODE',
      titleEn: 'Helen Volcanion',
      titleDe: 'Helen Volcanion',
      lifecycleStatus: 'expired',
    ),
    const EventDistribution(
      eventId: 'g6_mew_na',
      pokemonId: 151,
      generation: 6,
      category: 'MAIN_GEN6',
      regionCode: 'NA',
      distributionType: 'SERIAL_CODE',
      titleEn: '20th Mew NA',
      titleDe: '20. Mew NA',
      lifecycleStatus: 'expired',
    ),
  ];

  test('event_dex builds entries strictly from filtered eventDistributions', () {
    final dex = UserDex(
      id: 'ev1',
      title: 'Event Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      eventRegions: const ['EU', 'GLOBAL'],
      isShinyDex: false,
    );

    final entries = DexEntryBuilder.buildDisplayEntries(
      dex,
      samplePokemon,
      const [],
      language: 'de',
      eventDistributions: sampleEvents,
    );

    expect(entries.map((e) => e.uniqueId).toList(), [
      'event_g5_plasma_genesect',
      'event_g6_helen_volcanion',
    ]);
    expect(entries.last.displaySuffix, contains('Helen Volcanion'));
  });

  test('regular Kalos dex includes only Gen-6 events when includeEvents is true', () {
    final kalosNoEvents = UserDex(
      id: 'k1',
      title: 'Kalos',
      region: 'kalos_central_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      includeEvents: false,
      isShinyDex: false,
    );
    final kalosWithEvents = kalosNoEvents.copyWith(includeEvents: true);

    final without = DexEntryBuilder.buildDisplayEntries(
      kalosNoEvents,
      samplePokemon,
      const [],
      language: 'en',
      eventDistributions: sampleEvents,
    );
    final withEvents = DexEntryBuilder.buildDisplayEntries(
      kalosWithEvents,
      samplePokemon,
      const [],
      language: 'en',
      eventDistributions: sampleEvents,
    );

    expect(without.where((e) => e.uniqueId.startsWith('event_')), isEmpty);
    final addedEventIds = withEvents
        .where((e) => e.uniqueId.startsWith('event_'))
        .map((e) => e.uniqueId)
        .toList();
    expect(addedEventIds, ['event_g6_helen_volcanion', 'event_g6_mew_na']);
  });

  test('National dex includes all matching events with unified event_ IDs', () {
    final nat = UserDex(
      id: 'n1',
      title: 'National',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      includeEvents: true,
      eventRegions: const ['EU'],
      isShinyDex: false,
    );

    final entries = DexEntryBuilder.buildDisplayEntries(
      nat,
      samplePokemon,
      const [],
      language: 'en',
      eventDistributions: sampleEvents,
    );

    expect(
      entries.where((e) => e.uniqueId.startsWith('event_')).map((e) => e.uniqueId).toList(),
      ['event_g6_helen_volcanion'],
    );
  });
}
