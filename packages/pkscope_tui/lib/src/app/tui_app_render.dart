part of 'tui_app.dart';

extension _TuiAppRender on TuiApp {
  String _renderFrameTextImpl() {
    _paintFrame();
    return buffer.toPlainText();
  }

  void _renderImpl({bool forceFullRedraw = false}) {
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
      '[6] ${CoreI18n.tr(config.uiLanguage, 'nav_analytics')}',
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
        final currentHunt = activeHunt;
        final activeHuntGenderRate = currentHunt != null
            ? _tools.resolvePokemon(_catalog, currentHunt.pokemonId).genderRate
            : null;
        ShinyView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          hunts: _hunts,
          selectedHuntIndex: _selectedHuntIndex,
          activeHunt: currentHunt,
          activeHuntGenderRate: activeHuntGenderRate,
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
          dbState: _dbState,
          onActivateRow: (row) {
            _selectedSettingsRow = row;
            _handleSettingsKey(const TuiInputEvent.key(TuiKey.enter));
          },
        );
      case 5:
        AnalyticsView.paint(
          viewCtx,
          y: bodyY,
          h: bodyH,
          snapshot: _getAnalyticsSnapshot(),
        );
    }

    final footerY = (h - 1).clamp(0, h - 1);
    buffer.fillRect(0, footerY, w, 1, bg: theme.headerBg);
    final hint = _isSearching
        ? ' Search: ${_searchQuery}_  (Enter/Esc)'
        : ' [Tab/1-6] Views  [Arrows/hjkl] Move  [?] ${CoreI18n.tr(config.uiLanguage, 'hint_help')}  [q] ${CoreI18n.tr(config.uiLanguage, 'hint_quit')}';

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
}
