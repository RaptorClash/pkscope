import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/shiny_lock_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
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

  test('edition-specific matching separates HGSS, XY, ORAS and includes all in National', () {
    const hgssEvent = EventDistribution(
      eventId: 'g4_hgss_mew',
      pokemonId: 151,
      generation: 4,
      gameVersions: 'HG/SS',
      category: 'MAIN_GEN4',
      regionCode: 'GLOBAL',
      distributionType: 'WIFI',
      titleEn: 'FAL2010 Mew',
    );
    const ptEvent = EventDistribution(
      eventId: 'g4_pt_darkrai',
      pokemonId: 151,
      generation: 4,
      gameVersions: 'Pt',
      category: 'MAIN_GEN4',
      regionCode: 'GLOBAL',
      distributionType: 'WIFI',
      titleEn: 'Platinum Member Card',
    );
    const xyEvent = EventDistribution(
      eventId: 'g6_xy_diancie',
      pokemonId: 721,
      generation: 6,
      gameVersions: 'X/Y',
      category: 'MAIN_GEN6',
      regionCode: 'EU',
      distributionType: 'SERIAL_CODE',
      titleEn: 'XY Diancie',
    );
    const orasEvent = EventDistribution(
      eventId: 'g6_oras_beldum',
      pokemonId: 721,
      generation: 6,
      gameVersions: 'OR/AS',
      category: 'MAIN_GEN6',
      regionCode: 'GLOBAL',
      distributionType: 'WIFI',
      titleEn: 'Steven Beldum',
    );

    expect(DexLogicHelper.doesEventMatchDexRegion(hgssEvent, 'updated_johto_regional'), isTrue);
    expect(DexLogicHelper.doesEventMatchDexRegion(ptEvent, 'updated_johto_regional'), isFalse);
    expect(DexLogicHelper.doesEventMatchDexRegion(xyEvent, 'kalos_central_regional'), isTrue);
    expect(DexLogicHelper.doesEventMatchDexRegion(orasEvent, 'kalos_central_regional'), isFalse);
    expect(DexLogicHelper.doesEventMatchDexRegion(orasEvent, 'updated_hoenn_regional'), isTrue);
    expect(DexLogicHelper.doesEventMatchDexRegion(xyEvent, 'updated_hoenn_regional'), isFalse);
    expect(DexLogicHelper.doesEventMatchDexRegion(hgssEvent, 'national_overall'), isTrue);
    expect(DexLogicHelper.doesEventMatchDexRegion(orasEvent, 'national_overall'), isTrue);
  });

  test('Shiny Dex filters events to shiny-eligible only and ShinyLockService respects event shinyType', () {
    final events = [
      const EventDistribution(
        eventId: 'ev_shiny_ok',
        pokemonId: 151,
        generation: 6,
        category: 'MAIN_GEN6',
        regionCode: 'GLOBAL',
        distributionType: 'WIFI',
        titleEn: 'Shiny Mew',
        shinyType: 'guaranteed_shiny',
      ),
      const EventDistribution(
        eventId: 'ev_shiny_possible',
        pokemonId: 649,
        generation: 5,
        category: 'MAIN_GEN5',
        regionCode: 'EU',
        distributionType: 'WIFI',
        titleEn: 'Huntable Genesect',
        shinyType: 'shiny_possible',
      ),
      const EventDistribution(
        eventId: 'ev_shiny_locked',
        pokemonId: 721,
        generation: 6,
        category: 'MAIN_GEN6',
        regionCode: 'EU',
        distributionType: 'SERIAL_CODE',
        titleEn: 'Locked Volcanion',
        shinyType: 'shiny_locked',
      ),
    ];

    final shinyEventDex = UserDex(
      id: 'ev_s',
      title: 'Shiny Events',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: true,
    );

    final built = DexEntryBuilder.buildDisplayEntries(
      shinyEventDex,
      samplePokemon,
      const [],
      language: 'en',
      eventDistributions: events,
    );

    expect(built.map((e) => e.uniqueId).toList(), [
      'event_ev_shiny_ok',
      'event_ev_shiny_possible',
    ]);

    ShinyLockService.registerEvents(events);
    final allDex = shinyEventDex.copyWith(isShinyDex: false);
    final allBuilt = DexEntryBuilder.buildDisplayEntries(
      allDex,
      samplePokemon,
      const [],
      language: 'en',
      eventDistributions: events,
    );
    final lockedEntry = allBuilt.firstWhere((e) => e.uniqueId == 'event_ev_shiny_locked');
    final possibleEntry = allBuilt.firstWhere((e) => e.uniqueId == 'event_ev_shiny_possible');
    final guaranteedEntry = allBuilt.firstWhere((e) => e.uniqueId == 'event_ev_shiny_ok');

    expect(ShinyLockService.isShinyLocked(lockedEntry), isTrue);
    expect(ShinyLockService.isShinyLocked(possibleEntry), isFalse);
    expect(ShinyLockService.isShinyLocked(guaranteedEntry), isFalse);
    expect(ShinyLockService.isUniqueIdShinyLocked('event_ev_shiny_locked'), isTrue);
    expect(ShinyLockService.isUniqueIdShinyLocked('event_ev_shiny_possible'), isFalse);
  });

  test('DexBoxPacker places events in dedicated Events boxes grouped by generation in National Dex', () {
    final events = [
      const EventDistribution(
        eventId: 'g4_hgss_mew',
        pokemonId: 151,
        generation: 4,
        gameVersions: 'HG/SS',
        category: 'MAIN_GEN4',
        regionCode: 'GLOBAL',
        distributionType: 'WIFI',
        titleEn: 'HGSS Mew',
      ),
      const EventDistribution(
        eventId: 'g6_oras_volcanion',
        pokemonId: 721,
        generation: 6,
        gameVersions: 'OR/AS',
        category: 'MAIN_GEN6',
        regionCode: 'EU',
        distributionType: 'SERIAL_CODE',
        titleEn: 'ORAS Volcanion',
      ),
    ];

    final nat = UserDex(
      id: 'n_boxes',
      title: 'National',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      includeEvents: true,
      isShinyDex: false,
    );

    final entries = DexEntryBuilder.buildDisplayEntries(
      nat,
      samplePokemon,
      const [],
      language: 'en',
      eventDistributions: events,
    );

    // Ensure no duplicate events per species
    final evIds = entries.where((e) => e.uniqueId.startsWith('event_')).map((e) => e.uniqueId).toList();
    expect(evIds.length, 2);

    final boxes = DexBoxPacker.generateBoxes(entries, true, nat, language: 'en');
    final sinnohEventBox = boxes.where((b) => b.regionKey == 'sinnoh' && b.entries.any((e) => e.uniqueId == 'event_g4_hgss_mew'));
    final kalosEventBox = boxes.where((b) => b.regionKey == 'kalos' && b.entries.any((e) => e.uniqueId == 'event_g6_oras_volcanion'));

    expect(sinnohEventBox, isNotEmpty);
    expect(kalosEventBox, isNotEmpty);
    expect(sinnohEventBox.first.title.toLowerCase(), contains('event'));
    expect(kalosEventBox.first.title.toLowerCase(), contains('event'));
  });
}
