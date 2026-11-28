import 'dart:async';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:uuid/uuid.dart';
import '../render/input_parser.dart';
import '../render/pixel_art_renderer.dart';
import '../render/sprite_pixel_decoder.dart';
import '../render/terminal_buffer.dart';
import '../render/tui_theme.dart';
import '../sync/tui_live_sync.dart';
import 'tui_modal.dart';

enum DexFilterMode {
  all,
  caught,
  missing,
  shiny;

  DexFilterMode next() =>
      DexFilterMode.values[(index + 1) % DexFilterMode.values.length];
}

class _HomeTreeNode {
  final String id;
  final bool isFolder;
  final DexFolder? folder;
  final UserDex? dex;
  final int depth;
  final String prefix;
  final bool expanded;

  const _HomeTreeNode({
    required this.id,
    required this.isFolder,
    this.folder,
    this.dex,
    required this.depth,
    required this.prefix,
    this.expanded = true,
  });
}

class _RectHitbox {
  final int x;
  final int y;
  final int w;
  final int h;
  final void Function() onClick;

  const _RectHitbox(this.x, this.y, this.w, this.h, this.onClick);

  bool contains(int px, int py) =>
      px >= x && px < x + w && py >= y && py < y + h;
}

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

  final List<_RectHitbox> _hitboxes = [];

  // Catch-rate quick interactive parameters on Tools tab
  int? _calcPokemonId;
  int _calcHpPercent = 25;
  int _calcBallIndex = 2;
  int _calcStatusIndex = 0;

  static const List<(String, double)> _calcBalls = [
    ('Poké Ball', 1.0),
    ('Great Ball', 1.5),
    ('Ultra Ball', 2.0),
    ('Quick Ball', 5.0),
    ('Dusk Ball', 3.0),
    ('Master Ball', 255.0),
  ];

  static const List<(String, double)> _calcStatuses = [
    ('None', 1.0),
    ('Paralyzed', 1.5),
    ('Sleep', 2.5),
    ('Freeze', 2.5),
  ];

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
  DexFilterMode get dexFilter => _dexFilter;
  String get searchQuery => _searchQuery;
  List<UserDex> get dexes => List.unmodifiable(_dexes);
  List<ShinyHunt> get hunts => List.unmodifiable(_hunts);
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
    if (styleOverride != null) {
      config.tuiStyle = styleOverride!;
    }
    if (pixelArtOverride != null) {
      config.tuiPixelArtMode = pixelArtOverride!;
    }
    _rebuildTheme();

    _liveSync = TuiLiveSync(
      databaseDirectory: databaseDirectory,
      forceOffline: forceOffline,
      overrideApiUri: overrideApiUri,
      overrideToken: overrideToken,
    );
    await _liveSync.start();
    _syncSub = _liveSync.changes.listen((_) {
      unawaited(reloadData(redraw: true));
    });

    await reloadData(redraw: false);
  }

  void _rebuildTheme() {
    theme = TuiTheme.forStyle(config.tuiStyle, noColor: noColorOverride);
  }

  Future<void> reloadData({bool redraw = true}) async {
    if (_disposed) return;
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
    } catch (e) {
      _setStatus('Sync error: $e');
    }
    if (redraw) render();
  }

  static Map<String, List<String>> _parseStructure(dynamic raw) {
    final result = <String, List<String>>{'root': []};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final key = entry.key.toString();
        final val = entry.value;
        if (val is List) {
          result[key] = val.map((e) => e.toString()).toList();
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

  Future<void> createQuickDex(String title, {String region = 'kanto_regional'}) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.createDex({'title': title, 'region': region});
    } else {
      final dex = UserDex(
        id: const Uuid().v4(),
        title: title,
        region: region,
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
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

  List<Pokemon> _baseEntriesForDex(UserDex? dex) {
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

  List<_HomeTreeNode> _buildHomeTreeNodes() {
    final folderById = {for (final f in _folders) f.id: f};
    final dexById = {for (final d in _dexes) d.id: d};
    final visited = <String>{};
    final nodes = <_HomeTreeNode>[];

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
            _HomeTreeNode(
              id: folder.id,
              isFolder: true,
              folder: folder,
              depth: depth,
              prefix: '$ancestorPrefix$connector',
              expanded: expanded,
            ),
          );
          if (expanded) {
            walk(folder.id, depth + 1, nextAncestor);
          }
          continue;
        }

        final dex = dexById[childId];
        if (dex != null) {
          nodes.add(
            _HomeTreeNode(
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
          _HomeTreeNode(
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
          _HomeTreeNode(
            id: d.id,
            isFolder: false,
            dex: d,
            depth: 0,
            prefix: '',
          ),
        );
      }
    }

    return nodes;
  }

  List<Pokemon> _filteredEntriesForActiveDex() {
    final dex = activeDex;
    var base = _baseEntriesForDex(dex);

    if (dex != null) {
      base = switch (_dexFilter) {
        DexFilterMode.all => base,
        DexFilterMode.caught =>
          base.where((p) => dex.caughtIds.contains('${p.id}')).toList(),
        DexFilterMode.missing =>
          base.where((p) => !dex.caughtIds.contains('${p.id}')).toList(),
        DexFilterMode.shiny =>
          base.where((p) => dex.shinyIds.contains('${p.id}')).toList(),
      };
    }

    if (_searchQuery.trim().isEmpty) return base;
    final q = _searchQuery.trim().toLowerCase();
    return base
        .where(
          (p) =>
              '${p.id}' == q ||
              p.names.values.any((n) => n.toLowerCase().contains(q)),
        )
        .toList();
  }

  void resize(int width, int height) {
    buffer.resize(width, height);
    render(forceFullRedraw: true);
  }

  void cycleStyle() {
    const all = TuiStyle.values;
    final nextIdx = (all.indexOf(config.tuiStyle) + 1) % all.length;
    config.tuiStyle = all[nextIdx];
    _rebuildTheme();
    _trackWrite(config.saveToDirectory(databaseDirectory));
    _setStatus('Theme: ${config.tuiStyle.id}');
  }

  void cyclePixelArtMode() {
    const all = TuiPixelArtMode.values;
    final nextIdx = (all.indexOf(config.tuiPixelArtMode) + 1) % all.length;
    config.tuiPixelArtMode = all[nextIdx];
    _trackWrite(config.saveToDirectory(databaseDirectory));
    _setStatus('Pixel-Art: ${config.tuiPixelArtMode.id}');
  }

  void cycleUiLanguage() {
    const langs = CoreI18n.supportedAppLanguages;
    final idx = langs.indexOf(config.uiLanguage);
    config.uiLanguage = langs[(idx + 1) % langs.length];
    _trackWrite(config.saveToDirectory(databaseDirectory));
  }

  void cyclePokemonLanguage() {
    final options = ['auto', ...CoreI18n.pokemonFranchiseLanguages];
    final idx = options.indexOf(config.pokemonLanguage);
    config.pokemonLanguage = options[(idx + 1) % options.length];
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
      if (action != null) {
        _finishModal(action.confirmed);
      }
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
      if (ev.key == TuiKey.escape || ev.key == TuiKey.enter) {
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

    // Reverse iteration ensures top-most overlay/modal hitboxes match first.
    for (var i = _hitboxes.length - 1; i >= 0; i--) {
      final hit = _hitboxes[i];
      if (hit.contains(ev.x, ev.y)) {
        hit.onClick();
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
        _trackWrite(createQuickDex(title, region: region));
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
      case TuiModalKind.pickCalcPokemon:
        final matches = modal.filterCatalog(_catalog, _effPokeLang);
        if (matches.isNotEmpty) {
          final chosen = matches[modal.selectedOptionIndex.clamp(0, matches.length - 1)];
          _calcPokemonId = chosen.id;
          _setStatus('Calculator: #${chosen.id} ${chosen.getName(_effPokeLang)}');
        }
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

  Future<void> _completeHunt(ShinyHunt hunt) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.updateShinyHunt(hunt.id, {'status': 'completed'});
    } else {
      hunt.status = 'completed';
      hunt.completedAt = DateTime.now().toUtc();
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
      _togglePokemonFlag(
        entries[_selectedSlotIndex.clamp(0, maxIdx)],
        toggleCaught: ev.char == ' ',
        toggleShiny: ev.char == 's',
        toggleAlpha: ev.char == 'a',
      );
    }
  }

  void _togglePokemonFlag(
    Pokemon poke, {
    bool toggleCaught = false,
    bool toggleShiny = false,
    bool toggleAlpha = false,
  }) {
    final dex = activeDex;
    if (dex == null) return;
    final uid = '${poke.id}';
    final nextCaught = toggleCaught ? !dex.caughtIds.contains(uid) : null;
    final nextShiny = toggleShiny ? !dex.shinyIds.contains(uid) : null;
    final nextAlpha = toggleAlpha ? !dex.alphaIds.contains(uid) : null;

    if (nextCaught == true && !dex.caughtIds.contains(uid)) {
      dex.caughtIds.add(uid);
    } else if (nextCaught == false) {
      dex.caughtIds.remove(uid);
    }
    if (nextShiny == true && !dex.shinyIds.contains(uid)) {
      dex.shinyIds.add(uid);
    } else if (nextShiny == false) {
      dex.shinyIds.remove(uid);
    }
    if (nextAlpha == true && !dex.alphaIds.contains(uid)) {
      dex.alphaIds.add(uid);
    } else if (nextAlpha == false) {
      dex.alphaIds.remove(uid);
    }

    _trackWrite(
      _persistPokemonMark(dex.id, poke.id, uid, nextCaught, nextShiny, nextAlpha),
    );
    _setStatus('✓ #${poke.id.toString().padLeft(4, '0')} ${poke.getName(_effPokeLang)}');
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
      } else if (ev.key == TuiKey.right || ev.char == 'l') {
        _expandedFolders[current.id] = true;
      } else if (ev.key == TuiKey.enter || ev.char == ' ') {
        _expandedFolders[current.id] = !current.expanded;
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
      _trackWrite(_recordPhase(hunt));
    } else if (ev.char == 'c') {
      _trackWrite(_completeHunt(hunt));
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

  Future<void> _recordPhase(ShinyHunt hunt) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.addShinyPhase(
        huntId: hunt.id,
        caughtPokemonName: 'Phase Shiny',
      );
    } else {
      hunt.phaseHistory.add(
        ShinyPhaseEntry(
          phaseNumber: hunt.phase,
          encounters: hunt.currentEncounters,
          caughtPokemonName: 'Phase Shiny',
          completedAt: DateTime.now().toUtc(),
        ),
      );
      hunt.priorPhaseEncounters += hunt.currentEncounters;
      hunt.currentEncounters = 0;
      hunt.phase += 1;
      hunt.updatedAt = DateTime.now().toUtc();
      await _liveSync.dbService.shinyHuntDao.saveShinyHunt(hunt);
    }
    _setStatus('★ Phase ${hunt.phase} logged');
    await reloadData(redraw: true);
  }

  void _handleToolsKey(TuiInputEvent ev) {
    final guides = CoreCalculators.shinyGuides;
    if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedGuideIndex = (_selectedGuideIndex + 1).clamp(0, guides.length - 1);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedGuideIndex = (_selectedGuideIndex - 1).clamp(0, guides.length - 1);
    } else if (ev.char == 'p') {
      _activeModal = TuiModalState(
        kind: TuiModalKind.pickCalcPokemon,
        title: CoreI18n.tr(config.uiLanguage, 'modal_pick_pokemon'),
      );
    } else if (ev.char == 'b') {
      _calcBallIndex = (_calcBallIndex + 1) % _calcBalls.length;
    } else if (ev.char == 't') {
      _calcStatusIndex = (_calcStatusIndex + 1) % _calcStatuses.length;
    } else if (ev.char == '-' || ev.char == '[') {
      _calcHpPercent = (_calcHpPercent - 10).clamp(1, 100);
    } else if (ev.char == '+' || ev.char == ']') {
      _calcHpPercent = (_calcHpPercent + 10).clamp(1, 100);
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

    if (_statusExpiresAt != null && DateTime.now().isAfter(_statusExpiresAt!)) {
      _statusMessage = '';
      _statusExpiresAt = null;
    }

    // Header bar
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
        _hitboxes.add(_RectHitbox(tx, 1, labelW, 1, () => _activeTab = tabIndex));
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

    const bodyY = 2;
    final bodyH = (h - 3).clamp(3, h);
    switch (_activeTab) {
      case 0:
        _paintDexTab(bodyY, bodyH);
      case 1:
        _paintHomeTab(bodyY, bodyH);
      case 2:
        _paintShinyTab(bodyY, bodyH);
      case 3:
        _paintToolsTab(bodyY, bodyH);
      case 4:
        _paintSettingsTab(bodyY, bodyH);
    }

    // Footer status bar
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
      _hitboxes.add(
        _RectHitbox(
          rects.cancelRect.$1,
          rects.cancelRect.$2,
          rects.cancelRect.$3,
          rects.cancelRect.$4,
          () => _finishModal(false),
        ),
      );
      _hitboxes.add(
        _RectHitbox(
          rects.confirmRect.$1,
          rects.confirmRect.$2,
          rects.confirmRect.$3,
          rects.confirmRect.$4,
          () => _finishModal(true),
        ),
      );
    }
  }

  void _paintDexTab(int y, int h) {
    final w = buffer.width;
    final dex = activeDex;
    if (dex == null) {
      buffer.fillRect(0, y, w, h, bg: theme.surfaceBg);
      buffer.drawBox(0, y, w, h, theme: theme, title: 'Pokédex', bg: theme.surfaceBg);
      buffer.drawText(
        2,
        y + 2,
        CoreI18n.tr(config.uiLanguage, 'no_dexes'),
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: w - 4,
      );
      return;
    }

    final splitDetail = w >= 72;
    final leftW = splitDetail ? (w * 2 ~/ 3) : w;
    final baseEntries = _baseEntriesForDex(dex);
    final entries = _filteredEntriesForActiveDex();
    final safeIdx = entries.isEmpty ? 0 : _selectedSlotIndex.clamp(0, entries.length - 1);

    final totalBoxes = entries.isEmpty ? 1 : ((entries.length - 1) ~/ 30) + 1;
    final currentBox = entries.isEmpty ? 1 : (safeIdx ~/ 30) + 1;
    final modeStr = _isBoxView ? 'Box $currentBox/$totalBoxes' : 'List';

    buffer.fillRect(0, y, leftW, h, bg: theme.surfaceBg);
    buffer.drawBox(
      0,
      y,
      leftW,
      h,
      theme: theme,
      title: '${dex.title} · $modeStr',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    // Filter chips row (y + 1)
    if (h >= 5) {
      var fx = 2;
      final filters = [
        (DexFilterMode.all, CoreI18n.tr(config.uiLanguage, 'filter_all')),
        (DexFilterMode.caught, CoreI18n.tr(config.uiLanguage, 'filter_caught')),
        (DexFilterMode.missing, CoreI18n.tr(config.uiLanguage, 'filter_missing')),
        (DexFilterMode.shiny, '★ ${CoreI18n.tr(config.uiLanguage, 'filter_shiny')}'),
      ];
      for (final (mode, label) in filters) {
        final active = mode == _dexFilter;
        final chipW = TerminalBuffer.textDisplayWidth(label) + 2;
        if (fx + chipW < leftW - 2) {
          _hitboxes.add(
            _RectHitbox(fx, y + 1, chipW, 1, () {
              _dexFilter = mode;
              _selectedSlotIndex = 0;
            }),
          );
          buffer.drawBadge(
            fx,
            y + 1,
            label,
            fg: active ? theme.fg : theme.muted,
            bg: active ? theme.selectionBg : theme.surfaceAltBg,
            bold: active,
            maxWidth: leftW - 2 - fx,
          );
          fx += chipW + 1;
        }
      }

      final viewLabel = _isBoxView ? '[v] List' : '[v] Box';
      final viewW = TerminalBuffer.textDisplayWidth(viewLabel) + 2;
      final vx = (leftW - 2 - viewW).clamp(fx + 1, leftW);
      if (vx + viewW <= leftW - 1) {
        _hitboxes.add(_RectHitbox(vx, y + 1, viewW, 1, () => _isBoxView = !_isBoxView));
        buffer.drawBadge(vx, y + 1, viewLabel, fg: theme.fg, bg: theme.surfaceAltBg);
      }
    }

    // Progress bar row (y + 2)
    final totalCount = baseEntries.isNotEmpty ? baseEntries.length : _catalog.length;
    final ratio = totalCount > 0 ? dex.caughtIds.length / totalCount : 0.0;
    if (h >= 6) {
      final barW = ((leftW - 26).clamp(8, 24));
      buffer.drawProgressBar(
        2,
        y + 2,
        barW,
        ratio,
        fillFg: theme.success,
        emptyFg: theme.border,
        bg: theme.surfaceBg,
      );
      final pct = (ratio * 100).round();
      buffer.drawText(
        2 + barW + 1,
        y + 2,
        '$pct% (${dex.caughtIds.length}/$totalCount) ★${dex.shinyIds.length}',
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: (leftW - 4 - barW).clamp(0, leftW),
      );
    }

    final contentY = y + (h >= 6 ? 3 : 1);
    final contentH = (y + h - 1 - contentY).clamp(1, h);

    if (entries.isEmpty) {
      buffer.drawText(
        2,
        contentY + 1,
        'No entries match filter.',
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: leftW - 4,
      );
    } else if (_isBoxView) {
      final boxIdx = safeIdx ~/ 30;
      final start = boxIdx * 30;
      final cellW = ((leftW - 4) ~/ 6).clamp(5, 18);
      final cellH = contentH >= 11 ? 2 : 1;

      for (var slot = 0; slot < 30; slot++) {
        final idx = start + slot;
        final row = slot ~/ 6;
        final col = slot % 6;
        final drawY = contentY + row * cellH;
        if (drawY >= y + h - 1) break;
        if (idx >= entries.length) break;

        final p = entries[idx];
        final uid = '${p.id}';
        final caught = dex.caughtIds.contains(uid);
        final shiny = dex.shinyIds.contains(uid);
        final selected = idx == safeIdx;
        final mark = shiny ? '★' : (caught ? '✓' : '·');
        final drawX = 2 + col * cellW;
        final innerCellW = (cellW - 1).clamp(4, 17);
        final cellBg = selected ? theme.selectionBg : theme.surfaceAltBg;
        final cellFg = shiny ? theme.gold : (caught ? theme.success : theme.muted);

        _hitboxes.add(
          _RectHitbox(drawX, drawY, innerCellW, cellH, () {
            if (_selectedSlotIndex == idx) {
              _togglePokemonFlag(p, toggleCaught: true);
            } else {
              _selectedSlotIndex = idx;
            }
          }),
        );

        if (cellH == 2 && drawY + 1 < y + h - 1) {
          final idStr = '#${p.id.toString().padLeft(3, '0')}';
          final padLen = (innerCellW - idStr.length - 1).clamp(0, innerCellW);
          final topLine = '$idStr${' ' * padLen}$mark';
          buffer.fillRect(drawX, drawY, innerCellW, 2, bg: cellBg);
          buffer.drawText(
            drawX,
            drawY,
            topLine,
            fg: selected ? theme.fg : cellFg,
            bg: cellBg,
            bold: selected,
            maxWidth: innerCellW,
          );
          buffer.drawText(
            drawX,
            drawY + 1,
            p.getName(_effPokeLang),
            fg: selected ? theme.fg : cellFg,
            bg: cellBg,
            bold: selected,
            maxWidth: innerCellW,
          );
        } else {
          final label = '#${p.id}$mark';
          buffer.drawText(
            drawX,
            drawY,
            label.padRight(innerCellW),
            fg: cellFg,
            bg: cellBg,
            bold: selected,
            maxWidth: innerCellW,
          );
        }
      }
    } else {
      final visibleRows = contentH;
      final start = (safeIdx - visibleRows ~/ 2).clamp(
        0,
        (entries.length - visibleRows).clamp(0, entries.length),
      );
      for (var i = 0; i < visibleRows && start + i < entries.length; i++) {
        final idx = start + i;
        final p = entries[idx];
        final uid = '${p.id}';
        final caught = dex.caughtIds.contains(uid);
        final shiny = dex.shinyIds.contains(uid);
        final selected = idx == safeIdx;
        final mark = '${caught ? '[✓]' : '[ ]'} ${shiny ? '★' : ' '}';
        final line = '$mark #${p.id.toString().padLeft(4, '0')} ${p.getName(_effPokeLang)}';
        final rowY = contentY + i;
        final rowBg = selected ? theme.selectionBg : theme.surfaceBg;

        _hitboxes.add(
          _RectHitbox(2, rowY, leftW - 4, 1, () {
            if (_selectedSlotIndex == idx) {
              _togglePokemonFlag(p, toggleCaught: true);
            } else {
              _selectedSlotIndex = idx;
            }
          }),
        );

        buffer.fillRect(2, rowY, (leftW - 4).clamp(0, leftW), 1, bg: rowBg);
        buffer.drawText(
          2,
          rowY,
          line,
          fg: selected ? theme.fg : (shiny ? theme.gold : (caught ? theme.success : theme.muted)),
          bg: rowBg,
          bold: selected,
          maxWidth: (leftW - 18).clamp(8, leftW - 4),
        );

        final types = p.forms.firstOrNull?.types ?? const <String>[];
        if (types.isNotEmpty && leftW >= 42) {
          final t = types.first;
          final badgeW = t.length + 2;
          buffer.drawBadge(
            leftW - 2 - badgeW,
            rowY,
            t.toUpperCase(),
            fg: theme.typeFgColor(t),
            bg: theme.typeColor(t),
          );
        }
      }
    }

    if (splitDetail && entries.isNotEmpty) {
      final rightW = w - leftW;
      final poke = entries[safeIdx];
      final uid = '${poke.id}';
      final caught = dex.caughtIds.contains(uid);
      final shiny = dex.shinyIds.contains(uid);
      final alpha = dex.alphaIds.contains(uid);
      final types = poke.forms.firstOrNull?.types ?? const <String>[];

      buffer.fillRect(leftW, y, rightW, h, bg: theme.surfaceBg);
      buffer.drawBox(
        leftW,
        y,
        rightW,
        h,
        theme: theme,
        title: '#${poke.id} ${poke.getName(_effPokeLang)}',
        bg: theme.surfaceBg,
      );
      var dy = y + 2;

      if (config.tuiPixelArtMode == TuiPixelArtMode.sprites) {
        SpritePixelDecoder.prefetchSpriteIfNeeded(
          dbDir: databaseDirectory,
          pokemonId: poke.id,
          shiny: shiny,
          forceOffline: forceOffline,
          onReady: () {
            if (!_disposed) render();
          },
        );
      }

      final artGrid = PixelArtRenderer.renderColoredArt(
        pokemonId: poke.id,
        types: types,
        shiny: shiny,
        theme: theme,
        mode: config.tuiPixelArtMode,
        databaseDirectory: databaseDirectory,
        width: (rightW - 6).clamp(8, 16),
        height: 5,
      );

      for (final row in artGrid) {
        if (dy >= y + h - 6) break;
        for (var col = 0; col < row.length && col < rightW - 4; col++) {
          final cell = row[col];
          buffer.setCell(
            leftW + 2 + col,
            dy,
            cell.glyph,
            fg: cell.fg ?? theme.fg,
            bg: cell.bg ?? theme.surfaceBg,
          );
        }
        dy++;
      }
      if (artGrid.isNotEmpty) dy++;

      // Colored Type Pills
      if (dy < y + h - 3) {
        var bx = leftW + 2;
        if (types.isEmpty) {
          buffer.drawText(bx, dy, 'Types: —', fg: theme.muted, bg: theme.surfaceBg);
        } else {
          for (final t in types) {
            final bw = buffer.drawBadge(
              bx,
              dy,
              t.toUpperCase(),
              fg: theme.typeFgColor(t),
              bg: theme.typeColor(t),
              maxWidth: (leftW + rightW - 2 - bx).clamp(0, rightW),
            );
            bx += bw + 1;
          }
        }
        dy += 2;
      }

      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy++,
          '${CoreI18n.tr(config.uiLanguage, 'status_caught')}: ${caught ? '✓' : '—'} | ★: ${shiny ? 'Yes' : 'No'} | α: ${alpha ? 'Yes' : 'No'}',
          fg: caught ? theme.success : theme.muted,
          bg: theme.surfaceBg,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy++,
          'Catch Rate: ${poke.captureRate} / 255',
          fg: theme.fg,
          bg: theme.surfaceBg,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy,
          'Eggs: ${poke.eggGroups.isEmpty ? '—' : poke.eggGroups.join(', ')}',
          fg: theme.muted,
          bg: theme.surfaceBg,
          maxWidth: rightW - 4,
        );
      }

      // Clickable Action Buttons at bottom of detail panel
      if (h >= 12) {
        final btnY = y + h - 2;
        var ax = leftW + 2;
        final cLabel = '[Space] ${CoreI18n.tr(config.uiLanguage, 'hint_mark')}';
        final cW = TerminalBuffer.textDisplayWidth(cLabel) + 2;
        if (ax + cW < leftW + rightW - 1) {
          _hitboxes.add(
            _RectHitbox(ax, btnY, cW, 1, () => _togglePokemonFlag(poke, toggleCaught: true)),
          );
          buffer.drawBadge(
            ax,
            btnY,
            cLabel,
            fg: caught ? theme.bg : theme.fg,
            bg: caught ? theme.success : theme.surfaceAltBg,
          );
          ax += cW + 1;
        }
        const sLabel = '[s] ★';
        final sW = TerminalBuffer.textDisplayWidth(sLabel) + 2;
        if (ax + sW < leftW + rightW - 1) {
          _hitboxes.add(
            _RectHitbox(ax, btnY, sW, 1, () => _togglePokemonFlag(poke, toggleShiny: true)),
          );
          buffer.drawBadge(
            ax,
            btnY,
            sLabel,
            fg: shiny ? theme.bg : theme.gold,
            bg: shiny ? theme.gold : theme.surfaceAltBg,
          );
        }
      }
    }
  }

  void _paintHomeTab(int y, int h) {
    final w = buffer.width;
    buffer.fillRect(0, y, w, h, bg: theme.surfaceBg);
    buffer.drawBox(
      0,
      y,
      w,
      h,
      theme: theme,
      title: 'Folders & Pokédexes (Tree View)',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    final nodes = _buildHomeTreeNodes();
    if (nodes.isEmpty) {
      buffer.drawText(
        2,
        y + 2,
        CoreI18n.tr(config.uiLanguage, 'no_dexes'),
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: w - 4,
      );
    } else {
      _selectedHomeIndex = _selectedHomeIndex.clamp(0, nodes.length - 1);
      final visibleRows = (h - 4).clamp(1, h);
      if (_selectedHomeIndex < _homeScrollOffset) {
        _homeScrollOffset = _selectedHomeIndex;
      } else if (_selectedHomeIndex >= _homeScrollOffset + visibleRows) {
        _homeScrollOffset = _selectedHomeIndex - visibleRows + 1;
      }
      _homeScrollOffset = _homeScrollOffset.clamp(
        0,
        (nodes.length - visibleRows).clamp(0, nodes.length),
      );

      final labelColWidth = (w - 38).clamp(16, 44);

      for (var i = 0; i < visibleRows && _homeScrollOffset + i < nodes.length; i++) {
        final nodeIdx = _homeScrollOffset + i;
        final node = nodes[nodeIdx];
        final sel = nodeIdx == _selectedHomeIndex;
        final rowY = y + 1 + i;
        final rowBg = sel ? theme.selectionBg : theme.surfaceBg;

        _hitboxes.add(
          _RectHitbox(2, rowY, (w - 4).clamp(1, w), 1, () {
            final wasSelected = _selectedHomeIndex == nodeIdx;
            _selectedHomeIndex = nodeIdx;
            if (node.isFolder) {
              _expandedFolders[node.id] = !node.expanded;
            } else if (wasSelected && node.dex != null) {
              _openDexInTab(node.dex!);
            }
          }),
        );

        buffer.fillRect(2, rowY, (w - 4).clamp(1, w), 1, bg: rowBg);
        if (node.isFolder) {
          final icon = node.expanded ? '▾ [+]' : '▸ [+]';
          final line = '${sel ? '▸' : ' '} ${node.prefix}$icon ${node.folder!.title}';
          buffer.drawText(
            2,
            rowY,
            line,
            fg: theme.gold,
            bg: rowBg,
            bold: true,
            maxWidth: w - 4,
          );
        } else {
          final d = node.dex!;
          final dexBadge = d.isShinyDex ? '★' : '•';
          final rawTitle = '${node.prefix}$dexBadge ${d.title}';
          final clippedTitle = rawTitle.length > labelColWidth
              ? '${rawTitle.substring(0, labelColWidth - 1)}…'
              : rawTitle.padRight(labelColWidth);
          final regionEntries = _baseEntriesForDex(d);
          final total = regionEntries.isNotEmpty ? regionEntries.length : _catalog.length;
          final pct = total == 0 ? 0 : ((d.caughtIds.length / total) * 100).round().clamp(0, 100);
          final filled = (pct ~/ 10).clamp(0, 10);
          final bar = '${'█' * filled}${'░' * (10 - filled)}';
          final line = '${sel ? '▸' : ' '} $clippedTitle [$bar] ${d.caughtIds.length.toString().padLeft(4)}/$total ($pct%)';
          buffer.drawText(
            2,
            rowY,
            line,
            fg: sel ? theme.fg : (d.isShinyDex ? theme.gold : theme.muted),
            bg: rowBg,
            bold: sel,
            maxWidth: w - 4,
          );
        }
      }
    }

    // Bottom Action Bar
    if (h >= 5) {
      final btnY = y + h - 2;
      var bx = 2;
      final actions = [
        ('[n] +Dex', _openCreateDexModal, theme.success),
        ('[f] +Folder', _openCreateFolderModal, theme.accent),
        (
          '[r] Rename',
          () {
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
          theme.gold,
        ),
        (
          '[d] Delete',
          () {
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
          theme.danger,
        ),
      ];
      for (final (label, fn, color) in actions) {
        final bw = TerminalBuffer.textDisplayWidth(label) + 2;
        if (bx + bw >= w - 1) break;
        _hitboxes.add(_RectHitbox(bx, btnY, bw, 1, fn));
        buffer.drawBadge(bx, btnY, label, fg: color, bg: theme.surfaceAltBg);
        bx += bw + 1;
      }
    }
  }

  void _paintShinyTab(int y, int h) {
    final w = buffer.width;
    final split = w >= 68;
    final sideW = split ? (w ~/ 3).clamp(22, 34) : 0;
    final mainX = split ? sideW : 0;
    final mainW = w - mainX;

    if (split) {
      buffer.fillRect(0, y, sideW, h, bg: theme.surfaceBg);
      buffer.drawBox(
        0,
        y,
        sideW,
        h,
        theme: theme,
        title: 'Hunts (${_hunts.length})',
        bg: theme.surfaceBg,
      );
      for (var i = 0; i < _hunts.length && y + 1 + i < y + h - 2; i++) {
        final item = _hunts[i];
        final sel = i == _selectedHuntIndex;
        final rowY = y + 1 + i;
        final bg = sel ? theme.selectionBg : theme.surfaceBg;
        _hitboxes.add(_RectHitbox(1, rowY, sideW - 2, 1, () => _selectedHuntIndex = i));
        buffer.fillRect(1, rowY, sideW - 2, 1, bg: bg);
        final statusDot = item.isCompleted ? '✓' : '●';
        final text = '${sel ? '▸' : ' '} $statusDot ${item.title} (${item.currentEncounters})';
        buffer.drawText(
          2,
          rowY,
          text,
          fg: sel ? theme.fg : (item.isCompleted ? theme.success : theme.muted),
          bg: bg,
          bold: sel,
          maxWidth: sideW - 4,
        );
      }
      if (h >= 5) {
        const newLabel = '[n] New Hunt';
        final nw = TerminalBuffer.textDisplayWidth(newLabel) + 2;
        _hitboxes.add(_RectHitbox(2, y + h - 2, nw, 1, _openCreateHuntModal));
        buffer.drawBadge(2, y + h - 2, newLabel, fg: theme.bg, bg: theme.success);
      }
    }

    final hunt = activeHunt;
    buffer.fillRect(mainX, y, mainW, h, bg: theme.surfaceBg);
    buffer.drawBox(
      mainX,
      y,
      mainW,
      h,
      theme: theme,
      title: 'Shiny Hunt Counter',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );
    if (hunt == null) {
      buffer.drawText(
        mainX + 2,
        y + 2,
        CoreI18n.tr(config.uiLanguage, 'no_hunts'),
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: mainW - 4,
      );
      return;
    }

    buffer.drawText(
      mainX + 2,
      y + 1,
      '${hunt.title} — ${hunt.pokemonName} (#${hunt.pokemonId}) | ${hunt.game} | ${hunt.method}',
      fg: theme.accent,
      bg: theme.surfaceBg,
      bold: true,
      maxWidth: mainW - 4,
    );

    final big = PixelArtRenderer.renderBigNumber(hunt.currentEncounters);
    for (var i = 0; i < big.length && y + 3 + i < y + h - 3; i++) {
      buffer.drawText(
        mainX + 4,
        y + 3 + i,
        big[i],
        fg: theme.gold,
        bg: theme.surfaceBg,
        bold: true,
        maxWidth: mainW - 6,
      );
    }

    final prob = CoreCalculators.shinyProbability(hunt.baseOdds, hunt.currentPhaseRolls);
    final pct = (prob * 100.0).toStringAsFixed(2);
    if (y + 7 < y + h - 2) {
      buffer.drawText(
        mainX + 2,
        y + 7,
        'Phase: ${hunt.phase} | Odds: 1:${hunt.baseOdds.round()} | Chance: $pct% | Total: ${hunt.totalEncounters}',
        fg: theme.success,
        bg: theme.surfaceBg,
        maxWidth: mainW - 4,
      );
    }
    if (y + 8 < y + h - 2 && mainW >= 32) {
      buffer.drawProgressBar(
        mainX + 2,
        y + 8,
        (mainW - 6).clamp(10, 36),
        prob,
        fillFg: theme.gold,
        emptyFg: theme.border,
        bg: theme.surfaceBg,
      );
    }
    if (y + 10 < y + h - 2 && hunt.phaseHistory.isNotEmpty) {
      final last = hunt.phaseHistory.last;
      buffer.drawText(
        mainX + 2,
        y + 10,
        'Last Phase: P${last.phaseNumber} ★ ${last.caughtPokemonName ?? 'Shiny'} (${last.encounters} enc.)',
        fg: theme.gold,
        bg: theme.surfaceBg,
        maxWidth: mainW - 4,
      );
    }

    if (h >= 6) {
      final btnY = y + h - 2;
      var bx = mainX + 2;
      final actions = [
        ('[+] +${hunt.incrementStep}', () => _handleShinyKey(const TuiInputEvent.char('+')), theme.success),
        ('[-] -${hunt.incrementStep}', () => _handleShinyKey(const TuiInputEvent.char('-')), theme.fg),
        ('[p] Phase', () => _handleShinyKey(const TuiInputEvent.char('p')), theme.gold),
        ('[c] Complete', () => _handleShinyKey(const TuiInputEvent.char('c')), theme.accent),
        ('[d] Delete', () => _handleShinyKey(const TuiInputEvent.char('d')), theme.danger),
      ];
      for (final (label, fn, color) in actions) {
        final bw = TerminalBuffer.textDisplayWidth(label) + 2;
        if (bx + bw >= mainX + mainW - 1) break;
        _hitboxes.add(_RectHitbox(bx, btnY, bw, 1, fn));
        buffer.drawBadge(bx, btnY, label, fg: color, bg: theme.surfaceAltBg);
        bx += bw + 1;
      }
    }
  }

  void _paintToolsTab(int y, int h) {
    final w = buffer.width;
    final split = w >= 74;
    final leftW = split ? (w ~/ 2) : w;
    final samplePoke = _catalog.where((p) => p.id == _calcPokemonId).firstOrNull ??
        _catalog.firstOrNull ??
        Pokemon(
          id: 25,
          nameDe: 'Pikachu',
          nameEn: 'Pikachu',
          hasGenderDifferences: true,
          genderRate: 4,
          captureRate: 190,
          evolutionChainId: 10,
          eggGroups: const ['field'],
          weight: 6.0,
          speed: 90,
          forms: const [],
        );
    final ball = _calcBalls[_calcBallIndex];
    final status = _calcStatuses[_calcStatusIndex];
    final chance = CoreCalculators.estimateCatchChancePercent(
      pokemon: samplePoke,
      ballMultiplier: ball.$2,
      hpPercent: _calcHpPercent.toDouble(),
      statusMultiplier: status.$2,
    );

    buffer.fillRect(0, y, leftW, h, bg: theme.surfaceBg);
    buffer.drawBox(
      0,
      y,
      leftW,
      h,
      theme: theme,
      title: 'Tools & Guides — Catch Calculator',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    final lines = [
      'Pokémon: #${samplePoke.id} ${samplePoke.getName(_effPokeLang)} (Rate: ${samplePoke.captureRate})',
      'Ball: ${ball.$1} (${ball.$2}x)  |  Status: ${status.$1} (${status.$2}x)',
      'HP: $_calcHpPercent%  =>  Catch Chance: ${chance.toStringAsFixed(2)}%',
    ];
    for (var i = 0; i < lines.length && y + 2 + i < y + h - 2; i++) {
      buffer.drawText(
        2,
        y + 2 + i,
        lines[i],
        fg: i == 2 ? theme.success : theme.gold,
        bg: theme.surfaceBg,
        bold: i == 2,
        maxWidth: leftW - 4,
      );
    }
    if (h >= 9) {
      buffer.drawProgressBar(
        2,
        y + 5,
        (leftW - 6).clamp(8, 28),
        chance / 100.0,
        fillFg: theme.success,
        emptyFg: theme.border,
        bg: theme.surfaceBg,
      );
    }

    if (h >= 10) {
      var bx = 2;
      final btnY = y + 7;
      final btns = [
        ('[p] Pokémon', () => _handleToolsKey(const TuiInputEvent.char('p'))),
        ('[b] Ball', () => _handleToolsKey(const TuiInputEvent.char('b'))),
        ('[t] Status', () => _handleToolsKey(const TuiInputEvent.char('t'))),
        ('[-]', () => _handleToolsKey(const TuiInputEvent.char('-'))),
        ('[+]', () => _handleToolsKey(const TuiInputEvent.char('+'))),
      ];
      for (final (label, fn) in btns) {
        final bw = TerminalBuffer.textDisplayWidth(label) + 2;
        if (bx + bw >= leftW - 1) break;
        _hitboxes.add(_RectHitbox(bx, btnY, bw, 1, fn));
        buffer.drawBadge(bx, btnY, label, fg: theme.fg, bg: theme.surfaceAltBg);
        bx += bw + 1;
      }
    }

    final guides = CoreCalculators.shinyGuides;
    final gx = split ? leftW : 0;
    final gw = split ? (w - leftW) : w;
    final gy = split ? y : (y + 9);
    final gh = split ? h : (h - 9).clamp(3, h);

    if (split) {
      buffer.fillRect(gx, gy, gw, gh, bg: theme.surfaceBg);
      buffer.drawBox(gx, gy, gw, gh, theme: theme, title: 'Shiny Hunting Guides', bg: theme.surfaceBg);
    }

    for (var i = 0; i < guides.length && gy + 1 + i < gy + gh - 3; i++) {
      final g = guides[i];
      final sel = i == _selectedGuideIndex;
      final rowY = gy + 1 + i;
      final rowBg = sel ? theme.selectionBg : theme.surfaceBg;
      _hitboxes.add(_RectHitbox(gx + 1, rowY, gw - 2, 1, () => _selectedGuideIndex = i));
      buffer.fillRect(gx + 1, rowY, (gw - 2).clamp(1, gw), 1, bg: rowBg);
      buffer.drawText(
        gx + 2,
        rowY,
        '${sel ? '▸' : ' '} ${g['title']} (${g['odds']})',
        fg: sel ? theme.fg : theme.muted,
        bg: rowBg,
        bold: sel,
        maxWidth: gw - 4,
      );
    }
    final activeGuide = guides[_selectedGuideIndex.clamp(0, guides.length - 1)];
    if (gh > 5) {
      buffer.drawText(
        gx + 2,
        gy + gh - 2,
        activeGuide['summary'] ?? '',
        fg: theme.accent,
        bg: theme.surfaceBg,
        maxWidth: gw - 4,
      );
    }
  }

  void _paintSettingsTab(int y, int h) {
    final w = buffer.width;
    final uiLang = config.uiLanguage;
    buffer.fillRect(0, y, w, h, bg: theme.surfaceBg);
    buffer.drawBox(
      0,
      y,
      w,
      h,
      theme: theme,
      title: CoreI18n.tr(uiLang, 'nav_settings'),
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    final rows = [
      (
        CoreI18n.tr(uiLang, 'settings_style'),
        '◂ ${config.tuiStyle.id} ▸  (modern | purist | classic | high-contrast)',
        theme.gold,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_mouse'),
        config.tuiMouseEnabled ? '[● ON]' : '[○ OFF]',
        config.tuiMouseEnabled ? theme.success : theme.muted,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_pixel_art'),
        '◂ ${config.tuiPixelArtMode.id} ▸  (off | emblem | sprites)',
        theme.gold,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_ui_lang'),
        '◂ ${config.uiLanguage.toUpperCase()} ▸',
        theme.fg,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_poke_lang'),
        '◂ ${config.pokemonLanguage.toUpperCase()} (eff: ${_effPokeLang.toUpperCase()}) ▸',
        theme.fg,
      ),
      (
        'Cloud Sync',
        isLiveConnected ? '● GUI Live — [Enter] Sync' : '○ Offline',
        isLiveConnected ? theme.success : theme.muted,
      ),
    ];

    for (var i = 0; i < rows.length && y + 2 + i < y + h - 2; i++) {
      final sel = i == _selectedSettingsRow;
      final rowY = y + 2 + i;
      final rowBg = sel ? theme.selectionBg : theme.surfaceBg;
      final rowIndex = i;
      _hitboxes.add(
        _RectHitbox(2, rowY, (w - 4).clamp(1, w), 1, () {
          _selectedSettingsRow = rowIndex;
          _handleSettingsKey(const TuiInputEvent.key(TuiKey.enter));
        }),
      );
      buffer.fillRect(2, rowY, (w - 4).clamp(1, w), 1, bg: rowBg);
      final label = '${sel ? '▸' : ' '} ${rows[i].$1}:';
      buffer.drawText(
        2,
        rowY,
        label,
        fg: sel ? theme.fg : theme.muted,
        bg: rowBg,
        bold: sel,
        maxWidth: 28,
      );
      buffer.drawText(
        30,
        rowY,
        rows[i].$2,
        fg: rows[i].$3,
        bg: rowBg,
        bold: sel,
        maxWidth: (w - 32).clamp(0, w),
      );
    }

    if (y + 10 < y + h - 1) {
      final aliasText = config.aliases.isEmpty
          ? 'none'
          : config.aliases.entries.map((e) => '${e.key}->${e.value}').join(', ');
      buffer.drawText(
        2,
        y + 10,
        '${CoreI18n.tr(uiLang, 'settings_aliases')}: $aliasText',
        fg: theme.gold,
        bg: theme.surfaceBg,
        maxWidth: w - 4,
      );
    }
  }

  void _paintHelpOverlay() {
    final w = buffer.width;
    final h = buffer.height;
    final bw = (w - 8).clamp(24, 66);
    final bh = (h - 6).clamp(8, 14);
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
      'v / f / / / [ ]        Box<->List / Filter / Search / Box Page',
      'n / f / r / d          Create Dex/Folder/Hunt, Rename, Delete',
      '+ / - / p / c          Shiny Hunt +1 / -1 / Phase / Complete',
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
