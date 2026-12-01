import 'package:pokevault_core/pokevault_core.dart';
import 'package:pokevault_tui/pokevault_tui.dart';
import 'package:test/test.dart';

void main() {
  final pikachu = Pokemon(
    id: 25,
    nameDe: 'Pikachu',
    nameEn: 'Pikachu',
    hasGenderDifferences: true,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: 10,
    eggGroups: const ['field', 'fairy'],
    weight: 6.0,
    speed: 90,
    forms: [
      PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: 25,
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
      PokemonForm(
        name: 'gmax',
        formType: 'gmax',
        minGen: 8,
        imageId: 10199,
        types: const ['electric'],
        exclusiveRegions: const [],
      ),
      PokemonForm(
        name: 'partner',
        formType: 'other',
        minGen: 7,
        imageId: 10148,
        types: const ['electric'],
        exclusiveRegions: const [],
      ),
    ],
  );

  final charizard = Pokemon(
    id: 6,
    nameDe: 'Glurak',
    nameEn: 'Charizard',
    hasGenderDifferences: false,
    genderRate: 1,
    captureRate: 45,
    evolutionChainId: 2,
    eggGroups: const ['monster', 'dragon'],
    weight: 90.5,
    speed: 100,
    forms: [
      PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: 6,
        types: const ['fire', 'flying'],
        exclusiveRegions: const [],
      ),
      PokemonForm(
        name: 'mega_x',
        formType: 'mega',
        minGen: 6,
        imageId: 10034,
        types: const ['fire', 'dragon'],
        exclusiveRegions: const [],
      ),
    ],
  );

  group('TuiDexEntryBuilder', () {
    test('builds single base entry per species when form flags are disabled', () {
      final dex = UserDex(
        id: 'd1',
        title: 'Base',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['25_normal'],
      );

      final entries = TuiDexEntryBuilder.buildEntries(dex, [pikachu, charizard]);
      expect(entries, hasLength(2));
      expect(entries[0].uniqueId, '25');
      expect(entries[0].isBaseNormal, isTrue);
      expect(entries[0].types, ['electric']);
      expect(entries[0].isCaughtIn(dex), isTrue);
      expect(entries[1].uniqueId, '6');
      expect(entries[1].isCaughtIn(dex), isFalse);
    });

    test('expands regional, mega, gmax, other, and gender forms with proper uniqueIds', () {
      final dex = UserDex(
        id: 'd2',
        title: 'Full',
        region: 'national_overall',
        includeGenders: true,
        includeRegional: true,
        includeMega: true,
        includeGMax: true,
        includeOther: true,
        isShinyDex: false,
      );

      final entries = TuiDexEntryBuilder.buildEntries(dex, [pikachu, charizard]);
      final ids = entries.map((e) => e.uniqueId).toList();
      expect(ids, containsAll(['25_m', '25_f', '25_alola', '25_gmax', '25_partner', '6', '6_mega_x']));

      final malePika = entries.firstWhere((e) => e.uniqueId == '25_m');
      final femalePika = entries.firstWhere((e) => e.uniqueId == '25_f');
      expect(malePika.displaySuffix, ' ♂');
      expect(femalePika.displaySuffix, ' ♀');

      final megaX = entries.firstWhere((e) => e.uniqueId == '6_mega_x');
      expect(megaX.spriteId, 10034);
      expect(megaX.types, ['fire', 'dragon']);
      expect(megaX.isBaseNormal, isFalse);
    });
  });
}
