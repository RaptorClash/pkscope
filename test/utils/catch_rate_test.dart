import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/utils/catch_rate/models.dart';
import 'package:pkscope/utils/catch_rate/strategy_base.dart';

void main() {
  group('Catch Rate Calculator - Ausf hrliche Tests', () {
    final bulbasaur = Pokemon(
      id: 1,
      nameDe: 'Bisasam',
      nameEn: 'Bulbasaur',
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: ['Monster', 'Grass'],
      weight: 6.9,
      speed: 45,
      forms: [],
    );

    final snorlax = Pokemon(
      id: 143,
      nameDe: 'Relaxo',
      nameEn: 'Snorlax',
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 25,
      evolutionChainId: 1,
      eggGroups: ['Monster'],
      weight: 460.0,
      speed: 30,
      forms: [],
    );

    CatchRateParams buildParams(
      Pokemon poke, {
      PokemonForm? selectedForm,
      required String ballId,
      int turnCount = 1,
      int statusType = 0,
      double hpPercent = 100.0,
      bool isNightOrCave = false,
      bool isSurfingOrDiving = false,
      int ownLevel = 50,
      int enemyLevel = 50,
      bool isLoveConditionMet = false,
      double powerBonus = 1.0,
      bool isMaxRaid = false,
      bool isGuest = false,
      bool isGigantamax = false,
      bool isTargetShiny = false,
      bool isUnnoticed = false,
      bool isBackstrike = false,
      int plushLevel = 0,
      int donutPenalty = 0,
      int missingBadges = 0,
      int zaRank = 10,
    }) {
      return CatchRateParams(
        pokemon: poke,
        selectedForm: selectedForm,
        ballId: ballId,
        hpPercent: hpPercent,
        statusType: statusType,
        turnCount: turnCount,
        enemyLevel: enemyLevel,
        ownLevel: ownLevel,
        isFishing: false,
        isSurfingOrDiving: isSurfingOrDiving,
        isNightOrCave: isNightOrCave,
        isLoveConditionMet: isLoveConditionMet,
        isAlreadyCaught: false,
        isDarkGrass: false,
        hisuiCatchStatus: 0,
        isFlying: false,
        powerBonus: powerBonus,
        dexMultiplier: 1.0,
        hasCatchingCharm: false,
        isMaxRaid: isMaxRaid,
        isGigantamax: isGigantamax,
        isGuest: isGuest,
        isTargetShiny: isTargetShiny,
        isUnnoticed: isUnnoticed,
        isBackstrike: isBackstrike,
        plushLevel: plushLevel,
        donutPenalty: donutPenalty,
        missingBadges: missingBadges,
        zaRank: zaRank,
      );
    }

    group('Gen 1 Mechaniken', () {
      final strategy = CatchRateStrategyFactory.getStrategy(1.0);

      test('Meisterball f ngt immer', () {
        final result = strategy.calculate(
          buildParams(bulbasaur, ballId: 'master'),
        );
        expect(result.catchChance, equals(100.0));
      });

      test('Statusprobleme erh hen die Fangchance', () {
        final healthy = strategy.calculate(
          buildParams(bulbasaur, ballId: 'poke', statusType: 0),
        );
        final asleep = strategy.calculate(
          buildParams(bulbasaur, ballId: 'poke', statusType: 2),
        );
        expect(asleep.catchChance > healthy.catchChance, isTrue);
      });
    });

    group('Gen 2 Mechaniken (Schwerball & Levelball)', () {
      final strategy = CatchRateStrategyFactory.getStrategy(2.0);

      test(
        'Schwerball gibt Malus bei leichten und Bonus bei schweren Pok mon',
        () {
          final resultLight = strategy.calculate(
            buildParams(bulbasaur, ballId: 'heavy'),
          );
          final resultHeavy = strategy.calculate(
            buildParams(snorlax, ballId: 'heavy'),
          );
          expect(resultLight.baseRate, equals(25));
          expect(resultHeavy.baseRate, equals(65));
        },
      );

      test('Levelball skaliert mit dem Level-Unterschied', () {
        final equalLvl = strategy.calculate(
          buildParams(bulbasaur, ballId: 'level', ownLevel: 50, enemyLevel: 50),
        );
        expect(equalLvl.bonus, equals(1.0));

        final higherLvl = strategy.calculate(
          buildParams(bulbasaur, ballId: 'level', ownLevel: 50, enemyLevel: 30),
        );
        expect(higherLvl.bonus, equals(2.0));

        final doubleLvl = strategy.calculate(
          buildParams(bulbasaur, ballId: 'level', ownLevel: 50, enemyLevel: 20),
        );
        expect(doubleLvl.bonus, equals(4.0));

        final quadLvl = strategy.calculate(
          buildParams(
            bulbasaur,
            ballId: 'level',
            ownLevel: 100,
            enemyLevel: 20,
          ),
        );
        expect(quadLvl.bonus, equals(8.0));
      });
    });

    group('Moderne Mechaniken (Gen 5 bis 9)', () {
      final strategyGen5 = CatchRateStrategyFactory.getStrategy(5.0);
      final strategyGen9 = CatchRateStrategyFactory.getStrategy(9.0);

      test('Flottball Bonus verf llt nach Runde 1', () {
        expect(
          strategyGen9
              .calculate(buildParams(bulbasaur, ballId: 'quick', turnCount: 1))
              .bonus,
          equals(5.0),
        );
        expect(
          strategyGen9
              .calculate(buildParams(bulbasaur, ballId: 'quick', turnCount: 2))
              .bonus,
          equals(1.0),
        );
      });

      test('Timerball skaliert bis zum Cap', () {
        final t1 = strategyGen5
            .calculate(buildParams(bulbasaur, ballId: 'timer', turnCount: 1))
            .bonus;
        final t10 = strategyGen5
            .calculate(buildParams(bulbasaur, ballId: 'timer', turnCount: 10))
            .bonus;
        final t30 = strategyGen5
            .calculate(buildParams(bulbasaur, ballId: 'timer', turnCount: 30))
            .bonus;

        expect(t10 > t1, isTrue);
        expect(t30, equals(4.0));
      });

      test('Wenig KP resultiert in h herer Fangchance', () {
        final fullHp = strategyGen9.calculate(
          buildParams(bulbasaur, ballId: 'poke', hpPercent: 100.0),
        );
        final lowHp = strategyGen9.calculate(
          buildParams(bulbasaur, ballId: 'poke', hpPercent: 1.0),
        );

        expect(lowHp.catchChance > fullHp.catchChance, isTrue);
      });
    });

    group('Spezial-Editionen (Arceus & Z-A)', () {
      final strategyArceus = CatchRateStrategyFactory.getStrategy(8.5);
      final strategyZA = CatchRateStrategyFactory.getStrategy(9.5);

      test('Originball hat 100%', () {
        final result = strategyArceus.calculate(
          buildParams(bulbasaur, ballId: 'origin'),
        );
        expect(result.catchChance, equals(100.0));
      });

      test('Federball bekommt Bonus bei fliegenden Zielen', () {
        final paramsFlying = CatchRateParams(
          pokemon: bulbasaur,
          ballId: 'feather',
          hpPercent: 100,
          statusType: 0,
          turnCount: 1,
          enemyLevel: 50,
          ownLevel: 50,
          isFishing: false,
          isSurfingOrDiving: false,
          isNightOrCave: false,
          isLoveConditionMet: false,
          isAlreadyCaught: false,
          isDarkGrass: false,
          hisuiCatchStatus: 0,
          powerBonus: 1.0,
          dexMultiplier: 1.0,
          hasCatchingCharm: false,
          isFlying: true,
        );
        final result = strategyArceus.calculate(paramsFlying);
        expect(result.bonus, equals(1.25));
      });

      test('Z-A (Gen 9.5) - Shiny Ziel und Unbemerkt geben Boni', () {
        final normalResult = strategyZA.calculate(
          buildParams(bulbasaur, ballId: 'poke'),
        );
        final boostedResult = strategyZA.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            isTargetShiny: true,
            isUnnoticed: true,
          ),
        );
        expect(boostedResult.catchChance > normalResult.catchChance, isTrue);
      });

      test('Z-A (Gen 9.5) - Donut-Malus verringert Fangchance', () {
        final normalResult = strategyZA.calculate(
          buildParams(bulbasaur, ballId: 'poke'),
        );
        final penaltyResult = strategyZA.calculate(
          buildParams(bulbasaur, ballId: 'poke', donutPenalty: 2),
        );
        expect(penaltyResult.catchChance < normalResult.catchChance, isTrue);
      });
    });

    group('Aktive Form-Typen (Netzball)', () {
      final kantoTaurosForm = PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: 128,
        types: ['normal'],
        exclusiveRegions: [],
      );
      final paldeaAquaTaurosForm = PokemonForm(
        name: 'paldea-aqua-breed',
        formType: 'regional',
        minGen: 9,
        imageId: 10252,
        types: ['fighting', 'water'],
        exclusiveRegions: [],
      );
      final tauros = Pokemon(
        id: 128,
        nameDe: 'Tauros',
        nameEn: 'Tauros',
        hasGenderDifferences: false,
        genderRate: 0,
        captureRate: 45,
        evolutionChainId: 63,
        eggGroups: ['ground'],
        weight: 88.4,
        speed: 110,
        forms: [kantoTaurosForm, paldeaAquaTaurosForm],
      );

      test('Gen 9 Netzball nutzt activeTypes der gewählten Form', () {
        final strategyGen9 = CatchRateStrategyFactory.getStrategy(9.0);
        final aquaResult = strategyGen9.calculate(
          buildParams(tauros, selectedForm: paldeaAquaTaurosForm, ballId: 'net'),
        );
        final normalResult = strategyGen9.calculate(
          buildParams(tauros, selectedForm: kantoTaurosForm, ballId: 'net'),
        );
        final fallbackResult = strategyGen9.calculate(
          buildParams(tauros, selectedForm: null, ballId: 'net'),
        );

        expect(aquaResult.bonus, equals(3.5));
        expect(normalResult.bonus, equals(1.0));
        expect(fallbackResult.bonus, equals(1.0));
      });

      test('Gen 6 Netzball nutzt 3.0x für ausgewählte Wasser-Form', () {
        final strategyGen6 = CatchRateStrategyFactory.getStrategy(6.0);
        final aquaResult = strategyGen6.calculate(
          buildParams(tauros, selectedForm: paldeaAquaTaurosForm, ballId: 'net'),
        );
        expect(aquaResult.bonus, equals(3.0));
      });

      test('Gen 9.5 (Legends Z-A) Netzball nutzt activeTypes der gewählten Form', () {
        final strategyZA = CatchRateStrategyFactory.getStrategy(9.5);
        final aquaResult = strategyZA.calculate(
          buildParams(tauros, selectedForm: paldeaAquaTaurosForm, ballId: 'net'),
        );
        final normalResult = strategyZA.calculate(
          buildParams(tauros, selectedForm: kantoTaurosForm, ballId: 'net'),
        );

        expect(aquaResult.bonus, equals(3.5));
        expect(normalResult.bonus, equals(1.0));
      });
    });

    group('Issue #133 Regression & Grenzwert-Tests', () {
      final caterpie = Pokemon(
        id: 10,
        nameDe: 'Raupy',
        nameEn: 'Caterpie',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 255,
        evolutionChainId: 4,
        eggGroups: ['Bug'],
        weight: 2.9,
        speed: 45,
        forms: [],
      );

      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['Field', 'Fairy'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );

      test('Gen 9.5 (Z-A): kein NaN% bei baseChance + CatchingPower > 100%', () {
        final strategyZA = CatchRateStrategyFactory.getStrategy(9.5);

        // Fall 1: aCapped < 255 (pikachu, 1% HP, poke ball: a ≈ 188.7), aber c ≈ 90.8% + powerVal = 30 -> e > 100%
        final baseNoPower = strategyZA.calculate(
          buildParams(
            pikachu,
            ballId: 'poke',
            hpPercent: 1.0,
            powerBonus: 1.0,
          ),
        );
        expect(baseNoPower.catchChance, greaterThan(70.0));
        expect(baseNoPower.catchChance, lessThan(100.0));

        final withPower = strategyZA.calculate(
          buildParams(
            pikachu,
            ballId: 'poke',
            hpPercent: 1.0,
            powerBonus: 2.0,
          ),
        );
        expect(withPower.catchChance.isNaN, isFalse);
        expect(withPower.catchChance, equals(100.0));

        // Fall 2: captureRate 255 + ultra + shiny + unnoticed + powerBonus 2.0
        final guaranteedWithPower = strategyZA.calculate(
          buildParams(
            caterpie,
            ballId: 'ultra',
            hpPercent: 1.0,
            isTargetShiny: true,
            isUnnoticed: true,
            powerBonus: 2.0,
          ),
        );
        expect(guaranteedWithPower.catchChance.isNaN, isFalse);
        expect(guaranteedWithPower.catchChance, equals(100.0));

        // Fall 3: bulbasaur low HP + ultra + powerBonus 2.0
        final bulbaPower = strategyZA.calculate(
          buildParams(
            bulbasaur,
            ballId: 'ultra',
            hpPercent: 1.0,
            isTargetShiny: true,
            isUnnoticed: true,
            powerBonus: 2.0,
          ),
        );
        expect(bulbaPower.catchChance.isNaN, isFalse);
        expect(bulbaPower.catchChance, equals(100.0));
      });

      test('Gen 9.5 (Z-A): alle aktiv genutzten show*-Flags sind aktiviert', () {
        final strategyZA = CatchRateStrategyFactory.getStrategy(9.5);
        expect(strategyZA.showPlushLevel, isTrue);
        expect(strategyZA.showTurnCount, isTrue);
        expect(strategyZA.showOwnLevel, isTrue);
        expect(strategyZA.showLoveCondition, isTrue);
        expect(strategyZA.showSurfing, isTrue);
        expect(strategyZA.showNightEncounter, isTrue);
      });

      test('Gen 9.5 (Z-A): plushLevel erhöht die Fangchance monoton', () {
        final strategyZA = CatchRateStrategyFactory.getStrategy(9.5);
        final p0 = strategyZA
            .calculate(buildParams(bulbasaur, ballId: 'poke', plushLevel: 0))
            .catchChance;
        final p1 = strategyZA
            .calculate(buildParams(bulbasaur, ballId: 'poke', plushLevel: 1))
            .catchChance;
        final p2 = strategyZA
            .calculate(buildParams(bulbasaur, ballId: 'poke', plushLevel: 2))
            .catchChance;
        final p3 = strategyZA
            .calculate(buildParams(bulbasaur, ballId: 'poke', plushLevel: 3))
            .catchChance;

        expect(p1, greaterThan(p0));
        expect(p2, greaterThan(p1));
        expect(p3, greaterThan(p2));
      });

      test('Gen 8: keine Strafe bei missingBadges == 0 und nur 1x bei missingBadges > 0', () {
        final strategyGen8 = CatchRateStrategyFactory.getStrategy(8.0);

        final equalNoBadge = strategyGen8.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 50,
            enemyLevel: 50,
            missingBadges: 0,
          ),
        );
        final lowerNoBadge = strategyGen8.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 40,
            enemyLevel: 50,
            missingBadges: 0,
          ),
        );
        expect(lowerNoBadge.catchChance, equals(equalNoBadge.catchChance));

        final lowerOneMissing = strategyGen8.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 40,
            enemyLevel: 50,
            missingBadges: 1,
          ),
        );
        final equalOneMissing = strategyGen8.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 50,
            enemyLevel: 50,
            missingBadges: 1,
          ),
        );
        expect(lowerOneMissing.catchChance, lessThan(equalOneMissing.catchChance));

        // Prüfe exakt 1x (410/4096) Multiplikation auf x (mit dexMultiplier=1.0, status=0, hp=100)
        // x_base = ((300 - 200) * 45) / 300 = 15.0; x_single = 15.0 * (410 / 4096)
        // Wenn doppelt bestraft würde, wäre die Fangchance deutlich kleiner.
        const xSingle = 15.0 * (410.0 / 4096.0);
        const xDouble = xSingle * (410.0 / 4096.0);

        // Exakte Gen-8-Formel ohne Catching Charm:
        double expectedChanceForX(double x) {
          final y = 1048560.0 / sqrt(sqrt(16711680.0 / x));
          final pShake = y / 65536.0;
          final pCrit = (x / 6.0) / 256.0;
          return (pCrit * pShake + (1 - pCrit) * pow(pShake, 4)) * 100.0;
        }

        final chanceSingle = expectedChanceForX(xSingle);
        final chanceDouble = expectedChanceForX(xDouble);

        expect(lowerOneMissing.catchChance, closeTo(chanceSingle, 1e-6));
        expect(lowerOneMissing.catchChance, greaterThan(chanceDouble));
      });

      test('Gen 9: keine 410/4096-Strafe bei ownLevel < enemyLevel, nur 0.8^missingBadges', () {
        final strategyGen9 = CatchRateStrategyFactory.getStrategy(9.0);

        final equalNoBadge = strategyGen9.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 50,
            enemyLevel: 50,
            missingBadges: 0,
          ),
        );
        final lowerNoBadge = strategyGen9.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 40,
            enemyLevel: 50,
            missingBadges: 0,
          ),
        );
        expect(lowerNoBadge.catchChance, equals(equalNoBadge.catchChance));

        final equalTwoMissing = strategyGen9.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 50,
            enemyLevel: 50,
            missingBadges: 2,
          ),
        );
        final lowerTwoMissing = strategyGen9.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            ownLevel: 40,
            enemyLevel: 50,
            missingBadges: 2,
          ),
        );
        expect(lowerTwoMissing.catchChance, equals(equalTwoMissing.catchChance));
        expect(lowerTwoMissing.catchChance, lessThan(equalNoBadge.catchChance));
      });

      test('Gen 8 Max-Raid-Gast + Meisterball liefert 100%, Pokéball < 100%', () {
        final strategyGen8 = CatchRateStrategyFactory.getStrategy(8.0);

        final masterResult = strategyGen8.calculate(
          buildParams(
            bulbasaur,
            ballId: 'master',
            isMaxRaid: true,
            isGuest: true,
            isGigantamax: true,
          ),
        );
        expect(masterResult.catchChance, equals(100.0));

        final pokeResult = strategyGen8.calculate(
          buildParams(
            bulbasaur,
            ballId: 'poke',
            isMaxRaid: true,
            isGuest: true,
            isGigantamax: true,
          ),
        );
        expect(pokeResult.catchChance, lessThan(100.0));
      });

      test('Nestball-Formel: Gen 5+ & Z-A nutzen max(1.0, (41 - lvl) / 10), Gen 4 (40 - lvl) / 10', () {
        for (final gen in [5.0, 6.0, 7.0, 8.0, 9.0, 9.5]) {
          final strategy = CatchRateStrategyFactory.getStrategy(gen);
          expect(
            strategy
                .calculate(buildParams(bulbasaur, ballId: 'nest', enemyLevel: 1))
                .bonus,
            closeTo(4.0, 1e-9),
            reason: 'Gen $gen Lv. 1 Nest Ball must be 4.0x',
          );
          expect(
            strategy
                .calculate(buildParams(bulbasaur, ballId: 'nest', enemyLevel: 20))
                .bonus,
            closeTo(2.1, 1e-9),
            reason: 'Gen $gen Lv. 20 Nest Ball must be 2.1x',
          );
          expect(
            strategy
                .calculate(buildParams(bulbasaur, ballId: 'nest', enemyLevel: 31))
                .bonus,
            equals(1.0),
            reason: 'Gen $gen Lv. 31 Nest Ball must be 1.0x',
          );
          expect(
            strategy
                .calculate(buildParams(bulbasaur, ballId: 'nest', enemyLevel: 50))
                .bonus,
            equals(1.0),
            reason: 'Gen $gen Lv. 50 Nest Ball must be 1.0x',
          );
        }

        final gen4 = CatchRateStrategyFactory.getStrategy(4.0);
        expect(
          gen4
              .calculate(buildParams(bulbasaur, ballId: 'nest', enemyLevel: 1))
              .bonus,
          closeTo(3.9, 1e-9),
        );
      });

      test('Ultraball (Beast Ball) ist nicht in Gen 6, aber ab Gen 7 verfügbar', () {
        final gen6Balls = CatchRateStrategyFactory.getStrategy(
          6.0,
        ).getAvailableBalls();
        expect(gen6Balls.any((b) => b.id == 'beast'), isFalse);

        for (final gen in [7.0, 8.0, 9.0, 9.5]) {
          final balls = CatchRateStrategyFactory.getStrategy(
            gen,
          ).getAvailableBalls();
          expect(
            balls.any((b) => b.id == 'beast'),
            isTrue,
            reason: 'Gen $gen must contain Beast Ball',
          );
        }
      });
    });
  });
}
