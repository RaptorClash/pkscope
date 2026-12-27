import 'dart:ui';

import '../scanner_core/media/frame_band_cropper.dart';
import '../scanner_core/models/scanner_settings.dart';
import 'desktop_capture_driver.dart';
import 'desktop_ocr_driver.dart';
import 'frame_pixel_utils.dart';
import 'screen_region.dart';
import 'window_detector.dart';
import 'windows_desktop_bridge.dart';

typedef NativeRequestBuilder = NativeCaptureAnalyzeRequest? Function({
  required DesktopWindowInfo window,
  required Rect? cropRegion,
  required ScreenRegion? screenRegion,
  required String slotKey,
  required bool forceOcr,
  required bool computeColorHistogram,
  required bool includeThumbnail,
  bool multiBandFallback,
  bool skipOcr,
});

/// Handles Zone B (Live-Fokus opponent HUD) and extra focus-box (`B2`, `B3`, ...)
/// capture, per-box fingerprint deduplication, and multi-band OCR escalation.
class ZoneBFocusPoller {
  final DesktopCaptureDriver captureDriver;
  final DesktopOcrDriver ocrDriver;
  final DesktopPlatformBridge? nativeBridge;
  final NativeRequestBuilder buildNativeRequest;
  final bool Function() shouldRequestThumbnail;
  final bool Function(bool requireRunning) shouldAbortScan;
  final bool Function() isDisposed;
  final void Function(Map<String, String> previews) onPreviewsUpdated;
  final void Function(Map<String, CapturedFrame> frames) onFramesUpdated;
  final void Function(LiveOcrScanStatus status) onStatusUpdated;
  final LiveOcrScanStatus Function() getCurrentStatus;
  final void Function(String text) onTextEmitted;

  static final RegExp _focusCandidateWordRegex = RegExp(
    r'(?:^|[\s♂♀✨])[A-Za-zÀ-ÿ]{5,}(?=$|[\s♂♀✨])',
  );
  static final RegExp _focusCandidateCjkRegex = RegExp(
    r'[\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]{2,}',
  );

  int? _lastZoneBFingerprint;
  final Map<int, int> _lastExtraZoneBFingerprints = {};
  final Map<String, List<String>> _cachedFocusLinesByBox = {};
  final Map<String, CapturedFrame> _latestFocusFramesByBox = {};
  int _focusScanCounter = 0;

  ZoneBFocusPoller({
    required this.captureDriver,
    required this.ocrDriver,
    this.nativeBridge,
    required this.buildNativeRequest,
    required this.shouldRequestThumbnail,
    required this.shouldAbortScan,
    required this.isDisposed,
    required this.onPreviewsUpdated,
    required this.onFramesUpdated,
    required this.onStatusUpdated,
    required this.getCurrentStatus,
    required this.onTextEmitted,
  });

  /// Clears all Zone B and extra focus-box fingerprint caches.
  void resetFingerprints() {
    _lastZoneBFingerprint = null;
    _lastExtraZoneBFingerprints.clear();
  }

  /// Clears only the primary `B1` fingerprint cache (e.g. when moving window).
  void clearPrimaryFingerprint() {
    _lastZoneBFingerprint = null;
  }

  /// Resets state after changing [LiveFocusPreset].
  void onPresetChanged(LiveFocusPreset preset) {
    _lastZoneBFingerprint = null;
    _lastExtraZoneBFingerprints.clear();
    _cachedFocusLinesByBox.clear();
    if (preset == LiveFocusPreset.disabled) {
      _latestFocusFramesByBox.remove('B1');
      onFramesUpdated(
        Map<String, CapturedFrame>.unmodifiable(_latestFocusFramesByBox),
      );
      onPreviewsUpdated(const <String, String>{});
      onStatusUpdated(const LiveOcrScanStatus());
    }
  }

  /// Resets state after changing the custom `B1` screen region.
  void onPrimaryScreenRegionChanged({
    required bool hasRegion,
    required bool isDisabled,
  }) {
    _lastZoneBFingerprint = null;
    _cachedFocusLinesByBox.remove('B1');
    if (!hasRegion) {
      _latestFocusFramesByBox.remove('B1');
      onFramesUpdated(
        Map<String, CapturedFrame>.unmodifiable(_latestFocusFramesByBox),
      );
      if (isDisabled) {
        onStatusUpdated(const LiveOcrScanStatus());
      }
    }
  }

  /// Clears extra focus-box (`B2+`) caches while preserving primary `B1`.
  void onExtraRegionsChanged() {
    _lastExtraZoneBFingerprints.clear();
    _cachedFocusLinesByBox.removeWhere((k, _) => k != 'B1');
    _latestFocusFramesByBox.removeWhere((k, _) => k != 'B1');
    onFramesUpdated(
      Map<String, CapturedFrame>.unmodifiable(_latestFocusFramesByBox),
    );
  }

  /// Runs OCR on [focusFrame], escalating through horizontal bands, dimmed HUD
  /// extraction, and luminance inversion when too few candidate lines are found.
  Future<List<String>> recognizeFocusFrameWithMultiBand(
    CapturedFrame focusFrame,
  ) async {
    Future<List<String>> runOcr(CapturedFrame f) async {
      final raw = ocrDriver is WindowsDesktopOcrDriver
          ? (await (ocrDriver as WindowsDesktopOcrDriver)
                  .recognizeTextDetailed(f))
              .lines
          : await ocrDriver.recognizeText(f);
      return raw.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    }

    final merged = <String>[];
    final mergedCounts = <String, int>{};
    void addLines(List<String> lines) {
      final passCounts = <String, int>{};
      for (final l in lines) {
        final key = l.toLowerCase();
        final nextCount = (passCounts[key] ?? 0) + 1;
        passCounts[key] = nextCount;
        if (nextCount > (mergedCounts[key] ?? 0)) {
          mergedCounts[key] = nextCount;
          merged.add(l);
        }
      }
    }

    bool isCandidateLine(String line) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) return false;
      return _focusCandidateCjkRegex.hasMatch(trimmed) ||
          _focusCandidateWordRegex.hasMatch(trimmed);
    }

    addLines(await runOcr(focusFrame));

    final candidateCount = merged.where(isCandidateLine).length;
    if (candidateCount < 2 && focusFrame.pixelFormat == 'bgra8888') {
      final bands = await FrameBandCropper.splitZoneBBandsAsync(focusFrame);
      for (final band in bands) {
        addLines(await runOcr(band));
      }
    }

    if (merged.where(isCandidateLine).length < 3 &&
        focusFrame.pixelFormat == 'bgra8888') {
      final dimmed =
          await FrameBandCropper.extractDimmedHudBgraAsync(focusFrame);
      if (dimmed != null) {
        addLines(await runOcr(dimmed));
        if (merged.where(isCandidateLine).length < 3) {
          final thirds =
              await FrameBandCropper.splitZoneBHorizontalThirdsAsync(dimmed);
          for (final band in thirds) {
            addLines(await runOcr(band));
          }
        }
      }
    }

    if (merged.where(isCandidateLine).isEmpty &&
        focusFrame.pixelFormat == 'bgra8888') {
      final inverted =
          await FrameBandCropper.invertLuminanceBgraAsync(focusFrame);
      if (inverted != null) {
        addLines(await runOcr(inverted));
        if (merged.where(isCandidateLine).length < 2) {
          final invertedBands =
              await FrameBandCropper.splitZoneBBandsAsync(inverted);
          for (final band in invertedBands) {
            addLines(await runOcr(band));
          }
        }
      }
    }

    return merged;
  }

  /// Polls primary Zone B (`B1`) and all configured extra focus boxes (`B2+`).
  Future<({bool anyCaptured, bool selfWindowOverlaps})> poll({
    required DesktopWindowInfo primaryWindow,
    required LiveFocusPreset liveFocusPreset,
    required ScreenRegion? liveFocusScreenRegion,
    required List<ScreenRegion> extraFocusRegions,
    bool forceOcr = false,
    bool requireRunning = false,
  }) async {
    if (shouldAbortScan(requireRunning) ||
        (liveFocusPreset == LiveFocusPreset.disabled &&
            extraFocusRegions.isEmpty)) {
      return (anyCaptured: false, selfWindowOverlaps: false);
    }

    bool anyCaptured = false;
    bool selfOverlaps = false;
    try {
      bool anyBoxChanged = false;
      bool anyThumbUpdated = false;
      CapturedFrame? primaryLatestFrame;
      final requestThumb = shouldRequestThumbnail();

      if (liveFocusPreset != LiveFocusPreset.disabled) {
        final ScreenRegion? b1Region =
            liveFocusPreset == LiveFocusPreset.customRegion
                ? liveFocusScreenRegion
                : null;
        final Rect? b1Crop = liveFocusPreset == LiveFocusPreset.customRegion
            ? null
            : WindowDetector().calculateEnemyHudCropRegion(
                liveFocusPreset,
                windowWidth: primaryWindow.width,
                windowHeight: primaryWindow.height,
              );
        final b1Window = liveFocusPreset == LiveFocusPreset.customRegion
            ? DesktopWindowInfo.primaryScreen()
            : primaryWindow;

        final nativeB1Req = (nativeBridge != null &&
                (b1Region != null || b1Crop != null))
            ? buildNativeRequest(
                window: b1Window,
                cropRegion: b1Crop,
                screenRegion: b1Region,
                slotKey: 'zoneB_1',
                forceOcr: forceOcr,
                computeColorHistogram: false,
                includeThumbnail: requestThumb,
                multiBandFallback: true,
              )
            : null;
        final nativeB1Res = nativeB1Req != null
            ? await nativeBridge!.captureAndAnalyze(nativeB1Req)
            : null;
        if (shouldAbortScan(requireRunning)) {
          return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
        }

        if (nativeB1Res != null) {
          if (nativeB1Res.selfWindowOverlaps) selfOverlaps = true;
          if (nativeB1Res.captured) {
            anyCaptured = true;
            if (nativeB1Res.thumbnailFrame != null) {
              primaryLatestFrame = nativeB1Res.thumbnailFrame;
              _latestFocusFramesByBox['B1'] = nativeB1Res.thumbnailFrame!;
              anyThumbUpdated = true;
            }
            if (!nativeB1Res.ocrSkipped) {
              anyBoxChanged = true;
              _cachedFocusLinesByBox['B1'] = nativeB1Res.lines;
            }
          }
        } else {
          CapturedFrame? focusFrame;
          if (b1Region != null) {
            focusFrame = await captureDriver.captureWindow(
              window: DesktopWindowInfo.primaryScreen(),
              cropRegion: null,
              screenRegion: b1Region,
            );
          } else if (b1Crop != null) {
            focusFrame = await captureDriver.captureWindow(
              window: primaryWindow,
              cropRegion: b1Crop,
              screenRegion: null,
            );
          }
          if (shouldAbortScan(requireRunning)) {
            return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
          }

          if (focusFrame != null) {
            primaryLatestFrame = focusFrame;
            _latestFocusFramesByBox['B1'] = focusFrame;
            anyThumbUpdated = true;
            final fp = computeFrameFingerprint(focusFrame);
            if (_lastZoneBFingerprint != fp) {
              _lastZoneBFingerprint = fp;
              anyBoxChanged = true;
              final valid = await recognizeFocusFrameWithMultiBand(focusFrame);
              if (shouldAbortScan(requireRunning)) {
                return (
                  anyCaptured: anyCaptured,
                  selfWindowOverlaps: selfOverlaps,
                );
              }
              _cachedFocusLinesByBox['B1'] = valid;
            }
          }
        }
      }

      for (int i = 0; i < extraFocusRegions.length; i++) {
        final extraRegion = extraFocusRegions[i];
        final boxKey = 'B${i + 2}';
        final nativeExtraReq = nativeBridge != null
            ? buildNativeRequest(
                window: DesktopWindowInfo.primaryScreen(),
                cropRegion: null,
                screenRegion: extraRegion,
                slotKey: 'zoneB_${i + 2}',
                forceOcr: forceOcr,
                computeColorHistogram: false,
                includeThumbnail: requestThumb,
                multiBandFallback: true,
              )
            : null;
        final nativeExtraRes = nativeExtraReq != null
            ? await nativeBridge!.captureAndAnalyze(nativeExtraReq)
            : null;
        if (shouldAbortScan(requireRunning)) {
          return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
        }

        if (nativeExtraRes != null) {
          if (nativeExtraRes.selfWindowOverlaps) selfOverlaps = true;
          if (!nativeExtraRes.captured) continue;
          anyCaptured = true;
          if (nativeExtraRes.thumbnailFrame != null) {
            _latestFocusFramesByBox[boxKey] = nativeExtraRes.thumbnailFrame!;
            anyThumbUpdated = true;
          }
          if (!nativeExtraRes.ocrSkipped) {
            anyBoxChanged = true;
            _cachedFocusLinesByBox[boxKey] = nativeExtraRes.lines;
          }
        } else {
          final extraFrame = await captureDriver.captureWindow(
            window: DesktopWindowInfo.primaryScreen(),
            cropRegion: null,
            screenRegion: extraRegion,
          );
          if (shouldAbortScan(requireRunning)) {
            return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
          }
          if (extraFrame == null) continue;
          _latestFocusFramesByBox[boxKey] = extraFrame;
          anyThumbUpdated = true;
          final fp = computeFrameFingerprint(extraFrame);
          if (_lastExtraZoneBFingerprints[i] != fp) {
            _lastExtraZoneBFingerprints[i] = fp;
            anyBoxChanged = true;
            final valid = await recognizeFocusFrameWithMultiBand(extraFrame);
            if (shouldAbortScan(requireRunning)) {
              return (
                anyCaptured: anyCaptured,
                selfWindowOverlaps: selfOverlaps,
              );
            }
            _cachedFocusLinesByBox[boxKey] = valid;
          }
        }
      }

      if (isDisposed()) {
        return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
      }

      final orderedKeys = [
        if (liveFocusPreset != LiveFocusPreset.disabled) 'B1',
        for (int i = 0; i < extraFocusRegions.length; i++) 'B${i + 2}',
      ];

      if (!anyBoxChanged) {
        if (anyThumbUpdated) {
          onFramesUpdated(
            Map<String, CapturedFrame>.unmodifiable(_latestFocusFramesByBox),
          );
          if (primaryLatestFrame != null) {
            final prev = getCurrentStatus();
            onStatusUpdated(
              LiveOcrScanStatus(
                scanCount: prev.scanCount,
                lastScanAt: prev.lastScanAt,
                recognizedLines: prev.recognizedLines,
                latestFrame: primaryLatestFrame,
              ),
            );
          }
        }
        if (anyCaptured) {
          final cachedLines = <String>[];
          for (final key in orderedKeys) {
            cachedLines.addAll(
              _cachedFocusLinesByBox[key] ?? const <String>[],
            );
          }
          onTextEmitted(cachedLines.isEmpty ? '' : cachedLines.join('\n'));
        }
        return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
      }

      final combinedLines = <String>[];
      final previewsMap = <String, String>{};

      for (final key in orderedKeys) {
        final boxLines = _cachedFocusLinesByBox[key] ?? const [];
        previewsMap[key] = boxLines.join(' · ');
        combinedLines.addAll(boxLines);
      }

      onPreviewsUpdated(Map<String, String>.unmodifiable(previewsMap));
      onFramesUpdated(
        Map<String, CapturedFrame>.unmodifiable(_latestFocusFramesByBox),
      );
      _focusScanCounter++;
      onStatusUpdated(
        LiveOcrScanStatus(
          scanCount: _focusScanCounter,
          lastScanAt: DateTime.now(),
          recognizedLines: combinedLines,
          latestFrame: primaryLatestFrame ?? getCurrentStatus().latestFrame,
        ),
      );

      onTextEmitted(combinedLines.isEmpty ? '' : combinedLines.join('\n'));
    } catch (_) {
      // Non-fatal: Zone B HUD polling must not interrupt Zone A catch detection
    }
    return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
  }
}
