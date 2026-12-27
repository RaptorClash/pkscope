import '../models/scanner_event.dart';
import '../models/scanner_settings.dart';
import 'ocr_form_hint_extractor.dart';
import 'ocr_noise_stop_words.dart';
import 'ocr_regex_patterns.dart';

export 'ocr_form_hint_extractor.dart';
export 'ocr_regex_patterns.dart';

/// Specifies which UI region / semantic role an OCR scan came from.
enum OcrScanRole {
  /// Dialogue / textbox / catch confirmation scanner.
  dialogueAndCatch,

  /// Opponent HUD scanner: strictly extracts encounter/focus targets, never catches.
  enemyHudFocusOnly,

  /// Location banner scanner (Zone C): strictly extracts route/city names.
  routeBannerOnly,
}

/// Semantic combat-phase cues used by the single-screen battle state machine.
enum BattleCue {
  none,
  battleMenu,
  battleEnded,
}

/// Semantic egg-hatching cues used by the Shiny-Hunt auto-counter state machine.
enum EggHatchCue {
  none,
  ohPrompt,
  hatched,
}

/// Semantic soft-reset / title-screen cues used to re-arm a counted slot.
enum ResetCue {
  none,
  titleOrContinue,
  customReset,
}

/// Result from parsing raw OCR text through the [OcrDetectionEngine].
class OcrParseResult {
  final ScannerEventType type;
  final String extractedPokemonName;
  final List<String> extractedPokemonNames;
  final List<String?> extractedPokemonFormHints;
  final String? extractedPreEvolutionName;
  final String? detectedLanguage;
  final bool isShiny;
  final String? gender;
  final bool isAlpha;
  final double confidence;
  final bool isSmartSearchFallback;
  final bool isMultiEncounter;
  final String? formHint;
  final Map<String, String> formHintsByName;
  final String? matchedCustomPatternId;

  const OcrParseResult({
    required this.type,
    required this.extractedPokemonName,
    this.extractedPokemonNames = const [],
    this.extractedPokemonFormHints = const [],
    this.extractedPreEvolutionName,
    this.detectedLanguage,
    this.isShiny = false,
    this.gender,
    this.isAlpha = false,
    this.confidence = 1.0,
    this.isSmartSearchFallback = false,
    this.isMultiEncounter = false,
    this.formHint,
    this.formHintsByName = const {},
    this.matchedCustomPatternId,
  });
}

/// Multi-lingual regex and token parser for in-game dialogue and status text.
class OcrDetectionEngine {
  List<({
    String id,
    RegExp regex,
    ScannerEventType eventType,
    bool hasPokemonPlaceholder,
  })> _compiledCustomPatterns = const [];

  OcrDetectionEngine({List<CustomOcrPattern> customPatterns = const []}) {
    updateCustomPatterns(customPatterns);
  }

  /// Replaces the active custom OCR pattern list and compiles regexes once.
  void updateCustomPatterns(List<CustomOcrPattern> patterns) {
    final compiled = <({
      String id,
      RegExp regex,
      ScannerEventType eventType,
      bool hasPokemonPlaceholder,
    })>[];
    for (final p in patterns) {
      if (!p.enabled) continue;
      final regex = OcrRegexPatterns.compileCustomTemplate(
        p.template,
        allowLiteralWithoutPlaceholder:
            p.eventType == ScannerEventType.softReset ||
            p.eventType == ScannerEventType.customReset ||
            p.eventType == ScannerEventType.eggHatched ||
            p.eventType == ScannerEventType.encounter,
      );
      if (regex != null) {
        compiled.add((
          id: p.id,
          regex: regex,
          eventType: p.eventType,
          hasPokemonPlaceholder: p.template.contains('{pokemon}'),
        ));
      }
    }
    _compiledCustomPatterns = List.unmodifiable(compiled);
  }

  /// Classifies whether [rawText] indicates a trainer battle challenge dialogue
  /// (e.g. "Teenager Joey möchte kämpfen!" / "Youngster Joey wants to battle!").
  bool detectTrainerChallengeCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return false;
    return OcrRegexPatterns.trainerChallengeCuePattern.hasMatch(trimmed);
  }

  /// Classifies whether [rawText] indicates an ongoing battle command menu
  /// or an explicit battle-end message (fled / defeated / fainted) for the
  /// single-screen battle-state deduplication tracker.
  BattleCue detectBattleCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return BattleCue.none;
    if (OcrRegexPatterns.battleEndCuePattern.hasMatch(trimmed)) {
      return BattleCue.battleEnded;
    }
    if (OcrRegexPatterns.battlePromptPattern.hasMatch(trimmed)) {
      return BattleCue.battleMenu;
    }
    return BattleCue.none;
  }

  /// Returns `true` when [rawText] indicates a single Pokémon fainting (e.g. "Wildes Flampion wurde besiegt!")
  /// rather than a full battle termination (fleeing, trainer victory, blackout).
  bool isSingleFaintCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return false;
    if (OcrRegexPatterns.fullBattleEndCuePattern.hasMatch(trimmed)) {
      return false;
    }
    return extractFaintedPokemonName(trimmed) != null;
  }

  /// Extracts the Pokémon name from a single-faint message, or returns `null` if none matches.
  String? extractFaintedPokemonName(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty ||
        OcrRegexPatterns.fullBattleEndCuePattern.hasMatch(trimmed)) {
      return null;
    }
    final lines = trimmed
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final candidates = <String>[
      if (lines.length > 1) lines.join(' '),
      ...lines,
    ];
    for (final candidate in candidates) {
      for (final pattern in OcrRegexPatterns.singleFaintCuePatterns) {
        final match = pattern.firstMatch(candidate);
        if (match == null) continue;
        var rawName = _extractFirstGroup(match).trim();
        rawName = rawName.replaceFirst(
          RegExp(
            r"^(?:(?:ein\s+)?wildes?|gegnerisches?|gegner\.?|(?:a\s+|the\s+)?(?:wild|foe(?:'s)?))\s+",
            caseSensitive: false,
          ),
          '',
        );
        final cleaned = _cleanName(rawName);
        if (cleaned.isNotEmpty && !_isInvalidCandidate(cleaned)) {
          return cleaned;
        }
      }
    }
    return null;
  }

  /// Classifies whether [rawText] indicates an egg-hatching prompt ("Oh?") or completion.
  EggHatchCue detectEggHatchCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return EggHatchCue.none;
    for (final ep in OcrRegexPatterns.eggHatchPatterns) {
      if (ep.regex.hasMatch(trimmed)) {
        return EggHatchCue.hatched;
      }
    }
    for (final line in trimmed.split(RegExp(r'[\r\n]+'))) {
      final lineTrimmed = line.trim();
      if (lineTrimmed.isNotEmpty &&
          OcrRegexPatterns.eggPromptCuePattern.hasMatch(lineTrimmed)) {
        return EggHatchCue.ohPrompt;
      }
    }
    return EggHatchCue.none;
  }

  /// Classifies whether [rawText] indicates a soft-reset / title-screen cue or custom reset rule.
  ResetCue detectResetCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return ResetCue.none;
    for (final cp in _compiledCustomPatterns) {
      if (cp.id.startsWith('shiny_hunt:') || cp.id.startsWith('shiny_base:')) {
        continue;
      }
      if ((cp.eventType == ScannerEventType.customReset ||
              cp.eventType == ScannerEventType.softReset) &&
          cp.regex.hasMatch(trimmed)) {
        return ResetCue.customReset;
      }
    }
    for (final line in trimmed.split(RegExp(r'[\r\n]+'))) {
      final lineTrimmed = line.trim();
      if (lineTrimmed.isNotEmpty &&
          OcrRegexPatterns.softResetCuePattern.hasMatch(lineTrimmed)) {
        return ResetCue.titleOrContinue;
      }
    }
    return ResetCue.none;
  }

  /// Parses [rawText] into an [OcrParseResult], or returns `null` if the text contains no valid game events.
  OcrParseResult? parse(
    String rawText, {
    OcrScanRole role = OcrScanRole.dialogueAndCatch,
    bool Function(String patternId)? customPatternFilter,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;

    // Split text into lines, strip PKScope HUD/emulator chrome & noise lines,
    // and add a joined dialogue view so multi-line DS boxes match cleanly.
    final lines = trimmed
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final filteredLines = lines.where((l) {
      if (OcrRegexPatterns.emulatorChromePattern.hasMatch(l) ||
          OcrRegexPatterns.battlePromptPattern.hasMatch(l) ||
          OcrRegexPatterns.nicknamePromptPattern.hasMatch(l)) {
        return false;
      }
      if (role == OcrScanRole.enemyHudFocusOnly) {
        return !OcrRegexPatterns.hudUiChromePattern.hasMatch(l);
      }
      return !OcrRegexPatterns.uiOrCounterPattern.hasMatch(l) &&
          !OcrRegexPatterns.noisePattern.hasMatch(l);
    }).toList();
    if (filteredLines.isEmpty) return null;

    // Evaluate shiny/alpha/gender markers only on filtered game text so emulator
    // title bars or ROM filenames containing "Shiny" never trigger false positives.
    final filteredJoined = filteredLines.join('\n');
    final isShiny = OcrRegexPatterns.shinyPattern.hasMatch(filteredJoined);
    final isAlpha = OcrRegexPatterns.alphaPattern.hasMatch(filteredJoined);

    String? gender;
    if (OcrRegexPatterns.genderMalePattern.hasMatch(filteredJoined)) {
      gender = 'male';
    } else if (OcrRegexPatterns.genderFemalePattern.hasMatch(filteredJoined)) {
      gender = 'female';
    }

    final globalFormHint = OcrFormHintExtractor.extractFormHint(
      filteredJoined,
      includeAmbiguous: false,
    );

    // Dedicated enemy HUD focus role (Zone B): never emit caught/evolved, allow multi-enemy names.
    if (role == OcrScanRole.enemyHudFocusOnly) {
      return _parseEnemyHudLines(
        filteredLines,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
    }

    final candidates = <String>[
      if (filteredLines.length > 1) filteredLines.join(' '),
      ...filteredLines,
    ];

    for (final lineTrimmed in candidates) {
      // Reject player battle-command / nickname prompts even when split across lines
      if (OcrRegexPatterns.battlePromptPattern.hasMatch(lineTrimmed) ||
          OcrRegexPatterns.nicknamePromptPattern.hasMatch(lineTrimmed)) {
        continue;
      }

      // Check user custom patterns first (allows explicit overrides per game/ROM)
      for (final cp in _compiledCustomPatterns) {
        if (customPatternFilter != null && !customPatternFilter(cp.id)) {
          continue;
        }
        final match = cp.regex.firstMatch(lineTrimmed);
        if (match != null) {
          if (!cp.hasPokemonPlaceholder) {
            return OcrParseResult(
              type: cp.eventType,
              extractedPokemonName: match.group(0)?.trim() ?? lineTrimmed,
              detectedLanguage: 'custom',
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.96,
              formHint: globalFormHint,
              matchedCustomPatternId: cp.id,
            );
          }
          if (match.groupCount >= 1) {
            final rawCaptured = match.group(1) ?? '';
            final hint = OcrFormHintExtractor.extractFormHint(
                  rawCaptured,
                  includeAmbiguous: true,
                ) ??
                globalFormHint;
            final name = _cleanName(rawCaptured);
            if (name.isNotEmpty && !_isInvalidCandidate(name)) {
              return OcrParseResult(
                type: cp.eventType,
                extractedPokemonName: name,
                detectedLanguage: 'custom',
                isShiny: isShiny,
                gender: gender,
                isAlpha: isAlpha,
                confidence: 0.96,
                isSmartSearchFallback: name.contains(' '),
                formHint: hint,
                matchedCustomPatternId: cp.id,
              );
            }
          }
        }
      }

      final eggResult = _matchSingleNamePatterns(
        OcrRegexPatterns.eggHatchPatterns,
        lineTrimmed,
        type: ScannerEventType.eggHatched,
        confidence: 0.95,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (eggResult != null) return eggResult;

      // Check Evolutions first
      for (final ep in OcrRegexPatterns.evolutionPatterns) {
        final match = ep.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final (rawPre, rawEvo) = _extractTwoGroups(match);
          final hint = OcrFormHintExtractor.extractFormHint(
                rawEvo,
                includeAmbiguous: true,
              ) ??
              globalFormHint;
          final pre = _cleanName(rawPre);
          final evo = _cleanName(rawEvo);
          if (pre.isNotEmpty &&
              evo.isNotEmpty &&
              !_isInvalidCandidate(pre) &&
              !_isInvalidCandidate(evo)) {
            return OcrParseResult(
              type: ScannerEventType.evolved,
              extractedPokemonName: evo,
              extractedPreEvolutionName: pre,
              detectedLanguage: ep.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.95,
              formHint: hint,
            );
          }
        }
      }

      final caughtResult = _matchSingleNamePatterns(
        OcrRegexPatterns.caughtPatterns,
        lineTrimmed,
        type: ScannerEventType.caught,
        confidence: 0.95,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (caughtResult != null) return caughtResult;

      // Check Trade (before Gift so "received in a trade" resolves to trade)
      final tradeResult = _matchSingleNamePatterns(
        OcrRegexPatterns.tradePatterns,
        lineTrimmed,
        type: ScannerEventType.trade,
        confidence: 0.94,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (tradeResult != null) return tradeResult;

      final giftResult = _matchSingleNamePatterns(
        OcrRegexPatterns.giftPatterns,
        lineTrimmed,
        type: ScannerEventType.gift,
        confidence: 0.93,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (giftResult != null) return giftResult;

      final multiTrainerResult = _matchMultiNamePatterns(
        OcrRegexPatterns.multiTrainerSendOutPatterns,
        lineTrimmed,
        type: ScannerEventType.trainerBattle,
        confidence: 0.92,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (multiTrainerResult != null) return multiTrainerResult;

      final singleTrainerResult = _matchSingleNamePatterns(
        OcrRegexPatterns.trainerSendOutPatterns,
        lineTrimmed,
        type: ScannerEventType.trainerBattle,
        confidence: 0.92,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (singleTrainerResult != null) return singleTrainerResult;

      // Check Multi-Encounter / Horde / Double Battle BEFORE single-encounter patterns
      final multiEncounterResult = _matchMultiNamePatterns(
        OcrRegexPatterns.multiEncounterPatterns,
        lineTrimmed,
        type: ScannerEventType.encounter,
        confidence: 0.92,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (multiEncounterResult != null) return multiEncounterResult;

      final singleEncounterResult = _matchSingleNamePatterns(
        OcrRegexPatterns.encounterPatterns,
        lineTrimmed,
        type: ScannerEventType.encounter,
        confidence: 0.90,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        globalFormHint: globalFormHint,
      );
      if (singleEncounterResult != null) return singleEncounterResult;
    }

    // Smart-Search Context Fallback: when DS pixel fonts garble dialogue verbs
    // (e.g. "Klasse!\nZr-rrokex wrde aefar«t!"), retain non-chrome dialogue tokens
    // so PokemonFuzzyMatcher.matchTokensFromLine can resolve the Pokémon.
    final dialogueText = filteredLines.join(' ');
    if (OcrRegexPatterns.battlePromptPattern.hasMatch(dialogueText) ||
        OcrRegexPatterns.battlePromptPattern.hasMatch(trimmed) ||
        OcrRegexPatterns.nicknamePromptPattern.hasMatch(dialogueText) ||
        OcrRegexPatterns.nicknamePromptPattern.hasMatch(trimmed)) {
      return null;
    }
    final isCatchContext =
        OcrRegexPatterns.smartCatchContextPattern.hasMatch(dialogueText);
    final isEncounterContext = !isCatchContext &&
        OcrRegexPatterns.smartEncounterContextPattern.hasMatch(dialogueText);

    if (isCatchContext || isEncounterContext) {
      final candidateLines = filteredLines
          .where((l) => !OcrRegexPatterns.pureExclamationTriggerPattern.hasMatch(l))
          .toList();
      final candidateText = (candidateLines.isNotEmpty
              ? candidateLines.join(' ')
              : dialogueText)
          .trim();
      final meaningfulTokens = candidateText
          .split(RegExp(r'\s+'))
          .map((t) => t.replaceAll(RegExp(r'''[!?,.:;"'`’•·_«»‹›\[\]\(\)]+'''), ''))
          .where(
            (t) =>
                t.length >= (OcrRegexPatterns.cjkPattern.hasMatch(t) ? 2 : 3) &&
                OcrRegexPatterns.letterPattern.hasMatch(t) &&
                !OcrRegexPatterns.stopWordCandidatePattern.hasMatch(t) &&
                !OcrRegexPatterns.pureExclamationTriggerPattern.hasMatch(t) &&
                !OcrNoiseStopWords.all.contains(t.toLowerCase()),
          );
      if (candidateText.isNotEmpty && meaningfulTokens.isNotEmpty) {
        final hasMultiCue = isEncounterContext &&
            RegExp(
              r'(?:\b(?:und|and|et|y|e|horde|gruppe|pack)\b|[&,と과和与與])',
              caseSensitive: false,
            ).hasMatch(candidateText);
        return OcrParseResult(
          type: isCatchContext
              ? ScannerEventType.caught
              : ScannerEventType.encounter,
          extractedPokemonName:
              OcrFormHintExtractor.stripFormTokens(candidateText),
          detectedLanguage: null,
          isShiny: isShiny,
          gender: gender,
          isAlpha: isAlpha,
          confidence: 0.78,
          isSmartSearchFallback: true,
          isMultiEncounter: hasMultiCue,
          formHint: globalFormHint,
        );
      }
    }

    return null;
  }

  OcrParseResult? _parseEnemyHudLines(
    List<String> filteredLines, {
    required bool isShiny,
    required String? gender,
    required bool isAlpha,
    required String? globalFormHint,
  }) {
    final hudNames = <String>[];
    final hudFormHints = <String?>[];
    final hudFormHintsByName = <String, String>{};
    for (final rawLine in filteredLines) {
      final rawStripped = _stripHudMetadataRaw(rawLine);
      final cleanedLine = _cleanName(rawStripped);
      if (cleanedLine.isEmpty || _isInvalidCandidate(cleanedLine)) continue;
      final allowAmbiguous =
          !OcrFormHintExtractor.isAmbiguousBattleNoise(rawLine);
      final subParts = rawStripped.split(RegExp(r'\s{2,}|[·|,/]+'));
      for (final rawPart in subParts) {
        final partHint = OcrFormHintExtractor.extractFormHint(
          rawPart,
          includeAmbiguous: allowAmbiguous,
        );
        final part = _cleanName(rawPart);
        if (part.isEmpty || _isInvalidCandidate(part)) continue;
        if (part.length >= (OcrRegexPatterns.cjkPattern.hasMatch(part) ? 2 : 3)) {
          hudNames.add(part);
          hudFormHints.add(partHint);
          if (partHint != null) {
            hudFormHintsByName[part.toLowerCase()] = partHint;
          }
        }
      }
    }
    final joinedHud =
        OcrFormHintExtractor.stripFormTokens(filteredLines.join(' ').trim());
    final meaningfulTokens = joinedHud
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'''[!?,.:;"'`’•·_«»‹›\[\]\(\)]+'''), ''))
        .where(
          (t) =>
              t.length >= (OcrRegexPatterns.cjkPattern.hasMatch(t) ? 2 : 3) &&
              OcrRegexPatterns.letterPattern.hasMatch(t) &&
              !OcrRegexPatterns.stopWordCandidatePattern.hasMatch(t) &&
              !OcrRegexPatterns.pureExclamationTriggerPattern.hasMatch(t),
        );
    if (joinedHud.isEmpty || (meaningfulTokens.isEmpty && hudNames.isEmpty)) {
      return null;
    }
    String? hudFormHint;
    if (hudNames.length == 1) {
      hudFormHint = hudFormHintsByName[hudNames.first.toLowerCase()] ??
          globalFormHint;
    } else if (hudFormHintsByName.isEmpty) {
      hudFormHint = globalFormHint;
    }
    return OcrParseResult(
      type: ScannerEventType.encounter,
      extractedPokemonName: joinedHud,
      extractedPokemonNames: List.unmodifiable(hudNames),
      extractedPokemonFormHints: List.unmodifiable(hudFormHints),
      detectedLanguage: null,
      isShiny: isShiny,
      gender: gender,
      isAlpha: isAlpha,
      confidence: 0.85,
      isSmartSearchFallback: true,
      isMultiEncounter: true,
      formHint: hudFormHint,
      formHintsByName: Map.unmodifiable(hudFormHintsByName),
    );
  }

  OcrParseResult? _matchSingleNamePatterns(
    List<({RegExp regex, String lang})> patterns,
    String lineTrimmed, {
    required ScannerEventType type,
    required double confidence,
    required bool isShiny,
    required String? gender,
    required bool isAlpha,
    required String? globalFormHint,
  }) {
    for (final p in patterns) {
      final match = p.regex.firstMatch(lineTrimmed);
      if (match != null) {
        final rawCaptured = _extractFirstGroup(match);
        final hint = OcrFormHintExtractor.extractFormHint(
              rawCaptured,
              includeAmbiguous: true,
            ) ??
            globalFormHint;
        final name = _cleanName(rawCaptured);
        if (name.isNotEmpty && !_isInvalidCandidate(name)) {
          return OcrParseResult(
            type: type,
            extractedPokemonName: name,
            detectedLanguage: p.lang,
            isShiny: isShiny,
            gender: gender,
            isAlpha: isAlpha,
            confidence: confidence,
            formHint: hint,
          );
        }
      }
    }
    return null;
  }

  OcrParseResult? _matchMultiNamePatterns(
    List<({RegExp regex, String lang})> patterns,
    String lineTrimmed, {
    required ScannerEventType type,
    required double confidence,
    required bool isShiny,
    required String? gender,
    required bool isAlpha,
    required String? globalFormHint,
  }) {
    for (final p in patterns) {
      final match = p.regex.firstMatch(lineTrimmed);
      if (match != null) {
        final groups = <String>[];
        for (int g = 1; g <= match.groupCount; g++) {
          final grp = match.group(g);
          if (grp != null && grp.trim().isNotEmpty) {
            groups.add(grp);
          }
        }
        final parsed = _splitMultiPokemonNamesWithHints(groups);
        final names = parsed.names;
        final hints = parsed.formHintsByName;
        if (names.isNotEmpty) {
          final singleHint = names.length == 1
              ? (hints[names.first.toLowerCase()] ?? globalFormHint)
              : (hints.isEmpty ? globalFormHint : null);
          return OcrParseResult(
            type: type,
            extractedPokemonName: names.first,
            extractedPokemonNames: names,
            extractedPokemonFormHints: parsed.formHints,
            detectedLanguage: p.lang,
            isShiny: isShiny,
            gender: gender,
            isAlpha: isAlpha,
            confidence: confidence,
            isMultiEncounter: true,
            formHint: singleHint,
            formHintsByName: hints,
          );
        }
      }
    }
    return null;
  }

  bool _isNoise(String text) {
    if (text.trim().isEmpty) return true;
    return OcrRegexPatterns.noisePattern.hasMatch(text) ||
        OcrRegexPatterns.uiOrCounterPattern.hasMatch(text);
  }

  bool _isInvalidCandidate(String candidate) {
    final trimmed = candidate.trim();
    if (_isNoise(trimmed)) return true;
    final lower = trimmed.toLowerCase();
    if (OcrRegexPatterns.stopWordCandidatePattern.hasMatch(trimmed) ||
        OcrNoiseStopWords.all.contains(lower)) {
      return true;
    }
    // Reject purely numeric / symbol garbage like "1487"
    if (!OcrRegexPatterns.letterPattern.hasMatch(trimmed)) return true;
    return false;
  }

  String _extractFirstGroup(RegExpMatch match) {
    for (int g = 1; g <= match.groupCount; g++) {
      final value = match.group(g);
      if (value != null && value.trim().isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  (String, String) _extractTwoGroups(RegExpMatch match) {
    final nonNull = <String>[];
    for (int g = 1; g <= match.groupCount; g++) {
      final value = match.group(g);
      if (value != null && value.trim().isNotEmpty) {
        nonNull.add(value);
      }
    }
    if (nonNull.length >= 2) {
      return (nonNull[0], nonNull[1]);
    }
    return ('', '');
  }

  String _cleanName(String raw) {
    var s = raw.trim();
    // Strip common surrounding noise / quotes / punctuation
    s = s.replaceAll(RegExp(r'^["\s¡!！]+|["\s!！]+$'), '');
    // Strip standalone leading indefinite articles (e.g. "ein Glumanda", "a Charmander")
    final withoutArticle = s.replaceFirst(
      RegExp(r'^(?:ein|eine|un|une|una|a|an)\s+', caseSensitive: false),
      '',
    );
    if (withoutArticle.trim().isNotEmpty) {
      s = withoutArticle.trim();
    }
    // Strip tags like (Männlich), (Weiblich), (Shiny), (schillernd), ♂, ♀, ✨, Alpha, Elite
    s = s.replaceAll(
      RegExp(
        r'[\(\[](?:männlich|weiblich|male|female|shiny|schillernd|chromatique|variocolor|cromatico|alpha|elite|baron|alfa)[\)\]]',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'[♂♀✨*]'), '');
    s = s.replaceAll(
      RegExp(
        r'\b(?:shiny|schillernd|chromatique|variocolor|cromatico|alpha|elite|baron|alfa)\b',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(
      RegExp(r'(?:いろちがい|色違い|이로치|异色|異色|オヤブン|우두머리|头目|頭目)'),
      '',
    );
    s = OcrFormHintExtractor.stripFormTokens(s);
    return s.trim();
  }

  ({
    List<String> names,
    List<String?> formHints,
    Map<String, String> formHintsByName,
  }) _splitMultiPokemonNamesWithHints(List<String> rawGroups) {
    final out = <String>[];
    final formHints = <String?>[];
    final hints = <String, String>{};
    for (final group in rawGroups) {
      final parts = group.split(
        RegExp(r'(?:,|\s+(?:und|and|&)\s+)', caseSensitive: false),
      );
      for (final part in parts) {
        final hint = OcrFormHintExtractor.extractFormHint(
          part,
          includeAmbiguous: !OcrFormHintExtractor.isAmbiguousBattleNoise(part),
        );
        final cleaned = _cleanName(part);
        if (cleaned.isEmpty || _isInvalidCandidate(cleaned)) continue;
        final key = cleaned.toLowerCase();
        out.add(cleaned);
        formHints.add(hint);
        if (hint != null) {
          hints[key] = hint;
        }
      }
    }
    return (
      names: List.unmodifiable(out),
      formHints: List.unmodifiable(formHints),
      formHintsByName: Map.unmodifiable(hints),
    );
  }

  String _stripHudMetadataRaw(String rawLine) {
    var line = rawLine.trim();
    line = line.replaceAll(RegExp(r'[♂♀✨*]'), ' ');
    line = line.replaceAll(
      RegExp(r'(?:Lv|Lvl|Level)\.?\s*\d*', caseSensitive: false),
      ' ',
    );
    line = line.replaceAll(
      RegExp(r'\b(?:KP|HP)\b\s*\d*(?:/\d+)?', caseSensitive: false),
      ' ',
    );
    line = line.replaceAll(RegExp(r'\b\d+\s*[/\-–:]\s*\d+\b'), ' ');
    line = line.replaceAllMapped(
      RegExp(r'([A-Za-zÀ-ÿ])\s+([01|]+)\s+([A-Za-zÀ-ÿ])'),
      (m) => '${m[1]}${m[2]}${m[3]}',
    );
    line = line.replaceAll(RegExp(r'\b\d+(?:/\d+)?\b'), ' ');
    return line.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
