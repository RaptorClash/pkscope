import '../models/global_analytics_models.dart';
import '../models/pokemon.dart';
import '../models/pokemon_unique_id.dart';
import '../models/shiny_hunt.dart';
import '../models/user_dex.dart';
import 'shiny_target_odds_helper.dart';

/// Pure-Dart analytics engine shared across Flutter app, CLI, and TUI.
class GlobalAnalyticsCalculator {
  GlobalAnalyticsCalculator._();

  static const int monthlyBucketCount = 12;
  static const int heatmapDayCount = 140; // 20 weeks
  static const int maxRecentMilestones = 15;

  /// Calculates a complete [GlobalAnalyticsSnapshot] from [dexes], [hunts], and [catalog].
  static GlobalAnalyticsSnapshot calculate({
    required List<UserDex> dexes,
    required List<ShinyHunt> hunts,
    required List<Pokemon> catalog,
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final genderRateById = <int, int>{
      for (final p in catalog) p.id: p.genderRate,
    };
    final totalCatalogSpeciesCount =
        catalog.map((p) => p.id).where((id) => id > 0).toSet().length;

    // 1. Collect species/forms/alphas across all Dexes
    final uniqueCaughtSpecies = <int>{};
    final uniqueShinySpecies = <int>{};
    final uniqueCaughtForms = <String>{};
    final uniqueShinyForms = <String>{};
    final uniqueAlphas = <String>{};
    final dexSummaries = <DexAnalyticsSummary>[];

    for (final dex in dexes) {
      final dexCaughtSpecies = <int>{};
      final dexShinySpecies = <int>{};
      final dexCaughtForms = <String>{};
      final dexShinyForms = <String>{};

      void processId(
        String rawId, {
        required bool isCaught,
        required bool isShiny,
        required bool isAlpha,
      }) {
        if (rawId.isEmpty || isPlaceholderUniqueId(rawId)) return;
        if (isCanonicalEntryIgnored(dex, rawId)) return;
        final baseId = getPokemonBaseId(rawId);
        if (baseId.startsWith('move_') || baseId.startsWith('ability_')) {
          return;
        }
        final speciesId = _extractSpeciesId(baseId);
        if (speciesId == null) return;
        final canonicalForm = normalizeCanonicalPokemonId(rawId);
        if (canonicalForm.isEmpty) return;

        if (isCaught) {
          dexCaughtSpecies.add(speciesId);
          dexCaughtForms.add(canonicalForm);
          uniqueCaughtSpecies.add(speciesId);
          uniqueCaughtForms.add(canonicalForm);
        }
        if (isShiny) {
          dexShinySpecies.add(speciesId);
          dexShinyForms.add(canonicalForm);
          uniqueShinySpecies.add(speciesId);
          uniqueShinyForms.add(canonicalForm);
        }
        if (isAlpha) {
          uniqueAlphas.add(canonicalForm);
        }
      }

      for (final id in dex.caughtIds) {
        processId(
          id,
          isCaught: true,
          isShiny: dex.isShinyDex,
          isAlpha: false,
        );
      }
      for (final id in dex.shinyIds) {
        processId(id, isCaught: false, isShiny: true, isAlpha: false);
      }
      for (final id in dex.alphaIds) {
        processId(id, isCaught: false, isShiny: false, isAlpha: true);
      }

      dexSummaries.add(
        DexAnalyticsSummary(
          dexId: dex.id,
          title: dex.title,
          region: dex.region,
          isShinyDex: dex.isShinyDex,
          caughtCount: dexCaughtForms.length,
          shinyCount: dexShinyForms.length,
        ),
      );
    }

    dexSummaries.sort((a, b) {
      final cmp = b.caughtCount.compareTo(a.caughtCount);
      if (cmp != 0) return cmp;
      return a.title.compareTo(b.title);
    });

    // 2. Process non-deleted Shiny Hunts
    final liveHunts = hunts.where((h) => h.deletedAt == 0).toList();
    int completedHuntCount = 0;
    int activeHuntCount = 0;
    int pausedHuntCount = 0;
    int totalEncountersAllHunts = 0;
    int totalRollsCompleted = 0;
    double totalExpectedRollsCompleted = 0.0;
    double sumHuntRatios = 0.0;
    int ratioCount = 0;
    int underOddsCount = 0;
    int atOddsCount = 0;
    int overOddsCount = 0;
    int totalPhasesCompleted = 0;
    int totalPhaseEncounters = 0;
    int totalHuntTimeSeconds = 0;

    HuntRecordEntry? fastestByEncounters;
    HuntRecordEntry? longestByEncounters;
    HuntRecordEntry? fastestByDuration;
    HuntRecordEntry? longestByDuration;
    HuntRecordEntry? luckiestHunt;
    HuntRecordEntry? unluckiestHunt;

    // Activity accumulators
    final endMonth = DateTime.utc(effectiveNow.year, effectiveNow.month, 1);
    final bucketKeys = <(int, int)>[];
    final bucketCompleted = <String, int>{};
    final bucketPhases = <String, int>{};
    for (var i = monthlyBucketCount - 1; i >= 0; i--) {
      final dt = DateTime.utc(endMonth.year, endMonth.month - i, 1);
      bucketKeys.add((dt.year, dt.month));
      final k = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      bucketCompleted[k] = 0;
      bucketPhases[k] = 0;
    }

    final todayUtc = DateTime.utc(
      effectiveNow.year,
      effectiveNow.month,
      effectiveNow.day,
    );
    final heatmapStartUtc =
        todayUtc.subtract(const Duration(days: heatmapDayCount - 1));
    final dailyEventCounts = <String, int>{};

    final methodAccum = <String, _GroupAccum>{};
    final gameAccum = <String, _GroupAccum>{};
    final milestones = <RecentShinyMilestone>[];

    void recordActivityDate(DateTime dt, {required bool isPhase}) {
      final monthKey = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      if (bucketCompleted.containsKey(monthKey)) {
        if (isPhase) {
          bucketPhases[monthKey] = (bucketPhases[monthKey] ?? 0) + 1;
        } else {
          bucketCompleted[monthKey] = (bucketCompleted[monthKey] ?? 0) + 1;
        }
      }

      final dayUtc = DateTime.utc(dt.year, dt.month, dt.day);
      if (!dayUtc.isBefore(heatmapStartUtc) && !dayUtc.isAfter(todayUtc)) {
        final dayKey =
            '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        dailyEventCounts[dayKey] = (dailyEventCounts[dayKey] ?? 0) + 1;
      }
    }

    for (final hunt in liveHunts) {
      final safeCurrentEnc = hunt.currentEncounters > 0 ? hunt.currentEncounters : 0;
      final safeTotalEnc = hunt.totalEncounters > 0 ? hunt.totalEncounters : 0;
      final safeTime = hunt.totalTimeSeconds > 0 ? hunt.totalTimeSeconds : 0;

      totalEncountersAllHunts += safeTotalEnc;
      totalHuntTimeSeconds += safeTime;

      if (hunt.status == 'active') {
        activeHuntCount++;
      } else if (hunt.status == 'paused') {
        pausedHuntCount++;
      }

      // Phase history applies across all non-deleted hunts
      for (final phase in hunt.phaseHistory) {
        final phaseSpecies = phase.caughtPokemonId;
        if (phaseSpecies != null && phaseSpecies > 0) {
          uniqueShinySpecies.add(phaseSpecies);
        }
        totalPhasesCompleted++;
        totalPhaseEncounters += phase.encounters > 0 ? phase.encounters : 0;

        recordActivityDate(phase.completedAt, isPhase: true);
        milestones.add(
          RecentShinyMilestone(
            huntId: hunt.id,
            pokemonId: phaseSpecies ?? hunt.pokemonId,
            pokemonName: (phase.caughtPokemonName?.isNotEmpty == true)
                ? phase.caughtPokemonName!
                : hunt.pokemonName,
            method: hunt.method,
            encounters: phase.encounters > 0 ? phase.encounters : 0,
            oddsRatio: null,
            isPhase: true,
            phaseNumber: phase.phaseNumber,
            timestamp: phase.completedAt,
          ),
        );
      }

      if (!hunt.isCompleted) continue;

      completedHuntCount++;
      if (hunt.pokemonId > 0) {
        uniqueShinySpecies.add(hunt.pokemonId);
      }

      // Final phase of a completed hunt
      totalPhasesCompleted++;
      totalPhaseEncounters += safeCurrentEnc;

      // Compute effective target odds safely
      double? effectiveTargetOdds;
      double? oddsRatio;
      final rawRolls = hunt.spawnsPerEncounter > 0
          ? safeTotalEnc * hunt.spawnsPerEncounter
          : 0;

      if (hunt.baseOdds > 0 && hunt.baseOdds.isFinite && rawRolls > 0) {
        final computedOdds = ShinyTargetOddsHelper.effectiveTargetOdds(
          hunt,
          genderRate: genderRateById[hunt.pokemonId],
        );
        if (computedOdds > 0 && computedOdds.isFinite) {
          effectiveTargetOdds = computedOdds;
          oddsRatio = rawRolls / computedOdds;
          totalRollsCompleted += rawRolls;
          totalExpectedRollsCompleted += computedOdds;
          sumHuntRatios += oddsRatio;
          ratioCount++;

          if (oddsRatio < 1.0) {
            underOddsCount++;
          } else if (oddsRatio <= 2.0) {
            atOddsCount++;
          } else {
            overOddsCount++;
          }
        }
      }

      final record = HuntRecordEntry(
        huntId: hunt.id,
        pokemonId: hunt.pokemonId,
        pokemonName: hunt.pokemonName,
        method: hunt.method,
        game: hunt.game,
        totalEncounters: safeTotalEnc,
        totalRolls: rawRolls,
        effectiveTargetOdds: effectiveTargetOdds,
        oddsRatio: oddsRatio,
        totalTimeSeconds: safeTime,
        phasesCount: hunt.phaseHistory.length + 1,
        completedAt: hunt.completedAt,
      );

      if (safeTotalEnc > 0) {
        if (fastestByEncounters == null ||
            _compareHuntAsc(
              safeTotalEnc,
              record,
              fastestByEncounters.totalEncounters,
              fastestByEncounters,
            ) < 0) {
          fastestByEncounters = record;
        }
        if (longestByEncounters == null ||
            _compareHuntDesc(
              safeTotalEnc,
              record,
              longestByEncounters.totalEncounters,
              longestByEncounters,
            ) < 0) {
          longestByEncounters = record;
        }
      }

      if (safeTime > 0) {
        if (fastestByDuration == null ||
            _compareHuntAsc(
              safeTime,
              record,
              fastestByDuration.totalTimeSeconds,
              fastestByDuration,
            ) < 0) {
          fastestByDuration = record;
        }
        if (longestByDuration == null ||
            _compareHuntDesc(
              safeTime,
              record,
              longestByDuration.totalTimeSeconds,
              longestByDuration,
            ) < 0) {
          longestByDuration = record;
        }
      }

      if (oddsRatio != null) {
        if (luckiestHunt == null ||
            _compareDoubleAsc(
              oddsRatio,
              record,
              luckiestHunt.oddsRatio!,
              luckiestHunt,
            ) < 0) {
          luckiestHunt = record;
        }
        if (unluckiestHunt == null ||
            _compareDoubleDesc(
              oddsRatio,
              record,
              unluckiestHunt.oddsRatio!,
              unluckiestHunt,
            ) < 0) {
          unluckiestHunt = record;
        }
      }

      // Method & game breakdowns
      final methodName = hunt.method.trim().isEmpty ? 'Unknown' : hunt.method.trim();
      final mAcc = methodAccum.putIfAbsent(methodName, _GroupAccum.new);
      mAcc.completedHunts++;
      mAcc.totalEncounters += safeTotalEnc;

      final gameName = hunt.game.trim().isEmpty ? 'Unknown' : hunt.game.trim();
      final gAcc = gameAccum.putIfAbsent(gameName, _GroupAccum.new);
      gAcc.completedHunts++;
      gAcc.totalEncounters += safeTotalEnc;

      final completedTs = hunt.completedAt;
      if (completedTs != null) {
        recordActivityDate(completedTs, isPhase: false);
        milestones.add(
          RecentShinyMilestone(
            huntId: hunt.id,
            pokemonId: hunt.pokemonId,
            pokemonName: hunt.pokemonName,
            method: hunt.method,
            encounters: safeTotalEnc,
            oddsRatio: oddsRatio,
            isPhase: false,
            phaseNumber: null,
            timestamp: completedTs,
          ),
        );
      }
    }

    // Ensure uniqueShinySpecies is always a subset of uniqueCaughtSpecies
    uniqueCaughtSpecies.addAll(uniqueShinySpecies);

    final double avgDexCompletionPercent;
    if (dexSummaries.isEmpty || totalCatalogSpeciesCount == 0) {
      avgDexCompletionPercent = 0.0;
    } else {
      final totalPct = dexSummaries.fold<double>(
        0.0,
        (sum, d) =>
            sum +
            (d.caughtCount / totalCatalogSpeciesCount * 100.0).clamp(0.0, 100.0),
      );
      avgDexCompletionPercent = totalPct / dexSummaries.length;
    }

    final monthlyBuckets = bucketKeys.map((ym) {
      final k = '${ym.$1}-${ym.$2.toString().padLeft(2, '0')}';
      return MonthlyActivityBucket(
        year: ym.$1,
        month: ym.$2,
        completedHunts: bucketCompleted[k] ?? 0,
        phaseShinies: bucketPhases[k] ?? 0,
      );
    }).toList();

    final methodBreakdown = methodAccum.entries
        .map(
          (e) => MethodActivitySummary(
            name: e.key,
            completedHunts: e.value.completedHunts,
            totalEncounters: e.value.totalEncounters,
            averageEncounters: e.value.completedHunts > 0
                ? e.value.totalEncounters / e.value.completedHunts
                : 0.0,
          ),
        )
        .toList()
      ..sort((a, b) {
        final c = b.completedHunts.compareTo(a.completedHunts);
        if (c != 0) return c;
        final e = b.totalEncounters.compareTo(a.totalEncounters);
        if (e != 0) return e;
        return a.name.compareTo(b.name);
      });

    final gameBreakdown = gameAccum.entries
        .map(
          (e) => GameActivitySummary(
            name: e.key,
            completedHunts: e.value.completedHunts,
            totalEncounters: e.value.totalEncounters,
            averageEncounters: e.value.completedHunts > 0
                ? e.value.totalEncounters / e.value.completedHunts
                : 0.0,
          ),
        )
        .toList()
      ..sort((a, b) {
        final c = b.completedHunts.compareTo(a.completedHunts);
        if (c != 0) return c;
        final e = b.totalEncounters.compareTo(a.totalEncounters);
        if (e != 0) return e;
        return a.name.compareTo(b.name);
      });

    milestones.sort((a, b) {
      final t = b.timestamp.compareTo(a.timestamp);
      if (t != 0) return t;
      if (a.isPhase != b.isPhase) return a.isPhase ? 1 : -1;
      return a.huntId.compareTo(b.huntId);
    });
    final cappedMilestones = milestones.length > maxRecentMilestones
        ? milestones.sublist(0, maxRecentMilestones)
        : milestones;

    final overallLuckRatio =
        (totalExpectedRollsCompleted > 0 && totalRollsCompleted > 0)
        ? totalRollsCompleted / totalExpectedRollsCompleted
        : null;

    return GlobalAnalyticsSnapshot(
      collector: GlobalCollectorStats(
        uniqueCaughtSpeciesCount: uniqueCaughtSpecies.length,
        uniqueShinySpeciesCount: uniqueShinySpecies.length,
        totalCatalogSpeciesCount: totalCatalogSpeciesCount,
        uniqueCaughtFormsCount: uniqueCaughtForms.length,
        uniqueShinyFormsCount: uniqueShinyForms.length,
        uniqueAlphaCount: uniqueAlphas.length,
        totalDexCount: dexes.length,
        averageDexCompletionPercent: avgDexCompletionPercent,
        topDexSummaries: dexSummaries.take(5).toList(),
      ),
      shinyLuck: GlobalShinyLuckStats(
        completedHuntCount: completedHuntCount,
        activeHuntCount: activeHuntCount,
        pausedHuntCount: pausedHuntCount,
        totalEncountersAllHunts: totalEncountersAllHunts,
        totalRollsCompleted: totalRollsCompleted,
        totalExpectedRollsCompleted: totalExpectedRollsCompleted,
        overallLuckRatio: overallLuckRatio,
        averageHuntLuckRatio: ratioCount > 0 ? sumHuntRatios / ratioCount : null,
        underOddsCount: underOddsCount,
        atOddsCount: atOddsCount,
        overOddsCount: overOddsCount,
        totalPhasesCompleted: totalPhasesCompleted,
        averageEncountersPerPhase: totalPhasesCompleted > 0
            ? totalPhaseEncounters / totalPhasesCompleted
            : null,
        totalHuntTimeSeconds: totalHuntTimeSeconds,
        fastestByEncounters: fastestByEncounters,
        longestByEncounters: longestByEncounters,
        fastestByDuration: fastestByDuration,
        longestByDuration: longestByDuration,
        luckiestHunt: luckiestHunt,
        unluckiestHunt: unluckiestHunt,
      ),
      activity: GlobalActivityStats(
        monthlyBuckets: monthlyBuckets,
        dailyEventCounts: dailyEventCounts,
        methodBreakdown: methodBreakdown,
        gameBreakdown: gameBreakdown,
        recentMilestones: cappedMilestones,
      ),
      generatedAt: effectiveNow,
    );
  }

  static int? _extractSpeciesId(String baseId) {
    final firstSegment = baseId.split('_').first;
    final parsed = int.tryParse(firstSegment);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static int _tieBreak(HuntRecordEntry a, HuntRecordEntry b) {
    final at = a.completedAt?.millisecondsSinceEpoch ?? 0;
    final bt = b.completedAt?.millisecondsSinceEpoch ?? 0;
    final cmp = at.compareTo(bt);
    if (cmp != 0) return cmp;
    return a.huntId.compareTo(b.huntId);
  }

  static int _compareHuntAsc(
    int valA,
    HuntRecordEntry a,
    int valB,
    HuntRecordEntry b,
  ) {
    final c = valA.compareTo(valB);
    return c != 0 ? c : _tieBreak(a, b);
  }

  static int _compareHuntDesc(
    int valA,
    HuntRecordEntry a,
    int valB,
    HuntRecordEntry b,
  ) {
    final c = valB.compareTo(valA);
    return c != 0 ? c : _tieBreak(a, b);
  }

  static int _compareDoubleAsc(
    double valA,
    HuntRecordEntry a,
    double valB,
    HuntRecordEntry b,
  ) {
    final c = valA.compareTo(valB);
    return c != 0 ? c : _tieBreak(a, b);
  }

  static int _compareDoubleDesc(
    double valA,
    HuntRecordEntry a,
    double valB,
    HuntRecordEntry b,
  ) {
    final c = valB.compareTo(valA);
    return c != 0 ? c : _tieBreak(a, b);
  }
}

class _GroupAccum {
  int completedHunts = 0;
  int totalEncounters = 0;
}
