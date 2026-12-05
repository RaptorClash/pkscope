import 'package:pokevault_core/models.dart';
import 'package:test/test.dart';

void main() {
  group('PastTypeEntry & PokemonForm.pastTypes parsing', () {
    test('parses valid past_types JSON and sorts ascending by maxGen', () {
      final form = PokemonForm.fromMap({
        'name': 'normal',
        'form_type': 'normal',
        'min_gen': 1,
        'image_id': 35,
        'types': 'fairy',
        'exclusive_regions': '',
        'past_types':
            '[{"max_gen":5,"types":["normal"]},{"max_gen":1,"types":["normal"]}]',
      });

      expect(form.pastTypes, hasLength(2));
      expect(form.pastTypes[0].maxGen, 1);
      expect(form.pastTypes[0].types, ['normal']);
      expect(form.pastTypes[1].maxGen, 5);
      expect(form.pastTypes[1].types, ['normal']);
    });

    test('handles null, empty string, missing column, and malformed JSON', () {
      for (final raw in [null, '', '   ', 'not-json', '{"bad":1}', '[123]']) {
        final form = PokemonForm.fromMap({
          'name': 'normal',
          'form_type': 'normal',
          'min_gen': 2,
          'image_id': 175,
          'types': 'fairy',
          'exclusive_regions': '',
          if (raw != 'MISSING') 'past_types': raw,
        });
        expect(form.pastTypes, isEmpty);
      }

      final missingColForm = PokemonForm.fromMap({
        'name': 'normal',
        'form_type': 'normal',
        'min_gen': 2,
        'image_id': 175,
        'types': 'fairy',
        'exclusive_regions': '',
      });
      expect(missingColForm.pastTypes, isEmpty);
    });
  });

  group('PokemonForm.getTypesForGeneration', () {
    test('Togepi (#175): normal until Gen 5, fairy from Gen 6+', () {
      final togepiForm = PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 2,
        imageId: 175,
        types: const ['fairy'],
        exclusiveRegions: const [],
        pastTypes: const [
          PastTypeEntry(maxGen: 5, types: ['normal']),
        ],
      );

      expect(togepiForm.getTypesForGeneration(2), ['normal']);
      expect(togepiForm.getTypesForGeneration(4), ['normal']);
      expect(togepiForm.getTypesForGeneration(5), ['normal']);
      expect(togepiForm.getTypesForGeneration(6), ['fairy']);
      expect(togepiForm.getTypesForGeneration(7), ['fairy']);
      expect(togepiForm.getTypesForGeneration(8), ['fairy']);
      expect(togepiForm.getTypesForGeneration(9), ['fairy']);
      expect(togepiForm.getTypesForGeneration(99), ['fairy']);
      expect(togepiForm.getTypesForGeneration(null), ['fairy']);
    });

    test('Togekiss (#468): normal/flying until Gen 5, fairy/flying from Gen 6+',
        () {
      final togekissForm = PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 4,
        imageId: 468,
        types: const ['fairy', 'flying'],
        exclusiveRegions: const [],
        pastTypes: const [
          PastTypeEntry(maxGen: 5, types: ['normal', 'flying']),
        ],
      );

      expect(togekissForm.getTypesForGeneration(4), ['normal', 'flying']);
      expect(togekissForm.getTypesForGeneration(5), ['normal', 'flying']);
      expect(togekissForm.getTypesForGeneration(6), ['fairy', 'flying']);
      expect(togekissForm.getTypesForGeneration(8), ['fairy', 'flying']);
    });

    test('Magnemite (#81): electric in Gen 1, electric/steel from Gen 2+', () {
      final magnemiteForm = PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: 81,
        types: const ['electric', 'steel'],
        exclusiveRegions: const [],
        pastTypes: const [
          PastTypeEntry(maxGen: 1, types: ['electric']),
        ],
      );

      expect(magnemiteForm.getTypesForGeneration(1), ['electric']);
      expect(magnemiteForm.getTypesForGeneration(2), ['electric', 'steel']);
      expect(magnemiteForm.getTypesForGeneration(7), ['electric', 'steel']);
    });

    test('Rotom-Heat (#10008): electric/ghost in Gen 4, electric/fire from Gen 5+',
        () {
      final rotomHeatForm = PokemonForm(
        name: 'heat',
        formType: 'other',
        minGen: 4,
        imageId: 10008,
        types: const ['electric', 'fire'],
        exclusiveRegions: const [],
        pastTypes: const [
          PastTypeEntry(maxGen: 4, types: ['electric', 'ghost']),
        ],
      );

      expect(rotomHeatForm.getTypesForGeneration(4), ['electric', 'ghost']);
      expect(rotomHeatForm.getTypesForGeneration(5), ['electric', 'fire']);
      expect(rotomHeatForm.getTypesForGeneration(9), ['electric', 'fire']);
    });

    test('unaffected Pokemon always returns current types', () {
      final pikachuForm = PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: 25,
        types: const ['electric'],
        exclusiveRegions: const [],
      );

      expect(pikachuForm.getTypesForGeneration(1), ['electric']);
      expect(pikachuForm.getTypesForGeneration(9), ['electric']);
      expect(pikachuForm.getTypesForGeneration(null), ['electric']);
    });
  });

  group('CoreDexEntryBuilder historical types & cross-gen helpers', () {
    test('isCrossGenDex & getTypesForDex resolve generation-appropriate types',
        () {
      final togepiForm = PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 2,
        imageId: 175,
        types: const ['fairy'],
        exclusiveRegions: const [],
        pastTypes: const [
          PastTypeEntry(maxGen: 5, types: ['normal']),
        ],
      );

      expect(CoreDexEntryBuilder.isCrossGenDex('national_overall'), isTrue);
      expect(CoreDexEntryBuilder.isCrossGenDex('custom_empty'), isTrue);
      expect(CoreDexEntryBuilder.isCrossGenDex('mega_dex'), isTrue);
      expect(CoreDexEntryBuilder.isCrossGenDex('updated_johto_regional'),
          isFalse);

      expect(
        CoreDexEntryBuilder.getTypesForDex(togepiForm, 'updated_johto_regional'),
        ['normal'],
      );
      expect(
        CoreDexEntryBuilder.getTypesForDex(togepiForm, 'national_overall'),
        ['fairy'],
      );
      expect(
        CoreDexEntryBuilder.getTypesForDex(togepiForm, 'custom_empty'),
        ['fairy'],
      );
    });
  });
}
