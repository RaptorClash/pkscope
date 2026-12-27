import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope/utils/dex_search_matcher.dart';

Pokemon _makePokemon({
  required int id,
  required String nameEn,
  required String nameDe,
  List<String> types = const ['normal'],
  String formName = 'normal',
  String formType = 'normal',
}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10.0,
    speed: 50,
    forms: [
      PokemonForm(
        name: formName,
        formType: formType,
        minGen: 1,
        imageId: id,
        types: types,
        exclusiveRegions: const [],
      ),
    ],
  );
}

DexDisplayEntry _makeEntry({
  required int id,
  required String nameEn,
  required String nameDe,
  String? uniqueId,
  List<String> types = const ['normal'],
  String formName = 'normal',
  String formType = 'normal',
}) {
  final pokemon = _makePokemon(
    id: id,
    nameEn: nameEn,
    nameDe: nameDe,
    types: types,
    formName: formName,
    formType: formType,
  );
  return DexDisplayEntry(
    pokemon: pokemon,
    uniqueId: uniqueId ?? '${id}_$formName',
    displaySuffix: '',
    imageUrl: 'https://example.com/$id.png',
    form: pokemon.forms.first,
  );
}

UserDex _makeDex({
  String region = 'national_overall',
  List<String> caughtIds = const [],
  List<String> shinyIds = const [],
}) {
  return UserDex(
    id: 'search_test_dex',
    title: 'Search Test Dex',
    region: region,
    includeGenders: false,
    includeRegional: true,
    includeMega: true,
    includeGMax: true,
    includeOther: true,
    isShinyDex: false,
    caughtIds: caughtIds,
    shinyIds: shinyIds,
  );
}

void main() {
  final enTranslations = <String, String>{
    'group_kanto': 'Kanto',
    'region_name_kanto': 'Kanto',
    'group_johto': 'Johto',
    'region_name_johto': 'Johto',
    'group_alola': 'Alola',
    'region_name_alola': 'Alola',
    'type_fire': 'Fire',
    'type_electric': 'Electric',
    'type_grass': 'Grass',
    'type_poison': 'Poison',
    'form_name_alola': 'Alolan',
  };

  final deTranslations = <String, String>{
    'group_kanto': 'Kanto',
    'region_name_kanto': 'Kanto',
    'group_johto': 'Johto',
    'region_name_johto': 'Johto',
    'group_alola': 'Alola',
    'region_name_alola': 'Alola',
    'type_fire': 'Feuer',
    'type_electric': 'Elektro',
    'type_grass': 'Pflanze',
    'type_poison': 'Gift',
    'form_name_alola': 'Alola',
  };

  String? enTranslate(String key) => enTranslations[key];
  String? deTranslate(String key) => deTranslations[key];

  final preEvolutions = <int, Map<String, dynamic>>{
    2: {'pre': 1},
    3: {'pre': 2},
    25: {'pre': 172},
    26: {'pre': 25},
  };

  final sampleEntries = [
    _makeEntry(id: 1, nameEn: 'Bulbasaur', nameDe: 'Bisasam', types: ['grass', 'poison']),
    _makeEntry(id: 2, nameEn: 'Ivysaur', nameDe: 'Bisaknosp', types: ['grass', 'poison']),
    _makeEntry(id: 3, nameEn: 'Venusaur', nameDe: 'Bisaflor', types: ['grass', 'poison']),
    _makeEntry(
      id: 6,
      nameEn: 'Charizard',
      nameDe: 'Glurak',
      uniqueId: '6_mega-x',
      types: ['fire', 'dragon'],
      formName: 'mega-x',
      formType: 'mega',
    ),
    _makeEntry(id: 25, nameEn: 'Pikachu', nameDe: 'Pikachu', types: ['electric']),
    _makeEntry(
      id: 26,
      nameEn: 'Raichu',
      nameDe: 'Raichu',
      uniqueId: '26_alola',
      types: ['electric', 'psychic'],
      formName: 'alola',
      formType: 'regional',
    ),
    _makeEntry(
      id: 94,
      nameEn: 'Gengar',
      nameDe: 'Gengar',
      uniqueId: '94_gmax',
      types: ['ghost', 'poison'],
      formName: 'gmax',
      formType: 'gmax',
    ),
    _makeEntry(
      id: 152,
      nameEn: 'Chikorita',
      nameDe: 'Endivie',
      types: ['grass'],
    ),
    _makeEntry(
      id: 52,
      nameEn: 'Meowth',
      nameDe: 'Mauzi',
      uniqueId: '52_special_1_trade_kanto_normal',
      types: ['normal'],
    ),
    _makeEntry(
      id: 133,
      nameEn: 'Eevee',
      nameDe: 'Evoli',
      uniqueId: '133_special_2_gift_kanto_normal',
      types: ['normal'],
    ),
    _makeEntry(
      id: 555,
      nameEn: 'Darmanitan',
      nameDe: 'Flampivian',
      uniqueId: '555_special_3_n_unova_normal',
      types: ['fire'],
    ),
  ];

  final samplePokemon = sampleEntries.map((e) => e.pokemon).toList();
  final sampleDex = _makeDex(
    caughtIds: ['1_normal', '25_normal', '152_normal'],
    shinyIds: ['25_normal', '152_normal'],
  );
  final statusIndex = DexStatusIndex.fromDex(sampleDex);

  List<String> runQuery(
    String query, {
    String lang = 'en',
    String? effectivePokeLang,
    String? Function(String key)? translate,
    Iterable<int> Function(int)? resolveFamilyIds,
  }) {
    final compiled = CompiledDexSearchQuery.parse(
      query: query,
      pokemonList: samplePokemon,
      currentLanguage: lang,
      effectivePokemonLanguage: effectivePokeLang,
      preEvolutions: preEvolutions,
      resolveFamilyIds: resolveFamilyIds,
      translate: translate ?? (lang == 'de' ? deTranslate : enTranslate),
    );
    return sampleEntries
        .where((e) => compiled.matches(e, sampleDex, statusIndex))
        .map((e) => e.uniqueId)
        .toList();
  }

  group('CompiledDexSearchQuery unit tests (TDD)', () {
    test('empty or whitespace query matches all entries', () {
      expect(runQuery('').length, equals(sampleEntries.length));
      expect(runQuery('   ').length, equals(sampleEntries.length));
    });

    test('matches exact ID and ID ranges with and without #', () {
      expect(runQuery('25'), equals(['25_normal']));
      expect(runQuery('#25'), equals(['25_normal']));
      expect(runQuery('1-3'), equals(['1_normal', '2_normal', '3_normal']));
      expect(runQuery('#1 - #3'), equals(['1_normal', '2_normal', '3_normal']));
    });

    test('matches status terms: shiny, caught, uncaught, missing', () {
      expect(runQuery('shiny'), equals(['25_normal', '152_normal']));
      expect(runQuery('caught'), equals(['1_normal', '25_normal', '152_normal']));
      expect(
        runQuery('uncaught'),
        equals(runQuery('missing')),
      );
      expect(runQuery('uncaught').contains('1_normal'), isFalse);
      expect(runQuery('uncaught').contains('94_gmax'), isTrue);
    });

    test('matches form tags mega and gmax', () {
      expect(runQuery('mega'), equals(['6_mega-x']));
      expect(runQuery('gmax'), equals(['94_gmax']));
    });

    test('matches regions and types with runtime locale switch (DE <-> EN)', () {
      expect(runQuery('kanto', lang: 'en'), contains('1_normal'));
      expect(runQuery('kanto', lang: 'en'), isNot(contains('152_normal')));
      expect(runQuery('johto', lang: 'en'), equals(['152_normal']));
      expect(runQuery('alola', lang: 'en'), equals(['26_alola']));

      expect(runQuery('fire', lang: 'en'), equals(['6_mega-x', '555_special_3_n_unova_normal']));
      expect(runQuery('feuer', lang: 'en'), isEmpty);
      expect(runQuery('feuer', lang: 'de'), equals(['6_mega-x', '555_special_3_n_unova_normal']));
      expect(runQuery('elektro', lang: 'de'), equals(['25_normal', '26_alola']));
    });

    test('matches +family query and resolves family only once per compiled query', () {
      int resolveCalls = 0;
      Iterable<int> fakeResolveFamily(int targetId) {
        resolveCalls++;
        if (targetId == 1 || targetId == 2 || targetId == 3) {
          return const [1, 2, 3];
        }
        return [targetId];
      }

      final compiled = CompiledDexSearchQuery.parse(
        query: '+Bisasam',
        pokemonList: samplePokemon,
        currentLanguage: 'de',
        preEvolutions: preEvolutions,
        resolveFamilyIds: fakeResolveFamily,
        translate: deTranslate,
      );

      final matches = sampleEntries
          .where((e) => compiled.matches(e, sampleDex, statusIndex))
          .map((e) => e.uniqueId)
          .toList();

      expect(matches, equals(['1_normal', '2_normal', '3_normal']));
      expect(resolveCalls, equals(1));
    });

    test('unknown +family target matches nothing', () {
      expect(runQuery('+UnknownPokemon'), isEmpty);
    });

    test('supports wildcards including regex metacharacters', () {
      expect(runQuery('pika*'), equals(['25_normal']));
      expect(runQuery('*chu*'), equals(['25_normal', '26_alola']));
      expect(runQuery('mr.*'), isEmpty);
    });

    test('supports combined AND (&) and OR (,) expressions', () {
      expect(
        runQuery('shiny & kanto, 1-3 & *saur*'),
        equals(['1_normal', '2_normal', '3_normal', '25_normal']),
      );
      expect(runQuery(', ,'), isEmpty);
    });

    test('matches special obtainable tags (trade, gift, n)', () {
      expect(runQuery('tausch', lang: 'de'), equals(['52_special_1_trade_kanto_normal']));
      expect(runQuery('geschenk', lang: 'de'), equals(['133_special_2_gift_kanto_normal']));
      expect(runQuery("n's pokemon", lang: 'en'), equals(['555_special_3_n_unova_normal']));
    });

    test('volume test: 2000 entries with complex query evaluates accurately and quickly', () {
      const count = 2000;
      final entries = <DexDisplayEntry>[];
      final pokemon = <Pokemon>[];
      final caught = <String>[];
      final shiny = <String>[];

      for (int i = 1; i <= count; i++) {
        final name = i % 50 == 0 ? 'PikachuVariant$i' : 'Mon$i';
        final entry = _makeEntry(
          id: i,
          nameEn: name,
          nameDe: name,
          types: i % 3 == 0 ? ['fire'] : ['normal'],
        );
        entries.add(entry);
        pokemon.add(entry.pokemon);
        if (i % 2 == 0) caught.add(entry.uniqueId);
        if (i % 10 == 0) shiny.add(entry.uniqueId);
      }

      // Override id 1 name for +Bulbasaur check
      entries[0] = _makeEntry(id: 1, nameEn: 'Bulbasaur', nameDe: 'Bisasam');
      pokemon[0] = entries[0].pokemon;

      final dex = _makeDex(caughtIds: caught, shinyIds: shiny);
      final idx = DexStatusIndex.fromDex(dex);

      final sw = Stopwatch()..start();
      final compiled = CompiledDexSearchQuery.parse(
        query: 'shiny & kanto, 1-151 & *variant*, +Bulbasaur',
        pokemonList: pokemon,
        currentLanguage: 'en',
        preEvolutions: preEvolutions,
        resolveFamilyIds: (id) => id == 1 ? const [1, 2, 3] : [id],
        translate: enTranslate,
      );
      final matched = entries
          .where((e) => compiled.matches(e, dex, idx))
          .map((e) => e.pokemon.id)
          .toList();
      sw.stop();

      // shiny & kanto: multiples of 10 in 1..151 => 15 (10,20,...,150)
      // 1-151 & *variant*: multiples of 50 in 1..151 => 50,100,150 (all already in shiny & kanto)
      // +Bulbasaur: 1,2,3 (preEvolutions maps 2->1, 3->2)
      expect(matched.length, equals(18));
      expect(matched.take(3).toList(), equals([1, 2, 3]));
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });
  });
}
