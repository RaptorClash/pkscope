import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

void main() {
  Pokemon makePokemon(int id, String nameDe, String nameEn, {List<PokemonForm>? forms}) {
    return Pokemon(
      id: id,
      nameDe: nameDe,
      nameEn: nameEn,
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 100,
      evolutionChainId: id,
      eggGroups: const ['field'],
      weight: 10.0,
      speed: 60,
      forms: forms ??
          [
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

  late List<Pokemon> pokemonList;
  late List<Map<String, dynamic>> specialObtainables;

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
    pokemonList = [
      makePokemon(19, 'Rattfratz', 'Rattata', forms: [
        PokemonForm(name: 'normal', formType: 'normal', minGen: 1, imageId: 19, types: const ['normal'], exclusiveRegions: const []),
        PokemonForm(name: 'alola', formType: 'regional', minGen: 7, imageId: 10091, types: const ['dark', 'normal'], exclusiveRegions: const []),
      ]),
      makePokemon(25, 'Pikachu', 'Pikachu'),
      makePokemon(52, 'Mauzi', 'Meowth'),
      makePokemon(122, 'Pantimos', 'Mr. Mime'),
      makePokemon(133, 'Evoli', 'Eevee'),
      makePokemon(208, 'Stahlos', 'Steelix'),
      makePokemon(570, 'Zorua', 'Zorua'),
      makePokemon(650, 'Igamaro', 'Chespin'),
      makePokemon(700, 'Feelinara', 'Sylveon'),
      makePokemon(915, 'Ferkuli', 'Lechonk'),
    ];

    specialObtainables = [
      // Gen 1 RBY trade
      {'id': 1, 'pokemon_id': 122, 'obtain_type': 'trade', 'game_version': 'Rot/Blau/Gelb', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 1 LGPE trade (should NOT show in kanto_regional)
      {'id': 2, 'pokemon_id': 19, 'obtain_type': 'trade', 'game_version': 'Pokémon: Let’s Go, Pikachu! und Let’s Go, Evoli!', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 1 RBY gift
      {'id': 3, 'pokemon_id': 133, 'obtain_type': 'gift', 'game_version': 'Pokémon Yellow', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 3 Orre trade
      {'id': 4, 'pokemon_id': 52, 'obtain_type': 'trade', 'game_version': 'Pokémon XD: Gale of Darkness', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 5 B2W2 N's gift
      {'id': 5, 'pokemon_id': 570, 'obtain_type': 'gift', 'game_version': 'Schwarz 2 / Weiß 2', 'form': 'normal', 'is_n_pokemon': 1},
      // Gen 5 BW trade
      {'id': 6, 'pokemon_id': 25, 'obtain_type': 'trade', 'game_version': 'Pokémon Black and White', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 6 XY trade
      {'id': 7, 'pokemon_id': 208, 'obtain_type': 'trade', 'game_version': 'Pokémon X and Y', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 9 ZA trade (should NOT show in kalos_central_regional, ONLY lumiose_regional)
      {'id': 8, 'pokemon_id': 700, 'obtain_type': 'trade', 'game_version': 'Pokémon Legends: Z-A', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 9 SV trade (EN + DE duplicate)
      {'id': 9, 'pokemon_id': 915, 'obtain_type': 'trade', 'game_version': 'Pokémon Scarlet and Violet', 'form': 'normal', 'is_n_pokemon': 0},
      {'id': 10, 'pokemon_id': 915, 'obtain_type': 'trade', 'game_version': 'Pokémon Karmesin und Purpur', 'form': 'normal', 'is_n_pokemon': 0},
      // Gen 6 XY gift
      {'id': 11, 'pokemon_id': 650, 'obtain_type': 'gift', 'game_version': 'Pokémon X und Y', 'form': 'normal', 'is_n_pokemon': 0},
    ];
  });

  group('Standalone trades_dex & gifts_dex (Issue #93)', () {
    test('trades_dex contains only obtain_type == trade and deduplicates DE/EN rows', () {
      final dex = UserDex(
        id: 't_all',
        title: 'Tausch-Dex',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      final entries = DexEntryBuilder.buildDisplayEntries(dex, pokemonList, specialObtainables, language: 'de');
      expect(entries.length, 7);
      expect(entries.every((e) => e.uniqueId.contains('_special_')), isTrue);
      expect(entries.any((e) => e.pokemon.id == 570), isFalse); // gift excluded
      expect(entries.any((e) => e.pokemon.id == 133), isFalse); // gift excluded
      expect(entries.any((e) => e.pokemon.id == 650), isFalse); // gift excluded
      expect(entries.any((e) => e.pokemon.id == 52 && e.uniqueId.contains('_xd_')), isTrue); // Orre included
      expect(entries.where((e) => e.pokemon.id == 915).length, 1); // DE/EN SV deduplicated
    });

    test('gifts_dex contains only obtain_type == gift including N pokemon', () {
      final dex = UserDex(
        id: 'g_all',
        title: 'Geschenk-Dex',
        region: 'gifts_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      final entries = DexEntryBuilder.buildDisplayEntries(dex, pokemonList, specialObtainables, language: 'de');
      expect(entries.map((e) => e.pokemon.id).toSet(), {133, 570, 650});
      expect(entries.any((e) => e.pokemon.id == 570 && e.displaySuffix.contains("N's Pokémon")), isTrue);
    });

    test('specialGames filter restricts trades_dex and gifts_dex accurately', () {
      final svOnly = UserDex(
        id: 't_sv',
        title: 'SV Trades',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        specialGames: const ['sv'],
      );
      final svEntries = DexEntryBuilder.buildDisplayEntries(svOnly, pokemonList, specialObtainables, language: 'de');
      expect(svEntries.map((e) => e.pokemon.id).toList(), [915]);

      final multi = svOnly.copyWith(specialGames: const ['rby', 'sv']);
      final multiEntries = DexEntryBuilder.buildDisplayEntries(multi, pokemonList, specialObtainables, language: 'de');
      expect(multiEntries.map((e) => e.pokemon.id).toSet(), {122, 915});

      final noMatch = svOnly.copyWith(specialGames: const ['la']);
      final noEntries = DexEntryBuilder.buildDisplayEntries(noMatch, pokemonList, specialObtainables, language: 'de');
      expect(noEntries, isEmpty);
    });

    test('runtime locale switch updates display suffix between DE and EN', () {
      final dex = UserDex(
        id: 't_lang',
        title: 'Trades',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        specialGames: const ['sv'],
      );

      final deEntries = DexEntryBuilder.buildDisplayEntries(dex, pokemonList, specialObtainables, language: 'de');
      final enEntries = DexEntryBuilder.buildDisplayEntries(dex, pokemonList, specialObtainables, language: 'en');
      expect(deEntries.first.displaySuffix, contains('Tausch'));
      expect(enEntries.first.displaySuffix, contains('Trade'));
    });
  });

  group('Regional & National Dex includeTrades/includeGifts scoping (Issue #93)', () {
    test('kalos_central_regional includes ONLY X/Y trades and gifts', () {
      final kalosDex = UserDex(
        id: 'kalos_1',
        title: 'Kalos',
        region: 'kalos_central_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeGifts: true,
        isShinyDex: false,
      );

      final entries = DexEntryBuilder.buildDisplayEntries(kalosDex, pokemonList, specialObtainables, language: 'de');
      final special = entries.where((e) => e.uniqueId.contains('_special_')).toList();
      expect(special.map((e) => e.pokemon.id).toSet(), {208, 650});
    });

    test('lumiose_regional includes ONLY Z-A trades/gifts', () {
      final lumioseDex = UserDex(
        id: 'lumiose_1',
        title: 'Lumiose',
        region: 'lumiose_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeGifts: true,
        isShinyDex: false,
      );

      final entries = DexEntryBuilder.buildDisplayEntries(lumioseDex, pokemonList, specialObtainables, language: 'de');
      final special = entries.where((e) => e.uniqueId.contains('_special_')).toList();
      expect(special.map((e) => e.pokemon.id).toList(), [700]);
    });

    test('kanto_regional excludes LGPE while letsgo_kanto_regional includes ONLY LGPE', () {
      final kantoDex = UserDex(
        id: 'kanto_1',
        title: 'Kanto',
        region: 'kanto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeGifts: true,
        isShinyDex: false,
      );
      final kantoSpecial = DexEntryBuilder.buildDisplayEntries(kantoDex, pokemonList, specialObtainables, language: 'de')
          .where((e) => e.uniqueId.contains('_special_'))
          .toList();
      expect(kantoSpecial.map((e) => e.pokemon.id).toSet(), {122, 133});

      final lgpeDex = kantoDex.copyWith(id: 'lgpe_1', region: 'letsgo_kanto_regional');
      final lgpeSpecial = DexEntryBuilder.buildDisplayEntries(lgpeDex, pokemonList, specialObtainables, language: 'de')
          .where((e) => e.uniqueId.contains('_special_'))
          .toList();
      expect(lgpeSpecial.map((e) => e.pokemon.id).toList(), [19]);
    });

    test('unova_regional includes BW and updated_unova_regional includes B2W2 only', () {
      final bwDex = UserDex(
        id: 'bw_1',
        title: 'Unova',
        region: 'unova_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeGifts: true,
        isShinyDex: false,
      );
      final bwSpecial = DexEntryBuilder.buildDisplayEntries(bwDex, pokemonList, specialObtainables, language: 'de')
          .where((e) => e.uniqueId.contains('_special_'))
          .toList();
      expect(bwSpecial.map((e) => e.pokemon.id).toList(), [25]);

      final b2w2Dex = bwDex.copyWith(id: 'b2w2_1', region: 'updated_unova_regional');
      final b2w2Special = DexEntryBuilder.buildDisplayEntries(b2w2Dex, pokemonList, specialObtainables, language: 'de')
          .where((e) => e.uniqueId.contains('_special_'))
          .toList();
      expect(b2w2Special.map((e) => e.pokemon.id).toList(), [570]);
    });

    test('National Dex groups trade/gift entries into their matching region box via DexBoxPacker', () {
      final natDex = UserDex(
        id: 'nat_1',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeGifts: true,
        isShinyDex: false,
      );

      final entries = DexEntryBuilder.buildDisplayEntries(natDex, pokemonList, specialObtainables, language: 'de');
      final boxes = DexBoxPacker.generateBoxes(entries, true, natDex, language: 'de');

      final unovaBoxes = boxes.where((b) => b.regionKey == 'unova').toList();
      expect(unovaBoxes.expand((b) => b.entries).any((e) => e.pokemon.id == 570 && e.uniqueId.contains('_n_unova_')), isTrue);
      expect(unovaBoxes.expand((b) => b.entries).any((e) => e.pokemon.id == 25 && e.uniqueId.contains('_trade_unova_')), isTrue);

      final paldeaBoxes = boxes.where((b) => b.regionKey == 'paldea').toList();
      expect(paldeaBoxes.expand((b) => b.entries).any((e) => e.pokemon.id == 915 && e.uniqueId.contains('_trade_paldea_')), isTrue);

      final kalosBoxes = boxes.where((b) => b.regionKey == 'kalos').toList();
      expect(kalosBoxes.expand((b) => b.entries).any((e) => e.pokemon.id == 208 && e.uniqueId.contains('_trade_kalos_')), isTrue);
    });

    test('getOriginGeneration maps lumiose and paldea special entries to gen 9.0', () {
      expect(
        DexLogicHelper.getOriginGeneration('700_special_8_trade_lumiose_normal'),
        9.0,
      );
      expect(
        DexLogicHelper.getOriginGeneration('915_special_9_trade_paldea_normal'),
        9.0,
      );
      expect(
        DexLogicHelper.getOriginGeneration('999_special_1_trade_unknown_normal'),
        isNull,
      );
      expect(
        DexLogicHelper.getOriginGeneration('25_normal'),
        isNull,
      );
    });

    test('getExactGenerationForRegionalDex returns null for trades_dex and gifts_dex', () {
      expect(DexLogicHelper.getExactGenerationForRegionalDex('trades_dex'), isNull);
      expect(DexLogicHelper.getExactGenerationForRegionalDex('gifts_dex'), isNull);
    });
  });
}
