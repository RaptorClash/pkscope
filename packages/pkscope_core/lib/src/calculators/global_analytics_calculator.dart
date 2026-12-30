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
    final evaluatedForTrend = <({HuntRecordEntry record, DateTime ts})>[];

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
        evaluatedForTrend.add((
          record: record,
          ts: hunt.completedAt ?? hunt.updatedAt,
        ));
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

    // Ensure uniqueShinySpecies/Forms are always subsets of uniqueCaughtSpecies/Forms
    uniqueCaughtSpecies.addAll(uniqueShinySpecies);
    uniqueCaughtForms.addAll(uniqueShinyForms);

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

    evaluatedForTrend.sort((a, b) {
      final t = a.ts.compareTo(b.ts);
      if (t != 0) return t;
      return a.record.huntId.compareTo(b.record.huntId);
    });
    var runningRolls = 0;
    var runningExpected = 0.0;
    final luckTrendPoints = <LuckTrendPoint>[];
    for (final entry in evaluatedForTrend) {
      final r = entry.record;
      final expected = r.effectiveTargetOdds!;
      runningRolls += r.totalRolls;
      runningExpected += expected;
      luckTrendPoints.add(
        LuckTrendPoint(
          huntId: r.huntId,
          pokemonId: r.pokemonId,
          pokemonName: r.pokemonName,
          completedAt: entry.ts,
          huntRatio: r.oddsRatio!,
          cumulativeRatio: runningExpected > 0 ? runningRolls / runningExpected : r.oddsRatio!,
        ),
      );
    }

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
        luckTrendPoints: luckTrendPoints,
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

  static const Map<String, List<String>> _monthsByLocale = {
    'de': ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez'],
    'en': ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
    'fr': ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Jui', 'Jul', 'Aoû', 'Sep', 'Oct', 'Nov', 'Déc'],
    'es': ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'],
    'it': ['Gen', 'Feb', 'Mar', 'Apr', 'Mag', 'Giu', 'Lug', 'Ago', 'Set', 'Ott', 'Nov', 'Dic'],
    'ja': ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'],
    'ko': ['1월', '2월', '3월', '4월', '5월', '6월', '7월', '8월', '9월', '10월', '11월', '12월'],
    'zh-Hans': ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'],
    'zh-Hant': ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'],
    'pt': ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'],
    'nl': ['Jan', 'Feb', 'Mrt', 'Apr', 'Mei', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dec'],
    'pl': ['Sty', 'Lut', 'Mar', 'Kwi', 'Maj', 'Cze', 'Lip', 'Sie', 'Wrz', 'Paź', 'Lis', 'Gru'],
    'ru': ['Янв', 'Фев', 'Мар', 'Апр', 'Май', 'Июн', 'Июл', 'Авг', 'Сен', 'Окт', 'Ноя', 'Дек'],
  };

  static const Map<String, List<String>> _daysByLocale = {
    'de': ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'],
    'en': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
    'fr': ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'],
    'es': ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'],
    'it': ['Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab', 'Dom'],
    'ja': ['月', '火', '水', '木', '金', '土', '日'],
    'ko': ['월', '화', '수', '목', '금', '토', '일'],
    'zh-Hans': ['一', '二', '三', '四', '五', '六', '日'],
    'zh-Hant': ['一', '二', '三', '四', '五', '六', '日'],
    'pt': ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'],
    'nl': ['Ma', 'Di', 'Wo', 'Do', 'Vr', 'Za', 'Zo'],
    'pl': ['Pn', 'Wt', 'Śr', 'Cz', 'Pt', 'Sb', 'Nd'],
    'ru': ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'],
  };

  static const Map<String, String> _allTimeLabelByLocale = {
    'de': 'Gesamt',
    'en': 'All-Time',
    'fr': 'Tout',
    'es': 'Todo',
    'it': 'Sempre',
    'ja': '全期間',
    'ko': '전체',
    'zh-Hans': '全部',
    'zh-Hant': '全部',
    'pt': 'Tudo',
    'nl': 'Alles',
    'pl': 'Całość',
    'ru': 'Всё время',
  };

  static String _normalizeLocale(String? code) {
    if (code == null || code.trim().isEmpty) return 'en';
    final normalized = code.trim().replaceAll('_', '-');
    final lower = normalized.toLowerCase();
    if (lower == 'zh-hans') return 'zh-Hans';
    if (lower == 'zh-hant') return 'zh-Hant';
    if (_monthsByLocale.containsKey(lower)) return lower;
    final base = lower.split('-').first;
    if (_monthsByLocale.containsKey(base)) return base;
    return 'en';
  }

  /// Formats [dt] as a compact locale-aware calendar date across all 13 app locales.
  static String formatShortDate(DateTime dt, {String localeCode = 'en'}) {
    final lang = _normalizeLocale(localeCode);
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    switch (lang) {
      case 'de':
      case 'pl':
      case 'ru':
        return '$dd.$mm.${dt.year}';
      case 'fr':
      case 'es':
      case 'it':
      case 'pt':
      case 'nl':
        return '$dd/$mm/${dt.year}';
      case 'ja':
      case 'ko':
      case 'zh-Hans':
      case 'zh-Hant':
        return '${dt.year}/$mm/$dd';
      default:
        final months = _monthsByLocale['en']!;
        return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
    }
  }

  /// Builds a navigable activity time series for [granularity] and [offset] (`<= 0`).
  ///
  /// Supports `week` (7 days), `month` (days in month), `year` (12 months),
  /// and `allTime` (auto-bucketed from earliest event to [now] with running cumulative totals).
  static ActivityTimeSeries buildActivitySeries(
    List<ShinyHunt> hunts, {
    required ActivityPeriodGranularity granularity,
    int offset = 0,
    DateTime? now,
    bool isGerman = false,
    String? localeCode,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final safeOffset = offset > 0 ? 0 : offset;
    final lang = _normalizeLocale(localeCode ?? (isGerman ? 'de' : 'en'));
    final monthNames = _monthsByLocale[lang]!;
    final dayNames = _daysByLocale[lang]!;

    final events = <({DateTime dayUtc, bool isPhase})>[];
    for (final hunt in hunts) {
      if (hunt.deletedAt != 0) continue;
      for (final phase in hunt.phaseHistory) {
        final d = phase.completedAt;
        events.add((dayUtc: DateTime.utc(d.year, d.month, d.day), isPhase: true));
      }
      if (hunt.isCompleted && hunt.completedAt != null) {
        final d = hunt.completedAt!;
        events.add((dayUtc: DateTime.utc(d.year, d.month, d.day), isPhase: false));
      }
    }

    int countEvents(DateTime start, DateTime end, {required bool isPhase}) {
      var count = 0;
      for (final ev in events) {
        if (ev.isPhase != isPhase) continue;
        if (!ev.dayUtc.isBefore(start) && !ev.dayUtc.isAfter(end)) {
          count++;
        }
      }
      return count;
    }

    final todayUtc = DateTime.utc(effectiveNow.year, effectiveNow.month, effectiveNow.day);

    switch (granularity) {
      case ActivityPeriodGranularity.week:
        final mondayThisWeek = todayUtc.subtract(Duration(days: todayUtc.weekday - 1));
        final weekStart = mondayThisWeek.add(Duration(days: safeOffset * 7));
        final weekEnd = weekStart.add(const Duration(days: 6));
        final buckets = <ActivityTimeBucket>[];
        var running = 0;
        for (var i = 0; i < 7; i++) {
          final day = weekStart.add(Duration(days: i));
          final c = countEvents(day, day, isPhase: false);
          final p = countEvents(day, day, isPhase: true);
          running += c + p;
          buckets.add(
            ActivityTimeBucket(
              label: '${dayNames[i]} ${day.day}',
              start: day,
              end: day,
              completedHunts: c,
              phaseShinies: p,
              cumulativeEvents: running,
            ),
          );
        }
        String fmtDot(DateTime d) =>
            '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.';
        String fmtSlash(DateTime d) =>
            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
        String fmtCjkFull(DateTime d) =>
            '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
        String fmtCjkShort(DateTime d) =>
            '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
        final String weekLabel;
        switch (lang) {
          case 'de':
          case 'pl':
          case 'ru':
            weekLabel = '${fmtDot(weekStart)} – ${fmtDot(weekEnd)}${weekEnd.year}';
          case 'fr':
          case 'es':
          case 'it':
          case 'pt':
          case 'nl':
            weekLabel = '${fmtSlash(weekStart)} – ${fmtSlash(weekEnd)}/${weekEnd.year}';
          case 'ja':
          case 'ko':
          case 'zh-Hans':
          case 'zh-Hant':
            weekLabel = weekStart.year == weekEnd.year
                ? '${fmtCjkFull(weekStart)} – ${fmtCjkShort(weekEnd)}'
                : '${fmtCjkFull(weekStart)} – ${fmtCjkFull(weekEnd)}';
          default:
            weekLabel =
                '${monthNames[weekStart.month - 1]} ${weekStart.day} – ${monthNames[weekEnd.month - 1]} ${weekEnd.day}, ${weekEnd.year}';
        }
        return ActivityTimeSeries(
          granularity: granularity,
          offset: safeOffset,
          windowLabel: weekLabel,
          buckets: buckets,
          canGoPrevious: safeOffset > -260,
          canGoNext: safeOffset < 0,
          windowTotalEvents: running,
        );

      case ActivityPeriodGranularity.month:
        final monthStart = DateTime.utc(effectiveNow.year, effectiveNow.month + safeOffset, 1);
        final daysInMonth = DateTime.utc(monthStart.year, monthStart.month + 1, 0).day;
        final buckets = <ActivityTimeBucket>[];
        var running = 0;
        for (var d = 1; d <= daysInMonth; d++) {
          final day = DateTime.utc(monthStart.year, monthStart.month, d);
          final c = countEvents(day, day, isPhase: false);
          final p = countEvents(day, day, isPhase: true);
          running += c + p;
          buckets.add(
            ActivityTimeBucket(
              label: '$d',
              start: day,
              end: day,
              completedHunts: c,
              phaseShinies: p,
              cumulativeEvents: running,
            ),
          );
        }
        return ActivityTimeSeries(
          granularity: granularity,
          offset: safeOffset,
          windowLabel: '${monthNames[monthStart.month - 1]} ${monthStart.year}',
          buckets: buckets,
          canGoPrevious: safeOffset > -120,
          canGoNext: safeOffset < 0,
          windowTotalEvents: running,
        );

      case ActivityPeriodGranularity.year:
        final targetYear = effectiveNow.year + safeOffset;
        final buckets = <ActivityTimeBucket>[];
        var running = 0;
        for (var m = 1; m <= 12; m++) {
          final start = DateTime.utc(targetYear, m, 1);
          final end = DateTime.utc(targetYear, m + 1, 0);
          final c = countEvents(start, end, isPhase: false);
          final p = countEvents(start, end, isPhase: true);
          running += c + p;
          buckets.add(
            ActivityTimeBucket(
              label: monthNames[m - 1],
              start: start,
              end: end,
              completedHunts: c,
              phaseShinies: p,
              cumulativeEvents: running,
            ),
          );
        }
        return ActivityTimeSeries(
          granularity: granularity,
          offset: safeOffset,
          windowLabel: '$targetYear',
          buckets: buckets,
          canGoPrevious: safeOffset > -15,
          canGoNext: safeOffset < 0,
          windowTotalEvents: running,
        );

      case ActivityPeriodGranularity.allTime:
        if (events.isEmpty) {
          return ActivityTimeSeries(
            granularity: granularity,
            offset: 0,
            windowLabel: _allTimeLabelByLocale[lang]!,
            buckets: const [],
            canGoPrevious: false,
            canGoNext: false,
            windowTotalEvents: 0,
          );
        }
        var earliest = events.first.dayUtc;
        var latest = todayUtc;
        for (final ev in events) {
          if (ev.dayUtc.isBefore(earliest)) earliest = ev.dayUtc;
          if (ev.dayUtc.isAfter(latest)) latest = ev.dayUtc;
        }
        final totalMonths =
            (latest.year - earliest.year) * 12 + (latest.month - earliest.month) + 1;
        final buckets = <ActivityTimeBucket>[];
        var running = 0;
        if (totalMonths <= 24) {
          for (var i = 0; i < totalMonths; i++) {
            final start = DateTime.utc(earliest.year, earliest.month + i, 1);
            final end = DateTime.utc(start.year, start.month + 1, 0);
            final c = countEvents(start, end, isPhase: false);
            final p = countEvents(start, end, isPhase: true);
            running += c + p;
            final yy = (start.year % 100).toString().padLeft(2, '0');
            buckets.add(
              ActivityTimeBucket(
                label: '${monthNames[start.month - 1]} $yy',
                start: start,
                end: end,
                completedHunts: c,
                phaseShinies: p,
                cumulativeEvents: running,
              ),
            );
          }
        } else if (totalMonths <= 72) {
          final startQ = ((earliest.month - 1) ~/ 3);
          var cursor = DateTime.utc(earliest.year, startQ * 3 + 1, 1);
          while (!cursor.isAfter(latest)) {
            final q = ((cursor.month - 1) ~/ 3) + 1;
            final end = DateTime.utc(cursor.year, cursor.month + 3, 0);
            final c = countEvents(cursor, end, isPhase: false);
            final p = countEvents(cursor, end, isPhase: true);
            running += c + p;
            final yy = (cursor.year % 100).toString().padLeft(2, '0');
            buckets.add(
              ActivityTimeBucket(
                label: 'Q$q $yy',
                start: cursor,
                end: end,
                completedHunts: c,
                phaseShinies: p,
                cumulativeEvents: running,
              ),
            );
            cursor = DateTime.utc(cursor.year, cursor.month + 3, 1);
          }
        } else {
          for (var y = earliest.year; y <= latest.year; y++) {
            final start = DateTime.utc(y, 1, 1);
            final end = DateTime.utc(y, 12, 31);
            final c = countEvents(start, end, isPhase: false);
            final p = countEvents(start, end, isPhase: true);
            running += c + p;
            buckets.add(
              ActivityTimeBucket(
                label: '$y',
                start: start,
                end: end,
                completedHunts: c,
                phaseShinies: p,
                cumulativeEvents: running,
              ),
            );
          }
        }
        return ActivityTimeSeries(
          granularity: granularity,
          offset: 0,
          windowLabel: '${earliest.year} – ${latest.year}',
          buckets: buckets,
          canGoPrevious: false,
          canGoNext: false,
          windowTotalEvents: running,
        );
    }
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
