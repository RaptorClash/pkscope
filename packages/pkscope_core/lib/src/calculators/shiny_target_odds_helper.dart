import '../models/pokemon.dart';
import '../models/shiny_hunt.dart';

/// Classifies how a Pokémon form affects shiny hunting target probabilities.
enum FormOddsCategory {
  /// Permanent, randomly rolled forms (e.g., Unown, Sinistea antique, Maushold family-of-three).
  randomPermanent,

  /// Forms that can be freely changed or temporarily triggered (e.g., Rotom, Deoxys, Mega, Gmax, Deerling).
  switchableOrTemporary,

  /// Forms determined by region, game version, biome, or controlled encounter pool (e.g., Shellos, Basculin, Regional).
  regionalOrControlled,

  /// Forms strictly coupled to gender (`male`/`female` entries), linked to target gender so odds are never double-counted.
  genderCoupled,
}

/// Curated probability specification for a species' non-standard forms.
class FormOddsSpec {
  final FormOddsCategory category;
  final Map<String, double> probabilities;
  final bool supportsCollectionHunt;
  final bool stripMeteorSuffix;
  final Set<String> exemptSpecialForms;

  const FormOddsSpec({
    required this.category,
    this.probabilities = const {},
    this.supportsCollectionHunt = false,
    this.stripMeteorSuffix = false,
    this.exemptSpecialForms = const {},
  });
}

/// Pure-Dart calculator for target gender, Cute Charm, and form probabilities in Shiny Hunts.
///
/// `ShinyHunt.baseOdds` always stores the general shiny odds (e.g. 8192 or 4096).
/// This helper derives combined target odds dynamically as `baseOdds / (genderProb * formProb)`.
class ShinyTargetOddsHelper {
  ShinyTargetOddsHelper._();

  static const Set<int> genderCoupledSpeciesIds = {
    592, // Frillish
    593, // Jellicent
    668, // Pyroar
    678, // Meowstic
    876, // Indeedee
    902, // Basculegion
    916, // Oinkologne
  };

  static const Set<int> switchableFormSpeciesIds = {
    351, // Castform
    386, // Deoxys
    412, // Burmy
    413, // Wormadam
    414, // Mothim
    421, // Cherrim
    479, // Rotom
    483, // Dialga
    484, // Palkia
    487, // Giratina
    492, // Shaymin
    493, // Arceus
    555, // Darmanitan
    585, // Deerling (season/biome-controlled)
    586, // Sawsbuck (season/biome-controlled)
    641, // Tornadus
    642, // Thundurus
    645, // Landorus
    646, // Kyurem
    647, // Keldeo
    648, // Meloetta
    649, // Genesect
    676, // Furfrou
    681, // Aegislash
    716, // Xerneas
    718, // Zygarde
    720, // Hoopa
    741, // Oricorio
    746, // Wishiwashi
    773, // Silvally
    778, // Mimikyu
    800, // Necrozma
    845, // Cramorant
    875, // Eiscue
    877, // Morpeko
    888, // Zacian
    889, // Zamazenta
    890, // Eternatus
    898, // Calyrex
    905, // Enamorus
    964, // Palafin
    1007, // Koraidon
    1008, // Miraidon
    1017, // Ogerpon
    1024, // Terapagos
  };

  static const Set<int> regionalOrControlledSpeciesIds = {
    422, // Shellos
    423, // Gastrodon
    550, // Basculin
    664, // Scatterbug
    665, // Spewpa
    666, // Vivillon
    744, // Rockruff
    745, // Lycanroc
    999, // Gimmighoul
  };

  static final Map<String, double> _unownProbabilities = {
    for (final c in 'abcdefghijklmnopqrstuvwxyz'.split('')) c: 1.0 / 28.0,
    'exclamation': 1.0 / 28.0,
    'question': 1.0 / 28.0,
  };

  static const Map<String, double> _miniorProbabilities = {
    'red': 1.0 / 7.0,
    'orange': 1.0 / 7.0,
    'yellow': 1.0 / 7.0,
    'green': 1.0 / 7.0,
    'blue': 1.0 / 7.0,
    'indigo': 1.0 / 7.0,
    'violet': 1.0 / 7.0,
  };

  static const Map<String, double> _flabebeProbabilities = {
    'red': 0.2,
    'yellow': 0.2,
    'orange': 0.2,
    'blue': 0.2,
    'white': 0.2,
  };

  static const Map<String, double> _pumpkabooProbabilities = {
    'average': 0.50,
    'small': 0.30,
    'large': 0.15,
    'super': 0.05,
  };

  static final Map<int, FormOddsSpec> _randomSpecs = {
    201: FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _unownProbabilities,
      supportsCollectionHunt: true,
    ),
    669: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _flabebeProbabilities,
      supportsCollectionHunt: true,
    ),
    670: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _flabebeProbabilities,
      supportsCollectionHunt: true,
      exemptSpecialForms: {'eternal'},
    ),
    671: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _flabebeProbabilities,
      supportsCollectionHunt: true,
    ),
    710: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _pumpkabooProbabilities,
      supportsCollectionHunt: true,
    ),
    711: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _pumpkabooProbabilities,
      supportsCollectionHunt: true,
    ),
    774: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: _miniorProbabilities,
      supportsCollectionHunt: true,
      stripMeteorSuffix: true,
    ),
    849: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'amped': 13.0 / 25.0,
        'low-key': 12.0 / 25.0,
      },
    ),
    854: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'phony': 0.99,
        'antique': 0.01,
      },
    ),
    855: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'phony': 0.99,
        'antique': 0.01,
      },
    ),
    925: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'family-of-four': 0.99,
        'family-of-three': 0.01,
      },
    ),
    931: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'green-plumage': 0.25,
        'blue-plumage': 0.25,
        'yellow-plumage': 0.25,
        'white-plumage': 0.25,
      },
      supportsCollectionHunt: true,
    ),
    978: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'curly': 1.0 / 3.0,
        'droopy': 1.0 / 3.0,
        'stretchy': 1.0 / 3.0,
      },
      supportsCollectionHunt: true,
    ),
    982: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'two-segment': 0.99,
        'three-segment': 0.01,
      },
    ),
    1012: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'counterfeit': 0.99,
        'artisan': 0.01,
      },
    ),
    1013: const FormOddsSpec(
      category: FormOddsCategory.randomPermanent,
      probabilities: {
        'unremarkable': 0.99,
        'masterpiece': 0.01,
      },
    ),
  };

  /// Returns `true` if [pokemonId] supports the optional multi-form Sammel-Hunt mode.
  static bool supportsCollectionHunt(int pokemonId) =>
      _randomSpecs[pokemonId]?.supportsCollectionHunt ?? false;

  /// Normalizes a raw form identifier for catalog lookups.
  static String normalizeFormKey(String formName) =>
      formName.trim().toLowerCase();

  /// Returns the normalized color/group key for a form within [pokemonId].
  static String canonicalFormKey(int pokemonId, String formName) {
    var key = normalizeFormKey(formName);
    final spec = _randomSpecs[pokemonId];
    if (spec != null && spec.stripMeteorSuffix) {
      if (key.endsWith('-meteor')) {
        key = key.substring(0, key.length - '-meteor'.length);
      } else if (key.endsWith('-core')) {
        key = key.substring(0, key.length - '-core'.length);
      }
    }
    return key;
  }

  /// Returns `true` if Cute Charm (66.7% desired gender) applies in this hunting context.
  static bool isCuteCharmApplicable({
    required int genderRate,
    required String? targetGender,
    required double generation,
    required String? huntingType,
  }) {
    if (genderRate < 1 || genderRate > 7) return false;
    final g = targetGender?.trim().toLowerCase();
    if (g != 'male' && g != 'female') return false;
    if (generation < 4.0 || generation > 8.0) return false;
    final ht = huntingType?.trim().toLowerCase();
    if (ht != null && ht.isNotEmpty && ht != 'wild') return false;
    return true;
  }

  /// Returns the probability in `(0.0, 1.0]` of encountering [targetGender] given [genderRate].
  static double genderProbability(
    int genderRate,
    String? targetGender, {
    bool useCuteCharm = false,
    double generation = 9.0,
    String? huntingType,
  }) {
    final g = targetGender?.trim().toLowerCase();
    if (g == null || g.isEmpty || g == 'any') return 1.0;
    if (genderRate < 1 || genderRate > 7) return 1.0;

    if (useCuteCharm &&
        isCuteCharmApplicable(
          genderRate: genderRate,
          targetGender: g,
          generation: generation,
          huntingType: huntingType,
        )) {
      return 2.0 / 3.0;
    }

    final femaleProb = genderRate / 8.0;
    if (g == 'female') return femaleProb;
    if (g == 'male') return 1.0 - femaleProb;
    return 1.0;
  }

  /// Determines the [FormOddsCategory] for a species/form pair.
  static FormOddsCategory formCategory(
    int pokemonId, {
    PokemonForm? form,
    String? formName,
  }) {
    final effectiveName = normalizeFormKey(form?.name ?? formName ?? '');
    if (genderCoupledSpeciesIds.contains(pokemonId) ||
        effectiveName == 'male' ||
        effectiveName == 'female') {
      return FormOddsCategory.genderCoupled;
    }

    if (form != null) {
      if (form.formType == 'mega' || form.formType == 'gmax') {
        return FormOddsCategory.switchableOrTemporary;
      }
      if (form.formType == 'regional') {
        return FormOddsCategory.regionalOrControlled;
      }
    }

    final spec = _randomSpecs[pokemonId];
    if (spec != null) {
      if (spec.exemptSpecialForms.contains(effectiveName)) {
        return FormOddsCategory.regionalOrControlled;
      }
      return spec.category;
    }

    if (switchableFormSpeciesIds.contains(pokemonId)) {
      return FormOddsCategory.switchableOrTemporary;
    }

    if (regionalOrControlledSpeciesIds.contains(pokemonId)) {
      return FormOddsCategory.regionalOrControlled;
    }

    return FormOddsCategory.regionalOrControlled;
  }

  /// Returns the probability in `(0.0, 1.0]` for the curated default of a single form.
  static double? defaultSingleFormProbability(int pokemonId, String formName) {
    final spec = _randomSpecs[pokemonId];
    if (spec == null) return null;
    final key = canonicalFormKey(pokemonId, formName);
    if (spec.exemptSpecialForms.contains(key)) return 1.0;
    return spec.probabilities[key];
  }

  /// Returns the combined probability in `(0.0, 1.0]` of encountering any form in [targetForms].
  ///
  /// When [customFormProbability] is a finite value in `(0.0, 1.0]`, it overrides the catalog.
  static double formProbability(
    int pokemonId,
    List<String> targetForms, {
    double? customFormProbability,
  }) {
    final cleaned = targetForms
        .map(normalizeFormKey)
        .where((f) => f.isNotEmpty && f != 'any')
        .toList();

    if (cleaned.isEmpty) return 1.0;

    if (customFormProbability != null &&
        customFormProbability.isFinite &&
        customFormProbability > 0.0 &&
        customFormProbability <= 1.0) {
      return customFormProbability;
    }

    if (genderCoupledSpeciesIds.contains(pokemonId)) return 1.0;

    final spec = _randomSpecs[pokemonId];
    if (spec == null) return 1.0;

    final seenCanonicalKeys = <String>{};
    double sum = 0.0;
    bool matchedAny = false;

    for (final raw in cleaned) {
      final canonical = canonicalFormKey(pokemonId, raw);
      if (!seenCanonicalKeys.add(canonical)) continue;
      if (canonical == 'male' || canonical == 'female') continue;
      if (spec.exemptSpecialForms.contains(canonical)) {
        return 1.0;
      }
      final p = spec.probabilities[canonical];
      if (p != null && p > 0.0) {
        sum += p;
        matchedAny = true;
      }
    }

    if (!matchedAny) return 1.0;
    return sum.clamp(0.000001, 1.0);
  }

  /// Computes the combined target factor `genderProb * formProb` clamped to `(0.0, 1.0]`.
  static double combinedTargetFactor(
    ShinyHunt hunt, {
    int? genderRate,
  }) {
    final gProb = genderRate != null
        ? genderProbability(
            genderRate,
            hunt.targetGender,
            useCuteCharm: hunt.useCuteCharm,
            generation: hunt.generation,
            huntingType: hunt.huntingType,
          )
        : 1.0;

    final fProb = formProbability(
      hunt.pokemonId,
      hunt.targetForms,
      customFormProbability: hunt.customFormProbability,
    );

    return (gProb * fProb).clamp(0.000001, 1.0);
  }

  /// Computes the effective combined target odds denominator (e.g. `65536.0` for 1:65536).
  static double effectiveTargetOdds(
    ShinyHunt hunt, {
    int? genderRate,
  }) {
    if (hunt.baseOdds <= 0) return 0.0;
    final factor = combinedTargetFactor(hunt, genderRate: genderRate);
    return hunt.baseOdds / factor;
  }

  /// Returns `true` when target gender/form settings reduce probability below 100%.
  static bool hasActiveTargetModifier(
    ShinyHunt hunt, {
    int? genderRate,
  }) {
    return combinedTargetFactor(hunt, genderRate: genderRate) < 0.9999;
  }
}
