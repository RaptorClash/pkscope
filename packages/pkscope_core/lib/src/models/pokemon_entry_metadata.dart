/// Optional per-entry collector metadata stored inside a [UserDex].
///
/// Tracks which Poké Ball was used, when the Pokémon was caught (ISO `YYYY-MM-DD`),
/// its origin game (canonical `version_*` key or custom free-text), and personal notes.
class PokemonEntryMetadata {
  final String? ball;
  final String? caughtDate;
  final String? originGame;
  final String? notes;

  PokemonEntryMetadata({
    String? ball,
    String? caughtDate,
    String? originGame,
    String? notes,
  }) : ball = _norm(ball),
       caughtDate = _norm(caughtDate),
       originGame = _norm(originGame),
       notes = _norm(notes);

  /// Constant empty metadata instance with all fields unset.
  const PokemonEntryMetadata.empty()
    : ball = null,
      caughtDate = null,
      originGame = null,
      notes = null;

  static String? _norm(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  bool get isEmpty =>
      ball == null && caughtDate == null && originGame == null && notes == null;

  bool get isNotEmpty => !isEmpty;

  PokemonEntryMetadata copyWith({
    String? ball,
    String? caughtDate,
    String? originGame,
    String? notes,
    bool clearBall = false,
    bool clearCaughtDate = false,
    bool clearOriginGame = false,
    bool clearNotes = false,
  }) {
    return PokemonEntryMetadata(
      ball: clearBall ? null : (ball ?? this.ball),
      caughtDate: clearCaughtDate ? null : (caughtDate ?? this.caughtDate),
      originGame: clearOriginGame ? null : (originGame ?? this.originGame),
      notes: clearNotes ? null : (notes ?? this.notes),
    );
  }

  Map<String, dynamic> toJson() => {
    'ball': ?ball,
    'caughtDate': ?caughtDate,
    'originGame': ?originGame,
    'notes': ?notes,
  };

  factory PokemonEntryMetadata.fromJson(Map<String, dynamic> json) {
    return PokemonEntryMetadata(
      ball: json['ball']?.toString(),
      caughtDate: json['caughtDate']?.toString(),
      originGame: json['originGame']?.toString(),
      notes: json['notes']?.toString(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PokemonEntryMetadata &&
        other.ball == ball &&
        other.caughtDate == caughtDate &&
        other.originGame == originGame &&
        other.notes == notes;
  }

  @override
  int get hashCode => Object.hash(ball, caughtDate, originGame, notes);

  @override
  String toString() =>
      'PokemonEntryMetadata(ball: $ball, caughtDate: $caughtDate, originGame: $originGame, notes: $notes)';
}
