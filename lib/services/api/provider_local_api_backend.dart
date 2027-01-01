import 'dart:convert';

import 'package:pkscope_core/pkscope_core.dart';
import 'package:universal_io/io.dart';
import 'package:uuid/uuid.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/shiny_hunt_provider.dart';
import '../../utils/dex_logic_helper.dart';
import '../desktop_tracker/desktop_tracker_service.dart';
import '../desktop_tracker/window_detector.dart';
import '../scanner_core/models/scanner_event.dart';
import 'local_api_server.dart';

/// Connects [LocalApiServer] to live Flutter providers and broadcasts GUI changes
/// back to connected CLI/TUI WebSocket subscribers.
class ProviderLocalApiBackend implements LocalApiBackend {
  final DexProvider dexProvider;
  final ShinyHuntProvider shinyHuntProvider;
  final SettingsProvider settingsProvider;

  LocalApiServer? _server;
  int _dexSuppressDepth = 0;
  int _huntSuppressDepth = 0;
  int _settingsSuppressDepth = 0;

  ProviderLocalApiBackend({
    required this.dexProvider,
    required this.shinyHuntProvider,
    required this.settingsProvider,
  }) {
    dexProvider.addListener(_onDexChanged);
    shinyHuntProvider.addListener(_onHuntsChanged);
    settingsProvider.addListener(_onSettingsChanged);
    final tracker = DesktopTrackerService.instance;
    tracker.activeFocusEventsNotifier.addListener(_onTrackerChanged);
    tracker.latestEventNotifier.addListener(_onTrackerChanged);
    tracker.isTrackingNotifier.addListener(_onTrackerChanged);
    tracker.isPausedNotifier.addListener(_onTrackerChanged);
  }

  void attachServer(LocalApiServer server) {
    _server = server;
    dexProvider.onEventStreamNotify = (eventName, payload) {
      server.broadcastEvent(ApiEvent(
        type: ApiEventType.fromWireName(eventName),
        timestamp: DateTime.now().toUtc(),
        payload: payload,
      ));
    };
  }

  void dispose() {
    dexProvider.removeListener(_onDexChanged);
    shinyHuntProvider.removeListener(_onHuntsChanged);
    settingsProvider.removeListener(_onSettingsChanged);
    final tracker = DesktopTrackerService.instance;
    tracker.activeFocusEventsNotifier.removeListener(_onTrackerChanged);
    tracker.latestEventNotifier.removeListener(_onTrackerChanged);
    tracker.isTrackingNotifier.removeListener(_onTrackerChanged);
    tracker.isPausedNotifier.removeListener(_onTrackerChanged);
  }

  void _onTrackerChanged() {
    final srv = _server;
    if (srv == null) return;
    final tracker = DesktopTrackerService.instance;
    srv.broadcastEvent(
      ApiEvent(
        type: ApiEventType.trackerEvent,
        timestamp: DateTime.now().toUtc(),
        payload: {
          'running': tracker.isTrackingActive,
          'paused': tracker.isPausedNotifier.value,
          'focusCount': tracker.activeFocusEventsNotifier.value.length,
        },
      ),
    );
  }

  Future<T> _runSuppressedDex<T>(Future<T> Function() action) async {
    _dexSuppressDepth++;
    try {
      return await action();
    } finally {
      _dexSuppressDepth--;
    }
  }

  Future<T> _runSuppressedHunt<T>(Future<T> Function() action) async {
    _huntSuppressDepth++;
    try {
      return await action();
    } finally {
      _huntSuppressDepth--;
    }
  }

  Future<T> _runSuppressedSettings<T>(Future<T> Function() action) async {
    _settingsSuppressDepth++;
    try {
      return await action();
    } finally {
      _settingsSuppressDepth--;
    }
  }

  void _onDexChanged() {
    if (_dexSuppressDepth > 0) return;
    _server?.broadcastEvent(
      ApiEvent(type: ApiEventType.dexUpdated, timestamp: DateTime.now().toUtc()),
    );
  }

  void _onHuntsChanged() {
    if (_huntSuppressDepth > 0) return;
    _server?.broadcastEvent(
      ApiEvent(type: ApiEventType.huntUpdated, timestamp: DateTime.now().toUtc()),
    );
  }

  void _onSettingsChanged() {
    if (_settingsSuppressDepth > 0) return;
    _server?.broadcastEvent(
      ApiEvent(
        type: ApiEventType.settingsChanged,
        timestamp: DateTime.now().toUtc(),
        payload: {
          'uiLanguage': settingsProvider.currentLanguage,
          'pokemonLanguage': settingsProvider.pokemonLanguage,
        },
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> getStatus() async {
    await dexProvider.initialized;
    await shinyHuntProvider.initialized;
    return {
      'app': AppIdentity.appName,
      'version': AppIdentity.appVersion,
      'uiLanguage': settingsProvider.currentLanguage,
      'pokemonLanguage': settingsProvider.pokemonLanguage,
      'effectivePokemonLanguage': settingsProvider.effectivePokemonLanguage,
      'dexCount': dexProvider.userDexes.length,
      'activeHuntCount': shinyHuntProvider.activeHunts.length,
      'trackerRunning': DesktopTrackerService.instance.isTrackingActive,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listDexes() async {
    await dexProvider.initialized;
    return dexProvider.userDexes.map((d) {
      final progress = dexProvider.getDexProgress(d);
      return {
        ...d.toJson(),
        'totalCount': progress.totalCount,
        'caughtCount': progress.caughtCount,
        'shinyCount': d.isShinyDex ? progress.caughtCount : d.shinyIds.length,
        'alphaCount': d.alphaIds.length,
      };
    }).toList();
  }

  static List<String>? _parseStringList(dynamic raw) {
    if (raw is! List) return null;
    return raw
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> createDex(Map<String, dynamic> body) async {
    await dexProvider.initialized;
    final rawFolderId = body['folderId']?.toString().trim() ?? '';
    final folderId = rawFolderId.isEmpty ? 'root' : rawFolderId;
    if (folderId != 'root' &&
        !dexProvider.folders.any((f) => f.id == folderId)) {
      throw ApiHttpException(
        HttpStatus.badRequest,
        'Folder "$folderId" not found.',
      );
    }
    return _runSuppressedDex(() async {
      final title = body['title']?.toString().trim();
      final region = body['region']?.toString().trim();
      final created = dexProvider.createDex(
        (title == null || title.isEmpty) ? 'New Dex' : title,
        (region == null || region.isEmpty) ? 'national_overall' : region,
        (body['includeGenders'] as bool?) ?? false,
        (body['includeRegional'] as bool?) ?? false,
        (body['includeMega'] as bool?) ?? false,
        (body['includeGMax'] as bool?) ?? false,
        (body['includeOther'] as bool?) ?? false,
        (body['isShinyDex'] as bool?) ?? false,
        folderId,
        includeTrades: (body['includeTrades'] as bool?) ?? false,
        includeGifts: (body['includeGifts'] as bool?) ?? false,
        includeGlitch: (body['includeGlitch'] as bool?) ?? false,
        includeEvents: (body['includeEvents'] as bool?) ?? false,
        includeUnderleveled: (body['includeUnderleveled'] as bool?) ?? false,
        eventRegions: _parseStringList(body['eventRegions']) ?? const [],
        eventCategories: _parseStringList(body['eventCategories']) ?? const [],
        eventTypes: _parseStringList(body['eventTypes']) ?? const [],
        specialGames: _parseStringList(body['specialGames']) ?? const [],
      );
      return created.toJson();
    });
  }

  @override
  Future<Map<String, dynamic>?> updateDex(
    String dexId,
    Map<String, dynamic> body,
  ) async {
    await dexProvider.initialized;
    final existing = dexProvider.userDexes.where((d) => d.id == dexId).firstOrNull;
    if (existing == null) return null;
    return _runSuppressedDex(() async {
      await dexProvider.updateDex(
        dexId,
        body['title']?.toString() ?? existing.title,
        (body['includeGenders'] as bool?) ?? existing.includeGenders,
        (body['includeRegional'] as bool?) ?? existing.includeRegional,
        (body['includeMega'] as bool?) ?? existing.includeMega,
        (body['includeGMax'] as bool?) ?? existing.includeGMax,
        (body['includeOther'] as bool?) ?? existing.includeOther,
        (body['isShinyDex'] as bool?) ?? existing.isShinyDex,
        includeTrades: (body['includeTrades'] as bool?) ?? existing.includeTrades,
        includeGifts: (body['includeGifts'] as bool?) ?? existing.includeGifts,
        includeGlitch: (body['includeGlitch'] as bool?) ?? existing.includeGlitch,
        includeUnderleveled: (body['includeUnderleveled'] as bool?) ?? existing.includeUnderleveled,
        specialGames: body.containsKey('specialGames')
            ? (_parseStringList(body['specialGames']) ?? const [])
            : existing.specialGames,
      );
      if (body.containsKey('syncLinks') && body['syncLinks'] is List) {
        final rawLinks = body['syncLinks'] as List;
        final parsedLinks = <DexSyncLink>[];
        for (final item in rawLinks) {
          if (item is Map<String, dynamic>) {
            parsedLinks.add(DexSyncLink.fromJson(item));
          } else if (item is Map) {
            parsedLinks.add(DexSyncLink.fromJson(Map<String, dynamic>.from(item)));
          }
        }
        final bidirRaw = body['bidirectionalTargetIds'];
        final bidirIds = bidirRaw is List
            ? bidirRaw.map((e) => e.toString()).toSet()
            : const <String>{};
        await dexProvider.updateDexSyncLinks(
          dexId,
          parsedLinks,
          bidirectionalTargetIds: bidirIds,
        );
      }
      final updated = dexProvider.userDexes.where((d) => d.id == dexId).firstOrNull;
      return updated?.toJson();
    });
  }

  @override
  Future<bool> deleteDex(String dexId) async {
    await dexProvider.initialized;
    final exists = dexProvider.userDexes.any((d) => d.id == dexId);
    if (!exists) return false;
    await _runSuppressedDex(() async {
      await dexProvider.deleteDex(dexId);
    });
    return true;
  }

  @override
  Future<Map<String, dynamic>?> getDexEntries(String dexId) async {
    await dexProvider.initialized;
    final dex = dexProvider.userDexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;

    final special = await dexProvider.db.getSpecialObtainables();
    final lang = settingsProvider.effectivePokemonLanguage;
    final entries = await DexLogicHelper.buildEntriesInBackground(
      dex,
      dexProvider.allPokemon,
      lang,
      special,
    );
    return {
      'dex': dex.toJson(),
      'entries': entries
          .map(
            (e) => {
              'uniqueId': e.uniqueId,
              'pokemonId': e.pokemon.id,
              'name': e.pokemon.getName(lang),
              'displaySuffix': e.displaySuffix,
              'form': e.resolvedForm?.name ?? 'normal',
              'types': DexLogicHelper.getTypesForDex(
                e.resolvedForm,
                dex.region,
              ),
              'isCaught': DexLogicHelper.isPokemonCaught(dex, e.uniqueId),
              'isShiny': DexLogicHelper.isPokemonShiny(dex, e.uniqueId),
              'isAlpha': dex.alphaIds.contains(e.uniqueId),
            },
          )
          .toList(),
    };
  }

  @override
  Future<Map<String, dynamic>?> markPokemon(Map<String, dynamic> body) async {
    await dexProvider.initialized;
    final dexId = body['dexId']?.toString() ?? '';
    final dex = dexProvider.userDexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;

    var uniqueId = body['uniqueId']?.toString().trim() ?? '';
    final pokeId = (body['pokemonId'] as num?)?.toInt();
    if (uniqueId.isEmpty && pokeId != null) {
      uniqueId = buildPokemonUniqueId(
        pokemonId: pokeId,
        form: body['form']?.toString() ?? 'normal',
        gender: body['gender']?.toString(),
        omitNormalSuffix: true,
      );
    }
    if (uniqueId.isEmpty) return null;

    final wantCaught = body['caught'] as bool?;
    final wantShiny = body['shiny'] as bool?;
    final wantAlpha = body['alpha'] as bool?;
    final propagateSync = (body['sync'] as bool?) ?? true;
    final syncedDexIds = <String>{};

    await _runSuppressedDex(() async {
      final currentCaught = DexLogicHelper.isPokemonCaught(dex, uniqueId);
      final currentShiny = DexLogicHelper.isPokemonShiny(dex, uniqueId);

      if (wantCaught != null && wantCaught != currentCaught) {
        dexProvider.togglePokemon(
          dexId,
          uniqueId,
          targetState: wantCaught,
          propagateSync: propagateSync,
        );
        try {
          syncedDexIds.addAll(dexProvider.lastSyncedDexIds);
        } catch (_) {}
      }
      if (wantShiny != null && wantShiny != currentShiny) {
        dexProvider.toggleShiny(
          dexId,
          uniqueId,
          targetState: wantShiny,
          propagateSync: propagateSync,
        );
        try {
          syncedDexIds.addAll(dexProvider.lastSyncedDexIds);
        } catch (_) {}
      }
      if (wantAlpha != null && wantAlpha != dex.alphaIds.contains(uniqueId)) {
        await dexProvider.toggleAlpha(
          dexId,
          uniqueId,
          targetState: wantAlpha,
          propagateSync: propagateSync,
        );
        try {
          syncedDexIds.addAll(dexProvider.lastSyncedDexIds);
        } catch (_) {}
      }
    });

    return {
      'dexId': dexId,
      'uniqueId': uniqueId,
      'isCaught': DexLogicHelper.isPokemonCaught(dex, uniqueId),
      'isShiny': DexLogicHelper.isPokemonShiny(dex, uniqueId),
      'isAlpha': dex.alphaIds.contains(uniqueId),
      'syncedDexIds': syncedDexIds.toList(),
    };
  }

  @override
  Future<Map<String, dynamic>?> markPokemonBatch(
    Map<String, dynamic> body,
  ) async {
    await dexProvider.initialized;
    final dexId = body['dexId']?.toString().trim() ?? '';
    final dex = dexProvider.userDexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) return null;

    final rawItems = body['items'];
    if (rawItems is! List || rawItems.isEmpty || rawItems.length > 2000) {
      throw ArgumentError(
        'items must be a non-empty list with at most 2000 entries',
      );
    }

    final propagateSync = (body['sync'] as bool?) ?? true;
    final updated = <Map<String, dynamic>>[];

    await _runSuppressedDex(() async {
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        var uniqueId = item['uniqueId']?.toString().trim() ?? '';
        final pokeId = (item['pokemonId'] as num?)?.toInt();
        if (uniqueId.isEmpty && pokeId != null) {
          uniqueId = buildPokemonUniqueId(
            pokemonId: pokeId,
            form: item['form']?.toString() ?? 'normal',
            gender: item['gender']?.toString(),
            omitNormalSuffix: true,
          );
        }
        if (uniqueId.isEmpty) continue;

        final wantCaught = item['caught'] as bool?;
        final wantShiny = item['shiny'] as bool?;
        final wantAlpha = item['alpha'] as bool?;
        final itemSync = (item['sync'] as bool?) ?? propagateSync;
        final syncedDexIds = <String>{};

        final currentCaught = DexLogicHelper.isPokemonCaught(dex, uniqueId);
        final currentShiny = DexLogicHelper.isPokemonShiny(dex, uniqueId);

        if (wantCaught != null && wantCaught != currentCaught) {
          dexProvider.togglePokemon(
            dexId,
            uniqueId,
            targetState: wantCaught,
            propagateSync: itemSync,
          );
          try {
            syncedDexIds.addAll(dexProvider.lastSyncedDexIds);
          } catch (_) {}
        }
        if (wantShiny != null && wantShiny != currentShiny) {
          dexProvider.toggleShiny(
            dexId,
            uniqueId,
            targetState: wantShiny,
            propagateSync: itemSync,
          );
          try {
            syncedDexIds.addAll(dexProvider.lastSyncedDexIds);
          } catch (_) {}
        }
        if (wantAlpha != null && wantAlpha != dex.alphaIds.contains(uniqueId)) {
          await dexProvider.toggleAlpha(
            dexId,
            uniqueId,
            targetState: wantAlpha,
            propagateSync: itemSync,
          );
          try {
            syncedDexIds.addAll(dexProvider.lastSyncedDexIds);
          } catch (_) {}
        }

        updated.add({
          'dexId': dexId,
          'uniqueId': uniqueId,
          'isCaught': DexLogicHelper.isPokemonCaught(dex, uniqueId),
          'isShiny': DexLogicHelper.isPokemonShiny(dex, uniqueId),
          'isAlpha': dex.alphaIds.contains(uniqueId),
          'syncedDexIds': syncedDexIds.toList(),
        });
      }
    });

    return {
      'dexId': dexId,
      'count': updated.length,
      'updated': updated,
    };
  }

  @override
  Future<Map<String, dynamic>> listFolders() async {
    await dexProvider.initialized;
    return {
      'folders': dexProvider.folders.map((f) => f.toJson()).toList(),
      'structure': dexProvider.structure,
    };
  }

  @override
  Future<Map<String, dynamic>> createFolder(String title) async {
    await dexProvider.initialized;
    return _runSuppressedDex(() async {
      final beforeIds = dexProvider.folders.map((f) => f.id).toSet();
      dexProvider.createFolder(title, 'root');
      final created = dexProvider.folders
          .where((f) => !beforeIds.contains(f.id))
          .firstOrNull;
      return created?.toJson() ?? const {};
    });
  }

  @override
  Future<bool> deleteFolder(String folderId, {bool recursive = false}) async {
    await dexProvider.initialized;
    if (!dexProvider.folders.any((f) => f.id == folderId)) return false;
    await _runSuppressedDex(() async {
      await dexProvider.deleteFolder(folderId, recursive);
    });
    return true;
  }

  @override
  Future<List<Map<String, dynamic>>> searchPokemon(String query) async {
    await dexProvider.initialized;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final numeric = q.startsWith('#') ? q.substring(1).trim() : q;
    final id = int.tryParse(numeric);
    final lang = settingsProvider.effectivePokemonLanguage;

    return dexProvider.allPokemon
        .where((p) {
          if (id != null) return p.id == id;
          return p.names.values.any((n) => n.toLowerCase().contains(q));
        })
        .take(30)
        .map(
          (p) => {
            'id': p.id,
            'name': p.getName(lang),
            'nameDe': p.nameDe,
            'nameEn': p.nameEn,
            'names': p.names,
            'captureRate': p.captureRate,
            'eggGroups': p.eggGroups,
            'weight': p.weight,
            'speed': p.speed,
            'genderRate': p.genderRate,
            'hasGenderDifferences': p.hasGenderDifferences,
            'evolutionChainId': p.evolutionChainId,
          },
        )
        .toList();
  }

  Map<String, dynamic> _enrichHuntJson(ShinyHunt hunt) {
    final genderRate = dexProvider.allPokemon
        .where((p) => p.id == hunt.pokemonId)
        .firstOrNull
        ?.genderRate;
    return {
      ...hunt.toJson(),
      'effective_target_odds': ShinyTargetOddsHelper.effectiveTargetOdds(
        hunt,
        genderRate: genderRate,
      ),
      'has_target_modifier': ShinyTargetOddsHelper.hasActiveTargetModifier(
        hunt,
        genderRate: genderRate,
      ),
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listShinyHunts() async {
    await shinyHuntProvider.initialized;
    return shinyHuntProvider.hunts
        .where((h) => h.deletedAt == 0)
        .map(_enrichHuntJson)
        .toList();
  }

  @override
  Future<Map<String, dynamic>> createShinyHunt(Map<String, dynamic> body) async {
    await shinyHuntProvider.initialized;
    final now = DateTime.now().toUtc();
    final rawGender = body['targetGender']?.toString().trim().toLowerCase();
    final normalizedGender =
        (rawGender == 'male' || rawGender == 'female') ? rawGender : null;
    final rawCustomFormProb = (body['customFormProbability'] as num?)?.toDouble();
    final normalizedCustomFormProb = (rawCustomFormProb != null &&
            rawCustomFormProb.isFinite &&
            rawCustomFormProb > 0.0 &&
            rawCustomFormProb <= 1.0)
        ? rawCustomFormProb
        : null;
    final cleanedForms = body['targetForms'] is List
        ? (body['targetForms'] as List)
            .map((e) => e.toString().trim().toLowerCase())
            .where((s) => s.isNotEmpty && s != 'any')
            .toList()
        : const <String>[];
    final hunt = ShinyHunt(
      id: body['id']?.toString() ?? const Uuid().v4(),
      title: body['title']?.toString() ?? 'Shiny Hunt',
      pokemonId: (body['pokemonId'] as num?)?.toInt() ?? 25,
      pokemonName: body['pokemonName']?.toString() ?? 'Pikachu',
      pokemonFormId: (body['pokemonFormId'] as num?)?.toInt(),
      targetDexId: body['targetDexId']?.toString(),
      targetUniqueId: body['targetUniqueId']?.toString(),
      game: body['game']?.toString() ?? 'Scarlet',
      generation: (body['generation'] as num?)?.toDouble() ?? 9.0,
      method: body['method']?.toString() ?? 'Wild',
      hasShinyCharm: (body['hasShinyCharm'] as bool?) ?? false,
      baseOdds: (body['baseOdds'] as num?)?.toDouble() ?? 4096.0,
      spawnsPerEncounter: (body['spawnsPerEncounter'] as num?)?.toInt() ?? 1,
      incrementStep: (body['incrementStep'] as num?)?.toInt() ?? 1,
      targetGender: normalizedGender,
      useCuteCharm: (body['useCuteCharm'] as bool?) ?? false,
      targetForms: cleanedForms,
      customFormProbability: normalizedCustomFormProb,
      createdAt: now,
      updatedAt: now,
      timerStartedAt: now,
      lastInteractionAt: now,
    );
    await _runSuppressedHunt(() async {
      await shinyHuntProvider.createHunt(hunt);
    });
    return _enrichHuntJson(hunt);
  }

  @override
  Future<Map<String, dynamic>?> updateShinyHunt(
    String id,
    Map<String, dynamic> body,
  ) async {
    await shinyHuntProvider.initialized;
    final existing = shinyHuntProvider.getHuntById(id);
    if (existing == null) return null;
    final requestedStatus = body['status']?.toString();
    final requestedBall = body['ballUsed']?.toString();
    ShinyHunt? result;
    await _runSuppressedHunt(() async {
      if (requestedStatus != null && requestedStatus != existing.status) {
        switch (requestedStatus) {
          case 'paused':
            await shinyHuntProvider.pauseHunt(id);
          case 'active':
            if (existing.isCompleted) {
              await shinyHuntProvider.reopenHunt(id);
            } else {
              await shinyHuntProvider.resumeHunt(id);
            }
          case 'completed':
            await shinyHuntProvider.completeHunt(id, ballUsed: requestedBall);
        }
      }
      final current = shinyHuntProvider.getHuntById(id);
      if (current == null) return;
      final hasMetaChanges =
          body.containsKey('title') ||
          body.containsKey('notes') ||
          (requestedStatus != 'completed' && body.containsKey('ballUsed')) ||
          body.containsKey('incrementStep') ||
          (requestedStatus != null &&
              requestedStatus != 'paused' &&
              requestedStatus != 'active' &&
              requestedStatus != 'completed');
      if (hasMetaChanges) {
        final updated = current.copyWith(
          title: body['title']?.toString(),
          status:
              (requestedStatus != null &&
                  requestedStatus != 'paused' &&
                  requestedStatus != 'active' &&
                  requestedStatus != 'completed')
              ? requestedStatus
              : current.status,
          notes: body['notes']?.toString(),
          ballUsed: body['ballUsed']?.toString(),
          incrementStep: (body['incrementStep'] as num?)?.toInt(),
          updatedAt: DateTime.now().toUtc(),
        );
        await shinyHuntProvider.updateHunt(updated);
        result = updated;
      } else {
        result = current;
      }
    });
    return result != null ? _enrichHuntJson(result!) : null;
  }

  @override
  Future<bool> deleteShinyHunt(String id) async {
    await shinyHuntProvider.initialized;
    if (shinyHuntProvider.getHuntById(id) == null) return false;
    await _runSuppressedHunt(() async {
      await shinyHuntProvider.deleteHunt(id);
    });
    return true;
  }

  @override
  Future<Map<String, dynamic>?> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  }) async {
    await shinyHuntProvider.initialized;
    final trimmedInstance = instanceId?.trim();
    final hasInstance = trimmedInstance != null && trimmedInstance.isNotEmpty;
    final ShinyHunt? target;
    if (huntId != null && huntId.trim().isNotEmpty) {
      target = shinyHuntProvider.getHuntById(huntId.trim());
    } else {
      final active = shinyHuntProvider.activeHunts;
      if (active.length > 1) {
        if (hasInstance) {
          target = resolveShinyHuntByInstanceId(active, trimmedInstance);
        } else {
          throw StateError(
            'Multiple active shiny hunts found. Specify huntId (--id): ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
          );
        }
      } else {
        target = active.firstOrNull;
      }
    }
    if (target == null) return null;
    final resolved = target;
    await _runSuppressedHunt(() async {
      if (step < 0) {
        shinyHuntProvider.decrementAuto(resolved.id, delta: step.abs());
      } else {
        shinyHuntProvider.incrementAuto(
          resolved.id,
          delta: step,
          resumeIfPaused: true,
        );
      }
    });
    final json = shinyHuntProvider.getHuntById(resolved.id)?.toJson();
    if (json == null) return null;
    if (hasInstance) {
      return {...json, 'instanceId': trimmedInstance};
    }
    return json;
  }

  @override
  Future<Map<String, dynamic>?> addShinyPhase({
    required String huntId,
    int? caughtPokemonId,
    String? caughtPokemonName,
    String? caughtFormName,
    String? caughtGender,
    bool removeFromTargetForms = false,
    int? encounters,
    bool caught = false,
  }) async {
    await shinyHuntProvider.initialized;
    final ShinyHunt? target;
    final trimmedId = huntId.trim();
    if (trimmedId.isNotEmpty) {
      target = shinyHuntProvider.getHuntById(trimmedId);
    } else {
      final active = shinyHuntProvider.activeHunts;
      if (active.length > 1) {
        throw StateError(
          'Multiple active shiny hunts found. Specify huntId (--id): ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
        );
      }
      target = active.firstOrNull;
    }
    if (target == null) return null;
    final resolved = target;
    var effectiveName = caughtPokemonName?.trim() ?? '';
    if (effectiveName.isEmpty && caughtPokemonId != null) {
      await dexProvider.initialized;
      final species = dexProvider.allPokemon
          .where((p) => p.id == caughtPokemonId)
          .firstOrNull;
      if (species != null) {
        final localized = species
            .getName(settingsProvider.effectivePokemonLanguage)
            .trim();
        if (localized.isNotEmpty) {
          effectiveName = localized;
        }
      }
    }
    if (effectiveName.isEmpty) {
      effectiveName = 'Phase Shiny';
    }
    final trimmedFormName = caughtFormName?.trim();
    final effectiveFormName =
        (trimmedFormName != null && trimmedFormName.isNotEmpty)
            ? trimmedFormName
            : null;
    await _runSuppressedHunt(() async {
      await shinyHuntProvider.recordPhaseShiny(
        resolved.id,
        caughtPokemonId: caughtPokemonId,
        caughtPokemonName: effectiveName,
        caughtFormName: effectiveFormName,
        caughtGender: caughtGender,
        removeFromTargetForms: removeFromTargetForms,
        encounters: encounters,
      );
      final targetDexId = resolved.targetDexId?.trim();
      if (caught &&
          caughtPokemonId != null &&
          targetDexId != null &&
          targetDexId.isNotEmpty) {
        final uid = effectiveFormName != null
            ? '${caughtPokemonId}_$effectiveFormName'
            : '$caughtPokemonId';
        await _runSuppressedDex(() async {
          await dexProvider.markPokemonCaughtAndShiny(
            targetDexId,
            uid,
          );
        });
      }
    });
    final updated = shinyHuntProvider.getHuntById(resolved.id);
    return updated != null ? _enrichHuntJson(updated) : null;
  }

  @override
  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) async {
    await dexProvider.initialized;
    await shinyHuntProvider.initialized;
    if (format == 'xlsx') {
      final bytes = XlsxExporter.buildBackupWorkbook(
        dexes: dexProvider.userDexes,
        hunts: shinyHuntProvider.hunts,
        caughtCountResolver: dexProvider.getCaughtCount,
        includeMetadata: includeMetadata,
      );
      return {
        'format': 'xlsx',
        'encoding': 'base64',
        'content': base64Encode(bytes),
      };
    }
    if (format == 'csv') {
      return {
        'format': 'csv',
        'content': CsvExporter.buildDexSummaryCsv(
          dexes: dexProvider.userDexes,
          caughtCountResolver: dexProvider.getCaughtCount,
        ),
      };
    }
    return {
      'format': 'json',
      'dexes': dexProvider.userDexes.map((d) => d.toJson()).toList(),
      'folders': dexProvider.folders.map((f) => f.toJson()).toList(),
      'structure': dexProvider.structure,
      'shiny_hunts': shinyHuntProvider.hunts.map((h) => h.toMap()).toList(),
    };
  }

  @override
  Future<Map<String, dynamic>> triggerSync() async {
    await dexProvider.syncCoordinator.executeSilentUpload(
      bypassAutoSyncGate: true,
    );
    return {'synced': true};
  }

  @override
  Future<Map<String, dynamic>> getSettings() async => {
    'uiLanguage': settingsProvider.currentLanguage,
    'pokemonLanguage': settingsProvider.pokemonLanguage,
    'effectivePokemonLanguage': settingsProvider.effectivePokemonLanguage,
  };

  @override
  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> body) async {
    await _runSuppressedSettings(() async {
      final uiLang = body['uiLanguage']?.toString();
      if (uiLang != null && uiLang.isNotEmpty) {
        settingsProvider.setLanguage(uiLang);
      }
      final pokeLang = body['pokemonLanguage']?.toString();
      if (pokeLang != null && pokeLang.isNotEmpty) {
        settingsProvider.setPokemonLanguage(pokeLang);
      }
    });
    return getSettings();
  }

  static const Map<String, Map<String, double>> _defensiveChart = {
    'normal': {'fighting': 2.0, 'ghost': 0.0},
    'fire': {'water': 2.0, 'ground': 2.0, 'rock': 2.0, 'fire': 0.5, 'grass': 0.5, 'ice': 0.5, 'bug': 0.5, 'steel': 0.5, 'fairy': 0.5},
    'water': {'electric': 2.0, 'grass': 2.0, 'fire': 0.5, 'water': 0.5, 'ice': 0.5, 'steel': 0.5},
    'electric': {'ground': 2.0, 'electric': 0.5, 'flying': 0.5, 'steel': 0.5},
    'grass': {'fire': 2.0, 'ice': 2.0, 'poison': 2.0, 'flying': 2.0, 'bug': 2.0, 'water': 0.5, 'electric': 0.5, 'grass': 0.5, 'ground': 0.5},
    'ice': {'fire': 2.0, 'fighting': 2.0, 'rock': 2.0, 'steel': 2.0, 'ice': 0.5},
    'fighting': {'flying': 2.0, 'psychic': 2.0, 'fairy': 2.0, 'bug': 0.5, 'rock': 0.5, 'dark': 0.5},
    'poison': {'ground': 2.0, 'psychic': 2.0, 'grass': 0.5, 'fighting': 0.5, 'poison': 0.5, 'bug': 0.5, 'fairy': 0.5},
    'ground': {'water': 2.0, 'grass': 2.0, 'ice': 2.0, 'poison': 0.5, 'rock': 0.5, 'electric': 0.0},
    'flying': {'electric': 2.0, 'ice': 2.0, 'rock': 2.0, 'grass': 0.5, 'fighting': 0.5, 'bug': 0.5, 'ground': 0.0},
    'psychic': {'bug': 2.0, 'ghost': 2.0, 'dark': 2.0, 'fighting': 0.5, 'psychic': 0.5},
    'bug': {'fire': 2.0, 'flying': 2.0, 'rock': 2.0, 'grass': 0.5, 'fighting': 0.5, 'ground': 0.5},
    'rock': {'water': 2.0, 'grass': 2.0, 'fighting': 2.0, 'ground': 2.0, 'steel': 2.0, 'normal': 0.5, 'fire': 0.5, 'poison': 0.5, 'flying': 0.5},
    'ghost': {'ghost': 2.0, 'dark': 2.0, 'poison': 0.5, 'bug': 0.5, 'normal': 0.0, 'fighting': 0.0},
    'dragon': {'ice': 2.0, 'dragon': 2.0, 'fairy': 2.0, 'fire': 0.5, 'water': 0.5, 'electric': 0.5, 'grass': 0.5},
    'dark': {'fighting': 2.0, 'bug': 2.0, 'fairy': 2.0, 'ghost': 0.5, 'dark': 0.5, 'psychic': 0.0},
    'steel': {'fire': 2.0, 'fighting': 2.0, 'ground': 2.0, 'normal': 0.5, 'grass': 0.5, 'ice': 0.5, 'flying': 0.5, 'psychic': 0.5, 'bug': 0.5, 'rock': 0.5, 'dragon': 0.5, 'steel': 0.5, 'fairy': 0.5, 'poison': 0.0},
    'fairy': {'poison': 2.0, 'steel': 2.0, 'fighting': 0.5, 'bug': 0.5, 'dark': 0.5, 'dragon': 0.0},
  };

  static Map<String, List<String>> _computeWeaknesses(List<String> types) {
    final mults = <String, double>{};
    for (final rawType in types) {
      final t = rawType.trim().toLowerCase();
      final chart = _defensiveChart[t];
      if (chart == null) continue;
      chart.forEach((atk, factor) {
        mults[atk] = (mults[atk] ?? 1.0) * factor;
      });
    }
    final fourX = <String>[];
    final twoX = <String>[];
    mults.forEach((atk, val) {
      if (val >= 3.9) {
        fourX.add(atk);
      } else if (val >= 1.9) {
        twoX.add(atk);
      }
    });
    fourX.sort();
    twoX.sort();
    return {'4x': fourX, '2x': twoX};
  }

  @override
  Future<Map<String, dynamic>> getTrackerStatus() async {
    final svc = DesktopTrackerService.instance;
    final rawEvents = svc.activeFocusEventsNotifier.value.isNotEmpty
        ? svc.activeFocusEventsNotifier.value
        : (svc.latestEventNotifier.value != null ? [svc.latestEventNotifier.value!] : const <ScannerEvent>[]);

    List<Pokemon> catalog = const [];
    List<UserDex> dexes = const [];
    try {
      catalog = dexProvider.allPokemon;
    } catch (_) {}
    try {
      dexes = dexProvider.userDexes;
    } catch (_) {}
    final pokemonById = <int, Pokemon>{for (final p in catalog) p.id: p};
    final activeDex = (svc.activeDexId != null && svc.activeDexId!.isNotEmpty)
        ? dexes.where((d) => d.id == svc.activeDexId).firstOrNull ?? dexes.firstOrNull
        : dexes.firstOrNull;

    final focusEnemies = rawEvents
        .where((e) => e.pokemonId != null && e.pokemonId! > 0)
        .map((e) {
          final pid = e.pokemonId!;
          final poke = pokemonById[pid];
          final types = poke != null && poke.forms.isNotEmpty
              ? poke.forms.first.types
              : const <String>[];
          final isCaught = activeDex != null &&
              DexLogicHelper.isPokemonCaught(activeDex, '$pid');
          return {
            'pokemonId': pid,
            'pokemonName': e.matchedName,
            'shiny': e.isShiny,
            'inactive': e.isInactive,
            'types': types,
            'weaknesses': _computeWeaknesses(types),
            'captureRate': poke?.captureRate,
            'isCaught': isCaught,
          };
        })
        .toList();
    return {
      'running': svc.isTrackingActive,
      'paused': svc.isPausedNotifier.value,
      'activeDexId': svc.activeDexId,
      'window': svc.activeWindowNotifier.value?.title,
      'focusEnemies': focusEnemies,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listTrackerWindows() async {
    final windows = await WindowDetector().getOpenWindowsAsync();
    return windows
        .map(
          (w) => {
            'id': w.id,
            'hwnd': w.hwnd,
            'title': w.title,
            'processName': w.processName,
            'emulatorType': w.emulatorType.name,
          },
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>> startTracker(Map<String, dynamic> body) async {
    final svc = DesktopTrackerService.instance;
    if (svc.isTrackingActive) {
      if (svc.isPaused) {
        await svc.togglePause();
        return {
          'running': svc.isTrackingActive,
          'paused': svc.isPaused,
          'resumed': true,
          'window': svc.activeWindowNotifier.value?.title,
        };
      }
      throw const ApiHttpException(
        HttpStatus.conflict,
        'Desktop Tracker is already running.',
        extra: {'running': true, 'paused': false},
      );
    }
    throw const ApiHttpException(
      HttpStatus.notImplemented,
      'Cold-starting the Desktop Tracker via API is not supported. Start a session in the Desktop Tracker screen first (paused sessions can be resumed via this endpoint).',
      extra: {'running': false},
    );
  }

  @override
  Future<Map<String, dynamic>> stopTracker() async {
    await DesktopTrackerService.instance.stopTracking();
    return {'running': false};
  }

  @override
  Future<Map<String, dynamic>> pushTrackerFocus(Map<String, dynamic> body) async {
    await dexProvider.initialized;
    final rawEnemies = body['enemies'] as List? ?? const [];
    final battleType = body['battleType']?.toString().trim().isNotEmpty == true
        ? body['battleType'].toString().trim()
        : 'single';
    final rawInstanceId = body['instanceId']?.toString().trim();
    final instanceId =
        (rawInstanceId != null && rawInstanceId.isNotEmpty) ? rawInstanceId : null;
    int? instanceIndex;
    if (instanceId != null) {
      final match = RegExp(r'(\d+)').firstMatch(instanceId);
      final parsed = match != null ? int.tryParse(match.group(1)!) : null;
      if (parsed != null && parsed > 0) {
        instanceIndex = parsed;
      }
    }
    final lang = settingsProvider.effectivePokemonLanguage;
    final pokemonById = <int, Pokemon>{
      for (final p in dexProvider.allPokemon) p.id: p,
    };
    final now = DateTime.now();
    final events = <ScannerEvent>[];
    final echoed = <Map<String, dynamic>>[];

    for (final item in rawEnemies.take(5)) {
      if (item is! Map) continue;
      final pid = item['pokemonId'];
      if (pid is! int || pid <= 0) continue;
      final isShiny = item['shiny'] == true;
      final isInactive = item['inactive'] == true;
      final pokemon = pokemonById[pid];
      final name = pokemon != null ? pokemon.getName(lang) : '#$pid';

      events.add(
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: pid,
          matchedName: name,
          rawText: instanceId != null
              ? 'lua_tracker:$battleType:$instanceId'
              : 'lua_tracker:$battleType',
          isShiny: isShiny,
          isInactive: isInactive,
          instanceIndex: instanceIndex,
          confidence: 1.0,
          timestamp: now,
          languageCode: lang,
        ),
      );
      echoed.add({
        'pokemonId': pid,
        'pokemonName': name,
        'shiny': isShiny,
        'inactive': isInactive,
      });
    }

    DesktopTrackerService.instance.applyExternalFocus(events: events);
    return {
      'ok': true,
      'count': events.length,
      'battleType': battleType,
      'instanceId': ?instanceId,
      'enemies': echoed,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listEvents({
    Map<String, String>? query,
  }) async {
    final q = query ?? const {};
    final gen = int.tryParse(q['generation'] ?? '');
    final pid = int.tryParse(q['pokemon_id'] ?? '');
    final region = q['region'];
    final category = q['category'];
    final type = q['type'];
    final lifecycle = q['lifecycle'];
    final search = q['q'];

    return dexProvider.eventDistributions
        .where(
          (ev) => ev.matchesFilters(
            regions: region != null && region.isNotEmpty ? [region] : null,
            categories: category != null && category.isNotEmpty ? [category] : null,
            types: type != null && type.isNotEmpty ? [type] : null,
            lifecycles: lifecycle != null && lifecycle.isNotEmpty ? [lifecycle] : null,
            generationFilter: gen,
            pokemonIdFilter: pid,
            searchQuery: search,
          ),
        )
        .map((e) => e.toJson())
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>?> getEventById(String eventId) async {
    for (final ev in dexProvider.eventDistributions) {
      if (ev.eventId == eventId) return ev.toJson();
    }
    return null;
  }

  @override
  Future<List<Map<String, dynamic>>> listEventInstances(
    String dexId, {
    String? eventId,
  }) async {
    return dexProvider
        .getEventInstancesForDex(dexId)
        .where((i) => eventId == null || eventId.isEmpty || i.eventId == eventId)
        .map((i) => i.toJson())
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>> createEventInstance(
    String dexId,
    Map<String, dynamic> body,
  ) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final instance = EventInstance.fromMap({
      ...body,
      'id': (body['id']?.toString().isNotEmpty == true)
          ? body['id'].toString()
          : const Uuid().v4(),
      'dex_id': dexId,
      'event_id': body['event_id'] ?? body['eventId'] ?? '',
      'created_at': now,
      'updated_at': now,
    });
    await _runSuppressedDex(() => dexProvider.saveEventInstanceAndSync(instance));
    return instance.toJson();
  }

  @override
  Future<Map<String, dynamic>?> updateEventInstance(
    String dexId,
    String instanceId,
    Map<String, dynamic> body,
  ) async {
    final existing = dexProvider
        .getEventInstancesForDex(dexId)
        .where((i) => i.id == instanceId)
        .firstOrNull;
    if (existing == null) return null;
    final updated = EventInstance.fromMap({
      ...existing.toMap(),
      ...body,
      'id': existing.id,
      'dex_id': dexId,
      'event_id': body['event_id'] ?? body['eventId'] ?? existing.eventId,
      'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await _runSuppressedDex(() => dexProvider.saveEventInstanceAndSync(updated));
    return updated.toJson();
  }

  @override
  Future<bool> deleteEventInstance(String dexId, String instanceId) async {
    final exists = dexProvider
        .getEventInstancesForDex(dexId)
        .any((i) => i.id == instanceId);
    if (!exists) return false;
    await _runSuppressedDex(
      () => dexProvider.deleteEventInstanceAndSync(dexId, instanceId),
    );
    return true;
  }
}
