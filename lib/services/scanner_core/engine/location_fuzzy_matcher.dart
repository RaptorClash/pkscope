import 'dart:math' as math;

import '../models/route_detection_event.dart';

/// Single localized location entry indexed by [LocationFuzzyMatcher].
class _IndexedLocationEntry {
  final String canonicalKey;
  final String langCode;
  final String displayName;
  final String normalized;
  final String? routeNumberToken;
  final Map<int, int> charFreq;

  const _IndexedLocationEntry({
    required this.canonicalKey,
    required this.langCode,
    required this.displayName,
    required this.normalized,
    required this.routeNumberToken,
    required this.charFreq,
  });
}

/// Robust, multi-lingual fuzzy matcher for Pokémon location banners (routes, cities, caves).
///
/// Design guarantees:
/// - Supports all 10 franchise languages (`de`, `en`, `fr`, `es`, `es-419`, `it`, `ja`, `ko`, `zh-Hans`, `zh-Hant`).
/// - Handles OCR confusions (`0↔O`, `|→l`) and leading zeros (`Route 01` ↔ `Route 1`).
/// - Strict numeric token guard: `Route 1` NEVER matches `Route 10`, `Route 11`, or `Route 2`.
/// - Rejects battle dialogue, move usage, menu lines, and noisy/short text.
/// - Disambiguates shared names (e.g. "Route 1" in Kanto vs. Unova) via `allowedCanonicalKeys`.
class LocationFuzzyMatcher {
  static final RegExp _battleNoisePattern = RegExp(
    r'\b(?:wildes?|wild|erscheint|appeared|was\s+soll|what\s+will|setzt\s+|used\s+|besiegt|fainted|geflohen|ran\s+away|beutel|flucht|kamp[ft]|fight|bag|run|spitzname|nickname|gefangen|caught|schlüpft|hatched|kp\s*\d+|lv\.?\s*\d+)\b',
    caseSensitive: false,
  );

  static final RegExp _numericTokenPattern = RegExp(r'\d+');
  static final RegExp _hasLetterOrCjk = RegExp(
    r'[a-z\u3040-\u30ff\u4e00-\u9fff\uac00-\ud7af]',
  );

  static const Map<String, String> _diacritics = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'ae', 'å': 'a',
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'oe',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'ue',
    'ç': 'c', 'ñ': 'n', 'ß': 'ss',
  };

  final Map<String, Map<String, String>> _languageMap;
  final List<_IndexedLocationEntry> _entries = [];
  final Map<String, List<_IndexedLocationEntry>> _exactByNormalized = {};
  final Map<String?, List<_IndexedLocationEntry>> _entriesByRouteNumber = {};

  LocationFuzzyMatcher._(this._languageMap) {
    _languageMap.forEach((canonicalKey, langMap) {
      langMap.forEach((langCode, displayName) {
        final normalized = _normalizeForMatching(displayName);
        if (normalized.isEmpty) return;
        final routeNum = _extractNumericSignature(normalized);
        final entry = _IndexedLocationEntry(
          canonicalKey: canonicalKey,
          langCode: langCode,
          displayName: displayName,
          normalized: normalized,
          routeNumberToken: routeNum,
          charFreq: _buildCharFreq(normalized),
        );
        _entries.add(entry);
        _exactByNormalized.putIfAbsent(normalized, () => []).add(entry);
        _entriesByRouteNumber.putIfAbsent(routeNum, () => []).add(entry);
      });
    });
  }

  /// Returns a deep-copied snapshot of the indexed language map suitable for isolate transfer.
  Map<String, Map<String, String>> get languageMapSnapshot => {
        for (final e in _languageMap.entries)
          e.key: Map<String, String>.from(e.value),
      };

  static Map<int, int> _buildCharFreq(String s) {
    final freq = <int, int>{};
    for (int i = 0; i < s.length; i++) {
      final cu = s.codeUnitAt(i);
      freq[cu] = (freq[cu] ?? 0) + 1;
    }
    return freq;
  }

  /// Lossless multiset lower bound on Levenshtein edit distance.
  ///
  /// Every excess character in `a` requires at least a deletion or substitution,
  /// and every excess character in `b` requires at least an insertion or
  /// substitution, so `levenshtein(a, b) >= max(excessA, excessB)` always holds.
  static int _charBagMinEdits(Map<int, int> a, Map<int, int> b) {
    int excessA = 0;
    a.forEach((ch, countA) {
      final diff = countA - (b[ch] ?? 0);
      if (diff > 0) excessA += diff;
    });
    int excessB = 0;
    b.forEach((ch, countB) {
      final diff = countB - (a[ch] ?? 0);
      if (diff > 0) excessB += diff;
    });
    return excessA > excessB ? excessA : excessB;
  }

  /// Builds a matcher from `canonicalKey -> {langCode: displayName}`.
  factory LocationFuzzyMatcher.fromLanguageMap(
    Map<String, Map<String, String>> languageMap,
  ) {
    return LocationFuzzyMatcher._(languageMap);
  }

  /// Returns `true` if no location entries are loaded.
  bool get isEmpty => _entries.isEmpty;

  /// Returns the total number of canonical locations indexed.
  int get canonicalCount => _languageMap.length;

  /// Resolves the best localized display name for [canonicalKey] in [languageCode].
  String resolveDisplayName(String canonicalKey, {String languageCode = 'de'}) {
    final map = _languageMap[canonicalKey];
    if (map == null || map.isEmpty) return canonicalKey;
    final normLang = _normalizeLang(languageCode);
    for (final entry in map.entries) {
      if (_normalizeLang(entry.key) == normLang && entry.value.isNotEmpty) {
        return entry.value;
      }
    }
    return map['en'] ?? map['de'] ?? map.values.first;
  }

  static String _normalizeLang(String code) =>
      code.toLowerCase().replaceAll('_', '-').trim();

  static String _normalizeForMatching(String raw) {
    var s = raw.trim().toLowerCase();
    // Common OCR confusions inside words
    s = s.replaceAll('’', "'").replaceAll('‘', "'").replaceAll('`', "'");

    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final ch = s[i];
      buf.write(_diacritics[ch] ?? ch);
    }
    s = buf.toString();

    // OCR glyph confusions: '0' inside Latin words -> 'o', 'I'/'|' inside Latin words -> 'l'
    s = s.replaceAllMapped(
      RegExp(r'(?<=[a-z])0(?=[a-z])'),
      (_) => 'o',
    );
    s = s.replaceAllMapped(
      RegExp(r'(?<=[a-z])\|(?=[a-z])'),
      (_) => 'l',
    );
    // Normalize punctuation and separators
    s = s.replaceAll(RegExp(r"['\-_.,!?:;()\[\]{}]"), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    // OCR glyph confusion inside numeric tokens: 'O' adjacent to digits -> '0' (e.g. "Route 1O", "Route O1", "Route 1O1")
    s = s.replaceAllMapped(RegExp(r'(?<=\d)o(?=\d|\b)'), (_) => '0');
    s = s.replaceAllMapped(RegExp(r'(?<!\w)o(?=\d)'), (_) => '0');
    // Normalize leading zeros on route numbers: "route 01" -> "route 1"
    s = s.replaceAllMapped(
      RegExp(r'\b0+(\d+)\b'),
      (m) => m.group(1)!,
    );
    // Also handle CJK numbers with leading zeros (never strip internal zeros like 101/201/100)
    s = s.replaceAllMapped(
      RegExp(r'(?<!\d)0+(\d+)'),
      (m) => m.group(1)!,
    );
    return s;
  }

  static String? _extractNumericSignature(String normalized) {
    final matches = _numericTokenPattern.allMatches(normalized).toList();
    if (matches.isEmpty) return null;
    return matches.map((m) => int.tryParse(m.group(0)!)?.toString() ?? m.group(0)!).join(',');
  }

  static bool _isLikelyNoiseLine(String line) {
    final trimmed = line.trim();
    if (trimmed.length < 2) return true;
    if (_battleNoisePattern.hasMatch(trimmed)) return true;
    final norm = _normalizeForMatching(trimmed);
    if (norm.length < 2 || !_hasLetterOrCjk.hasMatch(norm)) return true;
    return false;
  }

  /// Attempts to match a raw OCR frame (single or multi-line) against known locations.
  ///
  /// When [passiveMode] is `true` (Zone A / Zone B / full-frame), stricter confidence
  /// and line-length guards apply to eliminate false positives during gameplay.
  RouteMatchResult? match(
    String rawText, {
    String? activeLanguage,
    Set<String>? allowedCanonicalKeys,
    bool passiveMode = false,
  }) {
    if (_entries.isEmpty || rawText.trim().isEmpty) return null;

    final threshold = passiveMode ? 0.86 : 0.80;
    final normLang = activeLanguage == null || activeLanguage == 'auto'
        ? null
        : _normalizeLang(activeLanguage);

    final lines = rawText
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    RouteMatchResult? best;
    double bestRankScore = -1.0;

    for (final line in lines) {
      if (_isLikelyNoiseLine(line)) continue;
      final wordCount = line.split(RegExp(r'\s+')).length;
      // Reject long dialogue sentences in passive mode
      if (passiveMode && (line.length > 42 || wordCount > 5)) continue;

      final normLine = _normalizeForMatching(line);
      if (normLine.length < 2) continue;

      final lineNumSig = _extractNumericSignature(normLine);

      // 1. Fast exact normalized lookup
      final exactHits = _exactByNormalized[normLine];
      if (exactHits != null && exactHits.isNotEmpty) {
        final chosen = _pickBestCandidate(
          exactHits,
          normLang: normLang,
          allowedCanonicalKeys: allowedCanonicalKeys,
        );
        if (chosen != null) {
          final rankScore = _rankScore(
            confidence: 1.0,
            entry: chosen,
            normLang: normLang,
            allowedCanonicalKeys: allowedCanonicalKeys,
          );
          if (rankScore > bestRankScore) {
            bestRankScore = rankScore;
            best = RouteMatchResult(
              canonicalLocation: chosen.canonicalKey,
              displayName: resolveDisplayName(
                chosen.canonicalKey,
                languageCode: normLang ?? chosen.langCode,
              ),
              matchedLanguage: chosen.langCode,
              confidence: 1.0,
              rawText: line,
            );
          }
          continue;
        }
      }

      // 2. Indexed fuzzy similarity pass with strict numeric-token guard + lossless char-bag pre-filter
      final candidates = _entriesByRouteNumber[lineNumSig];
      if (candidates == null || candidates.isEmpty) continue;
      final lineFreq = _buildCharFreq(normLine);
      final minLenRatio = passiveMode ? 0.72 : 0.62;

      for (final entry in candidates) {
        if (allowedCanonicalKeys != null &&
            allowedCanonicalKeys.isNotEmpty &&
            !allowedCanonicalKeys.contains(entry.canonicalKey)) {
          continue;
        }

        // Language filter: when specific language set, check that language + EN fallback
        if (normLang != null) {
          final entryLang = _normalizeLang(entry.langCode);
          if (entryLang != normLang && entryLang != 'en') continue;
        }

        final maxLen = math.max(normLine.length, entry.normalized.length);
        final minLen = math.min(normLine.length, entry.normalized.length);
        if (maxLen == 0 || minLen / maxLen < minLenRatio) {
          continue;
        }

        final maxAllowedEdits = ((1.0 - threshold) * maxLen + 1e-9).floor();
        if ((normLine.length - entry.normalized.length).abs() >
            maxAllowedEdits) {
          continue;
        }
        if (_charBagMinEdits(lineFreq, entry.charFreq) > maxAllowedEdits) {
          continue;
        }

        final dist = _levenshteinBounded(
          normLine,
          entry.normalized,
          maxAllowedEdits,
        );
        if (dist > maxAllowedEdits) continue;
        final similarity = 1.0 - (dist / maxLen);
        if (similarity < threshold) continue;

        final rankScore = _rankScore(
          confidence: similarity,
          entry: entry,
          normLang: normLang,
          allowedCanonicalKeys: allowedCanonicalKeys,
        );
        if (rankScore > bestRankScore) {
          bestRankScore = rankScore;
          best = RouteMatchResult(
            canonicalLocation: entry.canonicalKey,
            displayName: resolveDisplayName(
              entry.canonicalKey,
              languageCode: normLang ?? entry.langCode,
            ),
            matchedLanguage: entry.langCode,
            confidence: similarity,
            rawText: line,
          );
        }
      }
    }

    return best;
  }

  _IndexedLocationEntry? _pickBestCandidate(
    List<_IndexedLocationEntry> candidates, {
    required String? normLang,
    required Set<String>? allowedCanonicalKeys,
  }) {
    final scoped = (allowedCanonicalKeys != null &&
            allowedCanonicalKeys.isNotEmpty)
        ? candidates
            .where((c) => allowedCanonicalKeys.contains(c.canonicalKey))
            .toList()
        : candidates;

    // When a strict regional whitelist is active and none of the candidates exist
    // in that region/version set, reject rather than returning an out-of-region route.
    if (allowedCanonicalKeys != null &&
        allowedCanonicalKeys.isNotEmpty &&
        scoped.isEmpty) {
      return null;
    }

    final pool = scoped.isNotEmpty ? scoped : candidates;
    _IndexedLocationEntry? winner;
    double bestScore = -1.0;
    for (final c in pool) {
      final score = _rankScore(
        confidence: 1.0,
        entry: c,
        normLang: normLang,
        allowedCanonicalKeys: allowedCanonicalKeys,
      );
      if (score > bestScore) {
        bestScore = score;
        winner = c;
      }
    }
    return winner;
  }

  double _rankScore({
    required double confidence,
    required _IndexedLocationEntry entry,
    required String? normLang,
    required Set<String>? allowedCanonicalKeys,
  }) {
    var score = confidence;
    if (allowedCanonicalKeys != null &&
        allowedCanonicalKeys.contains(entry.canonicalKey)) {
      score += 0.15;
    }
    if (normLang != null && _normalizeLang(entry.langCode) == normLang) {
      score += 0.08;
    }
    return score;
  }

  /// Searches indexed locations for the manual Route Picker dialog.
  List<RouteMatchResult> searchLocations(
    String query, {
    String displayLanguage = 'de',
    Set<String>? allowedCanonicalKeys,
    int limit = 40,
  }) {
    final normQuery = _normalizeForMatching(query);
    final keys = _languageMap.keys.where((k) {
      if (allowedCanonicalKeys == null || allowedCanonicalKeys.isEmpty) {
        return true;
      }
      return allowedCanonicalKeys.contains(k);
    }).toList();

    if (normQuery.isEmpty) {
      final sorted = List<String>.from(keys)
        ..sort((a, b) => resolveDisplayName(a, languageCode: displayLanguage)
            .toLowerCase()
            .compareTo(
              resolveDisplayName(b, languageCode: displayLanguage).toLowerCase(),
            ));
      return sorted.take(limit).map((key) {
        final display = resolveDisplayName(key, languageCode: displayLanguage);
        return RouteMatchResult(
          canonicalLocation: key,
          displayName: display,
          matchedLanguage: displayLanguage,
          confidence: 1.0,
          rawText: display,
          isManualOverride: true,
        );
      }).toList();
    }

    final scored = <({String key, String display, String lang, double score})>[];
    for (final key in keys) {
      final langMap = _languageMap[key] ?? const {};
      double bestScore = 0.0;
      String bestLang = displayLanguage;

      langMap.forEach((lang, name) {
        final normName = _normalizeForMatching(name);
        if (normName == normQuery) {
          if (1.0 > bestScore) {
            bestScore = 1.0;
            bestLang = lang;
          }
        } else if (normName.startsWith(normQuery)) {
          if (0.92 > bestScore) {
            bestScore = 0.92;
            bestLang = lang;
          }
        } else if (normName.contains(normQuery)) {
          if (0.85 > bestScore) {
            bestScore = 0.85;
            bestLang = lang;
          }
        } else {
          final maxLen = math.max(normName.length, normQuery.length);
          if (maxLen > 0) {
            final sim = 1.0 - (_levenshtein(normName, normQuery) / maxLen);
            if (sim >= 0.65 && sim > bestScore) {
              bestScore = sim;
              bestLang = lang;
            }
          }
        }
      });

      if (bestScore > 0) {
        scored.add((
          key: key,
          display: resolveDisplayName(key, languageCode: displayLanguage),
          lang: bestLang,
          score: bestScore,
        ));
      }
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.display.toLowerCase().compareTo(b.display.toLowerCase());
    });

    return scored.take(limit).map((s) {
      return RouteMatchResult(
        canonicalLocation: s.key,
        displayName: s.display,
        matchedLanguage: s.lang,
        confidence: s.score,
        rawText: query,
        isManualOverride: true,
      );
    }).toList();
  }

  static int _levenshteinBounded(String a, String b, int maxDist) {
    final lenA = a.length;
    final lenB = b.length;
    if (lenA == 0) return lenB;
    if (lenB == 0) return lenA;
    if ((lenA - lenB).abs() > maxDist) return maxDist + 1;

    var prev = List<int>.generate(lenB + 1, (i) => i);
    var curr = List<int>.filled(lenB + 1, 0);

    for (int i = 1; i <= lenA; i++) {
      curr[0] = i;
      int rowMin = i;
      final ca = a.codeUnitAt(i - 1);
      for (int j = 1; j <= lenB; j++) {
        final cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        final cell = math.min(math.min(del, ins), sub);
        curr[j] = cell;
        if (cell < rowMin) rowMin = cell;
      }
      if (rowMin > maxDist) return maxDist + 1;
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[lenB];
  }

  static int _levenshtein(String a, String b) {
    final lenA = a.length;
    final lenB = b.length;
    if (lenA == 0) return lenB;
    if (lenB == 0) return lenA;

    var prev = List<int>.generate(lenB + 1, (i) => i);
    var curr = List<int>.filled(lenB + 1, 0);

    for (int i = 1; i <= lenA; i++) {
      curr[0] = i;
      final ca = a.codeUnitAt(i - 1);
      for (int j = 1; j <= lenB; j++) {
        final cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        curr[j] = math.min(math.min(del, ins), sub);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[lenB];
  }
}
