import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import '../../desktop_tracker/desktop_capture_driver.dart';
import '../../desktop_tracker/screen_region.dart';

/// Result returned by [VisualFormColorMatcher] when a Pokémon form is visually
/// distinguished with sufficient confidence and separation margin.
class VisualFormMatchResult {
  final String formName;
  final double confidence;

  const VisualFormMatchResult({
    required this.formName,
    required this.confidence,
  });
}

/// Pure-Dart (<2ms) lightweight 16-bin HSV color histogram matcher for
/// visually distinguishable multi-form Pokémon (seasonal, regional, color forms).
class VisualFormColorMatcher {
  static const String defaultAssetPath = 'assets/data/form_color_profiles.json';
  static const double defaultMinConfidence = 0.62;
  static const double defaultMinSeparationMargin = 0.08;

  final Map<int, Map<String, List<double>>> _profiles;

  VisualFormColorMatcher.fromProfiles(
    Map<int, Map<String, List<double>>> profiles,
  ) : _profiles = profiles;

  /// Loads precomputed form color profiles from Flutter's asset bundle.
  static Future<VisualFormColorMatcher> loadFromAsset({
    String assetPath = defaultAssetPath,
  }) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return VisualFormColorMatcher.fromProfiles(const {});
      }
      final parsed = <int, Map<String, List<double>>>{};
      for (final entry in decoded.entries) {
        final pid = int.tryParse(entry.key.toString());
        if (pid == null || entry.value is! Map) continue;
        final formMap = <String, List<double>>{};
        final rawForms = entry.value as Map;
        for (final fEntry in rawForms.entries) {
          if (fEntry.value is! List) continue;
          final vec = (fEntry.value as List)
              .map((v) => (v as num?)?.toDouble() ?? 0.0)
              .toList(growable: false);
          if (vec.length == 16) {
            formMap[fEntry.key.toString()] = vec;
          }
        }
        if (formMap.length >= 2) {
          parsed[pid] = formMap;
        }
      }
      return VisualFormColorMatcher.fromProfiles(parsed);
    } catch (_) {
      return VisualFormColorMatcher.fromProfiles(const {});
    }
  }

  /// Whether color profiles are available for [pokemonId].
  bool hasProfilesFor(int pokemonId) =>
      (_profiles[pokemonId]?.length ?? 0) >= 2;

  /// Matches [frame] against [candidateForms] for [pokemonId] and returns the
  /// winning form only when confidence >= [minConfidence] and separation from
  /// the runner-up >= [minSeparationMargin].
  VisualFormMatchResult? matchForm({
    required int pokemonId,
    required CapturedFrame frame,
    required List<String> candidateForms,
    ScreenRegion? normalizedSpriteZone,
    bool useFullFrame = false,
    double minConfidence = defaultMinConfidence,
    double minSeparationMargin = defaultMinSeparationMargin,
  }) {
    if (candidateForms.length < 2) return null;
    final profilesForSpecies = _profiles[pokemonId];
    if (profilesForSpecies == null || profilesForSpecies.length < 2) {
      return null;
    }

    final scoredCandidates = <({String name, List<double> profile})>[];
    for (final form in candidateForms) {
      final profile = profilesForSpecies[form];
      if (profile != null && profile.length == 16) {
        scoredCandidates.add((name: form, profile: profile));
      }
    }
    if (scoredCandidates.length < 2) return null;

    final hist = extractOpponentHistogram(
      frame,
      spriteRegion: normalizedSpriteZone,
      useFullFrame: useFullFrame,
    );
    if (hist == null) return null;

    String? bestName;
    double bestScore = -1.0;
    double secondScore = -1.0;

    for (final cand in scoredCandidates) {
      final sim = histogramSimilarity(hist, cand.profile);
      if (sim > bestScore) {
        secondScore = bestScore;
        bestScore = sim;
        bestName = cand.name;
      } else if (sim > secondScore) {
        secondScore = sim;
      }
    }

    if (bestName == null || bestScore < minConfidence) {
      return null;
    }
    if (secondScore >= 0.0 && (bestScore - secondScore) < minSeparationMargin) {
      return null;
    }

    return VisualFormMatchResult(
      formName: bestName,
      confidence: bestScore,
    );
  }

  /// Computes similarity (`0.0..1.0`) between two normalized 16-bin histograms.
  static double histogramSimilarity(List<double> a, List<double> b) {
    if (a.length != 16 || b.length != 16) return 0.0;
    double l1 = 0.0;
    for (int i = 0; i < 16; i++) {
      l1 += (a[i] - b[i]).abs();
    }
    return (1.0 - 0.5 * l1).clamp(0.0, 1.0);
  }

  /// Extracts a normalized 16-bin HSV histogram from the opponent sprite crop
  /// of [frame] (`bgra8888`) with simple border-background suppression.
  static List<double>? extractOpponentHistogram(
    CapturedFrame frame, {
    ScreenRegion? spriteRegion,
    bool useFullFrame = false,
  }) {
    if (frame.width <= 0 || frame.height <= 0) return null;
    if (frame.pixelFormat != 'bgra8888') return null;
    final expectedBytes = frame.width * frame.height * 4;
    if (frame.bytes.length < expectedBytes || expectedBytes < 4) return null;

    int x0;
    int x1;
    int y0;
    int y1;
    if (spriteRegion != null) {
      x0 = spriteRegion.x.floor().clamp(0, frame.width - 1);
      y0 = spriteRegion.y.floor().clamp(0, frame.height - 1);
      x1 = (spriteRegion.x + spriteRegion.width).ceil().clamp(x0 + 1, frame.width);
      y1 = (spriteRegion.y + spriteRegion.height).ceil().clamp(y0 + 1, frame.height);
    } else if (useFullFrame) {
      x0 = 0;
      y0 = 0;
      x1 = frame.width;
      y1 = frame.height;
    } else {
      // Default opponent battle sprite zone (upper-right / center battle stage)
      x0 = (frame.width * 0.50).floor();
      x1 = math.max(x0 + 1, (frame.width * 0.90).ceil());
      y0 = (frame.height * 0.12).floor();
      y1 = math.max(y0 + 1, (frame.height * 0.58).ceil());
    }

    final regionW = x1 - x0;
    final regionH = y1 - y0;
    final regionPixels = regionW * regionH;
    if (regionPixels <= 0) return null;
    final stride = math.max(1, math.sqrt(regionPixels / 1200).floor());

    final rawBins = List<double>.filled(16, 0.0);
    final borderBins = List<int>.filled(16, 0);
    int totalSampled = 0;
    int borderTotal = 0;

    final borderInsetX = math.max(1, (regionW * 0.10).floor());
    final borderInsetY = math.max(1, (regionH * 0.10).floor());

    for (int y = y0; y < y1; y += stride) {
      final rowOffset = y * frame.width;
      final onBorderY = y < y0 + borderInsetY || y >= y1 - borderInsetY;
      for (int x = x0; x < x1; x += stride) {
        final idx = (rowOffset + x) * 4;
        final b = frame.bytes[idx] / 255.0;
        final g = frame.bytes[idx + 1] / 255.0;
        final r = frame.bytes[idx + 2] / 255.0;

        final bin = _classifyPixelBin(r, g, b);
        rawBins[bin] += 1.0;
        totalSampled++;

        final onBorderX = x < x0 + borderInsetX || x >= x1 - borderInsetX;
        if (onBorderX || onBorderY) {
          borderBins[bin]++;
          borderTotal++;
        }
      }
    }

    if (totalSampled == 0) return null;

    // Suppress dominant uniform battle background detected along crop border
    if (borderTotal >= 8) {
      int dominantBgBin = -1;
      int dominantBgCount = 0;
      for (int i = 0; i < 16; i++) {
        if (borderBins[i] > dominantBgCount) {
          dominantBgCount = borderBins[i];
          dominantBgBin = i;
        }
      }
      if (dominantBgBin >= 0 &&
          dominantBgCount / borderTotal >= 0.45 &&
          rawBins[dominantBgBin] < totalSampled * 0.90) {
        final removed = rawBins[dominantBgBin];
        rawBins[dominantBgBin] = 0.0;
        totalSampled -= removed.round();
      }
    }

    if (totalSampled <= 0) return null;
    for (int i = 0; i < 16; i++) {
      rawBins[i] /= totalSampled;
    }
    return rawBins;
  }

  static int _classifyPixelBin(double r, double g, double b) {
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;
    final val = maxC;
    final sat = maxC > 0 ? delta / maxC : 0.0;

    if (sat >= 0.22 && val >= 0.18 && val <= 0.96 && delta > 0.001) {
      double hue;
      if (maxC == r) {
        hue = 60.0 * (((g - b) / delta) % 6.0);
      } else if (maxC == g) {
        hue = 60.0 * (((b - r) / delta) + 2.0);
      } else {
        hue = 60.0 * (((r - g) / delta) + 4.0);
      }
      if (hue < 0) hue += 360.0;
      return ((hue / 30.0).floor()).clamp(0, 11);
    }
    return 12 + (val * 4.0).floor().clamp(0, 3);
  }
}
