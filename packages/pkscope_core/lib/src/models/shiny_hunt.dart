import 'dart:convert';

class ShinyPhaseEntry {
  final int phaseNumber;
  final int encounters;
  final int? caughtPokemonId;
  final String? caughtPokemonName;
  final String? caughtFormName;
  final String? caughtGender;
  final DateTime completedAt;

  ShinyPhaseEntry({
    required this.phaseNumber,
    required this.encounters,
    this.caughtPokemonId,
    this.caughtPokemonName,
    this.caughtFormName,
    this.caughtGender,
    required this.completedAt,
  });

  Map<String, dynamic> toMap() => {
    'phase_number': phaseNumber,
    'encounters': encounters,
    'caught_pokemon_id': caughtPokemonId,
    'caught_pokemon_name': caughtPokemonName,
    'caught_form_name': caughtFormName,
    'caught_gender': caughtGender,
    'completed_at': completedAt.millisecondsSinceEpoch,
  };

  factory ShinyPhaseEntry.fromMap(Map<String, dynamic> map) => ShinyPhaseEntry(
    phaseNumber: (map['phase_number'] as num?)?.toInt() ?? 1,
    encounters: (map['encounters'] as num?)?.toInt() ?? 0,
    caughtPokemonId: (map['caught_pokemon_id'] as num?)?.toInt(),
    caughtPokemonName: map['caught_pokemon_name']?.toString(),
    caughtFormName: map['caught_form_name']?.toString(),
    caughtGender: map['caught_gender']?.toString(),
    completedAt: DateTime.fromMillisecondsSinceEpoch(
      (map['completed_at'] as num?)?.toInt() ?? 0,
    ),
  );

  Map<String, dynamic> toJson() => toMap();
  factory ShinyPhaseEntry.fromJson(Map<String, dynamic> json) =>
      ShinyPhaseEntry.fromMap(json);

  ShinyPhaseEntry copyWith({
    int? phaseNumber,
    int? encounters,
    int? caughtPokemonId,
    String? caughtPokemonName,
    String? caughtFormName,
    String? caughtGender,
    DateTime? completedAt,
  }) {
    return ShinyPhaseEntry(
      phaseNumber: phaseNumber ?? this.phaseNumber,
      encounters: encounters ?? this.encounters,
      caughtPokemonId: caughtPokemonId ?? this.caughtPokemonId,
      caughtPokemonName: caughtPokemonName ?? this.caughtPokemonName,
      caughtFormName: caughtFormName ?? this.caughtFormName,
      caughtGender: caughtGender ?? this.caughtGender,
      completedAt: completedAt ?? this.completedAt,
    );
  }
}

class ShinyPauseInterval {
  final DateTime pausedAt;
  DateTime? resumedAt;

  ShinyPauseInterval({
    required this.pausedAt,
    this.resumedAt,
  });

  Map<String, dynamic> toMap() => {
    'paused_at': pausedAt.millisecondsSinceEpoch,
    'resumed_at': resumedAt?.millisecondsSinceEpoch,
  };

  factory ShinyPauseInterval.fromMap(Map<String, dynamic> map) => ShinyPauseInterval(
    pausedAt: DateTime.fromMillisecondsSinceEpoch(
      (map['paused_at'] as num?)?.toInt() ?? 0,
    ),
    resumedAt: map['resumed_at'] != null
        ? DateTime.fromMillisecondsSinceEpoch((map['resumed_at'] as num).toInt())
        : null,
  );

  Map<String, dynamic> toJson() => toMap();
  factory ShinyPauseInterval.fromJson(Map<String, dynamic> json) =>
      ShinyPauseInterval.fromMap(json);

  Duration? get duration {
    if (resumedAt == null) return null;
    final diff = resumedAt!.difference(pausedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  ShinyPauseInterval copyWith({
    DateTime? pausedAt,
    DateTime? resumedAt,
  }) {
    return ShinyPauseInterval(
      pausedAt: pausedAt ?? this.pausedAt,
      resumedAt: resumedAt ?? this.resumedAt,
    );
  }
}

class ShinyHunt {
  final String id;
  String title;
  final int pokemonId;
  final String pokemonName;
  final int? pokemonFormId;
  String? targetDexId;
  String? targetUniqueId;
  String game;
  double generation;
  String method;
  bool hasShinyCharm;
  bool isChainPrepared;
  double baseOdds;
  int spawnsPerEncounter;
  int currentEncounters;
  int priorPhaseEncounters;
  int incrementStep;
  String status; // 'active', 'paused', 'completed', 'failed'
  int phase;
  List<ShinyPhaseEntry> phaseHistory;
  List<ShinyPauseInterval> pauseHistory;
  int totalTimeSeconds;
  String? ballUsed;
  String? notes;
  String? huntingType;
  String? targetGender; // null = any, 'male', 'female'
  bool useCuteCharm;
  List<String> targetForms; // empty = any, 1 = single, >1 = Sammel-Hunt
  double? customFormProbability; // optional override in (0.0, 1.0]
  final DateTime createdAt;
  DateTime updatedAt;
  DateTime? completedAt;
  DateTime? timerStartedAt;
  DateTime? lastInteractionAt;
  int deletedAt; // 0 = active, >0 = deleted

  ShinyHunt({
    required this.id,
    required this.title,
    required this.pokemonId,
    required this.pokemonName,
    this.pokemonFormId,
    this.targetDexId,
    this.targetUniqueId,
    required this.game,
    required this.generation,
    required this.method,
    this.hasShinyCharm = false,
    this.isChainPrepared = false,
    required this.baseOdds,
    this.spawnsPerEncounter = 1,
    this.currentEncounters = 0,
    this.priorPhaseEncounters = 0,
    this.incrementStep = 1,
    this.status = 'active',
    this.phase = 1,
    List<ShinyPhaseEntry>? phaseHistory,
    List<ShinyPauseInterval>? pauseHistory,
    this.totalTimeSeconds = 0,
    this.ballUsed,
    this.notes,
    this.huntingType,
    this.targetGender,
    this.useCuteCharm = false,
    List<String>? targetForms,
    this.customFormProbability,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.timerStartedAt,
    this.lastInteractionAt,
    this.deletedAt = 0,
  })  : phaseHistory = phaseHistory != null ? List<ShinyPhaseEntry>.from(phaseHistory) : [],
        pauseHistory = pauseHistory != null ? List<ShinyPauseInterval>.from(pauseHistory) : [],
        targetForms = targetForms != null ? List<String>.from(targetForms) : [];

  // Berechnete Werte für aktuelle Phase vs. Gesamt-Hunt
  int get currentPhaseRolls => currentEncounters * spawnsPerEncounter;
  int get totalEncounters => priorPhaseEncounters + currentEncounters;
  int get totalRolls => totalEncounters * spawnsPerEncounter;

  int get effectiveSpriteId =>
      (pokemonFormId != null && pokemonFormId! > 0) ? pokemonFormId! : pokemonId;

  bool get isActive => status == 'active';
  bool get isPaused => status == 'paused';
  bool get isCompleted => status == 'completed';

  /// Returns total active hunt duration in seconds, including live elapsed time
  /// since [timerStartedAt] while the hunt is active.
  int effectiveTotalTimeSeconds({DateTime? now}) {
    final base = totalTimeSeconds < 0 ? 0 : totalTimeSeconds;
    if (!isActive || timerStartedAt == null) return base;
    final current = now ?? DateTime.now();
    final delta = current.difference(timerStartedAt!).inSeconds;
    return delta > 0 ? base + delta : base;
  }

  /// Anchors [timerStartedAt] if the hunt is active and not yet anchored.
  void startTimer({DateTime? now}) {
    if (!isActive) return;
    timerStartedAt ??= now ?? DateTime.now();
  }

  /// Folds elapsed active time into [totalTimeSeconds] and clears [timerStartedAt].
  void pauseTimer({DateTime? now}) {
    if (isActive && timerStartedAt != null) {
      totalTimeSeconds = effectiveTotalTimeSeconds(now: now);
    }
    timerStartedAt = null;
  }

  /// Transitions the hunt to `'paused'`, folds elapsed time, and appends a pause interval.
  /// Idempotent if already paused.
  void applyPause({DateTime? now}) {
    final t = now ?? DateTime.now();
    if (status == 'paused') {
      timerStartedAt = null;
      return;
    }
    pauseTimer(now: t);
    status = 'paused';
    final intervals = List<ShinyPauseInterval>.from(pauseHistory);
    intervals.add(ShinyPauseInterval(pausedAt: t));
    pauseHistory = intervals;
    updatedAt = t;
  }

  /// Transitions a paused hunt back to `'active'`, closes any open pause interval,
  /// and anchors [timerStartedAt] and [lastInteractionAt] to [now].
  void applyResume({DateTime? now}) {
    final t = now ?? DateTime.now();
    if (pauseHistory.isNotEmpty && pauseHistory.last.resumedAt == null) {
      pauseHistory.last.resumedAt = t;
    }
    status = 'active';
    timerStartedAt = t;
    lastInteractionAt = t;
    updatedAt = t;
  }

  /// Marks the hunt `'completed'`, folds elapsed active time, closes any open
  /// pause interval without adding pause duration, and records [completedAt].
  void applyComplete({DateTime? now, String? ballUsed}) {
    final t = now ?? DateTime.now();
    if (isActive) {
      pauseTimer(now: t);
    } else {
      timerStartedAt = null;
    }
    if (pauseHistory.isNotEmpty && pauseHistory.last.resumedAt == null) {
      pauseHistory.last.resumedAt = t;
    }
    status = 'completed';
    if (ballUsed != null) {
      this.ballUsed = ballUsed;
    }
    completedAt = t;
    updatedAt = t;
  }

  /// Reopens a completed hunt, clearing [completedAt] and [ballUsed] and
  /// starting the timer fresh from [now].
  void applyReopen({DateTime? now}) {
    final t = now ?? DateTime.now();
    status = 'active';
    completedAt = null;
    ballUsed = null;
    timerStartedAt = t;
    lastInteractionAt = t;
    updatedAt = t;
  }

  /// Automatically pauses an active hunt if [now] has reached or passed
  /// `(lastInteractionAt ?? timerStartedAt ?? updatedAt) + timeout`.
  ///
  /// Time is folded strictly up to the computed deadline and the recorded
  /// pause interval begins at that deadline (even retroactively after restart).
  bool applyAfkAutoPauseIfExceeded({
    required Duration timeout,
    DateTime? now,
  }) {
    if (!isActive || timeout <= Duration.zero) return false;
    final current = now ?? DateTime.now();
    final anchor = lastInteractionAt ?? timerStartedAt ?? updatedAt;
    final deadline = anchor.add(timeout);
    if (current.isBefore(deadline)) return false;
    applyPause(now: deadline);
    updatedAt = current;
    return true;
  }

  /// Formats seconds as `HH:MM:SS` (clamping negatives to `00:00:00`).
  static String formatElapsedDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final seconds = safe % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'pokemon_id': pokemonId,
      'pokemon_name': pokemonName,
      'pokemon_form_id': pokemonFormId,
      'target_dex_id': targetDexId,
      'target_unique_id': targetUniqueId,
      'game': game,
      'generation': generation,
      'method': method,
      'has_shiny_charm': hasShinyCharm ? 1 : 0,
      'is_chain_prepared': isChainPrepared ? 1 : 0,
      'base_odds': baseOdds,
      'spawns_per_encounter': spawnsPerEncounter,
      'current_encounters': currentEncounters,
      'prior_phase_encounters': priorPhaseEncounters,
      'increment_step': incrementStep,
      'status': status,
      'phase': phase,
      'phase_history': jsonEncode(phaseHistory.map((p) => p.toMap()).toList()),
      'pause_history': jsonEncode(pauseHistory.map((p) => p.toMap()).toList()),
      'total_time_seconds': totalTimeSeconds,
      'ball_used': ballUsed,
      'notes': notes,
      'hunting_type': huntingType,
      'target_gender': targetGender,
      'use_cute_charm': useCuteCharm ? 1 : 0,
      'target_forms': jsonEncode(targetForms),
      'custom_form_probability': customFormProbability,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'completed_at': completedAt?.millisecondsSinceEpoch,
      'timer_started_at': timerStartedAt?.millisecondsSinceEpoch,
      'last_interaction_at': lastInteractionAt?.millisecondsSinceEpoch,
      'deleted_at': deletedAt,
    };
  }

  factory ShinyHunt.fromMap(Map<String, dynamic> map) {
    List<ShinyPhaseEntry> parsedHistory = [];
    final rawHistory = map['phase_history'];
    if (rawHistory != null) {
      if (rawHistory is String && rawHistory.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawHistory);
          if (decoded is List) {
            parsedHistory = decoded
                .map((item) => ShinyPhaseEntry.fromMap(Map<String, dynamic>.from(item)))
                .toList();
          }
        } catch (_) {}
      } else if (rawHistory is List) {
        parsedHistory = rawHistory
            .map((item) => ShinyPhaseEntry.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }
    }

    List<ShinyPauseInterval> parsedPauseHistory = [];
    final rawPauseHistory = map['pause_history'];
    if (rawPauseHistory != null) {
      if (rawPauseHistory is String && rawPauseHistory.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawPauseHistory);
          if (decoded is List) {
            parsedPauseHistory = decoded
                .map((item) => ShinyPauseInterval.fromMap(Map<String, dynamic>.from(item)))
                .toList();
          }
        } catch (_) {}
      } else if (rawPauseHistory is List) {
        parsedPauseHistory = rawPauseHistory
            .map((item) => ShinyPauseInterval.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }
    }

    List<String> parsedTargetForms = [];
    final rawTargetForms = map['target_forms'];
    if (rawTargetForms != null) {
      if (rawTargetForms is String && rawTargetForms.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawTargetForms);
          if (decoded is List) {
            parsedTargetForms = decoded
                .map((item) => item?.toString() ?? '')
                .where((s) => s.isNotEmpty)
                .toList();
          }
        } catch (_) {}
      } else if (rawTargetForms is List) {
        parsedTargetForms = rawTargetForms
            .map((item) => item?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }

    final rawTargetGender = map['target_gender']?.toString().trim().toLowerCase();
    final parsedTargetGender = (rawTargetGender == 'male' || rawTargetGender == 'female')
        ? rawTargetGender
        : null;
    final rawCustomFormProb = map['custom_form_probability'];
    final parsedCustomFormProb = rawCustomFormProb is num
        ? rawCustomFormProb.toDouble()
        : (rawCustomFormProb is String ? double.tryParse(rawCustomFormProb) : null);

    return ShinyHunt(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      pokemonId: (map['pokemon_id'] as num?)?.toInt() ?? 0,
      pokemonName: map['pokemon_name']?.toString() ?? '',
      pokemonFormId: (map['pokemon_form_id'] as num?)?.toInt(),
      targetDexId: map['target_dex_id']?.toString(),
      targetUniqueId: map['target_unique_id']?.toString(),
      game: map['game']?.toString() ?? '',
      generation: (map['generation'] as num?)?.toDouble() ?? 1.0,
      method: map['method']?.toString() ?? 'Wild',
      hasShinyCharm: (map['has_shiny_charm'] as num?)?.toInt() == 1,
      isChainPrepared: map['is_chain_prepared'] == true ||
          (map['is_chain_prepared'] is num &&
              (map['is_chain_prepared'] as num).toInt() == 1),
      baseOdds: (map['base_odds'] as num?)?.toDouble() ?? 4096.0,
      spawnsPerEncounter: (map['spawns_per_encounter'] as num?)?.toInt() ?? 1,
      currentEncounters: (map['current_encounters'] as num?)?.toInt() ?? 0,
      priorPhaseEncounters: (map['prior_phase_encounters'] as num?)?.toInt() ?? 0,
      incrementStep: (map['increment_step'] as num?)?.toInt() ?? 1,
      status: map['status']?.toString() ?? 'active',
      phase: (map['phase'] as num?)?.toInt() ?? 1,
      phaseHistory: parsedHistory,
      pauseHistory: parsedPauseHistory,
      totalTimeSeconds: (map['total_time_seconds'] as num?)?.toInt() ?? 0,
      ballUsed: map['ball_used']?.toString(),
      notes: map['notes']?.toString(),
      huntingType: map['hunting_type']?.toString(),
      targetGender: parsedTargetGender,
      useCuteCharm: (map['use_cute_charm'] as num?)?.toInt() == 1 ||
          map['use_cute_charm'] == true,
      targetForms: parsedTargetForms,
      customFormProbability: parsedCustomFormProb,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as num?)?.toInt() ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as num?)?.toInt() ?? 0,
      ),
      completedAt: map['completed_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch((map['completed_at'] as num).toInt())
          : null,
      timerStartedAt: map['timer_started_at'] is num
          ? DateTime.fromMillisecondsSinceEpoch((map['timer_started_at'] as num).toInt())
          : null,
      lastInteractionAt: map['last_interaction_at'] is num
          ? DateTime.fromMillisecondsSinceEpoch((map['last_interaction_at'] as num).toInt())
          : null,
      deletedAt: (map['deleted_at'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => toMap();
  factory ShinyHunt.fromJson(Map<String, dynamic> json) => ShinyHunt.fromMap(json);

  ShinyHunt copyWith({
    String? id,
    String? title,
    int? pokemonId,
    String? pokemonName,
    int? pokemonFormId,
    String? targetDexId,
    String? targetUniqueId,
    String? game,
    double? generation,
    String? method,
    bool? hasShinyCharm,
    bool? isChainPrepared,
    double? baseOdds,
    int? spawnsPerEncounter,
    int? currentEncounters,
    int? priorPhaseEncounters,
    int? incrementStep,
    String? status,
    int? phase,
    List<ShinyPhaseEntry>? phaseHistory,
    List<ShinyPauseInterval>? pauseHistory,
    int? totalTimeSeconds,
    String? ballUsed,
    String? notes,
    String? huntingType,
    String? targetGender,
    bool clearTargetGender = false,
    bool? useCuteCharm,
    List<String>? targetForms,
    double? customFormProbability,
    bool clearCustomFormProbability = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    DateTime? timerStartedAt,
    DateTime? lastInteractionAt,
    int? deletedAt,
  }) {
    return ShinyHunt(
      id: id ?? this.id,
      title: title ?? this.title,
      pokemonId: pokemonId ?? this.pokemonId,
      pokemonName: pokemonName ?? this.pokemonName,
      pokemonFormId: pokemonFormId ?? this.pokemonFormId,
      targetDexId: targetDexId ?? this.targetDexId,
      targetUniqueId: targetUniqueId ?? this.targetUniqueId,
      game: game ?? this.game,
      generation: generation ?? this.generation,
      method: method ?? this.method,
      hasShinyCharm: hasShinyCharm ?? this.hasShinyCharm,
      isChainPrepared: isChainPrepared ?? this.isChainPrepared,
      baseOdds: baseOdds ?? this.baseOdds,
      spawnsPerEncounter: spawnsPerEncounter ?? this.spawnsPerEncounter,
      currentEncounters: currentEncounters ?? this.currentEncounters,
      priorPhaseEncounters: priorPhaseEncounters ?? this.priorPhaseEncounters,
      incrementStep: incrementStep ?? this.incrementStep,
      status: status ?? this.status,
      phase: phase ?? this.phase,
      phaseHistory: phaseHistory ?? List.from(this.phaseHistory),
      pauseHistory: pauseHistory ?? List.from(this.pauseHistory),
      totalTimeSeconds: totalTimeSeconds ?? this.totalTimeSeconds,
      ballUsed: ballUsed ?? this.ballUsed,
      notes: notes ?? this.notes,
      huntingType: huntingType ?? this.huntingType,
      targetGender: clearTargetGender ? null : (targetGender ?? this.targetGender),
      useCuteCharm: useCuteCharm ?? this.useCuteCharm,
      targetForms: targetForms ?? List.from(this.targetForms),
      customFormProbability: clearCustomFormProbability
          ? null
          : (customFormProbability ?? this.customFormProbability),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      timerStartedAt: timerStartedAt ?? this.timerStartedAt,
      lastInteractionAt: lastInteractionAt ?? this.lastInteractionAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}

/// Resolves an [instanceId] to one of [activeHunts] deterministically.
///
/// Hunts are ordered by `createdAt` ascending, then `id` ascending. Exact
/// case-insensitive matches on `id` or `title` take precedence; otherwise the
/// trailing numeric group in [instanceId] is used as a 1-based index.
ShinyHunt resolveShinyHuntByInstanceId(
  List<ShinyHunt> activeHunts,
  String instanceId, {
  String idHint = 'huntId (--id)',
}) {
  final trimmed = instanceId.trim();
  final sorted = List<ShinyHunt>.from(activeHunts)
    ..sort((a, b) {
      final cmp = a.createdAt.compareTo(b.createdAt);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
  final norm = trimmed.toLowerCase();
  for (final hunt in sorted) {
    if (hunt.id.toLowerCase() == norm || hunt.title.toLowerCase() == norm) {
      return hunt;
    }
  }

  final matches = RegExp(r'(\d+)').allMatches(trimmed).toList();
  final idx = matches.isNotEmpty ? int.tryParse(matches.last.group(1)!) : null;
  if (idx != null && idx >= 1 && idx <= sorted.length) {
    return sorted[idx - 1];
  }

  throw StateError(
    'Cannot map instanceId "$trimmed" to one of ${sorted.length} active shiny hunts. Specify $idHint: ${sorted.map((h) => '${h.id} (${h.title})').join(', ')}',
  );
}
