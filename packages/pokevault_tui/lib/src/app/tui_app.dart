import 'dart:async';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:uuid/uuid.dart';
import '../render/input_parser.dart';
import '../render/pixel_art_renderer.dart';
import '../render/terminal_buffer.dart';
import '../render/tui_theme.dart';
import '../sync/tui_live_sync.dart';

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

class _TabHitbox {
  final int index;
  final int startX;
  final int endX;
  const _TabHitbox(this.index, this.startX, this.endX);
}

/// Full-screen, double-buffered PokéVault Terminal User Interface state & renderer.
class TuiApp {
  final String databaseDirectory;
  final bool forceOffline;
  final bool noColorOverride;
  final TuiStyle? styleOverride;
  final Uri? overrideApiUri;
  final String? overrideToken;
  final void Function(String ansiOutput)? onAnsiFrame;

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
  bool _isSearching = false;
  String _searchQuery = '';
  bool _showHelp = false;
  String _statusMessage = '';
  bool _shouldQuit = false;
  bool _disposed = false;
  final Set<Future<void>> _pendingWrites = {};

  // Cached hitboxes for accurate mouse clicks
  final List<_TabHitbox> _tabHitboxes = [];
  final Map<int, int> _homeRowToNodeIdx = {};
  final Map<(int, int), int> _dexCellToSlotIdx = {};
  final Map<int, int> _dexListRowToIdx = {};

  // Catch-rate quick interactive parameters on Tools tab
  int _calcHpPercent = 25;
  int _calcBallIndex = 2; // 0: poke, 1: great, 2: ultra, 3: quick, 4: dusk
  static const List<(String, double)> _calcBalls = [
    ('Poké Ball', 1.0),
    ('Great Ball', 1.5),
    ('Ultra Ball', 2.0),
    ('Quick Ball', 5.0),
    ('Dusk Ball', 3.0),
  ];

  TuiApp({
    required this.databaseDirectory,
    this.forceOffline = false,
    this.noColorOverride = false,
    this.styleOverride,
    this.overrideApiUri,
    this.overrideToken,
    this.onAnsiFrame,
    int width = 100,
    int height = 30,
  }) : buffer = TerminalBuffer(width: width, height: height);

  bool get shouldQuit => _shouldQuit;
  bool get isLiveConnected => _liveSync.isLiveGuiConnected;
  UserDex? get activeDex =>
      _dexes.isNotEmpty ? _dexes[_selectedDexIndex.clamp(0, _dexes.length - 1)] : null;
  ShinyHunt? get activeHunt =>
      _hunts.isNotEmpty ? _hunts[_selectedHuntIndex.clamp(0, _hunts.length - 1)] : null;

  void _trackWrite(Future<void> op) {
    _pendingWrites.add(op);
    op.whenComplete(() => _pendingWrites.remove(op));
  }

  Future<void> initialize() async {
    config = await CliConfig.loadFromDirectory(databaseDirectory);
    if (styleOverride != null) {
      config.tuiStyle = styleOverride!;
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
      _statusMessage = 'Sync error: $e';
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

  Future<void> createQuickHunt(int pokemonId) async {
    final poke = _catalog.where((p) => p.id == pokemonId).firstOrNull;
    final name = poke?.getName(_effPokeLang) ?? 'Pokemon #$pokemonId';
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.createShinyHunt({
        'title': '$name Hunt',
        'pokemonId': pokemonId,
        'pokemonName': name,
      });
    } else {
      final now = DateTime.now().toUtc();
      final hunt = ShinyHunt(
        id: const Uuid().v4(),
        title: '$name Hunt',
        pokemonId: pokemonId,
        pokemonName: name,
        game: 'Scarlet',
        generation: 9.0,
        method: 'Wild',
        baseOdds: 4096.0,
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

  List<_HomeTreeNode> _buildHomeTreeNodes() {
    final folderById = {for (final f in _folders) f.id: f};
    final dexById = {for (final d in _dexes) d.id: d};
    final visited = <String>{};
    final nodes = <_HomeTreeNode>[];

    // Collect every ID owned by an existing folder so collapsed children
    // are not mistakenly treated as root orphans.
    final ownedByFolder = <String>{};
    for (final entry in _structure.entries) {
      if (entry.key == 'root' || folderById.containsKey(entry.key)) {
        if (folderById.containsKey(entry.key)) {
          ownedByFolder.addAll(entry.value);
        }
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

    // Include any folders or dexes not currently referenced in structure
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
    List<Pokemon> base;
    if (dex != null && _dexOrders.containsKey(dex.region)) {
      final byId = {for (final p in _catalog) p.id: p};
      base = [
        for (final id in _dexOrders[dex.region]!)
          if (byId.containsKey(id)) byId[id]!,
      ];
    } else {
      base = _catalog;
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

    if (ev.mouseAction != TuiMouseAction.none && config.tuiMouseEnabled) {
      _handleMouse(ev);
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
    if (ev.char == '1' || ev.char == '2' || ev.char == '3' || ev.char == '4' || ev.char == '5') {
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

    // 1. Check exact tab bar hitboxes on row 1
    if (ev.y == 1) {
      for (final hit in _tabHitboxes) {
        if (ev.x >= hit.startX && ev.x < hit.endX) {
          _activeTab = hit.index;
          return;
        }
      }
      return;
    }

    // 2. Dispatch body clicks to active screen
    switch (_activeTab) {
      case 0:
        if (_isBoxView) {
          for (final entry in _dexCellToSlotIdx.entries) {
            final (colStart, rowY) = entry.key;
            if (ev.y == rowY && ev.x >= colStart && ev.x < colStart + 14) {
              if (_selectedSlotIndex == entry.value) {
                _handleDexKey(const TuiInputEvent.char(' '));
              } else {
                _selectedSlotIndex = entry.value;
              }
              return;
            }
          }
        } else {
          final idx = _dexListRowToIdx[ev.y];
          if (idx != null) {
            if (_selectedSlotIndex == idx) {
              _handleDexKey(const TuiInputEvent.char(' '));
            } else {
              _selectedSlotIndex = idx;
            }
          }
        }
      case 1:
        final nodeIdx = _homeRowToNodeIdx[ev.y];
        if (nodeIdx != null) {
          final nodes = _buildHomeTreeNodes();
          if (nodeIdx >= 0 && nodeIdx < nodes.length) {
            final wasSelected = _selectedHomeIndex == nodeIdx;
            _selectedHomeIndex = nodeIdx;
            final node = nodes[nodeIdx];
            if (node.isFolder) {
              _expandedFolders[node.id] = !(node.expanded);
            } else if (wasSelected && node.dex != null) {
              _openDexInTab(node.dex!);
            }
          }
        }
      case 2:
        if (ev.y == 11) {
          if (ev.x >= 2 && ev.x <= 15) {
            _handleShinyKey(const TuiInputEvent.char('+'));
          } else if (ev.x >= 17 && ev.x <= 28) {
            _handleShinyKey(const TuiInputEvent.char('-'));
          } else if (ev.x >= 30 && ev.x <= 50) {
            _handleShinyKey(const TuiInputEvent.char('p'));
          }
        }
      case 3:
        if (ev.y == 4) {
          if (ev.x >= 2 && ev.x <= 35) {
            _handleToolsKey(const TuiInputEvent.char('b'));
          } else {
            _handleToolsKey(const TuiInputEvent.char('-'));
          }
        } else if (ev.y >= 6) {
          final idx = ev.y - 6;
          if (idx >= 0 && idx < CoreCalculators.shinyGuides.length) {
            _selectedGuideIndex = idx;
          }
        }
      case 4:
        final idx = ev.y - 4;
        if (idx >= 0 && idx <= 5) {
          _selectedSettingsRow = idx;
          _handleSettingsKey(const TuiInputEvent.key(TuiKey.enter));
        }
    }
  }

  void _openDexInTab(UserDex dex) {
    final idx = _dexes.indexWhere((d) => d.id == dex.id);
    if (idx != -1) {
      _selectedDexIndex = idx;
      _selectedSlotIndex = 0;
      _activeTab = 0;
    }
  }

  void _handleDexKey(TuiInputEvent ev) {
    final entries = _filteredEntriesForActiveDex();
    if (ev.char == 'v') {
      _isBoxView = !_isBoxView;
      return;
    }
    if (ev.char == '/') {
      _isSearching = true;
      return;
    }
    if (ev.char == 'n' && _dexes.isEmpty) {
      _trackWrite(createQuickDex('My Living Dex'));
      return;
    }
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
    } else if (ev.key == TuiKey.pageDown) {
      _selectedSlotIndex = (_selectedSlotIndex + 30).clamp(0, maxIdx);
    } else if (ev.key == TuiKey.pageUp) {
      _selectedSlotIndex = (_selectedSlotIndex - 30).clamp(0, maxIdx);
    } else if (ev.char == ' ' || ev.char == 's') {
      final dex = activeDex;
      if (dex == null) return;
      final poke = entries[_selectedSlotIndex.clamp(0, maxIdx)];
      final uid = '${poke.id}';
      final toggleShiny = ev.char == 's';
      final nextCaught = toggleShiny ? null : !dex.caughtIds.contains(uid);
      final nextShiny = toggleShiny ? !dex.shinyIds.contains(uid) : null;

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

      _trackWrite(_persistPokemonMark(dex.id, poke.id, uid, nextCaught, nextShiny));
    }
  }

  Future<void> _persistPokemonMark(
    String dexId,
    int pokemonId,
    String uid,
    bool? caught,
    bool? shiny,
  ) async {
    if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
      await _liveSync.apiClient!.markPokemon({
        'dexId': dexId,
        'pokemonId': pokemonId,
        'uniqueId': uid,
        'caught': ?caught,
        'shiny': ?shiny,
      });
    } else {
      await _liveSync.dbService.userDexDao.savePokemonStatus(
        dexId,
        uid,
        isCaught: caught,
        isShiny: shiny,
      );
    }
  }

  void _handleHomeKey(TuiInputEvent ev) {
    if (ev.char == 'n') {
      _trackWrite(createQuickDex('Dex ${_dexes.length + 1}'));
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

    final current = nodes[_selectedHomeIndex];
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
    if (ev.char == 'n' && _hunts.isEmpty) {
      _trackWrite(createQuickHunt(25));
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
    await reloadData(redraw: true);
  }

  void _handleToolsKey(TuiInputEvent ev) {
    final guides = CoreCalculators.shinyGuides;
    if (ev.key == TuiKey.down || ev.char == 'j') {
      _selectedGuideIndex = (_selectedGuideIndex + 1).clamp(0, guides.length - 1);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedGuideIndex = (_selectedGuideIndex - 1).clamp(0, guides.length - 1);
    } else if (ev.char == 'b') {
      _calcBallIndex = (_calcBallIndex + 1) % _calcBalls.length;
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
    } else if (ev.key == TuiKey.enter || ev.char == ' ') {
      switch (_selectedSettingsRow) {
        case 0:
          cycleStyle();
        case 1:
          config.tuiMouseEnabled = !config.tuiMouseEnabled;
          _trackWrite(config.saveToDirectory(databaseDirectory));
        case 2:
          config.tuiPixelArtEnabled = !config.tuiPixelArtEnabled;
          _trackWrite(config.saveToDirectory(databaseDirectory));
        case 3:
          cycleUiLanguage();
        case 4:
          cyclePokemonLanguage();
        case 5:
          if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
            _trackWrite(_liveSync.apiClient!.triggerSync());
            _statusMessage = 'Sync triggered!';
          } else {
            _statusMessage = 'Cloud sync requires running GUI.';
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
    buffer.clear();
    _tabHitboxes.clear();
    _homeRowToNodeIdx.clear();
    _dexCellToSlotIdx.clear();
    _dexListRowToIdx.clear();

    // Header bar
    buffer.fillRect(0, 0, w, 2, bg: theme.headerBg);
    final syncLabel = _liveSync.isLiveGuiConnected
        ? CoreI18n.tr(config.uiLanguage, 'mode_live')
        : CoreI18n.tr(config.uiLanguage, 'mode_direct');
    final titleLine =
        ' ${AppIdentity.appName} TUI  |  $syncLabel  |  ${config.uiLanguage.toUpperCase()}/${config.pokemonLanguage.toUpperCase()} (${config.tuiStyle.id})';
    buffer.drawText(
      0,
      0,
      titleLine,
      fg: theme.gold,
      bg: theme.headerBg,
      bold: true,
      maxWidth: w,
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
      _tabHitboxes.add(_TabHitbox(i, tx, tx + label.length));
      buffer.drawText(
        tx,
        1,
        label,
        fg: active ? theme.fg : theme.muted,
        bg: active ? theme.accent : theme.headerBg,
        bold: active,
        maxWidth: (w - tx).clamp(0, w),
      );
      tx += label.length + 1;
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
        ? ' Search: ${_searchQuery}_  (Enter/Esc to confirm)'
        : (_statusMessage.isNotEmpty
            ? ' $_statusMessage'
            : ' [Tab/1-5] Views  [Arrows/hjkl/Click] Move  [Enter] Open/Toggle  [?] ${CoreI18n.tr(config.uiLanguage, 'hint_help')}  [q] ${CoreI18n.tr(config.uiLanguage, 'hint_quit')}');
    buffer.drawText(
      0,
      footerY,
      hint,
      fg: theme.muted,
      bg: theme.headerBg,
      maxWidth: w,
    );

    if (_showHelp && w >= 30 && h >= 10) {
      _paintHelpOverlay();
    }
  }

  void _paintDexTab(int y, int h) {
    final w = buffer.width;
    final dex = activeDex;
    if (dex == null) {
      buffer.drawBox(0, y, w, h, theme: theme, title: 'Pokédex');
      buffer.drawText(
        2,
        y + 2,
        CoreI18n.tr(config.uiLanguage, 'no_dexes'),
        fg: theme.muted,
        maxWidth: w - 4,
      );
      return;
    }

    final splitDetail = w >= 72;
    final leftW = splitDetail ? (w * 2 ~/ 3) : w;
    final entries = _filteredEntriesForActiveDex();
    final safeIdx = entries.isEmpty ? 0 : _selectedSlotIndex.clamp(0, entries.length - 1);

    final modeStr = _isBoxView ? 'Box 6x5' : 'List';
    buffer.drawBox(
      0,
      y,
      leftW,
      h,
      theme: theme,
      title: '${dex.title} ($modeStr | ${dex.caughtIds.length}/${entries.length})',
    );

    if (entries.isEmpty) {
      buffer.drawText(2, y + 2, 'No entries match filter.', fg: theme.muted, maxWidth: leftW - 4);
    } else if (_isBoxView) {
      final boxIdx = safeIdx ~/ 30;
      final start = boxIdx * 30;
      final cellW = ((leftW - 4) ~/ 6).clamp(5, 16);
      buffer.drawText(2, y + 1, 'Box ${boxIdx + 1}', fg: theme.muted, maxWidth: leftW - 4);

      for (var slot = 0; slot < 30; slot++) {
        final idx = start + slot;
        final row = slot ~/ 6;
        final col = slot % 6;
        final drawY = y + 2 + row * 2;
        if (drawY >= y + h - 1) break;

        if (idx >= entries.length) break;
        final p = entries[idx];
        final uid = '${p.id}';
        final caught = dex.caughtIds.contains(uid);
        final shiny = dex.shinyIds.contains(uid);
        final selected = idx == safeIdx;
        final mark = shiny ? '★' : (caught ? '✓' : '·');
        final label = '#${p.id}$mark';
        final drawX = 2 + col * cellW;
        _dexCellToSlotIdx[(drawX, drawY)] = idx;
        buffer.drawText(
          drawX,
          drawY,
          label.padRight(cellW - 1),
          fg: shiny ? theme.gold : (caught ? theme.success : theme.muted),
          bg: selected ? theme.selectionBg : null,
          bold: selected,
          maxWidth: cellW - 1,
        );
      }
    } else {
      final visibleRows = (h - 2).clamp(1, h);
      final start = (safeIdx - visibleRows ~/ 2).clamp(0, (entries.length - visibleRows).clamp(0, entries.length));
      for (var i = 0; i < visibleRows && start + i < entries.length; i++) {
        final idx = start + i;
        final p = entries[idx];
        final uid = '${p.id}';
        final caught = dex.caughtIds.contains(uid);
        final shiny = dex.shinyIds.contains(uid);
        final selected = idx == safeIdx;
        final mark = '${caught ? '[✓]' : '[ ]'} ${shiny ? '★' : ' '}';
        final line = '$mark #${p.id.toString().padLeft(4, '0')} ${p.getName(_effPokeLang)}';
        final rowY = y + 1 + i;
        _dexListRowToIdx[rowY] = idx;
        buffer.drawText(
          2,
          rowY,
          line,
          fg: selected ? theme.fg : (shiny ? theme.gold : (caught ? theme.success : theme.muted)),
          bg: selected ? theme.selectionBg : null,
          bold: selected,
          maxWidth: leftW - 4,
        );
      }
    }

    if (splitDetail && entries.isNotEmpty) {
      final rightW = w - leftW;
      final poke = entries[safeIdx];
      final uid = '${poke.id}';
      final caught = dex.caughtIds.contains(uid);
      final shiny = dex.shinyIds.contains(uid);
      final types = poke.forms.firstOrNull?.types ?? const <String>[];

      buffer.drawBox(
        leftW,
        y,
        rightW,
        h,
        theme: theme,
        title: '#${poke.id} ${poke.getName(_effPokeLang)}',
      );
      var dy = y + 2;
      final art = PixelArtRenderer.renderSprite(
        pokemonId: poke.id,
        types: types,
        shiny: shiny,
        theme: theme,
        enabled: config.tuiPixelArtEnabled,
      );
      for (final line in art) {
        if (dy >= y + h - 4) break;
        buffer.drawText(
          leftW + 2,
          dy,
          line,
          fg: shiny ? theme.gold : theme.accent,
          maxWidth: rightW - 4,
        );
        dy++;
      }
      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy++,
          '${CoreI18n.tr(config.uiLanguage, 'status_caught')}: ${caught ? '✓' : '—'} | ★: ${shiny ? 'Yes' : 'No'}',
          fg: caught ? theme.success : theme.muted,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy++,
          'Types: ${types.isEmpty ? '—' : types.join(', ')}',
          fg: types.isNotEmpty ? theme.typeColor(types.first) : theme.fg,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy++,
          'Catch Rate: ${poke.captureRate}',
          fg: theme.fg,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buffer.drawText(
          leftW + 2,
          dy,
          'Eggs: ${poke.eggGroups.join(', ')}',
          fg: theme.muted,
          maxWidth: rightW - 4,
        );
      }
    }
  }

  void _paintHomeTab(int y, int h) {
    final w = buffer.width;
    buffer.drawBox(0, y, w, h, theme: theme, title: 'Folders & Pokédexes (Tree View)');
    final nodes = _buildHomeTreeNodes();
    if (nodes.isEmpty) {
      buffer.drawText(
        2,
        y + 2,
        CoreI18n.tr(config.uiLanguage, 'no_dexes'),
        fg: theme.muted,
        maxWidth: w - 4,
      );
      return;
    }

    _selectedHomeIndex = _selectedHomeIndex.clamp(0, nodes.length - 1);
    final visibleRows = (h - 2).clamp(1, h);
    if (_selectedHomeIndex < _homeScrollOffset) {
      _homeScrollOffset = _selectedHomeIndex;
    } else if (_selectedHomeIndex >= _homeScrollOffset + visibleRows) {
      _homeScrollOffset = _selectedHomeIndex - visibleRows + 1;
    }
    _homeScrollOffset = _homeScrollOffset.clamp(0, (nodes.length - visibleRows).clamp(0, nodes.length));

    final labelColWidth = (w - 34).clamp(18, 42);

    for (var i = 0; i < visibleRows && _homeScrollOffset + i < nodes.length; i++) {
      final nodeIdx = _homeScrollOffset + i;
      final node = nodes[nodeIdx];
      final sel = nodeIdx == _selectedHomeIndex;
      final rowY = y + 1 + i;
      _homeRowToNodeIdx[rowY] = nodeIdx;

      if (node.isFolder) {
        final icon = node.expanded ? '▾ [+]' : '▸ [+]';
        final line = '${sel ? '▸' : ' '} ${node.prefix}$icon ${node.folder!.title}';
        buffer.drawText(
          2,
          rowY,
          line.padRight((w - 4).clamp(1, w)),
          fg: theme.gold,
          bg: sel ? theme.selectionBg : null,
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
        final pct = _catalog.isEmpty
            ? 0
            : ((d.caughtIds.length / _catalog.length) * 100).round().clamp(0, 100);
        final filled = (pct ~/ 10).clamp(0, 10);
        final bar = '${'█' * filled}${'░' * (10 - filled)}';
        final line = '${sel ? '▸' : ' '} $clippedTitle [$bar] ${d.caughtIds.length.toString().padLeft(4)} caught';
        buffer.drawText(
          2,
          rowY,
          line.padRight((w - 4).clamp(1, w)),
          fg: sel ? theme.fg : (d.isShinyDex ? theme.gold : theme.muted),
          bg: sel ? theme.selectionBg : null,
          bold: sel,
          maxWidth: w - 4,
        );
      }
    }
  }

  void _paintShinyTab(int y, int h) {
    final w = buffer.width;
    final hunt = activeHunt;
    buffer.drawBox(0, y, w, h, theme: theme, title: 'Shiny Hunt Counter');
    if (hunt == null) {
      buffer.drawText(
        2,
        y + 2,
        CoreI18n.tr(config.uiLanguage, 'no_hunts'),
        fg: theme.muted,
        maxWidth: w - 4,
      );
      return;
    }

    buffer.drawText(
      2,
      y + 1,
      '${hunt.title} — ${hunt.pokemonName} (#${hunt.pokemonId}) | ${hunt.game} | ${hunt.method}',
      fg: theme.accent,
      bold: true,
      maxWidth: w - 4,
    );

    final big = PixelArtRenderer.renderBigNumber(hunt.currentEncounters);
    for (var i = 0; i < big.length && y + 3 + i < y + h - 2; i++) {
      buffer.drawText(4, y + 3 + i, big[i], fg: theme.gold, bold: true, maxWidth: w - 6);
    }

    final prob = CoreCalculators.shinyProbability(
      hunt.baseOdds,
      hunt.currentPhaseRolls,
    );
    final pct = (prob * 100.0).toStringAsFixed(2);
    if (y + 7 < y + h - 1) {
      buffer.drawText(
        2,
        y + 7,
        'Phase: ${hunt.phase}  |  Odds: 1:${hunt.baseOdds.round()}  |  Cumulative: $pct%  |  Total: ${hunt.totalEncounters}',
        fg: theme.success,
        maxWidth: w - 4,
      );
    }
    if (y + 9 < y + h - 1) {
      buffer.drawText(
        2,
        y + 9,
        '[Space/+] +${hunt.incrementStep}   [-] -${hunt.incrementStep}   [p] Record Phase Shiny   [↑/↓] Switch Hunt',
        fg: theme.muted,
        maxWidth: w - 4,
      );
    }
  }

  void _paintToolsTab(int y, int h) {
    final w = buffer.width;
    buffer.drawBox(0, y, w, h, theme: theme, title: 'Tools & Guides');
    final samplePoke = _catalog.firstOrNull ??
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
    final chance = CoreCalculators.estimateCatchChancePercent(
      pokemon: samplePoke,
      ballMultiplier: ball.$2,
      hpPercent: _calcHpPercent.toDouble(),
    );

    buffer.drawText(
      2,
      y + 2,
      'Catch Calculator: ${samplePoke.getName(_effPokeLang)} | ${ball.$1} | $_calcHpPercent% HP => ${chance.toStringAsFixed(2)}% ([b] Ball, [+/-] HP)',
      fg: theme.gold,
      maxWidth: w - 4,
    );

    final guides = CoreCalculators.shinyGuides;
    for (var i = 0; i < guides.length && y + 4 + i < y + h - 3; i++) {
      final g = guides[i];
      final sel = i == _selectedGuideIndex;
      buffer.drawText(
        2,
        y + 4 + i,
        '${sel ? '▸' : ' '} ${g['title']} (${g['odds']})',
        fg: sel ? theme.fg : theme.muted,
        bg: sel ? theme.selectionBg : null,
        maxWidth: w - 4,
      );
    }
    final activeGuide = guides[_selectedGuideIndex.clamp(0, guides.length - 1)];
    if (h > 8) {
      buffer.drawText(
        2,
        y + h - 2,
        activeGuide['summary'] ?? '',
        fg: theme.accent,
        maxWidth: w - 4,
      );
    }
  }

  void _paintSettingsTab(int y, int h) {
    final w = buffer.width;
    final uiLang = config.uiLanguage;
    buffer.drawBox(
      0,
      y,
      w,
      h,
      theme: theme,
      title: CoreI18n.tr(uiLang, 'nav_settings'),
    );

    final rows = [
      '${CoreI18n.tr(uiLang, 'settings_style')}: ${config.tuiStyle.id}  (modern | purist | classic | high-contrast)',
      '${CoreI18n.tr(uiLang, 'settings_mouse')}: ${config.tuiMouseEnabled ? 'ON' : 'OFF'}',
      '${CoreI18n.tr(uiLang, 'settings_pixel_art')}: ${config.tuiPixelArtEnabled ? 'ON' : 'OFF'}',
      '${CoreI18n.tr(uiLang, 'settings_ui_lang')}: ${config.uiLanguage.toUpperCase()}',
      '${CoreI18n.tr(uiLang, 'settings_poke_lang')}: ${config.pokemonLanguage.toUpperCase()} (eff: ${_effPokeLang.toUpperCase()})',
      'Cloud Sync (${isLiveConnected ? 'GUI Live' : 'Offline'}) — Press Enter to trigger',
    ];

    for (var i = 0; i < rows.length && y + 2 + i < y + h - 2; i++) {
      final sel = i == _selectedSettingsRow;
      buffer.drawText(
        2,
        y + 2 + i,
        '${sel ? '▸' : ' '} ${rows[i]}',
        fg: sel ? theme.fg : theme.muted,
        bg: sel ? theme.selectionBg : null,
        bold: sel,
        maxWidth: w - 4,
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
        maxWidth: w - 4,
      );
    }
  }

  void _paintHelpOverlay() {
    final w = buffer.width;
    final h = buffer.height;
    final bw = (w - 8).clamp(24, 62);
    final bh = (h - 6).clamp(8, 13);
    final bx = (w - bw) ~/ 2;
    final by = (h - bh) ~/ 2;
    buffer.fillRect(bx, by, bw, bh, bg: theme.headerBg);
    buffer.drawBox(bx, by, bw, bh, theme: theme, title: 'Shortcuts', bg: theme.headerBg);

    const lines = [
      'Tab / 1-5   Switch Views (Dex, Home, Shiny, Tools, Settings)',
      'Arrows/hjkl Navigate Tree, Grid & Lists',
      'Enter       Open Dex / Collapse Folder / Toggle Setting',
      'Space / s   Toggle Caught / Shiny (in Pokédex)',
      'v / /       Toggle Box<->List View / Live Search',
      '+ / - / p   Shiny Hunt +1 / -1 / Record Phase',
      'q / Ctrl+C  Quit cleanly (restores terminal)',
    ];
    for (var i = 0; i < lines.length && by + 2 + i < by + bh - 1; i++) {
      buffer.drawText(bx + 2, by + 2 + i, lines[i], fg: theme.fg, bg: theme.headerBg, maxWidth: bw - 4);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await _syncSub?.cancel();
    if (_pendingWrites.isNotEmpty) {
      await Future.wait(List.of(_pendingWrites));
    }
    await _liveSync.dispose();
  }
}
