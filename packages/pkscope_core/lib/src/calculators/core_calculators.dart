import 'dart:collection';
import 'dart:math';
import '../models/pokemon.dart';
import '../models/shiny_hunt.dart';
import 'shiny_target_odds_helper.dart';

/// Pure-Dart mathematical helpers for shiny probabilities, catch-rate estimation,
/// breeding paths, and shiny hunting guide summaries shared by CLI, TUI, and core services.
class CoreCalculators {
  CoreCalculators._();

  /// Resolves the standard Gen 6–9 Poké Ball catch multiplier for a ball key.
  static double ballMultiplierFor(String ball) {
    return switch (ball.trim().toLowerCase()) {
      'master' => 255.0,
      'ultra' => 2.0,
      'great' => 1.5,
      'quick' => 5.0,
      'dusk' => 3.0,
      _ => 1.0,
    };
  }

  /// Resolves the Gen 6–9 status condition catch multiplier.
  static double statusMultiplierFor(String status) {
    return switch (status.trim().toLowerCase()) {
      'sleep' || 'freeze' => 2.5,
      'para' || 'burn' || 'poison' => 1.5,
      _ => 1.0,
    };
  }

  /// Cumulative binomial probability `P(X >= 1) = 1 - (1 - 1/baseOdds)^rolls`.
  static double shinyProbability(double baseOdds, int rolls) {
    if (rolls <= 0 || baseOdds <= 0) return 0.0;
    if (baseOdds <= 1.0) return 1.0;
    final p = 1.0 / baseOdds;
    if (p >= 1.0) return 1.0;
    final noShinyProb = pow(1.0 - p, rolls).toDouble();
    return (1.0 - noShinyProb).clamp(0.0, 1.0);
  }

  /// Convenience wrapper computing combined target odds denominator for [hunt].
  static double effectiveTargetOdds(ShinyHunt hunt, {int? genderRate}) =>
      ShinyTargetOddsHelper.effectiveTargetOdds(hunt, genderRate: genderRate);

  /// Estimates modern capture probability (Gen 6–9 style shake formula) in percent `[0, 100]`.
  static double estimateCatchChancePercent({
    required Pokemon pokemon,
    required double ballMultiplier,
    double hpPercent = 100.0,
    double statusMultiplier = 1.0,
    double levelFactor = 1.0,
    double catchingCharmMultiplier = 1.0,
    int maxHp = 100,
  }) {
    if (ballMultiplier >= 255.0) return 100.0;
    final clampedHpPct = hpPercent.clamp(1.0, 100.0);
    final currentHp = max(1.0, (maxHp * (clampedHpPct / 100.0)));
    final rate = pokemon.captureRate.clamp(1, 255);

    final a =
        (((3.0 * maxHp - 2.0 * currentHp) *
                rate *
                ballMultiplier *
                levelFactor) /
            (3.0 * maxHp)) *
        statusMultiplier *
        catchingCharmMultiplier;

    if (a >= 255.0) return 100.0;
    if (a <= 0.0) return 0.0;

    final b = 65536.0 / pow(255.0 / a, 0.1875);
    final singleShake = (b / 65536.0).clamp(0.0, 1.0);
    return (pow(singleShake, 4).toDouble() * 100.0).clamp(0.0, 100.0);
  }

  /// Finds shortest Gen 2–style shiny-gene / egg-group breeding paths from [startId] to [targetId].
  static List<List<int>> findBreedingPaths({
    required int startId,
    required int targetId,
    required List<Pokemon> allPokemon,
    int maxGenerationId = 251,
  }) {
    if (startId == targetId) {
      return [
        [startId],
      ];
    }

    final byId = <int, Pokemon>{
      for (final p in allPokemon)
        if (p.id <= maxGenerationId) p.id: p,
    };

    const babies = {172, 173, 174, 175, 236, 238, 239, 240};
    const babyToAdult = {
      172: 25,
      173: 35,
      174: 39,
      175: 176,
      236: 106,
      238: 124,
      239: 125,
      240: 126,
    };
    bool isBreedable(Pokemon p) {
      return !p.eggGroups.any((g) {
        final l = g.toLowerCase();
        return l.contains('no-eggs') ||
            l.contains('undiscovered') ||
            l.contains('no eggs') ||
            l.contains('ditto');
      });
    }

    if (startId == 132) {
      final targetPoke = byId[targetId];
      if (targetPoke == null ||
          (!isBreedable(targetPoke) && !babies.contains(targetId))) {
        return const [];
      }
      return [
        [132, targetId],
      ];
    }

    final startPoke = byId[startId];
    if (startPoke == null || !byId.containsKey(targetId)) {
      return const [];
    }
    if (babies.contains(startId) ||
        !isBreedable(startPoke) ||
        startPoke.genderRate == -1 ||
        startPoke.genderRate == 8) {
      return const [];
    }

    final pathsToNode = <int, List<List<int>>>{
      startId: [
        [startId],
      ],
    };
    final queue = Queue<int>()..add(startId);
    int? targetDepth;

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      final currentDepth = pathsToNode[current]!.first.length;
      if (targetDepth != null && currentDepth >= targetDepth) continue;
      if (babies.contains(current)) continue;

      final currentGroups = byId[current]?.eggGroups ?? const [];
      if (currentGroups.isEmpty) continue;

      for (final entry in byId.entries) {
        final nextId = entry.key;
        final nextPoke = entry.value;
        if (!isBreedable(nextPoke) && !babies.contains(nextId)) continue;

        final isBabyNode = babies.contains(nextId);
        final adultId = isBabyNode ? babyToAdult[nextId] : null;
        final genderPoke = (adultId != null ? byId[adultId] : null) ?? nextPoke;

        if (nextId == targetId) {
          if (genderPoke.genderRate == -1 || genderPoke.genderRate == 0) {
            continue;
          }
        } else {
          if (genderPoke.genderRate == -1 ||
              genderPoke.genderRate == 0 ||
              genderPoke.genderRate == 8) {
            continue;
          }
        }

        final nextGroups = isBabyNode
            ? (byId[adultId]?.eggGroups ?? const [])
            : nextPoke.eggGroups;
        final sharesGroup = currentGroups.any(
          (g) => nextGroups.contains(g),
        );
        if (!sharesGroup) continue;

        final existing = pathsToNode[nextId];
        final nextDepth = currentDepth + 1;
        if (existing == null || existing.first.length == nextDepth) {
          final newPaths = pathsToNode[current]!
              .map((p) => [...p, nextId])
              .toList();
          pathsToNode.putIfAbsent(nextId, () => []).addAll(newPaths);
          if (existing == null) {
            queue.add(nextId);
          }
          if (nextId == targetId) {
            targetDepth = nextDepth;
          }
        }
      }
    }

    return pathsToNode[targetId] ?? const [];
  }

  /// Concise reference shiny hunting guides indexed by generation key (`gen1`..`gen9_5`).
  static final List<Map<String, String>> shinyGuides = [
    {
      'id': 'gen1',
      'title': 'Gen 1 (RBY) — DV Shiny Manipulation',
      'odds': '1:8192 (Gen 2 Trade Check)',
      'summary':
          'Gen 1 has no visual shinies, but catches with exact DVs (ATK 2/3/6/7/10/11/14/15 and DEF/SPD/SPC = 10) become shiny upon transfer to Gen 2. Stationary legendaries & gifts are prime targets.',
    },
    {
      'id': 'gen2',
      'title': 'Gen 2 (GSC) — Shiny Gene Breeding & Red Gyarados',
      'odds': '1:64 (Shiny Parent/Ditto) | 1:8192 (Wild/SR)',
      'summary':
          'Pass the shiny DV gene via Red Gyarados (Egg Groups Monster/Dragon) or Shiny Ditto to achieve 1:64 egg odds.',
    },
    {
      'id': 'gen3',
      'title': 'Gen 3 (RSE/FRLG) — Full Odds Soft Resets, Run Aways & RNG',
      'odds': '1:8192 (No Shiny Charm)',
      'summary':
          'No Shiny Charm exists in Gen 3. Standard hunting uses 1:8192 random encounters or soft resets in RS/FRLG; in Emerald, use Run Aways for legendaries because the PRNG always starts on seed 0.',
    },
    {
      'id': 'gen4',
      'title': 'Gen 4 (DPPt/HGSS) — Poké Radar & Masuda',
      'odds': '1:200 at Chain 40 | 1:1638 Masuda',
      'summary':
          'Chain 40 encounters with Poké Radar in DPPt, always pick patches 4 steps away with matching grass shake.',
    },
    {
      'id': 'gen5',
      'title': 'Gen 5 (BW/B2W2) — Shiny Charm Debut, Masuda & Double Grass',
      'odds': '1:2731 Wild w/ Charm | 1:1024 Masuda w/ Charm | 1:8192 Base',
      'summary':
          'B2W2 introduces the Shiny Charm (+2 extra rolls). Combine with Double Grass for faster encounters or Masuda Method breeding (+5 rolls, 1:1365 without Charm, 1:1024 with Charm).',
    },
    {
      'id': 'gen6',
      'title': 'Gen 6 (XY/ORAS) — Chain Fishing, DexNav & Friend Safari',
      'odds': '1:100 Chain Fishing | 1:819 Friend Safari (1:585 Charm) | 1:1365 Base',
      'summary':
          'Chain Fishing reaches 1:100 at 20+ consecutive reels with Suction Cups/Sticky Hold lead.',
    },
    {
      'id': 'gen7',
      'title': 'Gen 7 (SM/USUM) — SOS Chaining & Ultra Wormholes',
      'odds': '1:273 (Charm + Chain 31+)',
      'summary':
          'Use Adrenaline Orb and False Swipe; at 31+ SOS calls, 13 extra shiny rolls trigger (1:315 without Charm, 1:273 with Charm).',
    },
    {
      'id': 'gen8',
      'title': 'Gen 8 (SwSh/BDSP) — Dynamax Adventures, Masuda & Poké Radar',
      'odds': '1:100 Dynamax Adventures (Charm) | 1:512 Masuda (Charm) | 1:99 BDSP Radar Chain 40',
      'summary':
          'SwSh Dynamax Adventures offer 1:300 base (1:100 with Charm) for legendaries and rental Pokémon. Brilliant Aura KOs boost odds for that species, while BDSP Poké Radar reaches 1:99 at Chain 40.',
    },
    {
      'id': 'gen8_5',
      'title': 'Legends: Arceus — Mass Outbreaks & Massive Mass Outbreaks',
      'odds': '1:158 (Perfected Dex + Charm + Outbreak)',
      'summary':
          'Research Level 10 (+1 roll), Perfected Entry (+2 rolls), Shiny Charm (+3 rolls), Mass Outbreak (+25 rolls).',
    },
    {
      'id': 'gen9',
      'title': 'Gen 9 (SV) — Sparkling Power Sandwiches & Outbreaks',
      'odds': '1:512 (60 KO Outbreak + Charm + Sparkling Lv.3)',
      'summary':
          'KO 60 Pokémon in an outbreak (+2 rolls), combine with Sparkling Power Lv.3 (+3 rolls) and Shiny Charm (+2 rolls).',
    },
  ];
}
