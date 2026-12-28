/// Defines a directional auto-sync rule from a source [UserDex] to a target Dex.
///
/// Bidirectional links (`A <-> B`) are represented as mirrored [DexSyncLink]
/// entries stored on both Dex A (targeting B) and Dex B (targeting A).
class DexSyncLink {
  /// ID of the destination [UserDex] that receives propagated updates.
  final String targetDexId;

  /// Propagate caught status changes (`true` -> `true`).
  final bool syncCaught;

  /// Propagate shiny status changes (`true` -> `true`).
  final bool syncShiny;

  /// Propagate alpha status changes (`true` -> `true`).
  final bool syncAlpha;

  /// Propagate unmarking (`false`) when a switch is turned off.
  final bool syncUnmark;

  /// When `true`, regional/mega/gmax/other forms fall back to the base species
  /// if the exact form does not exist in the target Dex.
  ///
  /// Gender-specific IDs (`_m`, `_f`, `_male`, `_female`) always fall back to
  /// the base species when the target Dex does not track genders.
  final bool matchBaseSpeciesForForms;

  const DexSyncLink({
    required this.targetDexId,
    this.syncCaught = true,
    this.syncShiny = true,
    this.syncAlpha = true,
    this.syncUnmark = true,
    this.matchBaseSpeciesForForms = false,
  });

  DexSyncLink copyWith({
    String? targetDexId,
    bool? syncCaught,
    bool? syncShiny,
    bool? syncAlpha,
    bool? syncUnmark,
    bool? matchBaseSpeciesForForms,
  }) {
    return DexSyncLink(
      targetDexId: targetDexId ?? this.targetDexId,
      syncCaught: syncCaught ?? this.syncCaught,
      syncShiny: syncShiny ?? this.syncShiny,
      syncAlpha: syncAlpha ?? this.syncAlpha,
      syncUnmark: syncUnmark ?? this.syncUnmark,
      matchBaseSpeciesForForms:
          matchBaseSpeciesForForms ?? this.matchBaseSpeciesForForms,
    );
  }

  Map<String, dynamic> toJson() => {
        'targetDexId': targetDexId,
        'syncCaught': syncCaught,
        'syncShiny': syncShiny,
        'syncAlpha': syncAlpha,
        'syncUnmark': syncUnmark,
        'matchBaseSpeciesForForms': matchBaseSpeciesForForms,
      };

  factory DexSyncLink.fromJson(Map<String, dynamic> json) {
    return DexSyncLink(
      targetDexId: json['targetDexId']?.toString() ?? '',
      syncCaught: (json['syncCaught'] as bool?) ?? true,
      syncShiny: (json['syncShiny'] as bool?) ?? true,
      syncAlpha: (json['syncAlpha'] as bool?) ?? true,
      syncUnmark: (json['syncUnmark'] as bool?) ?? true,
      matchBaseSpeciesForForms:
          (json['matchBaseSpeciesForForms'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DexSyncLink &&
        other.targetDexId == targetDexId &&
        other.syncCaught == syncCaught &&
        other.syncShiny == syncShiny &&
        other.syncAlpha == syncAlpha &&
        other.syncUnmark == syncUnmark &&
        other.matchBaseSpeciesForForms == matchBaseSpeciesForForms;
  }

  @override
  int get hashCode => Object.hash(
        targetDexId,
        syncCaught,
        syncShiny,
        syncAlpha,
        syncUnmark,
        matchBaseSpeciesForForms,
      );

  @override
  String toString() =>
      'DexSyncLink(target: $targetDexId, caught: $syncCaught, shiny: $syncShiny, '
      'alpha: $syncAlpha, unmark: $syncUnmark, formFallback: $matchBaseSpeciesForForms)';
}
