import 'dart:async';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:uuid/uuid.dart';
import '../render/input_parser.dart';
import '../render/sprite_pixel_decoder.dart';
import '../render/terminal_buffer.dart';
import '../render/tui_theme.dart';
import '../sync/tui_live_sync.dart';
import '../views/dex_view.dart';
import '../views/home_view.dart';
import '../views/settings_view.dart';
import '../views/shiny_view.dart';
import '../views/tools_view.dart';
import '../views/tui_view_context.dart';
import 'tui_dex_entry.dart';
import 'tui_modal.dart';
import 'tui_tools_state.dart';

/// Full-screen, double-buffered PokéVault Terminal User Interface (Modern Dashboard).
class TuiApp {
  final String databaseDirectory;
  final bool forceOffline;
  final bool noColorOverride;
  final TuiStyle? styleOverride;
  final TuiPixelArtMode? pixelArtOverride;
  final Uri? overrideApiUri;
  final String? overrideToken;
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
  List<ShinyHunt> _hunts = [];
  Map<String, List<int>> _dexOrders = {};

  int _activeTab = 0; // 0: Dex, 1: Home, 2: Shiny, 3: Tools, 4: Settings
  int _selectedDexIndex = 0;
  int _selectedSlotIndex = 0;
  int _selectedHomeIndex = 0;
  int _homeScrollOffset = 0;
  int _selectedHuntIndex = 0;
  int _selectedGuideIndex = 0;
  int _selectedSettingsRow = 0;

  bool _isBoxView = true;
  DexFilterMode _dexFilter = DexFilterMode.all;
  bool _isSearching = false;
  String _searchQuery = '';
  bool _showHelp = false;
  String _statusMessage = '';
  DateTime? _statusExpiresAt;
  bool _shouldQuit = false;
  bool _disposed = false;
  TuiModalState? _activeModal;
  final Set<Future<void>> _pendingWrites = {};
  final List<TuiHitbox> _hitboxes = [];

  final TuiToolsState _tools = TuiToolsState();
  bool _isReloading = false;
  bool _reloadQueued = false;
  bool _queuedRedraw = false;
  bool _lastKnownLiveConnected = false;
  int _dataRevision = 0;

  final Map<String, (int revision, List<TuiDexEntry> entries)> _allEntriesCache = {};
  (String dexId, int revision, DexFilterMode filter, String query, String lang, List<TuiDexEntry> entries)?
      _filteredEntriesCache;
  (int revision, List<HomeTreeNode> nodes)? _homeTreeCache;

  static const List<int> _huntStepOptions = [1, 2, 4, 5, 10];

  TuiApp({
    required this.databaseDirectory,
    this.forceOffline = false,
    this.noColorOverride = false,
    this.styleOverride,
    this.pixelArtOverride,
    this.overrideApiUri,
    this.overrideToken,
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

  Future<void> reloadData({bool redraw = true}) async {
    if (_disposed) return;
    if (_isReloading) {
      _reloadQueued = true;
      _queuedRedraw = _queuedRedraw || redraw;
      return;
    }

    _isReloading = true;
    var shouldRedraw = redraw;
    try {
      while (!_disposed) {
        _reloadQueued = false;
        _queuedRedraw = false;
        try {
          final db = _liveSync.dbService;
          if (_catalog.isEmpty) {
            try {
              _catalog = await db.pokemonDao.getAllPokemon();
              _dexOrders = await db.pokemonDao.getAllDexOrders();
            } catch (_) {
              _catalog = const [];
              _dexOrders = const {};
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
          } else {
            _dexes = await db.userDexDao.getAllUserDexes();
            _folders = await db.userDexDao.getAllFolders();
            _structure = await db.userDexDao.getStructure();
            _hunts = await db.shinyHuntDao.getAllShinyHunts();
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
        } catch (e) {
          _setStatus('Sync error: $e');
        }
        if (!_reloadQueued) break;
        shouldRedraw = shouldRedraw || _queuedRedraw;
      }
    } finally {
      _isReloading = false;
    }
    if (shouldRedraw && !_disposed) render();
  }

  void _invalidateDataCache() {
    _dataRevision++;
    _allEntriesCache.clear();
    _filteredEntriesCache = null;
    _homeTreeCache = null;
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
      TuiDexEntryBuilder.buildEntries(dex, _baseSpeciesForDex(dex)),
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

  void handleInput(TuiInputEvent ev) {
    if (ev.key == TuiKey.ctrlC) {
      _shouldQuit = true;
      return;
    }

    if (ev.mouseAction != TuiMouseAction.none && config.tuiMouseEnabled) {
      _handleMouse(ev);
      return;
    }

    if (_activeModal != null) {
      final action = _activeModal!.handleKey(
        ev,
        catalog: _catalog,
        pokeLang: _effPokeLang,
      );
      if (action != null) _finishModal(action.confirmed);
      return;
    }

    if (_showHelp) {
      if (ev.key == TuiKey.escape ||
          ev.char == '?' ||
          ev.char == 'q' ||
          ev.key == TuiKey.enter) {
        _showHelp = false;
      }
      return;
    }

    if (_isSearching) {
      if (ev.key == TuiKey.escape) {
        _searchQuery = '';
        _selectedSlotIndex = 0;
        _isSearching = false;
      } else if (ev.key == TuiKey.enter) {
        _isSearching = false;
      } else if (ev.key == TuiKey.backspace) {
        if (_searchQuery.isNotEmpty) {
          _searchQuery = _searchQuery.substring(0, _searchQuery.length - 1);
          _selectedSlotIndex = 0;
        }
      } else if (ev.char != null && ev.char!.isNotEmpty) {
        _searchQuery += ev.char!;
        _selectedSlotIndex = 0;
      }
      return;
    }

    if (ev.key == TuiKey.escape && _activeTab == 0 && _searchQuery.isNotEmpty) {
      _searchQuery = '';
      _selectedSlotIndex = 0;
      _setStatus('Search cleared');
      return;
    }

    if (ev.char == 'q') {
      _shouldQuit = true;
      return;
    }
    if (ev.char == '?') {
      _showHelp = true;
      return;
    }
    if (ev.key == TuiKey.tab) {
      _activeTab = (_activeTab + 1) % 5;
      return;
    }
    if (ev.key == TuiKey.shiftTab) {
      _activeTab = (_activeTab + 4) % 5;
      return;
    }
    if (ev.char == '1' ||
        ev.char == '2' ||
        ev.char == '3' ||
        ev.char == '4' ||
        ev.char == '5') {
      _activeTab = int.parse(ev.char!) - 1;
      return;
    }

    switch (_activeTab) {
      case 0:
        _handleDexKey(ev);
      case 1:
        _handleHomeKey(ev);
      case 2:
        _handleShinyKey(ev);
      case 3:
        _handleToolsKey(ev);
      case 4:
        _handleSettingsKey(ev);
    }
  }

  void _handleMouse(TuiInputEvent ev) {
    if (ev.mouseAction == TuiMouseAction.wheelDown) {
      handleInput(const TuiInputEvent.key(TuiKey.down));
      return;
    }
    if (ev.mouseAction == TuiMouseAction.wheelUp) {
      handleInput(const TuiInputEvent.key(TuiKey.up));
      return;
    }
    if (ev.mouseAction != TuiMouseAction.leftDown) return;

    for (var i = _hitboxes.length - 1; i >= 0; i--) {
      if (_hitboxes[i].contains(ev.x, ev.y)) {
        _hitboxes[i].onClick();
        return;
      }
    }
  }

  void _finishModal(bool confirmed) {
    final modal = _activeModal;
    _activeModal = null;
    if (!confirmed || modal == null) return;

    switch (modal.kind) {
      case TuiModalKind.createDex:
        final title = modal.inputText.trim().isNotEmpty
            ? modal.inputText.trim()
            : 'Dex ${_dexes.length + 1}';
        final region = TuiModalState.dexRegions[
            modal.selectedOptionIndex % TuiModalState.dexRegions.length];
        _trackWrite(
          createQuickDex(
            title,
            region: region,
            includeGenders: modal.includeGenders,
            includeRegional: modal.includeRegional,
            includeMega: modal.includeMega,
            includeGMax: modal.includeGMax,
            isShinyDex: modal.isShinyDex,
          ),
        );
        _setStatus('✓ Created "$title"');
      case TuiModalKind.createFolder:
        final title = modal.inputText.trim().isNotEmpty
            ? modal.inputText.trim()
            : 'Folder ${_folders.length + 1}';
        _trackWrite(_createFolder(title));
        _setStatus('✓ Folder "$title"');
      case TuiModalKind.renameDex:
        final id = modal.targetId;
        final title = modal.inputText.trim();
        if (id != null && title.isNotEmpty) {
          _trackWrite(_renameDex(id, title));
          _setStatus('✓ Renamed to "$title"');
        }
      case TuiModalKind.confirmDelete:
        final id = modal.targetId;
        if (id == null) return;
        switch (modal.deleteTargetType) {
          case 'dex':
            _trackWrite(_deleteDex(id));
            _setStatus('✓ Deleted Dex');
          case 'folder':
            _trackWrite(_deleteFolder(id));
            _setStatus('✓ Deleted Folder');
          case 'hunt':
            _trackWrite(_deleteHunt(id));
            _setStatus('✓ Deleted Hunt');
        }
      case TuiModalKind.createHunt:
        final matches = modal.filterCatalog(_catalog, _effPokeLang);
        final chosen = matches.isNotEmpty
            ? matches[modal.selectedOptionIndex.clamp(0, matches.length - 1)]
            : null;
        final preset = TuiModalState.huntPresets[
            modal.selectedPresetIndex % TuiModalState.huntPresets.length];
        _trackWrite(
          createQuickHunt(
            chosen?.id ?? 25,
            game: preset.$2,
            generation: preset.$3,
            method: preset.$1.split(' ').first,
            baseOdds: preset.$4,
          ),
        );
        _setStatus('✓ Started Hunt');
      case TuiModalKind.logPhaseShiny:
        final hunt = _hunts.where((h) => h.id == modal.targetId).firstOrNull ?? activeHunt;
        if (hunt != null) {
          final matches = modal.filterCatalog(_catalog, _effPokeLang);
          final chosen = matches.isNotEmpty
              ? matches[modal.selectedOptionIndex.clamp(0, matches.length - 1)]
              : null;
          _trackWrite(_recordPhase(hunt, caughtPokemon: chosen));
        }
      case TuiModalKind.pickCalcPokemon:
        final matches = modal.filterCatalog(_catalog, _effPokeLang);
        if (matches.isNotEmpty) {
          final chosen = matches[modal.selectedOptionIndex.clamp(0, matches.length - 1)];
          _tools.calcPokemonId = chosen.id;
          _setStatus('Calculator: #${chosen.id} ${chosen.getName(_effPokeLang)}');
        }
      case TuiModalKind.pickBreedStart:
        final matches = modal.filterCatalog(_catalog, _effPokeLang);
        if (matches.isNotEmpty) {
          final chosen = matches[modal.selectedOptionIndex.clamp(0, matches.length - 1)];
          _tools.breedStartId = chosen.id;
          _setStatus('Breed Start: #${chosen.id} ${chosen.getName(_effPokeLang)}');
        }
      case TuiModalKind.pickBreedTarget:
        final matches = modal.filterCatalog(_catalog, _effPokeLang);
        if (matches.isNotEmpty) {
          final chosen = matches[modal.selectedOptionIndex.clamp(0, matches.length - 1)];
          _tools.breedTargetId = chosen.id;
          _setStatus('Breed Target: #${chosen.id} ${chosen.getName(_effPokeLang)}');
        }
      case TuiModalKind.jumpTo:
        _applyJumpTarget(modal.inputText);
    }
  }

  void _applyJumpTarget(String raw) {
    final entries = _filteredEntriesForActiveDex();
    if (entries.isEmpty) {
      _setStatus('No entries to jump to');
      return;
    }
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) return;

    final boxMatch = RegExp(r'^(?:b|box)\s*(\d+)$').firstMatch(q);
    if (boxMatch != null) {
      final boxNum = int.tryParse(boxMatch.group(1)!) ?? 1;
      final target = ((boxNum - 1) * 30).clamp(0, entries.length - 1);
      _selectedSlotIndex = target;
      _setStatus('Box $boxNum');
      return;
    }

    final idNum = int.tryParse(q.replaceFirst('#', ''));
    if (idNum != null) {
      final idx = entries.indexWhere((e) => e.pokemon.id == idNum);
      if (idx != -1) {
        _selectedSlotIndex = idx;
        _setStatus('#${idNum.toString().padLeft(4, '0')} ${entries[idx].displayName(_effPokeLang)}');
      } else {
        _setStatus('#$idNum not in current view');
      }
      return;
    }

    final nameIdx = entries.indexWhere(
      (e) =>
          e.displayName(_effPokeLang).toLowerCase().contains(q) ||
          e.pokemon.names.values.any((n) => n.toLowerCase().contains(q)),
    );
    if (nameIdx != -1) {
      _selectedSlotIndex = nameIdx;
      _setStatus(entries[nameIdx].displayName(_effPokeLang));
    } else {
      _setStatus('Not found: "$q"');
    }
  }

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
        final updated = UserDex(
          id: existing.id,
          title: newTitle,
          region: existing.region,
          includeGenders: existing.includeGenders,
          includeRegional: existing.includeRegional,
          includeMega: existing.includeMega,
          includeGMax: existing.includeGMax,
          includeOther: existing.includeOther,
          includeTrades: existing.includeTrades,
          includeGifts: existing.includeGifts,
          includeGlitch: existing.includeGlitch,
          isShinyDex: existing.isShinyDex,
          caughtIds: existing.caughtIds,
          shinyIds: existing.shinyIds,
          ignoredIds: existing.ignoredIds,
          alphaIds: existing.alphaIds,
          viewMode: existing.viewMode,
          sortMode: existing.sortMode,
          customBoxes: existing.customBoxes,
        );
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

  void _openDexInTab(UserDex dex) {
    final idx = _dexes.indexWhere((d) => d.id == dex.id);
    if (idx != -1) {
      _selectedDexIndex = idx;
      _selectedSlotIndex = 0;
      _activeTab = 0;
    }
  }

  void _switchDexByDelta(int delta) {
    if (_dexes.length <= 1) return;
    _selectedDexIndex = (_selectedDexIndex + delta + _dexes.length) % _dexes.length;
    _selectedSlotIndex = 0;
    _searchQuery = '';
    _isSearching = false;
  }

  void _openCreateDexModal() {
    _activeModal = TuiModalState(
      kind: TuiModalKind.createDex,
      title: CoreI18n.tr(config.uiLanguage, 'modal_create_dex'),
    );
  }

  void _openCreateFolderModal() {
    _activeModal = TuiModalState(
      kind: TuiModalKind.createFolder,
      title: CoreI18n.tr(config.uiLanguage, 'modal_create_folder'),
    );
  }

  void _openCreateHuntModal() {
    _activeModal = TuiModalState(
      kind: TuiModalKind.createHunt,
      title: CoreI18n.tr(config.uiLanguage, 'modal_create_hunt'),
    );
  }

  void _handleDexKey(TuiInputEvent ev) {
    if (ev.char == '<' || ev.char == ',') {
      _switchDexByDelta(-1);
      return;
    }
    if (ev.char == '>' || ev.char == '.') {
      _switchDexByDelta(1);
      return;
    }
    if (ev.char == 'v') {
      _isBoxView = !_isBoxView;
      return;
    }
    if (ev.char == 'f') {
      _dexFilter = _dexFilter.next();
      _selectedSlotIndex = 0;
      return;
    }
    if (ev.char == '/') {
      _isSearching = true;
      return;
    }
    if (ev.char == 'g' && activeDex != null) {
      _activeModal = TuiModalState(
        kind: TuiModalKind.jumpTo,
        title: CoreI18n.tr(config.uiLanguage, 'modal_jump_to'),
      );
      return;
    }
    if (ev.char == 'n' && _dexes.isEmpty) {
      _openCreateDexModal();
      return;
    }
    final entries = _filteredEntriesForActiveDex();
    if (entries.isEmpty) return;

    final maxIdx = entries.length - 1;
    final stepRow = _isBoxView ? 6 : 1;
    if (ev.key == TuiKey.right || ev.char == 'l') {
      _selectedSlotIndex = (_selectedSlotIndex + 1).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.left || ev.char == 'h') {
      _selectedSlotIndex = (_selectedSlotIndex - 1).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedSlotIndex = (_selectedSlotIndex + stepRow).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedSlotIndex = (_selectedSlotIndex - stepRow).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.pageDown || ev.char == ']') {
      _selectedSlotIndex = (_selectedSlotIndex + 30).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.pageUp || ev.char == '[') {
      _selectedSlotIndex = (_selectedSlotIndex - 30).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.home) {
      _selectedSlotIndex = 0;
    } else if (ev.key == TuiKey.end) {
      _selectedSlotIndex = maxIdx;
    } else if (ev.char == ' ' || ev.char == 's' || ev.char == 'a') {
      _toggleEntryFlag(
        entries[_selectedSlotIndex.clamp(0, maxIdx)],
        toggleCaught: ev.char == ' ',
        toggleShiny: ev.char == 's',
        toggleAlpha: ev.char == 'a',
      );
    }
  }

  void _toggleEntryFlag(
    TuiDexEntry entry, {
    bool toggleCaught = false,
    bool toggleShiny = false,
    bool toggleAlpha = false,
  }) {
    final dex = activeDex;
    if (dex == null) return;
    final uid = entry.uniqueId;
    final nextCaught = toggleCaught ? !entry.isCaughtIn(dex) : null;
    final nextShiny = toggleShiny ? !entry.isShinyIn(dex) : null;
    final nextAlpha = toggleAlpha ? !entry.isAlphaIn(dex) : null;

    if (nextCaught == true && !dex.caughtIds.contains(uid)) {
      dex.caughtIds.add(uid);
    } else if (nextCaught == false) {
      dex.caughtIds.remove(uid);
      if (entry.isBaseNormal) dex.caughtIds.remove('${entry.pokemon.id}_normal');
    }
    if (nextShiny == true && !dex.shinyIds.contains(uid)) {
      dex.shinyIds.add(uid);
    } else if (nextShiny == false) {
      dex.shinyIds.remove(uid);
      if (entry.isBaseNormal) dex.shinyIds.remove('${entry.pokemon.id}_normal');
    }
    if (nextAlpha == true && !dex.alphaIds.contains(uid)) {
      dex.alphaIds.add(uid);
    } else if (nextAlpha == false) {
      dex.alphaIds.remove(uid);
      if (entry.isBaseNormal) dex.alphaIds.remove('${entry.pokemon.id}_normal');
    }

    _invalidateDataCache();
    _trackWrite(
      _persistPokemonMark(dex.id, entry.pokemon.id, uid, nextCaught, nextShiny, nextAlpha),
    );
    _setStatus('✓ #${entry.pokemon.id.toString().padLeft(4, '0')} ${entry.displayName(_effPokeLang)}');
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

  void _handleHomeKey(TuiInputEvent ev) {
    if (ev.char == 'n') {
      _openCreateDexModal();
      return;
    }
    if (ev.char == 'f') {
      _openCreateFolderModal();
      return;
    }
    final nodes = _buildHomeTreeNodes();
    if (nodes.isEmpty) return;
    _selectedHomeIndex = _selectedHomeIndex.clamp(0, nodes.length - 1);

    if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedHomeIndex = (_selectedHomeIndex + 1).clamp(0, nodes.length - 1);
      return;
    }
    if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedHomeIndex = (_selectedHomeIndex - 1).clamp(0, nodes.length - 1);
      return;
    }
    if (ev.key == TuiKey.pageDown) {
      _selectedHomeIndex = (_selectedHomeIndex + 10).clamp(0, nodes.length - 1);
      return;
    }
    if (ev.key == TuiKey.pageUp) {
      _selectedHomeIndex = (_selectedHomeIndex - 10).clamp(0, nodes.length - 1);
      return;
    }
    if (ev.key == TuiKey.home) {
      _selectedHomeIndex = 0;
      return;
    }
    if (ev.key == TuiKey.end) {
      _selectedHomeIndex = nodes.length - 1;
      return;
    }

    final current = nodes[_selectedHomeIndex];
    if (ev.char == 'r' && !current.isFolder && current.dex != null) {
      _activeModal = TuiModalState(
        kind: TuiModalKind.renameDex,
        title: CoreI18n.tr(config.uiLanguage, 'modal_rename_dex'),
        inputText: current.dex!.title,
        targetId: current.dex!.id,
      );
      return;
    }
    if (ev.char == 'd' || ev.key == TuiKey.delete) {
      _activeModal = TuiModalState(
        kind: TuiModalKind.confirmDelete,
        title: CoreI18n.tr(config.uiLanguage, 'modal_delete_confirm'),
        targetId: current.id,
        targetLabel: current.isFolder ? current.folder!.title : current.dex!.title,
        deleteTargetType: current.isFolder ? 'folder' : 'dex',
      );
      return;
    }

    if (current.isFolder) {
      if (ev.key == TuiKey.left || ev.char == 'h') {
        _expandedFolders[current.id] = false;
        _invalidateDataCache();
      } else if (ev.key == TuiKey.right || ev.char == 'l') {
        _expandedFolders[current.id] = true;
        _invalidateDataCache();
      } else if (ev.key == TuiKey.enter || ev.char == ' ') {
        _expandedFolders[current.id] = !current.expanded;
        _invalidateDataCache();
      }
      return;
    }

    if ((ev.key == TuiKey.enter || ev.key == TuiKey.right || ev.char == ' ') &&
        current.dex != null) {
      _openDexInTab(current.dex!);
    }
  }

  void _handleShinyKey(TuiInputEvent ev) {
    if (ev.char == 'n') {
      _openCreateHuntModal();
      return;
    }
    final hunt = activeHunt;
    if (hunt == null) return;

    if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedHuntIndex = (_selectedHuntIndex + 1).clamp(0, _hunts.length - 1);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedHuntIndex = (_selectedHuntIndex - 1).clamp(0, _hunts.length - 1);
    } else if (ev.char == '+' || ev.char == ' ') {
      hunt.currentEncounters += hunt.incrementStep;
      _trackWrite(_persistHuntInc(hunt, hunt.incrementStep));
    } else if (ev.char == '-') {
      hunt.currentEncounters = (hunt.currentEncounters - hunt.incrementStep).clamp(0, 9999999);
      _trackWrite(_persistHuntInc(hunt, -hunt.incrementStep));
    } else if (ev.char == 'p') {
      _activeModal = TuiModalState(
        kind: TuiModalKind.logPhaseShiny,
        title: 'Log Phase Shiny (Phase ${hunt.phase})',
        targetId: hunt.id,
      );
    } else if (ev.char == 's') {
      final curIdx = _huntStepOptions.indexOf(hunt.incrementStep);
      hunt.incrementStep = _huntStepOptions[(curIdx + 1) % _huntStepOptions.length];
      _trackWrite(_persistHuntUpdate(hunt));
      _setStatus('Step: +${hunt.incrementStep}');
    } else if (ev.char == 'P') {
      hunt.status = hunt.isPaused ? 'active' : 'paused';
      _trackWrite(_persistHuntUpdate(hunt));
      _setStatus('Hunt: ${hunt.status}');
    } else if (ev.char == 'c') {
      hunt.status = 'completed';
      hunt.completedAt = DateTime.now().toUtc();
      _trackWrite(_persistHuntUpdate(hunt));
      _setStatus('✓ Completed hunt');
    } else if (ev.char == 'd' || ev.key == TuiKey.delete) {
      _activeModal = TuiModalState(
        kind: TuiModalKind.confirmDelete,
        title: CoreI18n.tr(config.uiLanguage, 'modal_delete_confirm'),
        targetId: hunt.id,
        targetLabel: hunt.title,
        deleteTargetType: 'hunt',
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
      await _liveSync.apiClient!.addShinyPhase(
        huntId: hunt.id,
        caughtPokemonId: pokeId,
        caughtPokemonName: pokeName,
      );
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
    }
    _setStatus('★ Phase ${hunt.phase}: $pokeName');
    await reloadData(redraw: true);
  }

  void _handleToolsKey(TuiInputEvent ev) {
    final guides = CoreCalculators.shinyGuides;
    if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedGuideIndex = (_selectedGuideIndex + 1).clamp(0, guides.length - 1);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedGuideIndex = (_selectedGuideIndex - 1).clamp(0, guides.length - 1);
    } else if (ev.char == 'm' || ev.key == TuiKey.right) {
      _tools.nextSubMode();
    } else if (ev.key == TuiKey.left) {
      _tools.prevSubMode();
    } else if (_tools.subMode == 0) {
      if (ev.char == 'p') {
        _activeModal = TuiModalState(
          kind: TuiModalKind.pickCalcPokemon,
          title: CoreI18n.tr(config.uiLanguage, 'modal_pick_pokemon'),
        );
      } else if (ev.char == 'b') {
        _tools.cycleBall();
      } else if (ev.char == 't') {
        _tools.cycleStatus();
      } else if (ev.char == '-' || ev.char == '[') {
        _tools.adjustHp(-10);
      } else if (ev.char == '+' || ev.char == ']') {
        _tools.adjustHp(10);
      }
    } else if (_tools.subMode == 1) {
      if (ev.char == 'o') {
        _tools.cycleOddsPreset();
      } else if (ev.char == '-' || ev.char == '[') {
        _tools.adjustRolls(-50);
      } else if (ev.char == '+' || ev.char == ']') {
        _tools.adjustRolls(50);
      }
    } else if (_tools.subMode == 2) {
      if (ev.char == 'p') {
        _activeModal = TuiModalState(
          kind: TuiModalKind.pickBreedStart,
          title: 'Breeding Start Pokémon',
        );
      } else if (ev.char == 't') {
        _activeModal = TuiModalState(
          kind: TuiModalKind.pickBreedTarget,
          title: 'Breeding Target Pokémon',
        );
      }
    }
  }

  void _handleSettingsKey(TuiInputEvent ev) {
    if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedSettingsRow = (_selectedSettingsRow + 1).clamp(0, 5);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedSettingsRow = (_selectedSettingsRow - 1).clamp(0, 5);
    } else if (ev.key == TuiKey.enter ||
        ev.char == ' ' ||
        ev.key == TuiKey.right ||
        ev.key == TuiKey.left) {
      switch (_selectedSettingsRow) {
        case 0:
          cycleStyle();
        case 1:
          config.tuiMouseEnabled = !config.tuiMouseEnabled;
          onMouseModeChanged?.call(config.tuiMouseEnabled);
          _trackWrite(config.saveToDirectory(databaseDirectory));
          _setStatus('Mouse: ${config.tuiMouseEnabled ? 'ON' : 'OFF'}');
        case 2:
          cyclePixelArtMode();
        case 3:
          cycleUiLanguage();
        case 4:
          cyclePokemonLanguage();
        case 5:
          if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
            _trackWrite(_liveSync.apiClient!.triggerSync());
            _setStatus('✓ Sync triggered');
          } else {
            _setStatus('Cloud sync requires running GUI');
          }
      }
    }
  }

  String renderFrameText() {
    _paintFrame();
    return buffer.toPlainText();
  }

  void render({bool forceFullRedraw = false}) {
    _paintFrame();
    final ansi = buffer.flushDiff(
      forceFullRedraw: forceFullRedraw,
      useColor: theme.useColor,
      useTrueColor: theme.useTrueColor,
    );
    if (ansi.isNotEmpty) {
      onAnsiFrame?.call(ansi);
    }
  }

  void _paintFrame() {
    final w = buffer.width;
    final h = buffer.height;
    buffer.clear(bg: theme.bg);
    _hitboxes.clear();

    if (w < 40 || h < 12) {
      const msg = 'Terminal too small (min 40x12)';
      final msgW = TerminalBuffer.textDisplayWidth(msg);
      final mx = ((w - msgW) ~/ 2).clamp(0, (w - 1).clamp(0, w));
      final my = (h ~/ 2).clamp(0, (h - 1).clamp(0, h));
      buffer.drawText(mx, my, msg, fg: theme.gold, bg: theme.bg, bold: true, maxWidth: w);
      return;
    }

    if (_statusExpiresAt != null && DateTime.now().isAfter(_statusExpiresAt!)) {
      _statusMessage = '';
      _statusExpiresAt = null;
    }

    buffer.fillRect(0, 0, w, 2, bg: theme.headerBg);
    final syncLabel = _liveSync.isLiveGuiConnected
        ? CoreI18n.tr(config.uiLanguage, 'mode_live')
        : CoreI18n.tr(config.uiLanguage, 'mode_direct');
    const brand = ' ◈ ${AppIdentity.appName} TUI ';
    buffer.drawText(0, 0, brand, fg: theme.gold, bg: theme.headerBg, bold: true, maxWidth: w);
    final brandW = TerminalBuffer.textDisplayWidth(brand);
    buffer.drawText(
      brandW,
      0,
      '│ $syncLabel │ ${config.uiLanguage.toUpperCase()}/${config.pokemonLanguage.toUpperCase()} · ${config.tuiStyle.id}',
      fg: _liveSync.isLiveGuiConnected ? theme.success : theme.muted,
      bg: theme.headerBg,
      maxWidth: (w - brandW).clamp(0, w),
    );

    final tabs = [
      '[1] ${CoreI18n.tr(config.uiLanguage, 'nav_dex')}',
      '[2] ${CoreI18n.tr(config.uiLanguage, 'nav_home')}',
      '[3] ${CoreI18n.tr(config.uiLanguage, 'nav_shiny')}',
      '[4] ${CoreI18n.tr(config.uiLanguage, 'nav_tools')}',
      '[5] ${CoreI18n.tr(config.uiLanguage, 'nav_settings')}',
    ];
    var tx = 1;
    for (var i = 0; i < tabs.length; i++) {
      final active = i == _activeTab;
      final label = ' ${tabs[i]} ';
      final labelW = TerminalBuffer.textDisplayWidth(label);
      if (tx < w) {
        final tabIndex = i;
        _hitboxes.add(TuiHitbox(tx, 1, labelW, 1, () => _activeTab = tabIndex));
      }
      buffer.drawText(
        tx,
        1,
        label,
        fg: active ? theme.fg : theme.muted,
        bg: active ? theme.accent : theme.headerBg,
        bold: active,
        maxWidth: (w - tx).clamp(0, w),
      );
      tx += labelW + 1;
    }

    final viewCtx = TuiViewContext(
      buffer: buffer,
      theme: theme,
      uiLanguage: config.uiLanguage,
      pokeLanguage: _effPokeLang,
      addHitbox: _hitboxes.add,
    );

    const bodyY = 2;
    final bodyH = (h - 3).clamp(3, h);
    switch (_activeTab) {
      case 0:
        final filtered = _filteredEntriesForActiveDex();
        if (activeDex != null &&
            filtered.isNotEmpty &&
            config.tuiPixelArtMode == TuiPixelArtMode.sprites &&
            w >= 72) {
          final safeIdx = _selectedSlotIndex.clamp(0, filtered.length - 1);
          final entry = filtered[safeIdx];
          SpritePixelDecoder.prefetchSpriteIfNeeded(
            dbDir: databaseDirectory,
            pokemonId: entry.spriteId,
            shiny: entry.isShinyIn(activeDex!),
            forceOffline: forceOffline,
            onReady: () {
              if (!_disposed) render();
            },
          );
        }
        DexView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          dex: activeDex,
          dexCount: _dexes.length,
          allDexEntries: _allEntriesForDex(activeDex),
          filteredEntries: filtered,
          selectedSlotIndex: _selectedSlotIndex,
          isBoxView: _isBoxView,
          dexFilter: _dexFilter,
          searchQuery: _searchQuery,
          pixelArtMode: config.tuiPixelArtMode,
          databaseDirectory: databaseDirectory,
          onSwitchDex: _switchDexByDelta,
          onSetFilter: (mode) {
            _dexFilter = mode;
            _selectedSlotIndex = 0;
          },
          onToggleView: () => _isBoxView = !_isBoxView,
          onClearSearch: () {
            _searchQuery = '';
            _selectedSlotIndex = 0;
          },
          onSelectSlot: (idx) => _selectedSlotIndex = idx,
          onToggleEntry: (entry, {toggleCaught = false, toggleShiny = false}) =>
              _toggleEntryFlag(entry, toggleCaught: toggleCaught, toggleShiny: toggleShiny),
        );
      case 1:
        final nodes = _buildHomeTreeNodes();
        HomeView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          nodes: nodes,
          selectedHomeIndex: _selectedHomeIndex,
          scrollOffset: _homeScrollOffset,
          onUpdateScroll: (nextScroll) => _homeScrollOffset = nextScroll,
          totalEntriesForDex: (d) => _allEntriesForDex(d).length,
          caughtCountForDex: (d) =>
              _allEntriesForDex(d).where((e) => e.isCaughtIn(d)).length,
          onClickNode: (nodeIdx, node) {
            final wasSelected = _selectedHomeIndex == nodeIdx;
            _selectedHomeIndex = nodeIdx;
            if (node.isFolder) {
              _expandedFolders[node.id] = !node.expanded;
              _invalidateDataCache();
            } else if (wasSelected && node.dex != null) {
              _openDexInTab(node.dex!);
            }
          },
          onCreateDex: _openCreateDexModal,
          onCreateFolder: _openCreateFolderModal,
          onRenameSelected: () {
            if (nodes.isNotEmpty) {
              final cur = nodes[_selectedHomeIndex.clamp(0, nodes.length - 1)];
              if (!cur.isFolder && cur.dex != null) {
                _activeModal = TuiModalState(
                  kind: TuiModalKind.renameDex,
                  title: CoreI18n.tr(config.uiLanguage, 'modal_rename_dex'),
                  inputText: cur.dex!.title,
                  targetId: cur.dex!.id,
                );
              }
            }
          },
          onDeleteSelected: () {
            if (nodes.isNotEmpty) {
              final cur = nodes[_selectedHomeIndex.clamp(0, nodes.length - 1)];
              _activeModal = TuiModalState(
                kind: TuiModalKind.confirmDelete,
                title: CoreI18n.tr(config.uiLanguage, 'modal_delete_confirm'),
                targetId: cur.id,
                targetLabel: cur.isFolder ? cur.folder!.title : cur.dex!.title,
                deleteTargetType: cur.isFolder ? 'folder' : 'dex',
              );
            }
          },
        );
      case 2:
        ShinyView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          hunts: _hunts,
          selectedHuntIndex: _selectedHuntIndex,
          activeHunt: activeHunt,
          onSelectHunt: (idx) => _selectedHuntIndex = idx,
          onNewHunt: _openCreateHuntModal,
          onActionChar: (ch) => _handleShinyKey(TuiInputEvent.char(ch)),
        );
      case 3:
        final ball = _tools.currentBall;
        final status = _tools.currentStatus;
        ToolsView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          subMode: _tools.subMode,
          calcPokemon: _tools.resolvePokemon(_catalog, _tools.calcPokemonId),
          ballName: ball.$1,
          ballMultiplier: ball.$2,
          hpPercent: _tools.calcHpPercent,
          statusName: status.$1,
          statusMultiplier: status.$2,
          oddsBase: _tools.currentOddsPreset,
          oddsRolls: _tools.oddsRolls,
          breedStart: _tools.resolvePokemon(_catalog, _tools.breedStartId),
          breedTarget: _tools.resolvePokemon(_catalog, _tools.breedTargetId, fallbackIndex: 1),
          catalog: _catalog,
          selectedGuideIndex: _selectedGuideIndex,
          onSetSubMode: (mode) => _tools.subMode = mode,
          onActionChar: (ch) => _handleToolsKey(TuiInputEvent.char(ch)),
          onSelectGuide: (idx) => _selectedGuideIndex = idx,
        );
      case 4:
        SettingsView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          config: config,
          selectedRow: _selectedSettingsRow,
          isLiveConnected: isLiveConnected,
          onActivateRow: (row) {
            _selectedSettingsRow = row;
            _handleSettingsKey(const TuiInputEvent.key(TuiKey.enter));
          },
        );
    }

    final footerY = (h - 1).clamp(0, h - 1);
    buffer.fillRect(0, footerY, w, 1, bg: theme.headerBg);
    final hint = _isSearching
        ? ' Search: ${_searchQuery}_  (Enter/Esc)'
        : ' [Tab/1-5] Views  [Arrows/hjkl] Move  [?] ${CoreI18n.tr(config.uiLanguage, 'hint_help')}  [q] ${CoreI18n.tr(config.uiLanguage, 'hint_quit')}';

    final toastW = _statusMessage.isNotEmpty
        ? (TerminalBuffer.textDisplayWidth(_statusMessage) + 3).clamp(0, w ~/ 2)
        : 0;
    buffer.drawText(
      0,
      footerY,
      hint,
      fg: theme.muted,
      bg: theme.headerBg,
      maxWidth: (w - toastW).clamp(0, w),
    );
    if (_statusMessage.isNotEmpty && toastW > 4) {
      buffer.drawBadge(
        (w - toastW).clamp(0, w),
        footerY,
        _statusMessage,
        fg: theme.bg,
        bg: theme.success,
        maxWidth: toastW,
      );
    }

    if (_showHelp && w >= 30 && h >= 10) {
      _paintHelpOverlay();
    } else if (_activeModal != null && w >= 32 && h >= 10) {
      final rects = _activeModal!.render(
        buffer,
        theme,
        uiLang: config.uiLanguage,
        pokeLang: _effPokeLang,
        catalog: _catalog,
      );
      for (final (rect, fn) in rects.extraClicks) {
        _hitboxes.add(TuiHitbox(rect.$1, rect.$2, rect.$3, rect.$4, fn));
      }
      _hitboxes.add(
        TuiHitbox(
          rects.cancelRect.$1,
          rects.cancelRect.$2,
          rects.cancelRect.$3,
          rects.cancelRect.$4,
          () => _finishModal(false),
        ),
      );
      _hitboxes.add(
        TuiHitbox(
          rects.confirmRect.$1,
          rects.confirmRect.$2,
          rects.confirmRect.$3,
          rects.confirmRect.$4,
          () => _finishModal(true),
        ),
      );
    }
  }

  void _paintHelpOverlay() {
    final w = buffer.width;
    final h = buffer.height;
    final bw = (w - 8).clamp(24, 68);
    final bh = (h - 6).clamp(8, 15);
    final bx = (w - bw) ~/ 2;
    final by = (h - bh) ~/ 2;
    buffer.fillRect(bx, by, bw, bh, bg: theme.surfaceBg);
    buffer.drawBox(
      bx,
      by,
      bw,
      bh,
      theme: theme,
      title: 'Shortcuts',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    const lines = [
      'Tab / Shift+Tab / 1-5  Switch Views (Dex, Home, Shiny, Tools, Settings)',
      'Arrows / hjkl / PgUp   Navigate Tree, 6x5 Box Grid & Lists',
      'Enter / Space / s / a  Open / Catch / Shiny / Alpha',
      'v / f / / / g / </>    Box<->List / Filter / Search / Jump / Switch Dex',
      'n / f / r / d          Create Dex/Folder/Hunt, Rename, Delete',
      '+ / - / p / s / P / c  Hunt +1/-1 / Log Phase / Step / Pause / Done',
      'm / o / b / t          Tools Mode (Catch/Odds/Breed) & Options',
      'q / Ctrl+C             Quit cleanly (restores terminal)',
    ];
    for (var i = 0; i < lines.length && by + 2 + i < by + bh - 1; i++) {
      buffer.drawText(
        bx + 2,
        by + 2 + i,
        lines[i],
        fg: theme.fg,
        bg: theme.surfaceBg,
        maxWidth: bw - 4,
      );
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await _syncSub?.cancel();
    await flushPendingWrites();
    await _liveSync.dispose();
  }
}
