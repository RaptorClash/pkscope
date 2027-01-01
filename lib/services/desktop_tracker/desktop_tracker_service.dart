import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:universal_io/io.dart' as io;
import '../../i18n/strings.g.dart';
import '../scanner_core/models/scanner_event.dart';
import '../scanner_core/models/scanner_form_sprite_helper.dart';
import '../scanner_core/scanner_coordinator.dart';
import '../scanner_core/source/scanner_source.dart';
import '../shiny_auto_counter/shiny_auto_counter_service.dart';
import 'desktop_window_source.dart';
import 'evolution_chain_helper.dart';
import 'screen_region.dart';
import 'window_detector.dart';
import 'windows_desktop_bridge.dart';

/// Central singleton service coordinating background desktop tracker sessions,
/// streaming live events to both the full setup screen, persistent dock bars,
/// and floating overlay HUDs across PKScope.
class DesktopTrackerService {
  static final DesktopTrackerService _instance =
      DesktopTrackerService._internal();
  factory DesktopTrackerService() => _instance;
  static DesktopTrackerService get instance => _instance;

  DesktopTrackerService._internal();

  ScannerCoordinator? _coordinator;
  DesktopWindowSource? _windowSource;
  ScannerSource? _activeSource;
  String? _activeDexId;
  StreamSubscription<ScannerEvent>? _eventSubscription;
  StreamSubscription<List<ScannerEvent>>? _focusSubscription;
  DesktopPlatformBridge? _nativeBridge;
  ScreenRegion? _activeScreenRegion;
  Uint8List? _activeSnippetPreview;
  DesktopWindowInfo? _activeWindow;
  bool _hudCompact = false;
  bool _hudPinned = true;
  double _hudOpacity = 0.92;
  String _evolutionSummary = '';
  bool _hasMissingEvolutions = false;
  NativeHudState? _lastSentHudState;
  bool _ownsWindowSource = false;
  List<OverlayBorderSpec> _activeOverlayBorders = const [];
  bool Function(int pokemonId)? _isCaughtChecker;
  bool Function(ScannerEvent event)? _isEventCaughtChecker;
  Future<void> Function(ScannerEvent event)? _onHudMarkCaughtCallback;
  Future<void> Function(ScannerEvent event)? _onHudUnmarkCaughtCallback;
  Future<void> Function(ScannerEvent event)? _onBackgroundAutoCatchCallback;
  Future<void> Function()? _backgroundCleanupCallback;
  Future<void> Function(bool paused)? _backgroundPauseHandler;
  Future<void> _pauseOpChain = Future<void>.value();
  bool? _lastAppliedPaused;
  ChangeNotifier? _backgroundDexListenable;
  final List<ScannerEvent> _recentEvents = [];

  bool _isTracking = false;
  bool _isPaused = false;
  int _sessionGeneration = 0;

  List<ScannerEvent> get recentEvents => List.unmodifiable(_recentEvents);

  final ValueNotifier<ScannerEvent?> latestEventNotifier = ValueNotifier(null);
  final ValueNotifier<List<ScannerEvent>> activeFocusEventsNotifier =
      ValueNotifier(const []);
  final ValueNotifier<bool> isTrackingNotifier = ValueNotifier(false);
  final ValueNotifier<bool> showFloatingHudNotifier = ValueNotifier(false);
  final ValueNotifier<bool> isPausedNotifier = ValueNotifier(false);
  final ValueNotifier<DesktopWindowInfo?> activeWindowNotifier =
      ValueNotifier(null);

  ScannerCoordinator? get coordinator => _coordinator;
  DesktopWindowSource? get windowSource => _windowSource;
  ScannerSource? get activeSource => _activeSource ?? _windowSource;
  String? get activeDexId => _activeDexId;

  void setActiveSource(ScannerSource? source) {
    _activeSource = source;
  }

  /// Registers a cleanup callback (e.g., hardware webcam/capture-card release)
  /// to run when [stopTracking] ends a background session.
  void setBackgroundCleanup(Future<void> Function()? callback) {
    _backgroundCleanupCallback = callback;
  }

  /// Registers a pause/resume callback (e.g., pausing a background webcam
  /// [CameraFramePump]) invoked whenever [togglePause] transitions pause state.
  void setBackgroundPauseHandler(Future<void> Function(bool paused)? handler) {
    _backgroundPauseHandler = handler;
  }

  /// Runs and clears any pending background cleanup callback (e.g., before re-opening
  /// a hardware camera inside a newly mounted [DesktopTrackerScreen]).
  Future<void> runAndClearBackgroundCleanup() async {
    _backgroundPauseHandler = null;
    final cb = _backgroundCleanupCallback;
    _backgroundCleanupCallback = null;
    if (cb != null) {
      try {
        await cb();
      } catch (_) {}
    }
  }
  ScannerEvent? get latestEvent => latestEventNotifier.value;
  bool get isTrackingActive => _isTracking;
  bool get showFloatingHud => showFloatingHudNotifier.value;
  bool get isPaused => _isPaused;
  ScreenRegion? get activeScreenRegion => _activeScreenRegion;
  Uint8List? get activeSnippetPreview => _activeSnippetPreview;
  DesktopWindowInfo? get activeWindow => _activeWindow;

  void _notifySafely(VoidCallback mutation) {
    SchedulerBinding? scheduler;
    try {
      scheduler = SchedulerBinding.instance;
    } catch (_) {
      scheduler = null;
    }
    if (scheduler != null &&
        scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) {
        mutation();
      });
    } else {
      mutation();
    }
  }

  set isPaused(bool value) {
    _isPaused = value;
    _notifySafely(() {
      isPausedNotifier.value = _isPaused;
    });
  }

  void setActiveDexId(String? dexId) {
    _activeDexId = dexId;
    _syncNativeHudIfVisible();
  }

  void configureNativeHudBridge({
    DesktopPlatformBridge? bridge,
    bool Function(int pokemonId)? isCaughtChecker,
    bool Function(ScannerEvent event)? isEventCaughtChecker,
    Future<void> Function(ScannerEvent event)? onMarkCaught,
    Future<void> Function(ScannerEvent event)? onUnmarkCaught,
  }) {
    _nativeBridge = bridge;
    if (isCaughtChecker != null) {
      _isCaughtChecker = isCaughtChecker;
    }
    if (isEventCaughtChecker != null) {
      _isEventCaughtChecker = isEventCaughtChecker;
    }
    if (onMarkCaught != null) {
      _onHudMarkCaughtCallback = onMarkCaught;
    }
    if (onUnmarkCaught != null) {
      _onHudUnmarkCaughtCallback = onUnmarkCaught;
    }
    if (bridge != null) {
      bridge.onHudAction = _handleNativeHudAction;
    }
  }

  void configureBackgroundHandlers({
    bool Function(int pokemonId)? isCaughtChecker,
    bool Function(ScannerEvent event)? isEventCaughtChecker,
    Future<void> Function(ScannerEvent event)? onMarkCaught,
    Future<void> Function(ScannerEvent event)? onUnmarkCaught,
    Future<void> Function(ScannerEvent event)? onBackgroundAutoCatch,
  }) {
    if (isCaughtChecker != null) {
      _isCaughtChecker = isCaughtChecker;
    }
    if (isEventCaughtChecker != null) {
      _isEventCaughtChecker = isEventCaughtChecker;
    }
    if (onMarkCaught != null) {
      _onHudMarkCaughtCallback = onMarkCaught;
    }
    if (onUnmarkCaught != null) {
      _onHudUnmarkCaughtCallback = onUnmarkCaught;
    }
    _onBackgroundAutoCatchCallback = onBackgroundAutoCatch;
    _syncNativeHudIfVisible();
  }

  void recordUiEvent(ScannerEvent event) {
    if (_recentEvents.isEmpty || _recentEvents.first != event) {
      _recentEvents.insert(0, event);
      if (_recentEvents.length > 50) {
        _recentEvents.removeLast();
      }
    }
  }

  /// Applies an external enemy focus list (e.g. pushed by the Lua emulator tracker
  /// via `POST /api/tracker/focus`) to [activeFocusEventsNotifier], [latestEventNotifier],
  /// and the native floating HUD. Passing an empty list clears the live focus.
  void applyExternalFocus({
    required List<ScannerEvent> events,
    bool recordEvents = false,
  }) {
    final frozen = List<ScannerEvent>.unmodifiable(events);
    if (recordEvents) {
      for (final ev in frozen) {
        recordUiEvent(ev);
      }
    }
    _notifySafely(() {
      activeFocusEventsNotifier.value = frozen;
      if (frozen.isNotEmpty) {
        latestEventNotifier.value = frozen.firstWhere(
          (e) => !e.isInactive,
          orElse: () => frozen.first,
        );
      } else {
        latestEventNotifier.value = null;
      }
    });
    _syncNativeHudIfVisible();
  }

  bool get hasMarkCaughtHandler => _onHudMarkCaughtCallback != null;

  bool get hasUnmarkCaughtHandler => _onHudUnmarkCaughtCallback != null;

  Future<void> markLatestEventCaught() async {
    final ev = latestEventNotifier.value;
    if (ev != null) {
      await markEventCaught(ev);
    }
  }

  Future<void> markEventCaught(ScannerEvent event) async {
    if (_onHudMarkCaughtCallback != null) {
      await _onHudMarkCaughtCallback!(event);
      _syncNativeHudIfVisible();
    }
  }

  Future<void> unmarkLatestEventCaught() async {
    final ev = latestEventNotifier.value;
    if (ev != null) {
      await unmarkEventCaught(ev);
    }
  }

  Future<void> unmarkEventCaught(ScannerEvent event) async {
    if (_onHudUnmarkCaughtCallback != null) {
      await _onHudUnmarkCaughtCallback!(event);
      _syncNativeHudIfVisible();
    }
  }

  void updateHudTarget({
    DesktopWindowInfo? window,
    ScreenRegion? screenRegion,
    Uint8List? snippetPreview,
  }) {
    _activeWindow = window;
    _activeScreenRegion = screenRegion;
    if (screenRegion == null) {
      _activeSnippetPreview = null;
    } else if (snippetPreview != null) {
      _activeSnippetPreview = snippetPreview;
    }
    _notifySafely(() {
      activeWindowNotifier.value = _activeWindow;
    });
    _syncNativeHudIfVisible();
  }

  void updateHudPresentation({
    bool? isCompact,
    bool? isPinned,
    double? opacity,
  }) {
    if (isCompact != null) _hudCompact = isCompact;
    if (isPinned != null) _hudPinned = isPinned;
    if (opacity != null) _hudOpacity = opacity;
    _syncNativeHudIfVisible();
  }

  Rect? resolveHudAnchorRect() {
    if (_activeScreenRegion != null && _activeScreenRegion!.isAbsoluteScreen) {
      return _activeScreenRegion!.toRect();
    }
    return _activeWindow?.bounds;
  }

  void updateEvolutionStatus(EvolutionCheckStatus? status) {
    final nextSummary = status?.hudShortLabel ?? '';
    final nextMissing = status?.hasMissingEvolutions ?? false;
    if (_evolutionSummary == nextSummary &&
        _hasMissingEvolutions == nextMissing) {
      return;
    }
    _evolutionSummary = nextSummary;
    _hasMissingEvolutions = nextMissing;
    _syncNativeHudIfVisible();
  }

  bool _isEventCaught(ScannerEvent? ev) {
    if (ev == null) return false;
    if (_isEventCaughtChecker != null) return _isEventCaughtChecker!(ev);
    final pid = ev.pokemonId;
    return pid != null && _isCaughtChecker != null
        ? _isCaughtChecker!(pid)
        : false;
  }

  String _formatHudPokemonName(ScannerEvent ev) {
    final lang = LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';
    final formLabel = ScannerFormSpriteHelper.resolveFormDisplayLabel(
      ev,
      languageCode: lang,
    );
    if (formLabel.isEmpty) return ev.matchedName;
    return '${ev.matchedName} ($formLabel)';
  }

  ScannerEvent? _resolvePrimaryHudEvent() {
    final focusList = activeFocusEventsNotifier.value;
    if (focusList.isNotEmpty) {
      return focusList.firstWhere(
        (e) => !e.isInactive,
        orElse: () => focusList.first,
      );
    }
    return latestEventNotifier.value;
  }

  ScannerEvent? _resolveHudActionTarget(int? pokemonId) {
    if (pokemonId != null) {
      final fromFocus = activeFocusEventsNotifier.value
          .where((e) => e.pokemonId == pokemonId)
          .firstOrNull;
      if (fromFocus != null) return fromFocus;
      if (latestEventNotifier.value?.pokemonId == pokemonId) {
        return latestEventNotifier.value;
      }
      return null;
    }
    return _resolvePrimaryHudEvent();
  }

  NativeHudState buildNativeHudState() {
    final focusList = activeFocusEventsNotifier.value;
    final primaryEv = _resolvePrimaryHudEvent();
    final pid = primaryEv?.pokemonId;
    final isCaught = _isEventCaught(primaryEv);

    final entries = focusList
        .map(
          (f) => NativeHudFocusEntry(
            pokemonId: f.pokemonId,
            pokemonName: _formatHudPokemonName(f),
            isShiny: f.isShiny,
            isCaught: _isEventCaught(f),
            encounterCount: f.encounterCount,
            isInactive: f.isInactive,
          ),
        )
        .toList(growable: false);

    return NativeHudState(
      pokemonName: primaryEv != null
          ? _formatHudPokemonName(primaryEv)
          : t.scanner_waiting_for_game,
      pokemonId: pid,
      isShiny: primaryEv?.isShiny ?? false,
      isCaught: isCaught,
      isCompact: _hudCompact,
      isPinned: _hudPinned,
      opacity: _hudOpacity,
      hasEvent: primaryEv != null,
      anchorRect: resolveHudAnchorRect(),
      evolutionSummary: _evolutionSummary,
      hasMissingEvolutions: _hasMissingEvolutions,
      instanceLabel: primaryEv?.instanceIndex != null
          ? '#${primaryEv!.instanceIndex}'
          : null,
      waitingLabel: t.scanner_waiting_for_game,
      caughtLabel: t.scanner_dock_caught,
      missingLabel: t.scanner_hud_missing,
      footerLabel: t.scanner_hud_footer,
      addDexLabel: t.scanner_hud_add_short,
      removeDexLabel: t.scanner_hud_remove_short,
      focusEntries: entries,
    );
  }

  void startTracking({
    required ScannerCoordinator coordinator,
    DesktopWindowSource? windowSource,
    ScannerSource? activeSource,
    String? dexId,
    bool ownsWindowSource = false,
    bool initiallyPaused = false,
  }) {
    _sessionGeneration++;
    final previousCoordinator = _coordinator;
    final previousSource = _windowSource;
    final previousActiveSource = _activeSource;
    final previouslyOwned = _ownsWindowSource;
    if (previousCoordinator != null &&
        !identical(previousCoordinator, coordinator)) {
      ShinyAutoCounterService.instance.onSourceStopped(previousCoordinator);
    }
    final nextActiveSource = activeSource ?? windowSource;
    _coordinator = coordinator;
    _windowSource = windowSource;
    _activeSource = nextActiveSource;
    _activeDexId = dexId;
    _ownsWindowSource = ownsWindowSource;
    final sourceChanged = !identical(previousSource, windowSource) ||
        !identical(previousActiveSource, nextActiveSource);
    if (sourceChanged) {
      final previousCleanup = _backgroundCleanupCallback;
      _backgroundCleanupCallback = null;
      _backgroundPauseHandler = null;
      if (previousCleanup != null) {
        unawaited(
          Future<void>.sync(previousCleanup).catchError((Object e) {
            debugPrint(
              'DesktopTrackerService previous background cleanup error: $e',
            );
          }),
        );
      }
    }

    if (previousSource != null &&
        !identical(previousSource, windowSource) &&
        previouslyOwned) {
      unawaited(previousSource.dispose());
    }

    _eventSubscription?.cancel();
    _eventSubscription = coordinator.events.listen(handleScannerEvent);
    _focusSubscription?.cancel();
    _focusSubscription = coordinator.activeFocusStream.listen((focusGroup) {
      activeFocusEventsNotifier.value = List.unmodifiable(focusGroup);
      if (focusGroup.isNotEmpty) {
        latestEventNotifier.value = focusGroup.firstWhere(
          (e) => !e.isInactive,
          orElse: () => focusGroup.first,
        );
      } else {
        latestEventNotifier.value = null;
      }
      _syncNativeHudIfVisible();
    });

    _isTracking = true;
    _isPaused = initiallyPaused;
    _lastAppliedPaused = initiallyPaused;
    _notifySafely(() {
      isTrackingNotifier.value = _isTracking;
      isPausedNotifier.value = _isPaused;
    });

    final enabledSlots = windowSource?.multiInstanceSlots
            .where((s) => s.enabled)
            .toList() ??
        const [];
    final slotIds =
        enabledSlots.isNotEmpty ? enabledSlots.map((s) => s.id).toList() : [1];
    final slotColors = {
      for (final s in enabledSlots) s.id: s.colorHex,
    };
    ShinyAutoCounterService.instance.attachIfPending(
      coordinator: coordinator,
      source: _activeSource,
      slotIds: slotIds,
      slotColorOverrides: slotColors,
    );
  }

  void handleScannerEvent(ScannerEvent event) {
    recordUiEvent(event);
    latestEventNotifier.value = event;
    if (_onBackgroundAutoCatchCallback != null) {
      _onBackgroundAutoCatchCallback!(event)
          .then((_) => _syncNativeHudIfVisible())
          .catchError((Object e) {
        debugPrint('DesktopTrackerService background auto-catch error: $e');
      });
    } else {
      _syncNativeHudIfVisible();
    }
  }

  Future<void> setFloatingHudVisible(bool visible) async {
    _notifySafely(() {
      showFloatingHudNotifier.value = visible;
    });
    final isLiveWindows = !kIsWeb &&
        io.Platform.isWindows &&
        !io.Platform.environment.containsKey('FLUTTER_TEST');
    final bridge =
        _nativeBridge ?? (isLiveWindows ? WindowsDesktopBridge.instance : null);
    if (bridge != null && _nativeBridge == null) {
      _nativeBridge = bridge;
      bridge.onHudAction ??= _handleNativeHudAction;
    }
    if (bridge == null) return;
    if (visible) {
      final state = buildNativeHudState();
      _lastSentHudState = state;
      await bridge.showFloatingHud(state);
    } else {
      _lastSentHudState = null;
      await bridge.hideFloatingHud();
    }
  }

  void toggleFloatingHud() {
    setFloatingHudVisible(!showFloatingHudNotifier.value);
  }

  void _onBackgroundDexChanged() {
    _syncNativeHudIfVisible();
  }

  /// Attaches a [ChangeNotifier] (typically `DexProvider`) so external Dex
  /// mutations keep the Native HUD refreshed while the tracker screen is closed.
  /// Passing `null` detaches any active listener.
  void attachBackgroundDexListener(ChangeNotifier? dexListenable) {
    if (identical(_backgroundDexListenable, dexListenable)) return;
    _backgroundDexListenable?.removeListener(_onBackgroundDexChanged);
    _backgroundDexListenable = dexListenable;
    _backgroundDexListenable?.addListener(_onBackgroundDexChanged);
  }

  void refreshNativeHud() {
    _syncNativeHudIfVisible();
  }

  void _syncNativeHudIfVisible() {
    final bridge = _nativeBridge;
    if (bridge == null || !showFloatingHudNotifier.value) return;
    final nextState = buildNativeHudState();
    if (_lastSentHudState == nextState) return;
    _lastSentHudState = nextState;
    bridge.updateFloatingHud(nextState);
  }

  void _handleNativeHudAction(NativeHudAction action) {
    switch (action.type) {
      case NativeHudActionType.close:
        _lastSentHudState = null;
        showFloatingHudNotifier.value = false;
        break;
      case NativeHudActionType.compactChanged:
        if (action.boolValue != null) {
          _hudCompact = action.boolValue!;
        }
        break;
      case NativeHudActionType.pinnedChanged:
        if (action.boolValue != null) {
          _hudPinned = action.boolValue!;
        }
        break;
      case NativeHudActionType.markCaught:
        final targetEv = _resolveHudActionTarget(action.pokemonId);
        if (targetEv != null && _onHudMarkCaughtCallback != null) {
          _onHudMarkCaughtCallback!(targetEv)
              .then((_) => _syncNativeHudIfVisible())
              .catchError((Object e) {
            debugPrint('DesktopTrackerService HUD mark-caught error: $e');
          });
        }
        break;
      case NativeHudActionType.unmarkCaught:
        final targetEv = _resolveHudActionTarget(action.pokemonId);
        if (targetEv != null && _onHudUnmarkCaughtCallback != null) {
          _onHudUnmarkCaughtCallback!(targetEv)
              .then((_) => _syncNativeHudIfVisible())
              .catchError((Object e) {
            debugPrint('DesktopTrackerService HUD unmark-caught error: $e');
          });
        }
        break;
      case NativeHudActionType.moved:
        break;
    }
  }

  void updateOverlayBorders(List<OverlayBorderSpec> borders) {
    _activeOverlayBorders = List.unmodifiable(borders);
  }

  Future<void> togglePause() {
    _isPaused = !_isPaused;
    final paused = _isPaused;
    _notifySafely(() {
      isPausedNotifier.value = paused;
    });
    if (_coordinator != null &&
        identical(ShinyAutoCounterService.instance.coordinator, _coordinator)) {
      ShinyAutoCounterService.instance.setGlobalPause(paused);
    }
    if (_activeOverlayBorders.isNotEmpty) {
      final syncedBorders = paused
          ? _activeOverlayBorders
              .map(
                (b) => OverlayBorderSpec(
                  id: b.id,
                  region: b.region,
                  colorArgb: 0xFFF59E0B,
                  label: b.label.isEmpty
                      ? t.scanner_pause_suffix
                      : '${b.label} (${t.scanner_pause_suffix})',
                  visible: b.visible,
                ),
              )
              .toList(growable: false)
          : _activeOverlayBorders;
      _nativeBridge?.setOverlayBorders(syncedBorders);
    } else if (_activeScreenRegion != null) {
      _nativeBridge?.setScanRegionBorder(
        _activeScreenRegion,
        active: !paused,
      );
    }
    _syncNativeHudIfVisible();
    return _enqueuePauseSync();
  }

  Future<void> _enqueuePauseSync() {
    final opGen = _sessionGeneration;
    final next = _pauseOpChain.then((_) async {
      if (opGen != _sessionGeneration || !_isTracking) return;
      final targetPaused = _isPaused;
      if (_lastAppliedPaused == targetPaused) return;
      _lastAppliedPaused = targetPaused;
      if (targetPaused) {
        await _coordinator?.stop();
        if (opGen != _sessionGeneration || !_isTracking) return;
        try {
          await _backgroundPauseHandler?.call(true);
        } catch (_) {}
      } else {
        await _coordinator?.start();
        if (opGen != _sessionGeneration || !_isTracking) return;
        try {
          await _backgroundPauseHandler?.call(false);
        } catch (_) {}
      }
    });
    _pauseOpChain = next.catchError((_) {});
    return next;
  }

  Future<void> stopTracking() async {
    final gen = ++_sessionGeneration;
    final bridge = _nativeBridge;
    final eventSub = _eventSubscription;
    final focusSub = _focusSubscription;
    final coordinator = _coordinator;
    final windowSource = _windowSource;
    final shouldDisposeSource = _ownsWindowSource;
    final backgroundCleanup = _backgroundCleanupCallback;

    if (bridge != null && bridge.onHudAction == _handleNativeHudAction) {
      bridge.onHudAction = null;
    }
    _backgroundCleanupCallback = null;
    _backgroundPauseHandler = null;
    _lastAppliedPaused = null;
    attachBackgroundDexListener(null);
    _nativeBridge = null;
    _isCaughtChecker = null;
    _isEventCaughtChecker = null;
    _onHudMarkCaughtCallback = null;
    _onHudUnmarkCaughtCallback = null;
    _onBackgroundAutoCatchCallback = null;
    _eventSubscription = null;
    _focusSubscription = null;
    _coordinator = null;
    _windowSource = null;
    _activeSource = null;
    _ownsWindowSource = false;
    _activeDexId = null;
    _activeOverlayBorders = const [];
    _recentEvents.clear();
    _activeScreenRegion = null;
    _activeSnippetPreview = null;
    _activeWindow = null;

    _isTracking = false;
    _isPaused = false;
    _lastSentHudState = null;
    _notifySafely(() {
      if (gen != _sessionGeneration) return;
      isTrackingNotifier.value = _isTracking;
      isPausedNotifier.value = _isPaused;
      showFloatingHudNotifier.value = false;
      latestEventNotifier.value = null;
      activeFocusEventsNotifier.value = const [];
      activeWindowNotifier.value = null;
    });

    try {
      await bridge?.hideFloatingHud();
      if (gen == _sessionGeneration) {
        await bridge?.setScanRegionBorder(null);
      }
      if (gen == _sessionGeneration) {
        await bridge?.setOverlayBorders(const []);
      }
    } catch (_) {}

    await eventSub?.cancel();
    await focusSub?.cancel();
    if (coordinator != null && !identical(_coordinator, coordinator)) {
      ShinyAutoCounterService.instance.onSourceStopped(coordinator);
      await coordinator.stop();
    }
    if (shouldDisposeSource &&
        windowSource != null &&
        !identical(_windowSource, windowSource)) {
      await windowSource.dispose();
    }
    if (backgroundCleanup != null &&
        !identical(_backgroundCleanupCallback, backgroundCleanup)) {
      try {
        await backgroundCleanup();
      } catch (_) {}
    }
  }
}
