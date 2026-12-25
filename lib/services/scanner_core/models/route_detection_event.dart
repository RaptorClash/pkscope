import '../../../models/pokemon.dart';

/// Result returned when an OCR text frame or manual query matches a known Pokémon location.
class RouteMatchResult {
  final String canonicalLocation;
  final String displayName;
  final String matchedLanguage;
  final double confidence;
  final String rawText;
  final bool isManualOverride;

  const RouteMatchResult({
    required this.canonicalLocation,
    required this.displayName,
    required this.matchedLanguage,
    required this.confidence,
    required this.rawText,
    this.isManualOverride = false,
  });

  RouteMatchResult copyWith({
    String? canonicalLocation,
    String? displayName,
    String? matchedLanguage,
    double? confidence,
    String? rawText,
    bool? isManualOverride,
  }) {
    return RouteMatchResult(
      canonicalLocation: canonicalLocation ?? this.canonicalLocation,
      displayName: displayName ?? this.displayName,
      matchedLanguage: matchedLanguage ?? this.matchedLanguage,
      confidence: confidence ?? this.confidence,
      rawText: rawText ?? this.rawText,
      isManualOverride: isManualOverride ?? this.isManualOverride,
    );
  }

  @override
  String toString() =>
      'RouteMatchResult(key: $canonicalLocation, display: $displayName, lang: $matchedLanguage, conf: $confidence)';
}

/// Aggregated encounter entry for one Pokémon species at a specific location.
class RouteEncounterPokemon {
  final int pokemonId;
  final Pokemon? pokemon;
  final List<String> methods;
  final List<String> versions;
  final bool isCaughtInDex;

  const RouteEncounterPokemon({
    required this.pokemonId,
    this.pokemon,
    this.methods = const [],
    this.versions = const [],
    this.isCaughtInDex = false,
  });

  RouteEncounterPokemon copyWith({
    int? pokemonId,
    Pokemon? pokemon,
    List<String>? methods,
    List<String>? versions,
    bool? isCaughtInDex,
  }) {
    return RouteEncounterPokemon(
      pokemonId: pokemonId ?? this.pokemonId,
      pokemon: pokemon ?? this.pokemon,
      methods: methods ?? this.methods,
      versions: versions ?? this.versions,
      isCaughtInDex: isCaughtInDex ?? this.isCaughtInDex,
    );
  }
}

/// Complete live state for the currently active/detected route in the OCR tracker.
class ActiveRouteState {
  final String canonicalLocation;
  final String displayName;
  final DateTime detectedAt;
  final List<String> availableVersions;
  final List<String> selectedVersions;
  final List<RouteEncounterPokemon> encounters;
  final bool isManualOverride;

  const ActiveRouteState({
    required this.canonicalLocation,
    required this.displayName,
    required this.detectedAt,
    this.availableVersions = const [],
    this.selectedVersions = const [],
    this.encounters = const [],
    this.isManualOverride = false,
  });

  int get totalCount => encounters.length;
  int get caughtCount => encounters.where((e) => e.isCaughtInDex).length;
  int get missingCount => totalCount - caughtCount;
  bool get isComplete => totalCount > 0 && missingCount == 0;

  ActiveRouteState copyWith({
    String? canonicalLocation,
    String? displayName,
    DateTime? detectedAt,
    List<String>? availableVersions,
    List<String>? selectedVersions,
    List<RouteEncounterPokemon>? encounters,
    bool? isManualOverride,
  }) {
    return ActiveRouteState(
      canonicalLocation: canonicalLocation ?? this.canonicalLocation,
      displayName: displayName ?? this.displayName,
      detectedAt: detectedAt ?? this.detectedAt,
      availableVersions: availableVersions ?? this.availableVersions,
      selectedVersions: selectedVersions ?? this.selectedVersions,
      encounters: encounters ?? this.encounters,
      isManualOverride: isManualOverride ?? this.isManualOverride,
    );
  }
}
