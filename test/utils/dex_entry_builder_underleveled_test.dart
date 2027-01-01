import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope_core/models.dart' show EventDistribution;

Pokemon _makePokemon(int id, String nameDe, String nameEn, {List<PokemonForm> forms = const []}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: -1,
    eggGroups: const [],
    weight: 100,
    speed: 60,
    forms: forms.isNotEmpty
        ? forms
        : [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: id,
              types: const ['normal'],
              exclusiveRegions: const [],
            ),
          ],
  );
}

void main() {
  final pokemonList = <Pokemon>[
    _makePokemon(17, 'Tauboga', 'Pidgeotto'),
    _makePokemon(
      26,
      'Raichu',
      'Raichu',
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 26,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'alola',
          formType: 'regional',
          minGen: 7,
          imageId: 10100,
          types: const ['electric', 'psychic'],
          exclusiveRegions: const [],
        ),
      ],
    ),
    _makePokemon(101, 'Lektrobal', 'Electrode'),
    _makePokemon(149, 'Dragoran', 'Dragonite'),
    _makePokemon(229, 'Hundemon', 'Houndoom'),
    _makePokemon(248, 'Despotar', 'Tyranitar'),
    _makePokemon(373, 'Brutalanda', 'Salamence'),
  ];

  final sampleSpecials = <Map<String, dynamic>>[
    {
      'id': 1,
      'pokemon_id': 17,
      'obtain_type': 'underleveled',
      'game_version': 'Gelb',
      'level': 9,
      'level_max': 0,
      'regular_evo_level': 18,
      'method': 'wild',
      'category': 'wild',
      'location': 'Vertania-Wald',
      'form': 'normal',
      'is_n_pokemon': 0,
    },
    {
      'id': 2,
      'pokemon_id': 17,
      'obtain_type': 'underleveled',
      'game_version': 'HeartGold / SoulSilver',
      'level': 7,
      'level_max': 9,
      'regular_evo_level': 18,
      'method': 'wild',
      'category': 'wild',
      'location': 'Route 31, Route 36',
      'form': 'normal',
      'is_n_pokemon': 0,
    },
    {
      'id': 3,
      'pokemon_id': 373,
      'obtain_type': 'underleveled',
      'game_version': 'Sonne / Mond',
      'level': 9,
      'level_max': 12,
      'regular_evo_level': 50,
      'method': 'sos',
      'category': 'sos',
      'location': 'Route 3',
      'form': 'normal',
      'is_n_pokemon': 0,
    },
    {
      'id': 4,
      'pokemon_id': 26,
      'obtain_type': 'underleveled',
      'game_version': 'Sonne / Mond',
      'level': 12,
      'level_max': 0,
      'regular_evo_level': 0,
      'method': 'sos',
      'category': 'sos',
      'location': 'Route 1',
      'form': 'alola',
      'is_n_pokemon': 0,
    },
    {
      'id': 5,
      'pokemon_id': 229,
      'obtain_type': 'underleveled',
      'game_version': 'Pokémon XD',
      'level': 17,
      'level_max': 0,
      'regular_evo_level': 24,
      'method': 'spinoff',
      'category': 'spinoff',
      'location': 'Orre-Region',
      'form': 'normal',
      'is_n_pokemon': 0,
    },
    {
      'id': 6,
      'pokemon_id': 248,
      'obtain_type': 'underleveled',
      'game_version': 'My Pokémon Ranch',
      'level': 50,
      'level_max': 0,
      'regular_evo_level': 55,
      'method': 'spinoff',
      'category': 'spinoff',
      'location': 'Eukalia',
      'form': 'normal',
      'is_n_pokemon': 0,
    },
    {
      'id': 7,
      'pokemon_id': 101,
      'obtain_type': 'trade',
      'game_version': 'Pokémon FireRed and LeafGreen',
      'level': 3,
      'location': 'Cinnabar Island',
      'form': 'normal',
      'is_n_pokemon': 0,
    },
  ];

  group('underleveled_dex special dex', () {
    test('includes only underleveled entries and honors specialGames filter', () {
      final allDex = UserDex(
        id: 'ul-all',
        title: 'Underleveled',
        region: 'underleveled_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      final allEntries = DexEntryBuilder.buildDisplayEntries(
        allDex,
        pokemonList,
        sampleSpecials,
        language: 'de',
      );
      expect(allEntries.length, 6);
      expect(allEntries.every((e) => e.uniqueId.contains('_underleveled_')), isTrue);
      expect(allEntries.any((e) => e.pokemon.id == 101), isFalse);

      // Verify XD entry keeps 'underleveled' category and is NOT overwritten to 'orre'
      final xdEntry = allEntries.firstWhere((e) => e.pokemon.id == 229);
      expect(DexLogicHelper.getEntryCategoryId(xdEntry, 'underleveled_dex'), 'underleveled');

      // Filter to Sun/Moon only
      final smDex = allDex.copyWith(specialGames: ['sm']);
      final smEntries = DexEntryBuilder.buildDisplayEntries(
        smDex,
        pokemonList,
        sampleSpecials,
        language: 'de',
      );
      expect(smEntries.length, 2);
      expect(smEntries.map((e) => e.pokemon.id).toSet(), {373, 26});

      // Verify suffix formatting
      final yellowPidgeotto = allEntries.firstWhere((e) => e.uniqueId.startsWith('17_special_1_'));
      expect(yellowPidgeotto.displaySuffix, ' (Lv. 9 – Gelb)');

      final hgssPidgeotto = allEntries.firstWhere((e) => e.uniqueId.startsWith('17_special_2_'));
      expect(hgssPidgeotto.displaySuffix, ' (Lv. 7–9 – HeartGold / SoulSilver)');

      final sosMence = allEntries.firstWhere((e) => e.pokemon.id == 373);
      expect(sosMence.displaySuffix, ' (Lv. 9–12 – Sonne / Mond, SOS-Kampf)');

      final sosRaichu = allEntries.firstWhere((e) => e.pokemon.id == 26);
      expect(sosRaichu.displaySuffix, contains('(Lv. 12 – Sonne / Mond, SOS-Kampf)'));
    });

    test('keeps distinct methods for the same pokemon and game separate', () {
      final specials = <Map<String, dynamic>>[
        {
          'id': 10,
          'pokemon_id': 17,
          'obtain_type': 'underleveled',
          'game_version': 'Sonne / Mond',
          'level': 9,
          'level_max': 0,
          'regular_evo_level': 18,
          'method': 'wild',
          'form': 'normal',
          'is_n_pokemon': 0,
        },
        {
          'id': 11,
          'pokemon_id': 17,
          'obtain_type': 'underleveled',
          'game_version': 'Sonne / Mond',
          'level': 10,
          'level_max': 0,
          'regular_evo_level': 18,
          'method': 'sos',
          'form': 'normal',
          'is_n_pokemon': 0,
        },
      ];
      final dex = UserDex.fallback('ul').copyWith(region: 'underleveled_dex');
      final entries = DexEntryBuilder.buildDisplayEntries(
        dex,
        pokemonList,
        specials,
        language: 'de',
      );
      expect(entries.length, 2);
    });
  });

  group('includeUnderleveled in regional & national dexes', () {
    test('includeOther=true does NOT leak underleveled entries when includeUnderleveled=false', () {
      final dex = UserDex(
        id: 'nat-other',
        title: 'Nat',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        includeUnderleveled: false,
        isShinyDex: false,
      );
      final entries = DexEntryBuilder.buildDisplayEntries(
        dex,
        pokemonList,
        sampleSpecials,
        language: 'de',
      );
      expect(entries.any((e) => e.uniqueId.contains('_underleveled_')), isFalse);
    });

    test('regional dex filters underleveled entries by region/generation', () {
      final alolaDex = UserDex(
        id: 'alola',
        title: 'Alola',
        region: 'alola_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeUnderleveled: true,
        isShinyDex: false,
      );
      final entries = DexEntryBuilder.buildDisplayEntries(
        alolaDex,
        pokemonList,
        sampleSpecials,
        language: 'de',
      );
      final ul = entries.where((e) => e.uniqueId.contains('_underleveled_')).toList();
      expect(ul.map((e) => e.pokemon.id).toSet(), {373, 26});
    });

    test('national dex groups underleveled into separate per-region boxes alongside trades and events', () {
      const event = EventDistribution(
        eventId: 'ev-dragonite-test',
        pokemonId: 149,
        generation: 4,
        category: 'WIFI',
        regionCode: 'EUR',
        distributionType: 'wifi',
        lifecycleStatus: 'ended',
        titleDe: 'TRU Dragoran',
        titleEn: 'TRU Dragonite',
      );
      final natDex = UserDex(
        id: 'nat',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeEvents: true,
        includeUnderleveled: true,
        isShinyDex: false,
      );
      final entries = DexEntryBuilder.buildDisplayEntries(
        natDex,
        pokemonList,
        sampleSpecials,
        language: 'de',
        eventDistributions: [event],
      );

      final ulEntries = entries.where((e) => e.uniqueId.contains('_underleveled_')).toList();
      expect(ulEntries.length, 6);
      expect(entries.any((e) => e.uniqueId.contains('_trade_')), isTrue);
      expect(entries.any((e) => e.isEventEntry), isTrue);

      final boxes = DexBoxPacker.generateBoxes(
        entries,
        true,
        natDex,
        language: 'de',
      );
      final boxTitles = boxes.map((b) => b.title).toList();
      expect(boxTitles.any((t) => t.contains('Kanto') && t.contains('Unterlevelt')), isTrue);
      expect(boxTitles.any((t) => t.contains('Johto') && t.contains('Unterlevelt')), isTrue);
      expect(boxTitles.any((t) => t.contains('Alola') && t.contains('Unterlevelt')), isTrue);
      expect(boxTitles.any((t) => t.contains('Hoenn') && t.contains('Unterlevelt')), isTrue);
      expect(boxTitles.any((t) => t.contains('Sinnoh') && t.contains('Unterlevelt')), isTrue);
      expect(boxTitles.any((t) => t.contains('Kanto') && t.contains('Tausche')), isTrue);
      expect(boxTitles.any((t) => t.contains('Events')), isTrue);
    });
  });

  group('glitch_dex gender split and collision safety', () {
    final glitchPokemon = <Pokemon>[
      Pokemon(
        id: 151,
        nameDe: 'Mew',
        nameEn: 'Mew',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 45,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 40,
        speed: 100,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            imageId: 151,
            minGen: 1,
            types: const ['psychic'],
            exclusiveRegions: const [],
          ),
        ],
      ),
      for (final (id, nameDe, nameEn, hasGender) in const [
        (252, 'Geckarbor', 'Treecko', false),
        (253, 'Reptain', 'Grovyle', false),
        (254, 'Gewaldro', 'Sceptile', false),
        (255, 'Flemmli', 'Torchic', true),
        (256, 'Jungglut', 'Combusken', true),
        (257, 'Lohgock', 'Blaziken', true),
      ])
        Pokemon(
          id: id,
          nameDe: nameDe,
          nameEn: nameEn,
          hasGenderDifferences: hasGender,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: -1,
          eggGroups: const [],
          weight: 25,
          speed: 70,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              imageId: id,
              minGen: 3,
              types: const ['grass'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'vc_glitch',
              formType: 'other',
              imageId: id,
              minGen: 1,
              types: const ['grass'],
              exclusiveRegions: const [],
            ),
          ],
        ),
    ];

    test('glitch_dex returns 7 entries without genders and 10 entries with genders', () {
      final withoutGenders = DexEntryBuilder.buildDisplayEntries(
        UserDex.fallback('glitch-0').copyWith(
          region: 'glitch_dex',
          includeGenders: false,
        ),
        glitchPokemon,
        const [],
        language: 'de',
      );
      expect(withoutGenders.map((e) => e.uniqueId).toList(), [
        '151_normal',
        '252_vc_glitch',
        '253_vc_glitch',
        '254_vc_glitch',
        '255_vc_glitch',
        '256_vc_glitch',
        '257_vc_glitch',
      ]);

      final withGenders = DexEntryBuilder.buildDisplayEntries(
        UserDex.fallback('glitch-1').copyWith(
          region: 'glitch_dex',
          includeGenders: true,
        ),
        glitchPokemon,
        const [],
        language: 'de',
      );
      expect(withGenders.map((e) => e.uniqueId).toList(), [
        '151_normal',
        '252_vc_glitch',
        '253_vc_glitch',
        '254_vc_glitch',
        '255_vc_glitch_m',
        '255_vc_glitch_f',
        '256_vc_glitch_m',
        '256_vc_glitch_f',
        '257_vc_glitch_m',
        '257_vc_glitch_f',
      ]);
      final torchicM = withGenders.firstWhere((e) => e.uniqueId == '255_vc_glitch_m');
      final torchicF = withGenders.firstWhere((e) => e.uniqueId == '255_vc_glitch_f');
      expect(torchicM.displaySuffix, contains('♂'));
      expect(torchicF.displaySuffix, contains('♀'));
      expect(torchicF.imageUrl, contains('female/255.png'));
    });

    test('national dex with includeGlitch and includeGenders has no duplicate uniqueIds', () {
      final entries = DexEntryBuilder.buildDisplayEntries(
        UserDex.fallback('nat-glitch').copyWith(
          region: 'national_overall',
          includeGlitch: true,
          includeGenders: true,
        ),
        glitchPokemon,
        const [],
        language: 'en',
      );
      final ids = entries.map((e) => e.uniqueId).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids, containsAll(['255_m', '255_f', '255_vc_glitch_m', '255_vc_glitch_f']));
    });
  });
}
