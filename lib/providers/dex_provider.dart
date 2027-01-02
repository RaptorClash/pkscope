import 'dart:async';
import 'dart:collection';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:pkscope_core/pkscope_core.dart'
    show
        CrossDexLookup,
        CrossDexMembership,
        DexSyncEngine,
        DexSyncMutation,
        EventDistribution,
        EventFeedService,
        EventInstance,
        PokemonStatusBatchItem;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../i18n/strings.g.dart';
import '../models/dex_import_export_models.dart';
import '../models/pokemon.dart';
import '../models/ribbon.dart';
import '../models/shiny_hunt.dart';
import '../models/user_dex.dart';
import '../services/database_path_helper.dart';
import '../services/database_service.dart';
import '../services/dex_storage_service.dart';
import '../services/migration_service.dart';
import '../services/shiny_lock_service.dart';
import '../services/sync/google_drive_sync_coordinator.dart';
import '../utils/dex_logic_helper.dart';
import '../utils/notification_helper.dart';

/// Primary application state provider managing user Dexes, folders, and cloud synchronization.
///
/// Coordinates:
/// * Loading static Pokédex reference data from SQLite.
/// * Managing user-created Dexes, caught/shiny status mutations, and box configurations.
/// * Managing folder hierarchies and custom ordering.
/// * Periodic and debounced cloud synchronization with Google Drive.
/// * Lifecycle hooks for dependent providers (e.g. [ShinyHuntProvider]).
class DexProvider extends ChangeNotifier with WidgetsBindingObserver {
  /// All user-created Pokédex configurations loaded from local storage.
  final List<UserDex> _userDexes = [];
  List<UserDex> get userDexes => UnmodifiableListView(_userDexes);

  /// User-created folder containers for organizing Dexes.
  final List<DexFolder> _folders = [];
  List<DexFolder> get folders => UnmodifiableListView(_folders);

  /// Coordinator for Google Drive sync and periodic remote checks.
  late final GoogleDriveSyncCoordinator syncCoordinator;

  @visibleForTesting
  set userDexes(List<UserDex> list) {
    _userDexes.clear();
    _userDexes.addAll(list);
  }

  @visibleForTesting
  set folders(List<DexFolder> list) {
    _folders.clear();
    _folders.addAll(list);
  }

  @visibleForTesting
  void addUserDexForTesting(UserDex dex) => _userDexes.add(dex);

  @visibleForTesting
  void addFolderForTesting(DexFolder folder) => _folders.add(folder);

  /// Adjacency-list mapping representing the visual folder and Dex hierarchy.
  Map<String, List<String>> structure = {'root': []};

  /// Cached master list of all Pokémon entities from the reference database.
  List<Pokemon> _allPokemon = [];
  List<Pokemon> get allPokemon => _allPokemon;
  set allPokemon(List<Pokemon> value) {
    _allPokemon = value;
    _pokemonByIdCache = null;
  }

  /// Mapping of regional Dex keys to ordered lists of national Pokémon IDs.
  Map<String, List<int>> allAvailableDexes = {};

  /// Mapping of Pokéball identifiers to their image asset/network URLs.
  Map<String, String> ballUrls = {};

  bool _isInitialized = false;

  /// Whether the initial database and cache loading sequence has completed.
  bool get isInitialized => _isInitialized;
  String? _initError;

  /// Error message captured if initial database loading or migration failed.
  String? get initError => _initError;
  bool _isDisposed = false;
  Future<void>? _initFuture;

  /// Future that completes when the provider is fully initialized.
  Future<void> get initialized => _initFuture ?? Future.value();

  /// Whether an active legacy data migration is currently in progress.
  bool isMigrating = false;

  /// Underlying SQLite database service instance.
  final DatabaseService db;

  /// Master list of all available ribbons in the franchise.
  List<Ribbon> allRibbons = [];

  /// Cached special obtainability definitions (trades, gifts, glitches) from SQLite.
  List<Map<String, dynamic>> specialObtainables = [];

  /// Cached official Event Dex distributions (base DB + live overlay).
  List<EventDistribution> eventDistributions = [];

  /// Cached collector Event Instances across all Dexes.
  List<EventInstance> eventInstances = [];

  /// Optional callback notified when the Event Feed or Event Instances mutate (used by LocalApiServer).
  void Function(String eventName, Map<String, dynamic> payload)? onEventStreamNotify;

  List<String> _lastSyncedDexIds = const [];

  /// Target Dex IDs updated by the most recent cross-Dex auto-sync propagation.
  List<String> get lastSyncedDexIds => _lastSyncedDexIds;

  /// Resolves which `uniqueId` in [targetDex] corresponds to [sourceUniqueId].
  String? _resolveTargetUniqueId(
    UserDex targetDex,
    String sourceUniqueId, {
    required bool matchBaseSpeciesForForms,
  }) {
    final regionIds = allAvailableDexes[targetDex.region] ??
        (targetDex.region == 'national_overall'
            ? allPokemon.map((p) => p.id).toList()
            : const <int>[]);
    return CrossDexLookup.resolveUniqueIdInDex(
      dex: targetDex,
      sourceUniqueId: sourceUniqueId,
      regionPokemonIds: regionIds,
      matchBaseSpeciesForForms: matchBaseSpeciesForForms,
    );
  }

  /// Returns all user Dexes containing [pokemon] (or [uniqueId]) with live statuses.
  List<CrossDexMembership> getCrossDexMemberships(
    Pokemon pokemon, {
    String? uniqueId,
    String? currentDexId,
  }) {
    if (userDexes.isEmpty) return const [];
    final effectiveUid =
        (uniqueId != null && uniqueId.isNotEmpty) ? uniqueId : '${pokemon.id}_normal';
    final effectiveOrders = Map<String, List<int>>.from(allAvailableDexes);
    if (!effectiveOrders.containsKey('national_overall') && allPokemon.isNotEmpty) {
      effectiveOrders['national_overall'] = allPokemon.map((p) => p.id).toList();
    }
    return CrossDexLookup.findMemberships(
      allDexes: _userDexes,
      allDexOrders: effectiveOrders,
      sourceUniqueId: effectiveUid,
      currentDexId: currentDexId,
      isCaughtFn: (dex, uid) =>
          DexLogicHelper.isPokemonCaught(dex, uid, statusIndex: getStatusIndex(dex)),
      isShinyFn: (dex, uid) =>
          DexLogicHelper.isPokemonShiny(dex, uid, statusIndex: getStatusIndex(dex)),
      isAlphaFn: (dex, uid) =>
          DexLogicHelper.isPokemonAlpha(dex, uid, statusIndex: getStatusIndex(dex)),
    );
  }

  /// Searches Pokémon globally across all user Dexes by ID (`#25` / `25`) or name
  /// (German, English, or any localized name stored on [Pokemon.names]).
  List<({Pokemon pokemon, List<CrossDexMembership> memberships})>
      searchPokemonAcrossDexes(String query, {int limit = 20}) {
    final trimmed = query.trim();
    if (trimmed.isEmpty || _userDexes.isEmpty || limit <= 0) return const [];

    final q = trimmed.toLowerCase();
    final isExactHashId = q.startsWith('#');
    final numericCandidate = isExactHashId ? q.substring(1).trim() : q;
    final exactId = int.tryParse(numericCandidate);

    final scored = <({
      int score,
      Pokemon pokemon,
    })>[];

    for (final p in allPokemon) {
      int score = 99;
      if (exactId != null && p.id == exactId) {
        score = 0;
      } else if (!isExactHashId &&
          numericCandidate.isNotEmpty &&
          exactId != null &&
          p.id.toString().startsWith(numericCandidate)) {
        score = 2;
      } else if (!isExactHashId) {
        final candidates = <String>{
          p.nameDe.toLowerCase(),
          p.nameEn.toLowerCase(),
          ...p.names.values.map((v) => v.toLowerCase()),
        };
        if (candidates.any((c) => c == q)) {
          score = 1;
        } else if (candidates.any((c) => c.startsWith(q))) {
          score = 2;
        } else if (candidates.any((c) => c.contains(q))) {
          score = 3;
        }
      }

      if (score < 99) {
        scored.add((score: score, pokemon: p));
      }
    }

    scored.sort((a, b) {
      final byScore = a.score.compareTo(b.score);
      if (byScore != 0) return byScore;
      return a.pokemon.id.compareTo(b.pokemon.id);
    });

    final results = <({Pokemon pokemon, List<CrossDexMembership> memberships})>[];
    for (final item in scored) {
      if (results.length >= limit) break;
      final memberships = getCrossDexMemberships(item.pokemon);
      if (memberships.isEmpty) continue;
      results.add((pokemon: item.pokemon, memberships: memberships));
    }
    return results;
  }

  List<Future<void>> _applySyncMutationSync(DexSyncMutation mutation) {
    final idx = _userDexes.indexWhere((d) => d.id == mutation.dexId);
    if (idx == -1) return const [];
    final dex = _userDexes[idx];
    final uid = mutation.targetUniqueId;
    final baseId = DexLogicHelper.getBaseId(uid);
    final rawBase = baseId.split('_').first;
    final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

    void mark(List<String> list, bool value, {required bool isCaughtFlag, required bool isShinyFlag, required bool isAlphaFlag}) {
      if (value) {
        if (!list.contains(uid)) list.add(uid);
        if (baseId != uid && !list.contains(baseId)) list.add(baseId);
        if (!isSecondary && !CrossDexLookup.isGenderVariantId(baseId) && rawBase.isNotEmpty && !list.contains(rawBase)) {
          list.add(rawBase);
        }
      } else {
        _unmarkStatusForPokemon(
          dex.id,
          dex,
          uid,
          isCaughtStatus: isCaughtFlag,
          isShinyStatus: isShinyFlag,
          isAlphaStatus: isAlphaFlag,
        );
      }
    }

    if (mutation.isCaught != null) {
      mark(dex.caughtIds, mutation.isCaught!, isCaughtFlag: true, isShinyFlag: false, isAlphaFlag: false);
    }
    if (mutation.isShiny != null) {
      mark(dex.shinyIds, mutation.isShiny!, isCaughtFlag: false, isShinyFlag: true, isAlphaFlag: false);
    }
    if (mutation.isAlpha != null) {
      mark(dex.alphaIds, mutation.isAlpha!, isCaughtFlag: false, isShinyFlag: false, isAlphaFlag: true);
    }

    final futures = <Future<void>>[
      db.savePokemonStatus(
        dex.id,
        uid,
        isCaught: mutation.isCaught,
        isShiny: mutation.isShiny,
        isAlpha: mutation.isAlpha,
      ),
    ];

    if (mutation.isCaught == true || mutation.isShiny == true || mutation.isAlpha == true) {
      if (baseId != uid) {
        futures.add(
          db.savePokemonStatus(
            dex.id,
            baseId,
            isCaught: mutation.isCaught == true ? true : null,
            isShiny: mutation.isShiny == true ? true : null,
            isAlpha: mutation.isAlpha == true ? true : null,
          ),
        );
      }
      if (!isSecondary && !CrossDexLookup.isGenderVariantId(baseId) && rawBase.isNotEmpty && rawBase != uid && rawBase != baseId) {
        futures.add(
          db.savePokemonStatus(
            dex.id,
            rawBase,
            isCaught: mutation.isCaught == true ? true : null,
            isShiny: mutation.isShiny == true ? true : null,
            isAlpha: mutation.isAlpha == true ? true : null,
          ),
        );
      }
    }
    return futures;
  }

  List<Future<void>> _propagateCrossDexSyncSync(
    String sourceDexId,
    String sourceUniqueId, {
    bool? isCaught,
    bool? isShiny,
    bool? isAlpha,
  }) {
    final mutations = DexSyncEngine.computePropagation(
      sourceDexId: sourceDexId,
      sourceUniqueId: sourceUniqueId,
      allDexes: _userDexes,
      resolver: _resolveTargetUniqueId,
      isCaught: isCaught,
      isShiny: isShiny,
      isAlpha: isAlpha,
    );
    final synced = <String>[];
    final futures = <Future<void>>[];
    for (final m in mutations) {
      futures.addAll(_applySyncMutationSync(m));
      if (!synced.contains(m.dexId)) {
        synced.add(m.dexId);
      }
    }
    _lastSyncedDexIds = List.unmodifiable(synced);
    return futures;
  }

  /// Replaces [dexId]'s outgoing auto-sync links and mirrors/removes reverse
  /// links on bidirectional peer Dexes atomically.
  Future<void> updateDexSyncLinks(
    String dexId,
    List<DexSyncLink> links, {
    Set<String> bidirectionalTargetIds = const {},
  }) async {
    final idx = _userDexes.indexWhere((d) => d.id == dexId);
    if (idx == -1) return;

    final deduped = <String, DexSyncLink>{};
    for (final l in links) {
      if (l.targetDexId.isEmpty || l.targetDexId == dexId) continue;
      deduped[l.targetDexId] = l;
    }

    final sourceDex = _userDexes[idx];
    final previousTargets = sourceDex.syncLinks.map((l) => l.targetDexId).toSet();
    final newLinks = deduped.values.toList();
    sourceDex.syncLinks = newLinks;

    final touchedDexes = <UserDex>[sourceDex];

    for (final peer in _userDexes) {
      if (peer.id == dexId) continue;
      final newOutgoing = deduped[peer.id];
      final shouldMirror = newOutgoing != null && bidirectionalTargetIds.contains(peer.id);
      final existingReverseIdx = peer.syncLinks.indexWhere((l) => l.targetDexId == dexId);

      if (shouldMirror) {
        final mirrored = newOutgoing.copyWith(targetDexId: dexId);
        if (existingReverseIdx != -1) {
          peer.syncLinks[existingReverseIdx] = mirrored;
        } else {
          peer.syncLinks = [...peer.syncLinks, mirrored];
        }
        touchedDexes.add(peer);
      } else if (existingReverseIdx != -1 &&
          (newOutgoing != null || previousTargets.contains(peer.id))) {
        // Switched from bidirectional to one-way, or removed the link from sourceDex.
        peer.syncLinks = peer.syncLinks.where((l) => l.targetDexId != dexId).toList();
        touchedDexes.add(peer);
      }
    }

    for (final d in touchedDexes) {
      await db.saveUserDex(d);
    }
    triggerAutoUpload();
    _notifyDexChanged(touchedDexes.map((d) => d.id));
  }

  /// Performs an additive one-time backfill from [sourceDexId] to its linked
  /// target Dexes (or strictly [targetDexId] if specified).
  /// Returns the number of newly synchronized entry updates.
  Future<int> backfillSyncLinks(String sourceDexId, {String? targetDexId}) async {
    final mutations = DexSyncEngine.computeBackfill(
      sourceDexId: sourceDexId,
      allDexes: _userDexes,
      resolver: _resolveTargetUniqueId,
      onlyTargetDexId: targetDexId,
    );
    if (mutations.isEmpty) {
      _lastSyncedDexIds = const [];
      return 0;
    }

    final synced = <String>[];
    final futures = <Future<void>>[];
    for (final m in mutations) {
      futures.addAll(_applySyncMutationSync(m));
      if (!synced.contains(m.dexId)) {
        synced.add(m.dexId);
      }
    }
    await Future.wait(futures);
    _lastSyncedDexIds = List.unmodifiable(synced);
    triggerAutoUpload();
    _notifyDexChanged([sourceDexId, ...synced]);
    return mutations.length;
  }

  /// Cached master counts of moves and abilities from SQLite.
  int totalMovesCount = 0;
  int totalAbilitiesCount = 0;

  Map<int, Pokemon>? _pokemonByIdCache;

  final Map<String, ({UserDex dex, TrackerDexProgress progress})>
      _progressCache = {};

  final Map<
    String,
    ({
      UserDex dex,
      int caughtLen,
      int shinyLen,
      int alphaLen,
      int ignoredLen,
      int customBoxSlotsLen,
      DexStatusIndex index,
    })
  > _statusIndexCache = {};

  /// Returns a cached O(1) [DexStatusIndex] for [dex], rebuilding only when
  /// the [UserDex] instance changes, [notifyListeners] was called, or any
  /// status/custom-box list length changed in-place.
  DexStatusIndex getStatusIndex(UserDex dex) {
    int customBoxSlotsLen = 0;
    for (final box in dex.customBoxes) {
      customBoxSlotsLen += box.pokemonIds.length;
    }
    final cached = _statusIndexCache[dex.id];
    if (cached != null &&
        identical(cached.dex, dex) &&
        cached.caughtLen == dex.caughtIds.length &&
        cached.shinyLen == dex.shinyIds.length &&
        cached.alphaLen == dex.alphaIds.length &&
        cached.ignoredLen == dex.ignoredIds.length &&
        cached.customBoxSlotsLen == customBoxSlotsLen) {
      return cached.index;
    }
    final index = DexStatusIndex.fromDex(dex);
    _statusIndexCache[dex.id] = (
      dex: dex,
      caughtLen: dex.caughtIds.length,
      shinyLen: dex.shinyIds.length,
      alphaLen: dex.alphaIds.length,
      ignoredLen: dex.ignoredIds.length,
      customBoxSlotsLen: customBoxSlotsLen,
      index: index,
    );
    return index;
  }

  /// Explicitly invalidates cached [DexStatusIndex] entries (for all dexes if
  /// [dexId] is omitted), e.g. after same-length in-place list mutations.
  void invalidateStatusIndex([String? dexId]) {
    if (dexId == null) {
      _statusIndexCache.clear();
    } else {
      _statusIndexCache.remove(dexId);
    }
  }

  @visibleForTesting
  Map<int, Pokemon>? get pokemonByIdCacheForTesting => _pokemonByIdCache;

  /// Invalidates cached progress and status-index entries strictly for [dexIds]
  /// before notifying listeners, leaving unrelated Dex caches and the static
  /// `_pokemonByIdCache` intact.
  void _notifyDexChanged(Iterable<String> dexIds) {
    for (final id in dexIds) {
      _progressCache.remove(id);
      _statusIndexCache.remove(id);
    }
    super.notifyListeners();
  }

  @override
  void notifyListeners() {
    _progressCache.clear();
    _statusIndexCache.clear();
    super.notifyListeners();
  }

  /// Registers an asynchronous callback executed immediately before uploading local data to cloud.
  void registerBeforeUploadHook(Future<void> Function() hook) {
    syncCoordinator.registerBeforeUploadHook(hook);
  }

  /// Removes a previously registered upload hook callback.
  void unregisterBeforeUploadHook(Future<void> Function() hook) {
    syncCoordinator.unregisterBeforeUploadHook(hook);
  }

  /// Registers an asynchronous callback executed before merging downloaded cloud data.
  void registerBeforeMergeHook(Future<void> Function() hook) {
    syncCoordinator.registerBeforeMergeHook(hook);
  }

  /// Removes a previously registered merge hook callback.
  void unregisterBeforeMergeHook(Future<void> Function() hook) {
    syncCoordinator.unregisterBeforeMergeHook(hook);
  }

  /// Registers an asynchronous callback executed after cloud data has been merged.
  void registerCloudDataMergedHook(Future<void> Function() hook) {
    syncCoordinator.registerCloudDataMergedHook(hook);
  }

  /// Removes a previously registered cloud data merged callback.
  void unregisterCloudDataMergedHook(Future<void> Function() hook) {
    syncCoordinator.unregisterCloudDataMergedHook(hook);
  }

  final List<Future<void> Function()> _beforeFullRestoreHooks = [];
  final List<Future<void> Function()> _afterFullRestoreHooks = [];
  final List<Future<void> Function()> _beforeDexDeletedHooks = [];
  final List<Future<void> Function()> _afterDexDeletedHooks = [];

  /// Registers an asynchronous callback executed immediately before clearing user data for a full restore.
  void registerBeforeFullRestoreHook(Future<void> Function() hook) {
    if (!_beforeFullRestoreHooks.contains(hook)) {
      _beforeFullRestoreHooks.add(hook);
    }
  }

  /// Removes a previously registered before-full-restore hook callback.
  void unregisterBeforeFullRestoreHook(Future<void> Function() hook) {
    _beforeFullRestoreHooks.remove(hook);
  }

  /// Registers an asynchronous callback executed after a full restore finishes persisting data.
  void registerAfterFullRestoreHook(Future<void> Function() hook) {
    if (!_afterFullRestoreHooks.contains(hook)) {
      _afterFullRestoreHooks.add(hook);
    }
  }

  /// Removes a previously registered after-full-restore hook callback.
  void unregisterAfterFullRestoreHook(Future<void> Function() hook) {
    _afterFullRestoreHooks.remove(hook);
  }

  /// Registers an asynchronous callback executed immediately before a Dex (or recursive folder) is deleted.
  void registerBeforeDexDeletedHook(Future<void> Function() hook) {
    if (!_beforeDexDeletedHooks.contains(hook)) {
      _beforeDexDeletedHooks.add(hook);
    }
  }

  /// Removes a previously registered before-dex-deleted hook callback.
  void unregisterBeforeDexDeletedHook(Future<void> Function() hook) {
    _beforeDexDeletedHooks.remove(hook);
  }

  /// Registers an asynchronous callback executed after a Dex (or recursive folder) is deleted.
  void registerAfterDexDeletedHook(Future<void> Function() hook) {
    if (!_afterDexDeletedHooks.contains(hook)) {
      _afterDexDeletedHooks.add(hook);
    }
  }

  /// Removes a previously registered after-dex-deleted hook callback.
  void unregisterAfterDexDeletedHook(Future<void> Function() hook) {
    _afterDexDeletedHooks.remove(hook);
  }

  Future<void> _runBeforeFullRestoreHooks() async {
    for (final hook in List<Future<void> Function()>.of(_beforeFullRestoreHooks)) {
      await hook();
    }
  }

  Future<void> _runAfterFullRestoreHooks() async {
    for (final hook in List<Future<void> Function()>.of(_afterFullRestoreHooks)) {
      await hook();
    }
  }

  Future<void> _runBeforeDexDeletedHooks() async {
    for (final hook in List<Future<void> Function()>.of(_beforeDexDeletedHooks)) {
      await hook();
    }
  }

  Future<void> _runAfterDexDeletedHooks() async {
    for (final hook in List<Future<void> Function()>.of(_afterDexDeletedHooks)) {
      await hook();
    }
  }

  @visibleForTesting
  Future<void> runBeforeUploadHooksForTesting() =>
      syncCoordinator.runBeforeUploadHooks();

  DexProvider({
    DatabaseService? databaseService,
    GoogleDriveSyncCoordinator? syncCoordinator,
    bool Function()? isAutoSyncEnabled,
  }) : db = databaseService ?? DatabaseService.instance {
    this.syncCoordinator = syncCoordinator ??
        GoogleDriveSyncCoordinator(
          db: db,
          onReloadRequired: reloadFromDatabase,
          isAutoSyncEnabled: isAutoSyncEnabled,
          isLocalEmptyResolver: () =>
              _isInitialized && _userDexes.isEmpty && _folders.isEmpty,
          legacyFormatMerger: _mergeOldFormat,
        );
    _initFuture = _init();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Triggers a state refresh by notifying all active listeners.
  void forceRefresh() { notifyListeners(); }

  /// Returns the ordered list of [Pokemon] belonging to [dex]'s configured region,
  /// matching the exact filtering used when opening the Dex screen.
  List<Pokemon> getPokemonListForDex(UserDex dex) {
    List<int> selectedOrder = allAvailableDexes[dex.region] ?? [];
    if (dex.region == 'custom_empty' || selectedOrder.isEmpty) {
      selectedOrder = allAvailableDexes['national_overall'] ?? [];
    }
    if (selectedOrder.isEmpty) {
      return allPokemon;
    }
    final pokemonMap = _pokemonByIdCache ??= <int, Pokemon>{
      for (final p in allPokemon) p.id: p,
    };
    return selectedOrder
        .map(
          (id) =>
              pokemonMap[id] ??
              Pokemon(
                id: id,
                nameDe: 'Unbekannt',
                nameEn: 'Unknown',
                hasGenderDifferences: false,
                genderRate: -1,
                captureRate: 255,
                evolutionChainId: -1,
                eggGroups: const [],
                weight: 0.0,
                speed: 0,
                forms: const [],
              ),
        )
        .toList();
  }

  /// Returns cached progress metrics for [dex] using the same entry rules as [DexScreen].
  TrackerDexProgress getDexProgress(UserDex dex) {
    final cached = _progressCache[dex.id];
    if (cached != null && identical(cached.dex, dex)) {
      return cached.progress;
    }
    final regionPokemon = getPokemonListForDex(dex);
    final progress = DexLogicHelper.computeDexProgress(
      dex,
      allPokemon: regionPokemon.isNotEmpty ? regionPokemon : null,
      specialObtainables: specialObtainables,
      totalMovesCount: totalMovesCount,
      totalAbilitiesCount: totalAbilitiesCount,
    );
    if (_userDexes.any((d) => identical(d, dex))) {
      _progressCache[dex.id] = (dex: dex, progress: progress);
    }
    return progress;
  }

  /// Returns the cached caught Pokémon count for [dex].
  int getCaughtCount(UserDex dex) => getDexProgress(dex).caughtCount;

  /// Updates sorting preferences (mega, gigantamax, and regional) for [dex] and persists them.
  Future<void> updateSortSettings({
    required UserDex dex,
    required String megaSort,
    required String gmaxSort,
    required String regionalSort,
  }) async {
    dex.megaSort = megaSort;
    dex.gmaxSort = gmaxSort;
    dex.regionalSort = regionalSort;
    await db.saveUserDex(dex);
    triggerAutoUpload();
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    syncCoordinator.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    syncCoordinator.handleAppLifecycleState(state);
  }

  void startAutoSyncIfEnabled() {
    syncCoordinator.startAutoSyncIfEnabled();
  }

  void triggerAutoUpload({Duration? delay}) {
    syncCoordinator.triggerAutoUpload(delay: delay);
  }

  void triggerAutoHuntUpload() {
    syncCoordinator.triggerAutoUpload(
      delay: syncCoordinator.autoHuntDebouncerDuration,
    );
  }

  void flushAutoUploadNow() {
    syncCoordinator.triggerAutoUpload(delay: Duration.zero);
  }

  Future<void> _init() async {
    try {
      _initError = null;
      isMigrating = true;
      notifyListeners();

      await MigrationService.migrateOldDataIfNeeded(db);

      isMigrating = false;

      allPokemon = await db.getAllPokemon();
      allAvailableDexes = await db.getAllDexOrders();
      ballUrls = await db.getBallUrls();

      _userDexes.clear();
      _userDexes.addAll(await db.getAllUserDexes());
      _folders.clear();
      _folders.addAll(await db.getAllFolders());
      structure = await db.getStructure();
      allRibbons = await db.getAllRibbons();
      try {
        specialObtainables = await db.getSpecialObtainables();
        ShinyLockService.registerSpecialObtainables(specialObtainables, replace: true);
      } catch (_) {
        specialObtainables = [];
      }
      await _loadEventData();
      try {
        totalMovesCount = await db.getMovesCount();
      } catch (_) {
        totalMovesCount = 0;
      }
      try {
        totalAbilitiesCount = await db.getAbilitiesCount();
      } catch (_) {
        totalAbilitiesCount = 0;
      }
      sanitizeStructure();

      if (_isDisposed) return;
      _isInitialized = true;
      notifyListeners();
      unawaited(maybeAutoRefreshEventFeed());
    } catch (e, stacktrace) {
      if (_isDisposed) return;
      isMigrating = false;
      _initError = e.toString();
      NotificationHelper.showError("Fehler beim Laden der App-Daten: $e");
      debugPrint("Init Error: $e\n$stacktrace");
      notifyListeners();
    }
  }

  /// Retries database loading and migration after a failed startup initialization.
  Future<void> retryInit() {
    if (_isDisposed) return Future.value();
    _initError = null;
    _isInitialized = false;
    _initFuture = _init();
    return _initFuture!;
  }

  /// Creates and persists a new [UserDex] configuration and adds it to [folderId].
  UserDex createDex(
    String title,
    String region,
    bool includeGenders,
    bool includeRegional,
    bool includeMega,
    bool includeGMax,
    bool includeOther,
    bool isShinyDex,
    String folderId, {
    bool includeTrades = false,
    bool includeGifts = false,
    bool includeGlitch = false,
    bool includeEvents = false,
    bool includeUnderleveled = false,
    List<String> eventRegions = const [],
    List<String> eventCategories = const [],
    List<String> eventTypes = const [],
    String eventViewMode = 'by_event',
    List<String> specialGames = const [],
  }) {
    final newDex = UserDex(
      id: const Uuid().v4(),
      title: title,
      region: region,
      includeGenders: includeGenders,
      includeRegional: includeRegional,
      includeMega: includeMega,
      includeGMax: includeGMax,
      includeOther: includeOther,
      includeTrades: includeTrades,
      includeGifts: includeGifts,
      includeGlitch: includeGlitch,
      includeEvents: includeEvents,
      includeUnderleveled: includeUnderleveled,
      eventRegions: eventRegions,
      eventCategories: eventCategories,
      eventTypes: eventTypes,
      eventViewMode: eventViewMode,
      specialGames: specialGames,
      isShinyDex: isShinyDex,
      caughtIds: [],
      shinyIds: [],
      ignoredIds: [],
      customBoxes: region == 'custom_empty'
          ? [CustomBoxState(title: "Box 1", pokemonIds: [], regionKey: region, columns: 6, rows: 5)]
          : [],
    );
    _userDexes.add(newDex);
    structure.putIfAbsent(folderId, () => []).add(newDex.id);

    db.saveUserDex(newDex);
    db.saveStructure(structure);
    triggerAutoUpload();
    notifyListeners();
    return newDex;
  }

  /// Saves the [dex] state to local SQLite and triggers an automated debounced cloud upload.
  Future<void> saveUserDexAndSync(UserDex dex) async {
    final index = _userDexes.indexWhere((d) => d.id == dex.id);
    if (index != -1) {
      _userDexes[index] = dex;
    } else {
      _userDexes.add(dex);
    }
    await db.saveUserDex(dex);
    triggerAutoUpload();
    notifyListeners();
  }

  /// Updates settings and metadata for the existing Dex with [id].
  Future<void> updateDex(
    String id,
    String title,
    bool includeGenders,
    bool includeRegional,
    bool includeMega,
    bool includeGMax,
    bool includeOther,
    bool isShinyDex, {
    bool? includeTrades,
    bool? includeGifts,
    bool? includeGlitch,
    bool? includeEvents,
    bool? includeUnderleveled,
    List<String>? eventRegions,
    List<String>? eventCategories,
    List<String>? eventTypes,
    String? eventViewMode,
    List<String>? specialGames,
  }) async {
    final index = _userDexes.indexWhere((d) => d.id == id);
    if (index != -1) {
      final old = _userDexes[index];
      final updated = old.copyWith(
        title: title,
        includeGenders: includeGenders,
        includeRegional: includeRegional,
        includeMega: includeMega,
        includeGMax: includeGMax,
        includeOther: includeOther,
        includeTrades: includeTrades,
        includeGifts: includeGifts,
        includeGlitch: includeGlitch,
        includeEvents: includeEvents,
        includeUnderleveled: includeUnderleveled,
        eventRegions: eventRegions,
        eventCategories: eventCategories,
        eventTypes: eventTypes,
        eventViewMode: eventViewMode,
        specialGames: specialGames,
        isShinyDex: isShinyDex,
      );
      _userDexes[index] = updated;
      notifyListeners();
      await db.saveUserDex(updated);
      triggerAutoUpload();
    }
  }

  Future<void> _loadEventData() async {
    try {
      final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
      final feed = EventFeedService(databaseDirectory: dbDir);
      try {
        final cached = await feed.loadCachedEvents();
        if (cached.isNotEmpty) {
          db.eventDistributionDao.applyLiveOverlay(cached);
        }
      } finally {
        feed.dispose();
      }
      eventDistributions = await db.getAllEventDistributions();
      ShinyLockService.registerEvents(eventDistributions);
    } catch (_) {
      eventDistributions = [];
    }
    try {
      eventInstances = await db.getAllEventInstances();
    } catch (_) {
      eventInstances = [];
    }
  }

  /// Pure cooldown guard for daily background event feed refresh.
  static bool shouldAutoRefreshEventFeed({
    required bool enabled,
    required int lastRefreshMs,
    required int nowMs,
    Duration interval = EventFeedService.defaultAutoRefreshInterval,
  }) {
    if (!enabled) return false;
    if (lastRefreshMs <= 0) return true;
    return (nowMs - lastRefreshMs) >= interval.inMilliseconds;
  }

  /// Non-blocking daily refresh of `events_updates.json` when enabled in Settings.
  Future<void> maybeAutoRefreshEventFeed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('autoRefreshEventFeed') ?? true;
      final lastMs = prefs.getInt('lastEventFeedRefreshMs') ?? 0;
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      if (!shouldAutoRefreshEventFeed(
        enabled: enabled,
        lastRefreshMs: lastMs,
        nowMs: nowMs,
      )) {
        return;
      }
      final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
      final feed = EventFeedService(databaseDirectory: dbDir);
      try {
        final latest = await feed.fetchAndCacheLatest();
        await prefs.setInt('lastEventFeedRefreshMs', nowMs);
        if (latest.isNotEmpty) {
          db.eventDistributionDao.applyLiveOverlay(latest);
          eventDistributions = await db.getAllEventDistributions(forceRefresh: true);
          ShinyLockService.registerEvents(eventDistributions);
          onEventStreamNotify?.call('events_feed_updated', {'count': latest.length});
          if (!_isDisposed) notifyListeners();
        }
      } finally {
        feed.dispose();
      }
    } catch (_) {
      // Offline / transient network errors fail silently on background auto-refresh.
    }
  }

  /// Refreshes the optional `events_updates.json` live overlay from GitHub Release `data-latest`.
  Future<List<EventDistribution>> refreshEventFeed({String? feedUrl}) async {
    final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
    final feed = EventFeedService(
      databaseDirectory: dbDir,
      feedUrl: feedUrl ?? EventFeedService.defaultFeedUrl,
    );
    try {
      final latest = await feed.fetchAndCacheLatest();
      db.eventDistributionDao.applyLiveOverlay(latest);
      eventDistributions = await db.getAllEventDistributions(forceRefresh: true);
      ShinyLockService.registerEvents(eventDistributions);
      onEventStreamNotify?.call('events_feed_updated', {'count': latest.length});
      NotificationHelper.showSuccess(t.event_feed_updated);
      notifyListeners();
      return latest;
    } catch (e) {
      NotificationHelper.showError('${t.error} $e');
      return const [];
    } finally {
      feed.dispose();
    }
  }

  /// Clears the cached `events_updates.json` overlay and reloads base `pokedex.sqlite` events.
  Future<void> resetEventFeedOverlay() async {
    final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
    final feed = EventFeedService(databaseDirectory: dbDir);
    try {
      await feed.clearCache();
      db.eventDistributionDao.clearLiveOverlay();
      eventDistributions = await db.getAllEventDistributions(forceRefresh: true);
      ShinyLockService.registerEvents(eventDistributions);
      onEventStreamNotify?.call('events_feed_updated', {'reset': true});
      notifyListeners();
    } finally {
      feed.dispose();
    }
  }

  /// Returns active collector instances belonging to [dexId].
  List<EventInstance> getEventInstancesForDex(String dexId) => eventInstances
      .where((i) => i.dexId == dexId && !i.isDeleted)
      .toList(growable: false);

  /// Saves (inserts or updates) an [EventInstance] and notifies listeners + Live-API clients.
  Future<void> saveEventInstanceAndSync(EventInstance instance) async {
    await db.saveEventInstance(instance);
    final idx = eventInstances.indexWhere((i) => i.id == instance.id);
    if (idx >= 0) {
      eventInstances[idx] = instance;
    } else {
      eventInstances = [...eventInstances, instance];
    }
    onEventStreamNotify?.call('event_instances_updated', {
      'dexId': instance.dexId,
      'eventId': instance.eventId,
      'instanceId': instance.id,
    });
    triggerAutoUpload();
    notifyListeners();
  }

  /// Soft-deletes an [EventInstance] and notifies listeners + Live-API clients.
  Future<void> deleteEventInstanceAndSync(String dexId, String instanceId) async {
    await db.deleteEventInstance(instanceId);
    eventInstances = eventInstances.where((i) => i.id != instanceId).toList();
    onEventStreamNotify?.call('event_instances_updated', {
      'dexId': dexId,
      'instanceId': instanceId,
      'deleted': true,
    });
    triggerAutoUpload();
    notifyListeners();
  }

  /// Deletes the Dex with [id] from local memory, database, and folder structure sequentially.
  Future<void> deleteDex(String id) async {
    _userDexes.removeWhere((d) => d.id == id);
    for (final dex in _userDexes) {
      if (dex.syncLinks.any((l) => l.targetDexId == id)) {
        dex.syncLinks =
            dex.syncLinks.where((l) => l.targetDexId != id).toList();
      }
    }
    eventInstances = eventInstances.where((i) => i.dexId != id).toList();
    for (var key in structure.keys) {
      structure[key]?.remove(id);
    }
    notifyListeners();
    await _runBeforeDexDeletedHooks();
    await db.deleteUserDex(id);
    await db.saveStructure(structure);
    await _runAfterDexDeletedHooks();
    triggerAutoUpload();
  }

  /// Creates a new visual folder container with [title] inside [currentFolderId].
  void createFolder(String title, String currentFolderId) {
    final folder = DexFolder(id: 'folder_${const Uuid().v4()}', title: title);
    _folders.add(folder);
    structure.putIfAbsent(currentFolderId, () => []).add(folder.id);

    db.saveFolder(folder);
    db.saveStructure(structure);
    triggerAutoUpload();
    notifyListeners();
  }

  /// Renames the folder identified by [id] to [newTitle].
  void renameFolder(String id, String newTitle) {
    final idx = _folders.indexWhere((f) => f.id == id);
    if (idx != -1) {
      _folders[idx] = DexFolder(id: id, title: newTitle);
      db.saveFolder(_folders[idx]);
      triggerAutoUpload();
      notifyListeners();
    }
  }

  /// Deletes the folder with [folderId], either recursively removing all descendants
  /// or promoting direct children one level up to its parent (fallback `'root'`).
  Future<void> deleteFolder(String folderId, bool recursive) async {
    if (recursive) {
      await _runBeforeDexDeletedHooks();
    }
    await db.deleteFolder(folderId, recursive: recursive);

    if (!recursive) {
      String targetParentId = 'root';
      for (final entry in structure.entries) {
        if (entry.value.contains(folderId)) {
          targetParentId = entry.key == folderId ? 'root' : entry.key;
          break;
        }
      }

      final childrenToRescue = List<String>.from(structure[folderId] ?? const <String>[]);
      structure.remove(folderId);
      for (final list in structure.values) {
        list.remove(folderId);
      }

      final targetList = structure.putIfAbsent(targetParentId, () => []);
      for (final child in childrenToRescue) {
        if (child != folderId && child != targetParentId && !targetList.contains(child)) {
          targetList.add(child);
        }
      }

      _folders.removeWhere((f) => f.id == folderId);
    } else {
      final knownFolderIds = _folders.map((f) => f.id).toSet();
      final folderIdsToDelete = <String>{folderId};
      final dexIdsToDelete = <String>{};
      final visited = <String>{folderId};
      final queue = <String>[folderId];

      while (queue.isNotEmpty) {
        final current = queue.removeAt(0);
        final children = structure[current] ?? const <String>[];
        for (final child in children) {
          if (child.isEmpty || !visited.add(child)) continue;
          if (child.startsWith('folder_') || knownFolderIds.contains(child)) {
            folderIdsToDelete.add(child);
            queue.add(child);
          } else {
            dexIdsToDelete.add(child);
          }
        }
      }

      for (final fId in folderIdsToDelete) {
        structure.remove(fId);
      }
      for (final list in structure.values) {
        list.removeWhere(
          (id) => folderIdsToDelete.contains(id) || dexIdsToDelete.contains(id),
        );
      }

      _folders.removeWhere((f) => folderIdsToDelete.contains(f.id));
      _userDexes.removeWhere((d) => dexIdsToDelete.contains(d.id));
      eventInstances =
          eventInstances.where((i) => !dexIdsToDelete.contains(i.dexId)).toList();
      await _runAfterDexDeletedHooks();
    }

    triggerAutoUpload();
    notifyListeners();
  }

  /// Moves an item (Dex or folder) identified by [itemId] into [newParentId].
  void moveItem(String itemId, String newParentId) {
    for (var key in structure.keys) {
      structure[key]?.remove(itemId);
    }
    structure.putIfAbsent(newParentId, () => []).add(itemId);
    db.saveStructure(structure);
    triggerAutoUpload();
    notifyListeners();
  }

  /// Updates the visual order of child items under [parentId] to match [newOrder].
  void updateStructureOrder(String parentId, List<String> newOrder) {
    structure[parentId] = newOrder;
    db.saveStructure(structure);
    triggerAutoUpload();
    notifyListeners();
  }

  /// Reorders an item within [folderId] from [oldIndex] to [newIndex].
  void reorderItem(String folderId, int oldIndex, int newIndex) {
    if (!structure.containsKey(folderId)) return;

    final list = structure[folderId]!;
    if (oldIndex < 0 ||
        oldIndex >= list.length ||
        newIndex < 0 ||
        newIndex >= list.length) {
      return;
    }

    if (oldIndex == newIndex) return;

    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);

    db.saveStructure(structure);
    triggerAutoUpload();
    notifyListeners();
  }

  /// Returns whether [potentialChildId] is a nested descendant of [parentId].
  bool isDescendant(String parentId, String potentialChildId) {
    if (parentId == potentialChildId) return true;
    final children = structure[parentId] ?? [];
    for (String child in children) {
      if (child.startsWith('folder_') && isDescendant(child, potentialChildId)) {
        return true;
      }
    }
    return false;
  }

  static void _recordPendingStatus(
    Map<String, ({bool? isCaught, bool? isShiny, bool? isAlpha})> pending,
    String id, {
    bool? isCaught,
    bool? isShiny,
    bool? isAlpha,
  }) {
    if (id.isEmpty || (isCaught == null && isShiny == null && isAlpha == null)) {
      return;
    }
    final prev = pending[id];
    pending[id] = (
      isCaught: isCaught ?? prev?.isCaught,
      isShiny: isShiny ?? prev?.isShiny,
      isAlpha: isAlpha ?? prev?.isAlpha,
    );
  }

  void _flushPendingStatusUpdates(
    String dexId,
    Map<String, ({bool? isCaught, bool? isShiny, bool? isAlpha})> pending,
  ) {
    if (pending.isEmpty) return;
    final items = pending.entries
        .map(
          (e) => PokemonStatusBatchItem(
            uniqueId: e.key,
            isCaught: e.value.isCaught,
            isShiny: e.value.isShiny,
            isAlpha: e.value.isAlpha,
          ),
        )
        .toList(growable: false);
    unawaited(db.saveMultiplePokemonStatuses(dexId, items));
  }

  void _unmarkStatusForPokemon(
    String dexId,
    UserDex dex,
    String pokemonUniqueId, {
    required bool isCaughtStatus,
    required bool isShinyStatus,
    bool isAlphaStatus = false,
    Map<String, ({bool? isCaught, bool? isShiny, bool? isAlpha})>?
        pendingUpdates,
  }) {
    final isInstance = pokemonUniqueId.contains('__');
    final baseId = DexLogicHelper.getBaseId(pokemonUniqueId);
    final rawBaseNumber = baseId.split('_').first;
    final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

    final isMaleVariant = baseId == '${rawBaseNumber}_m' ||
        pokemonUniqueId == '${rawBaseNumber}_m' ||
        baseId == '${rawBaseNumber}_male' ||
        pokemonUniqueId == '${rawBaseNumber}_male';
    final isFemaleVariant = baseId == '${rawBaseNumber}_f' ||
        pokemonUniqueId == '${rawBaseNumber}_f' ||
        baseId == '${rawBaseNumber}_female' ||
        pokemonUniqueId == '${rawBaseNumber}_female';

    bool matchesBase(String id) {
      final boxBase = DexLogicHelper.getBaseId(id);
      final rawBoxNumber = boxBase.split('_').first;
      if (boxBase == baseId) return true;
      if (rawBoxNumber == rawBaseNumber) {
        if (!DexLogicHelper.isSecondaryForm(baseId) && !DexLogicHelper.isSecondaryForm(boxBase)) {
          if (isMaleVariant) {
            return boxBase == '${rawBaseNumber}_m' || boxBase == '${rawBaseNumber}_male';
          }
          if (isFemaleVariant) {
            return boxBase == '${rawBaseNumber}_f' || boxBase == '${rawBaseNumber}_female';
          }
          return true;
        }
      }
      return false;
    }

    void removeId(String id) {
      final bool hadShiny = isCaughtStatus && dex.shinyIds.contains(id);
      final bool hadAlpha = isCaughtStatus && dex.alphaIds.contains(id);

      if (isCaughtStatus) dex.caughtIds.remove(id);
      if (isShinyStatus || hadShiny) dex.shinyIds.remove(id);
      if (isAlphaStatus || hadAlpha) dex.alphaIds.remove(id);

      final isCaughtVal = isCaughtStatus ? false : null;
      final isShinyVal = (isShinyStatus || hadShiny) ? false : null;
      final isAlphaVal = (isAlphaStatus || hadAlpha) ? false : null;

      if (pendingUpdates != null) {
        _recordPendingStatus(
          pendingUpdates,
          id,
          isCaught: isCaughtVal,
          isShiny: isShinyVal,
          isAlpha: isAlphaVal,
        );
      } else {
        db.savePokemonStatus(
          dexId,
          id,
          isCaught: isCaughtVal,
          isShiny: isShinyVal,
          isAlpha: isAlphaVal,
        );
      }
    }

    bool checkOtherGenderHasStatus() {
      if (isMaleVariant) {
        final femaleIds = ['${rawBaseNumber}_f', '${rawBaseNumber}_female'];
        return (isCaughtStatus && femaleIds.any(dex.caughtIds.contains)) ||
            (isShinyStatus && femaleIds.any(dex.shinyIds.contains)) ||
            (isAlphaStatus && femaleIds.any(dex.alphaIds.contains));
      } else if (isFemaleVariant) {
        final maleIds = ['${rawBaseNumber}_m', '${rawBaseNumber}_male', '${rawBaseNumber}_normal'];
        return (isCaughtStatus && maleIds.any(dex.caughtIds.contains)) ||
            (isShinyStatus && maleIds.any(dex.shinyIds.contains)) ||
            (isAlphaStatus && maleIds.any(dex.alphaIds.contains));
      }
      return false;
    }

    void cleanupOrphanedRawNumber() {
      if (!isSecondary || isMaleVariant || isFemaleVariant) return;
      final poke = allPokemon
          .where((p) => p.id == int.tryParse(rawBaseNumber))
          .firstOrNull;
      final hasCanonicalBaseForm =
          poke == null ||
          poke.forms.isEmpty ||
          poke.forms.any(
            (f) => DexLogicHelper.canonicalBaseFormNames.contains(
              f.name.toLowerCase(),
            ),
          );
      if (hasCanonicalBaseForm) return;

      final formPrefix = '${rawBaseNumber}_';
      final hasRemainingFormInTargetStatus =
          (isCaughtStatus && dex.caughtIds.any((id) => id.startsWith(formPrefix))) ||
          (isShinyStatus && dex.shinyIds.any((id) => id.startsWith(formPrefix))) ||
          (isAlphaStatus && dex.alphaIds.any((id) => id.startsWith(formPrefix)));
      if (!hasRemainingFormInTargetStatus) {
        removeId(rawBaseNumber);
      }
    }

    if (isInstance) {
      removeId(pokemonUniqueId);
      final hasOtherInstance = dex.customBoxes
          .expand((b) => b.pokemonIds)
          .any((id) =>
              id != pokemonUniqueId &&
              id.contains('__') &&
              matchesBase(id) &&
              ((isCaughtStatus && dex.caughtIds.contains(id)) ||
                  (isShinyStatus && dex.shinyIds.contains(id)) ||
                  (isAlphaStatus && dex.alphaIds.contains(id))));

      if (!hasOtherInstance) {
        removeId(baseId);
        if (isMaleVariant || isFemaleVariant) {
          if (!checkOtherGenderHasStatus()) {
            removeId(rawBaseNumber);
          }
        } else if (!isSecondary) {
          if (rawBaseNumber != baseId) {
            removeId(rawBaseNumber);
          }
          if ('${rawBaseNumber}_normal' != baseId) {
            removeId('${rawBaseNumber}_normal');
          }
          removeId('${rawBaseNumber}_m');
          removeId('${rawBaseNumber}_f');
        }
        cleanupOrphanedRawNumber();
      }
    } else {
      removeId(pokemonUniqueId);
      removeId(baseId);

      if (isMaleVariant || isFemaleVariant) {
        if (!checkOtherGenderHasStatus()) {
          removeId(rawBaseNumber);
        }
      } else if (!isSecondary) {
        if (rawBaseNumber != pokemonUniqueId && rawBaseNumber != baseId) {
          removeId(rawBaseNumber);
        }
        if ('${rawBaseNumber}_normal' != pokemonUniqueId && '${rawBaseNumber}_normal' != baseId) {
          removeId('${rawBaseNumber}_normal');
        }
        removeId('${rawBaseNumber}_m');
        removeId('${rawBaseNumber}_f');
      }

      for (var box in dex.customBoxes) {
        for (var id in box.pokemonIds) {
          if (id.contains('__') && matchesBase(id)) {
            removeId(id);
          }
        }
      }

      // Also clean up any matching instance IDs present in caughtIds, shinyIds, or alphaIds
      // (e.g. from previous custom box sessions, cloud sync, or when customBoxes is empty)
      final instanceIdsToRemove = <String>{};
      if (isCaughtStatus) {
        instanceIdsToRemove.addAll(
          dex.caughtIds.where((id) => id.contains('__') && matchesBase(id)),
        );
      }
      if (isShinyStatus) {
        instanceIdsToRemove.addAll(
          dex.shinyIds.where((id) => id.contains('__') && matchesBase(id)),
        );
      }
      if (isAlphaStatus) {
        instanceIdsToRemove.addAll(
          dex.alphaIds.where((id) => id.contains('__') && matchesBase(id)),
        );
      }
      for (final id in instanceIdsToRemove) {
        removeId(id);
      }

      cleanupOrphanedRawNumber();
    }
  }

  /// Toggles the caught status of [pokemonUniqueId] within the Dex identified by [dexId].
  /// Optionally sets an explicit [targetState].
  void togglePokemon(
    String dexId,
    String pokemonUniqueId, {
    bool? targetState,
    bool propagateSync = true,
  }) {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];
    final isCurrentlyCaught = DexLogicHelper.isPokemonCaught(dex, pokemonUniqueId);
    final isCaught = targetState ?? !isCurrentlyCaught;

    if (dex.isShinyDex &&
        isCaught &&
        ShinyLockService.isUniqueIdBlockingShinyLock(
          pokemonUniqueId,
          dexRegion: dex.region,
        )) {
      return;
    }

    final isInstance = pokemonUniqueId.contains('__');
    final baseId = DexLogicHelper.getBaseId(pokemonUniqueId);
    final rawBaseNumber = baseId.split('_').first;
    final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

    final pendingUpdates =
        <String, ({bool? isCaught, bool? isShiny, bool? isAlpha})>{};

    if (isCaught) {
      if (!dex.caughtIds.contains(pokemonUniqueId)) {
        dex.caughtIds.add(pokemonUniqueId);
      }
      _recordPendingStatus(pendingUpdates, pokemonUniqueId, isCaught: true);

      if (!isSecondary && !dex.caughtIds.contains(rawBaseNumber)) {
        dex.caughtIds.add(rawBaseNumber);
        _recordPendingStatus(pendingUpdates, rawBaseNumber, isCaught: true);
      }

      if (isInstance) {
        final wasBaseIdCaught = dex.caughtIds.contains(baseId);
        final hadOtherInstanceCaught = dex.caughtIds.any((id) =>
            id != pokemonUniqueId && id.startsWith('${baseId}__'));

        if (baseId.isNotEmpty && !wasBaseIdCaught) {
          dex.caughtIds.add(baseId);
          _recordPendingStatus(pendingUpdates, baseId, isCaught: true);
        }
        if (wasBaseIdCaught && !hadOtherInstanceCaught) {
          final allInst = dex.customBoxes
              .expand((b) => b.pokemonIds)
              .where((id) =>
                  !DexLogicHelper.isPlaceholder(id) &&
                  DexLogicHelper.getBaseId(id) == baseId)
              .toList();
          if (allInst.isNotEmpty && allInst.first != pokemonUniqueId) {
            final primaryInst = allInst.first;
            if (!dex.caughtIds.contains(primaryInst)) {
              dex.caughtIds.add(primaryInst);
              _recordPendingStatus(pendingUpdates, primaryInst, isCaught: true);
            }
          }
        }
      } else {
        if (baseId != pokemonUniqueId) {
          if (!dex.caughtIds.contains(baseId)) {
            dex.caughtIds.add(baseId);
          }
          _recordPendingStatus(pendingUpdates, baseId, isCaught: true);
        }
        for (var box in dex.customBoxes) {
          for (var id in box.pokemonIds) {
            if (id.contains('__') && DexLogicHelper.getBaseId(id) == baseId) {
              if (!dex.caughtIds.contains(id)) {
                dex.caughtIds.add(id);
              }
              _recordPendingStatus(pendingUpdates, id, isCaught: true);
            }
          }
        }
      }
    } else {
      _unmarkStatusForPokemon(
        dexId,
        dex,
        pokemonUniqueId,
        isCaughtStatus: true,
        isShinyStatus: false,
        pendingUpdates: pendingUpdates,
      );
    }

    if (dex.isShinyDex) {
      final isCurrentlyShiny = DexLogicHelper.isPokemonShiny(dex, pokemonUniqueId);
      if (isCurrentlyShiny != isCaught) {
        if (isCaught) {
          if (!dex.shinyIds.contains(pokemonUniqueId)) {
            dex.shinyIds.add(pokemonUniqueId);
          }
          _recordPendingStatus(pendingUpdates, pokemonUniqueId, isShiny: true);
          if (!isSecondary && !dex.shinyIds.contains(rawBaseNumber)) {
            dex.shinyIds.add(rawBaseNumber);
            _recordPendingStatus(pendingUpdates, rawBaseNumber, isShiny: true);
          }
          if (isInstance) {
            final wasBaseIdShiny = dex.shinyIds.contains(baseId);
            final hadOtherInstanceShiny = dex.shinyIds.any((id) =>
                id != pokemonUniqueId && id.startsWith('${baseId}__'));

            if (baseId.isNotEmpty && !wasBaseIdShiny) {
              dex.shinyIds.add(baseId);
              _recordPendingStatus(pendingUpdates, baseId, isShiny: true);
            }
            if (wasBaseIdShiny && !hadOtherInstanceShiny) {
              final allInst = dex.customBoxes
                  .expand((b) => b.pokemonIds)
                  .where((id) =>
                      !DexLogicHelper.isPlaceholder(id) &&
                      DexLogicHelper.getBaseId(id) == baseId)
                  .toList();
              if (allInst.isNotEmpty && allInst.first != pokemonUniqueId) {
                final primaryInst = allInst.first;
                if (!dex.shinyIds.contains(primaryInst)) {
                  dex.shinyIds.add(primaryInst);
                  _recordPendingStatus(pendingUpdates, primaryInst, isShiny: true);
                }
              }
            }
          } else {
            if (baseId != pokemonUniqueId) {
              if (!dex.shinyIds.contains(baseId)) {
                dex.shinyIds.add(baseId);
              }
              _recordPendingStatus(pendingUpdates, baseId, isShiny: true);
            }
            for (var box in dex.customBoxes) {
              for (var id in box.pokemonIds) {
                if (id.contains('__') && DexLogicHelper.getBaseId(id) == baseId) {
                  if (!dex.shinyIds.contains(id)) dex.shinyIds.add(id);
                  _recordPendingStatus(pendingUpdates, id, isShiny: true);
                }
              }
            }
          }
        } else {
          _unmarkStatusForPokemon(
            dexId,
            dex,
            pokemonUniqueId,
            isCaughtStatus: false,
            isShinyStatus: true,
            pendingUpdates: pendingUpdates,
          );
        }
      }
    }

    _flushPendingStatusUpdates(dexId, pendingUpdates);
    triggerAutoUpload();

    if (propagateSync) {
      _propagateCrossDexSyncSync(
        dexId,
        pokemonUniqueId,
        isCaught: isCaught,
        isShiny: dex.isShinyDex ? isCaught : null,
      );
    } else {
      _lastSyncedDexIds = const [];
    }

    _notifyDexChanged([dexId, ..._lastSyncedDexIds]);
  }

  void toggleShiny(
    String dexId,
    String pokemonUniqueId, {
    bool? targetState,
    bool propagateSync = true,
  }) {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];
    final isCurrentlyShiny = DexLogicHelper.isPokemonShiny(dex, pokemonUniqueId);
    final isShiny = targetState ?? !isCurrentlyShiny;

    if (isShiny &&
        ShinyLockService.isUniqueIdBlockingShinyLock(
          pokemonUniqueId,
          dexRegion: dex.region,
        )) {
      return;
    }

    final isInstance = pokemonUniqueId.contains('__');
    final baseId = DexLogicHelper.getBaseId(pokemonUniqueId);
    final rawBaseNumber = baseId.split('_').first;
    final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

    final pendingUpdates =
        <String, ({bool? isCaught, bool? isShiny, bool? isAlpha})>{};

    if (isShiny) {
      if (!dex.shinyIds.contains(pokemonUniqueId)) {
        dex.shinyIds.add(pokemonUniqueId);
      }
      _recordPendingStatus(pendingUpdates, pokemonUniqueId, isShiny: true);

      if (!isSecondary && !dex.shinyIds.contains(rawBaseNumber)) {
        dex.shinyIds.add(rawBaseNumber);
        _recordPendingStatus(pendingUpdates, rawBaseNumber, isShiny: true);
      }

      if (isInstance) {
        final wasBaseIdShiny = dex.shinyIds.contains(baseId);
        final hadOtherInstanceShiny = dex.shinyIds.any((id) =>
            id != pokemonUniqueId && id.startsWith('${baseId}__'));

        if (baseId.isNotEmpty && !wasBaseIdShiny) {
          dex.shinyIds.add(baseId);
          _recordPendingStatus(pendingUpdates, baseId, isShiny: true);
        }
        if (wasBaseIdShiny && !hadOtherInstanceShiny) {
          final allInst = dex.customBoxes
              .expand((b) => b.pokemonIds)
              .where((id) =>
                  !DexLogicHelper.isPlaceholder(id) &&
                  DexLogicHelper.getBaseId(id) == baseId)
              .toList();
          if (allInst.isNotEmpty && allInst.first != pokemonUniqueId) {
            final primaryInst = allInst.first;
            if (!dex.shinyIds.contains(primaryInst)) {
              dex.shinyIds.add(primaryInst);
              _recordPendingStatus(pendingUpdates, primaryInst, isShiny: true);
            }
          }
        }
      } else {
        if (baseId != pokemonUniqueId) {
          if (!dex.shinyIds.contains(baseId)) {
            dex.shinyIds.add(baseId);
          }
          _recordPendingStatus(pendingUpdates, baseId, isShiny: true);
        }
        for (var box in dex.customBoxes) {
          for (var id in box.pokemonIds) {
            if (id.contains('__') && DexLogicHelper.getBaseId(id) == baseId) {
              if (!dex.shinyIds.contains(id)) {
                dex.shinyIds.add(id);
              }
              _recordPendingStatus(pendingUpdates, id, isShiny: true);
            }
          }
        }
      }
    } else {
      _unmarkStatusForPokemon(
        dexId,
        dex,
        pokemonUniqueId,
        isCaughtStatus: false,
        isShinyStatus: true,
        pendingUpdates: pendingUpdates,
      );
    }

    if (dex.isShinyDex) {
      final isCurrentlyCaught = DexLogicHelper.isPokemonCaught(dex, pokemonUniqueId);
      if (isCurrentlyCaught != isShiny) {
        if (isShiny) {
          if (!dex.caughtIds.contains(pokemonUniqueId)) {
            dex.caughtIds.add(pokemonUniqueId);
          }
          _recordPendingStatus(pendingUpdates, pokemonUniqueId, isCaught: true);
          if (!isSecondary && !dex.caughtIds.contains(rawBaseNumber)) {
            dex.caughtIds.add(rawBaseNumber);
            _recordPendingStatus(pendingUpdates, rawBaseNumber, isCaught: true);
          }
          if (isInstance) {
            final wasBaseIdCaught = dex.caughtIds.contains(baseId);
            final hadOtherInstanceCaught = dex.caughtIds.any((id) =>
                id != pokemonUniqueId && id.startsWith('${baseId}__'));

            if (baseId.isNotEmpty && !wasBaseIdCaught) {
              dex.caughtIds.add(baseId);
              _recordPendingStatus(pendingUpdates, baseId, isCaught: true);
            }
            if (wasBaseIdCaught && !hadOtherInstanceCaught) {
              final allInst = dex.customBoxes
                  .expand((b) => b.pokemonIds)
                  .where((id) =>
                      !DexLogicHelper.isPlaceholder(id) &&
                      DexLogicHelper.getBaseId(id) == baseId)
                  .toList();
              if (allInst.isNotEmpty && allInst.first != pokemonUniqueId) {
                final primaryInst = allInst.first;
                if (!dex.caughtIds.contains(primaryInst)) {
                  dex.caughtIds.add(primaryInst);
                  _recordPendingStatus(pendingUpdates, primaryInst, isCaught: true);
                }
              }
            }
          } else {
            if (baseId != pokemonUniqueId) {
              if (!dex.caughtIds.contains(baseId)) {
                dex.caughtIds.add(baseId);
              }
              _recordPendingStatus(pendingUpdates, baseId, isCaught: true);
            }
            for (var box in dex.customBoxes) {
              for (var id in box.pokemonIds) {
                if (id.contains('__') && DexLogicHelper.getBaseId(id) == baseId) {
                  if (!dex.caughtIds.contains(id)) dex.caughtIds.add(id);
                  _recordPendingStatus(pendingUpdates, id, isCaught: true);
                }
              }
            }
          }
        } else {
          _unmarkStatusForPokemon(
            dexId,
            dex,
            pokemonUniqueId,
            isCaughtStatus: true,
            isShinyStatus: false,
            pendingUpdates: pendingUpdates,
          );
        }
      }
    }

    _flushPendingStatusUpdates(dexId, pendingUpdates);
    triggerAutoUpload();

    if (propagateSync) {
      _propagateCrossDexSyncSync(
        dexId,
        pokemonUniqueId,
        isCaught: dex.isShinyDex ? isShiny : null,
        isShiny: isShiny,
      );
    } else {
      _lastSyncedDexIds = const [];
    }

    _notifyDexChanged([dexId, ..._lastSyncedDexIds]);
  }

  Future<void> markPokemonCaughtAndShiny(
    String dexId,
    String uniqueId, {
    bool propagateSync = true,
  }) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];

    String normalizedId = uniqueId;
    if (!normalizedId.contains('_')) {
      final poke = allPokemon.where((p) => p.id == int.tryParse(normalizedId)).firstOrNull;
      final formName = poke?.forms.firstOrNull?.name ?? 'normal';
      normalizedId = '${normalizedId}_$formName';
    }

    final isInstance = normalizedId.contains('__');
    final baseId = DexLogicHelper.getBaseId(normalizedId);
    final rawBaseNumber = baseId.split('_').first;

    bool matchesBase(String id) {
      final boxBase = DexLogicHelper.getBaseId(id);
      final rawBoxNumber = boxBase.split('_').first;
      if (boxBase == baseId) return true;
      if (rawBoxNumber == rawBaseNumber) {
        if (!DexLogicHelper.isSecondaryForm(baseId) && !DexLogicHelper.isSecondaryForm(boxBase)) {
          return true;
        }
      }
      return false;
    }

    // 1. Mark as Caught
    if (!dex.caughtIds.contains(normalizedId)) {
      dex.caughtIds.add(normalizedId);
    }
    await db.savePokemonStatus(dexId, normalizedId, isCaught: true);

    if (!DexLogicHelper.isSecondaryForm(baseId) && !dex.caughtIds.contains(rawBaseNumber)) {
      dex.caughtIds.add(rawBaseNumber);
      await db.savePokemonStatus(dexId, rawBaseNumber, isCaught: true);
    }

    if (uniqueId != normalizedId) {
      if (!dex.caughtIds.contains(uniqueId)) {
        dex.caughtIds.add(uniqueId);
      }
      await db.savePokemonStatus(dexId, uniqueId, isCaught: true);
    }

    if (isInstance) {
      if (baseId.isNotEmpty && !dex.caughtIds.contains(baseId)) {
        dex.caughtIds.add(baseId);
        await db.savePokemonStatus(dexId, baseId, isCaught: true);
      }
    } else {
      String? firstUncaught;
      for (var box in dex.customBoxes) {
        for (var id in box.pokemonIds) {
          if (id.contains('__') && matchesBase(id) && !dex.caughtIds.contains(id)) {
            firstUncaught = id;
            break;
          }
        }
        if (firstUncaught != null) break;
      }
      if (firstUncaught != null) {
        dex.caughtIds.add(firstUncaught);
        await db.savePokemonStatus(dexId, firstUncaught, isCaught: true);
      }
    }

    // Gender dex support
    final poke = allPokemon.where((p) => p.id == int.tryParse(rawBaseNumber)).firstOrNull;
    final bool hasGenderDiff = poke == null ? true : poke.hasGenderDifferences;
    if (dex.includeGenders && hasGenderDiff && !DexLogicHelper.isSecondaryForm(baseId)) {
      final maleId = '${rawBaseNumber}_m';
      final femaleId = '${rawBaseNumber}_f';
      final genderTarget = (!dex.caughtIds.contains(maleId)) ? maleId : femaleId;
      if (!dex.caughtIds.contains(genderTarget)) {
        dex.caughtIds.add(genderTarget);
        await db.savePokemonStatus(dexId, genderTarget, isCaught: true);
      }
      if (!dex.shinyIds.contains(genderTarget)) {
        dex.shinyIds.add(genderTarget);
        await db.savePokemonStatus(dexId, genderTarget, isShiny: true);
      }
    }

    // 2. Mark as Shiny
    if (!dex.shinyIds.contains(normalizedId)) {
      dex.shinyIds.add(normalizedId);
    }
    await db.savePokemonStatus(dexId, normalizedId, isShiny: true);

    if (!DexLogicHelper.isSecondaryForm(baseId) && !dex.shinyIds.contains(rawBaseNumber)) {
      dex.shinyIds.add(rawBaseNumber);
      await db.savePokemonStatus(dexId, rawBaseNumber, isShiny: true);
    }

    if (uniqueId != normalizedId) {
      if (!dex.shinyIds.contains(uniqueId)) {
        dex.shinyIds.add(uniqueId);
      }
      await db.savePokemonStatus(dexId, uniqueId, isShiny: true);
    }

    if (isInstance) {
      if (baseId.isNotEmpty && !dex.shinyIds.contains(baseId)) {
        dex.shinyIds.add(baseId);
        await db.savePokemonStatus(dexId, baseId, isShiny: true);
      }
    } else {
      String? firstUnshiny;
      for (var box in dex.customBoxes) {
        for (var id in box.pokemonIds) {
          if (id.contains('__') && matchesBase(id) && !dex.shinyIds.contains(id)) {
            firstUnshiny = id;
            break;
          }
        }
        if (firstUnshiny != null) break;
      }
      if (firstUnshiny != null) {
        dex.shinyIds.add(firstUnshiny);
        await db.savePokemonStatus(dexId, firstUnshiny, isShiny: true);
      }
    }

    if (propagateSync) {
      await Future.wait(
        _propagateCrossDexSyncSync(
          dexId,
          normalizedId,
          isCaught: true,
          isShiny: true,
        ),
      );
    } else {
      _lastSyncedDexIds = const [];
    }

    triggerAutoUpload();
    _notifyDexChanged([dexId, ..._lastSyncedDexIds]);
  }

  void ignorePokemon(String dexId, String pokemonUniqueId) {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];
    if (!dex.ignoredIds.contains(pokemonUniqueId)) {
      dex.ignoredIds.add(pokemonUniqueId);
      db.savePokemonStatus(dexId, pokemonUniqueId, isIgnored: true);
      triggerAutoUpload();
      _notifyDexChanged([dexId]);
    }
  }

  void restorePokemon(String dexId, String pokemonUniqueId) {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];
    final baseId = DexLogicHelper.getBaseId(pokemonUniqueId);
    final isGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
    final canMatchCanonicalAliases =
        baseId.isNotEmpty &&
        !DexLogicHelper.isSecondaryForm(baseId) &&
        !isGenderVariant &&
        !baseId.startsWith('move_') &&
        !baseId.startsWith('ability_') &&
        !baseId.contains('_special_');
    final canonical = canMatchCanonicalAliases
        ? DexLogicHelper.normalizeCanonicalId(baseId)
        : '';

    final toRemove = <String>{};
    for (final existing in dex.ignoredIds) {
      if (existing == pokemonUniqueId || existing == baseId) {
        toRemove.add(existing);
      } else if (canMatchCanonicalAliases &&
          DexLogicHelper.normalizeCanonicalId(existing) == canonical) {
        toRemove.add(existing);
      }
    }

    if (toRemove.isEmpty) {
      dex.ignoredIds.remove(pokemonUniqueId);
      db.savePokemonStatus(dexId, pokemonUniqueId, isIgnored: false);
    } else {
      dex.ignoredIds.removeWhere(toRemove.contains);
      for (final removedId in toRemove) {
        db.savePokemonStatus(dexId, removedId, isIgnored: false);
      }
    }
    triggerAutoUpload();
    _notifyDexChanged([dexId]);
  }

  Future<void> importJsonData() async {
    final data = await DexStorageService.importDexes(this);
    if (data is Map<String, dynamic>) {
      await restoreFromJsonData(data);
    }
  }

  /// Picks a `.zip` full backup (including proof media files) and restores it.
  Future<bool> importZipData() async {
    final data = await DexStorageService.importFullBackupZipData();
    if (data == null) return false;
    return restoreFromJsonData(data);
  }

  /// Validates and restores a full backup (legacy `dexes` or Cloud Sync v2 payload),
  /// replacing local Dexes, folders, structure, and non-deleted Shiny Hunts.
  ///
  /// Returns `false` without modifying local data if [data] contains no valid Dexes.
  @visibleForTesting
  Future<bool> restoreFromJsonData(Map<String, dynamic> data) async {
    final bundle = DexStorageService.parseImportPayload(data);
    if (bundle == null || bundle.dexes.isEmpty) {
      NotificationHelper.showError(t.import_dexes_empty_error);
      return false;
    }

    // Pre-parse optional collections and sanitize structure BEFORE mutating
    // SQLite or in-memory state so a failure leaves existing data untouched.
    final parsedHunts = <ShinyHunt>[];
    if (data['shiny_hunts'] is List) {
      for (final hData in (data['shiny_hunts'] as List)) {
        if (hData is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(hData);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          parsedHunts.add(ShinyHunt.fromMap(map));
        } catch (_) {
          continue;
        }
      }
    }

    final parsedTemplates = <Map<String, dynamic>>[];
    if (data['scanner_templates'] is List) {
      try {
        for (final tData in (data['scanner_templates'] as List)) {
          if (tData is! Map) continue;
          final map = Map<String, dynamic>.from(tData);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          parsedTemplates.add(map);
        }
      } catch (_) {
        // Keep Dex import resilient if template payload contains malformed entries.
      }
    }

    final parsedInstances = <EventInstance>[];
    if (data['event_instances'] is List) {
      for (final iData in (data['event_instances'] as List)) {
        if (iData is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(iData);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          final inst = EventInstance.fromMap(map);
          if (inst.id.isEmpty || inst.dexId.isEmpty || inst.eventId.isEmpty) {
            continue;
          }
          parsedInstances.add(inst);
        } catch (_) {
          continue;
        }
      }
    }

    final newStructure = <String, List<String>>{};
    bundle.structure.forEach((key, value) {
      newStructure[key] = List<String>.from(value);
    });
    _sanitizeStructureMap(
      newStructure,
      bundle.folders,
      bundle.dexes,
    );

    await _runBeforeFullRestoreHooks();
    try {
      await db.restoreFullBackupTransactionally(
        folders: bundle.folders,
        dexes: bundle.dexes,
        structure: newStructure,
        shinyHunts: parsedHunts,
        scannerTemplates: parsedTemplates,
        eventInstances: parsedInstances,
      );

      _folders
        ..clear()
        ..addAll(bundle.folders);
      _userDexes
        ..clear()
        ..addAll(bundle.dexes);
      structure
        ..clear()
        ..addAll(newStructure);
      eventInstances = parsedInstances;
    } finally {
      await _runAfterFullRestoreHooks();
    }
    notifyListeners();
    NotificationHelper.showSuccess(t.import_success);
    triggerAutoUpload();
    return true;
  }

  static bool _sanitizeStructureMap(
    Map<String, List<String>> targetStructure,
    List<DexFolder> targetFolders,
    List<UserDex> targetDexes,
  ) {
    if (targetDexes.isEmpty && targetFolders.isEmpty) return false;
    final validFolderIds = targetFolders.map((f) => f.id).toSet();
    final validDexIds = targetDexes.map((d) => d.id).toSet();
    bool changed = false;

    for (final key in targetStructure.keys.toList()) {
      if (key != 'root' && !validFolderIds.contains(key)) {
        targetStructure.remove(key);
        changed = true;
        continue;
      }
      final list = targetStructure[key]!;
      final originalLen = list.length;
      list.retainWhere((id) =>
          id.startsWith('folder_') ? validFolderIds.contains(id) : validDexIds.contains(id));
      if (list.length != originalLen) {
        changed = true;
      }
    }

    targetStructure.putIfAbsent('root', () => []);
    final allReferencedIds = targetStructure.values.expand((l) => l).toSet();
    for (final folder in targetFolders) {
      if (!allReferencedIds.contains(folder.id)) {
        targetStructure['root']!.add(folder.id);
        changed = true;
      }
    }
    for (final dex in targetDexes) {
      if (!allReferencedIds.contains(dex.id)) {
        targetStructure['root']!.add(dex.id);
        changed = true;
      }
    }
    return changed;
  }

  /// Imports only the selected Dexes from [bundle] without overwriting existing Dexes, folders, or Shiny Hunts.
  ///
  /// Assigns fresh UUIDs to all imported Dexes and folders, preserves relevant folder subtrees,
  /// optionally bundles everything inside a new wrapper folder, and deduplicates colliding titles.
  Future<DexImportResult> importSelectedDexes({
    required ParsedDexImportBundle bundle,
    required Set<String> selectedSourceDexIds,
    String targetFolderId = 'root',
    bool wrapInNewFolder = false,
    String? wrapperFolderTitle,
    String collisionSuffix = '(Importiert)',
  }) async {
    final selectedDexes = bundle.dexes
        .where((d) => selectedSourceDexIds.contains(d.id))
        .toList();
    if (selectedDexes.isEmpty) {
      return const DexImportResult(
        importedDexCount: 0,
        importedFolderCount: 0,
        importedDexIds: [],
      );
    }

    String effectiveRootTarget = targetFolderId;
    if (effectiveRootTarget != 'root' &&
        !_folders.any((f) => f.id == effectiveRootTarget)) {
      effectiveRootTarget = 'root';
    }

    const uuid = Uuid();
    int importedFolderCount = 0;
    String? bundleFolderId;
    String attachmentParentId = effectiveRootTarget;

    if (wrapInNewFolder) {
      final dateLabel = DateTime.now().toIso8601String().split('T').first;
      final fallbackPrefix = collisionSuffix
          .replaceAll('(', '')
          .replaceAll(')', '')
          .trim();
      final effectivePrefix =
          fallbackPrefix.isNotEmpty ? fallbackPrefix : 'Imported';
      final resolvedWrapperTitle =
          (wrapperFolderTitle != null && wrapperFolderTitle.trim().isNotEmpty)
              ? wrapperFolderTitle.trim()
              : '$effectivePrefix ($dateLabel)';
      final wrapperFolder = DexFolder(
        id: 'folder_${uuid.v4()}',
        title: resolvedWrapperTitle,
      );
      _folders.add(wrapperFolder);
      await db.saveFolder(wrapperFolder);
      structure.putIfAbsent(effectiveRootTarget, () => []).add(wrapperFolder.id);
      structure[wrapperFolder.id] = [];
      bundleFolderId = wrapperFolder.id;
      attachmentParentId = wrapperFolder.id;
      importedFolderCount++;
    }

    final selectedDexById = {for (final d in selectedDexes) d.id: d};
    final sourceFolderById = {for (final f in bundle.folders) f.id: f};

    bool subtreeHasSelectedDex(String nodeId, Set<String> visiting) {
      if (!visiting.add(nodeId)) return false;
      if (!nodeId.startsWith('folder_')) {
        return selectedDexById.containsKey(nodeId);
      }
      final children = bundle.structure[nodeId] ?? const <String>[];
      for (final child in children) {
        if (subtreeHasSelectedDex(child, visiting)) return true;
      }
      return false;
    }

    final Map<String, Set<String>> usedTitlesCache = {};
    Set<String> usedTitlesInParent(String parentId) {
      return usedTitlesCache.putIfAbsent(parentId, () {
        final childIds = (structure[parentId] ?? const <String>[]).toSet();
        return _userDexes
            .where((d) => childIds.contains(d.id))
            .map((d) => d.title.toLowerCase())
            .toSet();
      });
    }

    String resolveUniqueDexTitle(String baseTitle, String destParentId) {
      final used = usedTitlesInParent(destParentId);
      if (!used.contains(baseTitle.toLowerCase())) {
        used.add(baseTitle.toLowerCase());
        return baseTitle;
      }
      String candidate = '$baseTitle $collisionSuffix';
      int counter = 2;
      while (used.contains(candidate.toLowerCase())) {
        candidate = '$baseTitle $collisionSuffix ($counter)';
        counter++;
      }
      used.add(candidate.toLowerCase());
      return candidate;
    }

    final List<String> importedDexIds = [];
    final Set<String> placedSourceDexIds = {};
    final Set<String> visitedImportNodes = {};

    Future<void> importNode(String srcId, String destParentId) async {
      if (!visitedImportNodes.add(srcId)) return;

      if (srcId.startsWith('folder_')) {
        final srcFolder = sourceFolderById[srcId];
        if (srcFolder == null || !subtreeHasSelectedDex(srcId, <String>{})) {
          return;
        }
        final newFolderId = 'folder_${uuid.v4()}';
        final newFolder = DexFolder(id: newFolderId, title: srcFolder.title);
        _folders.add(newFolder);
        await db.saveFolder(newFolder);
        structure.putIfAbsent(destParentId, () => []).add(newFolderId);
        structure[newFolderId] = [];
        importedFolderCount++;

        for (final childId in (bundle.structure[srcId] ?? const <String>[])) {
          await importNode(childId, newFolderId);
        }
      } else {
        final srcDex = selectedDexById[srcId];
        if (srcDex == null || placedSourceDexIds.contains(srcId)) return;
        placedSourceDexIds.add(srcId);

        final newDexId = uuid.v4();
        final resolvedTitle = resolveUniqueDexTitle(srcDex.title, destParentId);
        final clonedDex = srcDex.copyWith(id: newDexId, title: resolvedTitle);

        _userDexes.add(clonedDex);
        await db.saveUserDexWithPokemon(clonedDex);
        structure.putIfAbsent(destParentId, () => []).add(newDexId);
        importedDexIds.add(newDexId);
      }
    }

    for (final rootChild in (bundle.structure['root'] ?? const <String>[])) {
      await importNode(rootChild, attachmentParentId);
    }

    // Fallback: attach any selected Dexes not referenced in bundle.structure (e.g. orphaned entries)
    for (final srcDex in selectedDexes) {
      if (!placedSourceDexIds.contains(srcDex.id)) {
        await importNode(srcDex.id, attachmentParentId);
      }
    }

    sanitizeStructure(persist: false);
    await db.saveStructure(structure);
    notifyListeners();
    triggerAutoUpload();

    return DexImportResult(
      importedDexCount: importedDexIds.length,
      importedFolderCount: importedFolderCount,
      importedDexIds: importedDexIds,
      bundleFolderId: bundleFolderId,
    );
  }

  Future<void> reloadFromDatabase() async {
    _userDexes.clear();
    _userDexes.addAll(await db.getAllUserDexes());
    _folders.clear();
    _folders.addAll(await db.getAllFolders());
    structure = await db.getStructure();
    try {
      specialObtainables = await db.getSpecialObtainables();
      ShinyLockService.registerSpecialObtainables(specialObtainables, replace: true);
    } catch (_) {
      specialObtainables = [];
    }
    try {
      eventDistributions = await db.getAllEventDistributions();
      ShinyLockService.registerEvents(eventDistributions);
    } catch (_) {
      eventDistributions = [];
    }
    try {
      eventInstances = await db.getAllEventInstances();
    } catch (_) {
      eventInstances = [];
    }
    try {
      totalMovesCount = await db.getMovesCount();
    } catch (_) {
      totalMovesCount = 0;
    }
    try {
      totalAbilitiesCount = await db.getAbilitiesCount();
    } catch (_) {
      totalAbilitiesCount = 0;
    }
    sanitizeStructure();
    notifyListeners();
  }

  /// Sanitizes [structure] to remove orphaned IDs and ensure all folders/dexes are placed.
  void sanitizeStructure({bool persist = true}) {
    if (userDexes.isEmpty && folders.isEmpty) return;

    final validFolderIds = folders.map((f) => f.id).toSet();
    final validDexIds = userDexes.map((d) => d.id).toSet();
    bool changed = false;

    for (var key in structure.keys.toList()) {
      if (key != 'root' && !validFolderIds.contains(key)) {
        structure.remove(key);
        changed = true;
        continue;
      }
      final list = structure[key]!;
      final originalLen = list.length;
      list.retainWhere((id) =>
          id.startsWith('folder_') ? validFolderIds.contains(id) : validDexIds.contains(id));
      if (list.length != originalLen) {
        changed = true;
      }
    }

    structure.putIfAbsent('root', () => []);
    final allReferencedIds = structure.values.expand((l) => l).toSet();
    for (var folder in folders) {
      if (!allReferencedIds.contains(folder.id)) {
        structure['root']!.add(folder.id);
        changed = true;
      }
    }
    for (var dex in userDexes) {
      if (!allReferencedIds.contains(dex.id)) {
        structure['root']!.add(dex.id);
        changed = true;
      }
    }

    if (changed && persist) {
      db.saveStructure(structure);
    }
  }

  Future<void> mergeCloudData(Map<String, dynamic> cloudData) async {
    await syncCoordinator.mergeCloudData(
      cloudData,
      isLocalEmpty: _userDexes.isEmpty && _folders.isEmpty,
      onMergeLegacyFormat: _mergeOldFormat,
    );
  }

  Future<void> _mergeOldFormat(Map<String, dynamic> cloudData) async {
    final rawDexes = cloudData['dexes'];
    final remoteDexes = rawDexes is List
        ? rawDexes
            .whereType<Map>()
            .map((d) => UserDex.fromJson(Map<String, dynamic>.from(d)))
            .toList()
        : <UserDex>[];

    for (var rDex in remoteDexes) {
      final localIndex = _userDexes.indexWhere((d) => d.id == rDex.id);
      if (localIndex != -1) {
        final localDex = _userDexes[localIndex];
        localDex.caughtIds = {
          ...localDex.caughtIds,
          ...rDex.caughtIds,
        }.toList();
        localDex.shinyIds = {...localDex.shinyIds, ...rDex.shinyIds}.toList();
        localDex.ignoredIds = {
          ...localDex.ignoredIds,
          ...rDex.ignoredIds,
        }.toList();
        localDex.alphaIds = {...localDex.alphaIds, ...rDex.alphaIds}.toList();

        void mergeStringListMap(
          Map<String, List<String>> target,
          Map<String, List<String>> incoming,
        ) {
          for (final entry in incoming.entries) {
            final existing = target[entry.key] ?? const <String>[];
            target[entry.key] = {...existing, ...entry.value}.toList();
          }
        }

        mergeStringListMap(localDex.caughtRibbons, rDex.caughtRibbons);
        mergeStringListMap(localDex.caughtTeraTypes, rDex.caughtTeraTypes);
        mergeStringListMap(localDex.caughtLanguages, rDex.caughtLanguages);
        for (final entry in rDex.entryMetadata.entries) {
          final existing = localDex.entryMetadata[entry.key];
          final merged = existing == null
              ? entry.value
              : PokemonEntryMetadata(
                  ball: entry.value.ball ?? existing.ball,
                  caughtDate: entry.value.caughtDate ?? existing.caughtDate,
                  originGame: entry.value.originGame ?? existing.originGame,
                  notes: entry.value.notes ?? existing.notes,
                );
          if (merged.isNotEmpty) {
            localDex.entryMetadata[entry.key] = merged;
          }
        }

        await db.saveUserDex(localDex);
        for (var uid in rDex.caughtIds) {
          await db.savePokemonStatus(localDex.id, uid, isCaught: true);
        }
        for (var uid in rDex.shinyIds) {
          await db.savePokemonStatus(localDex.id, uid, isShiny: true);
        }
        for (var uid in rDex.ignoredIds) {
          await db.savePokemonStatus(localDex.id, uid, isIgnored: true);
        }
        for (var uid in rDex.alphaIds) {
          await db.savePokemonStatus(localDex.id, uid, isAlpha: true);
        }
        for (final entry in rDex.caughtRibbons.entries) {
          await db.savePokemonStatus(
            localDex.id,
            entry.key,
            ribbons: localDex.caughtRibbons[entry.key],
          );
        }
        for (final entry in rDex.caughtTeraTypes.entries) {
          await db.savePokemonStatus(
            localDex.id,
            entry.key,
            teraTypes: localDex.caughtTeraTypes[entry.key],
          );
        }
        for (final entry in rDex.caughtLanguages.entries) {
          await db.savePokemonStatus(
            localDex.id,
            entry.key,
            languages: localDex.caughtLanguages[entry.key],
          );
        }
        for (final entry in rDex.entryMetadata.entries) {
          final merged = localDex.entryMetadata[entry.key];
          if (merged != null && merged.isNotEmpty) {
            await db.savePokemonStatus(
              localDex.id,
              entry.key,
              metadata: merged,
            );
          }
        }
      } else {
        _userDexes.add(rDex);
        await db.saveUserDex(rDex);
        for (var uid in rDex.caughtIds) {
          await db.savePokemonStatus(rDex.id, uid, isCaught: true);
        }
        for (var uid in rDex.shinyIds) {
          await db.savePokemonStatus(rDex.id, uid, isShiny: true);
        }
        for (var uid in rDex.ignoredIds) {
          await db.savePokemonStatus(rDex.id, uid, isIgnored: true);
        }
        for (var uid in rDex.alphaIds) {
          await db.savePokemonStatus(rDex.id, uid, isAlpha: true);
        }
        for (final entry in rDex.caughtRibbons.entries) {
          await db.savePokemonStatus(
            rDex.id,
            entry.key,
            ribbons: entry.value,
          );
        }
        for (final entry in rDex.caughtTeraTypes.entries) {
          await db.savePokemonStatus(
            rDex.id,
            entry.key,
            teraTypes: entry.value,
          );
        }
        for (final entry in rDex.caughtLanguages.entries) {
          await db.savePokemonStatus(
            rDex.id,
            entry.key,
            languages: entry.value,
          );
        }
        for (final entry in rDex.entryMetadata.entries) {
          await db.savePokemonStatus(
            rDex.id,
            entry.key,
            metadata: entry.value,
          );
        }
      }
    }

    final rawFolders = cloudData['folders'];
    final remoteFolders = rawFolders is List
        ? rawFolders
            .whereType<Map>()
            .map((f) => DexFolder.fromMap(Map<String, dynamic>.from(f)))
            .toList()
        : <DexFolder>[];
    for (var rFolder in remoteFolders) {
      if (!_folders.any((f) => f.id == rFolder.id)) {
        _folders.add(rFolder);
        await db.saveFolder(rFolder);
      }
    }

    final rawStructure = cloudData['structure'];
    final remoteStructure = rawStructure is Map
        ? Map<String, List<String>>.from(
            rawStructure.map(
              (k, v) => MapEntry(
                k.toString(),
                v is List ? List<String>.from(v) : <String>[],
              ),
            ),
          )
        : <String, List<String>>{};
    structure.forEach((key, value) {
      if (!remoteStructure.containsKey(key)) {
        remoteStructure[key] = List<String>.from(value);
      } else {
        final missing = value.where(
          (item) => !remoteStructure[key]!.contains(item),
        );
        remoteStructure[key]!.addAll(missing);
      }
    });
    structure = remoteStructure;
    await db.saveStructure(structure);

    if (cloudData['shiny_hunts'] is List) {
      for (final hData in (cloudData['shiny_hunts'] as List)) {
        if (hData is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(hData);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          final h = ShinyHunt.fromMap(map);
          await db.saveShinyHunt(h);
        } catch (_) {
          continue;
        }
      }
    }

    if (cloudData['scanner_templates'] is List) {
      try {
        final rows = <Map<String, dynamic>>[];
        for (final tData in (cloudData['scanner_templates'] as List)) {
          if (tData is! Map) continue;
          final map = Map<String, dynamic>.from(tData);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          rows.add(map);
        }
        if (rows.isNotEmpty) {
          await db.scannerTemplateDao.mergeImportedTemplates(rows);
        }
      } catch (_) {
        // Keep legacy merge resilient if template payload contains malformed entries
      }
    }

    if (cloudData['event_instances'] is List) {
      final restoredInstances = <EventInstance>[];
      for (final iData in (cloudData['event_instances'] as List)) {
        if (iData is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(iData);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          final inst = EventInstance.fromMap(map);
          if (inst.id.isEmpty || inst.dexId.isEmpty || inst.eventId.isEmpty) {
            continue;
          }
          await db.saveEventInstance(inst);
          restoredInstances.add(inst);
        } catch (_) {
          continue;
        }
      }
      if (restoredInstances.isNotEmpty) {
        eventInstances = restoredInstances;
      }
    }
  }

  Future<void> toggleSpecialDexEntry(String dexId, String uniqueId) async {
    final dexIndex = _userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = _userDexes[dexIndex];
    final bool isNowCaught;
    if (dex.caughtIds.contains(uniqueId)) {
      dex.caughtIds.remove(uniqueId);
      isNowCaught = false;
    } else {
      dex.caughtIds.add(uniqueId);
      isNowCaught = true;
    }
    _notifyDexChanged([dexId]);
    await db.savePokemonStatus(dexId, uniqueId, isCaught: isNowCaught);
    triggerAutoUpload();
  }

  Future<void> updateDexViewMode(String dexId, String viewMode) async {
    final dexIndex = _userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = _userDexes[dexIndex];
    dex.viewMode = viewMode;
    _notifyDexChanged([dexId]);
    await db.saveUserDex(dex);
    triggerAutoUpload();
  }

  Future<void> toggleRibbon(
    String dexId,
    String uniqueId,
    String ribbonId,
  ) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];
    final currentRibbons = List<String>.from(dex.caughtRibbons[uniqueId] ?? []);

    if (currentRibbons.contains(ribbonId)) {
      currentRibbons.remove(ribbonId);
    } else {
      currentRibbons.add(ribbonId);
    }

    dex.caughtRibbons[uniqueId] = currentRibbons;
    _notifyDexChanged([dexId]);
    await db.savePokemonStatus(
      dexId,
      uniqueId,
      ribbons: currentRibbons,
    );
    triggerAutoUpload();
  }

  Future<void> toggleTeraType(
    String dexId,
    String uniqueId,
    String teraType,
  ) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];
    final currentTeras = List<String>.from(dex.caughtTeraTypes[uniqueId] ?? []);

    if (currentTeras.contains(teraType)) {
      currentTeras.remove(teraType);
    } else {
      currentTeras.add(teraType);
    }

    dex.caughtTeraTypes[uniqueId] = currentTeras;
    _notifyDexChanged([dexId]);
    await db.savePokemonStatus(
      dexId,
      uniqueId,
      teraTypes: currentTeras,
    );
    triggerAutoUpload();
  }

  Future<void> toggleAlpha(
    String dexId,
    String uniqueId, {
    bool? targetState,
    bool propagateSync = true,
  }) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;

    final dex = userDexes[dexIndex];
    final isCurrentlyAlpha = DexLogicHelper.isPokemonAlpha(dex, uniqueId);
    final isAlpha = targetState ?? !isCurrentlyAlpha;
    final isInstance = uniqueId.contains('__');
    final baseId = DexLogicHelper.getBaseId(uniqueId);
    final rawBaseNumber = baseId.split('_').first;
    final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

    if (isAlpha) {
      if (!dex.alphaIds.contains(uniqueId)) {
        dex.alphaIds.add(uniqueId);
      }
      await db.savePokemonStatus(
        dexId,
        uniqueId,
        isAlpha: true,
      );

      if (!isSecondary && !dex.alphaIds.contains(rawBaseNumber)) {
        dex.alphaIds.add(rawBaseNumber);
        await db.savePokemonStatus(dexId, rawBaseNumber, isAlpha: true);
      }

      if (isInstance) {
        final wasBaseIdAlpha = dex.alphaIds.contains(baseId);
        final hadOtherInstanceAlpha = dex.alphaIds.any((id) =>
            id != uniqueId && id.startsWith('${baseId}__'));

        if (baseId.isNotEmpty && !wasBaseIdAlpha) {
          dex.alphaIds.add(baseId);
          await db.savePokemonStatus(dexId, baseId, isAlpha: true);
        }
        if (wasBaseIdAlpha && !hadOtherInstanceAlpha) {
          final allInst = dex.customBoxes
              .expand((b) => b.pokemonIds)
              .where((id) =>
                  !DexLogicHelper.isPlaceholder(id) &&
                  DexLogicHelper.getBaseId(id) == baseId)
              .toList();
          if (allInst.isNotEmpty && allInst.first != uniqueId) {
            final primaryInst = allInst.first;
            if (!dex.alphaIds.contains(primaryInst)) {
              dex.alphaIds.add(primaryInst);
              await db.savePokemonStatus(dexId, primaryInst, isAlpha: true);
            }
          }
        }
      } else {
        if (!dex.alphaIds.contains(baseId)) {
          dex.alphaIds.add(baseId);
        }
        await db.savePokemonStatus(dexId, baseId, isAlpha: true);
        for (var box in dex.customBoxes) {
          for (var id in box.pokemonIds) {
            if (id.contains('__') && DexLogicHelper.getBaseId(id) == baseId) {
              if (!dex.alphaIds.contains(id)) {
                dex.alphaIds.add(id);
              }
              await db.savePokemonStatus(dexId, id, isAlpha: true);
            }
          }
        }
      }
    } else {
      _unmarkStatusForPokemon(dexId, dex, uniqueId, isCaughtStatus: false, isShinyStatus: false, isAlphaStatus: true);
    }

    if (propagateSync) {
      await Future.wait(
        _propagateCrossDexSyncSync(
          dexId,
          uniqueId,
          isAlpha: isAlpha,
        ),
      );
    } else {
      _lastSyncedDexIds = const [];
    }

    _notifyDexChanged([dexId, ..._lastSyncedDexIds]);
    triggerAutoUpload();
  }

  Future<void> updatePokemonLanguages(
    String dexId,
    String uniqueId,
    List<String> languages,
  ) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex != -1) {
      userDexes[dexIndex].caughtLanguages[uniqueId] = languages;
      _notifyDexChanged([dexId]);
      await db.savePokemonStatus(
        dexId,
        uniqueId,
        languages: languages,
      );
      triggerAutoUpload();
    }
  }

  /// Updates optional per-entry collector metadata (ball, catch date, origin game, notes).
  ///
  /// Removing all fields deletes the key from memory while persisting empty strings in SQLite
  /// so Cloud Sync patch-merge propagates the reset cleanly.
  Future<void> updatePokemonMetadata(
    String dexId,
    String uniqueId,
    PokemonEntryMetadata metadata,
  ) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;

    if (metadata.isEmpty) {
      userDexes[dexIndex].entryMetadata.remove(uniqueId);
    } else {
      userDexes[dexIndex].entryMetadata[uniqueId] = metadata;
    }
    _notifyDexChanged([dexId]);
    await db.savePokemonStatus(
      dexId,
      uniqueId,
      metadata: metadata,
    );
    triggerAutoUpload();
  }

  /// Atomically updates caught, shiny, and/or alpha status for multiple Pokémon
  /// within [dexId], mirroring base/instance ID consistency rules, respecting
  /// shiny locks, and persisting in a single SQLite batch transaction.
  Future<BatchUpdateResult> batchUpdatePokemonStatus(
    String dexId,
    Iterable<String> uniqueIds, {
    bool? isCaught,
    bool? isShiny,
    bool? isAlpha,
    bool propagateSync = true,
  }) async {
    if (isCaught == null && isShiny == null && isAlpha == null) {
      final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
      final dex = dexIndex == -1 ? null : userDexes[dexIndex];
      return BatchUpdateResult(
        changedCount: 0,
        skippedShinyLockedCount: 0,
        snapshot: BatchStatusSnapshot(
          dexId: dexId,
          previousCaughtIds: dex == null ? const [] : List<String>.from(dex.caughtIds),
          previousShinyIds: dex == null ? const [] : List<String>.from(dex.shinyIds),
          previousAlphaIds: dex == null ? const [] : List<String>.from(dex.alphaIds),
        ),
      );
    }

    return batchApplyPokemonStatuses(
      dexId,
      uniqueIds.map(
        (id) => PokemonStatusBatchItem(
          uniqueId: id,
          isCaught: isCaught,
          isShiny: isShiny,
          isAlpha: isAlpha,
        ),
      ),
      propagateSync: propagateSync,
    );
  }

  /// Atomically applies per-entry caught, shiny, and/or alpha status mutations
  /// within [dexId] in a single SQLite batch transaction, mirroring
  /// base/instance ID consistency rules and respecting shiny locks.
  Future<BatchUpdateResult> batchApplyPokemonStatuses(
    String dexId,
    Iterable<PokemonStatusBatchItem> items, {
    bool propagateSync = true,
  }) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) {
      return BatchUpdateResult(
        changedCount: 0,
        skippedShinyLockedCount: 0,
        snapshot: BatchStatusSnapshot(
          dexId: dexId,
          previousCaughtIds: const [],
          previousShinyIds: const [],
          previousAlphaIds: const [],
        ),
      );
    }

    final dex = userDexes[dexIndex];
    final beforeCaught = List<String>.from(dex.caughtIds);
    final beforeShiny = List<String>.from(dex.shinyIds);
    final beforeAlpha = List<String>.from(dex.alphaIds);
    final snapshot = BatchStatusSnapshot(
      dexId: dexId,
      previousCaughtIds: beforeCaught,
      previousShinyIds: beforeShiny,
      previousAlphaIds: beforeAlpha,
    );

    final mergedItems = <String, _PendingBatchFlags>{};
    for (final raw in items) {
      final id = raw.uniqueId.trim();
      if (id.isEmpty || DexLogicHelper.isPlaceholder(id)) continue;
      if (raw.isCaught == null && raw.isShiny == null && raw.isAlpha == null) {
        continue;
      }
      final existing = mergedItems[id] ?? const _PendingBatchFlags();
      mergedItems[id] = _PendingBatchFlags(
        isCaught: raw.isCaught ?? existing.isCaught,
        isShiny: raw.isShiny ?? existing.isShiny,
        isAlpha: raw.isAlpha ?? existing.isAlpha,
      );
    }

    if (mergedItems.isEmpty) {
      return BatchUpdateResult(
        changedCount: 0,
        skippedShinyLockedCount: 0,
        snapshot: snapshot,
      );
    }

    final pendingWrites = <String, _PendingBatchFlags>{};
    void recordFlag(
      String id, {
      bool? caught,
      bool? shiny,
      bool? alpha,
    }) {
      if (id.isEmpty) return;
      final existing = pendingWrites[id] ?? const _PendingBatchFlags();
      pendingWrites[id] = _PendingBatchFlags(
        isCaught: caught ?? existing.isCaught,
        isShiny: shiny ?? existing.isShiny,
        isAlpha: alpha ?? existing.isAlpha,
      );
    }

    int changedCount = 0;
    int skippedShinyLockedCount = 0;
    final syncTargets =
        <({String uid, bool? isCaught, bool? isShiny, bool? isAlpha})>[];

    Set<String> expandIdsToMark(String pokemonUniqueId, List<String> targetList) {
      final ids = <String>{pokemonUniqueId};
      final isInstance = pokemonUniqueId.contains('__');
      final baseId = DexLogicHelper.getBaseId(pokemonUniqueId);
      final rawBaseNumber = baseId.split('_').first;
      final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

      if (!isSecondary && rawBaseNumber.isNotEmpty) {
        ids.add(rawBaseNumber);
      }
      if (isInstance) {
        final wasBasePresent = targetList.contains(baseId);
        final hadOtherInstance = targetList.any(
          (id) => id != pokemonUniqueId && id.startsWith('${baseId}__'),
        );
        if (baseId.isNotEmpty && !wasBasePresent) {
          ids.add(baseId);
        }
        if (wasBasePresent && !hadOtherInstance) {
          final allInst = dex.customBoxes
              .expand((b) => b.pokemonIds)
              .where(
                (id) =>
                    !DexLogicHelper.isPlaceholder(id) &&
                    DexLogicHelper.getBaseId(id) == baseId,
              )
              .toList();
          if (allInst.isNotEmpty && allInst.first != pokemonUniqueId) {
            ids.add(allInst.first);
          }
        }
      } else {
        if (baseId.isNotEmpty && baseId != pokemonUniqueId) {
          ids.add(baseId);
        }
        for (final box in dex.customBoxes) {
          for (final id in box.pokemonIds) {
            if (id.contains('__') && DexLogicHelper.getBaseId(id) == baseId) {
              ids.add(id);
            }
          }
        }
      }
      return ids;
    }

    Set<String> expandIdsToUnmark(
      String pokemonUniqueId, {
      required bool unmarkCaught,
      required bool unmarkShiny,
      required bool unmarkAlpha,
    }) {
      final ids = <String>{pokemonUniqueId};
      final isInstance = pokemonUniqueId.contains('__');
      final baseId = DexLogicHelper.getBaseId(pokemonUniqueId);
      final rawBaseNumber = baseId.split('_').first;
      final isSecondary = DexLogicHelper.isSecondaryForm(baseId);

      bool matchesBase(String id) {
        final boxBase = DexLogicHelper.getBaseId(id);
        final rawBoxNumber = boxBase.split('_').first;
        if (boxBase == baseId) return true;
        if (rawBoxNumber == rawBaseNumber &&
            !DexLogicHelper.isSecondaryForm(baseId) &&
            !DexLogicHelper.isSecondaryForm(boxBase)) {
          return true;
        }
        return false;
      }

      if (isInstance) {
        final hasOtherInstance = dex.customBoxes
            .expand((b) => b.pokemonIds)
            .any(
              (id) =>
                  id != pokemonUniqueId &&
                  id.contains('__') &&
                  matchesBase(id) &&
                  ((unmarkCaught && dex.caughtIds.contains(id)) ||
                      (unmarkShiny && dex.shinyIds.contains(id)) ||
                      (unmarkAlpha && dex.alphaIds.contains(id))),
            );
        if (!hasOtherInstance) {
          ids.add(baseId);
          if (!isSecondary) {
            ids.add(rawBaseNumber);
            ids.add('${rawBaseNumber}_normal');
            ids.add('${rawBaseNumber}_m');
            ids.add('${rawBaseNumber}_f');
          }
        }
      } else {
        ids.add(baseId);
        if (!isSecondary) {
          ids.add(rawBaseNumber);
          ids.add('${rawBaseNumber}_normal');
          ids.add('${rawBaseNumber}_m');
          ids.add('${rawBaseNumber}_f');
        }
        for (final box in dex.customBoxes) {
          for (final id in box.pokemonIds) {
            if (id.contains('__') && matchesBase(id)) {
              ids.add(id);
            }
          }
        }
        if (unmarkCaught) {
          ids.addAll(
            dex.caughtIds.where((id) => id.contains('__') && matchesBase(id)),
          );
        }
        if (unmarkShiny) {
          ids.addAll(
            dex.shinyIds.where((id) => id.contains('__') && matchesBase(id)),
          );
        }
        if (unmarkAlpha) {
          ids.addAll(
            dex.alphaIds.where((id) => id.contains('__') && matchesBase(id)),
          );
        }
      }
      return ids;
    }

    for (final entry in mergedItems.entries) {
      final uid = entry.key;
      final item = entry.value;
      final effectiveCaught = item.isCaught ??
          ((item.isShiny == true || item.isAlpha == true) ? true : null);
      final effectiveShiny = item.isShiny ??
          (dex.isShinyDex && effectiveCaught != null ? effectiveCaught : null);
      final isAlpha = item.isAlpha;

      final blocksShiny =
          ((dex.isShinyDex && effectiveCaught == true) ||
                  effectiveShiny == true) &&
              ShinyLockService.isUniqueIdBlockingShinyLock(
                uid,
                dexRegion: dex.region,
              );
      if (blocksShiny) {
        skippedShinyLockedCount++;
        continue;
      }

      bool entryChanged = false;

      if (effectiveCaught == true) {
        final wasCaught = DexLogicHelper.isPokemonCaught(dex, uid);
        for (final id in expandIdsToMark(uid, dex.caughtIds)) {
          if (!dex.caughtIds.contains(id)) dex.caughtIds.add(id);
          recordFlag(id, caught: true);
        }
        if (!wasCaught) entryChanged = true;
      } else if (effectiveCaught == false) {
        final wasCaught = DexLogicHelper.isPokemonCaught(dex, uid);
        final idsToRemove = expandIdsToUnmark(
          uid,
          unmarkCaught: true,
          unmarkShiny: false,
          unmarkAlpha: false,
        );
        for (final id in idsToRemove) {
          final hadShiny = dex.shinyIds.contains(id);
          final hadAlpha = dex.alphaIds.contains(id);
          if (dex.caughtIds.remove(id)) entryChanged = true;
          if (hadShiny) dex.shinyIds.remove(id);
          if (hadAlpha) dex.alphaIds.remove(id);
          recordFlag(
            id,
            caught: false,
            shiny: hadShiny ? false : null,
            alpha: hadAlpha ? false : null,
          );
        }
        if (wasCaught) entryChanged = true;
      }

      if (effectiveShiny == true) {
        final wasShiny = DexLogicHelper.isPokemonShiny(dex, uid);
        for (final id in expandIdsToMark(uid, dex.shinyIds)) {
          if (!dex.shinyIds.contains(id)) dex.shinyIds.add(id);
          recordFlag(id, shiny: true);
        }
        if (!wasShiny) entryChanged = true;
      } else if (effectiveShiny == false) {
        final wasShiny = DexLogicHelper.isPokemonShiny(dex, uid);
        final idsToRemove = expandIdsToUnmark(
          uid,
          unmarkCaught: false,
          unmarkShiny: true,
          unmarkAlpha: false,
        );
        for (final id in idsToRemove) {
          if (dex.shinyIds.remove(id)) entryChanged = true;
          recordFlag(id, shiny: false);
        }
        if (wasShiny) entryChanged = true;
      }

      if (isAlpha == true) {
        final wasAlpha = DexLogicHelper.isPokemonAlpha(dex, uid);
        for (final id in expandIdsToMark(uid, dex.alphaIds)) {
          if (!dex.alphaIds.contains(id)) dex.alphaIds.add(id);
          recordFlag(id, alpha: true);
        }
        if (!wasAlpha) entryChanged = true;
      } else if (isAlpha == false) {
        final wasAlpha = DexLogicHelper.isPokemonAlpha(dex, uid);
        final idsToRemove = expandIdsToUnmark(
          uid,
          unmarkCaught: false,
          unmarkShiny: false,
          unmarkAlpha: true,
        );
        for (final id in idsToRemove) {
          if (dex.alphaIds.remove(id)) entryChanged = true;
          recordFlag(id, alpha: false);
        }
        if (wasAlpha) entryChanged = true;
      }

      if (entryChanged) {
        changedCount++;
        syncTargets.add((
          uid: uid,
          isCaught: effectiveCaught,
          isShiny: effectiveShiny,
          isAlpha: isAlpha,
        ));
      }
    }

    if (pendingWrites.isNotEmpty) {
      final batchItems = pendingWrites.entries
          .map(
            (e) => PokemonStatusBatchItem(
              uniqueId: e.key,
              isCaught: e.value.isCaught,
              isShiny: e.value.isShiny,
              isAlpha: e.value.isAlpha,
            ),
          )
          .toList();
      await db.saveMultiplePokemonStatuses(dexId, batchItems);
      invalidateStatusIndex(dexId);

      if (propagateSync && syncTargets.isNotEmpty) {
        final syncFutures = <Future<void>>[];
        for (final target in syncTargets) {
          syncFutures.addAll(
            _propagateCrossDexSyncSync(
              dexId,
              target.uid,
              isCaught: target.isCaught,
              isShiny: target.isShiny,
              isAlpha: target.isAlpha,
            ),
          );
        }
        if (syncFutures.isNotEmpty) {
          await Future.wait(syncFutures);
        }
      } else {
        _lastSyncedDexIds = const [];
      }

      _notifyDexChanged([dexId, ..._lastSyncedDexIds]);
      triggerAutoUpload();
    }

    return BatchUpdateResult(
      changedCount: changedCount,
      skippedShinyLockedCount: skippedShinyLockedCount,
      snapshot: snapshot,
    );
  }

  /// Restores [dexId] to a previously captured [BatchStatusSnapshot] atomically.
  Future<void> restoreBatchSnapshot(
    String dexId,
    BatchStatusSnapshot snapshot,
  ) async {
    final dexIndex = userDexes.indexWhere((d) => d.id == dexId);
    if (dexIndex == -1) return;
    final dex = userDexes[dexIndex];

    final oldCaught = dex.caughtIds.toSet();
    final oldShiny = dex.shinyIds.toSet();
    final oldAlpha = dex.alphaIds.toSet();

    final newCaught = snapshot.previousCaughtIds.toSet();
    final newShiny = snapshot.previousShinyIds.toSet();
    final newAlpha = snapshot.previousAlphaIds.toSet();

    final affectedIds = <String>{
      ...oldCaught.difference(newCaught),
      ...newCaught.difference(oldCaught),
      ...oldShiny.difference(newShiny),
      ...newShiny.difference(oldShiny),
      ...oldAlpha.difference(newAlpha),
      ...newAlpha.difference(oldAlpha),
    };

    dex.caughtIds
      ..clear()
      ..addAll(snapshot.previousCaughtIds);
    dex.shinyIds
      ..clear()
      ..addAll(snapshot.previousShinyIds);
    dex.alphaIds
      ..clear()
      ..addAll(snapshot.previousAlphaIds);

    if (affectedIds.isNotEmpty) {
      final items = affectedIds.map((id) {
        final caughtChanged = oldCaught.contains(id) != newCaught.contains(id);
        final shinyChanged = oldShiny.contains(id) != newShiny.contains(id);
        final alphaChanged = oldAlpha.contains(id) != newAlpha.contains(id);
        return PokemonStatusBatchItem(
          uniqueId: id,
          isCaught: caughtChanged ? newCaught.contains(id) : null,
          isShiny: shinyChanged ? newShiny.contains(id) : null,
          isAlpha: alphaChanged ? newAlpha.contains(id) : null,
        );
      }).toList();
      await db.saveMultiplePokemonStatuses(dexId, items);
    }

    invalidateStatusIndex(dexId);
    _notifyDexChanged([dexId]);
    triggerAutoUpload();
  }
}

/// Snapshot of a Dex's tracking ID lists captured before a batch mutation for 1-click Undo.
class BatchStatusSnapshot {
  final String dexId;
  final List<String> previousCaughtIds;
  final List<String> previousShinyIds;
  final List<String> previousAlphaIds;

  const BatchStatusSnapshot({
    required this.dexId,
    required this.previousCaughtIds,
    required this.previousShinyIds,
    required this.previousAlphaIds,
  });
}

/// Summary returned by [DexProvider.batchUpdatePokemonStatus].
class BatchUpdateResult {
  final int changedCount;
  final int skippedShinyLockedCount;
  final BatchStatusSnapshot snapshot;

  const BatchUpdateResult({
    required this.changedCount,
    required this.skippedShinyLockedCount,
    required this.snapshot,
  });
}

class _PendingBatchFlags {
  final bool? isCaught;
  final bool? isShiny;
  final bool? isAlpha;

  const _PendingBatchFlags({
    this.isCaught,
    this.isShiny,
    this.isAlpha,
  });
}
