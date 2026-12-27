import 'dart:ui';

import '../scanner_core/media/frame_transition_detector.dart';
import '../scanner_core/models/scanner_settings.dart';
import '../scanner_core/source/scanner_source.dart';
import 'desktop_capture_driver.dart';
import 'desktop_ocr_driver.dart';
import 'frame_pixel_utils.dart';
import 'screen_region.dart';
import 'window_detector.dart';
import 'windows_desktop_bridge.dart';
import 'zone_b_focus_poller.dart';

/// Polls numbered Multi-Instance Shiny-Hunting slots with independent per-slot
/// scan/focus pixel-diff caches, native-bridge acceleration, and fallback OCR.
class MultiInstanceSlotPoller {
  final DesktopCaptureDriver captureDriver;
  final DesktopOcrDriver ocrDriver;
  final DesktopPlatformBridge? nativeBridge;
  final FrameTransitionDetector transitionDetector;
  final NativeRequestBuilder buildNativeRequest;
  final bool Function(bool requireRunning) shouldAbortScan;
  final bool Function() isDisposed;
  final bool Function() hasVisualFrameListener;
  final void Function(FrameTransitionEvent event) onTransition;
  final void Function(SlotVisualFrame frame) onVisualFrame;
  final void Function(MultiInstanceTextEmission emission) onTextEmission;

  final Map<int, int> _lastSlotScanFingerprints = {};
  final Map<int, int> _lastSlotFocusFingerprints = {};

  MultiInstanceSlotPoller({
    required this.captureDriver,
    required this.ocrDriver,
    this.nativeBridge,
    required this.transitionDetector,
    required this.buildNativeRequest,
    required this.shouldAbortScan,
    required this.isDisposed,
    required this.hasVisualFrameListener,
    required this.onTransition,
    required this.onVisualFrame,
    required this.onTextEmission,
  });

  /// Clears all per-slot scan and focus frame fingerprint caches.
  void resetCaches() {
    _lastSlotScanFingerprints.clear();
    _lastSlotFocusFingerprints.clear();
  }

  /// Resolves the bound [DesktopWindowInfo] for [slot] by matching `hwnd`,
  /// then `id`, then `title`.
  static DesktopWindowInfo? resolveBoundWindow(
    MultiInstanceSlot slot, {
    required List<DesktopWindowInfo> knownWindows,
    DesktopWindowInfo? selectedWindow,
  }) {
    if (!slot.isWindowBound) return null;
    final candidates = [
      ...knownWindows,
      ?selectedWindow,
    ];
    if (slot.windowHwnd != null && slot.windowHwnd != 0) {
      for (final w in candidates) {
        if (w.hwnd == slot.windowHwnd) return w;
      }
    }
    if (slot.windowId != null && slot.windowId != 0) {
      for (final w in candidates) {
        if (w.id == slot.windowId) return w;
      }
    }
    if (slot.windowTitle != null && slot.windowTitle!.isNotEmpty) {
      for (final w in candidates) {
        if (w.title == slot.windowTitle) return w;
      }
    }
    return null;
  }

  /// Runs transition/visual emission and fingerprint-deduplicated OCR for a
  /// single slot zone frame.
  Future<void> emitSlotZoneOcr({
    required MultiInstanceSlot slot,
    required CapturedFrame? frame,
    required Map<int, int> fingerprintCache,
    required bool encounterOnly,
  }) async {
    if (frame == null || isDisposed()) return;

    if (!encounterOnly) {
      final transition = transitionDetector.analyzeFrame(frame, slotId: slot.id);
      if (transition != null) {
        onTransition(transition);
      }
      if (hasVisualFrameListener()) {
        onVisualFrame(SlotVisualFrame(slotId: slot.id, frame: frame));
      }
    }

    final fp = computeFrameFingerprint(frame);
    if (fingerprintCache[slot.id] == fp) return;
    fingerprintCache[slot.id] = fp;

    final List<String> lines = ocrDriver is WindowsDesktopOcrDriver
        ? (await (ocrDriver as WindowsDesktopOcrDriver)
                .recognizeTextDetailed(frame))
            .lines
        : await ocrDriver.recognizeText(frame);
    if (isDisposed()) return;

    final valid =
        lines.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (valid.isNotEmpty) {
      onTextEmission(
        MultiInstanceTextEmission(
          slotId: slot.id,
          colorHex: slot.colorHex,
          rawText: valid.join('\n'),
          encounterOnly: encounterOnly,
        ),
      );
    }
  }

  /// Polls all enabled multi-instance slots across their scan and focus zones.
  Future<({bool anyCaptured, bool selfWindowOverlaps})> poll({
    required List<MultiInstanceSlot> slots,
    required List<DesktopWindowInfo> knownWindows,
    DesktopWindowInfo? selectedWindow,
    bool forceOcr = false,
    bool requireRunning = false,
  }) async {
    if (shouldAbortScan(requireRunning) || slots.isEmpty) {
      return (anyCaptured: false, selfWindowOverlaps: false);
    }
    final detector = WindowDetector();
    final activeSlots = slots.where((s) => s.enabled).toList();
    if (activeSlots.isEmpty) {
      return (anyCaptured: false, selfWindowOverlaps: false);
    }

    final zoneSpecs = <({
      MultiInstanceSlot slot,
      DesktopWindowInfo targetWindow,
      Rect? cropRegion,
      ScreenRegion? screenRegion,
      Map<int, int> fingerprintCache,
      bool encounterOnly,
    })>[];

    for (final slot in activeSlots) {
      final boundWindow = resolveBoundWindow(
        slot,
        knownWindows: knownWindows,
        selectedWindow: selectedWindow,
      );

      if (slot.hasScan) {
        if (slot.scanRegion != null) {
          zoneSpecs.add((
            slot: slot,
            targetWindow: DesktopWindowInfo.primaryScreen(),
            cropRegion: null,
            screenRegion: slot.scanRegion,
            fingerprintCache: _lastSlotScanFingerprints,
            encounterOnly: false,
          ));
        } else if (boundWindow != null) {
          zoneSpecs.add((
            slot: slot,
            targetWindow: boundWindow,
            cropRegion: detector.calculateScanRegion(
              slot.scanPreset,
              windowWidth: boundWindow.width,
              windowHeight: boundWindow.height,
            ),
            screenRegion: null,
            fingerprintCache: _lastSlotScanFingerprints,
            encounterOnly: false,
          ));
        }
      }

      if (slot.hasFocus) {
        if (slot.focusPreset == LiveFocusPreset.customRegion &&
            slot.focusRegion != null) {
          zoneSpecs.add((
            slot: slot,
            targetWindow: DesktopWindowInfo.primaryScreen(),
            cropRegion: null,
            screenRegion: slot.focusRegion,
            fingerprintCache: _lastSlotFocusFingerprints,
            encounterOnly: true,
          ));
        } else if (slot.focusPreset != LiveFocusPreset.disabled &&
            slot.focusPreset != LiveFocusPreset.customRegion &&
            boundWindow != null) {
          final focusCrop = detector.calculateEnemyHudCropRegion(
            slot.focusPreset,
            windowWidth: boundWindow.width,
            windowHeight: boundWindow.height,
          );
          if (focusCrop != null) {
            zoneSpecs.add((
              slot: slot,
              targetWindow: boundWindow,
              cropRegion: focusCrop,
              screenRegion: null,
              fingerprintCache: _lastSlotFocusFingerprints,
              encounterOnly: true,
            ));
          }
        }
      }
    }

    if (zoneSpecs.isEmpty) {
      return (anyCaptured: false, selfWindowOverlaps: false);
    }

    bool anyCaptured = false;
    bool selfOverlaps = false;

    if (nativeBridge != null) {
      final wantHist = hasVisualFrameListener();
      final nativeSpecs = <({
        MultiInstanceSlot slot,
        bool encounterOnly,
        NativeCaptureAnalyzeRequest req,
      })>[];
      final fallbackSpecs = <({
        MultiInstanceSlot slot,
        DesktopWindowInfo targetWindow,
        Rect? cropRegion,
        ScreenRegion? screenRegion,
        Map<int, int> fingerprintCache,
        bool encounterOnly,
      })>[];

      for (final spec in zoneSpecs) {
        final req = buildNativeRequest(
          window: spec.targetWindow,
          cropRegion: spec.cropRegion,
          screenRegion: spec.screenRegion,
          slotKey:
              'multi_${spec.slot.id}_${spec.encounterOnly ? 'focus' : 'scan'}',
          forceOcr: forceOcr,
          computeColorHistogram: !spec.encounterOnly && wantHist,
          includeThumbnail: false,
        );
        if (req == null) {
          if (!spec.targetWindow.isMinimized) {
            fallbackSpecs.add(spec);
          }
          continue;
        }
        nativeSpecs.add((
          slot: spec.slot,
          encounterOnly: spec.encounterOnly,
          req: req,
        ));
      }

      bool handledAny = false;
      if (nativeSpecs.isNotEmpty) {
        final results = await Future.wait([
          for (final item in nativeSpecs)
            nativeBridge!.captureAndAnalyze(item.req).catchError((_) => null),
        ]);
        if (shouldAbortScan(requireRunning)) {
          return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
        }

        for (int i = 0; i < nativeSpecs.length; i++) {
          final res = results[i];
          if (res == null) continue;
          handledAny = true;
          if (res.selfWindowOverlaps) selfOverlaps = true;
          final item = nativeSpecs[i];
          if (!res.captured) continue;
          anyCaptured = true;

          if (!item.encounterOnly) {
            if (res.avgLuma != null && res.stdDev != null) {
              final transition = transitionDetector.analyzeLuminance(
                avgLuma: res.avgLuma!,
                stdDev: res.stdDev!,
                slotId: item.slot.id,
              );
              if (transition != null) {
                onTransition(transition);
              }
            }
            if (res.colorHistogram != null && hasVisualFrameListener()) {
              onVisualFrame(
                SlotVisualFrame(
                  slotId: item.slot.id,
                  precomputedHistogram: res.colorHistogram,
                ),
              );
            }
          }

          if (!res.ocrSkipped) {
            final valid = res.lines
                .map((l) => l.trim())
                .where((l) => l.isNotEmpty)
                .toList();
            if (valid.isNotEmpty) {
              onTextEmission(
                MultiInstanceTextEmission(
                  slotId: item.slot.id,
                  colorHex: item.slot.colorHex,
                  rawText: valid.join('\n'),
                  encounterOnly: item.encounterOnly,
                ),
              );
            }
          }
        }
        if (handledAny && fallbackSpecs.isEmpty) {
          return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
        }
      }
      if (fallbackSpecs.isEmpty && nativeSpecs.isEmpty) {
        return (anyCaptured: false, selfWindowOverlaps: false);
      }

      final remainingSpecs = handledAny ? fallbackSpecs : zoneSpecs;
      final capturedFrames = await Future.wait([
        for (final spec in remainingSpecs)
          captureDriver
              .captureWindow(
                window: spec.targetWindow,
                cropRegion: spec.cropRegion,
                screenRegion: spec.screenRegion,
              )
              .catchError((_) => null),
      ]);
      if (shouldAbortScan(requireRunning)) {
        return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
      }

      for (int i = 0; i < remainingSpecs.length; i++) {
        if (shouldAbortScan(requireRunning)) break;
        final spec = remainingSpecs[i];
        try {
          await emitSlotZoneOcr(
            slot: spec.slot,
            frame: capturedFrames[i],
            fingerprintCache: spec.fingerprintCache,
            encounterOnly: spec.encounterOnly,
          );
          if (capturedFrames[i] != null) {
            anyCaptured = true;
          }
        } catch (_) {
          // Isolate per-slot errors so other Shiny-Hunting instances keep scanning
        }
      }
      return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
    }

    final capturedFrames = await Future.wait([
      for (final spec in zoneSpecs)
        captureDriver
            .captureWindow(
              window: spec.targetWindow,
              cropRegion: spec.cropRegion,
              screenRegion: spec.screenRegion,
            )
            .catchError((_) => null),
    ]);
    if (shouldAbortScan(requireRunning)) {
      return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
    }

    for (int i = 0; i < zoneSpecs.length; i++) {
      if (shouldAbortScan(requireRunning)) break;
      final spec = zoneSpecs[i];
      try {
        await emitSlotZoneOcr(
          slot: spec.slot,
          frame: capturedFrames[i],
          fingerprintCache: spec.fingerprintCache,
          encounterOnly: spec.encounterOnly,
        );
      } catch (_) {
        // Isolate per-slot errors so other Shiny-Hunting instances keep scanning
      }
    }
    return (anyCaptured: anyCaptured, selfWindowOverlaps: selfOverlaps);
  }
}
