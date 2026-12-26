import '../engine/form_detection_strategy.dart';
import '../models/scanner_event.dart';
import 'ml_form_manifest.dart';
import 'ml_form_model_manager.dart';

/// Optional local ONNX ML form-detection strategy plugging into
/// [ScannerFormResolver].
///
/// Supports both:
/// - `embedding` mode (MobileNetV3-Small + `PKML` multi-prototype cosine match)
/// - `classifier` mode (end-to-end custom ONNX model + `labels.json` softmax)
class MlVisualFormStrategy implements FormDetectionStrategy {
  final MlFormModelManager modelManager;

  const MlVisualFormStrategy(this.modelManager);

  List<String>? _eligibleCandidateForms(FormDetectionContext context) {
    if (!context.settings.enableMlFormDetection) return null;
    if (!modelManager.isReady) return null;

    final pokemon = context.pokemon;
    if (modelManager.mode == MlModelMode.embedding &&
        !modelManager.hasSpecies(pokemon.id)) {
      return null;
    }

    final candidates = pokemon.forms
        .where((f) => !f.name.contains('glitch'))
        .map((f) => f.name)
        .toList(growable: false);
    return candidates.length >= 2 ? candidates : null;
  }

  @override
  ResolvedFormResult? detect(FormDetectionContext context) => null;

  /// Asynchronously runs local ML inference on the active sprite frame (or an
  /// on-demand sprite capture when eligible).
  Future<ResolvedFormResult?> detectAsync(FormDetectionContext context) async {
    final candidates = _eligibleCandidateForms(context);
    if (candidates == null) return null;

    final frame = context.frame ?? await context.captureFrameOnDemand?.call();
    if (frame == null) return null;

    final spriteRegion = context.frameIsPreCropped
        ? null
        : context.settings.spriteZoneScreenRegion;

    final match = await modelManager.classifySprite(
      pokemonId: context.pokemon.id,
      frame: frame,
      candidateForms: candidates,
      minConfidence: context.settings.mlFormConfidenceThreshold,
      spriteRegion: spriteRegion,
      isPreCropped: context.frameIsPreCropped,
    );
    if (match == null) return null;

    int imageId = context.pokemon.id;
    for (final form in context.pokemon.forms) {
      if (form.name == match.formName) {
        imageId = form.imageId;
        break;
      }
    }

    return ResolvedFormResult(
      formName: match.formName,
      imageId: imageId,
      source: FormDetectionSource.visualMl,
      confidence: match.confidence,
    );
  }
}
