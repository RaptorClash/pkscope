import 'dart:convert';
import 'package:sqflite_common/sqlite_api.dart';
import '../database/db_update_manifest.dart';

/// Data Access Object responsible for exporting local user data to Cloud JSON
/// and transactionally merging cloud payloads with dynamic schema resilience.
class CloudSyncDao {
  final Future<Database> Function() _getDatabase;

  CloudSyncDao(this._getDatabase);

  /// Exports all user data tables to a structured JSON payload (format_version: 2).
  Future<Map<String, dynamic>> exportCloudSyncData({
    DbUpdatePrefs? dbUpdatePrefs,
  }) async {
    final db = await _getDatabase();
    final payload = <String, dynamic>{
      'format_version': 2,
      'user_dexes': await db.query('user_dexes'),
      'folders': await db.query('folders'),
      'folder_structure': await db.query('folder_structure'),
      'user_pokemon': await db.query('user_pokemon'),
      'shiny_hunts': await db.query('shiny_hunts'),
    };
    final tplInfo = await db.rawQuery("PRAGMA table_info('scanner_templates')");
    if (tplInfo.isNotEmpty) {
      payload['scanner_templates'] = await db.query('scanner_templates');
    }
    final evInfo = await db.rawQuery("PRAGMA table_info('event_instances')");
    if (evInfo.isNotEmpty) {
      payload['event_instances'] = await db.query('event_instances');
    }
    if (dbUpdatePrefs != null) {
      payload['db_update_prefs'] = dbUpdatePrefs.toJson();
    }
    return payload;
  }

  /// Extracts optional [DbUpdatePrefs] from a Cloud Sync payload if present.
  static DbUpdatePrefs? extractDbUpdatePrefs(Map<String, dynamic> cloudData) {
    try {
      final raw = cloudData['db_update_prefs'];
      if (raw is Map<String, dynamic>) {
        return DbUpdatePrefs.fromJson(raw);
      }
      if (raw is Map) {
        return DbUpdatePrefs.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Merges remote cloud data into local SQLite tables within an atomic transaction.
  /// Dynamically queries `PRAGMA table_info` to tolerate missing tables or future columns.
  Future<void> mergeCloudSyncData(Map<String, dynamic> cloudData) async {
    final db = await _getDatabase();
    await db.transaction((txn) async {
      await txn.rawQuery('PRAGMA defer_foreign_keys = ON;');

      final Map<String, Set<String>> cachedColumns = {};
      Future<Set<String>> getLocalColumns(String table) async {
        if (cachedColumns.containsKey(table)) return cachedColumns[table]!;
        final info = await txn.rawQuery("PRAGMA table_info('$table')");
        final cols = info.map((r) => r['name'].toString().toLowerCase()).toSet();
        cachedColumns[table] = cols;
        return cols;
      }

      Future<void> mergeTable(
        String tableName,
        List<String> primaryKeys,
        List<dynamic>? remoteRows,
      ) async {
        if (remoteRows == null || remoteRows.isEmpty) return;
        final localCols = await getLocalColumns(tableName);
        if (localCols.isEmpty) return; // Table not present in local schema, skip safely

        final hasUpdatedAt = localCols.contains('updated_at');
        final existingRows = await txn.query(
          tableName,
          columns: [...primaryKeys, if (hasUpdatedAt) 'updated_at'],
        );
        final Map<String, int> localUpdatedByPk = {};
        for (final r in existingRows) {
          final key = jsonEncode(primaryKeys.map((k) => r[k]).toList());
          localUpdatedByPk[key] = hasUpdatedAt
              ? ((r['updated_at'] as num?)?.toInt() ?? 0)
              : 0;
        }

        final whereClause = primaryKeys.map((k) => '$k = ?').join(' AND ');
        final batch = txn.batch();
        bool hasBatchOps = false;

        for (var row in remoteRows) {
          final remoteRow = Map<String, dynamic>.from(row as Map);
          final filteredRow = <String, dynamic>{};
          for (final entry in remoteRow.entries) {
            if (localCols.contains(entry.key.toLowerCase())) {
              filteredRow[entry.key] = entry.value;
            }
          }

          bool hasAllPks = true;
          for (final pk in primaryKeys) {
            if (!filteredRow.containsKey(pk)) {
              hasAllPks = false;
              break;
            }
          }
          if (!hasAllPks) continue;

          final pkValues = primaryKeys.map((k) => filteredRow[k]).toList();
          final pkKey = jsonEncode(pkValues);
          final remoteUpdated =
              (filteredRow['updated_at'] as num?)?.toInt() ?? 0;

          if (!localUpdatedByPk.containsKey(pkKey)) {
            batch.insert(tableName, filteredRow);
            localUpdatedByPk[pkKey] = remoteUpdated;
            hasBatchOps = true;
          } else {
            final localUpdated = localUpdatedByPk[pkKey]!;
            if (remoteUpdated > localUpdated) {
              batch.update(
                tableName,
                filteredRow,
                where: whereClause,
                whereArgs: pkValues,
              );
              localUpdatedByPk[pkKey] = remoteUpdated;
              hasBatchOps = true;
            }
          }
        }

        if (hasBatchOps) {
          await batch.commit(noResult: true);
        }
      }

      // Order of syncing respects foreign keys
      await mergeTable('folders', ['id'], cloudData['folders'] as List?);
      await mergeTable('user_dexes', ['id'], cloudData['user_dexes'] as List?);
      await mergeTable('folder_structure', [
        'parent_id',
        'child_id',
      ], cloudData['folder_structure'] as List?);
      await mergeTable('shiny_hunts', ['id'], cloudData['shiny_hunts'] as List?);
      await mergeTable('scanner_templates', ['id'], cloudData['scanner_templates'] as List?);
      await mergeTable('event_instances', ['id'], cloudData['event_instances'] as List?);
      await mergeTable('user_pokemon', [
        'dex_id',
        'unique_id',
      ], cloudData['user_pokemon'] as List?);
    });
  }
}
