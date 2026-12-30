import 'package:sqflite_sqlcipher/sqflite.dart';
import '../models/local_physical_activity.dart';
import 'local_database_service.dart';

class PhysicalActivityDao {
  final LocalDatabaseService _dbService = LocalDatabaseService.instance;

  Future<int> insertPhysicalActivity(LocalPhysicalActivity activity) async {
    final db = await _dbService.database;
    final data = Map<String, dynamic>.from(activity.toMap())..remove('id');
    return await db.insert(
      'physical_activity',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<LocalPhysicalActivity>> getAllActivityForUser(int userid) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'physical_activity',
      where: 'userid = ? AND sync_status != ?',
      whereArgs: [userid, 2],
      orderBy: 'exercise_date DESC, exercise_time DESC, id DESC',
    );
    return List.generate(
      maps.length,
      (i) => LocalPhysicalActivity.fromMap(maps[i]),
    );
  }

  Future<int> updatePhysicalActivity(
    LocalPhysicalActivity activity, {
    bool preserveSyncStatus = false,
  }) async {
    final db = await _dbService.database;
    final updated = activity.copyWith(
      syncStatus: preserveSyncStatus ? activity.syncStatus : 0,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final data = Map<String, dynamic>.from(updated.toMap())..remove('id');
    return await db.update(
      'physical_activity',
      data,
      where: 'id = ?',
      whereArgs: [activity.id],
    );
  }

  Future<int> deletePhysicalActivity(int id) async {
    final db = await _dbService.database;
    return await db.update(
      'physical_activity',
      {'sync_status': 2, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LocalPhysicalActivity>> getUnsyncedActivity(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'physical_activity',
      where: 'userid = ? AND sync_status IN (?, ?)',
      whereArgs: [userId, 0, 2],
    );
    return List.generate(
      maps.length,
      (i) => LocalPhysicalActivity.fromMap(maps[i]),
    );
  }

  Future<void> upsertFromServer(
    LocalPhysicalActivity serverItem, {
    bool isDeleted = false,
  }) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'physical_activity',
      where: 'userid = ? AND (record_uuid = ? OR (cloud_id IS NOT NULL AND cloud_id = ?))',
      whereArgs: [serverItem.userid, serverItem.recordUuid, serverItem.cloudId ?? -1],
      limit: 1,
    );

    if (isDeleted) {
      if (existing.isNotEmpty) {
        await db.delete('physical_activity', where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      return;
    }

    final data = Map<String, dynamic>.from(serverItem.copyWith(syncStatus: 1).toMap())
      ..remove('id');
    if (existing.isNotEmpty) {
      if ((existing.first['sync_status'] as num?)?.toInt() == 2) return;
      await db.update('physical_activity', data, where: 'id = ?', whereArgs: [existing.first['id']]);
    } else {
      await db.insert('physical_activity', data, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> markSynced(int userId, Iterable<int> localIds, Iterable<String> uuids) async {
    final db = await _dbService.database;
    final batch = db.batch();
    for (final id in localIds) {
      batch.update(
        'physical_activity',
        {'sync_status': 1},
        where: 'userid = ? AND id = ? AND sync_status = 0',
        whereArgs: [userId, id],
      );
    }
    for (final u in uuids) {
      batch.update(
        'physical_activity',
        {'sync_status': 1},
        where: 'userid = ? AND record_uuid = ? AND sync_status = 0',
        whereArgs: [userId, u],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> purgeDeleted(int userId, Iterable<int> localIds) async {
    final db = await _dbService.database;
    final batch = db.batch();
    for (final id in localIds) {
      batch.delete(
        'physical_activity',
        where: 'userid = ? AND id = ? AND sync_status = 2',
        whereArgs: [userId, id],
      );
    }
    await batch.commit(noResult: true);
  }
}
