import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/utils/region_game_helper.dart';

void main() {
  group('RegionGameHelper', () {
    test('returns expected games for regional dexes', () {
      expect(
        RegionGameHelper.getGamesForRegion('Kanto'),
        containsAll(['red', 'blue', 'yellow', 'firered', 'leafgreen']),
      );
      expect(
        RegionGameHelper.getGamesForRegion('Sinnoh'),
        containsAll(['diamond', 'pearl', 'platinum', 'brilliant-diamond']),
      );
      expect(
        RegionGameHelper.getGamesForRegion('Hisui'),
        equals(['legends-arceus']),
      );
      expect(
        RegionGameHelper.getGamesForRegion('Kalos / Lumiose'),
        containsAll(['x', 'y', 'legends-z-a']),
      );
      expect(
        RegionGameHelper.getGamesForRegion('National'),
        contains('scarlet'),
      );
      expect(RegionGameHelper.getGamesForRegion('Unknown Region'), isEmpty);
    });

    test('maps games to correct generation numbers', () {
      expect(RegionGameHelper.getGenForGame('red'), 1);
      expect(RegionGameHelper.getGenForGame('crystal'), 2);
      expect(RegionGameHelper.getGenForGame('emerald'), 3);
      expect(RegionGameHelper.getGenForGame('platinum'), 4);
      expect(RegionGameHelper.getGenForGame('black-2'), 5);
      expect(RegionGameHelper.getGenForGame('x'), 6);
      expect(RegionGameHelper.getGenForGame('ultra-moon'), 7);
      expect(RegionGameHelper.getGenForGame('legends-arceus'), 8);
      expect(RegionGameHelper.getGenForGame('legends-z-a'), 9);
      expect(RegionGameHelper.getGenForGame('invalid-game'), 0);
    });

    test('formats fallback display name for unknown version keys', () {
      final name = RegionGameHelper.formatFallbackGameName('omega-ruby');
      expect(name, 'Omega Ruby');
    });
  });
}
