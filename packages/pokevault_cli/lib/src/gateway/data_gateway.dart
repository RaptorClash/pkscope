import 'package:pokevault_core/pokevault_core.dart';
import 'package:uuid/uuid.dart';

/// Unified data access abstraction for CLI & TUI.
///
/// Automatically uses the authenticated Live REST API when the GUI is running
/// (so GUI and open TUIs update instantly), and seamlessly falls back to direct
/// SQLite WAL access when the GUI is closed or `--offline` is requested.
class DataGateway {
  final String databaseDirectory;
  final PokeVaultApiClient? apiClient;
  final CoreDatabaseService? dbService;

  DataGateway._({
    required this.databaseDirectory,
    this.apiClient,
    this.dbService,
  });

  bool get isLive => apiClient != null;

  static Future<DataGateway> open({
    String? databaseDirectory,
    bool forceOffline = false,
  }) async {
    final dbDir = CoreDatabasePathHelper.resolveDatabaseDirectory(
      overrideDirectory: databaseDirectory,
    );

    if (!forceOffline) {
      final client = await PokeVaultApiClient.discover(
        databaseDirectory: dbDir,
      );
      if (client != null) {
        return DataGateway._(databaseDirectory: dbDir, apiClient: client);
      }
    }

    final db = CoreDatabaseService(databaseDirectory: dbDir);
    return DataGateway._(databaseDirectory: dbDir, dbService: db);
  }

  CoreDatabaseService get _db =>
      dbService ?? (throw StateError('Direct SQLite service not initialized'));

  Future<Map<String, dynamic>> getStatus() async {
    if (isLive) {
      final s = await apiClient!.getStatus();
      return {'mode': 'live', ...s};
    }
    final dexes = await _db.userDexDao.getAllUserDexes();
    final hunts = await _db.shinyHuntDao.getAllShinyHunts();
    final cfg = await CliConfig.loadFromDirectory(databaseDirectory);
    return {
      'mode': 'direct-sqlite-wal',
      'app': AppIdentity.appName,
      'version': AppIdentity.appVersion,
      'databaseDirectory': databaseDirectory,
      'uiLanguage': cfg.uiLanguage,
      'pokemonLanguage': cfg.pokemonLanguage,
      'dexCount': dexes.length,
      'activeHuntCount': hunts.where((h) => h.isActive).length,
      'trackerRunning': false,
    };
  }

  Future<List<Map<String, dynamic>>> listDexes() async {
    if (isLive) return apiClient!.listDexes();
    final dexes = await _db.userDexDao.getAllUserDexes();
    return dexes.map((d) => d.toJson()).toList();
  }

  Future<Map<String, dynamic>> createDex({
    required String title,
    required String region,
    bool includeGenders = false,
    bool includeRegional = false,
    bool includeMega = false,
    bool includeGMax = false,
    bool includeOther = false,
    bool isShinyDex = false,
  }) async {
    if (isLive) {
      return apiClient!.createDex({
        'title': title,
        'region': region,
        'includeGenders': includeGenders,
        'includeRegional': includeRegional,
        'includeMega': includeMega,
        'includeGMax': includeGMax,
        'includeOther': includeOther,
        'isShinyDex': isShinyDex,
      });
    }
    final dex = UserDex(
      id: const Uuid().v4(),
      title: title,
      region: region,
      includeGenders: includeGenders,
      includeRegional: includeRegional,
      includeMega: includeMega,
      includeGMax: includeGMax,
      includeOther: includeOther,
      isShinyDex: isShinyDex,
    );
    await _db.userDexDao.saveUserDex(dex);
    final structure = await _db.userDexDao.getStructure();
    structure.putIfAbsent('root', () => []).add(dex.id);
    await _db.userDexDao.saveStructure(structure);
    return dex.toJson();
  }

  Future<Map<String, dynamic>> renameDex(String dexId, String newTitle) async {
    if (isLive) return apiClient!.updateDex(dexId, {'title': newTitle});
    final dexes = await _db.userDexDao.getAllUserDexes();
    final existing = dexes.where((d) => d.id == dexId).firstOrNull;
    if (existing == null) throw StateError('Dex "$dexId" not found.');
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
    await _db.userDexDao.saveUserDex(updated);
    return updated.toJson();
  }

  Future<void> deleteDex(String dexId) async {
    if (isLive) {
      await apiClient!.deleteDex(dexId);
      return;
    }
    final dexes = await _db.userDexDao.getAllUserDexes();
    if (!dexes.any((d) => d.id == dexId)) {
      throw StateError('Dex "$dexId" not found.');
    }
    await _db.userDexDao.deleteUserDex(dexId);
  }

  Future<Map<String, dynamic>> showDex(String dexId) async {
    if (isLive) return apiClient!.getDexEntries(dexId);
    final dexes = await _db.userDexDao.getAllUserDexes();
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) throw StateError('Dex "$dexId" not found.');
    return {'dex': dex.toJson(), 'caughtCount': dex.caughtIds.length, 'shinyCount': dex.shinyIds.length};
  }

  Future<Map<String, dynamic>> listFolders() async {
    if (isLive) return apiClient!.listFolders();
    final folders = await _db.userDexDao.getAllFolders();
    final structure = await _db.userDexDao.getStructure();
    return {
      'folders': folders.map((f) => f.toJson()).toList(),
      'structure': structure,
    };
  }

  Future<Map<String, dynamic>> createFolder(String title) async {
    if (isLive) return apiClient!.createFolder(title);
    final folder = DexFolder(id: 'folder_${const Uuid().v4()}', title: title);
    await _db.userDexDao.saveFolder(folder);
    final structure = await _db.userDexDao.getStructure();
    structure.putIfAbsent('root', () => []).add(folder.id);
    await _db.userDexDao.saveStructure(structure);
    return folder.toJson();
  }

  Future<void> deleteFolder(String folderId, {bool recursive = false}) async {
    if (isLive) {
      await apiClient!.deleteFolder(folderId, recursive: recursive);
      return;
    }
    await _db.userDexDao.deleteFolder(folderId, recursive: recursive);
  }

  Future<List<Map<String, dynamic>>> searchPokemon(String query) async {
    if (isLive) return apiClient!.searchPokemon(query);
    final cfg = await CliConfig.loadFromDirectory(databaseDirectory);
    final lang = CoreI18n.resolveEffectivePokemonLanguage(
      cfg.uiLanguage,
      cfg.pokemonLanguage,
    );
    final found = await _db.searchPokemon(query);
    return found
        .map(
          (p) => {
            'id': p.id,
            'name': p.getName(lang),
            'nameDe': p.nameDe,
            'nameEn': p.nameEn,
            'names': p.names,
            'captureRate': p.captureRate,
            'eggGroups': p.eggGroups,
          },
        )
        .toList();
  }

  Future<Pokemon> resolveSinglePokemon(String token) async {
    if (isLive) {
      final apiResults = await apiClient!.searchPokemon(token);
      if (apiResults.isEmpty) {
        throw StateError('Unknown Pokémon "$token".');
      }
      final parsed = apiResults.map(_pokemonFromApiMap).toList();
      final normToken = token.replaceFirst('#', '').trim().toLowerCase();
      final exact = parsed
          .where(
            (p) =>
                '${p.id}' == normToken ||
                p.names.values.any((n) => n.toLowerCase() == normToken),
          )
          .firstOrNull;
      return exact ?? parsed.first;
    }

    final results = await _db.searchPokemon(token, limit: 10);
    if (results.isEmpty) {
      throw StateError('Unknown Pokémon "$token".');
    }
    final exact = results
        .where(
          (p) =>
              '${p.id}' == token.replaceFirst('#', '').trim() ||
              p.names.values.any(
                (n) => n.toLowerCase() == token.trim().toLowerCase(),
              ),
        )
        .firstOrNull;
    return exact ?? results.first;
  }

  static Pokemon _pokemonFromApiMap(Map<String, dynamic> m) {
    final rawNames = m['names'];
    final names = <String, String>{};
    if (rawNames is Map) {
      for (final entry in rawNames.entries) {
        names[entry.key.toString()] = entry.value.toString();
      }
    }
    final nameDe = m['nameDe']?.toString() ?? m['name']?.toString() ?? '';
    final nameEn = m['nameEn']?.toString() ?? m['name']?.toString() ?? '';
    if (nameDe.isNotEmpty) names.putIfAbsent('de', () => nameDe);
    if (nameEn.isNotEmpty) names.putIfAbsent('en', () => nameEn);
    final rawEgg = m['eggGroups'];
    final eggGroups = rawEgg is List
        ? rawEgg.map((e) => e.toString()).toList()
        : const <String>[];
    return Pokemon(
      id: (m['id'] as num?)?.toInt() ?? 0,
      nameDe: nameDe,
      nameEn: nameEn,
      names: names,
      hasGenderDifferences: (m['hasGenderDifferences'] as bool?) ?? false,
      genderRate: (m['genderRate'] as num?)?.toInt() ?? -1,
      captureRate: (m['captureRate'] as num?)?.toInt() ?? 45,
      evolutionChainId: (m['evolutionChainId'] as num?)?.toInt() ?? 0,
      eggGroups: eggGroups,
      weight: (m['weight'] as num?)?.toDouble() ?? 0.0,
      speed: (m['speed'] as num?)?.toInt() ?? 0,
      forms: const [],
    );
  }

  Future<List<Pokemon>> loadCatalogForCalc() async {
    return _db.pokemonDao.getAllPokemon();
  }

  Future<Map<String, dynamic>> markPokemon({
    required String dexId,
    required String pokemonToken,
    bool? caught,
    bool? shiny,
    bool? alpha,
    String form = 'normal',
    String? gender,
  }) async {
    final poke = await resolveSinglePokemon(pokemonToken);
    final uniqueId = gender != null && gender.isNotEmpty
        ? '${poke.id}_${form}_$gender'
        : (form == 'normal' ? '${poke.id}' : '${poke.id}_$form');

    if (isLive) {
      return apiClient!.markPokemon({
        'dexId': dexId,
        'pokemonId': poke.id,
        'uniqueId': uniqueId,
        'form': form,
        'gender': ?gender,
        'caught': ?caught,
        'shiny': ?shiny,
        'alpha': ?alpha,
      });
    }

    final dexes = await _db.userDexDao.getAllUserDexes();
    if (!dexes.any((d) => d.id == dexId)) {
      throw StateError('Dex "$dexId" not found.');
    }

    await _db.userDexDao.savePokemonStatus(
      dexId,
      uniqueId,
      isCaught: caught,
      isShiny: shiny,
      isAlpha: alpha,
    );

    final refreshed = (await _db.userDexDao.getAllUserDexes())
        .where((d) => d.id == dexId)
        .first;
    return {
      'dexId': dexId,
      'pokemonId': poke.id,
      'uniqueId': uniqueId,
      'isCaught': refreshed.caughtIds.contains(uniqueId),
      'isShiny': refreshed.shinyIds.contains(uniqueId),
      'isAlpha': refreshed.alphaIds.contains(uniqueId),
    };
  }

  Future<List<Map<String, dynamic>>> listShinyHunts() async {
    if (isLive) return apiClient!.listShinyHunts();
    final hunts = await _db.shinyHuntDao.getAllShinyHunts();
    return hunts.map((h) => h.toJson()).toList();
  }

  Future<Map<String, dynamic>> createShinyHunt({
    required String pokemonToken,
    String? title,
    String game = 'Scarlet',
    double generation = 9.0,
    String method = 'Wild',
    double baseOdds = 4096.0,
    bool charm = false,
    int step = 1,
  }) async {
    final poke = await resolveSinglePokemon(pokemonToken);
    final cfg = await CliConfig.loadFromDirectory(databaseDirectory);
    final lang = CoreI18n.resolveEffectivePokemonLanguage(
      cfg.uiLanguage,
      cfg.pokemonLanguage,
    );
    final name = poke.getName(lang);
    final finalTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : '$name Hunt';

    if (isLive) {
      return apiClient!.createShinyHunt({
        'title': finalTitle,
        'pokemonId': poke.id,
        'pokemonName': name,
        'game': game,
        'generation': generation,
        'method': method,
        'baseOdds': baseOdds,
        'hasShinyCharm': charm,
        'incrementStep': step,
      });
    }

    final now = DateTime.now().toUtc();
    final hunt = ShinyHunt(
      id: const Uuid().v4(),
      title: finalTitle,
      pokemonId: poke.id,
      pokemonName: name,
      game: game,
      generation: generation,
      method: method,
      hasShinyCharm: charm,
      baseOdds: baseOdds,
      incrementStep: step,
      createdAt: now,
      updatedAt: now,
    );
    await _db.shinyHuntDao.saveShinyHunt(hunt);
    return hunt.toJson();
  }

  Future<Map<String, dynamic>> incrementShinyHunt({
    String? huntId,
    String? instanceId,
    int step = 1,
  }) async {
    if (isLive) {
      return apiClient!.incrementShinyHunt(
        huntId: huntId,
        instanceId: instanceId,
        step: step,
      );
    }
    final hunts = await _db.shinyHuntDao.getAllShinyHunts();
    final ShinyHunt? target;
    if (huntId != null && huntId.trim().isNotEmpty) {
      target = hunts.where((h) => h.id == huntId.trim()).firstOrNull;
    } else {
      final active = hunts.where((h) => h.isActive).toList();
      if (active.length > 1) {
        throw StateError(
          'Multiple active shiny hunts found. Specify --id: ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
        );
      }
      target = active.firstOrNull;
    }
    if (target == null) throw StateError('No active Shiny Hunt found.');

    target.currentEncounters = (target.currentEncounters + step).clamp(
      0,
      9999999,
    );
    target.updatedAt = DateTime.now().toUtc();
    await _db.shinyHuntDao.saveShinyHunt(target);
    return target.toJson();
  }

  Future<Map<String, dynamic>> addShinyPhase({
    required String huntId,
    required String pokemonToken,
    int? encounters,
    bool caught = false,
  }) async {
    int? pokeId;
    String pokeName = pokemonToken;
    try {
      final resolved = await resolveSinglePokemon(pokemonToken);
      pokeId = resolved.id;
      pokeName = resolved.nameEn;
    } catch (_) {}

    if (isLive) {
      return apiClient!.addShinyPhase(
        huntId: huntId,
        caughtPokemonId: pokeId,
        caughtPokemonName: pokeName,
        encounters: encounters,
        caught: caught,
      );
    }

    ShinyHunt? hunt;
    if (huntId.trim().isNotEmpty) {
      hunt = await _db.shinyHuntDao.getShinyHunt(huntId.trim());
    } else {
      final allHunts = await _db.shinyHuntDao.getAllShinyHunts();
      final active = allHunts.where((h) => h.isActive).toList();
      if (active.length > 1) {
        throw StateError(
          'Multiple active shiny hunts found. Specify --id: ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
        );
      }
      hunt = active.firstOrNull;
    }
    if (hunt == null) throw StateError('Shiny Hunt "$huntId" not found.');

    final phaseEnc = encounters ?? hunt.currentEncounters;
    hunt.phaseHistory.add(
      ShinyPhaseEntry(
        phaseNumber: hunt.phase,
        encounters: phaseEnc,
        caughtPokemonId: pokeId,
        caughtPokemonName: pokeName,
        completedAt: DateTime.now().toUtc(),
      ),
    );
    hunt.priorPhaseEncounters += phaseEnc;
    hunt.currentEncounters = 0;
    hunt.phase += 1;
    hunt.updatedAt = DateTime.now().toUtc();
    await _db.shinyHuntDao.saveShinyHunt(hunt);
    return hunt.toJson();
  }

  Future<Map<String, dynamic>> completeShinyHunt(String huntId) async {
    if (isLive) {
      return apiClient!.updateShinyHunt(huntId, {'status': 'completed'});
    }
    ShinyHunt? hunt;
    if (huntId.trim().isNotEmpty) {
      hunt = await _db.shinyHuntDao.getShinyHunt(huntId.trim());
    } else {
      final allHunts = await _db.shinyHuntDao.getAllShinyHunts();
      final active = allHunts.where((h) => h.isActive).toList();
      if (active.length > 1) {
        throw StateError(
          'Multiple active shiny hunts found. Specify --id: ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
        );
      }
      hunt = active.firstOrNull;
    }
    if (hunt == null) throw StateError('Shiny Hunt "$huntId" not found.');
    hunt.status = 'completed';
    hunt.completedAt = DateTime.now().toUtc();
    hunt.updatedAt = DateTime.now().toUtc();
    await _db.shinyHuntDao.saveShinyHunt(hunt);
    return hunt.toJson();
  }

  Future<void> deleteShinyHunt(String huntId) async {
    if (isLive) {
      await apiClient!.deleteShinyHunt(huntId);
      return;
    }
    await _db.shinyHuntDao.deleteShinyHunt(huntId);
  }

  Future<Map<String, dynamic>> exportData({String format = 'json'}) async {
    if (isLive) return apiClient!.exportData(format: format);
    final dexes = await _db.userDexDao.getAllUserDexes();
    final folders = await _db.userDexDao.getAllFolders();
    final structure = await _db.userDexDao.getStructure();
    final hunts = await _db.shinyHuntDao.getAllShinyHunts();
    if (format == 'csv') {
      final buf = StringBuffer('dex_id,title,region,caught_count,shiny_count\n');
      for (final d in dexes) {
        final safeTitle = d.title.replaceAll('"', '""');
        buf.writeln(
          '${d.id},"$safeTitle",${d.region},${d.caughtIds.length},${d.shinyIds.length}',
        );
      }
      return {'format': 'csv', 'content': buf.toString()};
    }
    return {
      'format': 'json',
      'dexes': dexes.map((d) => d.toJson()).toList(),
      'folders': folders.map((f) => f.toJson()).toList(),
      'structure': structure,
      'shiny_hunts': hunts.map((h) => h.toMap()).toList(),
    };
  }

  Future<Map<String, dynamic>> triggerSync() async {
    if (!isLive) {
      throw StateError(
        'Cloud sync requires the running desktop GUI session (Google OAuth2). Start "${AppIdentity.cliCommand} gui" first.',
      );
    }
    return apiClient!.triggerSync();
  }

  Future<Map<String, dynamic>> getTrackerStatus() async {
    if (!isLive) {
      return {'running': false, 'note': 'GUI not running'};
    }
    return apiClient!.getTrackerStatus();
  }

  Future<Map<String, dynamic>> listTrackerWindows() async {
    if (!isLive) {
      throw StateError('Listing capture windows requires the running desktop GUI.');
    }
    return apiClient!.listTrackerWindows();
  }

  Future<Map<String, dynamic>> startTracker({String? window}) async {
    if (!isLive) {
      throw StateError('Starting desktop tracker requires the running desktop GUI.');
    }
    return apiClient!.startTracker({'window': ?window});
  }

  Future<Map<String, dynamic>> stopTracker() async {
    if (!isLive) {
      return {'running': false};
    }
    return apiClient!.stopTracker();
  }

  Future<void> close() async {
    apiClient?.close();
    await dbService?.close();
  }
}
