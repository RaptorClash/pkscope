import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import '../scanner_core/media/frame_transition_detector.dart';
import '../scanner_core/models/scanner_settings.dart';
import '../scanner_core/source/scanner_source.dart';
import 'desktop_capture_driver.dart';
import 'desktop_ocr_driver.dart';
import 'frame_pixel_utils.dart';
import 'multi_instance_slot_poller.dart';
import 'screen_region.dart';
import 'window_detector.dart';
import 'windows_desktop_bridge.dart';
import 'zone_b_focus_poller.dart';

export 'frame_pixel_utils.dart';
export 'multi_instance_slot_poller.dart';
export 'zone_b_focus_poller.dart';

/// Temporary diagnostic log entry for investigating OCR & capture behavior.
class OcrScanLogEntry {
  final int scanNumber;
  final DateTime timestamp;
  final String sourceMode;
  final String targetDescription;
  final int frameWidth;
  final int frameHeight;
  final String pixelFormat;
  final String captureMethod;
  final String frameBrightnessSummary;
  final int captureDurationMs;
  final int ocrDurationMs;
  final String requestedLanguage;
  final String resolvedLanguage;
  final bool usedFallbackLanguage;
  final List<String> availableLanguages;
  final List<String> rawLines;
  final bool ocrSucceeded;
  final String? errorHint;
  final String preprocessProfile;

  const OcrScanLogEntry({
    required this.scanNumber,
    required this.timestamp,
    required this.sourceMode,
    required this.targetDescription,
    required this.frameWidth,
    required this.frameHeight,
    required this.pixelFormat,
    required this.captureMethod,
    required this.frameBrightnessSummary,
    required this.captureDurationMs,
    required this.ocrDurationMs,
    required this.requestedLanguage,
    required this.resolvedLanguage,
    required this.usedFallbackLanguage,
    required this.availableLanguages,
    required this.rawLines,
    this.ocrSucceeded = true,
    this.errorHint,
    this.preprocessProfile = 'standard',
  });

  /// Formats this scan entry into a compact multi-line block for clipboard sharing.
  String toFormattedText({List<String>? parserNotes}) {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    final avail = availableLanguages.isEmpty
        ? 'unknown'
        : availableLanguages.join(', ');
    final linesRepr = rawLines.isEmpty
        ? '<NONE>'
        : rawLines.map((l) => '"$l"').join(' | ');
    final buf = StringBuffer()
      ..writeln(
        '[$hh:$mm:$ss.$ms] #$scanNumber | mode=$sourceMode ($targetDescription) | '
        'profile=$preprocessProfile | capMethod=$captureMethod | '
        'frame=${frameWidth}x$frameHeight $pixelFormat | '
        '$frameBrightnessSummary | cap=${captureDurationMs}ms ocr=${ocrDurationMs}ms',
      )
      ..writeln(
        '  lang: req=${requestedLanguage.isEmpty ? "auto" : requestedLanguage} -> '
        'res=${resolvedLanguage.isEmpty ? "auto" : resolvedLanguage} '
        '(fallback=$usedFallbackLanguage, ok=$ocrSucceeded, avail=[$avail])'
        '${errorHint != null && errorHint!.isNotEmpty ? " err=$errorHint" : ""}',
      )
      ..write('  rawLines (${rawLines.length}): $linesRepr');
    if (parserNotes != null && parserNotes.isNotEmpty) {
      buf.write('\n  parser: ${parserNotes.join(' | ')}');
    }
    return buf.toString();
  }
}

/// Periodic window capture source that grabs frames from a chosen desktop window,
/// crops the dialogue/textbox area (Zone A) plus an optional opponent HUD (Zone B)
/// and Multi-Instance slots, runs local OCR only on changed frames, and feeds streams.
class DesktopWindowSource
    implements
        DualZoneScannerSource,
        RouteZoneScannerSource,
        MultiInstanceScannerSource,
        FrameTransitionScannerSource,
        VisualFrameScannerSource {
  final DesktopCaptureDriver captureDriver;
  final DesktopOcrDriver ocrDriver;
  final DesktopPlatformBridge? nativeBridge;
  final Duration Function()? elapsedClock;
  Duration _pollInterval;

  DesktopWindowInfo? _selectedWindow;
  Rect? _cropRegion;
  ScreenRegion? _screenRegion;
  LiveFocusPreset _liveFocusPreset = LiveFocusPreset.disabled;
  ScreenRegion? _liveFocusScreenRegion;
  RouteZonePreset _routeZonePreset = RouteZonePreset.disabled;
  ScreenRegion? _routeScreenRegion;
  int? _lastZoneCFingerprint;
  List<ScreenRegion> _extraFocusRegions = const [];
  CapturedFrame? _latestSnippetFrame;
  String? _ocrLanguageTag;
  OcrPreprocessProfile _preprocessProfile = OcrPreprocessProfile.standard;
  Timer? _pollTimer;
  bool _running = false;
  bool _scanInFlight = false;
  bool _disposed = false;

  // Native fast-path preview throttling & self-window masking state
  final Stopwatch _previewClock = Stopwatch()..start();
  bool _previewEnabled = true;
  int _previewMaxWidth = 320;
  Duration? _lastThumbnailRequestedAt;
  Duration? _lastFocusThumbnailRequestedAt;
  bool _maskSelfWindow = false;
  bool _forceNextNativeOcr = false;
  int _cacheGeneration = 0;

  bool get isDisposed => _disposed;
  bool get maskSelfWindow => _maskSelfWindow;
  bool get previewEnabled => _previewEnabled;
  int get previewMaxWidth => _previewMaxWidth;

  final StreamController<String> _textController =
      StreamController<String>.broadcast();
  final StreamController<String> _focusTextController =
      StreamController<String>.broadcast();
  final StreamController<String> _routeTextController =
      StreamController<String>.broadcast();
  final StreamController<MultiInstanceTextEmission> _multiTextController =
      StreamController<MultiInstanceTextEmission>.broadcast();
  final StreamController<FrameTransitionEvent> _transitionController =
      StreamController<FrameTransitionEvent>.broadcast();
  final StreamController<SlotVisualFrame> _visualFrameController =
      StreamController<SlotVisualFrame>.broadcast();
  final FrameTransitionDetector _transitionDetector;
  final ValueNotifier<LiveOcrScanStatus> liveScanStatusNotifier =
      ValueNotifier(const LiveOcrScanStatus());
  final ValueNotifier<LiveOcrScanStatus> liveFocusStatusNotifier =
      ValueNotifier(const LiveOcrScanStatus());
  final ValueNotifier<Map<String, String>> focusBoxPreviewsNotifier =
      ValueNotifier(const {});
  final ValueNotifier<Map<String, CapturedFrame>> focusBoxFramesNotifier =
      ValueNotifier(const {});
  final ValueNotifier<List<OcrScanLogEntry>> scanLogsNotifier =
      ValueNotifier(const []);
  final ValueNotifier<bool> selfWindowOverlapNotifier = ValueNotifier(false);
  static const int _maxScanLogs = 40;
  int _scanCounter = 0;

  // Frame fingerprint cache for Zone A
  int? _lastZoneAFingerprint;
  List<MultiInstanceSlot> _multiInstanceSlots = const [];
  List<DesktopWindowInfo> _knownWindows = const [];

  late final ZoneBFocusPoller _zoneBPoller;
  late final MultiInstanceSlotPoller _multiSlotPoller;

  DesktopWindowSource({
    required this.captureDriver,
    required this.ocrDriver,
    this.nativeBridge,
    this.elapsedClock,
    Duration? pollInterval,
  })  : _pollInterval = pollInterval ?? const Duration(milliseconds: 400),
        _transitionDetector = FrameTransitionDetector(elapsedClock: elapsedClock) {
    _zoneBPoller = ZoneBFocusPoller(
      captureDriver: captureDriver,
      ocrDriver: ocrDriver,
      nativeBridge: nativeBridge,
      buildNativeRequest: _buildNativeRequest,
      shouldRequestThumbnail: _shouldRequestFocusThumbnail,
      shouldAbortScan: _shouldAbortScan,
      isDisposed: () => _disposed,
      onPreviewsUpdated: (previews) =>
          _setNotifier<Map<String, String>>(focusBoxPreviewsNotifier, previews),
      onFramesUpdated: (frames) =>
          _setNotifier<Map<String, CapturedFrame>>(focusBoxFramesNotifier, frames),
      onStatusUpdated: (status) =>
          _setNotifier<LiveOcrScanStatus>(liveFocusStatusNotifier, status),
      getCurrentStatus: () => liveFocusStatusNotifier.value,
      onTextEmitted: (text) {
        if (!_focusTextController.isClosed) {
          _focusTextController.add(text);
        }
      },
    );

    _multiSlotPoller = MultiInstanceSlotPoller(
      captureDriver: captureDriver,
      ocrDriver: ocrDriver,
      nativeBridge: nativeBridge,
      transitionDetector: _transitionDetector,
      buildNativeRequest: _buildNativeRequest,
      shouldAbortScan: _shouldAbortScan,
      isDisposed: () => _disposed,
      hasVisualFrameListener: () => _visualFrameController.hasListener,
      onTransition: (transition) {
        if (!_transitionController.isClosed) {
          _transitionController.add(transition);
        }
      },
      onVisualFrame: (frame) {
        if (!_visualFrameController.isClosed) {
          _visualFrameController.add(frame);
        }
      },
      onTextEmission: (emission) {
        if (!_multiTextController.isClosed) {
          _multiTextController.add(emission);
        }
      },
    );
  }

  Duration get _nowElapsed => elapsedClock?.call() ?? _previewClock.elapsed;

  /// Controls whether native fast-path transfers downscaled thumbnail PNGs
  /// (disabled = 0-byte image transfer in background / Shiny-Tracker mode).
  void setPreviewPolicy({required bool enabled, int maxWidth = 320}) {
    final clampedWidth = maxWidth.clamp(64, 1920);
    final changed =
        _previewEnabled != enabled || _previewMaxWidth != clampedWidth;
    final upgraded = enabled && (!_previewEnabled || clampedWidth > _previewMaxWidth);
    _previewEnabled = enabled;
    _previewMaxWidth = clampedWidth;
    if (changed && upgraded) {
      _lastThumbnailRequestedAt = null;
      _lastFocusThumbnailRequestedAt = null;
    }
  }

  void _invalidateNativeScanCache() {
    _forceNextNativeOcr = true;
    _cacheGeneration++;
    if (nativeBridge != null) {
      unawaited(nativeBridge!.clearNativeScanCache());
    }
  }

  void _setNotifier<T>(ValueNotifier<T> notifier, T value) {
    if (_disposed) return;
    notifier.value = value;
  }

  void _resetAllFingerprints() {
    _lastZoneAFingerprint = null;
    _lastZoneCFingerprint = null;
    _zoneBPoller.resetFingerprints();
    _multiSlotPoller.resetCaches();
  }

  /// Controls whether PKScope's own window rectangle is masked black during desktop region OCR.
  void setMaskSelfWindow(bool enabled) {
    if (_maskSelfWindow == enabled) return;
    _maskSelfWindow = enabled;
    _resetAllFingerprints();
    _invalidateNativeScanCache();
    if (enabled) {
      _setNotifier(selfWindowOverlapNotifier, false);
    }
  }

  bool _shouldRequestThumbnail({bool force = false}) {
    if (!_previewEnabled) return false;
    final now = _nowElapsed;
    if (force || _lastThumbnailRequestedAt == null) {
      _lastThumbnailRequestedAt = now;
      return true;
    }
    if (now - _lastThumbnailRequestedAt! >= const Duration(milliseconds: 1000)) {
      _lastThumbnailRequestedAt = now;
      return true;
    }
    return false;
  }

  bool _shouldRequestFocusThumbnail({bool force = false}) {
    if (!_previewEnabled) return false;
    final now = _nowElapsed;
    if (force || _lastFocusThumbnailRequestedAt == null) {
      _lastFocusThumbnailRequestedAt = now;
      return true;
    }
    if (now - _lastFocusThumbnailRequestedAt! >=
        const Duration(milliseconds: 1000)) {
      _lastFocusThumbnailRequestedAt = now;
      return true;
    }
    return false;
  }

  NativeCaptureAnalyzeRequest? _buildNativeRequest({
    required DesktopWindowInfo window,
    required Rect? cropRegion,
    required ScreenRegion? screenRegion,
    required String slotKey,
    required bool forceOcr,
    required bool computeColorHistogram,
    required bool includeThumbnail,
    bool multiBandFallback = false,
    bool skipOcr = false,
  }) {
    final String mode;
    int hwnd = 0;
    Rect? effectiveCrop;
    ScreenRegion? effectiveScreen;

    if (screenRegion != null && screenRegion.isAbsoluteScreen) {
      mode = 'region';
      effectiveScreen = screenRegion;
    } else if (window.isDesktopScreen) {
      final targetRect =
          window.bounds ?? Rect.fromLTWH(0, 0, window.width, window.height);
      final absRect = cropRegion != null
          ? Rect.fromLTWH(
              targetRect.left + cropRegion.left,
              targetRect.top + cropRegion.top,
              cropRegion.width,
              cropRegion.height,
            )
          : targetRect;
      mode = 'region';
      effectiveScreen = ScreenRegion.fromRect(absRect, isAbsoluteScreen: true);
    } else if (window.hwnd > 0) {
      mode = 'window';
      hwnd = window.hwnd;
      effectiveCrop = cropRegion;
    } else {
      return null;
    }

    return NativeCaptureAnalyzeRequest(
      mode: mode,
      hwnd: hwnd,
      cropRegion: effectiveCrop,
      screenRegion: effectiveScreen,
      slotKey: slotKey,
      forceOcr: forceOcr,
      languageTag: _ocrLanguageTag,
      preprocessProfile: _preprocessProfile.name,
      maskSelfWindow: _maskSelfWindow,
      computeColorHistogram: computeColorHistogram,
      includeThumbnail: includeThumbnail,
      thumbnailMaxWidth: _previewMaxWidth,
      multiBandFallback: multiBandFallback,
      skipOcr: skipOcr,
    );
  }

  Duration get pollInterval => _pollInterval;

  void setPollInterval(Duration interval) {
    final clampedMs = interval.inMilliseconds.clamp(150, 5000);
    final next = Duration(milliseconds: clampedMs);
    if (_pollInterval == next) return;
    _pollInterval = next;
    if (_running) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(_pollInterval, (_) => _pollOnce());
    }
  }

  @override
  Stream<String> get textStream => _textController.stream;

  @override
  Stream<String> get focusTextStream => _focusTextController.stream;

  @override
  Stream<String> get routeTextStream => _routeTextController.stream;

  @override
  Stream<MultiInstanceTextEmission> get multiInstanceTextStream =>
      _multiTextController.stream;

  @override
  Stream<FrameTransitionEvent> get transitionStream =>
      _transitionController.stream;

  @override
  Stream<SlotVisualFrame> get visualFrameStream =>
      _visualFrameController.stream;

  @override
  void updateTransitionMinDuration(Duration duration) {
    _transitionDetector.setMinTransitionDuration(duration);
  }

  @override
  void updateTransitionThresholds({
    required int blackThreshold,
    required int whiteThreshold,
  }) {
    _transitionDetector.updateThresholds(
      blackThreshold: blackThreshold,
      whiteThreshold: whiteThreshold,
    );
  }

  @override
  void updateSlotTransitionConfigs(Map<int, SlotTransitionConfig> configs) {
    _transitionDetector.setSlotConfigs(configs);
  }

  List<MultiInstanceSlot> get multiInstanceSlots => _multiInstanceSlots;

  @override
  bool get isRunning => _running;

  DesktopWindowInfo? get selectedWindow => _selectedWindow;

  Rect? get cropRegion => _cropRegion;

  ScreenRegion? get screenRegion => _screenRegion;

  LiveFocusPreset get liveFocusPreset => _liveFocusPreset;

  ScreenRegion? get liveFocusScreenRegion => _liveFocusScreenRegion;

  List<ScreenRegion> get extraFocusRegions => _extraFocusRegions;

  Map<String, String> get focusBoxPreviewLines =>
      focusBoxPreviewsNotifier.value;

  CapturedFrame? get latestSnippetFrame => _latestSnippetFrame;

  String? get ocrLanguageTag => _ocrLanguageTag;

  OcrPreprocessProfile get preprocessProfile => _preprocessProfile;

  void setOcrLanguageTag(String? languageTag) {
    _ocrLanguageTag = languageTag;
    _resetAllFingerprints();
    _invalidateNativeScanCache();
    if (ocrDriver is LanguageAwareOcrDriver) {
      (ocrDriver as LanguageAwareOcrDriver).setLanguageTag(languageTag);
    }
  }

  void setPreprocessProfile(OcrPreprocessProfile profile) {
    _preprocessProfile = profile;
    _resetAllFingerprints();
    _invalidateNativeScanCache();
    if (ocrDriver is PreprocessAwareOcrDriver) {
      (ocrDriver as PreprocessAwareOcrDriver).setPreprocessProfile(profile);
    }
  }

  /// Selects the target window to monitor. If cropRegion is not set, defaults
  /// to the lower dialogue region.
  void setSelectedWindow(DesktopWindowInfo? window) {
    _selectedWindow = window;
    _lastZoneAFingerprint = null;
    _lastZoneCFingerprint = null;
    _zoneBPoller.clearPrimaryFingerprint();
    _invalidateNativeScanCache();
    if (window != null && _cropRegion == null) {
      _cropRegion = WindowDetector().calculateDefaultDialogueRegion(
        windowWidth: window.width,
        windowHeight: window.height,
      );
    }
  }

  void setCropRegion(Rect? region) {
    _cropRegion = region;
    _lastZoneAFingerprint = null;
    _invalidateNativeScanCache();
  }

  void setScreenRegion(ScreenRegion? region) {
    _screenRegion = region;
    _lastZoneAFingerprint = null;
    _invalidateNativeScanCache();
    if (region == null) {
      _setNotifier(selfWindowOverlapNotifier, false);
    }
  }

  /// Configures Zone C (Route / Location Banner) preset mode.
  void setRouteZonePreset(RouteZonePreset preset) {
    _routeZonePreset = preset;
    _lastZoneCFingerprint = null;
    if (preset != RouteZonePreset.customRegion) {
      _routeScreenRegion = null;
    }
  }

  /// Configures Zone C with an explicit desktop snipping region (`customRegion`).
  void setRouteScreenRegion(ScreenRegion? region) {
    _routeScreenRegion = region;
    _lastZoneCFingerprint = null;
    if (region != null) {
      _routeZonePreset = RouteZonePreset.customRegion;
    } else if (_routeZonePreset == RouteZonePreset.customRegion) {
      _routeZonePreset = RouteZonePreset.disabled;
    }
  }

  /// Active Zone C preset.
  RouteZonePreset get routeZonePreset => _routeZonePreset;

  /// Active custom Zone C desktop screen region, if any.
  ScreenRegion? get routeScreenRegion => _routeScreenRegion;

  /// Computes a normalized window-relative crop rectangle for a [RouteZonePreset].
  static Rect? calculateRouteCropRegion(
    RouteZonePreset preset, {
    required double windowWidth,
    required double windowHeight,
  }) {
    if (windowWidth <= 0 || windowHeight <= 0) return null;
    final w = windowWidth;
    final h = windowHeight;
    return switch (preset) {
      RouteZonePreset.disabled || RouteZonePreset.customRegion => null,
      RouteZonePreset.topLeft => Rect.fromLTWH(0.0, 0.0, w * 0.45, h * 0.16),
      RouteZonePreset.topCenter =>
        Rect.fromLTWH(w * 0.20, 0.0, w * 0.60, h * 0.16),
      RouteZonePreset.topBanner => Rect.fromLTWH(0.0, 0.0, w, h * 0.18),
    };
  }

  /// Configures Zone B (Live-Focus / Opponent HUD) preset mode.
  void setLiveFocusPreset(LiveFocusPreset preset) {
    _liveFocusPreset = preset;
    _invalidateNativeScanCache();
    if (preset != LiveFocusPreset.customRegion) {
      _liveFocusScreenRegion = null;
    }
    _zoneBPoller.onPresetChanged(preset);
  }

  /// Configures Zone B with an explicit desktop snipping region (`customRegion`).
  void setLiveFocusScreenRegion(ScreenRegion? region) {
    _liveFocusScreenRegion = region;
    _invalidateNativeScanCache();
    if (region != null) {
      _liveFocusPreset = LiveFocusPreset.customRegion;
    } else if (_liveFocusPreset == LiveFocusPreset.customRegion) {
      _liveFocusPreset = LiveFocusPreset.disabled;
    }
    _zoneBPoller.onPrimaryScreenRegionChanged(
      hasRegion: region != null,
      isDisabled: _liveFocusPreset == LiveFocusPreset.disabled,
    );
  }

  /// Configures optional additional Zone B focus boxes (`B2`, `B3`, ...).
  void setExtraFocusRegions(List<ScreenRegion> regions) {
    _extraFocusRegions = List.unmodifiable(regions);
    _zoneBPoller.onExtraRegionsChanged();
    _invalidateNativeScanCache();
  }

  /// Updates known desktop windows so window-bound multi-instance slots can resolve targets.
  void updateKnownWindows(List<DesktopWindowInfo> windows) {
    _knownWindows = List.unmodifiable(windows);
  }

  /// Updates numbered Multi-Instance Shiny-Hunting slots cleanly.
  void setMultiInstanceSlots(List<MultiInstanceSlot> slots) {
    _multiInstanceSlots = List.unmodifiable(slots);
    _multiSlotPoller.resetCaches();
    _invalidateNativeScanCache();
  }

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) => _pollOnce());
  }

  @override
  Future<void> stop() async {
    _running = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Feeds an external screenshot or snippet (e.g. from Windows Snipping Tool
  /// or clipboard) directly into OCR and emits any detected text lines.
  Future<List<String>> processSnippet(CapturedFrame frame) async {
    _latestSnippetFrame = frame;
    try {
      final recognizedLines = await ocrDriver.recognizeText(frame);
      if (_disposed) return const [];
      final validLines = recognizedLines
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      if (!_textController.isClosed) {
        for (final line in validLines) {
          _textController.add(line);
        }
        if (validLines.length > 1) {
          _textController.add(validLines.join('\n'));
        }
      }
      return validLines;
    } catch (_) {
      return const [];
    }
  }

  /// Captures a visual preview frame without running OCR or incrementing scan counters.
  Future<CapturedFrame?> capturePreviewOnly() async {
    if (_disposed) return null;
    final window = _selectedWindow ??
        (_screenRegion != null ? DesktopWindowInfo.primaryScreen() : null);
    if (window == null) return null;
    try {
      if (nativeBridge != null) {
        final req = _buildNativeRequest(
          window: window,
          cropRegion: _cropRegion,
          screenRegion: _screenRegion,
          slotKey: 'zoneA_preview',
          forceOcr: false,
          computeColorHistogram: false,
          includeThumbnail: true,
          skipOcr: true,
        );
        if (req != null) {
          final res = await nativeBridge!.captureAndAnalyze(req);
          if (_disposed) return null;
          if (res != null) {
            _setNotifier(
              selfWindowOverlapNotifier,
              res.selfWindowOverlaps && !_maskSelfWindow,
            );
            final thumb = res.thumbnailFrame;
            if (thumb != null) {
              final prev = liveScanStatusNotifier.value;
              _setNotifier(
                liveScanStatusNotifier,
                LiveOcrScanStatus(
                  scanCount: prev.scanCount,
                  lastScanAt: prev.lastScanAt,
                  recognizedLines: prev.recognizedLines,
                  latestFrame: thumb,
                ),
              );
            }
            return thumb;
          }
        }
      }

      final frame = await captureDriver.captureWindow(
        window: window,
        cropRegion: _cropRegion,
        screenRegion: _screenRegion,
      );
      if (_disposed) return null;
      if (frame != null) {
        final prev = liveScanStatusNotifier.value;
        _setNotifier(
          liveScanStatusNotifier,
          LiveOcrScanStatus(
            scanCount: prev.scanCount,
            lastScanAt: prev.lastScanAt,
            recognizedLines: prev.recognizedLines,
            latestFrame: frame,
          ),
        );
      }
      return frame;
    } catch (_) {
      return null;
    }
  }

  /// Captures only the opponent sprite zone (custom or auto battle-stage crop)
  /// on demand when Stage 4 visual color matching evaluates a multi-form species.
  Future<CapturedFrame?> captureSpriteZoneFrame(
    ScreenRegion? customSpriteZone,
  ) async {
    if (_disposed) return null;
    try {
      if (customSpriteZone != null) {
        if (customSpriteZone.isAbsoluteScreen) {
          return await captureDriver.captureWindow(
            window: DesktopWindowInfo.primaryScreen(),
            cropRegion: null,
            screenRegion: customSpriteZone,
          );
        }
        final window = _selectedWindow;
        if (window == null) return null;
        return await captureDriver.captureWindow(
          window: window,
          cropRegion: customSpriteZone.toRect(),
          screenRegion: null,
        );
      }

      final window = _selectedWindow;
      if (window == null) return null;
      final w = window.width;
      final h = window.height;
      if (w <= 0 || h <= 0) return null;
      final autoRect = Rect.fromLTWH(w * 0.50, h * 0.12, w * 0.40, h * 0.46);
      return await captureDriver.captureWindow(
        window: window,
        cropRegion: autoRect,
        screenRegion: null,
      );
    } catch (_) {
      return null;
    }
  }

  /// Clears accumulated temporary OCR diagnostic logs.
  void clearScanLogs() {
    _setNotifier<List<OcrScanLogEntry>>(
      scanLogsNotifier,
      const <OcrScanLogEntry>[],
    );
  }

  String _describeTarget(DesktopWindowInfo window) {
    if (_screenRegion != null) {
      return '(${_screenRegion!.x.round()},${_screenRegion!.y.round()}) '
          '${_screenRegion!.width.round()}x${_screenRegion!.height.round()}';
    }
    if (_cropRegion != null) {
      return '${window.title} [crop=${_cropRegion!.left.round()},${_cropRegion!.top.round()} '
          '${_cropRegion!.width.round()}x${_cropRegion!.height.round()}]';
    }
    return '${window.title} (${window.width.round()}x${window.height.round()})';
  }

  void _appendLogEntry(OcrScanLogEntry entry) {
    if (_disposed) return;
    final next = [entry, ...scanLogsNotifier.value];
    if (next.length > _maxScanLogs) {
      next.removeRange(_maxScanLogs, next.length);
    }
    _setNotifier(scanLogsNotifier, next);
  }

  bool _shouldAbortScan(bool requireRunning) =>
      _disposed || (requireRunning && !_running);

  /// Triggers an immediate capture and recognition cycle on demand,
  /// even if periodic polling is paused.
  Future<CapturedFrame?> triggerSingleScan({bool forceOcr = false}) =>
      _runSingleScan(requireRunning: false, forceOcr: forceOcr);

  Future<CapturedFrame?> _runSingleScan({
    required bool requireRunning,
    bool forceOcr = false,
  }) async {
    if (_shouldAbortScan(requireRunning) || _scanInFlight) return null;
    final hasZoneA = _selectedWindow != null || _screenRegion != null;
    final hasZoneB =
        _liveFocusPreset != LiveFocusPreset.disabled ||
        _liveFocusScreenRegion != null ||
        _extraFocusRegions.isNotEmpty;
    final hasZoneC =
        _routeZonePreset != RouteZonePreset.disabled ||
        _routeScreenRegion != null;
    final hasMultiSlots = _multiInstanceSlots.any((s) => s.enabled);
    if (!hasZoneA && !hasZoneB && !hasZoneC && !hasMultiSlots) return null;

    final window = _selectedWindow ?? DesktopWindowInfo.primaryScreen();
    _scanInFlight = true;
    final sourceMode = _screenRegion != null ? 'desktop-region' : 'window';
    final targetDesc = _describeTarget(window);
    final capWatch = Stopwatch()..start();
    final cycleForceOcr = forceOcr || _forceNextNativeOcr;
    final cycleGen = _cacheGeneration;
    bool cycleSelfWindowOverlaps = false;

    try {
      if (hasZoneA && nativeBridge != null) {
        final nativeReq = _buildNativeRequest(
          window: window,
          cropRegion: _cropRegion,
          screenRegion: _screenRegion,
          slotKey: 'zoneA',
          forceOcr: cycleForceOcr,
          computeColorHistogram: _visualFrameController.hasListener,
          includeThumbnail: _shouldRequestThumbnail(),
        );
        final nativeRes = nativeReq != null
            ? await nativeBridge!.captureAndAnalyze(nativeReq)
            : null;
        if (_shouldAbortScan(requireRunning)) return nativeRes?.thumbnailFrame;

        if (nativeRes != null) {
          if (nativeRes.selfWindowOverlaps) {
            cycleSelfWindowOverlaps = true;
          }
          bool anyNativeCaptureSucceeded = nativeRes.captured;

          if (nativeRes.captured) {
            if (nativeRes.avgLuma != null && nativeRes.stdDev != null) {
              final transition = _transitionDetector.analyzeLuminance(
                avgLuma: nativeRes.avgLuma!,
                stdDev: nativeRes.stdDev!,
                slotId: 0,
              );
              if (transition != null && !_transitionController.isClosed) {
                _transitionController.add(transition);
              }
            }
            if (nativeRes.colorHistogram != null &&
                _visualFrameController.hasListener &&
                !_visualFrameController.isClosed) {
              _visualFrameController.add(
                SlotVisualFrame(
                  slotId: 0,
                  precomputedHistogram: nativeRes.colorHistogram,
                ),
              );
            }

            if (!nativeRes.ocrSkipped) {
              if (ocrDriver is WindowsDesktopOcrDriver) {
                (ocrDriver as WindowsDesktopOcrDriver)
                    .onRecognitionResult
                    ?.call(nativeRes.toOcrRecognitionResult());
              }
              final validLines = nativeRes.lines
                  .map((l) => l.trim())
                  .where((l) => l.isNotEmpty)
                  .toList();
              _scanCounter++;
              final prev = liveScanStatusNotifier.value;
              _setNotifier(
                liveScanStatusNotifier,
                LiveOcrScanStatus(
                  scanCount: _scanCounter,
                  lastScanAt: DateTime.now(),
                  recognizedLines: validLines,
                  latestFrame: nativeRes.thumbnailFrame ?? prev.latestFrame,
                ),
              );

              _appendLogEntry(
                OcrScanLogEntry(
                  scanNumber: _scanCounter,
                  timestamp: DateTime.now(),
                  sourceMode: sourceMode,
                  targetDescription: targetDesc,
                  frameWidth: nativeRes.frameWidth,
                  frameHeight: nativeRes.frameHeight,
                  pixelFormat: 'bgra8888',
                  captureMethod: nativeRes.captureMethod,
                  frameBrightnessSummary: nativeRes.brightnessSummary,
                  captureDurationMs: nativeRes.captureDurationMs,
                  ocrDurationMs: nativeRes.ocrDurationMs,
                  requestedLanguage:
                      nativeRes.requestedLanguageTag ?? _ocrLanguageTag ?? '',
                  resolvedLanguage:
                      nativeRes.resolvedLanguageTag ?? _ocrLanguageTag ?? '',
                  usedFallbackLanguage: nativeRes.usedFallbackLanguage,
                  availableLanguages: nativeRes.availableLanguageTags,
                  rawLines: validLines,
                  ocrSucceeded: nativeRes.ocrSucceeded,
                  errorHint: nativeRes.errorHint,
                  preprocessProfile: _preprocessProfile.name,
                ),
              );

              if (!_textController.isClosed) {
                for (final line in validLines) {
                  _textController.add(line);
                }
                if (validLines.length > 1) {
                  _textController.add(validLines.join('\n'));
                }
              }
            } else if (nativeRes.thumbnailFrame != null) {
              final prev = liveScanStatusNotifier.value;
              _setNotifier(
                liveScanStatusNotifier,
                LiveOcrScanStatus(
                  scanCount: prev.scanCount,
                  lastScanAt: prev.lastScanAt,
                  recognizedLines: prev.recognizedLines,
                  latestFrame: nativeRes.thumbnailFrame,
                ),
              );
            }
          } else {
            _scanCounter++;
            _appendLogEntry(
              OcrScanLogEntry(
                scanNumber: _scanCounter,
                timestamp: DateTime.now(),
                sourceMode: sourceMode,
                targetDescription: targetDesc,
                frameWidth: 0,
                frameHeight: 0,
                pixelFormat: '-',
                captureMethod: 'capture-null',
                frameBrightnessSummary: 'no-frame',
                captureDurationMs: nativeRes.captureDurationMs,
                ocrDurationMs: 0,
                requestedLanguage: _ocrLanguageTag ?? '',
                resolvedLanguage: '',
                usedFallbackLanguage: false,
                availableLanguages: const [],
                rawLines: const [],
                ocrSucceeded: false,
                errorHint: nativeRes.errorHint ??
                    'captureAndAnalyze returned not captured',
              ),
            );
          }

          final zoneBRes = await _zoneBPoller.poll(
            primaryWindow: window,
            liveFocusPreset: _liveFocusPreset,
            liveFocusScreenRegion: _liveFocusScreenRegion,
            extraFocusRegions: _extraFocusRegions,
            forceOcr: cycleForceOcr,
            requireRunning: requireRunning,
          );
          final zoneCCaptured = await _pollZoneCRoute(
            window,
            forceOcr: cycleForceOcr,
            requireRunning: requireRunning,
          );
          final multiRes = await _multiSlotPoller.poll(
            slots: _multiInstanceSlots,
            knownWindows: _knownWindows,
            selectedWindow: _selectedWindow,
            forceOcr: cycleForceOcr,
            requireRunning: requireRunning,
          );
          if (_shouldAbortScan(requireRunning)) return nativeRes.thumbnailFrame;
          cycleSelfWindowOverlaps = cycleSelfWindowOverlaps ||
              zoneBRes.selfWindowOverlaps ||
              multiRes.selfWindowOverlaps;
          anyNativeCaptureSucceeded = anyNativeCaptureSucceeded ||
              zoneBRes.anyCaptured ||
              zoneCCaptured ||
              multiRes.anyCaptured;
          _setNotifier(
            selfWindowOverlapNotifier,
            cycleSelfWindowOverlaps && !_maskSelfWindow,
          );
          if (_cacheGeneration == cycleGen && anyNativeCaptureSucceeded) {
            _forceNextNativeOcr = false;
          }
          return nativeRes.thumbnailFrame;
        }
      }

      CapturedFrame? frame;
      if (hasZoneA) {
        frame = await captureDriver.captureWindow(
          window: window,
          cropRegion: _cropRegion,
          screenRegion: _screenRegion,
        );
        capWatch.stop();
        if (_shouldAbortScan(requireRunning)) return frame;

        if (frame != null) {
          final transition = _transitionDetector.analyzeFrame(frame, slotId: 0);
          if (transition != null && !_transitionController.isClosed) {
            _transitionController.add(transition);
          }
          if (_visualFrameController.hasListener &&
              !_visualFrameController.isClosed) {
            _visualFrameController.add(SlotVisualFrame(slotId: 0, frame: frame));
          }
          final fp = computeFrameFingerprint(frame);
          final changed = _lastZoneAFingerprint != fp;
          _lastZoneAFingerprint = fp;

          if (changed) {
            final ocrWatch = Stopwatch()..start();
            OcrRecognitionResult? detailedRes;
            List<String> recognizedLines;
            if (ocrDriver is WindowsDesktopOcrDriver) {
              detailedRes = await (ocrDriver as WindowsDesktopOcrDriver)
                  .recognizeTextDetailed(frame);
              recognizedLines = detailedRes.lines;
            } else {
              recognizedLines = await ocrDriver.recognizeText(frame);
            }
            ocrWatch.stop();
            if (_shouldAbortScan(requireRunning)) return frame;

            final validLines = recognizedLines
                .map((l) => l.trim())
                .where((l) => l.isNotEmpty)
                .toList();
            _scanCounter++;
            _setNotifier(
              liveScanStatusNotifier,
              LiveOcrScanStatus(
                scanCount: _scanCounter,
                lastScanAt: DateTime.now(),
                recognizedLines: validLines,
                latestFrame: frame,
              ),
            );

            _appendLogEntry(
              OcrScanLogEntry(
                scanNumber: _scanCounter,
                timestamp: DateTime.now(),
                sourceMode: sourceMode,
                targetDescription: targetDesc,
                frameWidth: frame.width,
                frameHeight: frame.height,
                pixelFormat: frame.pixelFormat,
                captureMethod: frame.captureMethod ?? 'unknown',
                frameBrightnessSummary: computeFrameBrightnessSummary(frame),
                captureDurationMs: capWatch.elapsedMilliseconds,
                ocrDurationMs:
                    detailedRes?.ocrDurationMs ?? ocrWatch.elapsedMilliseconds,
                requestedLanguage:
                    detailedRes?.requestedLanguageTag ?? _ocrLanguageTag ?? '',
                resolvedLanguage:
                    detailedRes?.resolvedLanguageTag ?? _ocrLanguageTag ?? '',
                usedFallbackLanguage: detailedRes?.usedFallbackLanguage ?? false,
                availableLanguages:
                    detailedRes?.availableLanguageTags ?? const [],
                rawLines: validLines,
                ocrSucceeded: detailedRes?.ocrSucceeded ?? true,
                errorHint: detailedRes?.errorHint,
                preprocessProfile: _preprocessProfile.name,
              ),
            );

            if (!_textController.isClosed) {
              for (final line in validLines) {
                _textController.add(line);
              }
              if (validLines.length > 1) {
                _textController.add(validLines.join('\n'));
              }
            }
          }
        } else {
          _scanCounter++;
          _appendLogEntry(
            OcrScanLogEntry(
              scanNumber: _scanCounter,
              timestamp: DateTime.now(),
              sourceMode: sourceMode,
              targetDescription: targetDesc,
              frameWidth: 0,
              frameHeight: 0,
              pixelFormat: '-',
              captureMethod: 'capture-null',
              frameBrightnessSummary: 'no-frame',
              captureDurationMs: capWatch.elapsedMilliseconds,
              ocrDurationMs: 0,
              requestedLanguage: _ocrLanguageTag ?? '',
              resolvedLanguage: '',
              usedFallbackLanguage: false,
              availableLanguages: const [],
              rawLines: const [],
              ocrSucceeded: false,
              errorHint: 'captureWindow returned null',
            ),
          );
        }
      }

      // Zone B: Optional opponent HUD capture strictly for Live-Fokus encounters
      final zoneBRes = await _zoneBPoller.poll(
        primaryWindow: window,
        liveFocusPreset: _liveFocusPreset,
        liveFocusScreenRegion: _liveFocusScreenRegion,
        extraFocusRegions: _extraFocusRegions,
        forceOcr: cycleForceOcr,
        requireRunning: requireRunning,
      );
      // Zone C: Optional route/city banner capture
      final zoneCCaptured = await _pollZoneCRoute(
        window,
        forceOcr: cycleForceOcr,
        requireRunning: requireRunning,
      );
      // Multi-Instance Shiny-Hunting slots (with per-slot pixel-diff OCR skipping)
      final multiRes = await _multiSlotPoller.poll(
        slots: _multiInstanceSlots,
        knownWindows: _knownWindows,
        selectedWindow: _selectedWindow,
        forceOcr: cycleForceOcr,
        requireRunning: requireRunning,
      );
      if (_shouldAbortScan(requireRunning)) return frame;
      if (nativeBridge != null) {
        cycleSelfWindowOverlaps = cycleSelfWindowOverlaps ||
            zoneBRes.selfWindowOverlaps ||
            multiRes.selfWindowOverlaps;
        _setNotifier(
          selfWindowOverlapNotifier,
          cycleSelfWindowOverlaps && !_maskSelfWindow,
        );
        if (_cacheGeneration == cycleGen &&
            (zoneBRes.anyCaptured || zoneCCaptured || multiRes.anyCaptured)) {
          _forceNextNativeOcr = false;
        }
      } else if (_cacheGeneration == cycleGen) {
        _forceNextNativeOcr = false;
      }

      return frame;
    } catch (e) {
      capWatch.stop();
      _scanCounter++;
      _appendLogEntry(
        OcrScanLogEntry(
          scanNumber: _scanCounter,
          timestamp: DateTime.now(),
          sourceMode: sourceMode,
          targetDescription: targetDesc,
          frameWidth: 0,
          frameHeight: 0,
          pixelFormat: '-',
          captureMethod: 'exception',
          frameBrightnessSummary: 'error',
          captureDurationMs: capWatch.elapsedMilliseconds,
          ocrDurationMs: 0,
          requestedLanguage: _ocrLanguageTag ?? '',
          resolvedLanguage: '',
          usedFallbackLanguage: false,
          availableLanguages: const [],
          rawLines: const [],
          ocrSucceeded: false,
          errorHint: e.toString(),
        ),
      );
      return null;
    } finally {
      _scanInFlight = false;
    }
  }

  Future<bool> _pollZoneCRoute(
    DesktopWindowInfo primaryWindow, {
    bool forceOcr = false,
    bool requireRunning = false,
  }) async {
    if (_shouldAbortScan(requireRunning) ||
        (_routeZonePreset == RouteZonePreset.disabled &&
            _routeScreenRegion == null)) {
      return false;
    }

    try {
      final isCustom = _routeZonePreset == RouteZonePreset.customRegion &&
          _routeScreenRegion != null;
      final ScreenRegion? region = isCustom ? _routeScreenRegion : null;
      final Rect? crop = isCustom
          ? null
          : calculateRouteCropRegion(
              _routeZonePreset,
              windowWidth: primaryWindow.width,
              windowHeight: primaryWindow.height,
            );
      if (!isCustom && crop == null) return false;
      final targetWindow =
          isCustom ? DesktopWindowInfo.primaryScreen() : primaryWindow;

      final routeFrame = await captureDriver.captureWindow(
        window: targetWindow,
        cropRegion: crop,
        screenRegion: region,
      );
      if (routeFrame == null) return false;

      final fp = computeFrameFingerprint(routeFrame);
      if (!forceOcr && _lastZoneCFingerprint == fp) return true;
      _lastZoneCFingerprint = fp;

      final lines = await ocrDriver.recognizeText(routeFrame);
      final joined = lines
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .join('\n');
      if (joined.isNotEmpty && !_routeTextController.isClosed) {
        _routeTextController.add(joined);
      }
      return true;
    } catch (_) {
      // Non-fatal: Zone C polling must never interrupt Zone A/B tracking
      return false;
    }
  }

  Future<void> _pollOnce() async {
    if (!_running) return;
    await _runSingleScan(requireRunning: true);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
    liveScanStatusNotifier.dispose();
    liveFocusStatusNotifier.dispose();
    focusBoxPreviewsNotifier.dispose();
    focusBoxFramesNotifier.dispose();
    scanLogsNotifier.dispose();
    selfWindowOverlapNotifier.dispose();
    await _textController.close();
    await _focusTextController.close();
    await _routeTextController.close();
    await _multiTextController.close();
    await _transitionController.close();
    await _visualFrameController.close();
  }
}
