import 'dart:convert';

import 'package:pkscope_core/pkscope_core.dart';
import 'package:uuid/uuid.dart';

/// Unified data access abstraction for CLI & TUI.
///
/// Automatically uses the authenticated Live REST API when the GUI is running
/// (so GUI and open TUIs update instantly), and seamlessly falls back to direct
/// SQLite WAL access when the GUI is closed or `--offline` is requested.
class DataGateway {
  final String databaseDirectory;
  final PKScopeApiClient? apiClient;
  final CoreDatabaseService? dbService;
  CoreDatabaseService? _catalogDbService;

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
      final client = await PKScopeApiClient.discover(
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
    bool includeEvents = false,
    List<String> eventRegions = const [],
    List<String> eventCategories = const [],
    List<String> eventTypes = const [],
    List<String> specialGames = const [],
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
        'includeEvents': includeEvents,
        'eventRegions': eventRegions,
        'eventCategories': eventCategories,
        'eventTypes': eventTypes,
        'specialGames': specialGames,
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
      includeEvents: includeEvents,
      eventRegions: eventRegions,
      eventCategories: eventCategories,
      eventTypes: eventTypes,
      specialGames: specialGames,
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
    final specialObtainables =
        (dex.region == 'trades_dex' || dex.region == 'gifts_dex')
            ? await _loadSpecialObtainables()
            : const <Map<String, dynamic>>[];
    final expanded = CoreDexEntryBuilder.buildEntries(
      dex,
      species,
      specialObtainables: specialObtainables,
      language: lang,
    );

    var caughtCount = 0;
    var shinyCount = 0;
    final entries = expanded.map((e) {
      final caught = e.isCaughtIn(dex);
      final shiny = e.isShinyIn(dex);
      final alpha = e.isAlphaIn(dex);
      if (caught) caughtCount++;
      if (shiny) shinyCount++;
      return {
        'uniqueId': e.uniqueId,
        'pokemonId': e.pokemon.id,
        'name': e.displayName(lang),
        'displaySuffix': e.displaySuffix,
        'types': e.types,
        'isCaught': caught,
        'isShiny': shiny,
        'isAlpha': alpha,
      };
    }).toList();

    return {
      'dex': dex.toJson(),
      'entries': entries,
      'caughtCount': species.isEmpty ? dex.caughtIds.length : caughtCount,
      'shinyCount': species.isEmpty ? dex.shinyIds.length : shinyCount,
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

  Future<List<Map<String, dynamic>>> _loadSpecialObtainables() async {
    try {
      return await _db.pokemonDao.getSpecialObtainables();
    } catch (_) {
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
            'weight': p.weight,
            'speed': p.speed,
            'genderRate': p.genderRate,
            'hasGenderDifferences': p.hasGenderDifferences,
            'evolutionChainId': p.evolutionChainId,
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

    final species = await _loadDexSpecies(dex);
    final lang = await _resolvePokemonLanguage();
    final specialObtainables =
        (dex.region == 'trades_dex' || dex.region == 'gifts_dex')
            ? await _loadSpecialObtainables()
            : const <Map<String, dynamic>>[];
    final expanded = CoreDexEntryBuilder.buildEntries(
      dex,
      species,
      specialObtainables: specialObtainables,
      language: lang,
    );

    final missing = <Map<String, dynamic>>[];
    for (final e in expanded) {
      final has = shiny ? e.isShinyIn(dex) : e.isCaughtIn(dex);
      if (!has) {
        missing.add({
          'id': e.pokemon.id,
          'uniqueId': e.uniqueId,
          'name': e.displayName(lang),
        });
      }
    }
    final capped = limit > 0 ? missing.take(limit).toList() : missing;
    return {
      'dexId': dex.id,
      'title': dex.title,
      'shinyMode': shiny,
      'totalCount': expanded.length,
      'presentCount': expanded.length - missing.length,
      'missingCount': missing.length,
      'missing': capped,
    };
  }

  Future<List<Pokemon>> loadCatalogForCalc() async {
    final db =
        dbService ??
        (_catalogDbService ??= CoreDatabaseService(
          databaseDirectory: databaseDirectory,
        ));
    return db.pokemonDao.getAllPokemon();
  }

  Future<Map<String, dynamic>> markPokemon({
    required String dexId,
    required String pokemonToken,
    bool? caught,
    bool? shiny,
    bool? alpha,
    String form = 'normal',
    String? gender,
    bool propagateSync = true,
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
        'sync': propagateSync,
      });
    }

    final dexes = await _db.userDexDao.getAllUserDexes();
    if (!dexes.any((d) => d.id == dexId)) {
      throw StateError('Dex "$dexId" not found.');
    }

    final syncedDexIds = <String>[];
    final mutations = <DexSyncMutation>[];
    if (propagateSync) {
      final orders = await _db.pokemonDao.getAllDexOrders();
      final computed = DexSyncEngine.computePropagation(
        sourceDexId: dexId,
        sourceUniqueId: uniqueId,
        allDexes: dexes,
        isCaught: caught,
        isShiny: shiny,
        isAlpha: alpha,
        resolver: (targetDex, srcUid, {required matchBaseSpeciesForForms}) =>
            CrossDexLookup.resolveUniqueIdInDex(
              dex: targetDex,
              sourceUniqueId: srcUid,
              regionPokemonIds: orders[targetDex.region] ?? const <int>[],
              matchBaseSpeciesForForms: matchBaseSpeciesForForms,
            ),
      );
      mutations.addAll(computed);
    }

    final db = await _db.userDatabase;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      Future<void> upsert(
        String targetDexId,
        String targetUid, {
        bool? isCaught,
        bool? isShiny,
        bool? isAlpha,
      }) async {
        final data = <String, Object?>{
          'dex_id': targetDexId,
          'unique_id': targetUid,
          if (isCaught != null) 'is_caught': isCaught ? 1 : 0,
          if (isShiny != null) 'is_shiny': isShiny ? 1 : 0,
          if (isAlpha != null) 'is_alpha': isAlpha ? 1 : 0,
          'updated_at': now,
        };
        final cols = data.keys.toList();
        final placeholders = cols.map((_) => '?').join(', ');
        final updateSets = cols
            .where((c) => c != 'dex_id' && c != 'unique_id')
            .map((c) => '$c = excluded.$c')
            .join(', ');
        await txn.rawInsert(
          '''
          INSERT INTO user_pokemon (${cols.join(', ')})
          VALUES ($placeholders)
          ON CONFLICT(dex_id, unique_id) DO UPDATE SET $updateSets
          ''',
          cols.map((c) => data[c]).toList(),
        );
      }

      await upsert(
        dexId,
        uniqueId,
        isCaught: caught,
        isShiny: shiny,
        isAlpha: alpha,
      );

      for (final m in mutations) {
        final baseId = getPokemonBaseId(m.targetUniqueId);
        final rawBase = baseId.split('_').first;
        await upsert(
          m.dexId,
          m.targetUniqueId,
          isCaught: m.isCaught,
          isShiny: m.isShiny,
          isAlpha: m.isAlpha,
        );
        if (!isSecondaryPokemonForm(baseId) &&
            !CrossDexLookup.isGenderVariantId(baseId) &&
            rawBase.isNotEmpty &&
            rawBase != m.targetUniqueId) {
          await upsert(
            m.dexId,
            rawBase,
            isCaught: m.isCaught,
            isShiny: m.isShiny,
            isAlpha: m.isAlpha,
          );
        }
        if (!syncedDexIds.contains(m.dexId)) {
          syncedDexIds.add(m.dexId);
        }
      }
    });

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
      'syncedDexIds': syncedDexIds,
    };
  }

  /// Marks multiple Pokémon tokens in a single batch call (live `POST /api/dex/mark-batch`
  /// with automatic 404/405 fallback, or one SQLite transaction in offline mode).
  /// Purely numeric tokens bypass `searchPokemon` lookups to avoid HTTP rate limits.
  Future<Map<String, dynamic>> markPokemonBatch({
    required String dexId,
    required List<String> pokemonTokens,
    bool? caught,
    bool? shiny,
    bool? alpha,
    String form = 'normal',
    String? gender,
    bool propagateSync = true,
  }) async {
    final resolved = <({int id, String uniqueId, String rawToken})>[];
    for (final rawToken in pokemonTokens) {
      final normalized = rawToken.replaceFirst('#', '').trim();
      final numericId = int.tryParse(normalized);
      final int pokeId;
      if (numericId != null && numericId > 0) {
        pokeId = numericId;
      } else {
        final poke = await resolveSinglePokemon(rawToken);
        pokeId = poke.id;
      }
      final uniqueId = buildPokemonUniqueId(
        pokemonId: pokeId,
        form: form,
        gender: gender,
        omitNormalSuffix: true,
      );
      resolved.add((id: pokeId, uniqueId: uniqueId, rawToken: rawToken));
    }

    if (isLive) {
      final items = resolved
          .map(
            (entry) => {
              'pokemonId': entry.id,
              'uniqueId': entry.uniqueId,
              'form': form,
              'gender': ?gender,
              'caught': ?caught,
              'shiny': ?shiny,
              'alpha': ?alpha,
              'sync': propagateSync,
            },
          )
          .toList();
      try {
        return await apiClient!.markPokemonBatch({
          'dexId': dexId,
          'sync': propagateSync,
          'items': items,
        });
      } on ApiClientException catch (e) {
        if (e.statusCode != 404 && e.statusCode != 405) rethrow;
        // Fallback for older GUI servers without /api/dex/mark-batch
        final updated = <Map<String, dynamic>>[];
        for (final entry in resolved) {
          updated.add(
            await apiClient!.markPokemon({
              'dexId': dexId,
              'pokemonId': entry.id,
              'uniqueId': entry.uniqueId,
              'form': form,
              'gender': ?gender,
              'caught': ?caught,
              'shiny': ?shiny,
              'alpha': ?alpha,
              'sync': propagateSync,
            }),
          );
        }
        return {
          'dexId': dexId,
          'count': updated.length,
          'updated': updated,
        };
      }
    }

    final dexes = await _db.userDexDao.getAllUserDexes();
    if (!dexes.any((d) => d.id == dexId)) {
      throw StateError('Dex "$dexId" not found.');
    }

    final orders = propagateSync
        ? await _db.pokemonDao.getAllDexOrders()
        : const <String, List<int>>{};
    final allMutations = <({String sourceUid, List<DexSyncMutation> mutations})>[];
    for (final entry in resolved) {
      if (!propagateSync) {
        allMutations.add((sourceUid: entry.uniqueId, mutations: const []));
        continue;
      }
      final computed = DexSyncEngine.computePropagation(
        sourceDexId: dexId,
        sourceUniqueId: entry.uniqueId,
        allDexes: dexes,
        isCaught: caught,
        isShiny: shiny,
        isAlpha: alpha,
        resolver: (targetDex, srcUid, {required matchBaseSpeciesForForms}) =>
            CrossDexLookup.resolveUniqueIdInDex(
              dex: targetDex,
              sourceUniqueId: srcUid,
              regionPokemonIds: orders[targetDex.region] ?? const <int>[],
              matchBaseSpeciesForForms: matchBaseSpeciesForForms,
            ),
      );
      allMutations.add((sourceUid: entry.uniqueId, mutations: computed));
    }

    final db = await _db.userDatabase;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final syncedBySource = <String, Set<String>>{};

    await db.transaction((txn) async {
      final batch = txn.batch();
      void queueUpsert(
        String targetDexId,
        String targetUid, {
        bool? isCaught,
        bool? isShiny,
        bool? isAlpha,
      }) {
        final data = <String, Object?>{
          'dex_id': targetDexId,
          'unique_id': targetUid,
          if (isCaught != null) 'is_caught': isCaught ? 1 : 0,
          if (isShiny != null) 'is_shiny': isShiny ? 1 : 0,
          if (isAlpha != null) 'is_alpha': isAlpha ? 1 : 0,
          'updated_at': now,
        };
        final cols = data.keys.toList();
        final placeholders = cols.map((_) => '?').join(', ');
        final updateSets = cols
            .where((c) => c != 'dex_id' && c != 'unique_id')
            .map((c) => '$c = excluded.$c')
            .join(', ');
        batch.rawInsert(
          '''
          INSERT INTO user_pokemon (${cols.join(', ')})
          VALUES ($placeholders)
          ON CONFLICT(dex_id, unique_id) DO UPDATE SET $updateSets
          ''',
          cols.map((c) => data[c]).toList(),
        );
      }

      for (final group in allMutations) {
        queueUpsert(
          dexId,
          group.sourceUid,
          isCaught: caught,
          isShiny: shiny,
          isAlpha: alpha,
        );
        final syncedSet = syncedBySource.putIfAbsent(group.sourceUid, () => {});
        for (final m in group.mutations) {
          final baseId = getPokemonBaseId(m.targetUniqueId);
          final rawBase = baseId.split('_').first;
          queueUpsert(
            m.dexId,
            m.targetUniqueId,
            isCaught: m.isCaught,
            isShiny: m.isShiny,
            isAlpha: m.isAlpha,
          );
          if (!isSecondaryPokemonForm(baseId) &&
              !CrossDexLookup.isGenderVariantId(baseId) &&
              rawBase.isNotEmpty &&
              rawBase != m.targetUniqueId) {
            queueUpsert(
              m.dexId,
              rawBase,
              isCaught: m.isCaught,
              isShiny: m.isShiny,
              isAlpha: m.isAlpha,
            );
          }
          syncedSet.add(m.dexId);
        }
      }
      await batch.commit(noResult: true);
    });

    final refreshed = (await _db.userDexDao.getAllUserDexes())
        .where((d) => d.id == dexId)
        .first;
    final updated = resolved
        .map(
          (entry) => {
            'dexId': dexId,
            'pokemonId': entry.id,
            'uniqueId': entry.uniqueId,
            'isCaught': refreshed.caughtIds.contains(entry.uniqueId),
            'isShiny': refreshed.shinyIds.contains(entry.uniqueId),
            'isAlpha': refreshed.alphaIds.contains(entry.uniqueId),
            'syncedDexIds':
                (syncedBySource[entry.uniqueId] ?? const <String>{}).toList(),
          },
        )
        .toList();
    return {
      'dexId': dexId,
      'count': updated.length,
      'updated': updated,
    };
  }

  Future<List<Map<String, dynamic>>> listShinyHunts() async {
    if (isLive) return apiClient!.listShinyHunts();
    final hunts = await _db.shinyHuntDao.getAllShinyHunts();
    final results = <Map<String, dynamic>>[];
    final genderRateCache = <int, int?>{};
    for (final h in hunts) {
      int? genderRate;
      if (h.targetGender != null) {
        if (!genderRateCache.containsKey(h.pokemonId)) {
          try {
            final poke = await resolveSinglePokemon('${h.pokemonId}');
            genderRateCache[h.pokemonId] = poke.genderRate;
          } catch (_) {
            genderRateCache[h.pokemonId] = null;
          }
        }
        genderRate = genderRateCache[h.pokemonId];
      }
      final targetOdds = ShinyTargetOddsHelper.effectiveTargetOdds(h, genderRate: genderRate);
      results.add({
        ...h.toJson(),
        'effective_target_odds': targetOdds,
        'has_target_modifier': ShinyTargetOddsHelper.hasActiveTargetModifier(h, genderRate: genderRate),
      });
    }
    return results;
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
    String? targetGender,
    bool useCuteCharm = false,
    List<String> targetForms = const [],
    double? customFormProbability,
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

    final normalizedGender = (targetGender == 'male' || targetGender == 'female')
        ? targetGender
        : null;
    final cleanedForms = targetForms
        .map((f) => f.trim().toLowerCase())
        .where((f) => f.isNotEmpty && f != 'any')
        .toList();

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
        'targetGender': ?normalizedGender,
        if (useCuteCharm) 'useCuteCharm': true,
        if (cleanedForms.isNotEmpty) 'targetForms': cleanedForms,
        'customFormProbability': ?customFormProbability,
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
      targetGender: normalizedGender,
      useCuteCharm: useCuteCharm,
      targetForms: cleanedForms,
      customFormProbability: customFormProbability,
      createdAt: now,
      updatedAt: now,
      timerStartedAt: now,
      lastInteractionAt: now,
    );
    await _db.shinyHuntDao.saveShinyHunt(hunt);
    return {
      ...hunt.toJson(),
      'effective_target_odds': ShinyTargetOddsHelper.effectiveTargetOdds(hunt, genderRate: poke.genderRate),
      'has_target_modifier': ShinyTargetOddsHelper.hasActiveTargetModifier(hunt, genderRate: poke.genderRate),
    };
  }

  Future<ShinyHunt> _resolveHunt(
    String? huntId, {
    String? instanceId,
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
      final trimmedInstance = instanceId?.trim() ?? '';
      if (trimmedInstance.isNotEmpty) {
        return resolveShinyHuntByInstanceId(
          active,
          trimmedInstance,
          idHint: '--id',
        );
      }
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
    final trimmedInstance = instanceId?.trim();
    final hasInstance = trimmedInstance != null && trimmedInstance.isNotEmpty;
    final target = await _resolveHunt(huntId, instanceId: trimmedInstance);

    final now = DateTime.now().toUtc();
    if (step > 0 && target.isPaused) {
      target.applyResume(now: now);
    } else if (target.isActive) {
      target.startTimer(now: now);
      target.lastInteractionAt = now;
      target.updatedAt = now;
    } else {
      target.updatedAt = now;
    }
    target.currentEncounters = (target.currentEncounters + step).clamp(
      0,
      9999999,
    );
    await _db.shinyHuntDao.saveShinyHunt(target);
    final json = target.toJson();
    if (hasInstance) {
      return {...json, 'instanceId': trimmedInstance};
    }
    return json;
  }

  Future<Map<String, dynamic>> addShinyPhase({
    required String huntId,
    required String pokemonToken,
    String? caughtFormName,
    bool removeFromTargetForms = false,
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
        caughtFormName: caughtFormName,
        removeFromTargetForms: removeFromTargetForms,
        encounters: encounters,
        caught: caught,
      );
    }

    final hunt = await _resolveHunt(
      huntId,
      emptyActiveMessage: 'Shiny Hunt "$huntId" not found.',
    );

    final now = DateTime.now().toUtc();
    final phaseEnc = (encounters ?? hunt.currentEncounters).clamp(0, 9999999);
    hunt.phaseHistory.add(
      ShinyPhaseEntry(
        phaseNumber: hunt.phase,
        encounters: phaseEnc,
        caughtPokemonId: pokeId,
        caughtPokemonName: pokeName,
        caughtFormName: caughtFormName,
        completedAt: now,
      ),
    );
    if (removeFromTargetForms && caughtFormName != null && caughtFormName.trim().isNotEmpty) {
      final norm = caughtFormName.trim().toLowerCase();
      hunt.targetForms = hunt.targetForms
          .where((f) => f.trim().toLowerCase() != norm)
          .toList();
    }
    hunt.priorPhaseEncounters += phaseEnc;
    hunt.currentEncounters = 0;
    hunt.phase += 1;
    if (hunt.isActive) {
      hunt.startTimer(now: now);
      hunt.lastInteractionAt = now;
    }
    hunt.updatedAt = now;
    await _db.shinyHuntDao.saveShinyHunt(hunt);
    final targetDexId = hunt.targetDexId?.trim();
    if (caught && pokeId != null && targetDexId != null && targetDexId.isNotEmpty) {
      final uid = (caughtFormName != null && caughtFormName.trim().isNotEmpty)
          ? '${pokeId}_${caughtFormName.trim()}'
          : '$pokeId';
      await _db.userDexDao.savePokemonStatus(
        targetDexId,
        uid,
        isCaught: true,
        isShiny: true,
      );
    }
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
    switch (status) {
      case 'paused':
        hunt.applyPause(now: now);
      case 'active':
        if (hunt.isCompleted) {
          hunt.applyReopen(now: now);
        } else {
          hunt.applyResume(now: now);
        }
      case 'completed':
        hunt.applyComplete(now: now);
      default:
        hunt.status = status;
        hunt.updatedAt = now;
    }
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

  Future<Map<String, dynamic>> exportData({
    String format = 'json',
    bool includeMetadata = false,
  }) async {
    if (isLive) {
      return apiClient!.exportData(
        format: format,
        includeMetadata: includeMetadata,
      );
    }
    final dexes = await _db.userDexDao.getAllUserDexes();
    final folders = await _db.userDexDao.getAllFolders();
    final structure = await _db.userDexDao.getStructure();
    final hunts = await _db.shinyHuntDao.getAllShinyHunts();
    if (format == 'xlsx') {
      final bytes = XlsxExporter.buildBackupWorkbook(
        dexes: dexes,
        hunts: hunts,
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
        'content': CsvExporter.buildDexSummaryCsv(dexes: dexes),
      };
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

  Future<List<Map<String, dynamic>>> listEvents({
    int? generation,
    String? region,
    String? category,
    String? type,
    String? lifecycle,
    int? pokemonId,
    String? searchQuery,
  }) async {
    if (isLive) {
      return apiClient!.listEvents(
        query: {
          if (generation != null) 'generation': '$generation',
          if (region != null && region.isNotEmpty) 'region': region,
          if (category != null && category.isNotEmpty) 'category': category,
          if (type != null && type.isNotEmpty) 'type': type,
          if (lifecycle != null && lifecycle.isNotEmpty) 'lifecycle': lifecycle,
          if (pokemonId != null) 'pokemon_id': '$pokemonId',
          if (searchQuery != null && searchQuery.isNotEmpty) 'q': searchQuery,
        },
      );
    }
    final feed = EventFeedService(databaseDirectory: databaseDirectory);
    try {
      final cached = await feed.loadCachedEvents();
      if (cached.isNotEmpty) {
        _db.eventDistributionDao.applyLiveOverlay(cached);
      }
    } finally {
      feed.dispose();
    }
    final events = await _db.eventDistributionDao.queryEvents(
      regions: region != null && region.isNotEmpty ? [region] : null,
      categories: category != null && category.isNotEmpty ? [category] : null,
      types: type != null && type.isNotEmpty ? [type] : null,
      lifecycles: lifecycle != null && lifecycle.isNotEmpty ? [lifecycle] : null,
      generation: generation,
      pokemonId: pokemonId,
      searchQuery: searchQuery,
    );
    return events.map((e) => e.toJson()).toList(growable: false);
  }

  Future<Map<String, dynamic>?> getEventById(String eventId) async {
    if (isLive) {
      try {
        return await apiClient!.getEventById(eventId);
      } on ApiClientException catch (e) {
        if (e.statusCode == 404) return null;
        rethrow;
      }
    }
    final ev = await _db.eventDistributionDao.getEventById(eventId);
    return ev?.toJson();
  }

  Future<List<Map<String, dynamic>>> listEventInstances(
    String dexId, {
    String? eventId,
  }) async {
    if (isLive) {
      return apiClient!.listEventInstances(dexId, eventId: eventId);
    }
    final items = eventId != null && eventId.isNotEmpty
        ? await _db.eventInstanceDao.getInstancesForEvent(dexId, eventId)
        : await _db.eventInstanceDao.getInstancesForDex(dexId);
    return items.map((i) => i.toJson()).toList(growable: false);
  }

  Future<Map<String, dynamic>> createEventInstance(
    String dexId,
    Map<String, dynamic> body,
  ) async {
    if (isLive) {
      return apiClient!.createEventInstance(dexId, body);
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final instance = EventInstance.fromMap({
      ...body,
      'id': (body['id']?.toString().isNotEmpty == true)
          ? body['id'].toString()
          : const Uuid().v4(),
      'dex_id': dexId,
      'created_at': now,
      'updated_at': now,
    });
    await _db.eventInstanceDao.saveInstance(instance);
    return instance.toJson();
  }

  Future<void> deleteEventInstance(String dexId, String instanceId) async {
    if (isLive) {
      await apiClient!.deleteEventInstance(dexId, instanceId);
      return;
    }
    await _db.eventInstanceDao.deleteInstance(instanceId);
  }

  Future<Map<String, dynamic>> syncEventFeed({bool reset = false}) async {
    final feed = EventFeedService(databaseDirectory: databaseDirectory);
    try {
      if (reset) {
        await feed.clearCache();
        dbService?.eventDistributionDao.clearLiveOverlay();
        return {'reset': true, 'count': 0};
      }
      final latest = await feed.fetchAndCacheLatest();
      dbService?.eventDistributionDao.applyLiveOverlay(latest);
      return {'reset': false, 'count': latest.length};
    } finally {
      feed.dispose();
    }
  }

  Future<GlobalAnalyticsSnapshot> getGlobalAnalytics({DateTime? now}) async {
    final List<UserDex> dexes;
    final List<ShinyHunt> hunts;
    if (isLive) {
      final rawDexes = await apiClient!.listDexes();
      final rawHunts = await apiClient!.listShinyHunts();
      dexes = rawDexes.map(UserDex.fromJson).toList();
      hunts = rawHunts.map(ShinyHunt.fromMap).toList();
    } else {
      dexes = await _db.userDexDao.getAllUserDexes();
      hunts = await _db.shinyHuntDao.getAllShinyHunts();
    }

    List<Pokemon> catalog = const [];
    try {
      catalog = await loadCatalogForCalc();
    } catch (_) {
      catalog = const [];
    }

    return GlobalAnalyticsCalculator.calculate(
      dexes: dexes,
      hunts: hunts,
      catalog: catalog,
      now: now,
    );
  }

  Future<void> close() async {
    apiClient?.close();
    await dbService?.close();
    await _catalogDbService?.close();
    _catalogDbService = null;
  }
}
