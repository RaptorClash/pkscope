import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/utils/sprite_url_helper.dart';

void main() {
  const officialNormal =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png';
  const officialShiny =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/25.png';
  const homeNormal =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/25.png';
  const homeShiny =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/25.png';
  const homeFemaleNormal =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/female/25.png';
  const homeFemaleShiny =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/female/25.png';

  group('SpriteUrlHelper.applyShinyVariant', () {
    test('upgrades official-artwork, home, and home/female URLs to shiny', () {
      expect(
        SpriteUrlHelper.applyShinyVariant(officialNormal, isShiny: true),
        equals(officialShiny),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(homeNormal, isShiny: true),
        equals(homeShiny),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(homeFemaleNormal, isShiny: true),
        equals(homeFemaleShiny),
      );
    });

    test('downgrades official-artwork, home, and home/female shiny URLs to normal', () {
      expect(
        SpriteUrlHelper.applyShinyVariant(officialShiny, isShiny: false),
        equals(officialNormal),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(homeShiny, isShiny: false),
        equals(homeNormal),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(homeFemaleShiny, isShiny: false),
        equals(homeFemaleNormal),
      );
    });

    test('is idempotent for repeated shiny and non-shiny calls', () {
      expect(
        SpriteUrlHelper.applyShinyVariant(
          SpriteUrlHelper.applyShinyVariant(officialNormal, isShiny: true),
          isShiny: true,
        ),
        equals(officialShiny),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(
          SpriteUrlHelper.applyShinyVariant(homeFemaleNormal, isShiny: true),
          isShiny: true,
        ),
        equals(homeFemaleShiny),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(officialNormal, isShiny: false),
        equals(officialNormal),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(homeFemaleNormal, isShiny: false),
        equals(homeFemaleNormal),
      );
    });

    test('returns empty and unknown URLs unchanged', () {
      expect(SpriteUrlHelper.applyShinyVariant('', isShiny: true), equals(''));
      expect(SpriteUrlHelper.applyShinyVariant('', isShiny: false), equals(''));
      expect(
        SpriteUrlHelper.applyShinyVariant(
          'https://example.com/25.png',
          isShiny: true,
        ),
        equals('https://example.com/25.png'),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant(
          'https://example.com/25.png',
          isShiny: false,
        ),
        equals('https://example.com/25.png'),
      );
    });

    test('preserves query parameters when rewriting URLs', () {
      expect(
        SpriteUrlHelper.applyShinyVariant('$officialNormal?v=1', isShiny: true),
        equals('$officialShiny?v=1'),
      );
      expect(
        SpriteUrlHelper.applyShinyVariant('$homeFemaleShiny?v=2', isShiny: false),
        equals('$homeFemaleNormal?v=2'),
      );
    });
  });

  group('SpriteUrlHelper.buildOfficialArtworkUrl', () {
    test('builds normal and shiny official artwork URLs', () {
      expect(
        SpriteUrlHelper.buildOfficialArtworkUrl(25, isShiny: false),
        equals(officialNormal),
      );
      expect(
        SpriteUrlHelper.buildOfficialArtworkUrl(25, isShiny: true),
        equals(officialShiny),
      );
    });
  });
}
