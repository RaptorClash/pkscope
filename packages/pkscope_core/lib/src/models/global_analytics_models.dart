/// Summary of a single user Pokédex used in the global analytics overview.
class DexAnalyticsSummary {
  final String dexId;
  final String title;
  final String region;
  final bool isShinyDex;
  final int caughtCount;
  final int shinyCount;

  const DexAnalyticsSummary({
    required this.dexId,
    required this.title,
    required this.region,
    required this.isShinyDex,
    required this.caughtCount,
    required this.shinyCount,
  });

  Map<String, dynamic> toJson() => {
    'dexId': dexId,
    'title': title,
    'region': region,
    'isShinyDex': isShinyDex,
    'caughtCount': caughtCount,
    'shinyCount': shinyCount,
  };
}

/// Aggregated cross-Dex collector metrics (deduplicated across all Dexes and completed hunts).
class GlobalCollectorStats {
  final int uniqueCaughtSpeciesCount;
  final int uniqueShinySpeciesCount;
  final int totalCatalogSpeciesCount;
  final int uniqueCaughtFormsCount;
  final int uniqueShinyFormsCount;
  final int uniqueAlphaCount;
  final int totalDexCount;
  final double averageDexCompletionPercent;
  final List<DexAnalyticsSummary> topDexSummaries;

  const GlobalCollectorStats({
    required this.uniqueCaughtSpeciesCount,
    required this.uniqueShinySpeciesCount,
    required this.totalCatalogSpeciesCount,
    required this.uniqueCaughtFormsCount,
    required this.uniqueShinyFormsCount,
    required this.uniqueAlphaCount,
    required this.totalDexCount,
    required this.averageDexCompletionPercent,
    required this.topDexSummaries,
  });

  double get speciesCompletionPercent => totalCatalogSpeciesCount > 0
      ? (uniqueCaughtSpeciesCount / totalCatalogSpeciesCount * 100.0)
            .clamp(0.0, 100.0)
      : 0.0;

  double get shinySpeciesCompletionPercent => totalCatalogSpeciesCount > 0
      ? (uniqueShinySpeciesCount / totalCatalogSpeciesCount * 100.0)
            .clamp(0.0, 100.0)
      : 0.0;

  Map<String, dynamic> toJson() => {
    'uniqueCaughtSpeciesCount': uniqueCaughtSpeciesCount,
    'uniqueShinySpeciesCount': uniqueShinySpeciesCount,
    'totalCatalogSpeciesCount': totalCatalogSpeciesCount,
    'uniqueCaughtFormsCount': uniqueCaughtFormsCount,
    'uniqueShinyFormsCount': uniqueShinyFormsCount,
    'uniqueAlphaCount': uniqueAlphaCount,
    'totalDexCount': totalDexCount,
    'averageDexCompletionPercent': averageDexCompletionPercent,
    'speciesCompletionPercent': speciesCompletionPercent,
    'shinySpeciesCompletionPercent': shinySpeciesCompletionPercent,
    'topDexSummaries': topDexSummaries.map((d) => d.toJson()).toList(),
  };
}

/// Record summary for a completed Shiny Hunt.
class HuntRecordEntry {
  final String huntId;
  final int pokemonId;
  final String pokemonName;
  final String method;
  final String game;
  final int totalEncounters;
  final int totalRolls;
  final double? effectiveTargetOdds;
  final double? oddsRatio;
  final int totalTimeSeconds;
  final int phasesCount;
  final DateTime? completedAt;

  const HuntRecordEntry({
    required this.huntId,
    required this.pokemonId,
    required this.pokemonName,
    required this.method,
    required this.game,
    required this.totalEncounters,
    required this.totalRolls,
    required this.effectiveTargetOdds,
    required this.oddsRatio,
    required this.totalTimeSeconds,
    required this.phasesCount,
    required this.completedAt,
  });

  Map<String, dynamic> toJson() => {
    'huntId': huntId,
    'pokemonId': pokemonId,
    'pokemonName': pokemonName,
    'method': method,
    'game': game,
    'totalEncounters': totalEncounters,
    'totalRolls': totalRolls,
    'effectiveTargetOdds': effectiveTargetOdds,
    'oddsRatio': oddsRatio,
    'totalTimeSeconds': totalTimeSeconds,
    'phasesCount': phasesCount,
    'completedAt': completedAt?.toIso8601String(),
  };
}

/// Single chronological point on the cumulative Shiny Luck ratio trend chart.
class LuckTrendPoint {
  final String huntId;
  final int pokemonId;
  final String pokemonName;
  final DateTime completedAt;
  final double huntRatio;
  final double cumulativeRatio;

  const LuckTrendPoint({
    required this.huntId,
    required this.pokemonId,
    required this.pokemonName,
    required this.completedAt,
    required this.huntRatio,
    required this.cumulativeRatio,
  });

  Map<String, dynamic> toJson() => {
    'huntId': huntId,
    'pokemonId': pokemonId,
    'pokemonName': pokemonName,
    'completedAt': completedAt.toIso8601String(),
    'huntRatio': huntRatio,
    'cumulativeRatio': cumulativeRatio,
  };
}

/// Time granularity options for navigable activity charts.
enum ActivityPeriodGranularity { week, month, year, allTime }

/// Single bucket in a navigable activity time series (day, month, quarter, or year).
class ActivityTimeBucket {
  final String label;
  final DateTime start;
  final DateTime end;
  final int completedHunts;
  final int phaseShinies;
  final int cumulativeEvents;

  const ActivityTimeBucket({
    required this.label,
    required this.start,
    required this.end,
    required this.completedHunts,
    required this.phaseShinies,
    required this.cumulativeEvents,
  });

  int get totalEvents => completedHunts + phaseShinies;

  Map<String, dynamic> toJson() => {
    'label': label,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'completedHunts': completedHunts,
    'phaseShinies': phaseShinies,
    'totalEvents': totalEvents,
    'cumulativeEvents': cumulativeEvents,
  };
}

/// Navigable activity time series for a specific granularity and period offset.
class ActivityTimeSeries {
  final ActivityPeriodGranularity granularity;
  final int offset;
  final String windowLabel;
  final List<ActivityTimeBucket> buckets;
  final bool canGoPrevious;
  final bool canGoNext;
  final int windowTotalEvents;

  const ActivityTimeSeries({
    required this.granularity,
    required this.offset,
    required this.windowLabel,
    required this.buckets,
    required this.canGoPrevious,
    required this.canGoNext,
    required this.windowTotalEvents,
  });

  Map<String, dynamic> toJson() => {
    'granularity': granularity.name,
    'offset': offset,
    'windowLabel': windowLabel,
    'buckets': buckets.map((b) => b.toJson()).toList(),
    'canGoPrevious': canGoPrevious,
    'canGoNext': canGoNext,
    'windowTotalEvents': windowTotalEvents,
  };
}

/// Aggregated Shiny Luck metrics and hunt records across all non-deleted hunts.
class GlobalShinyLuckStats {
  final int completedHuntCount;
  final int activeHuntCount;
  final int pausedHuntCount;
  final int totalEncountersAllHunts;
  final int totalRollsCompleted;
  final double totalExpectedRollsCompleted;
  final double? overallLuckRatio;
  final double? averageHuntLuckRatio;
  final int underOddsCount;
  final int atOddsCount;
  final int overOddsCount;
  final int totalPhasesCompleted;
  final double? averageEncountersPerPhase;
  final int totalHuntTimeSeconds;
  final HuntRecordEntry? fastestByEncounters;
  final HuntRecordEntry? longestByEncounters;
  final HuntRecordEntry? fastestByDuration;
  final HuntRecordEntry? longestByDuration;
  final HuntRecordEntry? luckiestHunt;
  final HuntRecordEntry? unluckiestHunt;
  final List<LuckTrendPoint> luckTrendPoints;

  const GlobalShinyLuckStats({
    required this.completedHuntCount,
    required this.activeHuntCount,
    required this.pausedHuntCount,
    required this.totalEncountersAllHunts,
    required this.totalRollsCompleted,
    required this.totalExpectedRollsCompleted,
    required this.overallLuckRatio,
    required this.averageHuntLuckRatio,
    required this.underOddsCount,
    required this.atOddsCount,
    required this.overOddsCount,
    required this.totalPhasesCompleted,
    required this.averageEncountersPerPhase,
    required this.totalHuntTimeSeconds,
    required this.fastestByEncounters,
    required this.longestByEncounters,
    required this.fastestByDuration,
    required this.longestByDuration,
    required this.luckiestHunt,
    required this.unluckiestHunt,
    this.luckTrendPoints = const [],
  });

  int get evaluatedHuntCount => underOddsCount + atOddsCount + overOddsCount;

  Map<String, dynamic> toJson() => {
    'completedHuntCount': completedHuntCount,
    'activeHuntCount': activeHuntCount,
    'pausedHuntCount': pausedHuntCount,
    'totalEncountersAllHunts': totalEncountersAllHunts,
    'totalRollsCompleted': totalRollsCompleted,
    'totalExpectedRollsCompleted': totalExpectedRollsCompleted,
    'overallLuckRatio': overallLuckRatio,
    'averageHuntLuckRatio': averageHuntLuckRatio,
    'underOddsCount': underOddsCount,
    'atOddsCount': atOddsCount,
    'overOddsCount': overOddsCount,
    'totalPhasesCompleted': totalPhasesCompleted,
    'averageEncountersPerPhase': averageEncountersPerPhase,
    'totalHuntTimeSeconds': totalHuntTimeSeconds,
    'fastestByEncounters': fastestByEncounters?.toJson(),
    'longestByEncounters': longestByEncounters?.toJson(),
    'fastestByDuration': fastestByDuration?.toJson(),
    'longestByDuration': longestByDuration?.toJson(),
    'luckiestHunt': luckiestHunt?.toJson(),
    'unluckiestHunt': unluckiestHunt?.toJson(),
    'luckTrendPoints': luckTrendPoints.map((p) => p.toJson()).toList(),
  };
}

/// Monthly count of completed shiny hunts and phase shinies.
class MonthlyActivityBucket {
  final int year;
  final int month;
  final int completedHunts;
  final int phaseShinies;

  const MonthlyActivityBucket({
    required this.year,
    required this.month,
    required this.completedHunts,
    required this.phaseShinies,
  });

  int get totalEvents => completedHunts + phaseShinies;

  Map<String, dynamic> toJson() => {
    'year': year,
    'month': month,
    'completedHunts': completedHunts,
    'phaseShinies': phaseShinies,
    'totalEvents': totalEvents,
  };
}

/// Breakdown of completed hunts grouped by hunting method.
class MethodActivitySummary {
  final String name;
  final int completedHunts;
  final int totalEncounters;
  final double averageEncounters;

  const MethodActivitySummary({
    required this.name,
    required this.completedHunts,
    required this.totalEncounters,
    required this.averageEncounters,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'completedHunts': completedHunts,
    'totalEncounters': totalEncounters,
    'averageEncounters': averageEncounters,
  };
}

/// Breakdown of completed hunts grouped by game edition.
class GameActivitySummary {
  final String name;
  final int completedHunts;
  final int totalEncounters;
  final double averageEncounters;

  const GameActivitySummary({
    required this.name,
    required this.completedHunts,
    required this.totalEncounters,
    required this.averageEncounters,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'completedHunts': completedHunts,
    'totalEncounters': totalEncounters,
    'averageEncounters': averageEncounters,
  };
}

/// Single recent shiny milestone (either a completed hunt or a phase shiny).
class RecentShinyMilestone {
  final String huntId;
  final int pokemonId;
  final String pokemonName;
  final String method;
  final int encounters;
  final double? oddsRatio;
  final bool isPhase;
  final int? phaseNumber;
  final DateTime timestamp;

  const RecentShinyMilestone({
    required this.huntId,
    required this.pokemonId,
    required this.pokemonName,
    required this.method,
    required this.encounters,
    required this.oddsRatio,
    required this.isPhase,
    required this.phaseNumber,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'huntId': huntId,
    'pokemonId': pokemonId,
    'pokemonName': pokemonName,
    'method': method,
    'encounters': encounters,
    'oddsRatio': oddsRatio,
    'isPhase': isPhase,
    'phaseNumber': phaseNumber,
    'timestamp': timestamp.toIso8601String(),
  };
}

/// Aggregated shiny hunting activity metrics over time, methods, and games.
class GlobalActivityStats {
  final List<MonthlyActivityBucket> monthlyBuckets;
  final Map<String, int> dailyEventCounts;
  final List<MethodActivitySummary> methodBreakdown;
  final List<GameActivitySummary> gameBreakdown;
  final List<RecentShinyMilestone> recentMilestones;

  const GlobalActivityStats({
    required this.monthlyBuckets,
    required this.dailyEventCounts,
    required this.methodBreakdown,
    required this.gameBreakdown,
    required this.recentMilestones,
  });

  Map<String, dynamic> toJson() => {
    'monthlyBuckets': monthlyBuckets.map((b) => b.toJson()).toList(),
    'dailyEventCounts': dailyEventCounts,
    'methodBreakdown': methodBreakdown.map((m) => m.toJson()).toList(),
    'gameBreakdown': gameBreakdown.map((g) => g.toJson()).toList(),
    'recentMilestones': recentMilestones.map((r) => r.toJson()).toList(),
  };
}

/// Complete snapshot of global collector, shiny luck, and activity analytics.
class GlobalAnalyticsSnapshot {
  final GlobalCollectorStats collector;
  final GlobalShinyLuckStats shinyLuck;
  final GlobalActivityStats activity;
  final DateTime generatedAt;

  const GlobalAnalyticsSnapshot({
    required this.collector,
    required this.shinyLuck,
    required this.activity,
    required this.generatedAt,
  });

  bool get isEmpty =>
      collector.totalDexCount == 0 &&
      shinyLuck.completedHuntCount == 0 &&
      shinyLuck.activeHuntCount == 0 &&
      shinyLuck.pausedHuntCount == 0;

  Map<String, dynamic> toJson() => {
    'isEmpty': isEmpty,
    'generatedAt': generatedAt.toIso8601String(),
    'collector': collector.toJson(),
    'shinyLuck': shinyLuck.toJson(),
    'activity': activity.toJson(),
  };
}
