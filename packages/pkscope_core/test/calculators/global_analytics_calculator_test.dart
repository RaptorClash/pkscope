import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

Pokemon _poke(int id, {String nameEn = 'Mon', int genderRate = 4}) => Pokemon(
  id: id,
  nameDe: nameEn,
  nameEn: nameEn,
  hasGenderDifferences: false,
  genderRate: genderRate,
  captureRate: 45,
  evolutionChainId: id,
  eggGroups: const [],
  weight: 10.0,
  speed: 50,
  forms: const [],
);

UserDex _dex({
  required String id,
  String title = 'Dex',
  String region = 'national',
  bool isShinyDex = false,
  List<String> caughtIds = const [],
  List<String> shinyIds = const [],
  List<String> alphaIds = const [],
  List<String> ignoredIds = const [],
}) => UserDex(
  id: id,
  title: title,
  region: region,
  includeGenders: false,
  includeRegional: false,
  includeMega: false,
  includeGMax: false,
  includeOther: false,
  isShinyDex: isShinyDex,
  caughtIds: caughtIds,
  shinyIds: shinyIds,
  alphaIds: alphaIds,
  ignoredIds: ignoredIds,
);

ShinyHunt _hunt({
  required String id,
  required int pokemonId,
  String pokemonName = 'Mon',
  String game = 'Scarlet',
  double generation = 9.0,
  String method = 'Masuda',
  double baseOdds = 512.0,
  int spawnsPerEncounter = 1,
  int currentEncounters = 0,
  int priorPhaseEncounters = 0,
  int totalTimeSeconds = 0,
  String status = 'completed',
  String? targetGender,
  bool useCuteCharm = false,
  List<String> targetForms = const [],
  List<ShinyPhaseEntry> phaseHistory = const [],
  DateTime? createdAt,
  DateTime? completedAt,
  int deletedAt = 0,
}) => ShinyHunt(
  id: id,
  title: pokemonName,
  pokemonId: pokemonId,
  pokemonName: pokemonName,
  game: game,
  generation: generation,
  method: method,
  baseOdds: baseOdds,
  spawnsPerEncounter: spawnsPerEncounter,
  currentEncounters: currentEncounters,
  priorPhaseEncounters: priorPhaseEncounters,
  totalTimeSeconds: totalTimeSeconds,
  status: status,
  phase: phaseHistory.length + 1,
  phaseHistory: phaseHistory,
  targetGender: targetGender,
  useCuteCharm: useCuteCharm,
  targetForms: targetForms,
  createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
  updatedAt: completedAt ?? DateTime.utc(2026, 1, 1),
  completedAt: completedAt,
  deletedAt: deletedAt,
);

void main() {
  group('GlobalAnalyticsCalculator', () {
    test('handles empty dexes and hunts safely', () {
      final now = DateTime.utc(2026, 3, 15, 12);
      final snapshot = GlobalAnalyticsCalculator.calculate(
        dexes: const [],
        hunts: const [],
        catalog: [_poke(1), _poke(25)],
        now: now,
      );

      expect(snapshot.isEmpty, isTrue);
      expect(snapshot.collector.uniqueCaughtSpeciesCount, 0);
      expect(snapshot.collector.uniqueShinySpeciesCount, 0);
      expect(snapshot.collector.totalCatalogSpeciesCount, 2);
      expect(snapshot.collector.uniqueCaughtFormsCount, 0);
      expect(snapshot.collector.uniqueShinyFormsCount, 0);
      expect(snapshot.collector.uniqueAlphaCount, 0);
      expect(snapshot.collector.totalDexCount, 0);
      expect(
        snapshot.collector.toJson().containsKey('averageDexCompletionPercent'),
        isFalse,
      );

      expect(snapshot.shinyLuck.completedHuntCount, 0);
      expect(snapshot.shinyLuck.activeHuntCount, 0);
      expect(snapshot.shinyLuck.pausedHuntCount, 0);
      expect(snapshot.shinyLuck.overallLuckRatio, isNull);
      expect(snapshot.shinyLuck.averageHuntLuckRatio, isNull);
      expect(snapshot.shinyLuck.averageEncountersPerPhase, isNull);
      expect(snapshot.shinyLuck.fastestByEncounters, isNull);
      expect(snapshot.shinyLuck.longestByEncounters, isNull);
      expect(snapshot.shinyLuck.fastestByDuration, isNull);
      expect(snapshot.shinyLuck.longestByDuration, isNull);
      expect(snapshot.shinyLuck.luckiestHunt, isNull);
      expect(snapshot.shinyLuck.unluckiestHunt, isNull);

      expect(snapshot.activity.monthlyBuckets.length, 12);
      expect(
        snapshot.activity.monthlyBuckets.every(
          (b) => b.completedHunts == 0 && b.phaseShinies == 0,
        ),
        isTrue,
      );
      expect(snapshot.activity.dailyEventCounts, isEmpty);
      expect(snapshot.activity.methodBreakdown, isEmpty);
      expect(snapshot.activity.gameBreakdown, isEmpty);
      expect(snapshot.activity.recentMilestones, isEmpty);
    });

    test(
      'deduplicates species and forms across dexes and excludes invalid/ignored entries',
      () {
        final dex1 = _dex(
          id: 'd1',
          title: 'Living Dex',
          caughtIds: [
            '25',
            '25_normal',
            '25_alola',
            '25__box1',
            'shiny:25',
            'placeholder',
            'empty_placeholder',
            'move_1',
            'ability_2',
            '1_normal',
            '4',
          ],
          shinyIds: ['25', '25_normal', '25_alola', 'move_1'],
          alphaIds: ['25', '25_normal', '152'],
          ignoredIds: ['4'],
        );
        final dex2 = _dex(
          id: 'd2',
          title: 'Shiny Dex',
          isShinyDex: true,
          caughtIds: ['1_normal', '6_normal', '6_mega-x'],
          shinyIds: ['6_normal'],
          alphaIds: ['152_normal'],
        );

        final snapshot = GlobalAnalyticsCalculator.calculate(
          dexes: [dex1, dex2],
          hunts: const [],
          catalog: [_poke(1), _poke(4), _poke(6), _poke(25), _poke(152)],
        );

        expect(snapshot.isEmpty, isFalse);
        // Caught species: 25, 1, 6 (4 is ignored in dex1)
        expect(snapshot.collector.uniqueCaughtSpeciesCount, 3);
        // Shiny species: 25 (dex1), 1 & 6 (dex2 isShinyDex)
        expect(snapshot.collector.uniqueShinySpeciesCount, 3);
        // Forms: 25, 25_alola, 1, 6, 6_mega-x => 5
        expect(snapshot.collector.uniqueCaughtFormsCount, 5);
        // Shiny forms: 25, 25_alola, 1, 6, 6_mega-x => 5
        expect(snapshot.collector.uniqueShinyFormsCount, 5);
        // Alphas: 25, 152 => 2
        expect(snapshot.collector.uniqueAlphaCount, 2);
        expect(snapshot.collector.totalDexCount, 2);
      },
    );

    test(
      'merges completed hunts and phase shinies into global shiny & caught species union and excludes deleted hunts',
      () {
        final dex = _dex(
          id: 'd1',
          caughtIds: ['1_normal'],
          shinyIds: ['1_normal'],
        );
        final completed = _hunt(
          id: 'h1',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          currentEncounters: 300,
          totalTimeSeconds: 600,
          status: 'completed',
          completedAt: DateTime.utc(2026, 3, 10),
          phaseHistory: [
            ShinyPhaseEntry(
              phaseNumber: 1,
              encounters: 120,
              caughtPokemonId: 19,
              caughtPokemonName: 'Rattata',
              completedAt: DateTime.utc(2026, 3, 8),
            ),
          ],
        );
        final activeWithPhase = _hunt(
          id: 'h2',
          pokemonId: 150,
          pokemonName: 'Mewtwo',
          currentEncounters: 500,
          status: 'active',
          phaseHistory: [
            ShinyPhaseEntry(
              phaseNumber: 1,
              encounters: 200,
              caughtPokemonId: 16,
              caughtPokemonName: 'Pidgey',
              completedAt: DateTime.utc(2026, 3, 9),
            ),
          ],
        );
        final deleted = _hunt(
          id: 'h3',
          pokemonId: 493,
          pokemonName: 'Arceus',
          currentEncounters: 999,
          status: 'completed',
          completedAt: DateTime.utc(2026, 3, 11),
          deletedAt: 1700000000000,
        );

        final snapshot = GlobalAnalyticsCalculator.calculate(
          dexes: [dex],
          hunts: [completed, activeWithPhase, deleted],
          catalog: [_poke(1), _poke(16), _poke(19), _poke(25), _poke(150)],
          now: DateTime.utc(2026, 3, 15),
        );

        // Union: 1 (dex), 25 (completed hunt), 19 (phase of h1), 16 (phase of h2)
        // Mewtwo (150) is still active, Arceus (493) is deleted => excluded
        expect(snapshot.collector.uniqueShinySpeciesCount, 4);
        expect(snapshot.collector.uniqueCaughtSpeciesCount, 4);
        expect(
          snapshot.collector.uniqueShinySpeciesCount,
          lessThanOrEqualTo(snapshot.collector.uniqueCaughtSpeciesCount),
        );
        expect(snapshot.shinyLuck.completedHuntCount, 1);
        expect(snapshot.shinyLuck.activeHuntCount, 1);
        expect(snapshot.shinyLuck.pausedHuntCount, 0);
      },
    );

    test(
      'calculates weighted overall luck ratio using target odds, average ratio, classification, and guards invalid values',
      () {
        // Ralts (id 280), genderRate 4 (50% female) => effectiveTargetOdds = 512 / 0.5 = 1024
        final underOdds = _hunt(
          id: 'h_under',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          baseOdds: 512.0,
          currentEncounters: 256,
          totalTimeSeconds: 300,
          completedAt: DateTime.utc(2026, 3, 1),
        ); // ratio = 256 / 512 = 0.5
        final atOdds = _hunt(
          id: 'h_at',
          pokemonId: 280,
          pokemonName: 'Ralts',
          baseOdds: 512.0,
          targetGender: 'female',
          currentEncounters: 1024,
          totalTimeSeconds: 1200,
          completedAt: DateTime.utc(2026, 3, 2),
        ); // effectiveTargetOdds = 1024, ratio = 1.0
        final overOdds = _hunt(
          id: 'h_over',
          pokemonId: 6,
          pokemonName: 'Charizard',
          baseOdds: 1000.0,
          spawnsPerEncounter: 2,
          currentEncounters: 1500, // 3000 rolls
          totalTimeSeconds: 0, // ignored for duration records
          completedAt: DateTime.utc(2026, 3, 3),
        ); // ratio = 3000 / 1000 = 3.0
        final invalidZeroOdds = _hunt(
          id: 'h_zero_odds',
          pokemonId: 4,
          pokemonName: 'Charmander',
          baseOdds: 0.0,
          currentEncounters: 100,
          totalTimeSeconds: 120,
          completedAt: DateTime.utc(2026, 3, 4),
        );
        final invalidZeroEnc = _hunt(
          id: 'h_zero_enc',
          pokemonId: 7,
          pokemonName: 'Squirtle',
          baseOdds: 512.0,
          currentEncounters: 0,
          totalTimeSeconds: 60,
          completedAt: DateTime.utc(2026, 3, 5),
        );
        final invalidZeroSpawns = _hunt(
          id: 'h_zero_spawns',
          pokemonId: 10,
          pokemonName: 'Caterpie',
          baseOdds: 512.0,
          spawnsPerEncounter: 0,
          currentEncounters: 200,
          totalTimeSeconds: 90,
          completedAt: DateTime.utc(2026, 3, 6),
        );

        final snapshot = GlobalAnalyticsCalculator.calculate(
          dexes: const [],
          hunts: [
            underOdds,
            atOdds,
            overOdds,
            invalidZeroOdds,
            invalidZeroEnc,
            invalidZeroSpawns,
          ],
          catalog: [_poke(25), _poke(280, genderRate: 4), _poke(6)],
          now: DateTime.utc(2026, 3, 15),
        );

        final luck = snapshot.shinyLuck;
        expect(luck.completedHuntCount, 6);
        // Evaluated hunts: under (256/512), at (1024/1024), over (3000/1000)
        // Total rolls = 4280, total expected = 2536
        expect(luck.totalRollsCompleted, 4280);
        expect(luck.totalExpectedRollsCompleted, closeTo(2536.0, 0.001));
        expect(luck.overallLuckRatio, closeTo(4280.0 / 2536.0, 0.0001));
        expect(luck.averageHuntLuckRatio, closeTo((0.5 + 1.0 + 3.0) / 3.0, 0.0001));
        expect(luck.underOddsCount, 1);
        expect(luck.atOddsCount, 1);
        expect(luck.overOddsCount, 1);

        // Encounter records (> 0): h_zero_odds (100), h_over (1500)
        expect(luck.fastestByEncounters?.huntId, 'h_zero_odds');
        expect(luck.longestByEncounters?.huntId, 'h_over');
        // Duration records (> 0): h_zero_enc (60s), h_at (1200s)
        expect(luck.fastestByDuration?.huntId, 'h_zero_enc');
        expect(luck.longestByDuration?.huntId, 'h_at');
        // Luck records
        expect(luck.luckiestHunt?.huntId, 'h_under');
        expect(luck.unluckiestHunt?.huntId, 'h_over');
      },
    );

    test(
      'computes averageEncountersPerPhase, 12-month buckets across year boundary, daily heatmap counts, breakdowns, milestones, and toJson',
      () {
        final now = DateTime.utc(2026, 3, 15, 12);
        final h1 = _hunt(
          id: 'h1',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: 'Scarlet',
          method: 'Masuda',
          currentEncounters: 300,
          priorPhaseEncounters: 100,
          totalTimeSeconds: 600,
          completedAt: DateTime.utc(2026, 3, 10),
          phaseHistory: [
            ShinyPhaseEntry(
              phaseNumber: 1,
              encounters: 100,
              caughtPokemonId: 19,
              caughtPokemonName: 'Rattata',
              completedAt: DateTime.utc(2025, 12, 20),
            ),
          ],
        );
        final h2 = _hunt(
          id: 'h2',
          pokemonId: 150,
          pokemonName: 'Mewtwo',
          game: 'Sword',
          method: 'Soft Reset',
          currentEncounters: 200,
          totalTimeSeconds: 400,
          completedAt: DateTime.utc(2026, 3, 10),
        );
        final hOld = _hunt(
          id: 'h_old',
          pokemonId: 1,
          pokemonName: 'Bulbasaur',
          game: 'Scarlet',
          method: 'Masuda',
          currentEncounters: 500,
          totalTimeSeconds: 900,
          completedAt: DateTime.utc(2024, 1, 1), // outside 12 months & 140 days
        );

        final snapshot = GlobalAnalyticsCalculator.calculate(
          dexes: [_dex(id: 'd1', title: 'Main', caughtIds: ['1'])],
          hunts: [h1, h2, hOld],
          catalog: [_poke(1), _poke(19), _poke(25), _poke(150)],
          now: now,
        );

        // Phases: h1 phase 1 (100), h1 final (300), h2 final (200), hOld final (500) => 4 phases, avg 275
        expect(snapshot.shinyLuck.totalPhasesCompleted, 4);
        expect(snapshot.shinyLuck.averageEncountersPerPhase, closeTo(275.0, 0.001));

        // Monthly buckets: 2025-04 .. 2026-03 (12 buckets)
        final buckets = snapshot.activity.monthlyBuckets;
        expect(buckets.length, 12);
        expect(buckets.first.year, 2025);
        expect(buckets.first.month, 4);
        expect(buckets.last.year, 2026);
        expect(buckets.last.month, 3);
        expect(buckets.last.completedHunts, 2);
        expect(buckets.last.phaseShinies, 0);

        final dec2025 = buckets.firstWhere(
          (b) => b.year == 2025 && b.month == 12,
        );
        expect(dec2025.phaseShinies, 1);

        // Daily heatmap counts (last 140 days up to 2026-03-15)
        expect(snapshot.activity.dailyEventCounts['2026-03-10'], 2);
        expect(snapshot.activity.dailyEventCounts['2025-12-20'], 1);
        expect(snapshot.activity.dailyEventCounts.containsKey('2024-01-01'), isFalse);

        // Method breakdown sorted by completedHunts desc, then totalEncounters desc
        expect(snapshot.activity.methodBreakdown.first.name, 'Masuda');
        expect(snapshot.activity.methodBreakdown.first.completedHunts, 2);
        expect(snapshot.activity.methodBreakdown.first.totalEncounters, 900);
        expect(snapshot.activity.methodBreakdown.last.name, 'Soft Reset');

        // Game breakdown
        expect(snapshot.activity.gameBreakdown.first.name, 'Scarlet');
        expect(snapshot.activity.gameBreakdown.first.completedHunts, 2);

        // Recent milestones newest first
        expect(snapshot.activity.recentMilestones.length, 4);
        expect(snapshot.activity.recentMilestones.first.timestamp, DateTime.utc(2026, 3, 10));
        expect(snapshot.activity.recentMilestones.last.pokemonId, 1);

        // toJson schema check
        final json = snapshot.toJson();
        expect(json.containsKey('collector'), isTrue);
        expect(json.containsKey('shinyLuck'), isTrue);
        expect(json.containsKey('activity'), isTrue);
        expect(json.containsKey('generatedAt'), isTrue);
        expect(json['isEmpty'], isFalse);
        expect((json['shinyLuck'] as Map).containsKey('luckTrendPoints'), isTrue);
      },
    );

    test('computes chronological luckTrendPoints with running cumulative ratio', () {
      final h1 = _hunt(
        id: 'h1',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        baseOdds: 500.0,
        currentEncounters: 250,
        completedAt: DateTime.utc(2025, 6, 1),
      ); // ratio 0.5, cum 250/500 = 0.5
      final h2 = _hunt(
        id: 'h2',
        pokemonId: 4,
        pokemonName: 'Charmander',
        baseOdds: 500.0,
        currentEncounters: 750,
        completedAt: DateTime.utc(2025, 9, 1),
      ); // ratio 1.5, cum 1000/1000 = 1.0
      final h3 = _hunt(
        id: 'h3',
        pokemonId: 7,
        pokemonName: 'Squirtle',
        baseOdds: 1000.0,
        currentEncounters: 2000,
        completedAt: DateTime.utc(2026, 2, 1),
      ); // ratio 2.0, cum 3000/2000 = 1.5
      final deleted = _hunt(
        id: 'h_del',
        pokemonId: 150,
        pokemonName: 'Mewtwo',
        baseOdds: 500.0,
        currentEncounters: 100,
        completedAt: DateTime.utc(2026, 3, 1),
        deletedAt: 1700000000000,
      );

      final snapshot = GlobalAnalyticsCalculator.calculate(
        dexes: const [],
        hunts: [h3, deleted, h1, h2],
        catalog: [_poke(4), _poke(7), _poke(25)],
        now: DateTime.utc(2026, 3, 15),
      );

      final trend = snapshot.shinyLuck.luckTrendPoints;
      expect(trend.length, 3);
      expect(trend.map((p) => p.huntId).toList(), ['h1', 'h2', 'h3']);
      expect(trend[0].huntRatio, closeTo(0.5, 0.0001));
      expect(trend[0].cumulativeRatio, closeTo(0.5, 0.0001));
      expect(trend[1].huntRatio, closeTo(1.5, 0.0001));
      expect(trend[1].cumulativeRatio, closeTo(1.0, 0.0001));
      expect(trend[2].huntRatio, closeTo(2.0, 0.0001));
      expect(trend[2].cumulativeRatio, closeTo(1.5, 0.0001));
    });

    test('buildActivitySeries supports week, month, year, and allTime with historical offsets', () {
      final now = DateTime.utc(2026, 3, 15);
      final oldHunt = _hunt(
        id: 'h_2024',
        pokemonId: 1,
        pokemonName: 'Bulbasaur',
        currentEncounters: 400,
        completedAt: DateTime.utc(2024, 3, 12),
      );
      final midHunt = _hunt(
        id: 'h_2025',
        pokemonId: 4,
        pokemonName: 'Charmander',
        currentEncounters: 300,
        completedAt: DateTime.utc(2025, 8, 20),
        phaseHistory: [
          ShinyPhaseEntry(
            phaseNumber: 1,
            encounters: 120,
            caughtPokemonId: 19,
            caughtPokemonName: 'Rattata',
            completedAt: DateTime.utc(2025, 8, 10),
          ),
        ],
      );
      final curHunt = _hunt(
        id: 'h_2026',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        currentEncounters: 200,
        completedAt: DateTime.utc(2026, 3, 14),
      );

      final hunts = [oldHunt, midHunt, curHunt];

      // Week (current offset 0) — verify EN locale label
      final weekNow = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        isGerman: false,
      );
      expect(weekNow.buckets.length, 7);
      expect(weekNow.canGoNext, isFalse);
      expect(weekNow.canGoPrevious, isTrue);
      expect(weekNow.windowTotalEvents, 1);
      expect(weekNow.windowLabel, 'Mar 9 – Mar 15, 2026');

      // Week (current offset 0) — verify DE locale label
      final weekNowDe = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        isGerman: true,
      );
      expect(weekNowDe.windowLabel, '09.03. – 15.03.2026');

      // Week ~2 years ago (2024-03-12 falls in offset -105 or -104 depending on weekday)
      final week2024 = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.week,
        offset: -104,
        now: now,
      );
      expect(week2024.buckets.length, 7);
      expect(week2024.canGoNext, isTrue);

      // Month: Feb 2024 (leap year = 29 days, offset -25 from Mar 2026)
      final feb2024 = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.month,
        offset: -25,
        now: now,
      );
      expect(feb2024.buckets.length, 29);

      // Month: Mar 2024 (31 days, offset -24)
      final mar2024 = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.month,
        offset: -24,
        now: now,
      );
      expect(mar2024.buckets.length, 31);
      expect(mar2024.windowTotalEvents, 1);

      // Year: 2025 (offset -1)
      final year2025 = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.year,
        offset: -1,
        now: now,
      );
      expect(year2025.buckets.length, 12);
      expect(year2025.windowLabel, '2025');
      expect(year2025.windowTotalEvents, 2); // midHunt + phase
      expect(year2025.canGoNext, isTrue);

      // All-Time: 2024-03 .. 2026-03 (25 months -> quarterly buckets)
      final allTime = GlobalAnalyticsCalculator.buildActivitySeries(
        hunts,
        granularity: ActivityPeriodGranularity.allTime,
        now: now,
      );
      expect(allTime.canGoPrevious, isFalse);
      expect(allTime.canGoNext, isFalse);
      expect(allTime.buckets, isNotEmpty);
      expect(allTime.buckets.last.cumulativeEvents, 4);
      for (var i = 1; i < allTime.buckets.length; i++) {
        expect(
          allTime.buckets[i].cumulativeEvents,
          greaterThanOrEqualTo(allTime.buckets[i - 1].cumulativeEvents),
        );
      }

      // All-Time empty (EN + DE)
      final emptyAll = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.allTime,
        now: now,
        isGerman: false,
      );
      expect(emptyAll.buckets, isEmpty);
      expect(emptyAll.windowTotalEvents, 0);
      expect(emptyAll.windowLabel, 'All-Time');

      final emptyAllDe = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.allTime,
        now: now,
        isGerman: true,
      );
      expect(emptyAllDe.windowLabel, 'Gesamt');
    });

    test('ensures uniqueShinyFormsCount is always <= uniqueCaughtFormsCount for shiny-only entries', () {
      final dex = _dex(
        id: 'd1',
        caughtIds: const [],
        shinyIds: const ['25_alola', '1_normal'],
      );

      final snapshot = GlobalAnalyticsCalculator.calculate(
        dexes: [dex],
        hunts: const [],
        catalog: [_poke(1), _poke(25)],
        now: DateTime.utc(2026, 3, 15),
      );

      expect(snapshot.collector.uniqueShinyFormsCount, 2);
      expect(
        snapshot.collector.uniqueCaughtFormsCount,
        greaterThanOrEqualTo(snapshot.collector.uniqueShinyFormsCount),
      );
      expect(snapshot.collector.uniqueShinySpeciesCount, 2);
      expect(
        snapshot.collector.uniqueCaughtSpeciesCount,
        greaterThanOrEqualTo(snapshot.collector.uniqueShinySpeciesCount),
      );
    });

    test('marks snapshot non-empty when only a failed hunt with encounters exists', () {
      final failed = _hunt(
        id: 'h_failed',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        status: 'failed',
        currentEncounters: 50,
        totalTimeSeconds: 0,
      );

      final snapshot = GlobalAnalyticsCalculator.calculate(
        dexes: const [],
        hunts: [failed],
        catalog: [_poke(25)],
        now: DateTime.utc(2026, 3, 15),
      );

      expect(snapshot.isEmpty, isFalse);
      expect(snapshot.shinyLuck.totalEncountersAllHunts, 50);
    });

    test('buildActivitySeries localizes labels across all 13 supported locales and preserves isGerman compatibility', () {
      final now = DateTime.utc(2026, 3, 15);
      const locales = CoreI18n.supportedAppLanguages;

      for (final lang in locales) {
        final week = GlobalAnalyticsCalculator.buildActivitySeries(
          const [],
          granularity: ActivityPeriodGranularity.week,
          offset: 0,
          now: now,
          localeCode: lang,
        );
        expect(week.buckets.length, 7, reason: 'locale=$lang');
        expect(week.windowLabel.trim(), isNotEmpty, reason: 'locale=$lang');
        expect(week.buckets.first.label.trim(), isNotEmpty, reason: 'locale=$lang');

        final emptyAll = GlobalAnalyticsCalculator.buildActivitySeries(
          const [],
          granularity: ActivityPeriodGranularity.allTime,
          now: now,
          localeCode: lang,
        );
        expect(emptyAll.windowLabel.trim(), isNotEmpty, reason: 'locale=$lang');
      }

      final frWeek = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        localeCode: 'fr',
      );
      expect(frWeek.windowLabel, '09/03 – 15/03/2026');
      expect(frWeek.buckets.first.label, 'Lun 9');

      final jaWeek = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        localeCode: 'ja',
      );
      expect(jaWeek.windowLabel, '2026/03/09 – 03/15');
      expect(jaWeek.buckets.first.label, '月 9');

      final deWeek = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        localeCode: 'de',
      );
      expect(deWeek.windowLabel, '09.03. – 15.03.2026');
      expect(deWeek.buckets.first.label, 'Mo 9');

      final enWeek = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        localeCode: 'en',
      );
      expect(enWeek.windowLabel, 'Mar 9 – Mar 15, 2026');
      expect(enWeek.buckets.first.label, 'Mon 9');

      // Backward compatibility when localeCode is omitted
      final compatDe = GlobalAnalyticsCalculator.buildActivitySeries(
        const [],
        granularity: ActivityPeriodGranularity.week,
        offset: 0,
        now: now,
        isGerman: true,
      );
      expect(compatDe.windowLabel, '09.03. – 15.03.2026');
      expect(compatDe.buckets.first.label, 'Mo 9');

      expect(
        GlobalAnalyticsCalculator.buildActivitySeries(
          const [],
          granularity: ActivityPeriodGranularity.allTime,
          now: now,
          localeCode: 'fr',
        ).windowLabel,
        'Tout',
      );
      expect(
        GlobalAnalyticsCalculator.buildActivitySeries(
          const [],
          granularity: ActivityPeriodGranularity.allTime,
          now: now,
          localeCode: 'ja',
        ).windowLabel,
        '全期間',
      );
      expect(
        GlobalAnalyticsCalculator.buildActivitySeries(
          const [],
          granularity: ActivityPeriodGranularity.allTime,
          now: now,
          localeCode: 'de',
        ).windowLabel,
        'Gesamt',
      );
      expect(
        GlobalAnalyticsCalculator.buildActivitySeries(
          const [],
          granularity: ActivityPeriodGranularity.allTime,
          now: now,
          localeCode: 'en',
        ).windowLabel,
        'All-Time',
      );
    });

    test('formatShortDate formats dates per locale family across all 13 locales', () {
      final dt = DateTime.utc(2026, 3, 10);

      for (final lang in ['de', 'pl', 'ru']) {
        expect(
          GlobalAnalyticsCalculator.formatShortDate(dt, localeCode: lang),
          '10.03.2026',
          reason: 'locale=$lang',
        );
      }
      for (final lang in ['fr', 'es', 'it', 'pt', 'nl']) {
        expect(
          GlobalAnalyticsCalculator.formatShortDate(dt, localeCode: lang),
          '10/03/2026',
          reason: 'locale=$lang',
        );
      }
      for (final lang in ['ja', 'ko', 'zh-Hans', 'zh-Hant']) {
        expect(
          GlobalAnalyticsCalculator.formatShortDate(dt, localeCode: lang),
          '2026/03/10',
          reason: 'locale=$lang',
        );
      }
      expect(
        GlobalAnalyticsCalculator.formatShortDate(dt, localeCode: 'en'),
        'Mar 10, 2026',
      );
      expect(
        GlobalAnalyticsCalculator.formatShortDate(dt, localeCode: 'xx'),
        'Mar 10, 2026',
      );
    });
  });
}
