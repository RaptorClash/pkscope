import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/data/dex_groups_data.dart';

void main() {
  group('DexGroupsData Tests', () {
    test('Alle Gruppen haben mindestens einen Sub-Dex und ein Name-Key', () {
      for (var group in DexGroupsData.groups) {
        expect(group.nameKey, isNotEmpty);
        expect(group.dexKeys, isNotEmpty);
        expect(group.displayPokemonIds.length, equals(4));
      }
    });

    test(
      'getAvailableFeatures liefert korrekte Features für spezielle Dexe',
      () {
        final nationalFeatures = DexGroupsData.getAvailableFeatures(
          'national_overall',
        );
        expect(nationalFeatures['mega'], isTrue);
        expect(nationalFeatures['regional'], isTrue);

        final kantoFeatures = DexGroupsData.getAvailableFeatures('kanto');
        expect(kantoFeatures, isA<Map<String, bool>>());
        expect(kantoFeatures.containsKey('mega'), isTrue);
      },
    );

    test(
      'Issue #135: getAvailableFeatures enables regional forms for Alola island dexes and Let\'s Go Kanto',
      () {
        const expectedRegionalDexes = [
          'letsgo_kanto_regional',
          'melemele_regional',
          'akala_regional',
          'ulaula_regional',
          'poni_regional',
          'updated_melemele_regional',
          'updated_akala_regional',
          'updated_ulaula_regional',
          'updated_poni_regional',
        ];
        for (final key in expectedRegionalDexes) {
          expect(
            DexGroupsData.getAvailableFeatures(key)['regional'],
            isTrue,
            reason: 'Expected regional=true for $key',
          );
        }
      },
    );
  });
}
