import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../desktop_tracker/desktop_capture_driver.dart';
import 'engine/form_detection_strategy.dart';
import 'engine/location_fuzzy_matcher.dart';
import 'engine/ocr_detection_engine.dart';
import 'engine/pokemon_fuzzy_matcher.dart';
import 'feedback/scanner_feedback.dart';
import 'models/route_detection_event.dart';
import 'models/scanner_event.dart';
import 'models/scanner_settings.dart';
import 'source/scanner_source.dart';

/// Semantic cue telemetry emitted on every processed OCR frame for downstream listeners
/// such as the Shiny-Hunt auto-counter state machine.
class ScannerCueSignal {
  final int slotId;
  final String rawText;
  final BattleCue battleCue;
  final EggHatchCue eggHatchCue;
  final ResetCue resetCue;

  const ScannerCueSignal({
    required this.slotId,
    required this.rawText,
    required this.battleCue,
    required this.eggHatchCue,
    required this.resetCue,
  });
}

/// Central coordinator connecting OCR engine, fuzzy dictionary, feedback, and active sources.
class ScannerCoordinator {
  final OcrDetectionEngine engine;
  final PokemonFuzzyMatcher matcher;
  ScannerSettings _settings;
  final ScannerFeedback _feedback;

  ScannerSource? _source;
  StreamSubscription<String>? _sourceSub;
  StreamSubscription<String>? _focusSourceSub;
  StreamSubscription<String>? _routeSourceSub;
  StreamSubscription<MultiInstanceTextEmission>? _multiSourceSub;

  LocationFuzzyMatcher? _locationMatcher;
  Set<String>? _allowedRouteLocations;
  RouteMatchResult? _currentRoute;

  final StreamController<ScannerEvent> _eventsController =
      StreamController<ScannerEvent>.broadcast();
  final StreamController<List<ScannerEvent>> _activeFocusController =
      StreamController<List<ScannerEvent>>.broadcast();
  final StreamController<ScannerCueSignal> _cueController =
      StreamController<ScannerCueSignal>.broadcast();
  final StreamController<RouteMatchResult?> _activeRouteClearableController =
      StreamController<RouteMatchResult?>.broadcast();
  final StreamController<RouteMatchResult> _activeRouteController =
      StreamController<RouteMatchResult>.broadcast();

  // Debouncing / Duplicate suppression cache per (role/type/pokemonId/shiny) key
  final Map<String, Duration> _recentEmittedAt = {};
  final Duration _duplicateCooldown;
  // Single-screen battle-state tracker: tracks already-logged species & origin type per slot
  // so fainting/delayed enemy detection inside the same battle never spams duplicate feed entries.
  final Map<
    int,
    ({
      Set<int> speciesIds,
      String fallbackKey,
      Duration lastSeenAt,
      ScannerEventType eventType,
    })
  > _activeBattlesBySlot = {};
  final Map<int, Duration> _activeTrainerBattleBySlot = {};

  /// Maximum idle duration before an active battle suppression entry expires.
  static const Duration battleTimeout = Duration(minutes: 20);
  static const Duration _battleTimeout = battleTimeout;
  static const int _maxPendingPerSlot = 6;

  /// Grace period during which a momentarily missing Pokémon in a multi-battle
  /// remains active before transitioning to grayed-out (`isInactive: true`).
  final Duration focusGracePeriod;

  /// Idle duration without any enemy seen in Zone B before clearing Live-Fokus.
  final Duration emptyFocusTimeout;

  final Stopwatch _monotonicClock = Stopwatch()..start();
  final Duration Function()? elapsedClock;
  final List<_PendingScanRequest> _pendingQueue = [];
  bool _isProcessingQueue = false;
  int _droppedFramesCount = 0;
  String? _effectiveOcrLanguage;
  Set<int>? _targetDexAllowedPokemonIds;
  List<CustomOcrPattern> _overlayCustomPatterns = const [];
  bool Function(int slotId, String patternId)? _slotCustomPatternFilter;
  bool _suppressEncounterFeedback = false;

  final Map<int, _ActiveFocusState> _activeFocusBySlot = {};
  int? _lastEmittedFocusSlot;
  List<ScannerEvent> _lastEmittedFocusEvents = const [];

  ScannerFormResolver? _formResolver;
  Pokemon? Function(int pokemonId)? _pokemonLookup;
  UserDex? Function()? _activeDexProvider;
  CapturedFrame? Function()? _latestFrameProvider;
  Future<CapturedFrame?> Function()? _onDemandFrameProvider;
  bool _onDemandFrameIsPreCropped = false;

  /// Resolved effective game/OCR language code (e.g. `'de'`, `'en'`), or `null` for all.
  String? get effectiveOcrLanguage => _effectiveOcrLanguage;

  /// Currently enforced Pokémon ID whitelist on [matcher] (`null` = unfiltered).
  Set<int>? get activeAllowedPokemonIds => matcher.allowedPokemonIds;

  /// Number of stale intermediate frames dropped by per-slot backpressure.
  int get debugDroppedFramesCount => _droppedFramesCount;

  Duration get _currentElapsed => elapsedClock?.call() ?? _monotonicClock.elapsed;

  ScannerCoordinator({
    required this.engine,
    required this.matcher,
    ScannerSettings? settings,
    ScannerFeedback? feedback,
    Duration encounterCooldown = const Duration(milliseconds: 1500),
    this.focusGracePeriod = const Duration(milliseconds: 2500),
    this.emptyFocusTimeout = const Duration(milliseconds: 7000),
    this.elapsedClock,
    ScannerFormResolver? formResolver,
    Pokemon? Function(int pokemonId)? pokemonLookup,
    UserDex? Function()? activeDexProvider,
    CapturedFrame? Function()? latestFrameProvider,
    Future<CapturedFrame?> Function()? onDemandFrameProvider,
    bool onDemandFrameIsPreCropped = false,
    LocationFuzzyMatcher? locationMatcher,
  }) : _settings = settings ?? ScannerSettings.defaults(),
        _feedback = feedback ?? const SilentScannerFeedback(),
        _duplicateCooldown = encounterCooldown,
        // ignore: prefer_initializing_formals
        _formResolver = formResolver,
        // ignore: prefer_initializing_formals
        _pokemonLookup = pokemonLookup,
        // ignore: prefer_initializing_formals
        _activeDexProvider = activeDexProvider,
        // ignore: prefer_initializing_formals
        _latestFrameProvider = latestFrameProvider,
        // ignore: prefer_initializing_formals
        _onDemandFrameProvider = onDemandFrameProvider,
        // ignore: prefer_initializing_formals
        _onDemandFrameIsPreCropped = onDemandFrameIsPreCropped,
        // ignore: prefer_initializing_formals
        _locationMatcher = locationMatcher {
    _syncEngineCustomPatterns();
    setEffectiveOcrLanguage(_effectiveOcrLanguage);
    _syncMatcherAllowedPokemonIds();
  }

  /// Broadcast stream emitting every newly detected/selected route transition.
  Stream<RouteMatchResult> get activeRouteStream =>
      _activeRouteController.stream;

  /// Broadcast stream emitting route updates including `null` when cleared.
  Stream<RouteMatchResult?> get activeRouteChanges =>
      _activeRouteClearableController.stream;

  /// Most recently detected or manually selected route, or `null` if none active.
  RouteMatchResult? get currentRoute => _currentRoute;

  /// Attaches or replaces the [LocationFuzzyMatcher] used for route/city banner detection.
  void setLocationMatcher(LocationFuzzyMatcher? matcher) {
    _locationMatcher = matcher;
  }

  /// Restricts route matching/disambiguation to [canonicalKeys] (`null` allows all).
  void setAllowedRouteLocations(Set<String>? canonicalKeys) {
    _allowedRouteLocations =
        canonicalKeys == null ? null : Set<String>.from(canonicalKeys);
  }

  /// Manually selects [route] and broadcasts the change.
  void setManualRoute(RouteMatchResult route) {
    _currentRoute = route.copyWith(isManualOverride: true);
    if (!_activeRouteController.isClosed) {
      _activeRouteController.add(_currentRoute!);
    }
    if (!_activeRouteClearableController.isClosed) {
      _activeRouteClearableController.add(_currentRoute);
    }
  }

  /// Clears the currently active route.
  void clearCurrentRoute() {
    _currentRoute = null;
    if (!_activeRouteClearableController.isClosed) {
      _activeRouteClearableController.add(null);
    }
  }

  /// Runs route/city banner matching against [rawText] (used by Zone C and passive fallback).
  RouteMatchResult? processRouteText(
    String rawText, {
    bool passiveMode = false,
  }) {
    if (!_settings.routeTrackerEnabled) return null;
    final locMatcher = _locationMatcher;
    if (locMatcher == null || locMatcher.isEmpty) return null;
    if (rawText.trim().isEmpty) return null;

    final match = locMatcher.match(
      rawText,
      activeLanguage: _resolvedOcrLanguage,
      allowedCanonicalKeys: _allowedRouteLocations,
      passiveMode: passiveMode,
    );
    if (match == null) return null;

    if (_currentRoute?.canonicalLocation == match.canonicalLocation) {
      return null;
    }

    _currentRoute = match;
    if (!_activeRouteController.isClosed) {
      _activeRouteController.add(match);
    }
    if (!_activeRouteClearableController.isClosed) {
      _activeRouteClearableController.add(match);
    }
    if (!_eventsController.isClosed) {
      _eventsController.add(
        ScannerEvent(
          type: ScannerEventType.routeEntered,
          rawText: match.rawText,
          matchedName: match.displayName,
          confidence: match.confidence,
          timestamp: DateTime.now(),
          languageCode: match.matchedLanguage,
          locationKey: match.canonicalLocation,
        ),
      );
    }
    return match;
  }

  /// Attaches or updates form resolution dependencies dynamically (e.g. once
  /// `DexProvider` and active window/camera frame providers are mounted).
  void configureFormContext({
    ScannerFormResolver? formResolver,
    Pokemon? Function(int pokemonId)? pokemonLookup,
    UserDex? Function()? activeDexProvider,
    CapturedFrame? Function()? latestFrameProvider,
    Future<CapturedFrame?> Function()? onDemandFrameProvider,
    bool? onDemandFrameIsPreCropped,
  }) {
    if (formResolver != null) _formResolver = formResolver;
    if (pokemonLookup != null) _pokemonLookup = pokemonLookup;
    if (activeDexProvider != null) _activeDexProvider = activeDexProvider;
    if (latestFrameProvider != null) _latestFrameProvider = latestFrameProvider;
    if (onDemandFrameProvider != null) {
      _onDemandFrameProvider = onDemandFrameProvider;
    }
    if (onDemandFrameIsPreCropped != null) {
      _onDemandFrameIsPreCropped = onDemandFrameIsPreCropped;
    }
  }

  Future<ResolvedFormResult?> _resolveFormFor(
    int? pokemonId,
    OcrParseResult parseResult, {
    bool overrideFormHint = false,
    String? formHintOverride,
  }) async {
    final resolver = _formResolver;
    if (resolver == null || pokemonId == null || pokemonId <= 0) return null;
    final pokemon = _pokemonLookup?.call(pokemonId);
    if (pokemon == null) return null;
    final effectiveParseResult = overrideFormHint
        ? OcrParseResult(
            type: parseResult.type,
            extractedPokemonName: parseResult.extractedPokemonName,
            extractedPokemonNames: parseResult.extractedPokemonNames,
            extractedPokemonFormHints: parseResult.extractedPokemonFormHints,
            extractedPreEvolutionName: parseResult.extractedPreEvolutionName,
            detectedLanguage: parseResult.detectedLanguage,
            isShiny: parseResult.isShiny,
            gender: parseResult.gender,
            isAlpha: parseResult.isAlpha,
            confidence: parseResult.confidence,
            isSmartSearchFallback: parseResult.isSmartSearchFallback,
            isMultiEncounter: parseResult.isMultiEncounter,
            formHint: formHintOverride,
            formHintsByName: parseResult.formHintsByName,
            matchedCustomPatternId: parseResult.matchedCustomPatternId,
          )
        : parseResult;
    final syncFrame = _latestFrameProvider?.call();
    return resolver.resolveAsync(
      FormDetectionContext(
        pokemon: pokemon,
        parseResult: effectiveParseResult,
        targetDex: _activeDexProvider?.call(),
        frame: syncFrame,
        captureFrameOnDemand: _onDemandFrameProvider,
        frameIsPreCropped: syncFrame == null && _onDemandFrameIsPreCropped,
        settings: _settings,
      ),
    );
  }

  /// Currently active settings.
  ScannerSettings get settings => _settings;

  /// Broadcast stream of recognized and resolved scanner events.
  Stream<ScannerEvent> get events => _eventsController.stream;

  /// Broadcast stream of grouped active opponent(s) detected in a frame (1..5 Pokémon).
  Stream<List<ScannerEvent>> get activeFocusStream =>
      _activeFocusController.stream;

  /// Broadcast stream of semantic cues (battle end, egg hatch prompt, reset cue, raw text).
  Stream<ScannerCueSignal> get cueStream => _cueController.stream;

  void _syncEngineCustomPatterns() {
    engine.updateCustomPatterns([
      ..._settings.customPatterns,
      ..._overlayCustomPatterns,
    ]);
  }

  /// Attaches or clears an external custom-pattern overlay (e.g. from ShinyAutoCounterService)
  /// so `updateSettings()` never erases active auto-counter rules.
  void setOverlayCustomPatterns(List<CustomOcrPattern> patterns) {
    _overlayCustomPatterns = List.unmodifiable(patterns);
    _syncEngineCustomPatterns();
  }

  /// Registers an optional per-slot filter so custom patterns scoped to one hunt
  /// never shadow another slot's rules or built-in patterns.
  void setSlotCustomPatternFilter(
    bool Function(int slotId, String patternId)? filter,
  ) {
    _slotCustomPatternFilter = filter;
  }

  /// Suppresses coordinator encounter/shiny audio feedback while an external auto-counter
  /// owns encounter notifications.
  void setSuppressEncounterFeedback(bool suppress) {
    _suppressEncounterFeedback = suppress;
  }

  /// Clears active single-screen battle deduplication and cooldown caches for [slotId] (or all slots).
  void clearBattleState([int? slotId, bool emitFocusClear = false]) {
    if (slotId == null) {
      _activeBattlesBySlot.clear();
      _activeFocusBySlot.clear();
      _activeTrainerBattleBySlot.clear();
      _recentEmittedAt.clear();
      if (emitFocusClear && _lastEmittedFocusEvents.isNotEmpty) {
        _emitFocusCleared();
      }
      return;
    }
    _activeBattlesBySlot.remove(slotId);
    _activeTrainerBattleBySlot.remove(slotId);
    final removedFocus = _activeFocusBySlot.remove(slotId);
    if (emitFocusClear &&
        removedFocus != null &&
        (_lastEmittedFocusSlot == null || _lastEmittedFocusSlot == slotId) &&
        _lastEmittedFocusEvents.isNotEmpty) {
      _emitFocusCleared(slotId: slotId);
    }
    final instPrefix = 'inst_${slotId}_';
    final rawPrefix = '${slotId}_';
    _recentEmittedAt.removeWhere(
      (k, _) =>
          k.startsWith(instPrefix) ||
          k.startsWith(rawPrefix) ||
          (slotId == 0 && (k.startsWith('dlg_') || k.startsWith('hud_'))),
    );
  }

  bool _isTrainerBattleActive(int slotKey, Duration elapsed) {
    final startedAt = _activeTrainerBattleBySlot[slotKey];
    if (startedAt == null) return false;
    if (elapsed - startedAt >= _battleTimeout) {
      _activeTrainerBattleBySlot.remove(slotKey);
      return false;
    }
    return true;
  }

  void _upgradeActiveFocusToTrainerBattle(int slotKey) {
    final focusState = _activeFocusBySlot[slotKey];
    if (focusState == null || focusState.entries.isEmpty) return;
    bool changed = false;
    for (final entry in focusState.entries) {
      if (entry.event.type == ScannerEventType.encounter) {
        entry.event = entry.event.copyWith(type: ScannerEventType.trainerBattle);
        changed = true;
      }
    }
    if (changed) {
      _emitFocusIfChanged(
        slotKey,
        focusState.entries.map((e) => e.event).toList(growable: false),
      );
    }
  }

  void _emitFocusCleared({int? slotId}) {
    _lastEmittedFocusSlot = slotId;
    _lastEmittedFocusEvents = const [];
    if (!_activeFocusController.isClosed) {
      _activeFocusController.add(const []);
    }
  }

  bool _sameFocusSignature(List<ScannerEvent> a, List<ScannerEvent> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.pokemonId != y.pokemonId ||
          x.matchedName != y.matchedName ||
          x.formName != y.formName ||
          x.isInactive != y.isInactive ||
          x.isShiny != y.isShiny ||
          x.isAlpha != y.isAlpha ||
          x.encounterCount != y.encounterCount ||
          x.type != y.type) {
        return false;
      }
    }
    return true;
  }

  void _emitFocusIfChanged(int slotKey, List<ScannerEvent> next) {
    final frozen = List<ScannerEvent>.unmodifiable(next);
    if (_lastEmittedFocusSlot == slotKey &&
        _sameFocusSignature(_lastEmittedFocusEvents, frozen)) {
      return;
    }
    _lastEmittedFocusSlot = slotKey;
    _lastEmittedFocusEvents = frozen;
    if (!_activeFocusController.isClosed) {
      _activeFocusController.add(frozen);
    }
  }

  void _handleEmptyZoneBFrame(int slotKey, Duration elapsed) {
    final focusState = _activeFocusBySlot[slotKey];
    if (focusState == null || focusState.entries.isEmpty) return;

    if (elapsed - focusState.lastAnyEnemySeenAt >= emptyFocusTimeout) {
      _activeBattlesBySlot.remove(slotKey);
      _activeFocusBySlot.remove(slotKey);
      if ((_lastEmittedFocusSlot == null || _lastEmittedFocusSlot == slotKey) &&
          _lastEmittedFocusEvents.isNotEmpty) {
        _emitFocusCleared(slotId: slotKey);
      }
      return;
    }

    bool anyChanged = false;
    for (final entry in focusState.entries) {
      if (!entry.isInactive && elapsed - entry.lastSeenAt >= focusGracePeriod) {
        entry.isInactive = true;
        entry.event = entry.event.copyWith(isInactive: true);
        anyChanged = true;
      }
    }
    if (anyChanged) {
      _emitFocusIfChanged(
        slotKey,
        focusState.entries.map((e) => e.event).toList(growable: false),
      );
    }
  }

  String? get _resolvedOcrLanguage {
    final configured = _settings.ocrLanguage;
    return (configured != 'auto' && configured.isNotEmpty)
        ? configured
        : _effectiveOcrLanguage;
  }

  /// Sets the app/Dex fallback game language and updates [matcher]'s active language filter.
  /// If `settings.ocrLanguage` is an explicit override (not `'auto'`), that override wins.
  void setEffectiveOcrLanguage(String? languageCode) {
    _effectiveOcrLanguage = languageCode;
    matcher.setActiveLanguage(_resolvedOcrLanguage);
  }

  /// Sets the target-Dex Pokémon ID whitelist. When `settings.dexFilterMode` is
  /// [ScannerDexFilterMode.off], the matcher stays unfiltered while remembering
  /// [allowedIds] so toggling the filter back on takes effect immediately.
  void setAllowedPokemonIds(Set<int>? allowedIds) {
    _targetDexAllowedPokemonIds =
        allowedIds == null ? null : Set<int>.unmodifiable(allowedIds);
    _syncMatcherAllowedPokemonIds();
  }

  void _syncMatcherAllowedPokemonIds() {
    if (_settings.dexFilterMode == ScannerDexFilterMode.off) {
      matcher.setAllowedPokemonIds(null);
    } else {
      matcher.setAllowedPokemonIds(_targetDexAllowedPokemonIds);
    }
  }

  /// Updates current settings dynamically.
  void updateSettings(ScannerSettings newSettings) {
    _settings = newSettings;
    _syncEngineCustomPatterns();
    setEffectiveOcrLanguage(_effectiveOcrLanguage);
    _syncMatcherAllowedPokemonIds();
  }

  /// Attaches a [ScannerSource] to receive continuous OCR text frames.
  void bindSource(ScannerSource source) {
    _sourceSub?.cancel();
    _focusSourceSub?.cancel();
    _routeSourceSub?.cancel();
    _multiSourceSub?.cancel();
    _source = source;
    _sourceSub = _source!.textStream.listen((text) {
      processFrameText(text, encounterOnly: false, allowMultiEncounter: true)
          .catchError((Object e, StackTrace st) {
        debugPrint('ScannerCoordinator bindSource error: $e');
        return const <ScannerEvent>[];
      });
    });
    if (source is DualZoneScannerSource) {
      _focusSourceSub = source.focusTextStream.listen((text) {
        processFrameText(text, encounterOnly: true, allowMultiEncounter: true)
            .catchError((Object e, StackTrace st) {
          debugPrint('ScannerCoordinator bindSource focus error: $e');
          return const <ScannerEvent>[];
        });
      });
    }
    if (source is RouteZoneScannerSource) {
      _routeSourceSub = source.routeTextStream.listen((text) {
        processRouteText(text, passiveMode: false);
      });
    }
    if (source is MultiInstanceScannerSource) {
      _multiSourceSub = source.multiInstanceTextStream.listen((emission) {
        processFrameText(
          emission.rawText,
          encounterOnly: emission.encounterOnly,
          allowMultiEncounter: true,
          instanceIndex: emission.slotId,
          instanceColorHex: emission.colorHex,
        ).catchError((Object e, StackTrace st) {
          debugPrint('ScannerCoordinator bindSource multi error: $e');
          return const <ScannerEvent>[];
        });
      });
    }
  }

  /// Explicitly binds a dedicated Zone B opponent-HUD text stream (`encounterOnly: true`).
  void bindFocusStream(Stream<String> focusStream) {
    _focusSourceSub?.cancel();
    _focusSourceSub = focusStream.listen((text) {
      processFrameText(text, encounterOnly: true, allowMultiEncounter: true)
          .catchError((Object e, StackTrace st) {
        debugPrint('ScannerCoordinator bindFocusStream error: $e');
        return const <ScannerEvent>[];
      });
    });
  }

  /// Starts the connected scanner source.
  Future<void> start() async {
    if (_source != null && !_source!.isRunning) {
      await _source!.start();
    }
  }

  /// Stops the connected scanner source.
  Future<void> stop() async {
    if (_source != null && _source!.isRunning) {
      await _source!.stop();
    }
  }

  /// Analyzes [rawText] and returns the first emitted event, or `null`.
  Future<ScannerEvent?> processText(String rawText) async {
    final emitted = await processFrameText(
      rawText,
      encounterOnly: false,
      allowMultiEncounter: true,
    );
    return emitted.firstOrNull;
  }

  /// Analyzes [rawText] for single or multi-Pokémon encounters, enforces
  /// `ignoredPokemonIds` starter/team protection, single-screen battle-state deduplication,
  /// and per-ID cooldowns, and emits focus/event streams.
  Future<List<ScannerEvent>> processFrameText(
    String rawText, {
    bool encounterOnly = false,
    bool allowMultiEncounter = true,
    int? instanceIndex,
    int? instanceColorHex,
  }) {
    if (_eventsController.isClosed) {
      return Future.value(const []);
    }

    final slotKey = instanceIndex ?? 0;
    final req = _PendingScanRequest(
      rawText: rawText,
      encounterOnly: encounterOnly,
      allowMultiEncounter: allowMultiEncounter,
      instanceIndex: instanceIndex,
      instanceColorHex: instanceColorHex,
      slotKey: slotKey,
    );

    if (_isProcessingQueue) {
      int slotPendingCount = 0;
      for (final item in _pendingQueue) {
        if (item.slotKey == slotKey) slotPendingCount++;
      }
      while (slotPendingCount >= _maxPendingPerSlot) {
        final oldestIdx =
            _pendingQueue.indexWhere((item) => item.slotKey == slotKey);
        if (oldestIdx < 0) break;
        final dropped = _pendingQueue.removeAt(oldestIdx);
        slotPendingCount--;
        _droppedFramesCount++;
        if (!dropped.completer.isCompleted) {
          dropped.completer.complete(const []);
        }
      }
      _pendingQueue.add(req);
      return req.completer.future;
    }

    _isProcessingQueue = true;
    _drainQueueWithInitial(req);
    return req.completer.future;
  }

  Future<void> _drainQueueWithInitial(_PendingScanRequest initial) async {
    _PendingScanRequest? current = initial;
    try {
      while (current != null) {
        try {
          final result = await _processFrameTextSerialized(
            current.rawText,
            encounterOnly: current.encounterOnly,
            allowMultiEncounter: current.allowMultiEncounter,
            instanceIndex: current.instanceIndex,
            instanceColorHex: current.instanceColorHex,
          );
          if (!current.completer.isCompleted) {
            current.completer.complete(result);
          }
        } catch (e, st) {
          if (!current.completer.isCompleted) {
            current.completer.completeError(e, st);
          }
        }
        current = _pendingQueue.isNotEmpty ? _pendingQueue.removeAt(0) : null;
      }
    } finally {
      _isProcessingQueue = false;
    }
  }

  Future<List<ScannerEvent>> _processFrameTextSerialized(
    String rawText, {
    bool encounterOnly = false,
    bool allowMultiEncounter = true,
    int? instanceIndex,
    int? instanceColorHex,
  }) async {
    final now = DateTime.now();
    final elapsed = _currentElapsed;
    final battleSlotKey = instanceIndex ?? 0;

    if (rawText.trim().isEmpty) {
      if (encounterOnly) {
        _handleEmptyZoneBFrame(battleSlotKey, elapsed);
      }
      return const [];
    }

    final battleCue = engine.detectBattleCue(rawText);
    final eggHatchCue = engine.detectEggHatchCue(rawText);
    final resetCue = engine.detectResetCue(rawText);

    if (!_cueController.isClosed) {
      _cueController.add(
        ScannerCueSignal(
          slotId: battleSlotKey,
          rawText: rawText,
          battleCue: battleCue,
          eggHatchCue: eggHatchCue,
          resetCue: resetCue,
        ),
      );
    }

    if (resetCue != ResetCue.none) {
      clearBattleState(battleSlotKey);
    }

    if (battleCue == BattleCue.battleEnded) {
      final isSingleFaint = engine.isSingleFaintCue(rawText);
      final focusState = _activeFocusBySlot[battleSlotKey];
      final activeCount =
          focusState?.entries.where((e) => !e.isInactive).length ?? 0;
      if (focusState != null &&
          focusState.entries.length > 1 &&
          activeCount >= 1 &&
          isSingleFaint) {
        if (_isTrainerBattleActive(battleSlotKey, elapsed)) {
          _activeTrainerBattleBySlot[battleSlotKey] = elapsed;
        }
        final faintedName = engine.extractFaintedPokemonName(rawText);
        int? faintedId;
        if (faintedName != null) {
          faintedId = matcher.match(faintedName)?.pokemonId;
        }
        bool matchedEntry = false;
        if (faintedId != null) {
          for (final entry in focusState.entries) {
            if (entry.event.pokemonId == faintedId && !entry.isInactive) {
              entry.isInactive = true;
              entry.explicitlyInactivatedAt = elapsed;
              entry.event = entry.event.copyWith(isInactive: true);
              matchedEntry = true;
              break;
            }
          }
        }
        if (matchedEntry) {
          final remainingActive =
              focusState.entries.where((e) => !e.isInactive).length;
          if (remainingActive > 0) {
            _emitFocusIfChanged(
              battleSlotKey,
              focusState.entries.map((e) => e.event).toList(growable: false),
            );
            return const [];
          }
        } else {
          // Single faint cue in multi-battle without exact slot match: do not wipe the whole battle prematurely.
          return const [];
        }
      }

      if (isSingleFaint) {
        if (_isTrainerBattleActive(battleSlotKey, elapsed)) {
          _activeTrainerBattleBySlot[battleSlotKey] = elapsed;
        }
      } else {
        _activeTrainerBattleBySlot.remove(battleSlotKey);
      }
      _activeBattlesBySlot.remove(battleSlotKey);
      _activeFocusBySlot.remove(battleSlotKey);
      _emitFocusCleared(slotId: battleSlotKey);
      return const [];
    }
    if (battleCue == BattleCue.battleMenu &&
        _activeBattlesBySlot.containsKey(battleSlotKey)) {
      if (_isTrainerBattleActive(battleSlotKey, elapsed)) {
        _activeTrainerBattleBySlot[battleSlotKey] = elapsed;
      }
      final active = _activeBattlesBySlot[battleSlotKey]!;
      _activeBattlesBySlot[battleSlotKey] = (
        speciesIds: active.speciesIds,
        fallbackKey: active.fallbackKey,
        lastSeenAt: elapsed,
        eventType: active.eventType,
      );
      return const [];
    }

    if (!encounterOnly && engine.detectTrainerChallengeCue(rawText)) {
      _activeTrainerBattleBySlot[battleSlotKey] = elapsed;
      _upgradeActiveFocusToTrainerBattle(battleSlotKey);
    }

    final slotFilter = _slotCustomPatternFilter;
    final parseResult = engine.parse(
      rawText,
      role: encounterOnly
          ? OcrScanRole.enemyHudFocusOnly
          : OcrScanRole.dialogueAndCatch,
      customPatternFilter: slotFilter == null
          ? null
          : (patternId) => slotFilter(battleSlotKey, patternId),
    );
    if (parseResult == null) {
      if (battleCue == BattleCue.none &&
          eggHatchCue == EggHatchCue.none &&
          resetCue == ResetCue.none) {
        processRouteText(rawText, passiveMode: true);
      }
      if (encounterOnly) {
        _handleEmptyZoneBFrame(battleSlotKey, elapsed);
      }
      return const [];
    }

    final trainerContextActive = _isTrainerBattleActive(battleSlotKey, elapsed);
    late final ScannerEventType effectiveType;
    if (encounterOnly) {
      effectiveType = trainerContextActive
          ? ScannerEventType.trainerBattle
          : ScannerEventType.encounter;
      if (trainerContextActive) {
        _activeTrainerBattleBySlot[battleSlotKey] = elapsed;
      }
    } else {
      effectiveType = parseResult.type;
      if (effectiveType == ScannerEventType.trainerBattle) {
        _activeTrainerBattleBySlot[battleSlotKey] = elapsed;
        _upgradeActiveFocusToTrainerBattle(battleSlotKey);
      } else if (effectiveType == ScannerEventType.encounter) {
        _activeTrainerBattleBySlot.remove(battleSlotKey);
      }
    }

    if (effectiveType == ScannerEventType.evolved && !_settings.trackEvolutions) {
      return const [];
    }

    final isShiny = _settings.detectShinies && parseResult.isShiny;
    final isAlpha = _settings.detectAlphas && parseResult.isAlpha;

    // Multi-encounter / Zone B resolution
    if (allowMultiEncounter &&
        (encounterOnly || parseResult.isMultiEncounter)) {
      final orderedIds = <int>[];
      final bestById = <int, FuzzyMatchResult>{};
      final countsById = <int, int>{};
      final hintsById = <int, List<String?>>{};

      void recordCandidate(
        FuzzyMatchResult hit,
        int addCount, {
        String? formHint,
      }) {
        final existing = bestById[hit.pokemonId];
        if (existing == null) {
          orderedIds.add(hit.pokemonId);
          bestById[hit.pokemonId] = hit;
          countsById[hit.pokemonId] = addCount;
        } else {
          if (hit.confidence > existing.confidence) {
            bestById[hit.pokemonId] = hit;
          }
          countsById[hit.pokemonId] =
              (countsById[hit.pokemonId] ?? 1) + addCount;
        }
        final occHints = hintsById.putIfAbsent(hit.pokemonId, () => <String?>[]);
        for (int i = 0; i < addCount; i++) {
          occHints.add(
            formHint != null && formHint.isNotEmpty ? formHint : null,
          );
        }
      }

      if (parseResult.extractedPokemonNames.isNotEmpty) {
        for (int nameIdx = 0;
            nameIdx < parseResult.extractedPokemonNames.length;
            nameIdx++) {
          final rawName = parseResult.extractedPokemonNames[nameIdx];
          final perNameHint =
              nameIdx < parseResult.extractedPokemonFormHints.length
                  ? parseResult.extractedPokemonFormHints[nameIdx]
                  : parseResult.formHintsByName[rawName.toLowerCase()];
          final direct =
              matcher.matchTopK(rawName, limit: 1, threshold: 0.72).firstOrNull;
          if (direct != null) {
            recordCandidate(direct, 1, formHint: perNameHint);
          } else {
            final lineHits = matcher.matchAllWithCounts(
              rawName,
              maxPokemon: 5,
              threshold: encounterOnly ? 0.72 : 0.76,
            );
            for (final entry in lineHits) {
              recordCandidate(
                entry.match,
                entry.count,
                formHint: perNameHint,
              );
            }
          }
        }
      }

      if (orderedIds.isEmpty) {
        final tokenMatches = matcher.matchAllWithCounts(
          parseResult.extractedPokemonName,
          maxPokemon: 5,
          threshold: encounterOnly ? 0.72 : 0.76,
        );
        for (final entry in tokenMatches) {
          recordCandidate(entry.match, entry.count);
        }
      }

      // Filter ignored starter/team Pokémon
      final filteredIds = orderedIds
          .where((id) => !_settings.ignoredPokemonIds.contains(id))
          .toList();
      if (filteredIds.isEmpty) {
        if (battleCue == BattleCue.none &&
            eggHatchCue == EggHatchCue.none &&
            resetCue == ResetCue.none) {
          processRouteText(rawText, passiveMode: true);
        }
        if (encounterOnly) {
          _handleEmptyZoneBFrame(battleSlotKey, elapsed);
        }
        return const [];
      }

      final newlyEmitted = <ScannerEvent>[];
      final zoneTag = instanceIndex != null
          ? 'inst_$instanceIndex'
          : (encounterOnly ? 'hud' : 'dlg');

      final filteredIdSet = filteredIds.toSet();
      final activeBattle = _activeBattlesBySlot[battleSlotKey];
      final battleValid = activeBattle != null &&
          elapsed - activeBattle.lastSeenAt < _battleTimeout;
      final sharesAnySpecies = battleValid &&
          activeBattle.eventType == effectiveType &&
          activeBattle.speciesIds.intersection(filteredIdSet).isNotEmpty;
      final alreadySeenInBattle =
          sharesAnySpecies ? activeBattle.speciesIds : <int>{};

      final eventsByPid = <int, ScannerEvent>{};
      final slotEventsByPid = <int, List<ScannerEvent>>{};
      for (final pid in filteredIds) {
        final match = bestById[pid]!;
        final count = countsById[pid] ?? 1;
        final occHints = hintsById[pid] ?? const <String?>[];
        final hasScopedHints = parseResult.formHintsByName.isNotEmpty ||
            occHints.any((h) => h != null && h.isNotEmpty);
        final isSmartMatch =
            parseResult.isSmartSearchFallback || match.confidence < 1.0;

        final resolvedByHint = <String?, ResolvedFormResult?>{};
        final slotEvents = <ScannerEvent>[];
        ResolvedFormResult? primaryForm;
        for (int c = 0; c < count; c++) {
          final hint = c < occHints.length ? occHints[c] : null;
          final ResolvedFormResult? resolvedForm;
          if (resolvedByHint.containsKey(hint)) {
            resolvedForm = resolvedByHint[hint];
          } else {
            resolvedForm = await _resolveFormFor(
              match.pokemonId,
              parseResult,
              overrideFormHint: hasScopedHints,
              formHintOverride: hint,
            );
            resolvedByHint[hint] = resolvedForm;
          }
          if (c == 0) {
            primaryForm = resolvedForm;
          }
          slotEvents.add(
            ScannerEvent(
              type: effectiveType,
              pokemonId: match.pokemonId,
              rawText: rawText,
              matchedName: match.canonicalName,
              isShiny: isShiny,
              gender: parseResult.gender,
              isAlpha: isAlpha,
              confidence: match.confidence,
              timestamp: now,
              languageCode: parseResult.detectedLanguage,
              alternatives: [match],
              isSmartMatch: isSmartMatch,
              instanceIndex: instanceIndex,
              instanceColorHex: instanceColorHex,
              encounterCount: 1,
              matchedCustomPatternId: parseResult.matchedCustomPatternId,
              formName: resolvedForm?.formName,
              formImageId: resolvedForm?.imageId,
              formDetectionSource: resolvedForm?.source,
            ),
          );
        }
        slotEventsByPid[pid] = slotEvents;

        final event = ScannerEvent(
          type: effectiveType,
          pokemonId: match.pokemonId,
          rawText: rawText,
          matchedName: match.canonicalName,
          isShiny: isShiny,
          gender: parseResult.gender,
          isAlpha: isAlpha,
          confidence: match.confidence,
          timestamp: now,
          languageCode: parseResult.detectedLanguage,
          alternatives: [match],
          isSmartMatch: isSmartMatch,
          instanceIndex: instanceIndex,
          instanceColorHex: instanceColorHex,
          encounterCount: count,
          matchedCustomPatternId: parseResult.matchedCustomPatternId,
          formName: primaryForm?.formName,
          formImageId: primaryForm?.imageId,
          formDetectionSource: primaryForm?.source,
        );
        eventsByPid[pid] = event;

        if (effectiveType.isBattleEncounterEvent &&
            !isShiny &&
            alreadySeenInBattle.contains(match.pokemonId)) {
          continue;
        }

        final duplicateKey =
            '${zoneTag}_${effectiveType.name}_${match.pokemonId}_$isShiny';
        final prevTime = _recentEmittedAt[duplicateKey];
        if (prevTime == null ||
            elapsed - prevTime >= _duplicateCooldown) {
          _recentEmittedAt[duplicateKey] = elapsed;
          if (_recentEmittedAt.length > 256) {
            _recentEmittedAt.removeWhere(
              (_, ts) => elapsed - ts >= _duplicateCooldown,
            );
          }
          newlyEmitted.add(event);
        }
      }

      late final List<ScannerEvent> focusGroup;
      if (effectiveType.isBattleEncounterEvent) {
        final existingFocus = _activeFocusBySlot[battleSlotKey];
        final existingIds = existingFocus?.entries
                .map((e) => e.event.pokemonId)
                .whereType<int>()
                .toSet() ??
            const <int>{};
        final focusSharesSpecies = existingFocus != null &&
            existingIds.intersection(filteredIdSet).isNotEmpty &&
            elapsed - existingFocus.lastAnyEnemySeenAt < _battleTimeout;

        if (focusSharesSpecies) {
          existingFocus.lastAnyEnemySeenAt = elapsed;
          final remainingEventsByPid = <int, List<ScannerEvent>>{
            for (final pid in filteredIds)
              pid: List<ScannerEvent>.from(slotEventsByPid[pid]!),
          };
          final matchedIndices = <int>{};

          ScannerEvent? takeExactForm(int pid, String? formName) {
            final list = remainingEventsByPid[pid];
            if (list == null || list.isEmpty) return null;
            final idx = list.indexWhere((e) => e.formName == formName);
            if (idx < 0) return null;
            return list.removeAt(idx);
          }

          ScannerEvent? takeFirst(int pid) {
            final list = remainingEventsByPid[pid];
            if (list == null || list.isEmpty) return null;
            return list.removeAt(0);
          }

          // Pass 1a: Refresh active entries matching exact (pid, formName) first
          // to preserve slot order and avoid form-swapping flicker on OCR reorder.
          for (int i = 0; i < existingFocus.entries.length; i++) {
            final entry = existingFocus.entries[i];
            final pid = entry.event.pokemonId;
            if (!entry.isInactive && pid != null) {
              final nextEv = takeExactForm(pid, entry.event.formName);
              if (nextEv != null) {
                entry.event = nextEv.copyWith(encounterCount: 1, isInactive: false);
                entry.lastSeenAt = elapsed;
                entry.isInactive = false;
                entry.explicitlyInactivatedAt = null;
                matchedIndices.add(i);
              }
            }
          }

          // Pass 1b: Refresh remaining unmatched active entries for same species
          for (int i = 0; i < existingFocus.entries.length; i++) {
            if (matchedIndices.contains(i)) continue;
            final entry = existingFocus.entries[i];
            final pid = entry.event.pokemonId;
            if (!entry.isInactive && pid != null) {
              final nextEv = takeFirst(pid);
              if (nextEv != null) {
                entry.event = nextEv.copyWith(encounterCount: 1, isInactive: false);
                entry.lastSeenAt = elapsed;
                entry.isInactive = false;
                entry.explicitlyInactivatedAt = null;
                matchedIndices.add(i);
              }
            }
          }

          // Pass 2: Reactivate eligible (non-locked) inactive entries for same species
          for (int i = 0; i < existingFocus.entries.length; i++) {
            if (matchedIndices.contains(i)) continue;
            final entry = existingFocus.entries[i];
            final pid = entry.event.pokemonId;
            if (entry.isInactive && pid != null) {
              final lockedInactive = entry.explicitlyInactivatedAt != null &&
                  elapsed - entry.explicitlyInactivatedAt! < focusGracePeriod;
              if (!lockedInactive) {
                final nextEv = takeExactForm(pid, entry.event.formName) ??
                    takeFirst(pid);
                if (nextEv != null) {
                  entry.event = nextEv.copyWith(encounterCount: 1, isInactive: false);
                  entry.lastSeenAt = elapsed;
                  entry.isInactive = false;
                  entry.explicitlyInactivatedAt = null;
                  matchedIndices.add(i);
                }
              }
            }
          }

          // Pass 3: Age out unmatched active entries past grace period
          for (int i = 0; i < existingFocus.entries.length; i++) {
            if (matchedIndices.contains(i)) continue;
            final entry = existingFocus.entries[i];
            if (!entry.isInactive &&
                elapsed - entry.lastSeenAt >= focusGracePeriod) {
              entry.isInactive = true;
              entry.event = entry.event.copyWith(isInactive: true);
            }
          }

          // Pass 4: Insert newly appearing or additional occurrences (max 5 slots)
          for (final pid in filteredIds) {
            final remainingEvents = remainingEventsByPid[pid];
            if (remainingEvents == null || remainingEvents.isEmpty) continue;

            // Do not spawn extra duplicate slots while a fainted/caught copy
            // of the same species is still within its explicit inactive lock.
            final lockedSamePid = existingFocus.entries
                .where(
                  (e) =>
                      e.event.pokemonId == pid &&
                      e.isInactive &&
                      e.explicitlyInactivatedAt != null &&
                      elapsed - e.explicitlyInactivatedAt! < focusGracePeriod,
                )
                .length;
            if (lockedSamePid > 0) {
              final skip = lockedSamePid < remainingEvents.length
                  ? lockedSamePid
                  : remainingEvents.length;
              remainingEvents.removeRange(0, skip);
              if (remainingEvents.isEmpty) continue;
            }

            for (final rawSlotEvent in remainingEvents) {
              final slotEvent = rawSlotEvent.copyWith(
                encounterCount: 1,
                isInactive: false,
              );
              int inactiveIdx = existingFocus.entries.indexWhere(
                (e) =>
                    e.isInactive &&
                    e.event.pokemonId != pid &&
                    (e.explicitlyInactivatedAt == null ||
                        elapsed - e.explicitlyInactivatedAt! >=
                            focusGracePeriod),
              );
              if (inactiveIdx < 0) {
                inactiveIdx = existingFocus.entries.indexWhere(
                  (e) => e.isInactive && e.event.pokemonId != pid,
                );
              }
              if (inactiveIdx < 0) {
                inactiveIdx = existingFocus.entries.indexWhere(
                  (e) =>
                      e.isInactive &&
                      (e.explicitlyInactivatedAt == null ||
                          elapsed - e.explicitlyInactivatedAt! >=
                              focusGracePeriod),
                );
              }
              if (inactiveIdx >= 0) {
                existingFocus.entries[inactiveIdx] = _TrackedFocusEntry(
                  event: slotEvent,
                  lastSeenAt: elapsed,
                  isInactive: false,
                );
              } else if (existingFocus.entries.length < 5) {
                existingFocus.entries.add(
                  _TrackedFocusEntry(
                    event: slotEvent,
                    lastSeenAt: elapsed,
                    isInactive: false,
                  ),
                );
              }
            }
          }
          focusGroup = existingFocus.entries
              .map((e) => e.event)
              .toList(growable: false);
        } else {
          final freshState = _ActiveFocusState(lastAnyEnemySeenAt: elapsed);
          for (final pid in filteredIds) {
            for (final slotEvent in slotEventsByPid[pid]!) {
              if (freshState.entries.length >= 5) break;
              freshState.entries.add(
                _TrackedFocusEntry(
                  event: slotEvent,
                  lastSeenAt: elapsed,
                ),
              );
            }
          }
          _activeFocusBySlot[battleSlotKey] = freshState;
          focusGroup = freshState.entries
              .map((e) => e.event)
              .toList(growable: false);
        }

        final updatedSet = <int>{...alreadySeenInBattle, ...filteredIdSet};
        _activeBattlesBySlot[battleSlotKey] = (
          speciesIds: updatedSet,
          fallbackKey: updatedSet.join(','),
          lastSeenAt: elapsed,
          eventType: effectiveType,
        );
      } else {
        final expanded = <ScannerEvent>[];
        for (final pid in filteredIds) {
          for (final slotEvent in slotEventsByPid[pid]!) {
            if (expanded.length >= 5) break;
            expanded.add(slotEvent);
          }
        }
        focusGroup = expanded;
        if (effectiveType == ScannerEventType.caught) {
          _activeBattlesBySlot.remove(battleSlotKey);
          _activeFocusBySlot.remove(battleSlotKey);
        }
      }

      if (focusGroup.isNotEmpty) {
        _emitFocusIfChanged(battleSlotKey, focusGroup);
      }

      final upgradedFromActiveWildIds = (effectiveType == ScannerEventType.trainerBattle &&
              activeBattle != null &&
              activeBattle.eventType == ScannerEventType.encounter &&
              battleValid)
          ? activeBattle.speciesIds
          : const <int>{};

      for (final event in newlyEmitted) {
        final isUpgradedSpecies = event.pokemonId != null &&
            upgradedFromActiveWildIds.contains(event.pokemonId);
        if (!isUpgradedSpecies || isShiny) {
          await _dispatchFeedback(event, isShiny);
        }
        if (!_eventsController.isClosed) {
          _eventsController.add(event);
        }
      }
      return List.unmodifiable(newlyEmitted.isNotEmpty ? newlyEmitted : focusGroup);
    }

    final isResetEventType = effectiveType == ScannerEventType.softReset ||
        effectiveType == ScannerEventType.customReset;

    // Single Pokémon resolution path
    List<FuzzyMatchResult> candidates = const [];
    if (!isResetEventType) {
      final isStrictAcquisition = effectiveType == ScannerEventType.gift ||
          effectiveType == ScannerEventType.trade;
      final matchThreshold = isStrictAcquisition ? 0.85 : 0.72;
      if (parseResult.isSmartSearchFallback) {
        candidates = matcher.matchTokensFromLine(
          parseResult.extractedPokemonName,
          limit: 3,
          threshold: matchThreshold,
        );
        if (candidates.isEmpty) {
          return const [];
        }
      } else {
        candidates = matcher.matchTopK(
          parseResult.extractedPokemonName,
          limit: 3,
          threshold: matchThreshold,
        );
        if (!isStrictAcquisition &&
            candidates.isEmpty &&
            parseResult.extractedPokemonName.contains(' ')) {
          candidates = matcher.matchTokensFromLine(
            parseResult.extractedPokemonName,
            limit: 3,
            threshold: matchThreshold,
          );
        }
      }

      // Filter out any ignored starter/team candidate. In single-encounter mode,
      // if the top match itself is ignored, suppress instead of falling back to #2.
      if (!parseResult.isSmartSearchFallback &&
          candidates.isNotEmpty &&
          _settings.ignoredPokemonIds.contains(candidates.first.pokemonId)) {
        return const [];
      }
      candidates = candidates
          .where((c) => !_settings.ignoredPokemonIds.contains(c.pokemonId))
          .toList();

      final matchCheck = candidates.isNotEmpty ? candidates.first : null;
      if (matchCheck == null && candidates.isEmpty) {
        // Check if an ignored exact name triggered this event cleanly -> block it
        final directCheck = matcher.match(parseResult.extractedPokemonName);
        if (directCheck != null &&
            _settings.ignoredPokemonIds.contains(directCheck.pokemonId)) {
          return const [];
        }
      }
    }

    final match = candidates.isNotEmpty ? candidates.first : null;
    final pokemonId = match?.pokemonId;
    if (!isResetEventType &&
        matcher.allowedPokemonIds != null &&
        pokemonId == null) {
      return const [];
    }
    if ((effectiveType == ScannerEventType.gift ||
            effectiveType == ScannerEventType.trade) &&
        pokemonId == null) {
      return const [];
    }
    if (!isResetEventType &&
        pokemonId != null &&
        _settings.ignoredPokemonIds.contains(pokemonId)) {
      return const [];
    }

    final matchedName = match?.canonicalName ?? parseResult.extractedPokemonName;
    final confidence = match?.confidence ?? parseResult.confidence;
    final isSmartMatch =
        parseResult.isSmartSearchFallback ||
        (match != null && match.confidence < 1.0);

    // Resolve pre-evolution for evolution events
    int? preEvoId;
    String? preEvoName;
    if (effectiveType == ScannerEventType.evolved &&
        parseResult.extractedPreEvolutionName != null) {
      final preMatch = matcher.match(
        parseResult.extractedPreEvolutionName!,
        ignoreAllowedIds: true,
      );
      preEvoId = preMatch?.pokemonId;
      preEvoName = preMatch?.canonicalName ?? parseResult.extractedPreEvolutionName;
    }

    final activeFocusState = _activeFocusBySlot[battleSlotKey];
    final hasActiveMultiBattle =
        activeFocusState != null && activeFocusState.entries.length > 1;

    final singleSpeciesKey = (pokemonId ?? matchedName).toString();
    final activeSingleBattle = _activeBattlesBySlot[battleSlotKey];
    bool upgradedFromActiveWild = false;
    if (effectiveType.isBattleEncounterEvent) {
      final sameId = pokemonId != null &&
          activeSingleBattle != null &&
          activeSingleBattle.speciesIds.contains(pokemonId);
      final sameFallback = activeSingleBattle != null &&
          activeSingleBattle.fallbackKey == singleSpeciesKey;
      final isWithinBattleTimeout = activeSingleBattle != null &&
          elapsed - activeSingleBattle.lastSeenAt < _battleTimeout;
      if (!isShiny &&
          activeSingleBattle != null &&
          activeSingleBattle.eventType == effectiveType &&
          (sameId || sameFallback) &&
          isWithinBattleTimeout) {
        _activeBattlesBySlot[battleSlotKey] = (
          speciesIds: activeSingleBattle.speciesIds,
          fallbackKey: activeSingleBattle.fallbackKey,
          lastSeenAt: elapsed,
          eventType: activeSingleBattle.eventType,
        );
        return const [];
      }
      upgradedFromActiveWild = effectiveType == ScannerEventType.trainerBattle &&
          activeSingleBattle != null &&
          activeSingleBattle.eventType == ScannerEventType.encounter &&
          isWithinBattleTimeout &&
          (sameId || sameFallback);
      if (!hasActiveMultiBattle) {
        _activeBattlesBySlot[battleSlotKey] = (
          speciesIds: pokemonId != null ? {pokemonId} : <int>{},
          fallbackKey: singleSpeciesKey,
          lastSeenAt: elapsed,
          eventType: effectiveType,
        );
      }
    } else if (effectiveType.isAcquisitionEvent) {
      _activeTrainerBattleBySlot.remove(battleSlotKey);
      if (!hasActiveMultiBattle) {
        _activeBattlesBySlot.remove(battleSlotKey);
      }
    }

    final duplicateKey =
        '${instanceIndex ?? 'dlg'}_${effectiveType.name}_${pokemonId ?? matchedName}_$isShiny';
    final prevTime = _recentEmittedAt[duplicateKey];
    if (prevTime != null && elapsed - prevTime < _duplicateCooldown) {
      return const [];
    }
    _recentEmittedAt[duplicateKey] = elapsed;
    if (_recentEmittedAt.length > 256) {
      _recentEmittedAt.removeWhere(
        (_, ts) => elapsed - ts >= _duplicateCooldown,
      );
    }

    final resolvedForm = await _resolveFormFor(pokemonId, parseResult);
    final event = ScannerEvent(
      type: effectiveType,
      pokemonId: pokemonId,
      rawText: rawText,
      matchedName: matchedName,
      isShiny: isShiny,
      gender: parseResult.gender,
      isAlpha: isAlpha,
      preEvolutionId: preEvoId,
      preEvolutionName: preEvoName,
      confidence: confidence,
      timestamp: now,
      languageCode: parseResult.detectedLanguage,
      alternatives: candidates,
      isSmartMatch: isSmartMatch,
      instanceIndex: instanceIndex,
      instanceColorHex: instanceColorHex,
      matchedCustomPatternId: parseResult.matchedCustomPatternId,
      formName: resolvedForm?.formName,
      formImageId: resolvedForm?.imageId,
      formDetectionSource: resolvedForm?.source,
    );

    final isResetEvent = effectiveType == ScannerEventType.softReset ||
        effectiveType == ScannerEventType.customReset;
    bool eventEmitted = false;

    if (!isResetEvent) {
      if (hasActiveMultiBattle && effectiveType.isBattleEncounterEvent) {
        // Protect active Zone-B multi-battle focus against Zone-A single-encounter overwrite
      } else if (hasActiveMultiBattle &&
          effectiveType == ScannerEventType.caught) {
        bool markedInactive = false;
        if (pokemonId != null) {
          for (final entry in activeFocusState.entries) {
            if (entry.event.pokemonId == pokemonId && !entry.isInactive) {
              entry.isInactive = true;
              entry.explicitlyInactivatedAt = elapsed;
              entry.event = entry.event.copyWith(isInactive: true);
              markedInactive = true;
              break;
            }
          }
        }
        final remainingActive =
            activeFocusState.entries.where((e) => !e.isInactive).length;
        if (markedInactive && remainingActive > 0) {
          _emitFocusIfChanged(
            battleSlotKey,
            activeFocusState.entries.map((e) => e.event).toList(growable: false),
          );
        } else {
          _activeBattlesBySlot.remove(battleSlotKey);
          _activeFocusBySlot.remove(battleSlotKey);
          if (!_eventsController.isClosed) {
            _eventsController.add(event);
          }
          eventEmitted = true;
          _emitFocusCleared(slotId: battleSlotKey);
        }
      } else {
        final singleState = _ActiveFocusState(lastAnyEnemySeenAt: elapsed)
          ..entries.add(
            _TrackedFocusEntry(event: event, lastSeenAt: elapsed),
          );
        _activeFocusBySlot[battleSlotKey] = singleState;
        _emitFocusIfChanged(battleSlotKey, [event]);
      }

      if (!upgradedFromActiveWild || isShiny) {
        await _dispatchFeedback(event, isShiny);
      }
    }

    if (!eventEmitted && !_eventsController.isClosed) {
      _eventsController.add(event);
    }

    return [event];
  }

  Future<void> _dispatchFeedback(ScannerEvent event, bool isShiny) async {
    if (!(_settings.playAudioFeedback || _settings.playHapticFeedback)) {
      return;
    }
    if (_suppressEncounterFeedback &&
        (event.type.isBattleEncounterEvent ||
            event.type == ScannerEventType.shinyDetected ||
            (isShiny && !event.type.isAcquisitionEvent))) {
      return;
    }
    if (isShiny) {
      await _feedback.onShiny(event);
    }
    switch (event.type) {
      case ScannerEventType.caught:
      case ScannerEventType.gift:
      case ScannerEventType.trade:
        await _feedback.onCaught(event);
        break;
      case ScannerEventType.encounter:
      case ScannerEventType.trainerBattle:
        await _feedback.onEncounter(event);
        break;
      case ScannerEventType.evolved:
        await _feedback.onEvolved(event);
        break;
      default:
        break;
    }
  }

  /// Disposes subscriptions and controllers.
  Future<void> dispose() async {
    for (final pending in _pendingQueue) {
      if (!pending.completer.isCompleted) {
        pending.completer.complete(const []);
      }
    }
    _pendingQueue.clear();
    await _sourceSub?.cancel();
    await _focusSourceSub?.cancel();
    await _routeSourceSub?.cancel();
    await _multiSourceSub?.cancel();
    _sourceSub = null;
    _focusSourceSub = null;
    _routeSourceSub = null;
    _multiSourceSub = null;
    await _eventsController.close();
    await _activeFocusController.close();
    await _cueController.close();
    await _activeRouteController.close();
    await _activeRouteClearableController.close();
  }
}

class _TrackedFocusEntry {
  ScannerEvent event;
  Duration lastSeenAt;
  bool isInactive;
  Duration? explicitlyInactivatedAt;

  _TrackedFocusEntry({
    required this.event,
    required this.lastSeenAt,
    this.isInactive = false,
  });
}

class _ActiveFocusState {
  final List<_TrackedFocusEntry> entries = [];
  Duration lastAnyEnemySeenAt;

  _ActiveFocusState({required this.lastAnyEnemySeenAt});
}

class _PendingScanRequest {
  final String rawText;
  final bool encounterOnly;
  final bool allowMultiEncounter;
  final int? instanceIndex;
  final int? instanceColorHex;
  final int slotKey;
  final Completer<List<ScannerEvent>> completer = Completer<List<ScannerEvent>>();

  _PendingScanRequest({
    required this.rawText,
    required this.encounterOnly,
    required this.allowMultiEncounter,
    required this.instanceIndex,
    required this.instanceColorHex,
    required this.slotKey,
  });
}
