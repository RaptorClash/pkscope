import 'package:sqflite_common/sqlite_api.dart';

/// Data Access Object for persisted OCR-Scanner templates in `user_data.sqlite`.
///
/// Stores serialized desktop and camera scanner layouts + full settings profiles
/// with `updated_at` and soft-delete `deleted_at` timestamps for Cloud Sync.
class ScannerTemplateDao {
  final Future<Database> Function() _getDatabase;

  ScannerTemplateDao(this._getDatabase);

  static const String tableName = 'scanner_templates';

  /// Returns templates ordered by most recently updated first.
  ///
  /// When [kind] is provided (`'desktop'` or `'camera'`), filters strictly to
  /// that scanner mode. Soft-deleted tombstones are excluded unless
  /// [includeDeleted] is `true`.
  Future<List<Map<String, dynamic>>> getTemplates({
    String? kind,
    bool includeDeleted = false,
  }) async {
    final db = await _getDatabase();
    final whereParts = <String>[];
    final whereArgs = <Object?>[];

    if (!includeDeleted) {
      whereParts.add('deleted_at = 0');
    }
    if (kind != null && kind.isNotEmpty) {
      whereParts.add('kind = ?');
      whereArgs.add(kind);
    }

    final rows = await db.query(
      tableName,
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'updated_at DESC, name ASC',
    );
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  /// Retrieves a single template row by [id], or `null` if absent.
  Future<Map<String, dynamic>?> getTemplateById(String id) async {
    final db = await _getDatabase();
    final rows = await db.query(
      tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  /// Inserts or updates a template row non-destructively (preserving
  /// existing `created_at` when updating an existing row and omitted from [row]).
  Future<void> upsertTemplate(Map<String, dynamic> row) async {
    final id = row['id']?.toString().trim() ?? '';
    if (id.isEmpty) {
      throw ArgumentError.value(row['id'], 'id', 'Template id must not be empty');
    }

    final db = await _getDatabase();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final existing = await db.query(
      tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (existing.isEmpty) {
      await db.insert(tableName, {
        'id': id,
        'name': row['name']?.toString() ?? 'Template',
        'kind': row['kind']?.toString() ?? 'desktop',
        'payload_json': row['payload_json']?.toString() ?? '{}',
        'created_at': (row['created_at'] as num?)?.toInt() ?? now,
        'updated_at': (row['updated_at'] as num?)?.toInt() ?? now,
        'deleted_at': (row['deleted_at'] as num?)?.toInt() ?? 0,
      });
      return;
    }

    final updateMap = <String, Object?>{
      if (row.containsKey('name')) 'name': row['name']?.toString() ?? '',
      if (row.containsKey('kind')) 'kind': row['kind']?.toString() ?? 'desktop',
      if (row.containsKey('payload_json'))
        'payload_json': row['payload_json']?.toString() ?? '{}',
      if (row.containsKey('created_at') && row['created_at'] != null)
        'created_at': (row['created_at'] as num).toInt(),
      'updated_at': (row['updated_at'] as num?)?.toInt() ?? now,
      if (row.containsKey('deleted_at'))
        'deleted_at': (row['deleted_at'] as num?)?.toInt() ?? 0,
    };

    await db.update(
      tableName,
      updateMap,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Marks a template as soft-deleted using a tombstone timestamp for Cloud Sync.
  Future<void> softDeleteTemplate(String id, {int? timestampMs}) async {
    final db = await _getDatabase();
    final ts = timestampMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      tableName,
      {'deleted_at': ts, 'updated_at': ts},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Transactionally merges imported template rows into SQLite.
  ///
  /// Rules:
  /// - Missing/empty `id` entries are skipped safely.
  /// - New rows are inserted.
  /// - Active local rows are overwritten only when incoming `updated_at` is newer.
  /// - Soft-deleted local rows are revived when an explicit non-deleted row is imported.
  ///
  /// Returns the number of inserted/updated rows.
  Future<int> mergeImportedTemplates(
    List<Map<String, dynamic>> rows, {
    DatabaseExecutor? executor,
    int? updatedAtOverride,
  }) async {
    if (rows.isEmpty) return 0;
    final now =
        updatedAtOverride ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    var applied = 0;

    Future<void> writeOn(DatabaseExecutor txn) async {
      for (final raw in rows) {
        final id = raw['id']?.toString().trim() ?? '';
        final name = raw['name']?.toString().trim() ?? '';
        final kind = raw['kind']?.toString().trim() ?? '';
        if (id.isEmpty || name.isEmpty || (kind != 'desktop' && kind != 'camera')) {
          continue;
        }

        final payloadJson = raw['payload_json']?.toString() ?? '{}';
        final createdAt = (raw['created_at'] as num?)?.toInt() ?? now;
        final updatedAt =
            updatedAtOverride ?? (raw['updated_at'] as num?)?.toInt() ?? now;
        final deletedAt =
            updatedAtOverride != null ? 0 : (raw['deleted_at'] as num?)?.toInt() ?? 0;

        final existing = await txn.query(
          tableName,
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );

        if (existing.isEmpty) {
          await txn.insert(tableName, {
            'id': id,
            'name': name,
            'kind': kind,
            'payload_json': payloadJson,
            'created_at': createdAt,
            'updated_at': updatedAt,
            'deleted_at': deletedAt,
          });
          applied++;
          continue;
        }

        final local = existing.first;
        final localUpdated = (local['updated_at'] as num?)?.toInt() ?? 0;
        final localDeleted = (local['deleted_at'] as num?)?.toInt() ?? 0;
        final revivingDeleted = localDeleted != 0 && deletedAt == 0;

        if (revivingDeleted || updatedAt > localUpdated) {
          await txn.update(
            tableName,
            {
              'name': name,
              'kind': kind,
              'payload_json': payloadJson,
              'updated_at': revivingDeleted && updatedAt <= localUpdated
                  ? localUpdated + 1
                  : updatedAt,
              'deleted_at': deletedAt,
            },
            where: 'id = ?',
            whereArgs: [id],
          );
          applied++;
        }
      }
    }

    if (executor != null) {
      await writeOn(executor);
      return applied;
    }

    final db = await _getDatabase();
    await db.transaction((txn) async {
      await writeOn(txn);
    });

    return applied;
  }
}
