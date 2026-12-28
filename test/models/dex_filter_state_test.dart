import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/dex_filter_state.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

Pokemon _makePokemon({
  required int id,
  required String nameEn,
  required String nameDe,
  List<String> types = const ['normal'],
  String formName = 'normal',
  String formType = 'normal',
  List<PokemonForm>? extraForms,
  List<PastTypeEntry> pastTypes = const [],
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
        pastTypes: pastTypes,
      ),
      ...?extraForms,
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
  String? eventId,
  List<PastTypeEntry> pastTypes = const [],
}) {
  final form = PokemonForm(
    name: formName,
    formType: formType,
    minGen: 1,
    imageId: id,
    types: types,
    exclusiveRegions: const [],
    pastTypes: pastTypes,
  );
  final pokemon = _makePokemon(
    id: id,
    nameEn: nameEn,
    nameDe: nameDe,
    types: types,
    formName: formName,
    formType: formType,
    pastTypes: pastTypes,
  );
  return DexDisplayEntry(
    pokemon: pokemon,
    uniqueId: uniqueId ?? '${id}_$formName',
    displaySuffix: '',
    imageUrl: 'https://example.com/$id.png',
    form: form,
    eventId: eventId,
  );
}

UserDex _makeDex({
  String region = 'national_overall',
  List<String> caughtIds = const [],
  List<String> shinyIds = const [],
}) {
  return UserDex(
    id: 'filter_test_dex',
    title: 'Filter Test Dex',
    region: region,
    includeGenders: true,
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
  group('DexFilterState state helpers', () {
    test('empty state has no active filters and count is 0', () {
      const state = DexFilterState.empty;
      expect(state.hasActiveFilters, isFalse);
      expect(state.activeFilterCount, 0);
      expect(state.caughtFilter, DexCaughtFilter.all);
      expect(state.shinyOnly, isFalse);
      expect(state.types, isEmpty);
      expect(state.generations, isEmpty);
      expect(state.formCategories, isEmpty);
      expect(state.shinyLockFilter, DexShinyLockFilter.all);
    });

    test('activeFilterCount counts each active filter dimension once', () {
      const state = DexFilterState(
        caughtFilter: DexCaughtFilter.missing,
        shinyOnly: true,
        types: {'fire', 'water'},
        generations: {1, 2, 3},
        formCategories: {DexFormFilterCategory.mega},
        shinyLockFilter: DexShinyLockFilter.unlockedOnly,
      );
      expect(state.hasActiveFilters, isTrue);
      expect(state.activeFilterCount, 6);
    });

    test('copyWith updates fields and equality/hashCode reflect values', () {
      const base = DexFilterState(types: {'fire'});
      final same = DexFilterState.empty.copyWith(types: {'fire'});
      final diff = base.copyWith(shinyOnly: true);

      expect(base, equals(same));
      expect(base.hashCode, equals(same.hashCode));
      expect(base, isNot(equals(diff)));
      expect(diff.shinyOnly, isTrue);
      expect(diff.types, {'fire'});
    });
  });

  group('DexFilterState.matches status & shiny filters', () {
    test('filters caught, missing, and shinyOnly combinations', () {
      final charizard = _makeEntry(
        id: 6,
        nameEn: 'Charizard',
        nameDe: 'Glurak',
        types: ['fire', 'flying'],
      );
      final pikachu = _makeEntry(
        id: 25,
        nameEn: 'Pikachu',
        nameDe: 'Pikachu',
        types: ['electric'],
      );
      final mewtwo = _makeEntry(
        id: 150,
        nameEn: 'Mewtwo',
        nameDe: 'Mewtu',
        types: ['psychic'],
      );
      final dex = _makeDex(
        caughtIds: ['6_normal', '25_normal'],
        shinyIds: ['6_normal'],
      );
      final statusIndex = DexStatusIndex.fromDex(dex);

      expect(DexFilterState.empty.matches(charizard, dex, statusIndex), isTrue);
      expect(DexFilterState.empty.matches(mewtwo, dex, statusIndex), isTrue);

      const caughtState = DexFilterState(caughtFilter: DexCaughtFilter.caught);
      expect(caughtState.matches(charizard, dex, statusIndex), isTrue);
      expect(caughtState.matches(pikachu, dex, statusIndex), isTrue);
      expect(caughtState.matches(mewtwo, dex, statusIndex), isFalse);

      const missingState = DexFilterState(caughtFilter: DexCaughtFilter.missing);
      expect(missingState.matches(charizard, dex, statusIndex), isFalse);
      expect(missingState.matches(mewtwo, dex, statusIndex), isTrue);

      const shinyState = DexFilterState(shinyOnly: true);
      expect(shinyState.matches(charizard, dex, statusIndex), isTrue);
      expect(shinyState.matches(pikachu, dex, statusIndex), isFalse);
      expect(shinyState.matches(mewtwo, dex, statusIndex), isFalse);

      const caughtAndShiny = DexFilterState(
        caughtFilter: DexCaughtFilter.caught,
        shinyOnly: true,
      );
      expect(caughtAndShiny.matches(charizard, dex, statusIndex), isTrue);
      expect(caughtAndShiny.matches(pikachu, dex, statusIndex), isFalse);

      const missingAndShiny = DexFilterState(
        caughtFilter: DexCaughtFilter.missing,
        shinyOnly: true,
      );
      expect(missingAndShiny.matches(charizard, dex, statusIndex), isFalse);
      expect(missingAndShiny.matches(mewtwo, dex, statusIndex), isFalse);
    });
  });

  group('DexFilterState.matches types & historical types', () {
    test('multi-select types match with OR logic (case-insensitive)', () {
      final charmander = _makeEntry(
        id: 4,
        nameEn: 'Charmander',
        nameDe: 'Glumanda',
        types: ['fire'],
      );
      final squirtle = _makeEntry(
        id: 7,
        nameEn: 'Squirtle',
        nameDe: 'Schiggy',
        types: ['water'],
      );
      final bulbasaur = _makeEntry(
        id: 1,
        nameEn: 'Bulbasaur',
        nameDe: 'Bisasam',
        types: ['grass', 'poison'],
      );
      final dex = _makeDex();
      final statusIndex = DexStatusIndex.fromDex(dex);

      const fireOnly = DexFilterState(types: {'fire'});
      expect(fireOnly.matches(charmander, dex, statusIndex), isTrue);
      expect(fireOnly.matches(squirtle, dex, statusIndex), isFalse);

      const fireOrWater = DexFilterState(types: {'fire', 'water'});
      expect(fireOrWater.matches(charmander, dex, statusIndex), isTrue);
      expect(fireOrWater.matches(squirtle, dex, statusIndex), isTrue);
      expect(fireOrWater.matches(bulbasaur, dex, statusIndex), isFalse);
    });

    test('uses historical types via DexLogicHelper.getTypesForDex', () {
      final clefairy = _makeEntry(
        id: 35,
        nameEn: 'Clefairy',
        nameDe: 'Piepi',
        types: ['fairy'],
        pastTypes: const [
          PastTypeEntry(maxGen: 5, types: ['normal']),
        ],
      );
      final kantoDex = _makeDex(region: 'kanto');
      final nationalDex = _makeDex(region: 'national_overall');
      final kantoStatus = DexStatusIndex.fromDex(kantoDex);
      final natStatus = DexStatusIndex.fromDex(nationalDex);

      const fairyFilter = DexFilterState(types: {'fairy'});
      const normalFilter = DexFilterState(types: {'normal'});

      expect(fairyFilter.matches(clefairy, nationalDex, natStatus), isTrue);
      expect(normalFilter.matches(clefairy, kantoDex, kantoStatus), isTrue);
      expect(fairyFilter.matches(clefairy, kantoDex, kantoStatus), isFalse);
    });
  });

  group('DexFilterState.matches generations', () {
    test('maps all 9 generations and regional forms accurately', () {
      final dex = _makeDex();
      final statusIndex = DexStatusIndex.fromDex(dex);

      final genSamples = <int, DexDisplayEntry>{
        1: _makeEntry(id: 25, nameEn: 'Pikachu', nameDe: 'Pikachu'),
        2: _makeEntry(id: 197, nameEn: 'Umbreon', nameDe: 'Nachtara'),
        3: _makeEntry(id: 384, nameEn: 'Rayquaza', nameDe: 'Rayquaza'),
        4: _makeEntry(id: 448, nameEn: 'Lucario', nameDe: 'Lucario'),
        5: _makeEntry(id: 635, nameEn: 'Hydreigon', nameDe: 'Trikephalo'),
        6: _makeEntry(id: 658, nameEn: 'Greninja', nameDe: 'Quajutsu'),
        7: _makeEntry(id: 778, nameEn: 'Mimikyu', nameDe: 'Mimigma'),
        8: _makeEntry(id: 887, nameEn: 'Dragapult', nameDe: 'Katapuldra'),
        9: _makeEntry(id: 906, nameEn: 'Sprigatito', nameDe: 'Felori'),
      };

      for (final entry in genSamples.entries) {
        final filter = DexFilterState(generations: {entry.key});
        expect(
          filter.matches(entry.value, dex, statusIndex),
          isTrue,
          reason: 'Expected Gen ${entry.key} to match #${entry.value.pokemon.id}',
        );
        final wrongGen = entry.key == 1 ? 2 : 1;
        expect(
          DexFilterState(generations: {wrongGen})
              .matches(entry.value, dex, statusIndex),
          isFalse,
        );
      }

      // Alolan Vulpix maps to Gen 7 (Alola) when regionalSort is regional (default)
      final alolaVulpix = _makeEntry(
        id: 37,
        nameEn: 'Vulpix',
        nameDe: 'Vulpix',
        uniqueId: '37_alola',
        formName: 'alola',
        formType: 'regional',
        types: ['ice'],
      );
      expect(DexFilterState.generationForEntry(alolaVulpix, dex), 7);

      // Hisuian Growlithe maps to Gen 8 (Hisui)
      final hisuiGrowlithe = _makeEntry(
        id: 58,
        nameEn: 'Growlithe',
        nameDe: 'Fukano',
        uniqueId: '58_hisui',
        formName: 'hisui',
        formType: 'regional',
        types: ['fire', 'rock'],
      );
      expect(DexFilterState.generationForEntry(hisuiGrowlithe, dex), 8);

      // Multi-select generations OR
      const gen1Or9 = DexFilterState(generations: {1, 9});
      expect(gen1Or9.matches(genSamples[1]!, dex, statusIndex), isTrue);
      expect(gen1Or9.matches(genSamples[9]!, dex, statusIndex), isTrue);
      expect(gen1Or9.matches(genSamples[4]!, dex, statusIndex), isFalse);
    });
  });

  group('DexFilterState.matches formCategories', () {
    test('classifies regional, mega, gmax, gender, alternate, special, and base', () {
      final dex = _makeDex();
      final statusIndex = DexStatusIndex.fromDex(dex);

      final basePikachu = _makeEntry(
        id: 25,
        nameEn: 'Pikachu',
        nameDe: 'Pikachu',
        uniqueId: '25_normal',
      );
      final alolaRaichu = _makeEntry(
        id: 26,
        nameEn: 'Raichu',
        nameDe: 'Raichu',
        uniqueId: '26_alola',
        formName: 'alola',
        formType: 'regional',
      );
      final megaCharizard = _makeEntry(
        id: 6,
        nameEn: 'Charizard',
        nameDe: 'Glurak',
        uniqueId: '6_mega_x',
        formName: 'mega_x',
        formType: 'mega',
      );
      final gmaxGengar = _makeEntry(
        id: 94,
        nameEn: 'Gengar',
        nameDe: 'Gengar',
        uniqueId: '94_gmax',
        formName: 'gmax',
        formType: 'gmax',
      );
      final femalePikachu = _makeEntry(
        id: 25,
        nameEn: 'Pikachu',
        nameDe: 'Pikachu',
        uniqueId: '25_f',
        formName: 'f',
        formType: 'normal',
      );
      final malePikachu = _makeEntry(
        id: 25,
        nameEn: 'Pikachu',
        nameDe: 'Pikachu',
        uniqueId: '25_m',
        formName: 'm',
        formType: 'normal',
      );
      final unownF = _makeEntry(
        id: 201,
        nameEn: 'Unown',
        nameDe: 'Icognito',
        uniqueId: '201_f',
        formName: 'f',
        formType: 'normal',
      );
      final tradeEntry = _makeEntry(
        id: 83,
        nameEn: "Farfetch'd",
        nameDe: 'Porenta',
        uniqueId: '83_special_trade_kanto',
      );
      final eventEntry = _makeEntry(
        id: 151,
        nameEn: 'Mew',
        nameDe: 'Mew',
        uniqueId: 'event_mew_2026',
        eventId: 'mew_2026',
      );

      expect(DexFilterState.formCategoryForEntry(basePikachu, dex.region), isNull);
      expect(
        DexFilterState.formCategoryForEntry(alolaRaichu, dex.region),
        DexFormFilterCategory.regional,
      );
      expect(
        DexFilterState.formCategoryForEntry(megaCharizard, dex.region),
        DexFormFilterCategory.mega,
      );
      expect(
        DexFilterState.formCategoryForEntry(gmaxGengar, dex.region),
        DexFormFilterCategory.gmax,
      );
      expect(
        DexFilterState.formCategoryForEntry(femalePikachu, dex.region),
        DexFormFilterCategory.gender,
      );
      expect(
        DexFilterState.formCategoryForEntry(malePikachu, dex.region),
        DexFormFilterCategory.gender,
      );
      // Unown #201 _f is letter F, NOT a female gender form!
      expect(
        DexFilterState.formCategoryForEntry(unownF, dex.region),
        DexFormFilterCategory.alternate,
      );
      expect(
        DexFilterState.formCategoryForEntry(tradeEntry, dex.region),
        DexFormFilterCategory.special,
      );
      expect(
        DexFilterState.formCategoryForEntry(eventEntry, dex.region),
        DexFormFilterCategory.special,
      );

      const megaOrGmax = DexFilterState(
        formCategories: {
          DexFormFilterCategory.mega,
          DexFormFilterCategory.gmax,
        },
      );
      expect(megaOrGmax.matches(megaCharizard, dex, statusIndex), isTrue);
      expect(megaOrGmax.matches(gmaxGengar, dex, statusIndex), isTrue);
      expect(megaOrGmax.matches(basePikachu, dex, statusIndex), isFalse);
      expect(megaOrGmax.matches(alolaRaichu, dex, statusIndex), isFalse);
    });
  });

  group('DexFilterState.matches shinyLockFilter', () {
    test('filters lockedOnly and unlockedOnly entries', () {
      final victini = _makeEntry(
        id: 494,
        nameEn: 'Victini',
        nameDe: 'Victini',
        uniqueId: '494_normal',
        types: ['psychic', 'fire'],
      );
      final pikachu = _makeEntry(
        id: 25,
        nameEn: 'Pikachu',
        nameDe: 'Pikachu',
        uniqueId: '25_normal',
        types: ['electric'],
      );
      final dex = _makeDex();
      final statusIndex = DexStatusIndex.fromDex(dex);

      const lockedOnly = DexFilterState(
        shinyLockFilter: DexShinyLockFilter.lockedOnly,
      );
      expect(lockedOnly.matches(victini, dex, statusIndex), isTrue);
      expect(lockedOnly.matches(pikachu, dex, statusIndex), isFalse);

      const unlockedOnly = DexFilterState(
        shinyLockFilter: DexShinyLockFilter.unlockedOnly,
      );
      expect(unlockedOnly.matches(victini, dex, statusIndex), isFalse);
      expect(unlockedOnly.matches(pikachu, dex, statusIndex), isTrue);
    });
  });

  group('DexFilterState combined AND logic', () {
    test('combines all dimensions together with AND', () {
      final megaCharizard = _makeEntry(
        id: 6,
        nameEn: 'Charizard',
        nameDe: 'Glurak',
        uniqueId: '6_mega_x',
        formName: 'mega_x',
        formType: 'mega',
        types: ['fire', 'dragon'],
      );
      final normalCharizard = _makeEntry(
        id: 6,
        nameEn: 'Charizard',
        nameDe: 'Glurak',
        uniqueId: '6_normal',
        types: ['fire', 'flying'],
      );
      final dex = _makeDex(
        caughtIds: ['6_mega_x', '6_normal'],
        shinyIds: ['6_mega_x'],
      );
      final statusIndex = DexStatusIndex.fromDex(dex);

      const combined = DexFilterState(
        caughtFilter: DexCaughtFilter.caught,
        shinyOnly: true,
        types: {'dragon'},
        generations: {1, 6},
        formCategories: {DexFormFilterCategory.mega},
        shinyLockFilter: DexShinyLockFilter.unlockedOnly,
      );
      expect(combined.matches(megaCharizard, dex, statusIndex), isTrue);
      expect(combined.matches(normalCharizard, dex, statusIndex), isFalse);
    });
  });
}
