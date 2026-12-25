import '../engine/pokemon_fuzzy_matcher.dart';

/// Enumeration of recognized in-game scanner events.
enum ScannerEventType {
  encounter,
  trainerBattle,
  caught,
  gift,
  trade,
  evolved,
  shinyDetected,
  alphaDetected,
  eggHatched,
  softReset,
  customReset,
  routeEntered,
  unknown,
}

/// Origin strategy that resolved a Pokémon's specific form.
enum FormDetectionSource {
  ocrText,
  ocrGender,
  dexContext,
  visualColor,
  manual,
}

/// Semantic helpers grouping scanner event types by game mechanics.
extension ScannerEventTypeSemantics on ScannerEventType {
  /// Whether this event permanently adds a Pokémon to the player's collection.
  bool get isAcquisitionEvent =>
      this == ScannerEventType.caught ||
      this == ScannerEventType.gift ||
      this == ScannerEventType.trade;

  /// Whether this event represents an active battle encounter (wild or trainer).
  bool get isBattleEncounterEvent =>
      this == ScannerEventType.encounter ||
      this == ScannerEventType.trainerBattle;
}

/// Represents an immutable event produced by the ScannerCore engine.
class ScannerEvent {
  final ScannerEventType type;
  final int? pokemonId;
  final String rawText;
  final String matchedName;
  final bool isShiny;
  final String? gender; // 'male', 'female', or null
  final bool isAlpha;
  final int? preEvolutionId;
  final String? preEvolutionName;
  final double confidence;
  final DateTime timestamp;
  final String? languageCode;
  final List<FuzzyMatchResult> alternatives;
  final bool isSmartMatch;
  final bool autoAddedCaught;
  final bool autoAddedShiny;
  final bool autoAddedAlpha;
  final int? instanceIndex;
  final int? instanceColorHex;
  final int encounterCount;
  final String? matchedCustomPatternId;
  final bool isInactive;
  final String? formName;
  final int? formImageId;
  final FormDetectionSource? formDetectionSource;
  final String? autoAddedTargetId;
  final String? locationKey;
  final int? routeMissingCount;

  const ScannerEvent({
    required this.type,
    this.pokemonId,
    required this.rawText,
    required this.matchedName,
    this.isShiny = false,
    this.gender,
    this.isAlpha = false,
    this.preEvolutionId,
    this.preEvolutionName,
    this.confidence = 1.0,
    required this.timestamp,
    this.languageCode,
    this.alternatives = const [],
    this.isSmartMatch = false,
    this.autoAddedCaught = false,
    this.autoAddedShiny = false,
    this.autoAddedAlpha = false,
    this.instanceIndex,
    this.instanceColorHex,
    this.encounterCount = 1,
    this.matchedCustomPatternId,
    this.isInactive = false,
    this.formName,
    this.formImageId,
    this.formDetectionSource,
    this.autoAddedTargetId,
    this.locationKey,
    this.routeMissingCount,
  });

  ScannerEvent copyWith({
    ScannerEventType? type,
    int? pokemonId,
    String? rawText,
    String? matchedName,
    bool? isShiny,
    String? gender,
    bool? isAlpha,
    int? preEvolutionId,
    String? preEvolutionName,
    double? confidence,
    DateTime? timestamp,
    String? languageCode,
    List<FuzzyMatchResult>? alternatives,
    bool? isSmartMatch,
    bool? autoAddedCaught,
    bool? autoAddedShiny,
    bool? autoAddedAlpha,
    int? instanceIndex,
    int? instanceColorHex,
    int? encounterCount,
    String? matchedCustomPatternId,
    bool? isInactive,
    String? formName,
    int? formImageId,
    FormDetectionSource? formDetectionSource,
    String? autoAddedTargetId,
    String? locationKey,
    int? routeMissingCount,
    bool clearForm = false,
    bool clearAutoAddedTargetId = false,
  }) {
    return ScannerEvent(
      type: type ?? this.type,
      pokemonId: pokemonId ?? this.pokemonId,
      rawText: rawText ?? this.rawText,
      matchedName: matchedName ?? this.matchedName,
      isShiny: isShiny ?? this.isShiny,
      gender: gender ?? this.gender,
      isAlpha: isAlpha ?? this.isAlpha,
      preEvolutionId: preEvolutionId ?? this.preEvolutionId,
      preEvolutionName: preEvolutionName ?? this.preEvolutionName,
      confidence: confidence ?? this.confidence,
      timestamp: timestamp ?? this.timestamp,
      languageCode: languageCode ?? this.languageCode,
      alternatives: alternatives ?? this.alternatives,
      isSmartMatch: isSmartMatch ?? this.isSmartMatch,
      autoAddedCaught: autoAddedCaught ?? this.autoAddedCaught,
      autoAddedShiny: autoAddedShiny ?? this.autoAddedShiny,
      autoAddedAlpha: autoAddedAlpha ?? this.autoAddedAlpha,
      instanceIndex: instanceIndex ?? this.instanceIndex,
      instanceColorHex: instanceColorHex ?? this.instanceColorHex,
      encounterCount: encounterCount ?? this.encounterCount,
      matchedCustomPatternId:
          matchedCustomPatternId ?? this.matchedCustomPatternId,
      isInactive: isInactive ?? this.isInactive,
      formName: clearForm ? null : (formName ?? this.formName),
      formImageId: clearForm ? null : (formImageId ?? this.formImageId),
      formDetectionSource: clearForm
          ? null
          : (formDetectionSource ?? this.formDetectionSource),
      autoAddedTargetId: clearAutoAddedTargetId
          ? null
          : (autoAddedTargetId ?? this.autoAddedTargetId),
      locationKey: locationKey ?? this.locationKey,
      routeMissingCount: routeMissingCount ?? this.routeMissingCount,
    );
  }

  @override
  String toString() {
    final formPart = formName != null ? ', form: $formName' : '';
    return 'ScannerEvent(type: $type, id: $pokemonId, name: $matchedName$formPart, shiny: $isShiny, alpha: $isAlpha, inactive: $isInactive, confidence: $confidence)';
  }
}
