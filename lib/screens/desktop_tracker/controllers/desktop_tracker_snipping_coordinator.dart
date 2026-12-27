import '../../../services/desktop_tracker/desktop_capture_driver.dart';
import '../../../services/desktop_tracker/desktop_system_snipping_service.dart';
import '../../../services/desktop_tracker/windows_desktop_bridge.dart';

/// Identifies which screen zone an active overlay snipping session is selecting.
enum DesktopSnippingTarget {
  zoneA,
  zoneB,
  extraFocusBox,
  spriteZone,
  routeZone,
  multiSlotScan,
  multiSlotFocus,
}

/// Coordinates overlay snipping state (replacing loose boolean flags), native
/// snipping launcher guards, Win+Shift+S capture, and clipboard image reads.
class DesktopTrackerSnippingCoordinator {
  final DesktopSystemSnippingService snippingService;

  DesktopSnippingTarget? _activeTarget;
  int? _activeMultiSlotId;
  bool _isLaunching = false;

  DesktopTrackerSnippingCoordinator({
    required this.snippingService,
  });

  DesktopSnippingTarget? get activeTarget => _activeTarget;
  int? get activeMultiSlotId => _activeMultiSlotId;
  bool get isSnipping => _activeTarget != null;
  bool get isLaunching => _isLaunching;
  bool get isMultiSlotFocus =>
      _activeTarget == DesktopSnippingTarget.multiSlotFocus;

  /// Enters in-app overlay snipping mode for [target] (and optional [multiSlotId]).
  void startOverlay(
    DesktopSnippingTarget target, {
    int? multiSlotId,
  }) {
    _activeTarget = target;
    _activeMultiSlotId = (target == DesktopSnippingTarget.multiSlotScan ||
            target == DesktopSnippingTarget.multiSlotFocus)
        ? multiSlotId
        : null;
  }

  /// Exits overlay snipping mode and clears any target/slot selection.
  void cancel() {
    _activeTarget = null;
    _activeMultiSlotId = null;
  }

  /// Invokes a native snipping [launcher] while preventing overlapping sessions.
  Future<ScreenRegionCaptureResult?> launchNative({
    required Future<ScreenRegionCaptureResult?> Function() launcher,
  }) async {
    if (_isLaunching) return null;
    _isLaunching = true;
    try {
      return await launcher();
    } finally {
      _isLaunching = false;
    }
  }

  /// Triggers Windows Snipping Tool (`Win+Shift+S`) and attempts to read the
  /// resulting snippet from the clipboard after [delay].
  Future<({bool launched, CapturedFrame? frame})> captureSystemSnip({
    Duration delay = const Duration(milliseconds: 100),
  }) async {
    final launched = await snippingService.triggerWindowsScreenclip();
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final frame = await snippingService.captureDesktopSnippet();
    return (launched: launched, frame: frame);
  }

  /// Reads an image snippet directly from the Windows clipboard, if present.
  Future<CapturedFrame?> readClipboardImage() =>
      snippingService.captureDesktopSnippet();
}
