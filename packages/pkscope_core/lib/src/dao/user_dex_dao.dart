import 'dart:convert';
import 'package:sqflite_common/sqlite_api.dart';
import '../models/pokemon_entry_metadata.dart';
import '../models/user_dex.dart';

/// Represents a single partial status mutation within an atomic batch write.
class PokemonStatusBatchItem {
  final String uniqueId;
  final bool? isCaught;
  final bool? isShiny;
  final bool? isIgnored;
  final bool? isAlpha;

  const PokemonStatusBatchItem({
    required this.uniqueId,
    this.isCaught,
    this.isShiny,
    this.isIgnored,
    this.isAlpha,
  });

  bool get hasChanges =>
      isCaught != null ||
      isShiny != null ||
      isIgnored != null ||
      isAlpha != null;
}

/// Data Access Object for User Dexes, Custom Folders, Folder Hierarchies,
/// and individual Pokémon caught/shiny statuses persisted in `user_data.sqlite`.
class UserDexDao {
  final Future<Database> Function() _getDatabase;

  UserDexDao(this._getDatabase);

  /// Returns all active [UserDex] instances and their associated Pokémon states.
  Future<List<UserDex>> getAllUserDexes() async {
    final db = await _getDatabase();
    final dexMaps = await db.query(
      'user_dexes',
      where: 'deleted_at = ?',
      whereArgs: [0],
    );
    if (dexMaps.isEmpty) return [];

    final List<UserDex> dexes = [];
    final Map<String, UserDex> dexById = {};
    for (var map in dexMaps) {
      final dex = UserDex.fromMap(map);
      dexes.add(dex);
      dexById[dex.id] = dex;
    }

    // Load all user_pokemon rows for active dexes in a single query to avoid N+1 roundtrips.
    // Guard against SQLITE_MAX_VARIABLE_NUMBER when there are > 500 active dexes.
    final List<Map<String, Object?>> pMaps;
    if (dexById.length <= 500) {
      final placeholders = List.filled(dexById.length, '?').join(',');
      pMaps = await db.query(
        'user_pokemon',
        where: 'dex_id IN ($placeholders)',
        whereArgs: dexById.keys.toList(),
      );
    } else {
      pMaps = await db.query('user_pokemon');
    }

    for (var p in pMaps) {
      final dexId = p['dex_id']?.toString();
      if (dexId == null) continue;
      final dex = dexById[dexId];
      if (dex == null) continue;

      String uId = p['unique_id']?.toString() ?? '';
      if ((p['is_caught'] as num?)?.toInt() == 1) dex.caughtIds.add(uId);
      if ((p['is_shiny'] as num?)?.toInt() == 1) dex.shinyIds.add(uId);
      if ((p['is_ignored'] as num?)?.toInt() == 1) dex.ignoredIds.add(uId);
      if ((p['is_alpha'] as num?)?.toInt() == 1) dex.alphaIds.add(uId);

      String rStr = p['caught_ribbons']?.toString() ?? '';
      if (rStr.isNotEmpty) dex.caughtRibbons[uId] = rStr.split(',');

      String tStr = p['caught_tera_types']?.toString() ?? '';
      if (tStr.isNotEmpty) dex.caughtTeraTypes[uId] = tStr.split(',');

      String lStr = p['caught_languages']?.toString() ?? '';
      if (lStr.isNotEmpty) {
        dex.caughtLanguages[uId] = lStr.split(',');
      }

      final meta = PokemonEntryMetadata(
        ball: p['caught_ball']?.toString(),
        caughtDate: p['caught_date']?.toString(),
        originGame: p['origin_game']?.toString(),
        notes: p['notes']?.toString(),
      );
      if (meta.isNotEmpty) {
        dex.entryMetadata[uId] = meta;
      }
    }
    return dexes;
  }

  /// Inserts or updates the [dex] configuration non-destructively in local SQLite.
  Future<void> saveUserDex(
    UserDex dex, {
    DatabaseExecutor? executor,
    int? updatedAtOverride,
  }) async {
    final db = executor ?? await _getDatabase();
    Map<String, dynamic> dexMap = dex.toMap();
    dexMap.remove('caught_ids');
    dexMap.remove('shiny_ids');
    dexMap.remove('alpha_ids');
    dexMap.remove('ignored_ids');
    dexMap.remove('caught_ribbons');
    dexMap.remove('caught_tera_types');
    dexMap.remove('caught_languages');
    dexMap.remove('entry_metadata');
    dexMap['updated_at'] =
        updatedAtOverride ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    dexMap['deleted_at'] = 0;

    final info = await db.rawQuery("PRAGMA table_info('user_dexes')");
    final localCols = info.map((r) => r['name'].toString().toLowerCase()).toSet();
    final cols = dexMap.keys.where((c) => localCols.contains(c.toLowerCase())).toList();
    final placeholders = cols.map((_) => '?').join(', ');
    final updateSets = cols
        .where((c) => c != 'id')
        .map((c) => '$c = excluded.$c')
        .join(', ');

    final sql = '''
      INSERT INTO user_dexes (${cols.join(', ')})
      VALUES ($placeholders)
      ON CONFLICT(id) DO UPDATE SET $updateSets
    ''';

    await db.rawInsert(sql, cols.map((c) => dexMap[c]).toList());
  }

  /// Atomically persists [dex] along with all of its Pokémon tracking statuses in a single batch.
  Future<void> saveUserDexWithPokemon(
    UserDex dex, {
    DatabaseExecutor? executor,
    int? updatedAtOverride,
  }) async {
    Future<void> writeOn(DatabaseExecutor exec) async {
      await saveUserDex(
        dex,
        executor: exec,
        updatedAtOverride: updatedAtOverride,
      );

      final caughtSet = dex.caughtIds.toSet();
      final shinySet = dex.shinyIds.toSet();
      final ignoredSet = dex.ignoredIds.toSet();
      final alphaSet = dex.alphaIds.toSet();
      final allIds = <String>{
        ...caughtSet,
        ...shinySet,
        ...ignoredSet,
        ...alphaSet,
        ...dex.caughtRibbons.keys,
        ...dex.caughtTeraTypes.keys,
        ...dex.caughtLanguages.keys,
        ...dex.entryMetadata.keys,
      }..removeWhere((id) => id.isEmpty);

      if (allIds.isEmpty) return;

      final now =
          updatedAtOverride ?? DateTime.now().toUtc().millisecondsSinceEpoch;
      final batch = exec.batch();
      for (final uid in allIds) {
        final ribbons = (dex.caughtRibbons[uid] ?? const <String>[]).join(',');
        final teraTypes = (dex.caughtTeraTypes[uid] ?? const <String>[]).join(',');
        final languages = (dex.caughtLanguages[uid] ?? const <String>[]).join(',');
        final meta = dex.entryMetadata[uid];
        batch.rawInsert('''
          INSERT INTO user_pokemon (
            dex_id, unique_id, is_caught, is_shiny, is_ignored, is_alpha,
            caught_ribbons, caught_tera_types, caught_languages,
            caught_ball, caught_date, origin_game, notes, updated_at
          )
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(dex_id, unique_id) DO UPDATE SET
            is_caught = excluded.is_caught,
            is_shiny = excluded.is_shiny,
            is_ignored = excluded.is_ignored,
            is_alpha = excluded.is_alpha,
            caught_ribbons = excluded.caught_ribbons,
            caught_tera_types = excluded.caught_tera_types,
            caught_languages = excluded.caught_languages,
            caught_ball = excluded.caught_ball,
            caught_date = excluded.caught_date,
            origin_game = excluded.origin_game,
            notes = excluded.notes,
            updated_at = excluded.updated_at
        ''', [
          dex.id,
          uid,
          caughtSet.contains(uid) ? 1 : 0,
          shinySet.contains(uid) ? 1 : 0,
          ignoredSet.contains(uid) ? 1 : 0,
          alphaSet.contains(uid) ? 1 : 0,
          ribbons,
          teraTypes,
          languages,
          meta?.ball ?? '',
          meta?.caughtDate ?? '',
          meta?.originGame ?? '',
          meta?.notes ?? '',
          now,
        ]);
      }
      await batch.commit(noResult: true);
    }

    if (executor != null) {
      await writeOn(executor);
      return;
    }

    final db = await _getDatabase();
    await db.transaction((txn) async {
      await writeOn(txn);
    });
  }

  /// Soft-deletes the user Dex identified by [dexId], removes it from folder structures,
  /// and clears orphaned `shiny_hunts.target_dex_id` references atomically.
  Future<void> deleteUserDex(String dexId) async {
    final db = await _getDatabase();
    int now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.update(
        'user_dexes',
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [dexId],
      );
      await txn.update(
        'folder_structure',
        {'deleted_at': now, 'updated_at': now},
        where: 'child_id = ?',
        whereArgs: [dexId],
      );
      final evInfo = await txn.rawQuery("PRAGMA table_info('event_instances')");
      if (evInfo.isNotEmpty) {
        await txn.update(
          'event_instances',
          {'deleted_at': now, 'updated_at': now},
          where: 'dex_id = ? AND deleted_at = 0',
          whereArgs: [dexId],
        );
      }
      final shInfo = await txn.rawQuery("PRAGMA table_info('shiny_hunts')");
      if (shInfo.isNotEmpty) {
        await txn.update(
          'shiny_hunts',
          {'target_dex_id': null, 'updated_at': now},
          where: 'target_dex_id = ? AND deleted_at = 0',
          whereArgs: [dexId],
        );
      }
      // Prune dangling cross-Dex sync_links pointing to the deleted Dex.
      final dexCols = await txn.rawQuery("PRAGMA table_info('user_dexes')");
      if (dexCols.any((r) => r['name'].toString().toLowerCase() == 'sync_links')) {
        final activeRows = await txn.query(
          'user_dexes',
          columns: ['id', 'sync_links'],
          where: 'deleted_at = 0 AND id != ?',
          whereArgs: [dexId],
        );
        for (final row in activeRows) {
          final raw = row['sync_links']?.toString() ?? '';
          if (raw.isEmpty || !raw.contains(dexId)) continue;
          try {
            final decoded = jsonDecode(raw);
            if (decoded is List) {
              final filtered = decoded.where((item) {
                if (item is Map) {
                  return item['targetDexId']?.toString() != dexId;
                }
                return true;
              }).toList();
              if (filtered.length != decoded.length) {
                await txn.update(
                  'user_dexes',
                  {'sync_links': jsonEncode(filtered), 'updated_at': now},
                  where: 'id = ?',
                  whereArgs: [row['id']],
                );
              }
            }
          } catch (_) {}
        }
      }
    });
  }

  /// Persists caught, shiny, alpha, ribbon, tera, and language attributes for a Pokémon in a Dex.
  ///
  /// Uses a single atomic `INSERT ... ON CONFLICT(dex_id, unique_id) DO UPDATE` statement
  /// updating only the non-`null` arguments to eliminate the pre-SELECT roundtrip and
  /// prevent read-modify-write race conditions under concurrent partial updates.
  Future<void> savePokemonStatus(
    String dexId,
    String uniqueId, {
    bool? isCaught,
    bool? isShiny,
    bool? isIgnored,
    bool? isAlpha,
    List<String>? ribbons,
    List<String>? teraTypes,
    List<String>? languages,
    PokemonEntryMetadata? metadata,
  }) async {
    final db = await _getDatabase();
    final data = <String, Object?>{
      'dex_id': dexId,
      'unique_id': uniqueId,
      if (isCaught != null) 'is_caught': isCaught ? 1 : 0,
      if (isShiny != null) 'is_shiny': isShiny ? 1 : 0,
      if (isIgnored != null) 'is_ignored': isIgnored ? 1 : 0,
      if (isAlpha != null) 'is_alpha': isAlpha ? 1 : 0,
      if (ribbons != null) 'caught_ribbons': ribbons.join(','),
      if (teraTypes != null) 'caught_tera_types': teraTypes.join(','),
      if (languages != null) 'caught_languages': languages.join(','),
      if (metadata != null) 'caught_ball': metadata.ball ?? '',
      if (metadata != null) 'caught_date': metadata.caughtDate ?? '',
      if (metadata != null) 'origin_game': metadata.originGame ?? '',
      if (metadata != null) 'notes': metadata.notes ?? '',
      'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
    };

    final cols = data.keys.toList();
    final placeholders = cols.map((_) => '?').join(', ');
    final updateSets = cols
        .where((c) => c != 'dex_id' && c != 'unique_id')
        .map((c) => '$c = excluded.$c')
        .join(', ');

    final sql = '''
      INSERT INTO user_pokemon (${cols.join(', ')})
      VALUES ($placeholders)
      ON CONFLICT(dex_id, unique_id) DO UPDATE SET $updateSets
    ''';

    await db.rawInsert(sql, cols.map((c) => data[c]).toList());
  }

  /// Atomically persists multiple partial status updates for [dexId] in a
  /// single SQLite transaction + batch, preserving untouched columns such as
  /// ribbons, tera types, and languages.
  Future<void> saveMultiplePokemonStatuses(
    String dexId,
    List<PokemonStatusBatchItem> items,
  ) async {
    final validItems = items
        .where((item) => item.uniqueId.isNotEmpty && item.hasChanges)
        .toList();
    if (validItems.isEmpty) return;

    final db = await _getDatabase();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final item in validItems) {
        final data = <String, Object?>{
          'dex_id': dexId,
          'unique_id': item.uniqueId,
          if (item.isCaught != null) 'is_caught': item.isCaught! ? 1 : 0,
          if (item.isShiny != null) 'is_shiny': item.isShiny! ? 1 : 0,
          if (item.isIgnored != null) 'is_ignored': item.isIgnored! ? 1 : 0,
          if (item.isAlpha != null) 'is_alpha': item.isAlpha! ? 1 : 0,
          'updated_at': now,
        };

        final cols = data.keys.toList();
        final placeholders = cols.map((_) => '?').join(', ');
        final updateSets = cols
            .where((c) => c != 'dex_id' && c != 'unique_id')
            .map((c) => '$c = excluded.$c')
            .join(', ');

        final sql = '''
          INSERT INTO user_pokemon (${cols.join(', ')})
          VALUES ($placeholders)
          ON CONFLICT(dex_id, unique_id) DO UPDATE SET $updateSets
        ''';

        batch.rawInsert(sql, cols.map((c) => data[c]).toList());
      }
      await batch.commit(noResult: true);
    });
  }

  /// Soft-resets orphaned custom form IDs that were unselected from a Dex so
  /// cloud sync propagates the removal without breaking compatibility with
  /// older clients (no schema migration required for `user_pokemon`).
  Future<int> cleanupOrphanedPokemon(String dexId, Set<String> activeUniqueIds) async {
    final db = await _getDatabase();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    int resetCount = 0;

    await db.transaction((txn) async {
      final rows = await txn.query(
        'user_pokemon',
        columns: [
          'unique_id',
          'is_caught',
          'is_shiny',
          'is_ignored',
          'is_alpha',
          'caught_ribbons',
          'caught_tera_types',
          'caught_languages',
          'caught_ball',
          'caught_date',
          'origin_game',
          'notes',
        ],
        where: 'dex_id = ?',
        whereArgs: [dexId],
      );

      final batch = txn.batch();
      for (final row in rows) {
        final uId = row['unique_id'] as String? ?? '';
        if (!uId.contains('__') || activeUniqueIds.contains(uId)) continue;

        final hasData =
            ((row['is_caught'] as num?)?.toInt() ?? 0) != 0 ||
            ((row['is_shiny'] as num?)?.toInt() ?? 0) != 0 ||
            ((row['is_ignored'] as num?)?.toInt() ?? 0) != 0 ||
            ((row['is_alpha'] as num?)?.toInt() ?? 0) != 0 ||
            (row['caught_ribbons']?.toString() ?? '').isNotEmpty ||
            (row['caught_tera_types']?.toString() ?? '').isNotEmpty ||
            (row['caught_languages']?.toString() ?? '').isNotEmpty ||
            (row['caught_ball']?.toString() ?? '').isNotEmpty ||
            (row['caught_date']?.toString() ?? '').isNotEmpty ||
            (row['origin_game']?.toString() ?? '').isNotEmpty ||
            (row['notes']?.toString() ?? '').isNotEmpty;
        if (!hasData) continue;

        batch.update(
          'user_pokemon',
          {
            'is_caught': 0,
            'is_shiny': 0,
            'is_ignored': 0,
            'is_alpha': 0,
            'caught_ribbons': '',
            'caught_tera_types': '',
            'caught_languages': '',
            'caught_ball': '',
            'caught_date': '',
            'origin_game': '',
            'notes': '',
            'updated_at': now,
          },
          where: 'dex_id = ? AND unique_id = ?',
          whereArgs: [dexId, uId],
        );
        resetCount++;
      }
      if (resetCount > 0) {
        await batch.commit(noResult: true);
      }
    });

    return resetCount;
  }

  Future<List<DexFolder>> getAllFolders() async {
    final db = await _getDatabase();
    final maps = await db.query(
      'folders',
      where: 'deleted_at = ?',
      whereArgs: [0],
    );
    return maps.map((m) => DexFolder.fromMap(m)).toList();
  }

  Future<void> saveFolder(
    DexFolder folder, {
    DatabaseExecutor? executor,
    int? updatedAtOverride,
  }) async {
    final db = executor ?? await _getDatabase();
    Map<String, dynamic> folderMap = folder.toMap();
    folderMap['updated_at'] =
        updatedAtOverride ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    folderMap['deleted_at'] = 0;

    final cols = folderMap.keys.toList();
    final placeholders = cols.map((_) => '?').join(', ');
    final updateSets = cols
        .where((c) => c != 'id')
        .map((c) => '$c = excluded.$c')
        .join(', ');

    final sql = '''
      INSERT INTO folders (${cols.join(', ')})
      VALUES ($placeholders)
      ON CONFLICT(id) DO UPDATE SET $updateSets
    ''';

    await db.rawInsert(sql, cols.map((c) => folderMap[c]).toList());
  }

  Future<void> deleteFolder(String folderId, {bool recursive = false}) async {
    final db = await _getDatabase();
    final int now = DateTime.now().toUtc().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      if (recursive) {
        final activeFolderRows = await txn.query(
          'folders',
          columns: ['id'],
          where: 'deleted_at = 0',
        );
        final activeFolderIds = activeFolderRows
            .map((r) => r['id']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();

        final folderIdsToDelete = <String>{folderId};
        final dexIdsToDelete = <String>{};
        final visited = <String>{folderId};
        final queue = <String>[folderId];

        while (queue.isNotEmpty) {
          final currentParent = queue.removeAt(0);
          final rows = await txn.query(
            'folder_structure',
            columns: ['child_id'],
            where: 'parent_id = ? AND deleted_at = 0',
            whereArgs: [currentParent],
          );
          for (final row in rows) {
            final childId = row['child_id']?.toString() ?? '';
            if (childId.isEmpty || !visited.add(childId)) continue;
            if (childId.startsWith('folder_') || activeFolderIds.contains(childId)) {
              folderIdsToDelete.add(childId);
              queue.add(childId);
            } else {
              dexIdsToDelete.add(childId);
            }
          }
        }

        for (final fId in folderIdsToDelete) {
          await txn.update(
            'folders',
            {'deleted_at': now, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [fId],
          );
          await txn.update(
            'folder_structure',
            {'deleted_at': now, 'updated_at': now},
            where: 'child_id = ? OR parent_id = ?',
            whereArgs: [fId, fId],
          );
        }

        final evInfo = await txn.rawQuery("PRAGMA table_info('event_instances')");
        final hasEventInstances = evInfo.isNotEmpty;
        final shInfo = await txn.rawQuery("PRAGMA table_info('shiny_hunts')");
        final hasShinyHunts = shInfo.isNotEmpty;
        for (final dId in dexIdsToDelete) {
          await txn.update(
            'user_dexes',
            {'deleted_at': now, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [dId],
          );
          await txn.update(
            'folder_structure',
            {'deleted_at': now, 'updated_at': now},
            where: 'child_id = ?',
            whereArgs: [dId],
          );
          if (hasEventInstances) {
            await txn.update(
              'event_instances',
              {'deleted_at': now, 'updated_at': now},
              where: 'dex_id = ? AND deleted_at = 0',
              whereArgs: [dId],
            );
          }
          if (hasShinyHunts) {
            await txn.update(
              'shiny_hunts',
              {'target_dex_id': null, 'updated_at': now},
              where: 'target_dex_id = ? AND deleted_at = 0',
              whereArgs: [dId],
            );
          }
        }
        return;
      }

      // recursive == false: promote direct children one level up to the direct parent (fallback 'root')
      final parentRows = await txn.query(
        'folder_structure',
        columns: ['parent_id'],
        where: 'child_id = ? AND deleted_at = 0',
        whereArgs: [folderId],
        limit: 1,
      );
      final rawParent = parentRows.isNotEmpty
          ? parentRows.first['parent_id']?.toString()
          : null;
      final targetParentId =
          (rawParent != null && rawParent.isNotEmpty && rawParent != folderId)
              ? rawParent
              : 'root';

      final childRows = await txn.query(
        'folder_structure',
        columns: ['child_id'],
        where: 'parent_id = ? AND deleted_at = 0',
        whereArgs: [folderId],
        orderBy: 'order_index ASC',
      );

      final maxOrderRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(order_index), -1) AS max_idx '
        'FROM folder_structure WHERE parent_id = ? AND deleted_at = 0',
        [targetParentId],
      );
      int nextOrder = ((maxOrderRows.first['max_idx'] as num?)?.toInt() ?? -1) + 1;

      for (final row in childRows) {
        final childId = row['child_id']?.toString() ?? '';
        if (childId.isEmpty || childId == folderId || childId == targetParentId) {
          continue;
        }
        await txn.rawInsert('''
          INSERT INTO folder_structure (parent_id, child_id, order_index, updated_at, deleted_at)
          VALUES (?, ?, ?, ?, 0)
          ON CONFLICT(parent_id, child_id) DO UPDATE SET
            order_index = excluded.order_index,
            updated_at = excluded.updated_at,
            deleted_at = 0
        ''', [targetParentId, childId, nextOrder++, now]);
      }

      await txn.update(
        'folders',
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [folderId],
      );
      await txn.update(
        'folder_structure',
        {'deleted_at': now, 'updated_at': now},
        where: 'child_id = ? OR parent_id = ?',
        whereArgs: [folderId, folderId],
      );
    });
  }

  Future<Map<String, List<String>>> getStructure({DatabaseExecutor? executor}) async {
    final db = executor ?? await _getDatabase();
    final maps = await db.query(
      'folder_structure',
      where: 'deleted_at = ?',
      whereArgs: [0],
      orderBy: 'order_index ASC',
    );

    Map<String, List<String>> structure = {};
    for (var m in maps) {
      String pId = m['parent_id']?.toString() ?? 'root';
      String cId = m['child_id']?.toString() ?? '';
      structure.putIfAbsent(pId, () => []).add(cId);
    }
    if (!structure.containsKey('root')) structure['root'] = [];

    return structure;
  }

  Future<void> saveStructure(
    Map<String, List<String>> structure, {
    DatabaseExecutor? executor,
    int? updatedAtOverride,
  }) async {
    final now =
        updatedAtOverride ?? DateTime.now().toUtc().millisecondsSinceEpoch;

    Future<void> writeOn(DatabaseExecutor target) async {
      await target.update(
        'folder_structure',
        {'deleted_at': now, 'updated_at': now},
      );

      final batch = target.batch();
      structure.forEach((parentId, children) {
        for (int i = 0; i < children.length; i++) {
          batch.rawInsert('''
            INSERT INTO folder_structure (parent_id, child_id, order_index, updated_at, deleted_at)
            VALUES (?, ?, ?, ?, 0)
            ON CONFLICT(parent_id, child_id) DO UPDATE SET
              order_index = excluded.order_index,
              updated_at = excluded.updated_at,
              deleted_at = 0
          ''', [parentId, children[i], i, now]);
        }
      });
      await batch.commit(noResult: true);
    }

    if (executor != null) {
      await writeOn(executor);
      return;
    }

    final db = await _getDatabase();
    await db.transaction((txn) async {
      await writeOn(txn);
    });
  }

  /// Soft-deletes all user tables with tombstones and soft-resets `user_pokemon`
  /// rows inside an active restore transaction so cloud sync propagates removals
  /// cleanly instead of resurrecting deleted records.
  Future<void> softResetUserDataForRestore({
    required DatabaseExecutor executor,
    required int tombstoneTimestampMs,
  }) async {
    const softDeleteTables = [
      'user_dexes',
      'folders',
      'folder_structure',
      'shiny_hunts',
      'event_instances',
      'scanner_templates',
    ];
    for (final table in softDeleteTables) {
      final info = await executor.rawQuery("PRAGMA table_info('$table')");
      if (info.isEmpty) continue;
      await executor.rawUpdate(
        'UPDATE $table SET deleted_at = ?, '
        'updated_at = CASE WHEN updated_at >= ? THEN updated_at + 1 ELSE ? END',
        [tombstoneTimestampMs, tombstoneTimestampMs, tombstoneTimestampMs],
      );
    }

    final upInfo = await executor.rawQuery("PRAGMA table_info('user_pokemon')");
    if (upInfo.isNotEmpty) {
      await executor.rawUpdate(
        '''
        UPDATE user_pokemon SET
          is_caught = 0,
          is_shiny = 0,
          is_ignored = 0,
          is_alpha = 0,
          caught_ribbons = '',
          caught_tera_types = '',
          caught_languages = '',
          caught_ball = '',
          caught_date = '',
          origin_game = '',
          notes = '',
          updated_at = CASE WHEN updated_at >= ? THEN updated_at + 1 ELSE ? END
        ''',
        [tombstoneTimestampMs, tombstoneTimestampMs],
      );
    }
  }

  Future<void> clearUserData() async {
    final db = await _getDatabase();
    await db.transaction((txn) async {
      await txn.rawQuery('PRAGMA defer_foreign_keys = ON;');
      await txn.delete('user_pokemon');
      await txn.delete('folder_structure');
      await txn.delete('shiny_hunts');
      await txn.delete('folders');
      await txn.delete('user_dexes');
      final evInfo = await txn.rawQuery("PRAGMA table_info('event_instances')");
      if (evInfo.isNotEmpty) {
        await txn.delete('event_instances');
      }
      final stInfo = await txn.rawQuery("PRAGMA table_info('scanner_templates')");
      if (stInfo.isNotEmpty) {
        await txn.delete('scanner_templates');
      }
    });
  }
}
