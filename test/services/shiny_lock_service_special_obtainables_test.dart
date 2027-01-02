import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/services/shiny_lock_service.dart';

Pokemon _dummyPokemon(int id, String name, {String formName = 'normal'}) {
  return Pokemon(
    id: id,
    nameDe: name,
    nameEn: name,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: -1,
    eggGroups: const [],
    weight: 100,
    speed: 60,
    forms: [
      PokemonForm(
        name: formName,
        formType: formName == 'normal' ? 'normal' : 'other',
        imageId: id,
        minGen: 1,
        types: const ['normal'],
        exclusiveRegions: const [],
      ),
    ],
  );
}

void main() {
  setUp(() {
    ShinyLockService.allowOverride = false;
    ShinyLockService.clearDynamicSpecialLocksForTesting();
  });

  tearDown(() {
    ShinyLockService.allowOverride = false;
    ShinyLockService.clearDynamicSpecialLocksForTesting();
  });

  group('ShinyLockService special_obtainable registration & checks', () {
    test('registers is_shiny_locked and is_n_pokemon IDs synchronously', () {
      ShinyLockService.registerSpecialObtainables([
        {'id': 9001, 'pokemon_id': 906, 'obtain_type': 'gift', 'is_shiny_locked': 1, 'is_n_pokemon': 0},
        {'id': 9002, 'pokemon_id': 142, 'obtain_type': 'gift', 'is_shiny_locked': 0, 'is_n_pokemon': 0},
        {'id': 9003, 'pokemon_id': 101, 'obtain_type': 'underleveled', 'is_shiny_locked': 1, 'is_n_pokemon': 0},
        {'id': 9004, 'pokemon_id': 509, 'obtain_type': 'gift', 'is_shiny_locked': 0, 'is_n_pokemon': 1},
        {'id': 9005, 'pokemon_id': 373, 'obtain_type': 'underleveled', 'is_shiny_locked': 0, 'is_n_pokemon': 0},
      ]);

      final sprigatito = DexDisplayEntry(
        pokemon: _dummyPokemon(906, 'Sprigatito'),
        uniqueId: '906_special_9001_gift_paldea_normal',
        displaySuffix: ' (Gift - Pokémon Scarlet and Violet)',
        imageUrl: '',
      );
      final plzaFossil = DexDisplayEntry(
        pokemon: _dummyPokemon(142, 'Aerodactyl'),
        uniqueId: '142_special_9002_gift_lumiose_normal',
        displaySuffix: ' (Gift - Pokémon Legends: Z-A)',
        imageUrl: '',
      );
      final underleveledLocked = DexDisplayEntry(
        pokemon: _dummyPokemon(101, 'Electrode'),
        uniqueId: '101_special_9003_underleveled_kanto_normal',
        displaySuffix: ' (Lv. 3 – FRLG, Trade)',
        imageUrl: '',
      );
      final nPoke = DexDisplayEntry(
        pokemon: _dummyPokemon(509, 'Purrloin'),
        uniqueId: '509_special_9004_gift_unova_normal',
        displaySuffix: " (N's Pokémon)",
        imageUrl: '',
      );
      final wildUnderleveled = DexDisplayEntry(
        pokemon: _dummyPokemon(373, 'Salamence'),
        uniqueId: '373_special_9005_underleveled_alola_normal',
        displaySuffix: ' (Lv. 9 – SM, SOS Battle)',
        imageUrl: '',
      );

      expect(ShinyLockService.isShinyLocked(sprigatito), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked(sprigatito.uniqueId), isTrue);
      expect(ShinyLockService.isBlockingShinyLock(sprigatito), isTrue);

      expect(ShinyLockService.isShinyLocked(plzaFossil), isFalse);
      expect(ShinyLockService.isUniqueIdShinyLocked(plzaFossil.uniqueId), isFalse);

      expect(ShinyLockService.isShinyLocked(underleveledLocked), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked(underleveledLocked.uniqueId), isTrue);

      expect(ShinyLockService.isShinyLocked(nPoke), isTrue);
      expect(ShinyLockService.isShinyLocked(wildUnderleveled), isFalse);

      ShinyLockService.allowOverride = true;
      expect(ShinyLockService.isShinyLocked(sprigatito), isTrue);
      expect(ShinyLockService.isBlockingShinyLock(sprigatito), isFalse);
      expect(ShinyLockService.isUniqueIdBlockingShinyLock(sprigatito.uniqueId), isFalse);
    });

    test('returns localized DE and EN shiny lock reasons for special gifts and underleveled entries', () {
      ShinyLockService.registerSpecialObtainables([
        {'id': 9101, 'pokemon_id': 906, 'obtain_type': 'gift', 'is_shiny_locked': 1, 'is_n_pokemon': 0},
        {'id': 9102, 'pokemon_id': 149, 'obtain_type': 'underleveled', 'is_shiny_locked': 1, 'is_n_pokemon': 0},
      ]);

      final gift = DexDisplayEntry(
        pokemon: _dummyPokemon(906, 'Sprigatito'),
        uniqueId: '906_special_9101_gift_paldea_normal',
        displaySuffix: ' (Gift - Pokémon Scarlet and Violet)',
        imageUrl: '',
      );
      final ul = DexDisplayEntry(
        pokemon: _dummyPokemon(149, 'Dragonite'),
        uniqueId: '149_special_9102_underleveled_sinnoh_normal',
        displaySuffix: ' (Lv. 50 – DPPt, Event)',
        imageUrl: '',
      );

      final deGiftReason = ShinyLockService.getShinyLockReason(gift, lang: 'de');
      final enGiftReason = ShinyLockService.getShinyLockReason(gift, lang: 'en');
      expect(deGiftReason.toLowerCase(), contains('shiny-lock'));
      expect(enGiftReason.toLowerCase(), contains('shiny-lock'));

      final deUlReason = ShinyLockService.getShinyLockReason(ul, lang: 'de');
      final enUlReason = ShinyLockService.getShinyLockReason(ul, lang: 'en');
      expect(deUlReason.toLowerCase(), contains('shiny-lock'));
      expect(enUlReason.toLowerCase(), contains('shiny-lock'));
    });

    test('ignores invalid rows and non-special unique IDs safely', () {
      ShinyLockService.registerSpecialObtainables([
        {'id': null, 'is_shiny_locked': 1},
        {'id': 'bad', 'is_shiny_locked': 1},
        {'id': 9200, 'is_shiny_locked': null},
      ]);

      expect(ShinyLockService.isUniqueIdShinyLocked('25_normal'), isFalse);
      expect(ShinyLockService.isUniqueIdShinyLocked('25_special_9200_gift_kanto_normal'), isFalse);
    });

    test('replace: true clears stale dynamic special and N locks while preserving static N IDs', () {
      final staticNId = ShinyLockService.nPokemonSpecialIds.first;

      ShinyLockService.registerSpecialObtainables([
        {'id': 9301, 'pokemon_id': 906, 'obtain_type': 'gift', 'is_shiny_locked': 1, 'is_n_pokemon': 0},
        {'id': 9302, 'pokemon_id': 570, 'obtain_type': 'gift', 'is_shiny_locked': 0, 'is_n_pokemon': 1},
      ]);

      expect(ShinyLockService.isUniqueIdShinyLocked('906_special_9301_gift_paldea_normal'), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked('570_special_9302_gift_unova_normal'), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked('570_special_${staticNId}_gift_unova_normal'), isTrue);

      ShinyLockService.registerSpecialObtainables([
        {'id': 9303, 'pokemon_id': 810, 'obtain_type': 'gift', 'is_shiny_locked': 1, 'is_n_pokemon': 0},
      ], replace: true);

      expect(ShinyLockService.isUniqueIdShinyLocked('906_special_9301_gift_paldea_normal'), isFalse);
      expect(ShinyLockService.isUniqueIdShinyLocked('570_special_9302_gift_unova_normal'), isFalse);
      expect(ShinyLockService.isUniqueIdShinyLocked('810_special_9303_gift_galar_normal'), isTrue);
      expect(ShinyLockService.isUniqueIdShinyLocked('570_special_${staticNId}_gift_unova_normal'), isTrue);
    });
  });
}
