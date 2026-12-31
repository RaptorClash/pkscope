import 'package:sqflite_common/sqlite_api.dart';
import '../models/event_instance.dart';

/// Data Access Object for collector [EventInstance] records persisted in `user_data.sqlite`.
class EventInstanceDao {
  final Future<Database> Function() _getDatabase;

  EventInstanceDao(this._getDatabase);

  Future<bool> _hasTable(DatabaseExecutor db) async {
    final info = await db.rawQuery("PRAGMA table_info('event_instances')");
    return info.isNotEmpty;
  }

  /// Returns all instances (excluding soft-deleted rows unless [includeDeleted] is true).
  Future<List<EventInstance>> getAllInstances({bool includeDeleted = false}) async {
    final db = await _getDatabase();
    if (!await _hasTable(db)) return const [];
    final rows = await db.query(
      'event_instances',
      where: includeDeleted ? null : 'deleted_at = 0',
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(EventInstance.fromMap).toList(growable: false);
  }

  /// Returns active instances belonging to [dexId].
  Future<List<EventInstance>> getInstancesForDex(String dexId) async {
    final db = await _getDatabase();
    if (!await _hasTable(db)) return const [];
    final rows = await db.query(
      'event_instances',
      where: 'dex_id = ? AND deleted_at = 0',
      whereArgs: [dexId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(EventInstance.fromMap).toList(growable: false);
  }

  /// Returns active instances for a specific ([dexId], [eventId]) pair.
  Future<List<EventInstance>> getInstancesForEvent(
    String dexId,
    String eventId,
  ) async {
    final db = await _getDatabase();
    if (!await _hasTable(db)) return const [];
    final rows = await db.query(
      'event_instances',
      where: 'dex_id = ? AND event_id = ? AND deleted_at = 0',
      whereArgs: [dexId, eventId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(EventInstance.fromMap).toList(growable: false);
  }

  /// Non-destructive upsert of an [EventInstance].
  Future<void> saveInstance(
    EventInstance instance, {
    DatabaseExecutor? executor,
    int? updatedAtOverride,
  }) async {
    final db = executor ?? await _getDatabase();
    final now =
        updatedAtOverride ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    final map = instance.toMap();
    if ((map['created_at'] as int? ?? 0) == 0) {
      map['created_at'] = now;
    }
    if (updatedAtOverride != null) {
      map['updated_at'] = updatedAtOverride;
      map['deleted_at'] = 0;
    } else if ((map['updated_at'] as int? ?? 0) == 0) {
      map['updated_at'] = now;
    }

    final cols = map.keys.toList();
    final placeholders = cols.map((_) => '?').join(', ');
    final updates = cols
        .where((c) => c != 'id')
        .map((c) => '$c = excluded.$c')
        .join(', ');

    await db.rawInsert(
      'INSERT INTO event_instances (${cols.join(', ')}) VALUES ($placeholders) '
      'ON CONFLICT(id) DO UPDATE SET $updates',
      cols.map((c) => map[c]).toList(),
    );
  }

  /// Soft-deletes an [EventInstance] by setting its tombstone `deleted_at` timestamp.
  Future<void> deleteInstance(String instanceId) async {
    final db = await _getDatabase();
    if (!await _hasTable(db)) return;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      'event_instances',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [instanceId],
    );
  }
}
