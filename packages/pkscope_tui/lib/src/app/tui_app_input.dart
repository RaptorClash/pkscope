part of 'tui_app.dart';

extension _TuiAppInput on TuiApp {
  void _handleInputImpl(TuiInputEvent ev) {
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
      _activeTab = (_activeTab + 1) % 6;
      return;
    }
    if (ev.key == TuiKey.shiftTab) {
      _activeTab = (_activeTab + 5) % 6;
      return;
    }
    if (ev.char == '1' ||
        ev.char == '2' ||
        ev.char == '3' ||
        ev.char == '4' ||
        ev.char == '5' ||
        ev.char == '6') {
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
      final now = DateTime.now().toUtc();
      if (hunt.isPaused) {
        hunt.applyResume(now: now);
      } else if (hunt.isActive) {
        hunt.startTimer(now: now);
        hunt.lastInteractionAt = now;
      }
      hunt.currentEncounters += hunt.incrementStep;
      _trackWrite(_persistHuntInc(hunt, hunt.incrementStep));
    } else if (ev.char == '-') {
      final now = DateTime.now().toUtc();
      if (hunt.isActive) {
        hunt.startTimer(now: now);
        hunt.lastInteractionAt = now;
      }
      hunt.currentEncounters = (hunt.currentEncounters - hunt.incrementStep).clamp(0, 9999999);
      _trackWrite(_persistHuntInc(hunt, -hunt.incrementStep));
    } else if (ev.char == 'p') {
      _activeModal = TuiModalState(
        kind: TuiModalKind.logPhaseShiny,
        title: 'Log Phase Shiny (Phase ${hunt.phase})',
        targetId: hunt.id,
      );
    } else if (ev.char == 's') {
      final curIdx = TuiApp._huntStepOptions.indexOf(hunt.incrementStep);
      hunt.incrementStep = TuiApp._huntStepOptions[(curIdx + 1) % TuiApp._huntStepOptions.length];
      _trackWrite(_persistHuntUpdate(hunt));
      _setStatus('Step: +${hunt.incrementStep}');
    } else if (ev.char == 'P') {
      final now = DateTime.now().toUtc();
      if (hunt.isPaused) {
        hunt.applyResume(now: now);
      } else if (hunt.isCompleted) {
        hunt.applyReopen(now: now);
      } else {
        hunt.applyPause(now: now);
      }
      _trackWrite(_persistHuntUpdate(hunt));
      _setStatus('Hunt: ${hunt.status}');
    } else if (ev.char == 'c') {
      hunt.applyComplete(now: DateTime.now().toUtc());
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
      _selectedSettingsRow = (_selectedSettingsRow + 1).clamp(0, 6);
    } else if (ev.key == TuiKey.up || ev.char == 'k') {
      _selectedSettingsRow = (_selectedSettingsRow - 1).clamp(0, 6);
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
          if (ev.key == TuiKey.enter || ev.char == ' ') {
            if (_liveSync.isLiveGuiConnected && _liveSync.apiClient != null) {
              _trackWrite(_liveSync.apiClient!.triggerSync());
              _setStatus('✓ Sync triggered');
            } else {
              _setStatus('Cloud sync requires running GUI');
            }
          }
        case 6:
          if (ev.key == TuiKey.enter || ev.char == ' ') {
            _trackWrite(_checkAndApplyDbUpdate());
          }
      }
    }
  }
}
