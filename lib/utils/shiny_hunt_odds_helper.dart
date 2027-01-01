import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart' show ShinyTargetOddsHelper;
import '../models/pokemon.dart';
import '../models/shiny_hunt.dart';
import 'shiny_logic_helper.dart';
import '../i18n/strings.g.dart';

/// Categorizes shiny hunt encounter progress relative to statistical odds.
enum OddsClassification {
  /// The encounter count is strictly below the statistical expectation (< 100%).
  underOdds,

  /// The encounter count is between 100% and 200% of expected odds.
  atOdds,

  /// The encounter count exceeds twice the statistical expectation (> 200%).
  overOdds,
}

/// Helper extension providing presentation labels and color codes for odds classifications.
extension OddsClassificationExtension on OddsClassification {
  /// Human-readable label for the classification.
  String get label {
    switch (this) {
      case OddsClassification.underOdds:
        return 'Under Odds';
      case OddsClassification.atOdds:
        return 'At Odds';
      case OddsClassification.overOdds:
        return 'Over Odds';
    }
  }

  /// Theme color associated with the classification state.
  Color get color {
    switch (this) {
      case OddsClassification.underOdds:
        return const Color(0xFF4CAF50); // Green
      case OddsClassification.atOdds:
        return const Color(0xFFFFB300); // Amber
      case OddsClassification.overOdds:
        return const Color(0xFFE53935); // Red
    }
  }
}

/// Predefined shiny hunting method configuration with base odds and modifiers.
class ShinyMethodPreset {
  /// Display name of the hunting method.
  final String name;

  /// Optional descriptive explanation of how the method works.
  final String? description;

  /// Default denominator for the base shiny probability (e.g. 4096.0 for 1/4096).
  final double defaultBaseOdds;

  /// Default number of Pokémon encountered per increment cycle.
  final int defaultSpawns;

  /// Whether the method utilizes a cumulative catch or encounter chain.
  final bool isChainMethod;

  /// The maximum chain length after which odds no longer improve.
  final int? maxChain;

  /// Denominator for base odds when the Shiny Charm item is held.
  final double? oddsWithCharm;

  /// Warning or requirement note displayed to the user.
  final String? warningNote;

  /// Creates a [ShinyMethodPreset].
  const ShinyMethodPreset({
    required this.name,
    this.description,
    required this.defaultBaseOdds,
    this.defaultSpawns = 1,
    this.isChainMethod = false,
    this.maxChain,
    this.oddsWithCharm,
    this.warningNote,
  });

  /// Computes the effective base odds taking into account [hasShinyCharm].
  double effectiveOdds(bool hasShinyCharm) {
    if (hasShinyCharm && oddsWithCharm != null) {
      return oddsWithCharm!;
    }
    return defaultBaseOdds;
  }
}

/// Describes the game, generation, and edition mapping derived from a Dex region key.
class DexGameContext {
  /// Whether the Dex corresponds to a specific regional game/generation rather than National/Custom.
  final bool isRegional;

  /// Allowed Pokémon generations for this Dex (empty when [isRegional] is false).
  final List<double> generations;

  /// Allowed game names matching entries in `CreateEditHuntDialog`.
  final List<String> games;

  /// Default game name preselected when starting a hunt from this Dex.
  final String defaultGame;

  /// Default generation number preselected when starting a hunt from this Dex.
  final double defaultGeneration;

  /// Edition filter key (`hgss`, `dppt_bdsp`, `bw`, `b2w2`, `xy`, `oras`, `sm`, `usum`) or `null`.
  final String? editionKey;

  /// Concise display label used for UI toggles (e.g. `HG/SS`, `X/Y`, `Kanto`).
  final String shortLabel;

  /// Optional i18n translation key for localized edition short labels (e.g. `shiny_guide_short_bw`).
  final String? shortLabelKey;

  /// Creates a [DexGameContext].
  const DexGameContext({
    required this.isRegional,
    required this.generations,
    required this.games,
    required this.defaultGame,
    required this.defaultGeneration,
    this.editionKey,
    required this.shortLabel,
    this.shortLabelKey,
  });

  /// Returns the localized short label using [shortLabelKey], falling back to [shortLabel].
  String get localizedShortLabel {
    if (shortLabelKey != null) {
      final translated = t[shortLabelKey!]?.toString();
      if (translated != null && translated.isNotEmpty && translated != shortLabelKey) {
        return translated;
      }
    }
    return shortLabel;
  }
}

/// Calculates binomial shiny encounter probabilities, chain multipliers, and game-specific presets.
class ShinyHuntOddsHelper {
  /// Calculates the cumulative binomial probability of finding at least one shiny in [rolls]:
  /// `P(X >= 1) = 1 - (1 - 1/baseOdds)^rolls`.
  static double calculateProbability(double baseOdds, int rolls) {
    if (rolls <= 0 || baseOdds <= 0) return 0.0;
    if (baseOdds <= 1.0) return 1.0;

    final p = 1.0 / baseOdds;
    if (p >= 1.0) return 1.0;

    final q = 1.0 - p;
    // Guard against numerical underflow with high exponents
    final noShinyProb = pow(q, rolls).toDouble();
    return (1.0 - noShinyProb).clamp(0.0, 1.0);
  }

  /// Calculates the complementary probability of encountering zero shinies in [rolls]:
  /// `P(X = 0) = (1 - 1/baseOdds)^rolls`.
  static double calculateComplementProbability(double baseOdds, int rolls) {
    if (rolls <= 0 || baseOdds <= 0) return 1.0;
    if (baseOdds <= 1.0) return 0.0;

    final p = 1.0 / baseOdds;
    if (p >= 1.0) return 0.0;

    final q = 1.0 - p;
    return pow(q, rolls).toDouble().clamp(0.0, 1.0);
  }

  /// Calculates the ratio of completed rolls to expected base odds (e.g. 5120 / 4096 = 1.25x).
  static double calculateOddsRatio(int rolls, double baseOdds) {
    if (baseOdds <= 0) return 0.0;
    return rolls / baseOdds;
  }

  /// Categorizes progress into Under Odds (<1.0x), At Odds (1.0x..2.0x), or Over Odds (>2.0x).
  static OddsClassification getClassification(int rolls, double baseOdds) {
    if (baseOdds <= 0) return OddsClassification.underOdds;
    final ratio = rolls / baseOdds;
    if (ratio < 1.0) {
      return OddsClassification.underOdds;
    } else if (ratio <= 2.0) {
      return OddsClassification.atOdds;
    } else {
      return OddsClassification.overOdds;
    }
  }

  /// Checks whether a given method identifier represents a chaining method.
  static bool isChainMethod(String method, {double? generation, String? game}) {
    final lower = method.toLowerCase().replaceAll('.', '');
    if (lower.contains('sandwich')) return false;
    final isPla = generation == 8.5 ||
        (game != null &&
            (game.toLowerCase().contains('arceus') ||
                game.toLowerCase().contains('hisui')));
    if (isPla && (lower.contains('ausbruch') || lower.contains('outbreak'))) {
      return false;
    }
    return lower.contains('radar') ||
        lower.contains('fishing') ||
        lower.contains('kettensurf') ||
        lower.contains('sos') ||
        lower.contains('fangserie') ||
        lower.contains('combo') ||
        lower.contains('ausbruch') ||
        lower.contains('outbreak') ||
        lower.contains('dexnav');
  }

  /// Computes the combined target odds denominator (base odds divided by gender/form factor).
  static double calculateTargetOdds(ShinyHunt hunt, {int? genderRate}) =>
      ShinyTargetOddsHelper.effectiveTargetOdds(hunt, genderRate: genderRate);

  /// Computes the effective probability of finding the desired target shiny (including gender & form).
  static double calculateEffectiveTargetProbability(
    ShinyHunt hunt, {
    int? genderRate,
  }) {
    final targetFactor = ShinyTargetOddsHelper.combinedTargetFactor(
      hunt,
      genderRate: genderRate,
    );
    if (isChainMethod(hunt.method, generation: hunt.generation, game: hunt.game) &&
        !hunt.isChainPrepared) {
      return calculateDynamicChainProbability(
        method: hunt.method,
        currentChain: hunt.currentEncounters,
        spawnsPerEncounter: hunt.spawnsPerEncounter,
        hasShinyCharm: hunt.hasShinyCharm,
        game: hunt.game,
        generation: hunt.generation,
        targetFactor: targetFactor,
      );
    }
    final targetOdds = calculateTargetOdds(hunt, genderRate: genderRate);
    return calculateProbability(targetOdds, hunt.currentPhaseRolls);
  }

  /// Complement probability of not yet encountering the target shiny.
  static double calculateEffectiveTargetComplementProbability(
    ShinyHunt hunt, {
    int? genderRate,
  }) {
    return (1.0 - calculateEffectiveTargetProbability(hunt, genderRate: genderRate))
        .clamp(0.0, 1.0);
  }

  /// Computes the effective probability of finding a shiny for [hunt], supporting dynamic chain steps.
  static double calculateEffectiveProbability(ShinyHunt hunt) {
    if (isChainMethod(hunt.method, generation: hunt.generation, game: hunt.game) &&
        !hunt.isChainPrepared) {
      return calculateDynamicChainProbability(
        method: hunt.method,
        currentChain: hunt.currentEncounters,
        spawnsPerEncounter: hunt.spawnsPerEncounter,
        hasShinyCharm: hunt.hasShinyCharm,
        game: hunt.game,
        generation: hunt.generation,
      );
    }
    return calculateProbability(hunt.baseOdds, hunt.currentPhaseRolls);
  }

  /// Berechnet die effektive Gegenwahrscheinlichkeit (bisher noch kein Shiny)
  static double calculateEffectiveComplementProbability(ShinyHunt hunt) {
    return (1.0 - calculateEffectiveProbability(hunt)).clamp(0.0, 1.0);
  }

  /// Dynamische Ketten-Skalierung für ansteigende Wahrscheinlichkeiten
  /// P(mindestens 1 Shiny) = 1 - prod_{i=1}^n (1 - p_i * targetFactor)^k
  static double calculateDynamicChainProbability({
    required String method,
    required int currentChain,
    required int spawnsPerEncounter,
    required bool hasShinyCharm,
    String? game,
    double generation = 4.0,
    double targetFactor = 1.0,
  }) {
    if (currentChain <= 0) return 0.0;
    final clampedFactor = targetFactor.clamp(0.0, 1.0);

    double productNoShiny = 1.0;
    for (int i = 1; i <= currentChain; i++) {
      final stepOdds = getStepOddsForChainMethod(
        method: method,
        step: i,
        hasShinyCharm: hasShinyCharm,
        game: game,
        generation: generation,
      );
      final p = ((1.0 / stepOdds) * clampedFactor).clamp(0.0, 1.0);
      final q = 1.0 - p;
      final stepNoShiny = pow(q, spawnsPerEncounter).toDouble();
      productNoShiny *= stepNoShiny;
    }

    return (1.0 - productNoShiny).clamp(0.0, 1.0);
  }

  /// Liefert die Quote bei einem konkreten Kettenschritt [step]
  static double getStepOddsForChainMethod({
    required String method,
    required int step,
    required bool hasShinyCharm,
    String? game,
    double generation = 4.0,
  }) {
    final lowerMethod = method.toLowerCase().replaceAll('.', '');

    // 1. Poké-Radar (Gen 4, Gen 6, BDSP)
    if (lowerMethod.contains('radar')) {
      final bdsp = isBDSP(game);
      final maxOdds = bdsp ? 99.0 : 200.0;
      if (step >= 40) return maxOdds;
      final base = (generation <= 4.0 && !bdsp) ? 8192.0 : 4096.0;
      final t = step / 40.0;
      // Monotone exponentielle Skalierung von Basis-Quote bis auf Max-Odds bei Kette 40
      return base - pow(t, 3.0) * (base - maxOdds);
    }

    // 2. Chain Fishing / Kettensurfen (Gen 6)
    if (lowerMethod.contains('fishing') || lowerMethod.contains('kettensurf')) {
      final streak = min(step, 20);
      int rolls = 1 + (streak * 2);
      if (hasShinyCharm) rolls += 2;
      return 4096.0 / rolls;
    }

    // 3. SOS-Chains (Gen 7)
    if (lowerMethod.contains('sos')) {
      int extraRolls = 0;
      if (step >= 31) {
        extraRolls = 12;
      } else if (step >= 21) {
        extraRolls = 8;
      } else if (step >= 11) {
        extraRolls = 4;
      }
      int rolls = 1 + extraRolls + (hasShinyCharm ? 2 : 0);
      return 4096.0 / rolls;
    }

    // 4. Fangserien / Catch Combos (Gen 7.5 Let's Go)
    if (lowerMethod.contains('fangserie') || lowerMethod.contains('combo')) {
      final hasLure = lowerMethod.contains('lockduft') ||
          lowerMethod.contains('lockparfüm') ||
          lowerMethod.contains('lure');
      final extraRolls = step >= 31
          ? 11
          : (step >= 21 ? 7 : (step >= 11 ? 3 : 0));
      final rolls = 1 + extraRolls + (hasLure ? 1 : 0) + (hasShinyCharm ? 2 : 0);
      return 4096.0 / rolls;
    }

    // 5. DexNav (Gen 6 ORAS)
    if (lowerMethod.contains('dexnav')) {
      if (step <= 0) return hasShinyCharm ? 4096.0 / 3.0 : 4096.0;
      final sl = min(step, 999);
      final targetVal = sl <= 100
          ? sl * 6
          : (sl <= 200 ? 600 + (sl - 100) * 2 : 800 + (sl - 200));
      final pDex = (targetVal / 100.0).ceil() / 10000.0;
      final bonusRolls = step == 100 ? 10 : (step == 50 ? 5 : 0);
      final dexRolls = 1 + (hasShinyCharm ? 2 : 0) + bonusRolls;
      final pWild = (hasShinyCharm ? 3.0 : 1.0) / 4096.0;
      final pTotal = 1.0 - pow(1.0 - pDex, dexRolls) * (1.0 - pWild);
      return (1.0 / pTotal).clamp(1.0, 4096.0);
    }

    // 6. Massenausbrüche (Gen 9 SV — nicht PLA)
    final isPla = generation == 8.5 ||
        (game != null &&
            (game.toLowerCase().contains('arceus') ||
                game.toLowerCase().contains('hisui')));
    if (!isPla &&
        (lowerMethod.contains('ausbruch') || lowerMethod.contains('outbreak'))) {
      int extraRolls = 0;
      if (step >= 60) {
        extraRolls = 2;
      } else if (step >= 30) {
        extraRolls = 1;
      }
      int rolls = 1 + extraRolls + (hasShinyCharm ? 2 : 0);
      return 4096.0 / rolls;
    }

    // Fallback: Standard-Quote
    return generation <= 5.0 ? 8192.0 : 4096.0;
  }

  /// Prüft, ob es sich um die BDSP-Spiele handelt
  static bool isBDSP(String? game) {
    if (game == null) return false;
    final g = game.toLowerCase();
    return g.contains('bdsp') ||
        g.contains('brilliant diamond') ||
        g.contains('shining pearl') ||
        g.contains('strahlender diamant') ||
        g.contains('leuchtende perle');
  }

  /// Prüft, ob es sich um HeartGold / SoulSilver handelt.
  static bool isHGSS(String? game) {
    if (game == null) return false;
    final g = game.toLowerCase();
    return g.contains('heartgold') ||
        g.contains('soulsilver') ||
        g.contains('hgss') ||
        g.contains('hg/ss');
  }

  /// Prüft, ob es sich um Diamant / Perl / Platin handelt (ohne BDSP).
  static bool isDPPt(String? game) {
    if (game == null || isBDSP(game)) return false;
    final g = game.toLowerCase();
    return g.contains('diamant') ||
        g.contains('diamond') ||
        g.contains('perl') ||
        g.contains('pearl') ||
        g.contains('platin') ||
        g.contains('platinum') ||
        g.contains('dppt');
  }

  /// Prüft, ob es sich um Schwarz / Weiß 1 (ohne Schillerpin) handelt.
  static bool isBW1(String? game) {
    if (game == null) return false;
    final g = game.toLowerCase();
    if (g.contains('2')) return false;
    return g.contains('schwarz') ||
        g.contains('weiß') ||
        g.contains('weiss') ||
        g.contains('black') ||
        g.contains('white');
  }

  /// Prüft, ob es sich um X / Y handelt.
  static bool isXY(String? game) {
    if (game == null) return false;
    final g = game.toLowerCase();
    return g == 'x / y' ||
        g == 'x/y' ||
        g.contains('x / y') ||
        g.contains('x/y') ||
        g.contains('pokemon x') ||
        g.contains('pokemon y');
  }

  /// Prüft, ob es sich um Omega Rubin / Alpha Saphir handelt.
  static bool isORAS(String? game) {
    if (game == null) return false;
    final g = game.toLowerCase();
    return g.contains('omega') ||
        g.contains('alpha') ||
        g.contains('oras') ||
        g.contains('or/as');
  }

  /// Prüft, ob es sich um Sonne / Mond (ohne Ultra) handelt.
  static bool isSM(String? game) {
    if (game == null) return false;
    final g = game.toLowerCase();
    if (g.contains('ultra')) return false;
    return g.contains('sonne') ||
        g.contains('mond') ||
        g.contains('sun') ||
        g.contains('moon');
  }

  /// Prüft, ob der Schillerpin im angegebenen Spiel überhaupt existiert.
  static bool gameHasShinyCharm(String game, double generation) {
    if (isBDSP(game)) return true;
    if (generation < 5.0) return false;
    if (isBW1(game)) return false;
    return true;
  }

  /// Prüft, ob der Schillerpin in der angegebenen Konstellation wirkt.
  /// WICHTIG: In BDSP wirkt der Pin NUR bei der Masuda-Methode (Zucht)!
  static bool isShinyCharmApplicable(String game, String method, double generation) {
    if (isBDSP(game)) {
      final m = method.toLowerCase();
      // In BDSP wirkt der Schillerpin NUR bei Masuda / Eiern
      return m.contains('masuda') || m.contains('zucht') || m.contains('egg') || m.contains('breeding');
    }

    if (generation < 5.0) return false; // Schillerpin existiert erst ab Gen 5
    if (isBW1(game)) return false; // In Schwarz / Weiß 1 existiert der Schillerpin noch nicht

    return true;
  }

  /// Gibt ggf. einen speziellen Hinweistext zurück (z. B. BDSP Schillerpin-Bug)
  static String? getSpecialNote({
    required String game,
    required String method,
    required double generation,
    required bool hasShinyCharm,
  }) {
    if (isBDSP(game) && hasShinyCharm) {
      final m = method.toLowerCase();
      final isMasuda = m.contains('masuda') || m.contains('zucht') || m.contains('egg') || m.contains('breeding');
      if (!isMasuda) {
        return 'Hinweis: In SD/LP wirkt der Schillerpin wegen eines Spielfehlers nur bei Eiern (Masuda-Methode), nicht bei wilden Pokémon oder im Untergrund.';
      }
    }
    return null;
  }

  /// Liefert den lokalisierten Namen eines Pokéballs (z.B. Sympaball für love_ball)
  static String getLocalizedBallName(String? ballKey) {
    if (ballKey == null || ballKey.isEmpty) return '';
    final cleanKey = ballKey.replaceAll('-', '_').toLowerCase();
    final transKey = 'ball_$cleanKey';
    final translated = t[transKey]?.toString();
    if (translated != null && translated.isNotEmpty && translated != transKey) {
      return translated;
    }
    return ballKey
        .replaceAll('-', ' ')
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
        .join(' ');
  }

  /// Liefert den lokalisierten Namen der Jagdart / des Hunting-Typs
  static String getLocalizedHuntingType(String? huntingType) {
    if (huntingType == null || huntingType.isEmpty) return '';
    final key = huntingType.toLowerCase().replaceAll('-', '_');
    switch (key) {
      case 'wild':
        return t.shiny_hunt_type_wild;
      case 'breeding':
        return t.shiny_hunt_type_breeding;
      case 'trade':
        return t.shiny_hunt_type_trade;
      case 'soft_reset':
        return t.shiny_hunt_type_soft_reset;
      case 'raid':
        return t.shiny_hunt_type_raid;
      case 'fossil':
        return t.shiny_hunt_type_fossil;
      case 'gift':
        return t.shiny_hunt_type_gift;
      case 'other':
        return t.shiny_hunt_type_other;
      default:
        final trans = t['shiny_hunt_type_$key']?.toString();
        if (trans != null && trans.isNotEmpty && trans != 'shiny_hunt_type_$key') return trans;
        return huntingType;
    }
  }

  /// Liefert das passende Icon zur Jagdart
  static IconData getHuntingTypeIcon(String? huntingType) {
    final key = huntingType?.toLowerCase().replaceAll('-', '_');
    switch (key) {
      case 'trade':
        return Icons.swap_horiz_rounded;
      case 'breeding':
        return Icons.egg_outlined;
      case 'soft_reset':
        return Icons.restart_alt_rounded;
      case 'raid':
        return Icons.flash_on_rounded;
      case 'fossil':
        return Icons.hourglass_bottom_rounded;
      case 'gift':
        return Icons.card_giftcard_rounded;
      case 'wild':
      default:
        return Icons.catching_pokemon;
    }
  }

  /// Leitet eine Standard-Jagdart aus dem Preset- oder Methodennamen ab
  static String inferHuntingTypeFromMethod(String method) {
    final m = method.toLowerCase();
    if (m.contains('masuda') || m.contains('zucht') || m.contains('egg') || m.contains('breeding')) {
      return 'breeding';
    }
    if (m.contains('tausch') || m.contains('trade')) {
      return 'trade';
    }
    if (m.contains('wild') && m.contains('reset')) {
      return 'wild';
    }
    if (m.contains('reset') || m.contains('starter') || m.contains('stationary')) {
      return 'soft_reset';
    }
    if (m.contains('raid') || m.contains('dynamax')) {
      return 'raid';
    }
    if (m.contains('fossil')) {
      return 'fossil';
    }
    if (m.contains('geschenk') || m.contains('gift')) {
      return 'gift';
    }
    return 'wild';
  }

  /// Prüft synchron, ob ein Pokémon anhand seiner ID als Legendär, Mythisch oder Ultrabestie gilt.
  static bool isLegendaryOrMythicalId(int id) {
    // Gen 1
    if (id >= 144 && id <= 146) return true; // Arktos, Zapdos, Lavados
    if (id == 150 || id == 151) return true; // Mewtu, Mew
    // Gen 2
    if (id >= 243 && id <= 245) return true; // Raikou, Entei, Suicune
    if (id >= 249 && id <= 251) return true; // Lugia, Ho-Oh, Celebi
    // Gen 3
    if (id >= 377 && id <= 386) return true; // Regirock-Registeel, Latias, Latios, Kyogre, Groudon, Rayquaza, Jirachi, Deoxys
    // Gen 4
    if (id >= 480 && id <= 493) return true; // Selfe, Vesprit, Tobutz, Dialga, Palkia, Heatran, Regigigas, Giratina, Cresselia, Phione, Manaphy, Darkrai, Shaymin, Arceus
    // Gen 5
    if (id == 494) return true; // Victini
    if (id >= 638 && id <= 649) return true; // Kobalium, Terrakium, Viridium, Boreos, Voltolos, Reshiram, Zekrom, Demeteros, Kyurem, Keldeo, Meloetta, Genesect
    // Gen 6
    if (id >= 716 && id <= 721) return true; // Xerneas, Yveltal, Zygarde, Diancie, Hoopa, Volcanion
    // Gen 7
    if (id == 772 || id == 773) return true; // Typ:Null, Amigento
    if (id >= 785 && id <= 809) return true; // Kapus, Cosmog, Cosmoem, Solgaleo, Lunala, UBs, Necrozma, Magearna, Marshadow, Venicro, Agoyon, Muramura, Kopplosio, Zeraora, Meltan, Melmetal
    // Gen 8
    if (id >= 888 && id <= 898) return true; // Zacian, Zamazenta, Endynalos, Dakuma, Wulaosu, Zarude, Regieleki, Regidrago, Polar-/Phantoross, Coronospa
    if (id == 905) return true; // Cupidos
    // Gen 9
    if (id >= 1001 && id <= 1004) return true; // Schätze des Unheils
    if (id == 1007 || id == 1008) return true; // Koraidon, Miraidon
    if (id >= 1014 && id <= 1017) return true; // Drei Gefährten, Ogerpon
    if (id == 1024 || id == 1025) return true; // Terapagos, Pfirsit
    return false;
  }

  /// Prüft, ob ein Pokémon züchtbar ist (inklusive Zucht von Baby-Pokémon).
  static bool isBreedablePokemon(Pokemon? pokemon, int? pokeId) {
    final resolvedId = pokeId ?? pokemon?.id;
    // Phione (#489) is a Mythical that hatches from eggs (Manaphy/Phione + Ditto);
    // Manaphy (#490) itself cannot be hatched from eggs.
    if (resolvedId == 489) return true;
    if (pokeId != null && isLegendaryOrMythicalId(pokeId)) return false;
    if (pokemon != null) {
      if (isLegendaryOrMythicalId(pokemon.id)) return false;
      return ShinyLogicHelper.isBreedable(pokemon) || ShinyLogicHelper.isBaby(pokemon.id);
    }
    if (pokeId != null && ShinyLogicHelper.isBaby(pokeId)) return true;
    return true;
  }

  /// Liefert den vollständigen Spiel-, Generations- und Editionskontext für einen Dex-Region-Key.
  static DexGameContext getDexGameContext(String dexKey) {
    final key = dexKey.toLowerCase().trim();

    // Gen 1 / 3 (Kanto)
    if (key == 'kanto_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [1.0, 3.0],
        games: ['Rot / Blau / Gelb', 'Feuerrot / Blattgrün'],
        defaultGame: 'Feuerrot / Blattgrün',
        defaultGeneration: 3.0,
        shortLabel: 'Kanto',
      );
    }
    if (key == 'letsgo_kanto_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [7.5],
        games: ["Let's Go, Pikachu! / Evoli!"],
        defaultGame: "Let's Go, Pikachu! / Evoli!",
        defaultGeneration: 7.5,
        shortLabel: "Let's Go",
      );
    }

    // Gen 2 / 4 (Johto)
    if (key == 'johto_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [2.0],
        games: ['Gold / Silber / Kristall'],
        defaultGame: 'Gold / Silber / Kristall',
        defaultGeneration: 2.0,
        shortLabel: 'Johto',
      );
    }
    if (key == 'updated_johto_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [4.0],
        games: ['HeartGold / SoulSilver'],
        defaultGame: 'HeartGold / SoulSilver',
        defaultGeneration: 4.0,
        editionKey: 'hgss',
        shortLabel: 'HG/SS',
      );
    }

    // Gen 3 / 6 (Hoenn)
    if (key == 'hoenn_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [3.0],
        games: ['Rubin / Saphir / Smaragd'],
        defaultGame: 'Rubin / Saphir / Smaragd',
        defaultGeneration: 3.0,
        shortLabel: 'Hoenn',
      );
    }
    if (key == 'updated_hoenn_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [6.0],
        games: ['Omega Rubin / Alpha Saphir'],
        defaultGame: 'Omega Rubin / Alpha Saphir',
        defaultGeneration: 6.0,
        editionKey: 'oras',
        shortLabel: 'OR/AS',
      );
    }

    // Gen 4 (Sinnoh)
    if (key == 'sinnoh_regional' || key == 'extended_sinnoh_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [4.0],
        games: ['Diamant / Perl / Platin', 'Strahlender Diamant / Leuchtende Perle'],
        defaultGame: 'Diamant / Perl / Platin',
        defaultGeneration: 4.0,
        editionKey: 'dppt_bdsp',
        shortLabel: 'Sinnoh',
      );
    }

    // Gen 5 (Einall)
    if (key == 'unova_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [5.0],
        games: ['Schwarz / Weiß'],
        defaultGame: 'Schwarz / Weiß',
        defaultGeneration: 5.0,
        editionKey: 'bw',
        shortLabel: 'B/W',
        shortLabelKey: 'shiny_guide_short_bw',
      );
    }
    if (key == 'updated_unova_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [5.0],
        games: ['Schwarz 2 / Weiß 2'],
        defaultGame: 'Schwarz 2 / Weiß 2',
        defaultGeneration: 5.0,
        editionKey: 'b2w2',
        shortLabel: 'B2/W2',
        shortLabelKey: 'shiny_guide_short_b2w2',
      );
    }

    // Gen 6 (Kalos)
    if (key.startsWith('kalos_')) {
      return const DexGameContext(
        isRegional: true,
        generations: [6.0],
        games: ['X / Y'],
        defaultGame: 'X / Y',
        defaultGeneration: 6.0,
        editionKey: 'xy',
        shortLabel: 'X/Y',
      );
    }

    // Gen 7 (Alola)
    if (key.contains('alola') ||
        key.contains('melemele') ||
        key.contains('akala') ||
        key.contains('ulaula') ||
        key.contains('poni')) {
      if (key.startsWith('updated_')) {
        return const DexGameContext(
          isRegional: true,
          generations: [7.0],
          games: ['Ultra Sonne / Ultra Mond'],
          defaultGame: 'Ultra Sonne / Ultra Mond',
          defaultGeneration: 7.0,
          editionKey: 'usum',
          shortLabel: 'US/UM',
          shortLabelKey: 'shiny_guide_short_usum',
        );
      }
      return const DexGameContext(
        isRegional: true,
        generations: [7.0],
        games: ['Sonne / Mond'],
        defaultGame: 'Sonne / Mond',
        defaultGeneration: 7.0,
        editionKey: 'sm',
        shortLabel: 'S/M',
        shortLabelKey: 'shiny_guide_short_sm',
      );
    }

    // Gen 8 (Galar / Hisui)
    if (key == 'galar_regional' ||
        key == 'isle_of_armor_regional' ||
        key == 'crown_tundra_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [8.0],
        games: ['Schwert / Schild'],
        defaultGame: 'Schwert / Schild',
        defaultGeneration: 8.0,
        shortLabel: 'Galar',
      );
    }
    if (key == 'hisui_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [8.5],
        games: ['Legenden: Arceus'],
        defaultGame: 'Legenden: Arceus',
        defaultGeneration: 8.5,
        shortLabel: 'Hisui',
      );
    }

    // Gen 9 (Paldea)
    if (key == 'paldea_regional' ||
        key == 'kitakami_regional' ||
        key == 'blueberry_regional') {
      return const DexGameContext(
        isRegional: true,
        generations: [9.0],
        games: ['Karmesin / Purpur'],
        defaultGame: 'Karmesin / Purpur',
        defaultGeneration: 9.0,
        shortLabel: 'Paldea',
      );
    }

    // Gen 9.5 (Legends: Z-A)
    if (key.contains('lumiose')) {
      return const DexGameContext(
        isRegional: true,
        generations: [9.5],
        games: ['Legenden: Z-A'],
        defaultGame: 'Legenden: Z-A',
        defaultGeneration: 9.5,
        shortLabel: 'Z-A',
      );
    }

    // National, Custom, Special, or unknown -> unfiltered
    return const DexGameContext(
      isRegional: false,
      generations: [],
      games: [],
      defaultGame: 'Karmesin / Purpur',
      defaultGeneration: 9.0,
      shortLabel: 'Dex',
    );
  }

  /// Erkennt Spiel & Generation anhand eines verknüpften Dex-Keys (Smart Defaults)
  static ({String game, double generation}) detectGameAndGenForDex(String dexKey) {
    final ctx = getDexGameContext(dexKey);
    return (game: ctx.defaultGame, generation: ctx.defaultGeneration);
  }

  /// Liefert alle vordefinierten Methoden-Presets für die angegebene Generation / das Spiel
  static List<ShinyMethodPreset> getPresetsForGameAndGen(String game, double generation) {
    final presets = <ShinyMethodPreset>[];

    // BDSP Remake
    if (isBDSP(game)) {
      presets.add(const ShinyMethodPreset(
        name: 'Wild / Soft Reset',
        description: 'Standard-Begegnung oder Soft-Reset in SD/LP (1/4096)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 4096.0, // Pin wirkt wegen Bug nicht!
        warningNote: 'In SD/LP wirkt der Schillerpin wegen eines Bugs nur bei Masuda-Zucht!',
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode (Zucht)',
        description: 'Zucht mit zwei Pokémon unterschiedlicher Sprachregionen (1/683)',
        defaultBaseOdds: 682.67,
        oddsWithCharm: 512.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Poké-Radar (Kette 40+)',
        description: 'Volle Radar-Kette erreicht (1/99)',
        defaultBaseOdds: 99.0,
        oddsWithCharm: 99.0,
        isChainMethod: true,
        maxChain: 40,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Untergrund-Höhlen',
        description: 'Begegnungen im Untergrund (1/4096)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 4096.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 1 (RBY)
    if (generation == 1.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Über DVs in Gen 1 bestimmt (1/8192)',
        defaultBaseOdds: 8192.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Pokémon-Turm / Silph Scope',
        description: 'DV-Reroll durch Silph Scope im Pokémon-Turm (1/8192)',
        defaultBaseOdds: 8192.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 2 (GSK)
    if (generation == 2.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Standard-Quote der 2. Generation (1/8192)',
        defaultBaseOdds: 8192.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Shiny-Zucht / Ditto-Glitch',
        description: 'Zucht mit schillerndem Ditto oder Zuchtpartner (1/64)',
        defaultBaseOdds: 64.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Kurioses Ei / Odd Egg (Kristall)',
        description: 'Ei aus der Kristall-Pension (14% westlich = 1/7,14)',
        defaultBaseOdds: 100.0 / 14.0, // 7.142857
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 3 (RSE / FRLG)
    if (generation == 3.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Standard-Quote der 3. Generation (1/8192)',
        defaultBaseOdds: 8192.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Safari-Zone',
        description: 'Safari-Begegnung (1/8192)',
        defaultBaseOdds: 8192.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 4 (DPPt & HGSS)
    if (generation == 4.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Standard-Quote der 4. Generation (1/8192)',
        defaultBaseOdds: 8192.0,
      ));
      if (!isDPPt(game)) {
        presets.add(const ShinyMethodPreset(
          name: 'HGSS Starter Soft Reset',
          description: '3 Starter-Bälle gleichzeitig einsehbar (1/8192 mit k=3)',
          defaultBaseOdds: 8192.0,
          defaultSpawns: 3,
        ));
      }
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode',
        description: 'Internationale Zucht (1/1638)',
        defaultBaseOdds: 1638.4,
      ));
      if (!isHGSS(game)) {
        presets.add(const ShinyMethodPreset(
          name: 'Poké-Radar (Kette 40+)',
          description: 'Radar-Kette ab 40 (1/200)',
          defaultBaseOdds: 200.0,
          isChainMethod: true,
          maxChain: 40,
        ));
      }
      presets.add(const ShinyMethodPreset(
        name: 'Cute Charm Glitch',
        description: 'Charmebolzen-Glitch bei passender TID/SID (21,34% = 1/4,686)',
        defaultBaseOdds: 100.0 / 21.34, // 4.6860356
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 5 (BW & B2W2)
    if (generation == 5.0) {
      final hasCharmInGame = !isBW1(game);
      presets.add(ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: hasCharmInGame
            ? 'Standard-Quote Gen 5 (1/8192 ohne Pin, 1/2730 mit Pin)'
            : 'Standard-Quote Gen 5 (1/8192)',
        defaultBaseOdds: 8192.0,
        oddsWithCharm: hasCharmInGame ? 8192.0 / 3.0 : null, // 2730.67
      ));
      presets.add(ShinyMethodPreset(
        name: 'Masuda-Methode',
        description: hasCharmInGame
            ? 'Internationale Zucht (1/1365 ohne Pin, 1/1024 mit Pin)'
            : 'Internationale Zucht (1/1365)',
        defaultBaseOdds: 1365.33,
        oddsWithCharm: hasCharmInGame ? 1024.0 : null,
      ));
      presets.add(ShinyMethodPreset(
        name: 'Doppelgras-Begegnung',
        description: 'Dunkles Gras mit zwei wilden Pokémon (k=2)',
        defaultBaseOdds: 8192.0,
        oddsWithCharm: hasCharmInGame ? 8192.0 / 3.0 : null,
        defaultSpawns: 2,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 6 (XY & ORAS)
    if (generation == 6.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Ab Gen 6 halbierte Basis-Quote (1/4096 ohne Pin, 1/1365 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 4096.0 / 3.0, // 1365.33
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode',
        description: 'Internationale Zucht (1/683 ohne Pin, 1/512 mit Pin)',
        defaultBaseOdds: 682.67,
        oddsWithCharm: 512.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Hordenkämpfe',
        description: '5 wilde Pokémon gleichzeitig (k=5, 1/4096)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 4096.0 / 3.0,
        defaultSpawns: 5,
      ));
      if (!isORAS(game)) {
        presets.add(const ShinyMethodPreset(
          name: 'Kontaktsafari (Friend Safari)',
          description: 'Erhöhte Quote in der Kontaktsafari (1/819 ohne Pin, 1/585 mit Pin)',
          defaultBaseOdds: 4096.0 / 5.0,
          oddsWithCharm: 4096.0 / 7.0,
        ));
      }
      presets.add(const ShinyMethodPreset(
        name: 'Kettensurfen / Chain Fishing',
        description: 'Angel-Serie ab Kette 20 (ca. 1/100)',
        defaultBaseOdds: 100.0,
        oddsWithCharm: 95.25,
        isChainMethod: true,
        maxChain: 20,
      ));
      if (!isORAS(game)) {
        presets.add(const ShinyMethodPreset(
          name: 'Poké-Radar (Kette 40+)',
          description: 'Volle Radar-Kette ab 40 (1/200)',
          defaultBaseOdds: 200.0,
          oddsWithCharm: 200.0,
          isChainMethod: true,
          maxChain: 40,
        ));
      }
      if (!isXY(game)) {
        presets.add(const ShinyMethodPreset(
          name: 'DexNav (ORAS)',
          description: 'Such-Level 999 mit Kette (bis zu 1/173)',
          defaultBaseOdds: 173.0,
          oddsWithCharm: 173.0,
          isChainMethod: true,
        ));
      }
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 7 (SM & USUM)
    if (generation == 7.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Standard-Quote Gen 7 (1/4096 ohne Pin, 1/1365 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 1365.33,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode',
        description: 'Internationale Zucht (1/683 ohne Pin, 1/512 mit Pin)',
        defaultBaseOdds: 682.67,
        oddsWithCharm: 512.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'SOS-Chains (Kette 31+)',
        description: 'Hilferuf-Kette ab 31 (1/1024 ohne Pin, 1/683 mit Pin)',
        defaultBaseOdds: 1024.0,
        oddsWithCharm: 682.67,
        isChainMethod: true,
        maxChain: 31,
      ));
      if (!isSM(game)) {
        presets.add(const ShinyMethodPreset(
          name: 'Ultrapforte (Ultra Wormhole)',
          description: 'Sehr hohe Shiny-Chance bis zu 36% (1/2,78)',
          defaultBaseOdds: 100.0 / 36.0,
          oddsWithCharm: 100.0 / 36.0,
        ));
      }
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 7.5 (Let's Go Pikachu / Eevee)
    if (generation == 7.5) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild',
        description: 'Standard-Quote (1/4096 ohne Pin, 1/1365 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 1365.33,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Fangserie 31+ (mit Lockduft)',
        description: 'Fangserie 31+ mit Lockparfüm (1/315 ohne Pin, 1/273 mit Pin)',
        defaultBaseOdds: 4096.0 / 13.0,
        oddsWithCharm: 4096.0 / 15.0,
        isChainMethod: true,
        maxChain: 31,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 8 (Sword / Shield)
    if (generation == 8.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Standard-Quote (1/4096 ohne Pin, 1/1365 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 1365.33,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode',
        description: 'Internationale Zucht (1/683 ohne Pin, 1/512 mit Pin)',
        defaultBaseOdds: 682.67,
        oddsWithCharm: 512.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'KO-Methode (500+ Besiegte)',
        description: 'Erhöhte Würfe bei brillanten Auren (1/585 ohne Pin, 1/455 mit Pin)',
        defaultBaseOdds: 4096.0 / 7.0,
        oddsWithCharm: 4096.0 / 9.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Dynamax-Abenteuer',
        description: 'Dynamax-Abenteuer im Kronen-Schneeland (1/300 ohne Pin, 1/100 mit Pin!)',
        defaultBaseOdds: 300.0,
        oddsWithCharm: 100.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 8.5 (Legends: Arceus)
    if (generation == 8.5) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild',
        description: 'Standard-Quote (1/4096 ohne Pin, 1/819 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 4096.0 / 5.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Massenausbruch (Outbreak)',
        description: 'Massenausbruch (1/158 ohne Pin, 1/128 mit Pin)',
        defaultBaseOdds: 158.0,
        oddsWithCharm: 128.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Mega-Auflauf (MMO)',
        description: 'Mega-Auflauf im Regen / Schnee (1/315 ohne Pin, 1/216 mit Pin)',
        defaultBaseOdds: 315.0,
        oddsWithCharm: 216.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 9 (Scarlet / Violet)
    if (generation == 9.0) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild',
        description: 'Standard-Quote (1/4096 ohne Pin, 1/1365 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 1365.33,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode (Picknick-Zucht)',
        description: 'Picknick-Zucht mit fremder Sprache (1/683 ohne Pin, 1/512 mit Pin)',
        defaultBaseOdds: 682.67,
        oddsWithCharm: 512.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Massenausbruch 60+',
        description: '60 Pokémon im Ausbruch besiegt (1/1365 ohne Pin, 1/819 mit Pin)',
        defaultBaseOdds: 1365.33,
        oddsWithCharm: 819.2,
        isChainMethod: true,
        maxChain: 60,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Sandwich Schillerkraft Lv 3',
        description: 'Schillerkraft Stufe 3 (1/1024 ohne Pin, 1/683 mit Pin)',
        defaultBaseOdds: 1024.0,
        oddsWithCharm: 682.67,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Ausbruch 60+ & Sandwich Lv 3 & Pin',
        description: 'Optimale Vorbereitung in Paldea (1/512)',
        defaultBaseOdds: 512.0,
        oddsWithCharm: 512.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Gen 9.5 (Legends: Z-A)
    if (generation == 9.5) {
      presets.add(const ShinyMethodPreset(
        name: 'Standard Wild / Soft Reset',
        description: 'Standard-Quote (1/4096 ohne Pin, 1/1365 mit Pin)',
        defaultBaseOdds: 4096.0,
        oddsWithCharm: 1365.33,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Masuda-Methode / Zucht',
        description: 'Zucht mit ausländischem Partner (1/683 ohne Pin, 1/512 mit Pin)',
        defaultBaseOdds: 682.67,
        oddsWithCharm: 512.0,
      ));
      presets.add(const ShinyMethodPreset(
        name: 'Spezial-Methode (Legends: Z-A)',
        description: 'Erhöhte Chance in Illumina City (1/512)',
        defaultBaseOdds: 512.0,
        oddsWithCharm: 512.0,
      ));
      _addCustomPreset(presets);
      return presets;
    }

    // Fallback
    presets.add(const ShinyMethodPreset(
      name: 'Standard Wild',
      defaultBaseOdds: 4096.0,
      oddsWithCharm: 1365.33,
    ));
    _addCustomPreset(presets);
    return presets;
  }

  static void _addCustomPreset(List<ShinyMethodPreset> list) {
    list.add(const ShinyMethodPreset(
      name: 'Benutzerdefiniert / Eigene Odds',
      description: 'Freie Eingabe von Nenner D und Multi-Spawns k',
      defaultBaseOdds: 4096.0,
      defaultSpawns: 1,
    ));
  }
}
