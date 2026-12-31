import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/utils/shiny_hunt_odds_helper.dart';

void main() {
  group('ShinyHuntOddsHelper - Binomial & Basic Probabilities', () {
    test('rolls = 0 returns 0.0 probability and 1.0 complement', () {
      expect(ShinyHuntOddsHelper.calculateProbability(4096.0, 0), equals(0.0));
      expect(ShinyHuntOddsHelper.calculateComplementProbability(4096.0, 0), equals(1.0));
    });

    test('baseOdds <= 1.0 returns 1.0 probability', () {
      expect(ShinyHuntOddsHelper.calculateProbability(1.0, 1), equals(1.0));
      expect(ShinyHuntOddsHelper.calculateComplementProbability(1.0, 1), equals(0.0));
    });

    test('standard odds n = 4096 on baseOdds 4096 matches 1 - (1 - 1/4096)^4096 (~63.2%)', () {
      final p = ShinyHuntOddsHelper.calculateProbability(4096.0, 4096);
      final q = ShinyHuntOddsHelper.calculateComplementProbability(4096.0, 4096);
      expect(p + q, closeTo(1.0, 1e-9));
      // 1 - 1/e ≈ 0.63212
      expect(p, closeTo(0.63215, 0.001));
      expect(q, closeTo(0.36785, 0.001));
    });

    test('standard odds n = 512 on baseOdds 512 matches ~63.2%', () {
      final p = ShinyHuntOddsHelper.calculateProbability(512.0, 512);
      expect(p, closeTo(0.6323, 0.001));
    });

    test('standard odds n = 8192 on baseOdds 8192 matches ~63.2%', () {
      final p = ShinyHuntOddsHelper.calculateProbability(8192.0, 8192);
      expect(p, closeTo(0.63213, 0.001));
    });

    test('odds ratio calculation', () {
      expect(ShinyHuntOddsHelper.calculateOddsRatio(5120, 4096.0), equals(1.25));
      expect(ShinyHuntOddsHelper.calculateOddsRatio(2048, 4096.0), equals(0.5));
    });

    test('odds classification (Under Odds, At Odds, Over Odds)', () {
      expect(
        ShinyHuntOddsHelper.getClassification(4000, 4096.0),
        equals(OddsClassification.underOdds),
      );
      expect(
        ShinyHuntOddsHelper.getClassification(4096, 4096.0),
        equals(OddsClassification.atOdds),
      );
      expect(
        ShinyHuntOddsHelper.getClassification(8192, 4096.0),
        equals(OddsClassification.atOdds),
      );
      expect(
        ShinyHuntOddsHelper.getClassification(8193, 4096.0),
        equals(OddsClassification.overOdds),
      );
    });
  });

  group('ShinyHuntOddsHelper - Float Odds & Special Glitches', () {
    test('Odd Egg 14% (baseOdds = 7.142857) has 14% chance on roll 1', () {
      const oddEggOdds = 100.0 / 14.0;
      final p1 = ShinyHuntOddsHelper.calculateProbability(oddEggOdds, 1);
      expect(p1, closeTo(0.14, 0.0001));

      // After 5 eggs: 1 - (1 - 0.14)^5 = 1 - 0.86^5 ≈ 0.5295
      final p5 = ShinyHuntOddsHelper.calculateProbability(oddEggOdds, 5);
      expect(p5, closeTo(1.0 - pow(0.86, 5), 0.0001));
    });

    test('Cute Charm Glitch 21.34% (baseOdds = 4.6860356) has 21.34% chance on roll 1', () {
      const cuteCharmOdds = 100.0 / 21.34;
      final p1 = ShinyHuntOddsHelper.calculateProbability(cuteCharmOdds, 1);
      expect(p1, closeTo(0.2134, 0.0001));
    });

    test('Gen 2 Shiny Ditto 1:64 (baseOdds = 64.0) has 1/64 chance on roll 1', () {
      final p1 = ShinyHuntOddsHelper.calculateProbability(64.0, 1);
      expect(p1, closeTo(1.0 / 64.0, 0.0001));
    });
  });

  group('ShinyHuntOddsHelper - Multi-Spawns k', () {
    test('HGSS Starter Soft Reset (k=3, baseOdds=8192)', () {
      // 1 reset checks 3 starter balls
      // Probability on 1 encounter with k=3: 1 - (1 - 1/8192)^3 ≈ 3/8192 ≈ 0.000366
      const rolls = 1 * 3;
      final p = ShinyHuntOddsHelper.calculateProbability(8192.0, rolls);
      expect(p, closeTo(1.0 - pow(1.0 - 1.0 / 8192.0, 3), 1e-8));
    });

    test('Horde Battles (k=5, baseOdds=4096)', () {
      // 100 hordes = 500 encounters
      final p = ShinyHuntOddsHelper.calculateProbability(4096.0, 500);
      expect(p, closeTo(1.0 - pow(1.0 - 1.0 / 4096.0, 500), 1e-8));
    });
  });

  group('ShinyHuntOddsHelper - BDSP Charm Bug Logic', () {
    test('BDSP game detection', () {
      expect(ShinyHuntOddsHelper.isBDSP('BDSP'), isTrue);
      expect(ShinyHuntOddsHelper.isBDSP('Brilliant Diamond'), isTrue);
      expect(ShinyHuntOddsHelper.isBDSP('Strahlender Diamant'), isTrue);
      expect(ShinyHuntOddsHelper.isBDSP('Sword / Shield'), isFalse);
    });

    test('BDSP Shiny Charm is NOT applicable for Wild/Soft Reset encounters', () {
      expect(
        ShinyHuntOddsHelper.isShinyCharmApplicable('BDSP', 'Wild / Soft Reset', 4.0),
        isFalse,
      );
      expect(
        ShinyHuntOddsHelper.isShinyCharmApplicable('BDSP', 'Untergrund', 4.0),
        isFalse,
      );
    });

    test('BDSP Shiny Charm IS applicable for Masuda / Breeding', () {
      expect(
        ShinyHuntOddsHelper.isShinyCharmApplicable('BDSP', 'Masuda-Methode (Zucht)', 4.0),
        isTrue,
      );
      expect(
        ShinyHuntOddsHelper.isShinyCharmApplicable('BDSP', 'Breeding', 4.0),
        isTrue,
      );
    });

    test('BDSP warning note is generated when Charm is active on non-Masuda', () {
      final note = ShinyHuntOddsHelper.getSpecialNote(
        game: 'Strahlender Diamant',
        method: 'Wild',
        generation: 4.0,
        hasShinyCharm: true,
      );
      expect(note, isNotNull);
      expect(note, contains('Spielfehler'));

      final noteMasuda = ShinyHuntOddsHelper.getSpecialNote(
        game: 'Strahlender Diamant',
        method: 'Masuda',
        generation: 4.0,
        hasShinyCharm: true,
      );
      expect(noteMasuda, isNull);
    });

    test('Pre-Gen 5 never applies Shiny Charm', () {
      expect(
        ShinyHuntOddsHelper.isShinyCharmApplicable('HeartGold', 'Masuda', 4.0),
        isFalse,
      );
    });
  });

  group('ShinyHuntOddsHelper - Dynamic Chain Probabilities', () {
    test('Radar chain odds scale up to 1/200 at step 40', () {
      final step1 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Poké-Radar',
        step: 1,
        hasShinyCharm: false,
        generation: 4.0,
      );
      final step40 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Poké-Radar',
        step: 40,
        hasShinyCharm: false,
        generation: 4.0,
      );
      expect(step1, greaterThan(step40));
      expect(step40, equals(200.0));
    });

    test('Chain fishing increases odds per streak up to 20', () {
      final step1 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Chain Fishing',
        step: 1,
        hasShinyCharm: false,
      );
      final step20 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Chain Fishing',
        step: 20,
        hasShinyCharm: false,
      );
      expect(step1, equals(4096.0 / 3.0));
      expect(step20, equals(4096.0 / 41.0)); // ~99.9
    });

    test('calculateDynamicChainProbability accumulates compounding chances monotonically', () {
      final prob10 = ShinyHuntOddsHelper.calculateDynamicChainProbability(
        method: 'Chain Fishing',
        currentChain: 10,
        spawnsPerEncounter: 1,
        hasShinyCharm: false,
      );
      final prob20 = ShinyHuntOddsHelper.calculateDynamicChainProbability(
        method: 'Chain Fishing',
        currentChain: 20,
        spawnsPerEncounter: 1,
        hasShinyCharm: false,
      );
      expect(prob20, greaterThan(prob10));
      expect(prob10, greaterThan(0.0));
    });
  });

  group('ShinyHuntOddsHelper - Dex Game & Gen Detection (Smart Defaults)', () {
    test('Regionaldex detections map correctly', () {
      final paldea = ShinyHuntOddsHelper.detectGameAndGenForDex('paldea_regional');
      expect(paldea.game, equals('Karmesin / Purpur'));
      expect(paldea.generation, equals(9.0));

      final hgss = ShinyHuntOddsHelper.detectGameAndGenForDex('updated_johto_regional');
      expect(hgss.game, equals('HeartGold / SoulSilver'));
      expect(hgss.generation, equals(4.0));

      final hisui = ShinyHuntOddsHelper.detectGameAndGenForDex('hisui_regional');
      expect(hisui.game, equals('Legenden: Arceus'));
      expect(hisui.generation, equals(8.5));

      final za = ShinyHuntOddsHelper.detectGameAndGenForDex('lumiose_regional');
      expect(za.game, equals('Legenden: Z-A'));
      expect(za.generation, equals(9.5));
    });
  });

  group('ShinyHuntOddsHelper - isChainMethod & calculateEffectiveProbability', () {
    test('isChainMethod correctly identifies chain methods', () {
      expect(ShinyHuntOddsHelper.isChainMethod('Poké-Radar'), isTrue);
      expect(ShinyHuntOddsHelper.isChainMethod('Chain Fishing'), isTrue);
      expect(ShinyHuntOddsHelper.isChainMethod('Catch Combo'), isTrue);
      expect(ShinyHuntOddsHelper.isChainMethod('S.O.S. Calling'), isTrue);
      expect(ShinyHuntOddsHelper.isChainMethod('Standard Wild'), isFalse);
      expect(ShinyHuntOddsHelper.isChainMethod('Soft Reset'), isFalse);
      expect(ShinyHuntOddsHelper.isChainMethod('Masuda-Methode'), isFalse);
    });

    test('calculateEffectiveProbability uses dynamic chain compounding for unprepared chain hunts', () {
      final now = DateTime.now();
      final chainHunt = ShinyHunt(
        id: 'chain-1',
        title: 'Chain Fishing Feebas',
        pokemonId: 349,
        pokemonName: 'Barschwa',
        game: 'Omega Rubin / Alpha Saphir',
        generation: 6.0,
        method: 'Chain Fishing',
        baseOdds: 4096.0, // > 1500.0 triggers dynamic chain calculation
        currentEncounters: 20,
        createdAt: now,
        updatedAt: now,
      );

      final effProb = ShinyHuntOddsHelper.calculateEffectiveProbability(chainHunt);
      final dynamicProb = ShinyHuntOddsHelper.calculateDynamicChainProbability(
        method: 'Chain Fishing',
        currentChain: 20,
        spawnsPerEncounter: 1,
        hasShinyCharm: false,
      );

      expect(effProb, equals(dynamicProb));
      expect(effProb, greaterThan(0.0));

      final complement = ShinyHuntOddsHelper.calculateEffectiveComplementProbability(chainHunt);
      expect(complement, closeTo(1.0 - effProb, 1e-9));
    });

    test('calculateEffectiveProbability uses baseOdds when chain is prepared', () {
      final now = DateTime.now();
      final preparedChainHunt = ShinyHunt(
        id: 'chain-prep-1',
        title: 'Radar Hunt Prepared',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'Diamant / Perl',
        generation: 4.0,
        method: 'Poké-Radar',
        baseOdds: 200.0,
        isChainPrepared: true,
        currentEncounters: 100,
        createdAt: now,
        updatedAt: now,
      );

      final effProb = ShinyHuntOddsHelper.calculateEffectiveProbability(preparedChainHunt);
      final expectedBinomial = ShinyHuntOddsHelper.calculateProbability(200.0, 100);

      expect(effProb, equals(expectedBinomial));
    });

    test('calculateEffectiveProbability uses dynamic chain for ALL built-in chain presets when isChainPrepared is false (even baseOdds <= 1500)', () {
      final now = DateTime.utc(2026, 12, 31);
      final cases = <({String method, String game, double gen, double baseOdds, int chain})>[
        (method: 'Poké-Radar (Kette 40+)', game: 'Diamant / Perl / Platin', gen: 4.0, baseOdds: 200.0, chain: 15),
        (method: 'Kettensurfen / Chain Fishing', game: 'X / Y', gen: 6.0, baseOdds: 100.0, chain: 10),
        (method: 'SOS-Chains (Kette 31+)', game: 'Sonne / Mond', gen: 7.0, baseOdds: 1024.0, chain: 20),
        (method: 'Fangserie 31+ (mit Lockduft)', game: "Let's Go, Pikachu! / Evoli!", gen: 7.5, baseOdds: 4096.0 / 13.0, chain: 15),
        (method: 'DexNav (ORAS)', game: 'Omega Rubin / Alpha Saphir', gen: 6.0, baseOdds: 173.0, chain: 25),
        (method: 'Massenausbruch 60+', game: 'Karmesin / Purpur', gen: 9.0, baseOdds: 1365.33, chain: 35),
      ];

      for (final c in cases) {
        final hunt = ShinyHunt(
          id: 'dyn-${c.method}',
          title: c.method,
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: c.game,
          generation: c.gen,
          method: c.method,
          baseOdds: c.baseOdds,
          isChainPrepared: false,
          currentEncounters: c.chain,
          createdAt: now,
          updatedAt: now,
        );

        final effProb = ShinyHuntOddsHelper.calculateEffectiveProbability(hunt);
        final dynamicProb = ShinyHuntOddsHelper.calculateDynamicChainProbability(
          method: c.method,
          currentChain: c.chain,
          spawnsPerEncounter: 1,
          hasShinyCharm: false,
          game: c.game,
          generation: c.gen,
        );
        expect(
          effProb,
          equals(dynamicProb),
          reason: 'Expected dynamic chain odds for ${c.method} when isChainPrepared is false',
        );
        expect(
          effProb,
          isNot(closeTo(ShinyHuntOddsHelper.calculateProbability(c.baseOdds, c.chain), 1e-6)),
          reason: 'Should not use flat max-chain odds for ${c.method} when unprepared',
        );
      }
    });

    test('isChainMethod excludes PLA Outbreak and SV Sandwich combo', () {
      expect(
        ShinyHuntOddsHelper.isChainMethod(
          'Massenausbruch (Outbreak)',
          generation: 8.5,
          game: 'Legenden: Arceus',
        ),
        isFalse,
      );
      expect(
        ShinyHuntOddsHelper.isChainMethod(
          'Ausbruch 60+ & Sandwich Lv 3 & Pin',
          generation: 9.0,
          game: 'Karmesin / Purpur',
        ),
        isFalse,
      );
      expect(
        ShinyHuntOddsHelper.isChainMethod(
          'Massenausbruch 60+',
          generation: 9.0,
          game: 'Karmesin / Purpur',
        ),
        isTrue,
      );
    });

    test('calculateEffectiveProbability uses standard binomial for non-chain hunts', () {
      final now = DateTime.now();
      final wildHunt = ShinyHunt(
        id: 'wild-1',
        title: 'Wild Mewtwo',
        pokemonId: 150,
        pokemonName: 'Mewtu',
        game: 'Feuerrot',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        currentEncounters: 8192,
        createdAt: now,
        updatedAt: now,
      );

      final effProb = ShinyHuntOddsHelper.calculateEffectiveProbability(wildHunt);
      expect(effProb, closeTo(0.632, 0.001));
    });
  });

  group('ShinyHuntOddsHelper - Gen 1 Presets', () {
    test('getPresetsForGameAndGen includes Pokémon-Turm / Silph Scope for Gen 1', () {
      final presets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Rot / Blau / Gelb', 1.0);
      expect(presets.any((p) => p.name == 'Pokémon-Turm / Silph Scope'), isTrue);
      final silphPreset = presets.firstWhere((p) => p.name == 'Pokémon-Turm / Silph Scope');
      expect(silphPreset.defaultBaseOdds, equals(8192.0));
      expect(silphPreset.description, contains('Silph Scope'));
    });
  });

  group('ShinyHuntOddsHelper - Dual Target Odds (Gender & Forms)', () {
    test('Torchic female at 1/8192 computes combined target odds 1/65536 and dual probabilities', () {
      final now = DateTime.utc(2026, 12, 28);
      final hunt = ShinyHunt(
        id: 'torchic-f',
        title: 'Torchic Female',
        pokemonId: 255,
        pokemonName: 'Torchic',
        game: 'Rubin / Saphir / Smaragd',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        currentEncounters: 8192,
        targetGender: 'female',
        createdAt: now,
        updatedAt: now,
      );

      final targetOdds = ShinyHuntOddsHelper.calculateTargetOdds(hunt, genderRate: 1);
      expect(targetOdds, closeTo(65536.0, 1e-6));

      final generalProb = ShinyHuntOddsHelper.calculateEffectiveProbability(hunt);
      final targetProb = ShinyHuntOddsHelper.calculateEffectiveTargetProbability(hunt, genderRate: 1);
      final targetComp = ShinyHuntOddsHelper.calculateEffectiveTargetComplementProbability(hunt, genderRate: 1);

      expect(generalProb, closeTo(1.0 - pow(1.0 - 1.0 / 8192.0, 8192), 1e-6));
      expect(targetProb, closeTo(1.0 - pow(1.0 - 1.0 / 65536.0, 8192), 1e-6));
      expect(targetProb, lessThan(generalProb));
      expect(targetProb + targetComp, closeTo(1.0, 1e-9));
    });

    test('dynamic chain method scales each step probability by targetFactor', () {
      final now = DateTime.utc(2026, 12, 28);
      final hunt = ShinyHunt(
        id: 'sos-f',
        title: 'Salandit SOS Female',
        pokemonId: 757,
        pokemonName: 'Salandit',
        game: 'Ultra Sonne / Ultra Mond',
        generation: 7.0,
        method: 'SOS-Chain',
        baseOdds: 4096.0,
        currentEncounters: 35,
        targetGender: 'female',
        createdAt: now,
        updatedAt: now,
      );

      final generalProb = ShinyHuntOddsHelper.calculateEffectiveProbability(hunt);
      final targetProb = ShinyHuntOddsHelper.calculateEffectiveTargetProbability(hunt, genderRate: 1);
      expect(targetProb, greaterThan(0.0));
      expect(targetProb, lessThan(generalProb));
      expect(targetProb, lessThan(generalProb * 0.2));
    });
  });

  group('ShinyHuntOddsHelper - Issue #134 Corrected Formulas, Presets & Phione', () {
    test('SV Mass Outbreak bonus starts at step 30 (not 20) and ignores PLA outbreaks', () {
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch 60+',
          step: 20,
          hasShinyCharm: false,
          game: 'Karmesin / Purpur',
          generation: 9.0,
        ),
        equals(4096.0),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch 60+',
          step: 20,
          hasShinyCharm: true,
          game: 'Karmesin / Purpur',
          generation: 9.0,
        ),
        closeTo(4096.0 / 3.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch 60+',
          step: 30,
          hasShinyCharm: false,
          game: 'Karmesin / Purpur',
          generation: 9.0,
        ),
        closeTo(4096.0 / 2.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch 60+',
          step: 30,
          hasShinyCharm: true,
          game: 'Karmesin / Purpur',
          generation: 9.0,
        ),
        closeTo(4096.0 / 4.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch 60+',
          step: 60,
          hasShinyCharm: false,
          game: 'Karmesin / Purpur',
          generation: 9.0,
        ),
        closeTo(4096.0 / 3.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch 60+',
          step: 60,
          hasShinyCharm: true,
          game: 'Karmesin / Purpur',
          generation: 9.0,
        ),
        closeTo(4096.0 / 5.0, 1e-6),
      );
      // PLA outbreak must not fall into SV outbreak scaling
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Massenausbruch (Outbreak)',
          step: 60,
          hasShinyCharm: false,
          game: 'Legenden: Arceus',
          generation: 8.5,
        ),
        equals(4096.0),
      );
    });

    test('Let\'s Go Catch Combo applies Shiny Charm across all tiers', () {
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+',
          step: 15,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(1024.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+',
          step: 15,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 6.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+',
          step: 25,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(512.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+',
          step: 25,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 10.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+',
          step: 31,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(4096.0 / 12.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+',
          step: 31,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 14.0, 1e-6),
      );
      // With lure (+1 roll across all tiers)
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 5,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(4096.0 / 2.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 5,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 4.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 15,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(4096.0 / 5.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 15,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 7.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 25,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(4096.0 / 9.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 25,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 11.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 31,
          hasShinyCharm: false,
          generation: 7.5,
        ),
        closeTo(4096.0 / 13.0, 1e-6),
      );
      expect(
        ShinyHuntOddsHelper.getStepOddsForChainMethod(
          method: 'Fangserie 31+ (mit Lockduft)',
          step: 31,
          hasShinyCharm: true,
          generation: 7.5,
        ),
        closeTo(4096.0 / 15.0, 1e-6),
      );

      final letsGoPresets = ShinyHuntOddsHelper.getPresetsForGameAndGen(
        "Let's Go, Pikachu! / Evoli!",
        7.5,
      );
      final comboPreset = letsGoPresets.firstWhere(
        (p) => p.name == 'Fangserie 31+ (mit Lockduft)',
      );
      expect(comboPreset.defaultBaseOdds, closeTo(4096.0 / 13.0, 1e-6));
      expect(comboPreset.oddsWithCharm, closeTo(4096.0 / 15.0, 1e-6));
    });

    test('BDSP Poké-Radar scales 4096 -> 99 while Gen 4 DPPt scales 8192 -> 200', () {
      final bdspStep0 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Poké-Radar (Kette 40+)',
        step: 0,
        hasShinyCharm: false,
        game: 'Strahlender Diamant / Leuchtende Perle',
        generation: 4.0,
      );
      final bdspStep40 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Poké-Radar (Kette 40+)',
        step: 40,
        hasShinyCharm: false,
        game: 'Strahlender Diamant / Leuchtende Perle',
        generation: 4.0,
      );
      expect(bdspStep0, equals(4096.0));
      expect(bdspStep40, equals(99.0));

      final dpptStep0 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Poké-Radar (Kette 40+)',
        step: 0,
        hasShinyCharm: false,
        game: 'Diamant / Perl / Platin',
        generation: 4.0,
      );
      final dpptStep40 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'Poké-Radar (Kette 40+)',
        step: 40,
        hasShinyCharm: false,
        game: 'Diamant / Perl / Platin',
        generation: 4.0,
      );
      expect(dpptStep0, equals(8192.0));
      expect(dpptStep40, equals(200.0));

      final bdspPresets = ShinyHuntOddsHelper.getPresetsForGameAndGen(
        'Strahlender Diamant / Leuchtende Perle',
        4.0,
      );
      final bdspRadar = bdspPresets.firstWhere((p) => p.name.contains('Radar'));
      expect(bdspRadar.defaultBaseOdds, equals(99.0));
      expect(bdspRadar.oddsWithCharm, equals(99.0));
    });

    test('ORAS DexNav dynamic chain odds decrease monotonically and improve with charm', () {
      final s1 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'DexNav (ORAS)',
        step: 1,
        hasShinyCharm: false,
        game: 'Omega Rubin / Alpha Saphir',
        generation: 6.0,
      );
      final s50 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'DexNav (ORAS)',
        step: 50,
        hasShinyCharm: false,
        game: 'Omega Rubin / Alpha Saphir',
        generation: 6.0,
      );
      final s100 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'DexNav (ORAS)',
        step: 100,
        hasShinyCharm: false,
        game: 'Omega Rubin / Alpha Saphir',
        generation: 6.0,
      );
      final s200 = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'DexNav (ORAS)',
        step: 200,
        hasShinyCharm: false,
        game: 'Omega Rubin / Alpha Saphir',
        generation: 6.0,
      );
      final s200Charm = ShinyHuntOddsHelper.getStepOddsForChainMethod(
        method: 'DexNav (ORAS)',
        step: 200,
        hasShinyCharm: true,
        game: 'Omega Rubin / Alpha Saphir',
        generation: 6.0,
      );
      expect(s1, lessThan(4096.0));
      expect(s50, lessThan(s1));
      expect(s100, lessThan(s50));
      expect(s200, lessThan(s1));
      expect(s200Charm, lessThan(s200));
    });

    test('PLA Wild, SwSh KO, and XY Friend Safari presets use accurate odds', () {
      final plaPresets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Legenden: Arceus', 8.5);
      final plaWild = plaPresets.firstWhere((p) => p.name == 'Standard Wild');
      expect(plaWild.oddsWithCharm, closeTo(819.2, 0.01));

      final swshPresets = ShinyHuntOddsHelper.getPresetsForGameAndGen('Schwert / Schild', 8.0);
      final swshKo = swshPresets.firstWhere((p) => p.name.contains('KO-Methode'));
      expect(swshKo.defaultBaseOdds, closeTo(4096.0 / 7.0, 0.01));
      expect(swshKo.oddsWithCharm, closeTo(4096.0 / 9.0, 0.01));

      final xyPresets = ShinyHuntOddsHelper.getPresetsForGameAndGen('X / Y', 6.0);
      final friendSafari = xyPresets.firstWhere((p) => p.name.contains('Kontaktsafari'));
      expect(friendSafari.defaultBaseOdds, closeTo(4096.0 / 5.0, 0.01));
      expect(friendSafari.oddsWithCharm, closeTo(4096.0 / 7.0, 0.01));
    });

    test('isBreedablePokemon allows Phione (#489) only and blocks Manaphy (#490) and Mewtwo (#150)', () {
      Pokemon makeMon(int id, String name, List<String> eggGroups) => Pokemon(
            id: id,
            nameDe: name,
            nameEn: name,
            hasGenderDifferences: false,
            genderRate: -1,
            captureRate: 30,
            evolutionChainId: id,
            eggGroups: eggGroups,
            weight: 3.1,
            speed: 80,
            forms: const [],
          );

      final phione = makeMon(489, 'Phione', const ['water1', 'fairy']);
      final manaphy = makeMon(490, 'Manaphy', const ['water1', 'fairy']);

      expect(ShinyHuntOddsHelper.isBreedablePokemon(null, 489), isTrue);
      expect(ShinyHuntOddsHelper.isBreedablePokemon(phione, 489), isTrue);
      expect(ShinyHuntOddsHelper.isBreedablePokemon(null, 490), isFalse);
      expect(ShinyHuntOddsHelper.isBreedablePokemon(manaphy, 490), isFalse);
      expect(ShinyHuntOddsHelper.isBreedablePokemon(null, 150), isFalse);
    });
  });
}
