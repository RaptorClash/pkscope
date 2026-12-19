import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_form_sprite_helper.dart';

Pokemon _poke(
  int id,
  String nameEn, {
  bool hasGender = false,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: nameEn,
    nameEn: nameEn,
    hasGenderDifferences: hasGender,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10,
    speed: 60,
    forms: forms,
  );
}

void main() {
  group('ScannerFormSpriteHelper TDD', () {
    test('resolves official-artwork, regional imageId, female HOME, useHomeSpritesIds, and shiny URLs', () {
      final pikachu = _poke(25, 'Pikachu', hasGender: true, forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 25,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
      ]);
      final vulpix = _poke(37, 'Vulpix', forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 37,
          types: const ['fire'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'alola',
          formType: 'regional',
          minGen: 7,
          imageId: 10103,
          types: const ['ice'],
          exclusiveRegions: const [],
        ),
      ]);
      final deerling = _poke(585, 'Deerling', forms: [
        PokemonForm(
          name: 'spring',
          formType: 'other',
          minGen: 5,
          imageId: 585,
          types: const ['normal', 'grass'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'autumn',
          formType: 'other',
          minGen: 5,
          imageId: 585,
          types: const ['normal', 'grass'],
          exclusiveRegions: const [],
        ),
      ]);

      // Base Pokemon
      expect(
        ScannerFormSpriteHelper.resolveImageUrl(
          ScannerEvent(
            type: ScannerEventType.encounter,
            pokemonId: 25,
            rawText: '',
            matchedName: 'Pikachu',
            timestamp: DateTime(2026),
          ),
          pikachu,
        ),
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png',
      );

      // Female gender variant -> HOME female sprite
      expect(
        ScannerFormSpriteHelper.resolveImageUrl(
          ScannerEvent(
            type: ScannerEventType.encounter,
            pokemonId: 25,
            rawText: '',
            matchedName: 'Pikachu',
            formName: 'female',
            formImageId: 25,
            isShiny: true,
            timestamp: DateTime(2026),
          ),
          pikachu,
        ),
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/female/25.png',
      );

      // Regional form -> official-artwork with form imageId
      expect(
        ScannerFormSpriteHelper.resolveImageUrl(
          ScannerEvent(
            type: ScannerEventType.encounter,
            pokemonId: 37,
            rawText: '',
            matchedName: 'Vulpix',
            formName: 'alola',
            formImageId: 10103,
            timestamp: DateTime(2026),
          ),
          vulpix,
        ),
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/10103.png',
      );

      // useHomeSpritesIds non-base form (Deerling autumn) -> HOME sprite with form suffix
      expect(
        ScannerFormSpriteHelper.resolveImageUrl(
          ScannerEvent(
            type: ScannerEventType.encounter,
            pokemonId: 585,
            rawText: '',
            matchedName: 'Deerling',
            formName: 'autumn',
            formImageId: 585,
            timestamp: DateTime(2026),
          ),
          deerling,
        ),
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/585-autumn.png',
      );
    });

    test('availableFormsFor returns empty for single-form and complete selectable options for multi-form', () {
      final charmander = _poke(4, 'Charmander', forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 4,
          types: const ['fire'],
          exclusiveRegions: const [],
        ),
      ]);
      expect(ScannerFormSpriteHelper.availableFormsFor(charmander), isEmpty);

      final pikachu = _poke(25, 'Pikachu', hasGender: true, forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 25,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'gmax',
          formType: 'gmax',
          minGen: 8,
          imageId: 10199,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
      ]);
      final pikachuOpts = ScannerFormSpriteHelper.availableFormsFor(
        pikachu,
        languageCode: 'de',
      );
      expect(pikachuOpts.map((o) => o.formName), containsAll(['male', 'female', 'gmax']));
      expect(pikachuOpts.where((o) => o.formName == 'female').first.label, contains('♀'));
    });

    test('resolveFormDisplayLabel handles gender and localized form names in DE and EN', () {
      expect(
        ScannerFormSpriteHelper.resolveFormNameLabel('female', languageCode: 'de'),
        '♀ Weiblich',
      );
      expect(
        ScannerFormSpriteHelper.resolveFormNameLabel('female', languageCode: 'en'),
        '♀ Female',
      );
      expect(
        ScannerFormSpriteHelper.resolveFormNameLabel('alola', languageCode: 'de'),
        'Alola',
      );
    });
  });
}
