import 'dart:async';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:universal_io/io.dart';
import 'package:uuid/uuid.dart';
import '../render/input_parser.dart';
import '../render/sprite_pixel_decoder.dart';
import '../render/terminal_buffer.dart';
import '../render/tui_theme.dart';
import '../sync/tui_live_sync.dart';
import '../views/analytics_view.dart';
import '../views/dex_view.dart';
import '../views/home_view.dart';
import '../views/settings_view.dart';
import '../views/shiny_view.dart';
import '../views/tools_view.dart';
import '../views/tui_view_context.dart';
import 'tui_dex_entry.dart';
import 'tui_modal.dart';
import 'tui_tools_state.dart';

part 'tui_app_input.dart';
part 'tui_app_render.dart';

/// Full-screen, double-buffered PKScope Terminal User Interface (Modern Dashboard).
class TuiApp {
  final String databaseDirectory;
  final bool forceOffline;
  final bool noColorOverride;
  final TuiStyle? styleOverride;
  final TuiPixelArtMode? pixelArtOverride;
  final Uri? overrideApiUri;
  final String? overrideToken;
  final String? dbManifestUrlOverride;
  final void Function(String ansiOutput)? onAnsiFrame;
  final void Function(bool enabled)? onMouseModeChanged;

  late CliConfig config;
  late TuiTheme theme;
  late TerminalBuffer buffer;
  late TuiLiveSync _liveSync;
  StreamSubscription<ApiEvent>? _syncSub;

  List<UserDex> _dexes = [];
  List<DexFolder> _folders = [];
  Map<String, List<String>> _structure = {'root': []};
  final Map<String, bool> _expandedFolders = {};
  List<Pokemon> _catalog = [];
  List<EventDistribution> _events = [];
  List<Map<String, dynamic>> _specialObtainables = [];
  List<ShinyHunt> _hunts = [];
  Map<String, List<int>> _dexOrders = {};

  int _activeTab = 0; // 0: Dex, 1: Home, 2: Shiny, 3: Tools, 4: Settings, 5: Analytics
  int _selectedDexIndex = 0;
  int _selectedSlotIndex = 0;
  int _selectedHomeIndex = 0;
  int _homeScrollOffset = 0;
  int _selectedHuntIndex = 0;
  int _selectedGuideIndex = 0;
  int _selectedSettingsRow = 0;
  DbUpdateLocalState _dbState = const DbUpdateLocalState();

  bool _isBoxView = true;
  DexFilterMode _dexFilter = DexFilterMode.all;
  bool _isSearching = false;
  String _searchQuery = '';
  bool _showHelp = false;
  String _statusMessage = '';
  DateTime? _statusExpiresAt;
  bool _shouldQuit = false;
  bool _disposed = false;
  Timer? _shinyTickTimer;
  TuiModalState? _activeModal;
  final Set<Future<void>> _pendingWrites = {};
  final List<TuiHitbox> _hitboxes = [];

  final TuiToolsState _tools = TuiToolsState();
  bool _isReloading = false;
  bool _reloadQueued = false;
  bool _queuedRedraw = false;
  Completer<bool>? _activeReloadCompleter;
  bool _isUpdatingDb = false;
  bool _lastKnownLiveConnected = false;
  int _dataRevision = 0;

  final Map<String, (int revision, List<TuiDexEntry> entries)> _allEntriesCache = {};
  (String dexId, int revision, DexFilterMode filter, String query, String lang, List<TuiDexEntry> entries)?
      _filteredEntriesCache;
  (int revision, List<HomeTreeNode> nodes)? _homeTreeCache;
  (int revision, GlobalAnalyticsSnapshot snapshot)? _analyticsCache;

  static const List<int> _huntStepOptions = [1, 2, 4, 5, 10];

  TuiApp({
    required this.databaseDirectory,
    this.forceOffline = false,
    this.noColorOverride = false,
    this.styleOverride,
    this.pixelArtOverride,
    this.overrideApiUri,
    this.overrideToken,
    this.dbManifestUrlOverride,
    this.onAnsiFrame,
    this.onMouseModeChanged,
    int width = 100,
    int height = 30,
  }) : buffer = TerminalBuffer(width: width, height: height);

  bool get shouldQuit => _shouldQuit;
  bool get isLiveConnected => _liveSync.isLiveGuiConnected;
  int get selectedSlotIndex => _selectedSlotIndex;
  String get statusMessage => _statusMessage;
  DexFilterMode get dexFilter => _dexFilter;
  String get searchQuery => _searchQuery;
  List<UserDex> get dexes => List.unmodifiable(_dexes);
  List<ShinyHunt> get hunts => List.unmodifiable(_hunts);
  List<TuiDexEntry> get activeFilteredEntries => _filteredEntriesForActiveDex();
  UserDex? get activeDex =>
      _dexes.isNotEmpty ? _dexes[_selectedDexIndex.clamp(0, _dexes.length - 1)] : null;
  ShinyHunt? get activeHunt =>
      _hunts.isNotEmpty ? _hunts[_selectedHuntIndex.clamp(0, _hunts.length - 1)] : null;

  void _setStatus(String message, {Duration duration = const Duration(seconds: 4)}) {
    _statusMessage = message;
    _statusExpiresAt = DateTime.now().add(duration);
  }

  void _trackWrite(Future<void> op) {
    _pendingWrites.add(op);
    op.whenComplete(() => _pendingWrites.remove(op));
  }

  Future<void> _checkAndApplyDbUpdate() async {
    if (_isUpdatingDb || _disposed) return;
    _isUpdatingDb = true;
    final updateService = _liveSync.dbService.createUpdateService(
      manifestUrl:
          dbManifestUrlOverride ?? DatabaseUpdateService.defaultManifestUrl,
    );
    _setStatus('Checking Pokédex DB...', duration: const Duration(minutes: 5));
    if (!_disposed) render();
    try {
      final check = await updateService.checkForUpdate();
      if (_disposed) return;
      final target = check.availableVersion;
      final expectedVersion = check.isPinned
          ? check.localState.pinnedVersion
          : check.manifest
                .latestCompatible(
                  DatabaseUpdateService.effectiveSupportedSchemaVersion,
                  minSupportedSchemaVersion:
                      DatabaseUpdateService.minSupportedSchemaVersion,
                )
                ?.version;
      final pendingVer = check.localState.pendingVersion;
      final pendingSchema = check.localState.pendingSchemaVersion;
      final hasApplyablePending =
          target == null &&
          pendingVer != null &&
          pendingVer.isNotEmpty &&
          pendingVer == expectedVersion &&
          (pendingSchema == null ||
              DatabaseUpdateService.isSchemaCompatible(pendingSchema)) &&
          File(updateService.pendingDbPath).existsSync();

      if (target == null && !hasApplyablePending) {
        _dbState = check.localState;
        _setStatus(
          check.isPinned
              ? 'DB pinned (${check.localState.pinnedVersion})'
              : 'DB up to date (${check.localState.activeVersion})',
        );
        if (!_disposed) render();
        return;
      }

      final targetVersion = target?.version ?? pendingVer!;
      if (target != null) {
        _setStatus(
          'Downloading DB ${target.version}...',
          duration: const Duration(minutes: 5),
        );
        if (!_disposed) render();
        await updateService.downloadAndStageVersion(target);
        if (_disposed) return;
      }

      final applied = await _liveSync.dbService.reloadAppDatabase();
      if (_disposed) return;
      if (applied) {
        _catalog = [];
        _dexOrders = {};
        final reloadOk = await reloadData(redraw: false);
        if (_disposed) return;
        if (reloadOk) {
          if (_dbState.activeVersion == targetVersion) {
            _setStatus('✓ Pokédex DB updated to $targetVersion');
          } else if (_dbState.hasPendingAction) {
            _setStatus(
              'DB $targetVersion staged — restart to apply (locked)',
            );
          } else {
            _setStatus(
              'DB rolled back / active: ${_dbState.activeVersion}',
            );
          }
        }
      } else {
        _dbState = await updateService.loadLocalState();
        if (_disposed) return;
        _setStatus('DB $targetVersion staged — restart to apply (locked)');
      }
      if (!_disposed) render();
    } catch (e) {
      _setStatus('DB update failed: $e');
      if (!_disposed) render();
    } finally {
      _isUpdatingDb = false;
      updateService.dispose();
    }
  }

  Future<void> flushPendingWrites() async {
    while (_pendingWrites.isNotEmpty) {
      await Future.wait(List.of(_pendingWrites));
    }
  }

  Future<void> initialize() async {
    config = await CliConfig.loadFromDirectory(databaseDirectory);
    if (styleOverride != null) config.tuiStyle = styleOverride!;
    if (pixelArtOverride != null) config.tuiPixelArtMode = pixelArtOverride!;
    _rebuildTheme();

    _liveSync = TuiLiveSync(
      databaseDirectory: databaseDirectory,
      forceOffline: forceOffline,
      overrideApiUri: overrideApiUri,
      overrideToken: overrideToken,
    );
    await _liveSync.start();
    _lastKnownLiveConnected = _liveSync.isLiveGuiConnected;
    _syncSub = _liveSync.changes.listen((_) {
      unawaited(reloadData(redraw: true));
    });

    await reloadData(redraw: false);
  }

  /// Updates connection state tracking and emits a localized toast when switching
  /// between Live GUI API mode and Direct SQLite WAL mode.
  void notifyLiveSyncTransition(bool liveConnected) {
    if (liveConnected == _lastKnownLiveConnected) return;
    _lastKnownLiveConnected = liveConnected;
    _setStatus(
      CoreI18n.tr(
        config.uiLanguage,
        liveConnected ? 'toast_live_connected' : 'toast_direct_mode',
      ),
    );
  }

  void _rebuildTheme() {
    theme = TuiTheme.forStyle(config.tuiStyle, noColor: noColorOverride);
  }

  Future<bool> reloadData({bool redraw = true}) async {
    if (_disposed) return false;
    if (_isReloading) {
      _reloadQueued = true;
      _queuedRedraw = _queuedRedraw || redraw;
      return _activeReloadCompleter?.future ?? Future<bool>.value(true);
    }

    _isReloading = true;
    final completer = Completer<bool>();
    _activeReloadCompleter = completer;
    var shouldRedraw = redraw;
    var lastSucceeded = true;
    try {
      while (!_disposed) {
        _reloadQueued = false;
        _queuedRedraw = false;
        try {
          final db = _liveSync.dbService;
          final updateService = db.createUpdateService();
          try {
            _dbState = await updateService.loadLocalState();
          } catch (_) {
          } finally {
            updateService.dispose();
          }
          if (_catalog.isEmpty) {
            try {
              _catalog = await db.pokemonDao.getAllPokemon();
              _dexOrders = await db.pokemonDao.getAllDexOrders();
              _specialObtainables = await db.pokemonDao.getSpecialObtainables();
            } catch (_) {
              _catalog = const [];
              _dexOrders = const {};
              _specialObtainables = const [];
            }
          }

          if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
            final rawDexes = await _liveSync.apiClient!.listDexes();
            _dexes = rawDexes.map((m) => UserDex.fromJson(m)).toList();
            final rawFolders = await _liveSync.apiClient!.listFolders();
            final fList = rawFolders['folders'] as List? ?? const [];
            _folders = fList
                .whereType<Map>()
                .map((m) => DexFolder.fromJson(Map<String, dynamic>.from(m)))
                .toList();
            _structure = _parseStructure(rawFolders['structure']);
            final rawHunts = await _liveSync.apiClient!.listShinyHunts();
            _hunts = rawHunts.map((m) => ShinyHunt.fromMap(m)).toList();
            try {
              final rawEvents = await _liveSync.apiClient!.listEvents();
              _events = rawEvents.map(EventDistribution.fromMap).toList();
            } catch (_) {
              _events = const [];
            }
          } else {
            _dexes = await db.userDexDao.getAllUserDexes();
            _folders = await db.userDexDao.getAllFolders();
            _structure = await db.userDexDao.getStructure();
            _hunts = await db.shinyHuntDao.getAllShinyHunts();
            try {
              _events = await db.eventDistributionDao.getAllEvents();
            } catch (_) {
              _events = const [];
            }
          }

          for (final f in _folders) {
            _expandedFolders.putIfAbsent(f.id, () => true);
          }

          if (_selectedDexIndex >= _dexes.length) {
            _selectedDexIndex = (_dexes.length - 1).clamp(0, 9999);
          }
          if (_selectedHuntIndex >= _hunts.length) {
            _selectedHuntIndex = (_hunts.length - 1).clamp(0, 9999);
          }
          notifyLiveSyncTransition(_liveSync.isLiveGuiConnected);
          _invalidateDataCache();
          lastSucceeded = true;
        } catch (e) {
          lastSucceeded = false;
          _setStatus('Sync error: $e');
        }
        if (!_reloadQueued) break;
        shouldRedraw = shouldRedraw || _queuedRedraw;
      }
    } finally {
      _isReloading = false;
      if (!completer.isCompleted) {
        completer.complete(!_disposed && lastSucceeded);
      }
      if (identical(_activeReloadCompleter, completer)) {
        _activeReloadCompleter = null;
      }
    }
    if (shouldRedraw && !_disposed) render();
    return lastSucceeded;
  }

  void _invalidateDataCache() {
    _dataRevision++;
    _allEntriesCache.clear();
    _filteredEntriesCache = null;
    _homeTreeCache = null;
    _analyticsCache = null;
  }

  static Map<String, List<String>> _parseStructure(dynamic raw) {
    final result = <String, List<String>>{'root': []};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final val = entry.value;
        if (val is List) {
          result[entry.key.toString()] = val.map((e) => e.toString()).toList();
        }
      }
    }
    return result;
  }

  Future<void> seedFolderAndTreeForTest(String folderTitle, String folderId) async {
    final folder = DexFolder(id: folderId, title: folderTitle);
    await _liveSync.dbService.userDexDao.saveFolder(folder);
    final struct = await _liveSync.dbService.userDexDao.getStructure();
    struct['root'] = [folderId];
    struct[folderId] = [if (_dexes.isNotEmpty) _dexes.first.id];
    await _liveSync.dbService.userDexDao.saveStructure(struct);
    await reloadData(redraw: false);
  }

  Future<void> createQuickDex(
    String title, {
    String region = 'kanto_regional',
    bool includeGenders = false,
    bool includeRegional = false,
    bool includeMega = false,
    bool includeGMax = false,
    bool isShinyDex = false,
  }) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.createDex({
        'title': title,
        'region': region,
        'includeGenders': includeGenders,
        'includeRegional': includeRegional,
        'includeMega': includeMega,
        'includeGMax': includeGMax,
        'isShinyDex': isShinyDex,
      });
    } else {
      final dex = UserDex(
        id: const Uuid().v4(),
        title: title,
        region: region,
        includeGenders: includeGenders,
        includeRegional: includeRegional,
        includeMega: includeMega,
        includeGMax: includeGMax,
        includeOther: false,
        isShinyDex: isShinyDex,
      );
      await _liveSync.dbService.userDexDao.saveUserDex(dex);
      final struct = await _liveSync.dbService.userDexDao.getStructure();
      struct.putIfAbsent('root', () => []).add(dex.id);
      await _liveSync.dbService.userDexDao.saveStructure(struct);
    }
    await reloadData(redraw: false);
  }

  Future<void> createQuickHunt(
    int pokemonId, {
    String game = 'Scarlet',
    double generation = 9.0,
    String method = 'Wild',
    double baseOdds = 4096.0,
  }) async {
    final poke = _catalog.where((p) => p.id == pokemonId).firstOrNull;
    final name = poke?.getName(_effPokeLang) ?? 'Pokemon #$pokemonId';
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.createShinyHunt({
        'title': '$name Hunt',
        'pokemonId': pokemonId,
        'pokemonName': name,
        'game': game,
        'generation': generation,
        'method': method,
        'baseOdds': baseOdds,
      });
    } else {
      final now = DateTime.now().toUtc();
      final hunt = ShinyHunt(
        id: const Uuid().v4(),
        title: '$name Hunt',
        pokemonId: pokemonId,
        pokemonName: name,
        game: game,
        generation: generation,
        method: method,
        baseOdds: baseOdds,
        createdAt: now,
        updatedAt: now,
        timerStartedAt: now,
        lastInteractionAt: now,
      );
      await _liveSync.dbService.shinyHuntDao.saveShinyHunt(hunt);
    }
    await reloadData(redraw: false);
  }

  String get _effPokeLang => CoreI18n.resolveEffectivePokemonLanguage(
    config.uiLanguage,
    config.pokemonLanguage,
  );

  List<Pokemon> _baseSpeciesForDex(UserDex? dex) {
    final order = dex != null ? _dexOrders[dex.region] : null;
    if (order != null && order.isNotEmpty) {
      final byId = {for (final p in _catalog) p.id: p};
      return [
        for (final id in order)
          if (byId.containsKey(id)) byId[id]!,
      ];
    }
    return _catalog;
  }

  List<TuiDexEntry> _allEntriesForDex(UserDex? dex) {
    if (dex == null) return const [];
    final cached = _allEntriesCache[dex.id];
    if (cached != null && cached.$1 == _dataRevision) {
      return cached.$2;
    }
    final built = List<TuiDexEntry>.unmodifiable(
      TuiDexEntryBuilder.buildEntries(
        dex,
        _baseSpeciesForDex(dex),
        eventDistributions: _events,
        specialObtainables: _specialObtainables,
        language: config.uiLanguage,
      ),
    );
    _allEntriesCache[dex.id] = (_dataRevision, built);
    return built;
  }

  List<TuiDexEntry> _filteredEntriesForActiveDex() {
    final dex = activeDex;
    if (dex == null) return const [];
    final lang = _effPokeLang;
    final query = _searchQuery.trim().toLowerCase();
    final cached = _filteredEntriesCache;
    if (cached != null &&
        cached.$1 == dex.id &&
        cached.$2 == _dataRevision &&
        cached.$3 == _dexFilter &&
        cached.$4 == query &&
        cached.$5 == lang) {
      return cached.$6;
    }

    var base = _allEntriesForDex(dex);

    base = switch (_dexFilter) {
      DexFilterMode.all => base,
      DexFilterMode.caught => base.where((e) => e.isCaughtIn(dex)).toList(),
      DexFilterMode.missing => base.where((e) => !e.isCaughtIn(dex)).toList(),
      DexFilterMode.shiny => base.where((e) => e.isShinyIn(dex)).toList(),
    };

    final result = query.isEmpty
        ? base
        : base
            .where(
              (e) =>
                  '${e.pokemon.id}' == query ||
                  e.displayName(lang).toLowerCase().contains(query) ||
                  e.pokemon.names.values.any((n) => n.toLowerCase().contains(query)),
            )
            .toList();

    final frozen = List<TuiDexEntry>.unmodifiable(result);
    _filteredEntriesCache = (dex.id, _dataRevision, _dexFilter, query, lang, frozen);
    return frozen;
  }

  GlobalAnalyticsSnapshot _getAnalyticsSnapshot() {
    final cached = _analyticsCache;
    if (cached != null && cached.$1 == _dataRevision) {
      return cached.$2;
    }
    final snapshot = GlobalAnalyticsCalculator.calculate(
      dexes: _dexes,
      hunts: _hunts,
      catalog: _catalog,
    );
    _analyticsCache = (_dataRevision, snapshot);
    return snapshot;
  }

  List<HomeTreeNode> _buildHomeTreeNodes() {
    final cached = _homeTreeCache;
    if (cached != null && cached.$1 == _dataRevision) {
      return cached.$2;
    }
    final folderById = {for (final f in _folders) f.id: f};
    final dexById = {for (final d in _dexes) d.id: d};
    final visited = <String>{};
    final nodes = <HomeTreeNode>[];

    final ownedByFolder = <String>{};
    for (final entry in _structure.entries) {
      if (folderById.containsKey(entry.key)) {
        ownedByFolder.addAll(entry.value);
      }
    }

    void walk(String parentId, int depth, String ancestorPrefix) {
      final children = (_structure[parentId] ?? const <String>[])
          .where((id) => folderById.containsKey(id) || dexById.containsKey(id))
          .toList();

      for (var i = 0; i < children.length; i++) {
        final childId = children[i];
        if (!visited.add(childId)) continue;
        final isLast = i == children.length - 1;
        final connector = depth == 0 ? '' : (isLast ? '└─ ' : '├─ ');
        final nextAncestor = depth == 0
            ? ''
            : '$ancestorPrefix${isLast ? '   ' : '│  '}';

        final folder = folderById[childId];
        if (folder != null) {
          final expanded = _expandedFolders[folder.id] ?? true;
          nodes.add(
            HomeTreeNode(
              id: folder.id,
              isFolder: true,
              folder: folder,
              depth: depth,
              prefix: '$ancestorPrefix$connector',
              expanded: expanded,
            ),
          );
          if (expanded) walk(folder.id, depth + 1, nextAncestor);
          continue;
        }

        final dex = dexById[childId];
        if (dex != null) {
          nodes.add(
            HomeTreeNode(
              id: dex.id,
              isFolder: false,
              dex: dex,
              depth: depth,
              prefix: '$ancestorPrefix$connector',
            ),
          );
        }
      }
    }

    walk('root', 0, '');

    for (final f in _folders) {
      if (!visited.contains(f.id) && !ownedByFolder.contains(f.id)) {
        visited.add(f.id);
        final expanded = _expandedFolders[f.id] ?? true;
        nodes.add(
          HomeTreeNode(
            id: f.id,
            isFolder: true,
            folder: f,
            depth: 0,
            prefix: '',
            expanded: expanded,
          ),
        );
        if (expanded) walk(f.id, 1, '  ');
      }
    }
    for (final d in _dexes) {
      if (!visited.contains(d.id) && !ownedByFolder.contains(d.id)) {
        visited.add(d.id);
        nodes.add(
          HomeTreeNode(
            id: d.id,
            isFolder: false,
            dex: d,
            depth: 0,
            prefix: '',
          ),
        );
      }
    }

    final frozen = List<HomeTreeNode>.unmodifiable(nodes);
    _homeTreeCache = (_dataRevision, frozen);
    return frozen;
  }

  void resize(int width, int height) {
    buffer.resize(width, height);
    render(forceFullRedraw: true);
  }

  void cycleStyle() {
    const all = TuiStyle.values;
    config.tuiStyle = all[(all.indexOf(config.tuiStyle) + 1) % all.length];
    _rebuildTheme();
    _trackWrite(config.saveToDirectory(databaseDirectory));
    _setStatus('Theme: ${config.tuiStyle.id}');
  }

  void cyclePixelArtMode() {
    const all = TuiPixelArtMode.values;
    config.tuiPixelArtMode = all[(all.indexOf(config.tuiPixelArtMode) + 1) % all.length];
    _trackWrite(config.saveToDirectory(databaseDirectory));
    _setStatus('Pixel-Art: ${config.tuiPixelArtMode.id}');
  }

  void cycleUiLanguage() {
    const langs = CoreI18n.supportedAppLanguages;
    config.uiLanguage = langs[(langs.indexOf(config.uiLanguage) + 1) % langs.length];
    _trackWrite(config.saveToDirectory(databaseDirectory));
  }

  void cyclePokemonLanguage() {
    final options = ['auto', ...CoreI18n.pokemonFranchiseLanguages];
    config.pokemonLanguage =
        options[(options.indexOf(config.pokemonLanguage) + 1) % options.length];
    _trackWrite(config.saveToDirectory(databaseDirectory));
  }

  void handleInput(TuiInputEvent ev) => _handleInputImpl(ev);

  String renderFrameText() => _renderFrameTextImpl();

  void render({bool forceFullRedraw = false}) =>
      _renderImpl(forceFullRedraw: forceFullRedraw);

  Future<void> _createFolder(String title) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.createFolder(title);
    } else {
      final folder = DexFolder(id: 'folder_${const Uuid().v4()}', title: title);
      await _liveSync.dbService.userDexDao.saveFolder(folder);
      final struct = await _liveSync.dbService.userDexDao.getStructure();
      struct.putIfAbsent('root', () => []).add(folder.id);
      await _liveSync.dbService.userDexDao.saveStructure(struct);
    }
    await reloadData(redraw: false);
  }

  Future<void> _renameDex(String dexId, String newTitle) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.updateDex(dexId, {'title': newTitle});
    } else {
      final existing = _dexes.where((d) => d.id == dexId).firstOrNull;
      if (existing != null) {
        final updated = existing.copyWith(title: newTitle);
        await _liveSync.dbService.userDexDao.saveUserDex(updated);
      }
    }
    await reloadData(redraw: false);
  }

  Future<void> _deleteDex(String dexId) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.deleteDex(dexId);
    } else {
      await _liveSync.dbService.userDexDao.deleteUserDex(dexId);
    }
    await reloadData(redraw: false);
  }

  Future<void> _deleteFolder(String folderId) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.deleteFolder(folderId, recursive: false);
    } else {
      await _liveSync.dbService.userDexDao.deleteFolder(folderId, recursive: false);
    }
    await reloadData(redraw: false);
  }

  Future<void> _persistHuntUpdate(ShinyHunt hunt) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.updateShinyHunt(hunt.id, {
        'status': hunt.status,
        'incrementStep': hunt.incrementStep,
      });
    } else {
      hunt.updatedAt = DateTime.now().toUtc();
      await _liveSync.dbService.shinyHuntDao.saveShinyHunt(hunt);
    }
    await reloadData(redraw: false);
  }

  Future<void> _deleteHunt(String huntId) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.deleteShinyHunt(huntId);
    } else {
      await _liveSync.dbService.shinyHuntDao.deleteShinyHunt(huntId);
    }
    await reloadData(redraw: false);
  }

  Future<void> _persistPokemonMark(
    String dexId,
    int pokemonId,
    String uid,
    bool? caught,
    bool? shiny,
    bool? alpha,
  ) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.markPokemon({
        'dexId': dexId,
        'pokemonId': pokemonId,
        'uniqueId': uid,
        'caught': ?caught,
        'shiny': ?shiny,
        'alpha': ?alpha,
      });
    } else {
      await _liveSync.dbService.userDexDao.savePokemonStatus(
        dexId,
        uid,
        isCaught: caught,
        isShiny: shiny,
        isAlpha: alpha,
      );
    }
  }

  Future<void> _persistHuntInc(ShinyHunt hunt, int delta) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.incrementShinyHunt(huntId: hunt.id, step: delta);
    } else {
      hunt.updatedAt = DateTime.now().toUtc();
      await _liveSync.dbService.shinyHuntDao.saveShinyHunt(hunt);
    }
  }

  Future<void> _recordPhase(ShinyHunt hunt, {Pokemon? caughtPokemon}) async {
    final pokeId = caughtPokemon?.id;
    final pokeName = caughtPokemon?.getName(_effPokeLang) ?? 'Phase Shiny';

    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      final res = await _liveSync.apiClient!.addShinyPhase(
        huntId: hunt.id,
        caughtPokemonId: pokeId,
        caughtPokemonName: pokeName,
      );
      final nextPhase = (res['phase'] as num?)?.toInt() ?? (hunt.phase + 1);
      _setStatus('★ Phase $nextPhase: $pokeName');
    } else {
      hunt.phaseHistory.add(
        ShinyPhaseEntry(
          phaseNumber: hunt.phase,
          encounters: hunt.currentEncounters,
          caughtPokemonId: pokeId,
          caughtPokemonName: pokeName,
          completedAt: DateTime.now().toUtc(),
        ),
      );
      hunt.priorPhaseEncounters += hunt.currentEncounters;
      hunt.currentEncounters = 0;
      hunt.phase += 1;
      hunt.updatedAt = DateTime.now().toUtc();
      await _liveSync.dbService.shinyHuntDao.saveShinyHunt(hunt);
      _setStatus('★ Phase ${hunt.phase}: $pokeName');
    }
    await reloadData(redraw: true);
  }

  /// Starts a 1-second redraw timer for the Shiny tab in interactive terminal sessions.
  void startShinyTickTimer() {
    _shinyTickTimer?.cancel();
    _shinyTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _shouldQuit) return;
      if (_activeTab == 2 && (activeHunt?.isActive ?? false)) {
        render();
      }
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    _shinyTickTimer?.cancel();
    _shinyTickTimer = null;
    await _syncSub?.cancel();
    await flushPendingWrites();
    await _liveSync.dispose();
  }
}
