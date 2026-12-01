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
    final db = await _db.userDatabase;
    await db.transaction((txn) async {
      await _db.userDexDao.saveUserDex(dex, executor: txn);
      final structure = await _db.userDexDao.getStructure(executor: txn);
      structure.putIfAbsent('root', () => []).add(dex.id);
      await _db.userDexDao.saveStructure(structure, executor: txn);
    });
    return dex.toJson();
  }

  Future<Map<String, dynamic>> renameDex(String dexId, String newTitle) async {
    if (isLive) return apiClient!.updateDex(dexId, {'title': newTitle});
    final dexes = await _db.userDexDao.getAllUserDexes();
    final existing = dexes.where((d) => d.id == dexId).firstOrNull;
    if (existing == null) throw StateError('Dex "$dexId" not found.');
    final updated = existing.copyWith(title: newTitle);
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
    if (isLive) {
      final data = await apiClient!.getDexEntries(dexId);
      final dex = (data['dex'] as Map?)?.cast<String, dynamic>() ?? const {};
      final entries = (data['entries'] as List?)
          ?.whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final caughtCount = entries != null
          ? entries.where((e) => e['isCaught'] == true).length
          : (dex['caughtIds'] as List?)?.length ?? 0;
      final shinyCount = entries != null
          ? entries.where((e) => e['isShiny'] == true).length
          : (dex['shinyIds'] as List?)?.length ?? 0;
      return {
        ...data,
        'caughtCount': caughtCount,
        'shinyCount': shinyCount,
      };
    }
    final dexes = await _db.userDexDao.getAllUserDexes();
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) throw StateError('Dex "$dexId" not found.');

    final species = await _loadDexSpecies(dex);
    final lang = await _resolvePokemonLanguage();
    final caughtSet = dex.caughtIds.toSet();
    final shinySet = dex.shinyIds.toSet();
    final alphaSet = dex.alphaIds.toSet();

    final entries = species.map((p) {
      final base = '${p.id}';
      final normal = '${p.id}_normal';
      return {
        'uniqueId': base,
        'pokemonId': p.id,
        'name': p.getName(lang),
        'isCaught': caughtSet.contains(base) || caughtSet.contains(normal),
        'isShiny': shinySet.contains(base) || shinySet.contains(normal),
        'isAlpha': alphaSet.contains(base) || alphaSet.contains(normal),
      };
    }).toList();

    return {
      'dex': dex.toJson(),
      'entries': entries,
      'caughtCount': dex.caughtIds.length,
      'shinyCount': dex.shinyIds.length,
    };
  }

  Future<List<Pokemon>> _loadDexSpecies(UserDex dex) async {
    try {
      final allPokemon = await _db.pokemonDao.getAllPokemon();
      final dexOrders = await _db.pokemonDao.getAllDexOrders();
      final order = dexOrders[dex.region];
      if (order == null || order.isEmpty) return allPokemon;
      final byId = {for (final p in allPokemon) p.id: p};
      return [
        for (final id in order) ?byId[id],
      ];
    } catch (_) {
      // Reference pokedex.sqlite may be absent in lightweight unit tests
      return const [];
    }
  }

  Future<String> _resolvePokemonLanguage() async {
    final cfg = await CliConfig.loadFromDirectory(databaseDirectory);
    return CoreI18n.resolveEffectivePokemonLanguage(
      cfg.uiLanguage,
      cfg.pokemonLanguage,
    );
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
    final db = await _db.userDatabase;
    await db.transaction((txn) async {
      await _db.userDexDao.saveFolder(folder, executor: txn);
      final structure = await _db.userDexDao.getStructure(executor: txn);
      structure.putIfAbsent('root', () => []).add(folder.id);
      await _db.userDexDao.saveStructure(structure, executor: txn);
    });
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

  Future<Map<String, dynamic>> getPokemonInfo(String token) async {
    final p = await resolveSinglePokemon(token);
    return {
      'id': p.id,
      'nameDe': p.nameDe,
      'nameEn': p.nameEn,
      'names': p.names,
      'captureRate': p.captureRate,
      'eggGroups': p.eggGroups,
      'weight': p.weight,
      'speed': p.speed,
      'genderRate': p.genderRate,
      'hasGenderDifferences': p.hasGenderDifferences,
    };
  }

  Future<Map<String, dynamic>> listMissingDexEntries(
    String dexId, {
    bool shiny = false,
    int limit = 50,
  }) async {
    if (isLive) {
      final data = await apiClient!.getDexEntries(dexId);
      final dex = (data['dex'] as Map?)?.cast<String, dynamic>() ?? const {};
      final entries = (data['entries'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final missing = entries
          .where((e) => shiny ? e['isShiny'] != true : e['isCaught'] != true)
          .toList();
      final capped = limit > 0 ? missing.take(limit).toList() : missing;
      return {
        'dexId': dexId,
        'title': dex['title'] ?? dexId,
        'shinyMode': shiny,
        'totalCount': entries.length,
        'presentCount': entries.length - missing.length,
        'missingCount': missing.length,
        'missing': capped
            .map(
              (e) => {
                'id': e['pokemonId'] ?? e['id'],
                'uniqueId': e['uniqueId'] ?? '${e['pokemonId'] ?? e['id']}',
                'name': e['name'] ?? '',
              },
            )
            .toList(),
      };
    }

    final dexes = await _db.userDexDao.getAllUserDexes();
    final dex = dexes.where((d) => d.id == dexId).firstOrNull;
    if (dex == null) throw StateError('Dex "$dexId" not found.');

    final allPokemon = await _db.pokemonDao.getAllPokemon();
    final dexOrders = await _db.pokemonDao.getAllDexOrders();
    final order = dexOrders[dex.region];
    final species = (order != null && order.isNotEmpty)
        ? [
            for (final id in order)
              ...allPokemon.where((p) => p.id == id),
          ]
        : allPokemon;

    final cfg = await CliConfig.loadFromDirectory(databaseDirectory);
    final lang = CoreI18n.resolveEffectivePokemonLanguage(
      cfg.uiLanguage,
      cfg.pokemonLanguage,
    );

    final set = (shiny ? dex.shinyIds : dex.caughtIds).toSet();
    final missing = <Map<String, dynamic>>[];
    for (final p in species) {
      final has = set.contains('${p.id}') || set.contains('${p.id}_normal');
      if (!has) {
        missing.add({
          'id': p.id,
          'uniqueId': '${p.id}',
          'name': p.getName(lang),
        });
      }
    }
    final capped = limit > 0 ? missing.take(limit).toList() : missing;
    return {
      'dexId': dex.id,
      'title': dex.title,
      'shinyMode': shiny,
      'totalCount': species.length,
      'presentCount': species.length - missing.length,
      'missingCount': missing.length,
      'missing': capped,
    };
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
    final uniqueId = buildPokemonUniqueId(
      pokemonId: poke.id,
      form: form,
      gender: gender,
      omitNormalSuffix: true,
    );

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

  Future<ShinyHunt> _resolveHunt(
    String? huntId, {
    String emptyActiveMessage = 'No active Shiny Hunt found.',
  }) async {
    final trimmed = huntId?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final hunt = await _db.shinyHuntDao.getShinyHunt(trimmed);
      if (hunt == null) {
        throw StateError('Shiny Hunt "$trimmed" not found.');
      }
      return hunt;
    }
    final allHunts = await _db.shinyHuntDao.getAllShinyHunts();
    final active = allHunts.where((h) => h.isActive).toList();
    if (active.length > 1) {
      throw StateError(
        'Multiple active shiny hunts found. Specify --id: ${active.map((h) => '${h.id} (${h.title})').join(', ')}',
      );
    }
    final target = active.firstOrNull;
    if (target == null) {
      throw StateError(emptyActiveMessage);
    }
    return target;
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
    final target = await _resolveHunt(huntId);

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

    final hunt = await _resolveHunt(
      huntId,
      emptyActiveMessage: 'Shiny Hunt "$huntId" not found.',
    );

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

  Future<Map<String, dynamic>> completeShinyHunt(String huntId) =>
      setShinyHuntStatus(huntId, 'completed');

  Future<Map<String, dynamic>> setShinyHuntStatus(
    String huntId,
    String status,
  ) async {
    if (isLive) {
      return apiClient!.updateShinyHunt(huntId, {'status': status});
    }
    final hunt = await _resolveHunt(
      huntId,
      emptyActiveMessage: 'Shiny Hunt "$huntId" not found.',
    );
    final now = DateTime.now().toUtc();
    hunt.status = status;
    if (status == 'completed') {
      hunt.completedAt = now;
    }
    hunt.updatedAt = now;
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
