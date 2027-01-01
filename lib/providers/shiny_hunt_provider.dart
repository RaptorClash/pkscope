import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/shiny_hunt.dart';
import '../models/pokemon.dart';
import '../services/database_service.dart';
import '../services/google_drive_sync_service.dart';
import 'dex_provider.dart';

/// Provider managing active and archived shiny hunting sessions.
///
/// Features:
/// * In-memory encounter increments with debounced SQLite and cloud persistence.
/// * Timestamp-anchored persistent stopwatch that continues in background and while closed.
/// * Optional configurable AFK auto-pause (disabled by default) with retroactive checks.
/// * Phase tracking and catch dialog orchestration.
/// * Integration with [DexProvider] via upload and merge hooks.
class ShinyHuntProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const String prefAfkAutoPauseEnabled =
      'shiny_hunt_afk_auto_pause_enabled';
  static const String prefAfkAutoPauseMinutes =
      'shiny_hunt_afk_auto_pause_minutes';
  static const int defaultAfkAutoPauseMinutes = 15;
  static const int minAfkAutoPauseMinutes = 1;
  static const int maxAfkAutoPauseMinutes = 1440;

  /// The database service used to persist hunt entities.
  final DatabaseService db;
  final DateTime Function() _nowProvider;
  List<ShinyHunt> _hunts = [];
  bool _isLoading = true;
  bool _disposed = false;

  // Debouncing & Flush
  final Set<String> _pendingDirtyHuntIds = {};
  final Map<String, int> _loadingManualCountById = {};
  final Map<String, int> _loadingDeltaById = {};
  Timer? _sqliteDebounceTimer;
  Timer? _cloudDebounceTimer;
  DateTime? _scheduledCloudUploadAt;
  Future<void>? _flushInFlight;

  // Persistent Timer & Optional AFK Auto-Pause
  Timer? _oneSecondTimer;
  String? _activeCounterHuntId;
  Set<String> _autoCounterActiveHuntIds = {};
  bool _autoCounterRunningAndUnpaused = false;
  bool _afkPrefsLoaded = false;
  bool _afkAutoPauseEnabled = false;
  int _afkAutoPauseMinutes = defaultAfkAutoPauseMinutes;

  Future<void>? _initFuture;

  /// Future that completes when all hunts are loaded from the database.
  Future<void> get initialized => _initFuture ?? Future.value();

  final bool _enableTimer;
  DexProvider? _attachedDexProvider;

  /// Creates a [ShinyHuntProvider] instance.
  ShinyHuntProvider({
    DatabaseService? databaseService,
    bool enableTimer = true,
    DexProvider? dexProvider,
    DateTime Function()? nowProvider,
  })  : db = databaseService ?? DatabaseService.instance,
        _enableTimer = enableTimer,
        _nowProvider = nowProvider ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
    if (dexProvider != null) {
      attachDexProvider(dexProvider);
    }
    _initFuture = loadHunts();
    if (enableTimer) {
      _startOneSecondTimer();
    }
  }

  DateTime _now() => _nowProvider();

  /// Whether optional AFK auto-pause is currently enabled (default: `false`).
  bool get afkAutoPauseEnabled => _afkAutoPauseEnabled;

  /// Configured AFK auto-pause inactivity timeout in minutes (default: `15`).
  int get afkAutoPauseMinutes => _afkAutoPauseMinutes;

  Future<void> _loadAfkPrefs() async {
    if (_afkPrefsLoaded) return;
    _afkPrefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _afkAutoPauseEnabled = prefs.getBool(prefAfkAutoPauseEnabled) ?? false;
      final savedMinutes =
          prefs.getInt(prefAfkAutoPauseMinutes) ?? defaultAfkAutoPauseMinutes;
      _afkAutoPauseMinutes =
          savedMinutes.clamp(minAfkAutoPauseMinutes, maxAfkAutoPauseMinutes);
    } catch (_) {
      // Keep defaults when SharedPreferences is unavailable (e.g. headless tests)
    }
  }

  /// Updates the optional AFK auto-pause setting and persists it via [SharedPreferences].
  ///
  /// When enabling AFK auto-pause, all currently active hunts have their
  /// `lastInteractionAt` anchored to `now` so they do not pause immediately.
  Future<void> setAfkAutoPause({bool? enabled, int? minutes}) async {
    final wasEnabled = _afkAutoPauseEnabled;
    if (enabled != null) {
      _afkAutoPauseEnabled = enabled;
    }
    if (minutes != null) {
      _afkAutoPauseMinutes =
          minutes.clamp(minAfkAutoPauseMinutes, maxAfkAutoPauseMinutes);
    }

    if (!wasEnabled && _afkAutoPauseEnabled) {
      final now = _now();
      for (final hunt in activeHunts) {
        hunt.startTimer(now: now);
        hunt.lastInteractionAt = now;
        _pendingDirtyHuntIds.add(hunt.id);
      }
      if (_pendingDirtyHuntIds.isNotEmpty) {
        if (!_enableTimer) {
          await flushPendingWrites();
        } else {
          _sqliteDebounceTimer?.cancel();
          _sqliteDebounceTimer = Timer(const Duration(milliseconds: 250), () {
            unawaited(flushPendingWrites().catchError((Object e) {
              debugPrint('ShinyHuntProvider AFK anchor flush error: $e');
            }));
          });
        }
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefAfkAutoPauseEnabled, _afkAutoPauseEnabled);
      await prefs.setInt(prefAfkAutoPauseMinutes, _afkAutoPauseMinutes);
    } catch (_) {}

    _notifySafely();
  }

  /// Attaches a [DexProvider] instance to coordinate cloud upload, merge, restore, and delete hooks.
  void attachDexProvider(DexProvider dexProvider) {
    _attachedDexProvider = dexProvider;
    dexProvider.registerBeforeUploadHook(flushPendingWrites);
    dexProvider.registerBeforeMergeHook(flushPendingWrites);
    dexProvider.registerCloudDataMergedHook(loadHunts);
    dexProvider.registerBeforeFullRestoreHook(discardPendingWrites);
    dexProvider.registerAfterFullRestoreHook(_reloadHuntsAfterFullRestore);
    dexProvider.registerBeforeDexDeletedHook(flushPendingWrites);
    dexProvider.registerAfterDexDeletedHook(loadHunts);
  }

  /// Detaches the currently attached [DexProvider] and removes lifecycle hooks.
  void detachDexProvider() {
    _attachedDexProvider?.unregisterBeforeUploadHook(flushPendingWrites);
    _attachedDexProvider?.unregisterBeforeMergeHook(flushPendingWrites);
    _attachedDexProvider?.unregisterCloudDataMergedHook(loadHunts);
    _attachedDexProvider?.unregisterBeforeFullRestoreHook(discardPendingWrites);
    _attachedDexProvider?.unregisterAfterFullRestoreHook(_reloadHuntsAfterFullRestore);
    _attachedDexProvider?.unregisterBeforeDexDeletedHook(flushPendingWrites);
    _attachedDexProvider?.unregisterAfterDexDeletedHook(loadHunts);
    _attachedDexProvider = null;
  }

  Future<void> _reloadHuntsAfterFullRestore() =>
      loadHunts(replaceInMemory: true);

  bool get isLoading => _isLoading;
  List<ShinyHunt> get hunts => _hunts;

  List<ShinyHunt> get activeHunts =>
      _hunts.where((h) => h.status == 'active' && h.deletedAt == 0).toList();

  List<ShinyHunt> get pausedHunts =>
      _hunts.where((h) => h.status == 'paused' && h.deletedAt == 0).toList();

  List<ShinyHunt> get completedHunts =>
      _hunts.where((h) => h.status == 'completed' && h.deletedAt == 0).toList();

  ShinyHunt? getHuntById(String id) {
    try {
      return _hunts.firstWhere((h) => h.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Returns the ID of the hunt currently linked to the full-screen counter, or null.
  String? get activeCounterHuntId => _activeCounterHuntId;

  /// Sets the currently active hunt ID for the full-screen counter and resets AFK timer.
  void setActiveCounterHunt(String? huntId) {
    _activeCounterHuntId = huntId;
    registerInteraction();
  }

  /// Clears [_activeCounterHuntId] only if it still matches [huntId].
  void clearActiveCounterHunt(String huntId) {
    if (_activeCounterHuntId == huntId) {
      _activeCounterHuntId = null;
    }
  }

  /// Registers hunt IDs actively tracked by a running, unpaused auto-counter so
  /// optional AFK auto-pause does not pause them mid-session.
  void setAutoCounterActiveHunts(
    Set<String> huntIds, {
    required bool isRunningAndUnpaused,
  }) {
    final prevProtected = _autoCounterRunningAndUnpaused
        ? _autoCounterActiveHuntIds
        : const <String>{};
    final nextProtected =
        isRunningAndUnpaused ? Set<String>.from(huntIds) : <String>{};
    _autoCounterActiveHuntIds = nextProtected;
    _autoCounterRunningAndUnpaused = isRunningAndUnpaused;

    final now = _now();
    for (final id in prevProtected.difference(nextProtected)) {
      final hunt = getHuntById(id);
      if (hunt != null && hunt.isActive) {
        hunt.lastInteractionAt = now;
        _pendingDirtyHuntIds.add(id);
      }
    }
    for (final id in nextProtected) {
      final hunt = getHuntById(id);
      if (hunt != null && hunt.isActive) {
        hunt.startTimer(now: now);
        hunt.lastInteractionAt = now;
      }
    }
  }

  /// Records user interaction on the active counter hunt for optional AFK auto-pause.
  void registerInteraction() {
    final activeId = _activeCounterHuntId;
    if (activeId == null) return;
    final hunt = getHuntById(activeId);
    if (hunt != null && hunt.isActive) {
      hunt.lastInteractionAt = _now();
    }
  }

  /// Loads all shiny hunts from SQLite.
  ///
  /// By default (`replaceInMemory: false`), pending dirty writes are flushed first
  /// and unsaved in-memory hunts are merged with the database rows.
  /// Pass `replaceInMemory: true` after a full restore or raw SQLite import to
  /// discard pending writes and replace the in-memory list with exact DB state.
  Future<void> loadHunts({bool replaceInMemory = false}) async {
    if (replaceInMemory) {
      await discardPendingWrites();
    } else if (_pendingDirtyHuntIds.isNotEmpty || _flushInFlight != null) {
      await flushPendingWrites();
    }
    _loadingManualCountById.clear();
    _loadingDeltaById.clear();
    _isLoading = true;
    bool hasUrgentPostLoadWrite = false;
    _notifySafely();
    try {
      await _loadAfkPrefs();
      final allDbHunts = await db.getAllShinyHunts(includeDeleted: true);
      final loaded = allDbHunts.where((h) => h.deletedAt == 0).toList();
      final allDbIds = allDbHunts.map((h) => h.id).toSet();
      final deletedIds = allDbHunts
          .where((h) => h.deletedAt != 0)
          .map((h) => h.id)
          .toSet();
      if (deletedIds.isNotEmpty) {
        _pendingDirtyHuntIds.removeAll(deletedIds);
        for (final id in deletedIds) {
          _loadingManualCountById.remove(id);
          _loadingDeltaById.remove(id);
        }
        if (_activeCounterHuntId != null &&
            deletedIds.contains(_activeCounterHuntId)) {
          _activeCounterHuntId = null;
        }
      }
      if (replaceInMemory) {
        _hunts = loaded;
        if (_activeCounterHuntId != null &&
            !loaded.any((h) => h.id == _activeCounterHuntId)) {
          _activeCounterHuntId = null;
        }
      } else {
        final inMemoryNew =
            _hunts.where((h) => !allDbIds.contains(h.id)).toList();
        final merged = [...inMemoryNew, ...loaded];
        if (_loadingManualCountById.isNotEmpty || _loadingDeltaById.isNotEmpty) {
          hasUrgentPostLoadWrite = true;
          for (final h in merged) {
            final manualCount = _loadingManualCountById[h.id];
            if (manualCount != null) {
              h.currentEncounters = manualCount;
              _pendingDirtyHuntIds.add(h.id);
            }
            final delta = _loadingDeltaById[h.id];
            if (delta != null && delta != 0) {
              h.currentEncounters =
                  (h.currentEncounters + delta).clamp(0, 9999999);
              _pendingDirtyHuntIds.add(h.id);
            }
          }
          _loadingManualCountById.clear();
          _loadingDeltaById.clear();
        }
        _hunts = merged;
      }

      // Anchor legacy active hunts (timerStartedAt == null) to `now` so
      // existing totalTimeSeconds is preserved without any sudden jump.
      final now = _now();
      for (final hunt in _hunts) {
        if (hunt.isActive && hunt.deletedAt == 0 && hunt.timerStartedAt == null) {
          hunt.timerStartedAt = now;
          hunt.lastInteractionAt ??= now;
          if (_enableTimer) {
            _pendingDirtyHuntIds.add(hunt.id);
          }
        }
      }

      // Retroactively apply optional AFK auto-pause if enabled.
      if (_afkAutoPauseEnabled) {
        if (_checkAfkAutoPause(triggerCloudSync: false)) {
          hasUrgentPostLoadWrite = true;
        }
      }
    } catch (e) {
      debugPrint('Fehler beim Laden der Shiny Hunts: $e');
    } finally {
      _isLoading = false;
      _notifySafely();
      if (!_disposed && _pendingDirtyHuntIds.isNotEmpty) {
        if (!_enableTimer && hasUrgentPostLoadWrite) {
          try {
            await flushPendingWrites();
          } catch (e) {
            debugPrint('ShinyHuntProvider post-load flush error: $e');
          }
        } else if (_enableTimer) {
          _sqliteDebounceTimer?.cancel();
          _sqliteDebounceTimer = Timer(const Duration(milliseconds: 250), () {
            unawaited(flushPendingWrites().catchError((Object e) {
              debugPrint('ShinyHuntProvider post-load debounced flush error: $e');
            }));
          });
        }
      }
    }
  }

  /// Inserts a newly created shiny hunt into in-memory state and persists it to the database.
  Future<void> createHunt(ShinyHunt hunt) async {
    if (hunt.isActive) {
      final now = _now();
      hunt.timerStartedAt ??= now;
      hunt.lastInteractionAt ??= now;
    }
    _hunts.insert(0, hunt);
    notifyListeners();
    await db.saveShinyHunt(hunt);
    _triggerCloudSyncLater();
  }

  /// Updates an existing shiny hunt's metadata and persists changes to the database.
  Future<void> updateHunt(ShinyHunt hunt) async {
    final index = _hunts.indexWhere((h) => h.id == hunt.id);
    if (index != -1) {
      hunt.updatedAt = _now();
      _hunts[index] = hunt;
      notifyListeners();
      await db.saveShinyHunt(hunt);
      _triggerCloudSyncLater();
    }
  }

  /// Increments the encounter count of the specified hunt by its configured step size.
  void increment(String huntId) {
    final hunt = getHuntById(huntId);
    if (hunt == null || hunt.isCompleted) return;

    final now = _now();
    if (hunt.isPaused) {
      hunt.applyResume(now: now);
    } else {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
      hunt.updatedAt = now;
    }
    hunt.currentEncounters += hunt.incrementStep;
    if (_isLoading) {
      _loadingDeltaById[huntId] =
          (_loadingDeltaById[huntId] ?? 0) + hunt.incrementStep;
    }
    registerInteraction();
    _notifySafely();
    _markDirtyAndDebounce(huntId);
  }

  /// Decrements the encounter count of the specified hunt, clamping at zero.
  void decrement(String huntId) {
    final hunt = getHuntById(huntId);
    if (hunt == null || hunt.isCompleted) return;

    final now = _now();
    final prevEncounters = hunt.currentEncounters;
    hunt.currentEncounters = (hunt.currentEncounters - hunt.incrementStep).clamp(0, 9999999);
    final appliedDelta = hunt.currentEncounters - prevEncounters;
    if (hunt.isActive) {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
    }
    hunt.updatedAt = now;
    if (_isLoading && appliedDelta != 0) {
      _loadingDeltaById[huntId] =
          (_loadingDeltaById[huntId] ?? 0) + appliedDelta;
    }
    registerInteraction();
    _notifySafely();
    _markDirtyAndDebounce(huntId);
  }

  /// Automatically increments the encounter count by an explicit [delta] (e.g. from OCR/camera).
  ///
  /// Updates `lastInteractionAt` so optional AFK auto-pause stays deferred while auto-hunting.
  void incrementAuto(
    String huntId, {
    int? delta,
    bool resumeIfPaused = false,
  }) {
    if (_disposed) return;
    final hunt = getHuntById(huntId);
    if (hunt == null || hunt.isCompleted) return;
    final stepDelta = (delta ?? hunt.incrementStep).clamp(1, 9999999);

    final now = _now();
    if (hunt.isPaused) {
      if (!resumeIfPaused) return;
      hunt.applyResume(now: now);
    } else {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
      hunt.updatedAt = now;
    }

    hunt.currentEncounters = (hunt.currentEncounters + stepDelta).clamp(0, 9999999);
    if (_isLoading) {
      _loadingDeltaById[huntId] = (_loadingDeltaById[huntId] ?? 0) + stepDelta;
    }
    registerInteraction();
    _notifySafely();
    _markDirtyAndDebounce(huntId, isAutoEvent: true);
  }

  /// Automatically decrements the encounter count by [delta] (e.g. for Auto-Counter Undo), clamping at zero.
  void decrementAuto(String huntId, {int delta = 1}) {
    if (_disposed) return;
    final hunt = getHuntById(huntId);
    if (hunt == null || hunt.isCompleted || delta <= 0) return;

    final now = _now();
    final prevEncounters = hunt.currentEncounters;
    hunt.currentEncounters = (hunt.currentEncounters - delta).clamp(0, 9999999);
    final appliedDelta = hunt.currentEncounters - prevEncounters;
    if (hunt.isActive) {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
    }
    hunt.updatedAt = now;
    if (_isLoading && appliedDelta != 0) {
      _loadingDeltaById[huntId] = (_loadingDeltaById[huntId] ?? 0) + appliedDelta;
    }
    registerInteraction();
    _notifySafely();
    _markDirtyAndDebounce(huntId, isAutoEvent: true);
  }

  /// Sets the increment step size (e.g. 1, 5) for encounter counting.
  void setStep(String huntId, int newStep) {
    final hunt = getHuntById(huntId);
    if (hunt == null || newStep <= 0) return;

    hunt.incrementStep = newStep;
    hunt.updatedAt = _now();
    notifyListeners();
    _markDirtyAndDebounce(huntId);
  }

  /// Manually overrides the encounter count of the specified hunt.
  void setManualCount(String huntId, int newCount) {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;

    final now = _now();
    final clamped = newCount.clamp(0, 9999999);
    hunt.currentEncounters = clamped;
    if (_isLoading) {
      _loadingManualCountById[huntId] = clamped;
      _loadingDeltaById.remove(huntId);
    }
    if (hunt.isActive) {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
    }
    hunt.updatedAt = now;
    registerInteraction();
    notifyListeners();
    _markDirtyAndDebounce(huntId);
  }

  /// Pauses an active hunt, folds elapsed time, flushes dirty writes, and triggers cloud sync.
  Future<void> pauseHunt(String huntId) async {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;

    final now = _now();
    hunt.applyPause(now: now);
    hunt.updatedAt = now;
    notifyListeners();
    await flushPendingWrites();
    await db.saveShinyHunt(hunt);
    _triggerCloudSyncLater(immediate: true);
  }

  /// Resumes a paused hunt and anchors timer & interaction timestamps to `now`.
  Future<void> resumeHunt(String huntId) async {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;

    final now = _now();
    if (hunt.isPaused) {
      hunt.applyResume(now: now);
    } else if (hunt.isActive) {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
      hunt.updatedAt = now;
    }
    registerInteraction();
    notifyListeners();
    await db.saveShinyHunt(hunt);
    _triggerCloudSyncLater(immediate: true);
  }

  /// Records an unintended shiny encounter (phase), archiving encounters and incrementing phase count.
  ///
  /// Optionally marks the phased Pokémon (or specific [caughtFormName]) as caught & shiny in the specified Pokédex,
  /// and removes [caughtFormName] from [ShinyHunt.targetForms] when [removeFromTargetForms] is `true`.
  Future<void> recordPhaseShiny(
    String huntId, {
    String? caughtPokemonName,
    int? caughtPokemonId,
    String? caughtFormName,
    String? caughtGender,
    bool removeFromTargetForms = false,
    String? phaseUniqueId,
    int? encounters,
    bool syncToDex = false,
    String? targetDexId,
    DexProvider? dexProvider,
  }) async {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;

    final phaseEncounters = (encounters ?? hunt.currentEncounters).clamp(
      0,
      9999999,
    );
    final now = _now();
    final entry = ShinyPhaseEntry(
      phaseNumber: hunt.phase,
      encounters: phaseEncounters,
      caughtPokemonId: caughtPokemonId,
      caughtPokemonName: caughtPokemonName,
      caughtFormName: caughtFormName,
      caughtGender: caughtGender,
      completedAt: now,
    );

    hunt.phaseHistory.add(entry);
    hunt.priorPhaseEncounters += phaseEncounters;
    hunt.currentEncounters = 0;
    hunt.phase += 1;
    if (removeFromTargetForms && caughtFormName != null && caughtFormName.isNotEmpty) {
      final normalized = caughtFormName.trim().toLowerCase();
      hunt.targetForms = hunt.targetForms
          .where((f) => f.trim().toLowerCase() != normalized)
          .toList();
    }
    if (hunt.isActive) {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
    }
    hunt.updatedAt = now;

    if (syncToDex && targetDexId != null && dexProvider != null && caughtPokemonId != null) {
      final String uid;
      if (phaseUniqueId != null && phaseUniqueId.isNotEmpty) {
        uid = phaseUniqueId;
      } else if (caughtFormName != null && caughtFormName.isNotEmpty) {
        uid = '${caughtPokemonId}_$caughtFormName';
      } else {
        final poke = dexProvider.allPokemon.where((p) => p.id == caughtPokemonId).firstOrNull;
        final formName = poke?.forms.firstOrNull?.name ?? 'normal';
        uid = '${caughtPokemonId}_$formName';
      }
      await dexProvider.markPokemonCaughtAndShiny(targetDexId, uid);
    }

    notifyListeners();
    await db.saveShinyHunt(hunt);
    _triggerCloudSyncLater(immediate: true);
  }

  /// Marks a hunt as completed, records completion timestamp and Pokéball used.
  ///
  /// If [targetDexId] and [dexProvider] are supplied, marks the Pokémon caught and shiny in the Pokédex.
  Future<void> completeHunt(
    String huntId, {
    String? ballUsed,
    String? targetDexId,
    String? targetUniqueId,
    DexProvider? dexProvider,
    String? notes,
  }) async {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;

    hunt.applyComplete(now: _now(), ballUsed: ballUsed);
    if (notes != null && notes.trim().isNotEmpty) {
      hunt.notes = hunt.notes != null && hunt.notes!.isNotEmpty
          ? '${hunt.notes}\n$notes'
          : notes;
    }

    if (targetDexId != null && dexProvider != null) {
      String uid = targetUniqueId ?? hunt.targetUniqueId ?? '';
      if (uid.isEmpty || !uid.contains('_')) {
        final poke = dexProvider.allPokemon.where((p) => p.id == hunt.pokemonId).firstOrNull;
        PokemonForm? form;
        if (hunt.pokemonFormId != null && hunt.pokemonFormId! > 0) {
          form = poke?.forms.where((f) => (f.imageId > 0 ? f.imageId : poke.id) == hunt.pokemonFormId).firstOrNull;
        }
        form ??= poke?.forms.firstOrNull;
        if (form != null) {
          uid = '${hunt.pokemonId}_${form.name}';
        } else {
          uid = '${hunt.pokemonId}_normal';
        }
      }

      hunt.targetDexId = targetDexId;
      hunt.targetUniqueId = uid;

      await dexProvider.markPokemonCaughtAndShiny(targetDexId, uid);
    }

    notifyListeners();
    await db.saveShinyHunt(hunt);
    _triggerCloudSyncLater(immediate: true);
  }

  /// Reopens a previously completed hunt, returning its status to active.
  Future<void> reopenHunt(String huntId) async {
    final hunt = getHuntById(huntId);
    if (hunt == null) return;

    hunt.applyReopen(now: _now());
    registerInteraction();
    notifyListeners();
    await db.saveShinyHunt(hunt);
    _triggerCloudSyncLater(immediate: true);
  }

  /// Deletes a hunt either via soft-delete timestamp or permanent SQLite removal.
  Future<void> deleteHunt(String huntId, {bool softDelete = true}) async {
    _pendingDirtyHuntIds.remove(huntId);
    if (_activeCounterHuntId == huntId) {
      _activeCounterHuntId = null;
    }
    final index = _hunts.indexWhere((h) => h.id == huntId);
    if (index != -1) {
      if (softDelete) {
        _hunts[index].deletedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
        _hunts.removeAt(index);
      } else {
        _hunts.removeAt(index);
      }
      _notifySafely();
      while (_flushInFlight != null) {
        await _flushInFlight;
      }
      await db.deleteShinyHunt(huntId, softDelete: softDelete);
      _triggerCloudSyncLater(immediate: true);
    }
  }

  // --- SQLite Debounce & Flush ---

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _markDirtyAndDebounce(String huntId, {bool isAutoEvent = false}) {
    _pendingDirtyHuntIds.add(huntId);
    if (_isLoading) {
      // Defer SQLite writes until loadHunts() completes and merges _loadingDeltaById.
      return;
    }
    if (!_enableTimer) {
      unawaited(flushPendingWrites().catchError((Object e) {
        debugPrint('ShinyHuntProvider immediate flush error: $e');
      }));
      return;
    }
    _sqliteDebounceTimer?.cancel();
    _sqliteDebounceTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(flushPendingWrites().catchError((Object e) {
        debugPrint('ShinyHuntProvider debounced flush error: $e');
      }));
    });
    _triggerCloudSyncLater(isAutoEvent: isAutoEvent);
  }

  /// Cancels any debounced write timer, drops pending dirty hunt IDs, and waits
  /// for any in-flight SQLite flush to finish so a subsequent full restore or
  /// database replacement cannot race with stale writes.
  Future<void> discardPendingWrites() async {
    _sqliteDebounceTimer?.cancel();
    _sqliteDebounceTimer = null;
    _pendingDirtyHuntIds.clear();
    while (_flushInFlight != null) {
      try {
        await _flushInFlight;
      } catch (_) {
        // Ignore errors from superseded in-flight flush during discard
      }
    }
    _sqliteDebounceTimer?.cancel();
    _sqliteDebounceTimer = null;
    _pendingDirtyHuntIds.clear();
  }

  /// Immediately flushes all debounced in-memory counter changes to SQLite.
  Future<void> flushPendingWrites() async {
    _sqliteDebounceTimer?.cancel();
    _sqliteDebounceTimer = null;

    while (_flushInFlight != null) {
      await _flushInFlight;
    }
    if (_pendingDirtyHuntIds.isEmpty) return;

    Future<void> runFlush() async {
      while (_pendingDirtyHuntIds.isNotEmpty) {
        final idsToFlush = List<String>.from(_pendingDirtyHuntIds);
        _pendingDirtyHuntIds.clear();

        for (int i = 0; i < idsToFlush.length; i++) {
          final id = idsToFlush[i];
          final hunt = getHuntById(id);
          if (hunt == null) continue;
          try {
            await db.saveShinyHunt(hunt);
          } catch (_) {
            _pendingDirtyHuntIds.addAll(idsToFlush.sublist(i));
            rethrow;
          }
        }
      }
    }

    final future = runFlush();
    _flushInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_flushInFlight, future)) {
        _flushInFlight = null;
      }
    }
  }

  Future<void> _executeCloudUpload() async {
    try {
      if (GoogleDriveSyncService.instance.isSignedIn) {
        await flushPendingWrites();
        final exportData = await db.exportCloudSyncData();
        await GoogleDriveSyncService.instance.uploadBackup(exportData);
      }
    } catch (e) {
      debugPrint('ShinyHuntProvider Silent Upload Error: $e');
    }
  }

  void _triggerCloudSyncLater({
    bool immediate = false,
    bool isAutoEvent = false,
  }) {
    if (!_enableTimer) return;
    if (_attachedDexProvider != null) {
      if (immediate) {
        unawaited(flushPendingWrites().then((_) {
          _attachedDexProvider?.flushAutoUploadNow();
        }).catchError((Object e) {
          debugPrint('ShinyHuntProvider immediate cloud sync flush error: $e');
        }));
      } else if (isAutoEvent) {
        _attachedDexProvider!.triggerAutoHuntUpload();
      } else {
        _attachedDexProvider!.triggerAutoUpload();
      }
      return;
    }
    if (immediate) {
      _cloudDebounceTimer?.cancel();
      _cloudDebounceTimer = null;
      _scheduledCloudUploadAt = null;
      _executeCloudUpload();
      return;
    }
    final delay = isAutoEvent
        ? const Duration(seconds: 45)
        : const Duration(seconds: 3);
    final candidateDeadline = DateTime.now().add(delay);
    if (isAutoEvent &&
        _cloudDebounceTimer != null &&
        _cloudDebounceTimer!.isActive &&
        _scheduledCloudUploadAt != null &&
        !_scheduledCloudUploadAt!.isAfter(candidateDeadline)) {
      return;
    }
    _cloudDebounceTimer?.cancel();
    _scheduledCloudUploadAt = candidateDeadline;
    _cloudDebounceTimer = Timer(delay, () {
      _scheduledCloudUploadAt = null;
      _executeCloudUpload();
    });
  }

  // --- 1-Sekunden-UI-Ticker & optionaler AFK-Auto-Pause ---

  bool _checkAfkAutoPause({bool triggerCloudSync = true}) {
    if (!_afkAutoPauseEnabled) return false;
    final timeout = Duration(minutes: _afkAutoPauseMinutes);
    final now = _now();
    bool anyPaused = false;
    for (final hunt in activeHunts) {
      if (_autoCounterRunningAndUnpaused &&
          _autoCounterActiveHuntIds.contains(hunt.id)) {
        hunt.lastInteractionAt = now;
        continue;
      }
      if (hunt.applyAfkAutoPauseIfExceeded(timeout: timeout, now: now)) {
        anyPaused = true;
        _pendingDirtyHuntIds.add(hunt.id);
      }
    }
    if (anyPaused && triggerCloudSync && _enableTimer) {
      _sqliteDebounceTimer?.cancel();
      _sqliteDebounceTimer = Timer(const Duration(milliseconds: 250), () {
        unawaited(flushPendingWrites().catchError((Object e) {
          debugPrint('ShinyHuntProvider AFK pause flush error: $e');
        }));
      });
      _triggerCloudSyncLater(immediate: true);
    }
    return anyPaused;
  }

  void _startOneSecondTimer() {
    _oneSecondTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (activeHunts.isEmpty) return;
      if (_afkAutoPauseEnabled) {
        _checkAfkAutoPause();
      }
      _notifySafely();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_afkAutoPauseEnabled) {
        _checkAfkAutoPause();
      }
      _notifySafely();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      // Pflicht-Flush bei App-Hintergrundwechsel (Timer läuft zeitstempelbasiert weiter!)
      unawaited(flushPendingWrites().catchError((Object e) {
        debugPrint('ShinyHuntProvider lifecycle flush error: $e');
      }));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    detachDexProvider();
    WidgetsBinding.instance.removeObserver(this);
    _sqliteDebounceTimer?.cancel();
    _cloudDebounceTimer?.cancel();
    _oneSecondTimer?.cancel();
    unawaited(flushPendingWrites().catchError((Object e) {
      debugPrint('ShinyHuntProvider dispose flush error: $e');
    }));
    super.dispose();
  }
}
