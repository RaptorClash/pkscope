import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/ribbon.dart';
import 'package:pkscope/utils/ribbon_handbook_helper.dart';

Ribbon _ribbon({
  required String id,
  int minGen = 3,
  int isMark = 0,
  List<String> availableGames = const [],
}) {
  return Ribbon(
    id: id,
    nameEn: id,
    nameDe: id,
    descEn: 'Desc $id',
    descDe: 'Desc $id',
    titleDe: '',
    locationDe: '',
    imageUrl: '',
    isMark: isMark,
    minGen: minGen,
    availableGames: availableGames,
  );
}

void main() {
  group('RibbonHandbookHelper', () {
    test('uses regional Dex priority when valid items are obtainable in that region', () {
      final items = [
        _ribbon(id: 'national-ribbon', minGen: 3, availableGames: ['colosseum', 'xd']),
        _ribbon(id: 'champion-ribbon', minGen: 3, availableGames: ['ruby', 'sapphire', 'emerald', 'fr', 'lg']),
        _ribbon(id: 'sinnoh-champ-ribbon', minGen: 4, availableGames: ['diamond', 'pearl', 'platinum']),
        _ribbon(id: 'legend-ribbon', minGen: 4, availableGames: ['hg', 'ss']),
        _ribbon(id: 'kalos-champ-ribbon', minGen: 6, availableGames: ['x', 'y']),
        _ribbon(id: 'hoenn-champ-ribbon', minGen: 6, availableGames: ['or', 'as']),
        _ribbon(id: 'alola-champ-ribbon', minGen: 7, availableGames: ['sun', 'moon', 'usun', 'umoon']),
        _ribbon(id: 'galar-champ-ribbon', minGen: 8, availableGames: ['sw', 'sh']),
        _ribbon(id: 'twinkling-star-ribbon', minGen: 8, availableGames: ['bd', 'sp']),
        _ribbon(id: 'hisui-ribbon', minGen: 8, availableGames: ['pla']),
        _ribbon(id: 'paldea-champ-ribbon', minGen: 9, availableGames: ['scar', 'vio']),
      ];

      final cases = <String, String>{
        'hoenn_regional': 'hoenn',
        'updated_hoenn_regional': 'hoenn-remake',
        'sinnoh_regional': 'sinnoh',
        'extended_sinnoh_regional': 'sinnoh',
        'johto_regional': 'johto-remake',
        'updated_johto_regional': 'johto-remake',
        'kalos_central_regional': 'kalos',
        'kalos_coastal_regional': 'kalos',
        'kalos_mountain_regional': 'kalos',
        'lumiose_regional': 'kalos',
        'lumiose_dimensions_regional': 'kalos',
        'alola_regional': 'alola',
        'melemele_regional': 'alola',
        'akala_regional': 'alola',
        'ulaula_regional': 'alola',
        'poni_regional': 'alola',
        'updated_alola_regional': 'alola',
        'updated_melemele_regional': 'alola',
        'galar_regional': 'galar',
        'isle_of_armor_regional': 'galar',
        'crown_tundra_regional': 'galar',
        'hisui_regional': 'hisui',
        'paldea_regional': 'paldea',
        'kitakami_regional': 'paldea',
        'blueberry_regional': 'paldea',
      };

      for (final entry in cases.entries) {
        final target = RibbonHandbookHelper.resolveHandbookTarget(
          dexRegion: entry.key,
          validItems: items,
        );
        expect(target.slug, entry.value, reason: 'dexRegion=${entry.key}');
        expect(
          target.url,
          'https://sites.google.com/view/athis-ribbon-handbook/${entry.value}',
        );
      }
    });

    test('falls back to earliest available region when regional Dex has no matching items', () {
      final paldeaOnly = [
        _ribbon(id: 'paldea-champ-ribbon', minGen: 9, availableGames: ['scar', 'vio']),
      ];
      final target = RibbonHandbookHelper.resolveHandbookTarget(
        dexRegion: 'hoenn_regional',
        validItems: paldeaOnly,
      );
      expect(target.slug, 'paldea');
    });

    test('picks earliest chronological region for national, custom, kanto, unova, and special dexes', () {
      final items = [
        _ribbon(id: 'paldea-champ-ribbon', minGen: 9, availableGames: ['scar', 'vio']),
        _ribbon(id: 'hisui-ribbon', minGen: 8, availableGames: ['pla']),
        _ribbon(id: 'sinnoh-champ-ribbon', minGen: 4, availableGames: ['diamond', 'pearl', 'platinum']),
        _ribbon(id: 'national-ribbon', minGen: 3, availableGames: ['colosseum', 'xd']),
        _ribbon(id: 'champion-ribbon', minGen: 3, availableGames: ['ruby', 'sapphire']),
      ];

      for (final dex in [
        'national_overall',
        'custom_empty',
        'kanto_regional',
        'letsgo_kanto_regional',
        'unova_regional',
        'updated_unova_regional',
        'mega_dex',
      ]) {
        final target = RibbonHandbookHelper.resolveHandbookTarget(
          dexRegion: dex,
          validItems: items,
        );
        expect(target.slug, 'orre', reason: 'dex=$dex should start at orre');
      }
    });

    test('falls back to home when validItems is empty', () {
      final target = RibbonHandbookHelper.resolveHandbookTarget(
        dexRegion: 'national_overall',
        validItems: const [],
      );
      expect(target.slug, 'home');
      expect(target.url, 'https://sites.google.com/view/athis-ribbon-handbook/home');
      expect(target.isHome, isTrue);
    });

    test('uses minGen fallback when a ribbon has empty availableGames', () {
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r3', minGen: 3)).slug,
        'hoenn',
      );
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r4', minGen: 4)).slug,
        'sinnoh',
      );
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r6', minGen: 6)).slug,
        'kalos',
      );
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r7', minGen: 7)).slug,
        'alola',
      );
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r8', minGen: 8)).slug,
        'galar',
      );
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r9', minGen: 9)).slug,
        'paldea',
      );
      expect(
        RibbonHandbookHelper.resolveRibbonTarget(_ribbon(id: 'r5', minGen: 5)).slug,
        'home',
      );
    });

    test('resolves single-ribbon targets chronologically across all 11 regions', () {
      final expectations = <String, List<String>>{
        'orre': ['colosseum', 'xd', 'xd-nso'],
        'hoenn': ['ruby', 'sapphire', 'emerald', 'fr', 'lg', 'fr-switch', 'lg-switch'],
        'sinnoh': ['diamond', 'pearl', 'platinum'],
        'johto-remake': ['hg', 'ss', 'heartgold', 'soulsilver'],
        'kalos': ['x', 'y'],
        'hoenn-remake': ['or', 'as'],
        'alola': ['sun', 'moon', 'usun', 'umoon'],
        'galar': ['sw', 'sh'],
        'sinnoh-remake': ['bd', 'sp'],
        'hisui': ['pla'],
        'paldea': ['scar', 'vio'],
      };

      for (final entry in expectations.entries) {
        for (final game in entry.value) {
          final target = RibbonHandbookHelper.resolveRibbonTarget(
            _ribbon(id: 'r-$game', minGen: 0, availableGames: [game]),
          );
          expect(target.slug, entry.key, reason: 'game=$game');
        }
      }
    });

    test('sanitizes PokéWiki pipe artifacts in location text', () {
      expect(
        RibbonHandbookHelper.sanitizeLocationText('Prachtpolis City | / | Indigo Plateau'),
        'Prachtpolis City / Indigo Plateau',
      );
      expect(
        RibbonHandbookHelper.sanitizeLocationText(
          'Graphitport City |  Markt\nSonnewik |  ( | D | P | PT | ) | Ebenholz City |  ( | HG | SS | )',
        ),
        'Graphitport City Markt\nSonnewik (D, P, PT) · Ebenholz City (HG, SS)',
      );
      expect(RibbonHandbookHelper.sanitizeLocationText('   |  |  '), '');
      expect(RibbonHandbookHelper.sanitizeLocationText(''), '');
    });

    test('formats all 30 SQLite game codes cleanly in DE and EN plus fallback', () {
      const allCodes = [
        'as', 'bd', 'colosseum', 'diamond', 'emerald', 'fr', 'fr-switch',
        'hg', 'lg', 'lg-switch', 'moon', 'or', 'pearl', 'pla', 'platinum',
        'ruby', 'sapphire', 'scar', 'sh', 'sp', 'ss', 'sun', 'sw', 'umoon',
        'usun', 'vio', 'x', 'xd', 'xd-nso', 'y',
      ];
      for (final code in allCodes) {
        final de = RibbonHandbookHelper.formatGameCode(code, 'de');
        final en = RibbonHandbookHelper.formatGameCode(code, 'en');
        final other = RibbonHandbookHelper.formatGameCode(code, 'ja');
        expect(de, isNotEmpty, reason: 'DE empty for $code');
        expect(en, isNotEmpty, reason: 'EN empty for $code');
        expect(other, en, reason: 'fallback to EN for $code');
      }
      expect(RibbonHandbookHelper.formatGameCode('ruby', 'de'), 'Rubin');
      expect(RibbonHandbookHelper.formatGameCode('scar', 'de'), 'Karmesin');
      expect(RibbonHandbookHelper.formatGameCode('scar', 'en'), 'Scarlet');
      expect(RibbonHandbookHelper.formatGameCode('unknown-game', 'en'), 'UNKNOWN-GAME');
    });

    test('detects placeholder descriptions accurately', () {
      expect(RibbonHandbookHelper.hasMeaningfulDescription(''), isFalse);
      expect(RibbonHandbookHelper.hasMeaningfulDescription('   '), isFalse);
      expect(
        RibbonHandbookHelper.hasMeaningfulDescription('No description available.'),
        isFalse,
      );
      expect(
        RibbonHandbookHelper.hasMeaningfulDescription('no description available.'),
        isFalse,
      );
      expect(
        RibbonHandbookHelper.hasMeaningfulDescription('Hoenn Cool Contest winner!'),
        isTrue,
      );
    });
  });
}
