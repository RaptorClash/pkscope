import 'package:flutter_test/flutter_test.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/utils/shiny_hunt_odds_helper.dart';

void main() {
  tearDown(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  group('ShinyHuntOddsHelper.getDexGameContext', () {
    test('maps updated_johto_regional strictly to HGSS Gen 4', () {
      final ctx = ShinyHuntOddsHelper.getDexGameContext('updated_johto_regional');
      expect(ctx.isRegional, isTrue);
      expect(ctx.generations, equals([4.0]));
      expect(ctx.editionKey, equals('hgss'));
      expect(ctx.defaultGame, equals('HeartGold / SoulSilver'));
      expect(ctx.defaultGeneration, equals(4.0));
      expect(ctx.shortLabel, equals('HG/SS'));
    });

    test('maps sinnoh_regional and extended_sinnoh_regional to dppt_bdsp Gen 4', () {
      for (final key in ['sinnoh_regional', 'extended_sinnoh_regional']) {
        final ctx = ShinyHuntOddsHelper.getDexGameContext(key);
        expect(ctx.isRegional, isTrue);
        expect(ctx.generations, equals([4.0]));
        expect(ctx.editionKey, equals('dppt_bdsp'));
        expect(ctx.defaultGame, equals('Diamant / Perl / Platin'));
        expect(ctx.defaultGeneration, equals(4.0));
      }
    });

    test('maps kanto_regional to Gen 1 + Gen 3 with German FRLG default name', () {
      final ctx = ShinyHuntOddsHelper.getDexGameContext('kanto_regional');
      expect(ctx.isRegional, isTrue);
      expect(ctx.generations, equals([1.0, 3.0]));
      expect(ctx.editionKey, isNull);
      expect(ctx.defaultGame, equals('Feuerrot / Blattgrün'));
      expect(ctx.defaultGeneration, equals(3.0));
      expect(ctx.games, containsAll(['Rot / Blau / Gelb', 'Feuerrot / Blattgrün']));

      final legacy = ShinyHuntOddsHelper.detectGameAndGenForDex('kanto_regional');
      expect(legacy.game, equals('Feuerrot / Blattgrün'));
      expect(legacy.generation, equals(3.0));
    });

    test('maps Kalos and updated Hoenn to xy and oras editions in Gen 6', () {
      for (final kalos in [
        'kalos_central_regional',
        'kalos_coastal_regional',
        'kalos_mountain_regional',
      ]) {
        final ctx = ShinyHuntOddsHelper.getDexGameContext(kalos);
        expect(ctx.isRegional, isTrue);
        expect(ctx.generations, equals([6.0]));
        expect(ctx.editionKey, equals('xy'));
        expect(ctx.defaultGame, equals('X / Y'));
      }

      final oras = ShinyHuntOddsHelper.getDexGameContext('updated_hoenn_regional');
      expect(oras.isRegional, isTrue);
      expect(oras.generations, equals([6.0]));
      expect(oras.editionKey, equals('oras'));
      expect(oras.defaultGame, equals('Omega Rubin / Alpha Saphir'));
    });

    test('maps Unova BW1 vs B2W2 and Alola SM vs USUM accurately', () {
      final bw = ShinyHuntOddsHelper.getDexGameContext('unova_regional');
      expect(bw.isRegional, isTrue);
      expect(bw.generations, equals([5.0]));
      expect(bw.editionKey, equals('bw'));
      expect(bw.defaultGame, equals('Schwarz / Weiß'));

      final b2w2 = ShinyHuntOddsHelper.getDexGameContext('updated_unova_regional');
      expect(b2w2.isRegional, isTrue);
      expect(b2w2.generations, equals([5.0]));
      expect(b2w2.editionKey, equals('b2w2'));
      expect(b2w2.defaultGame, equals('Schwarz 2 / Weiß 2'));

      for (final smKey in [
        'alola_regional',
        'melemele_regional',
        'akala_regional',
        'ulaula_regional',
        'poni_regional',
      ]) {
        final sm = ShinyHuntOddsHelper.getDexGameContext(smKey);
        expect(sm.isRegional, isTrue);
        expect(sm.generations, equals([7.0]));
        expect(sm.editionKey, equals('sm'));
        expect(sm.defaultGame, equals('Sonne / Mond'));
      }

      for (final usumKey in [
        'updated_alola_regional',
        'updated_melemele_regional',
        'updated_poni_regional',
      ]) {
        final usum = ShinyHuntOddsHelper.getDexGameContext(usumKey);
        expect(usum.isRegional, isTrue);
        expect(usum.generations, equals([7.0]));
        expect(usum.editionKey, equals('usum'));
        expect(usum.defaultGame, equals('Ultra Sonne / Ultra Mond'));
      }
    });

    test('maps remaining regional dexes (Galar, Hisui, Paldea, Lumiose, LetsGo, Johto, Hoenn)', () {
      expect(ShinyHuntOddsHelper.getDexGameContext('letsgo_kanto_regional').generations, equals([7.5]));
      expect(ShinyHuntOddsHelper.getDexGameContext('johto_regional').generations, equals([2.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('hoenn_regional').generations, equals([3.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('galar_regional').generations, equals([8.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('isle_of_armor_regional').generations, equals([8.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('crown_tundra_regional').generations, equals([8.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('hisui_regional').generations, equals([8.5]));
      expect(ShinyHuntOddsHelper.getDexGameContext('paldea_regional').generations, equals([9.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('kitakami_regional').generations, equals([9.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('blueberry_regional').generations, equals([9.0]));
      expect(ShinyHuntOddsHelper.getDexGameContext('lumiose_regional').generations, equals([9.5]));
      expect(ShinyHuntOddsHelper.getDexGameContext('lumiose_dimensions_regional').generations, equals([9.5]));
    });

    test('treats national, custom, special and unknown dex keys as non-regional', () {
      for (final key in [
        'national_overall',
        'national',
        'custom_empty',
        'mega_dex',
        'icognito_dex',
        'moves_dex',
        'abilities_dex',
        'glitch_dex',
        '',
        'unknown_dex_key',
      ]) {
        final ctx = ShinyHuntOddsHelper.getDexGameContext(key);
        expect(ctx.isRegional, isFalse, reason: 'Expected $key to be non-regional');
        expect(ctx.generations, isEmpty, reason: 'Expected $key to have empty generations');
        expect(ctx.editionKey, isNull);
      }
    });
  });

  group('ShinyHuntOddsHelper - Edition-Specific Presets & Shiny Charm', () {
    test('HGSS Gen 4 excludes Poké-Radar and keeps HGSS Starter, Masuda, Cute Charm, Custom', () {
      final presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('HeartGold / SoulSilver', 4.0);
      final names = presets.map((p) => p.name).toList();

      expect(names, contains('Standard Wild / Soft Reset'));
      expect(names, contains('HGSS Starter Soft Reset'));
      expect(names, contains('Masuda-Methode'));
      expect(names, contains('Cute Charm Glitch'));
      expect(names, contains('Benutzerdefiniert / Eigene Odds'));
      expect(names.any((n) => n.toLowerCase().contains('radar')), isFalse);
      expect(names.first, equals('Standard Wild / Soft Reset'));
      expect(names.last, equals('Benutzerdefiniert / Eigene Odds'));
    });

    test('DPPt Gen 4 includes Poké-Radar and excludes HGSS Starter Soft Reset', () {
      final presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Diamant / Perl / Platin', 4.0);
      final names = presets.map((p) => p.name).toList();

      expect(names, contains('Poké-Radar (Kette 40+)'));
      expect(names.any((n) => n.toLowerCase().contains('hgss starter')), isFalse);
      expect(names.first, equals('Standard Wild / Soft Reset'));
      expect(names.last, equals('Benutzerdefiniert / Eigene Odds'));
    });

    test('X / Y Gen 6 includes Friend Safari & Poké-Radar, excludes DexNav', () {
      final presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('X / Y', 6.0);
      final names = presets.map((p) => p.name).toList();

      expect(names, contains('Kontaktsafari (Friend Safari)'));
      expect(names, contains('Poké-Radar (Kette 40+)'));
      expect(names.any((n) => n.toLowerCase().contains('dexnav')), isFalse);
    });

    test('ORAS Gen 6 includes DexNav, excludes Friend Safari & Poké-Radar', () {
      final presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Omega Rubin / Alpha Saphir', 6.0);
      final names = presets.map((p) => p.name).toList();

      expect(names, contains('DexNav (ORAS)'));
      expect(names.any((n) => n.toLowerCase().contains('kontaktsafari')), isFalse);
      expect(names.any((n) => n.toLowerCase().contains('radar')), isFalse);
    });

    test('Sun / Moon excludes Ultra Wormhole while USUM includes it', () {
      final sm = ShinyHuntOddsHelper.getPresetsForGameAndGen('Sonne / Mond', 7.0);
      expect(sm.any((p) => p.name.toLowerCase().contains('ultrapforte')), isFalse);

      final usum = ShinyHuntOddsHelper.getPresetsForGameAndGen('Ultra Sonne / Ultra Mond', 7.0);
      expect(usum.any((p) => p.name.toLowerCase().contains('ultrapforte')), isTrue);
    });

    test('Black / White 1 has no Shiny Charm while Black 2 / White 2 supports Shiny Charm', () {
      expect(ShinyHuntOddsHelper.gameHasShinyCharm('Schwarz / Weiß', 5.0), isFalse);
      expect(ShinyHuntOddsHelper.isShinyCharmApplicable('Schwarz / Weiß', 'Standard Wild / Soft Reset', 5.0), isFalse);

      final bw1Presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Schwarz / Weiß', 5.0);
      for (final preset in bw1Presets) {
        expect(preset.oddsWithCharm, isNull);
      }

      expect(ShinyHuntOddsHelper.gameHasShinyCharm('Schwarz 2 / Weiß 2', 5.0), isTrue);
      expect(ShinyHuntOddsHelper.isShinyCharmApplicable('Schwarz 2 / Weiß 2', 'Standard Wild / Soft Reset', 5.0), isTrue);

      final bw2Presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Schwarz 2 / Weiß 2', 5.0);
      expect(bw2Presets.first.oddsWithCharm, isNotNull);
    });
  });

  group('DexGameContext.localizedShortLabel', () {
    test('returns localized edition short labels across de, en, and fr', () {
      final bw = ShinyHuntOddsHelper.getDexGameContext('unova_regional');
      final b2w2 = ShinyHuntOddsHelper.getDexGameContext('updated_unova_regional');
      final sm = ShinyHuntOddsHelper.getDexGameContext('alola_regional');
      final usum = ShinyHuntOddsHelper.getDexGameContext('updated_alola_regional');

      LocaleSettings.setLocaleRawSync('de');
      expect(bw.localizedShortLabel, equals('S/W'));
      expect(b2w2.localizedShortLabel, equals('S2/W2'));
      expect(sm.localizedShortLabel, equals('S/M'));
      expect(usum.localizedShortLabel, equals('US/UM'));

      LocaleSettings.setLocaleRawSync('en');
      expect(bw.localizedShortLabel, equals('B/W'));
      expect(b2w2.localizedShortLabel, equals('B2/W2'));
      expect(sm.localizedShortLabel, equals('S/M'));
      expect(usum.localizedShortLabel, equals('US/UM'));

      LocaleSettings.setLocaleRawSync('fr');
      expect(bw.localizedShortLabel, equals('N/B'));
      expect(b2w2.localizedShortLabel, equals('N2/B2'));
      expect(sm.localizedShortLabel, equals('S/L'));
      expect(usum.localizedShortLabel, equals('US/UL'));
    });

    test('falls back to shortLabel for universal contexts without shortLabelKey', () {
      final hgss = ShinyHuntOddsHelper.getDexGameContext('updated_johto_regional');
      final kanto = ShinyHuntOddsHelper.getDexGameContext('kanto_regional');
      final oras = ShinyHuntOddsHelper.getDexGameContext('updated_hoenn_regional');

      LocaleSettings.setLocaleRawSync('en');
      expect(hgss.localizedShortLabel, equals('HG/SS'));
      expect(kanto.localizedShortLabel, equals('Kanto'));
      expect(oras.localizedShortLabel, equals('OR/AS'));
    });
  });
}
