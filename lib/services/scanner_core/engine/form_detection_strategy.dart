import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../desktop_tracker/desktop_capture_driver.dart';
import '../media/visual_form_color_matcher.dart';
import '../ml/ml_visual_form_strategy.dart';
import '../models/scanner_event.dart';
import '../models/scanner_settings.dart';
import 'ocr_detection_engine.dart';

/// Input context provided to each [FormDetectionStrategy] in the cascade.
class FormDetectionContext {
  final Pokemon pokemon;
  final OcrParseResult parseResult;
  final UserDex? targetDex;
  final CapturedFrame? frame;
  final Future<CapturedFrame?> Function()? captureFrameOnDemand;
  final bool frameIsPreCropped;
  final ScannerSettings settings;

  const FormDetectionContext({
    required this.pokemon,
    required this.parseResult,
    this.targetDex,
    this.frame,
    this.captureFrameOnDemand,
    this.frameIsPreCropped = false,
    required this.settings,
  });
}

/// Output produced when a [FormDetectionStrategy] identifies a specific form.
class ResolvedFormResult {
  final String formName;
  final int? imageId;
  final FormDetectionSource source;
  final double confidence;

  const ResolvedFormResult({
    required this.formName,
    this.imageId,
    required this.source,
    this.confidence = 1.0,
  });
}

/// Pluggable form-detection strategy interface.
///
/// Additional detectors (such as a future optional ML image classifier) can
/// implement this interface and be appended to [ScannerFormResolver].
abstract class FormDetectionStrategy {
  ResolvedFormResult? detect(FormDetectionContext context);
}

/// Stage 1: Matches explicit form keywords extracted from OCR text
/// (e.g. `alola`, `galar`, `hisui`, `paldea`, `mega-x`, `gmax`, `wash`).
class OcrTextFormStrategy implements FormDetectionStrategy {
  @override
  ResolvedFormResult? detect(FormDetectionContext context) {
    final hint = context.parseResult.formHint?.trim().toLowerCase();
    if (hint == null || hint.isEmpty) return null;

    final forms = context.pokemon.forms;
    if (forms.isEmpty) return null;

    // 1. Exact form name match (e.g. 'alola', 'mega-x', 'gmax', 'wash')
    for (final form in forms) {
      if (form.name.toLowerCase() == hint) {
        return ResolvedFormResult(
          formName: form.name,
          imageId: form.imageId,
          source: FormDetectionSource.ocrText,
        );
      }
    }

    // 2. Prefix / family match (e.g. hint 'paldea' -> 'paldea-combat', 'mega' -> single mega form)
    final prefixMatches = forms
        .where((f) => f.name.toLowerCase().startsWith('$hint-'))
        .toList();
    if (prefixMatches.length == 1) {
      final match = prefixMatches.first;
      return ResolvedFormResult(
        formName: match.name,
        imageId: match.imageId,
        source: FormDetectionSource.ocrText,
      );
    }

    return null;
  }
}

/// Uses `♂` / `♀` parsed from OCR text for explicit `male` / `female` forms
/// (e.g. Meowstic, Indeedee, Pyroar) and/or synthetic visual gender differences.
class OcrGenderFormStrategy implements FormDetectionStrategy {
  /// Whether to match explicit `male` / `female` entries in `pokemon.forms`.
  final bool includeExplicitForms;

  /// Whether to emit synthetic `male` / `female` variants when
  /// `pokemon.hasGenderDifferences` is true (guarded by `targetDex.includeGenders`).
  final bool includeSyntheticGender;

  const OcrGenderFormStrategy({
    this.includeExplicitForms = true,
    this.includeSyntheticGender = true,
  });

  @override
  ResolvedFormResult? detect(FormDetectionContext context) {
    final gender = context.parseResult.gender;
    if (gender != 'male' && gender != 'female') return null;

    final pokemon = context.pokemon;
    if (includeExplicitForms) {
      for (final form in pokemon.forms) {
        if (form.name.toLowerCase() == gender) {
          return ResolvedFormResult(
            formName: form.name,
            imageId: form.imageId,
            source: FormDetectionSource.ocrGender,
          );
        }
      }
    }

    if (includeSyntheticGender &&
        pokemon.hasGenderDifferences &&
        (context.targetDex == null || context.targetDex!.includeGenders)) {
      return ResolvedFormResult(
        formName: gender!,
        imageId: pokemon.id,
        source: FormDetectionSource.ocrGender,
      );
    }

    return null;
  }
}

/// Stage 3: Resolves an unambiguous native regional or special-dex form from
/// the active target [UserDex] (e.g. Vulpix inside an Alola Dex).
class DexContextFormStrategy implements FormDetectionStrategy {
  static bool isNativeRegionalForm(PokemonForm form, String region) {
    if (form.formType != 'regional') return false;
    if ((region.contains('alola') ||
            region.contains('melemele') ||
            region.contains('akala') ||
            region.contains('ulaula') ||
            region.contains('poni')) &&
        form.name.contains('alola')) {
      return true;
    }
    if ((region.contains('galar') ||
            region.contains('isle_of_armor') ||
            region.contains('crown_tundra')) &&
        form.name.contains('galar')) {
      return true;
    }
    if (region.contains('hisui') && form.name.contains('hisui')) return true;
    if (region.contains('paldea') && form.name.contains('paldea')) return true;
    return false;
  }

  @override
  ResolvedFormResult? detect(FormDetectionContext context) {
    final dex = context.targetDex;
    if (dex == null) return null;

    final pokemon = context.pokemon;
    if (pokemon.forms.length <= 1) return null;

    final isMegaDex = dex.region == 'mega_dex';
    if (isMegaDex) {
      final megas = pokemon.forms.where((f) => f.formType == 'mega').toList();
      if (megas.length == 1) {
        return ResolvedFormResult(
          formName: megas.first.name,
          imageId: megas.first.imageId,
          source: FormDetectionSource.dexContext,
        );
      }
      return null;
    }

    final dexGen = DexLogicHelper.getMaxGenForDex(dex.region);
    final isNational = dex.region == 'national_overall';
    final nativeRegionals = pokemon.forms
        .where((f) => isNativeRegionalForm(f, dex.region))
        .toList();

    // Native regional replacement (matches DexEntryBuilder: when includeRegional is false
    // and a native regional form exists for this region, normal is omitted in favor of the regional form).
    if (nativeRegionals.length == 1 && !dex.includeRegional) {
      final regional = nativeRegionals.first;
      return ResolvedFormResult(
        formName: regional.name,
        imageId: regional.imageId,
        source: FormDetectionSource.dexContext,
      );
    }

    // Also check if only a single non-glitch form is eligible in this Dex generation/settings
    final eligible = <PokemonForm>[];
    for (final form in pokemon.forms) {
      if (form.name == 'vc_glitch' || form.name.contains('glitch')) continue;
      if (form.formType == 'regional' &&
          !dex.includeRegional &&
          !isNativeRegionalForm(form, dex.region)) {
        continue;
      }
      if (form.formType == 'mega' && !dex.includeMega) continue;
      if (form.formType == 'gmax' && !dex.includeGMax) continue;
      if (form.formType == 'other' &&
          !dex.includeOther &&
          form.name != 'normal' &&
          pokemon.forms.first.name != form.name) {
        continue;
      }
      final whitelisted = form.exclusiveRegions.contains(dex.region);
      if (form.exclusiveRegions.isNotEmpty && !isNational && !whitelisted) {
        continue;
      }
      if (!isNational && !whitelisted && form.minGen > dexGen) {
        continue;
      }
      eligible.add(form);
    }

    if (eligible.length == 1 && eligible.first.name != 'normal') {
      final only = eligible.first;
      return ResolvedFormResult(
        formName: only.name,
        imageId: only.imageId,
        source: FormDetectionSource.dexContext,
      );
    }

    return null;
  }
}

/// Stage 4: Lightweight pure-Dart HSV color profile matcher for multi-form
/// Pokémon with visually distinct color palettes (Deerling, Shellos, Flabébé, etc.).
class VisualColorFormStrategy implements FormDetectionStrategy {
  final VisualFormColorMatcher matcher;

  const VisualColorFormStrategy(this.matcher);

  List<String>? _eligibleCandidateForms(FormDetectionContext context) {
    if (!context.settings.enableVisualFormDetection) return null;
    final pokemon = context.pokemon;
    if (!matcher.hasProfilesFor(pokemon.id)) return null;

    final candidates = pokemon.forms
        .where((f) => !f.name.contains('glitch'))
        .map((f) => f.name)
        .toList(growable: false);
    return candidates.length >= 2 ? candidates : null;
  }

  ResolvedFormResult? _matchWithFrame(
    FormDetectionContext context,
    CapturedFrame frame,
    List<String> candidates,
  ) {
    final pokemon = context.pokemon;
    final match = matcher.matchForm(
      pokemonId: pokemon.id,
      frame: frame,
      candidateForms: candidates,
      useFullFrame: context.frameIsPreCropped,
      spriteRegion: !context.frameIsPreCropped &&
              context.settings.spriteZoneScreenRegion != null &&
              !context.settings.spriteZoneScreenRegion!.isAbsoluteScreen
          ? context.settings.spriteZoneScreenRegion
          : null,
    );
    if (match == null) return null;

    int imageId = pokemon.id;
    for (final form in pokemon.forms) {
      if (form.name == match.formName) {
        imageId = form.imageId;
        break;
      }
    }

    return ResolvedFormResult(
      formName: match.formName,
      imageId: imageId,
      source: FormDetectionSource.visualColor,
      confidence: match.confidence,
    );
  }

  @override
  ResolvedFormResult? detect(FormDetectionContext context) {
    final candidates = _eligibleCandidateForms(context);
    if (candidates == null) return null;
    final frame = context.frame;
    if (frame == null) return null;
    return _matchWithFrame(context, frame, candidates);
  }

  /// Asynchronous variant that grabs an on-demand sprite-zone frame only when
  /// visual matching is enabled and species color profiles exist.
  Future<ResolvedFormResult?> detectAsync(FormDetectionContext context) async {
    final candidates = _eligibleCandidateForms(context);
    if (candidates == null) return null;
    final frame = context.frame ?? await context.captureFrameOnDemand?.call();
    if (frame == null) return null;
    return _matchWithFrame(context, frame, candidates);
  }
}

/// Orchestrates the 4-stage form resolution cascade with an O(1) early-exit
/// for single-form Pokémon.
class ScannerFormResolver {
  final List<FormDetectionStrategy> _strategies;

  ScannerFormResolver({
    VisualFormColorMatcher? visualMatcher,
    MlVisualFormStrategy? mlStrategy,
    List<FormDetectionStrategy>? strategies,
  }) : _strategies = List.unmodifiable(
         strategies ??
             [
               OcrTextFormStrategy(),
               DexContextFormStrategy(),
               const OcrGenderFormStrategy(
                 includeExplicitForms: true,
                 includeSyntheticGender: false,
               ),
               if (visualMatcher != null) VisualColorFormStrategy(visualMatcher),
               ?mlStrategy,
               const OcrGenderFormStrategy(
                 includeExplicitForms: false,
                 includeSyntheticGender: true,
               ),
             ],
       );

  /// Returns `true` when [pokemon] has only a single form and zero gender visual differences.
  static bool isSingleFormPokemon(Pokemon pokemon) {
    if (pokemon.hasGenderDifferences) return false;
    final nonGlitchForms = pokemon.forms
        .where((f) => !f.name.contains('glitch'))
        .toList(growable: false);
    return nonGlitchForms.length <= 1;
  }

  ResolvedFormResult? _preferSyntheticGenderIfVisualBase(
    ResolvedFormResult visualResult,
    int visualStrategyIndex,
    FormDetectionContext context,
  ) {
    if (visualResult.formName != 'normal') return visualResult;
    for (int i = visualStrategyIndex + 1; i < _strategies.length; i++) {
      final candidate = _strategies[i];
      if (candidate is OcrGenderFormStrategy &&
          candidate.includeSyntheticGender) {
        final genderResult = candidate.detect(context);
        if (genderResult != null) return genderResult;
      }
    }
    return visualResult;
  }

  /// Resolves the active form synchronously for [context], or returns `null` to keep default.
  ResolvedFormResult? resolve(FormDetectionContext context) {
    if (isSingleFormPokemon(context.pokemon)) {
      return null;
    }
    for (int i = 0; i < _strategies.length; i++) {
      final strategy = _strategies[i];
      final result = strategy.detect(context);
      if (result != null) {
        if (strategy is VisualColorFormStrategy) {
          return _preferSyntheticGenderIfVisualBase(result, i, context);
        }
        return result;
      }
    }
    return null;
  }

  /// Resolves the active form asynchronously, supporting on-demand visual
  /// frame capture and dynamic HSV ↔ ML priority via
  /// [ScannerSettings.preferMlOverColor].
  Future<ResolvedFormResult?> resolveAsync(FormDetectionContext context) async {
    if (isSingleFormPokemon(context.pokemon)) {
      return null;
    }
    final colorIdx = _strategies.indexWhere((s) => s is VisualColorFormStrategy);
    final mlIdx = _strategies.indexWhere((s) => s is MlVisualFormStrategy);
    final swapVisualOrder = context.settings.preferMlOverColor &&
        colorIdx >= 0 &&
        mlIdx > colorIdx;

    for (int i = 0; i < _strategies.length; i++) {
      final int effectiveIdx;
      if (swapVisualOrder && i == colorIdx) {
        effectiveIdx = mlIdx;
      } else if (swapVisualOrder && i == mlIdx) {
        effectiveIdx = colorIdx;
      } else {
        effectiveIdx = i;
      }

      final strategy = _strategies[effectiveIdx];
      final result = strategy is VisualColorFormStrategy
          ? await strategy.detectAsync(context)
          : (strategy is MlVisualFormStrategy
                ? await strategy.detectAsync(context)
                : strategy.detect(context));
      if (result != null) {
        if (strategy is VisualColorFormStrategy ||
            strategy is MlVisualFormStrategy) {
          final afterVisualIdx = swapVisualOrder ? mlIdx : effectiveIdx;
          return _preferSyntheticGenderIfVisualBase(
            result,
            afterVisualIdx,
            context,
          );
        }
        return result;
      }
    }
    return null;
  }
}
