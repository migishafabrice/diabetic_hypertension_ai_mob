import 'package:sqflite_sqlcipher/sqflite.dart';
import '../models/local_body_measurement.dart';
import 'local_database_service.dart';

class BodyMeasurementDao {
  final LocalDatabaseService _dbService = LocalDatabaseService.instance;

  Future<int> insertMeasurement(LocalBodyMeasurement measurement) async {
    final db = await _dbService.database;
    final data = Map<String, dynamic>.from(measurement.toMap())..remove('id');
    return await db.insert(
      'body_measurements',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<LocalBodyMeasurement>> getAllMeasurements() async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'body_measurements',
      where: 'sync_status != ?',
      whereArgs: [2],
    );
    return List.generate(maps.length, (i) => LocalBodyMeasurement.fromMap(maps[i]));
  }

  Future<List<LocalBodyMeasurement>> getMeasurementsByUserId(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'body_measurements',
      where: 'userid = ? AND sync_status != ?',
      whereArgs: [userId, 2],
      orderBy: 'measurement_date DESC, measurement_time DESC, id DESC',
    );
    return List.generate(maps.length, (i) => LocalBodyMeasurement.fromMap(maps[i]));
  }

  Future<LocalBodyMeasurement?> getMeasurementById(int id) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'body_measurements',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isNotEmpty) {
      return LocalBodyMeasurement.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updateMeasurement(
    LocalBodyMeasurement measurement, {
    bool preserveSyncStatus = false,
  }) async {
    final db = await _dbService.database;
    final updated = measurement.copyWith(
      syncStatus: preserveSyncStatus ? measurement.syncStatus : 0,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final data = Map<String, dynamic>.from(updated.toMap())..remove('id');
    return await db.update(
      'body_measurements',
      data,
      where: 'id = ?',
      whereArgs: [measurement.id],
    );
  }

  Future<int> deleteMeasurement(int id) async {
    final db = await _dbService.database;
    return await db.update(
      'body_measurements',
      {'sync_status': 2, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LocalBodyMeasurement>> getUnsyncedMeasurements(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'body_measurements',
      where: 'userid = ? AND sync_status IN (?, ?)',
      whereArgs: [userId, 0, 2],
    );
    return List.generate(maps.length, (i) => LocalBodyMeasurement.fromMap(maps[i]));
  }

  Future<void> upsertFromServer(
    LocalBodyMeasurement serverItem, {
    bool isDeleted = false,
  }) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'body_measurements',
      where: 'userid = ? AND (record_uuid = ? OR (cloud_id IS NOT NULL AND cloud_id = ?))',
      whereArgs: [serverItem.userid, serverItem.recordUuid, serverItem.cloudId ?? -1],
      limit: 1,
    );

    if (isDeleted) {
      if (existing.isNotEmpty) {
        await db.delete('body_measurements', where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      return;
    }

    final data = Map<String, dynamic>.from(serverItem.copyWith(syncStatus: 1).toMap())
      ..remove('id');
    if (existing.isNotEmpty) {
      if ((existing.first['sync_status'] as num?)?.toInt() == 2) return;
      await db.update('body_measurements', data, where: 'id = ?', whereArgs: [existing.first['id']]);
    } else {
      await db.insert('body_measurements', data, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> markSynced(int userId, Iterable<int> localIds, Iterable<String> uuids) async {
    final db = await _dbService.database;
    final batch = db.batch();
    for (final id in localIds) {
      batch.update(
        'body_measurements',
        {'sync_status': 1},
        where: 'userid = ? AND id = ? AND sync_status = 0',
        whereArgs: [userId, id],
      );
    }
    for (final u in uuids) {
      batch.update(
        'body_measurements',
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
        'body_measurements',
        where: 'userid = ? AND id = ? AND sync_status = 2',
        whereArgs: [userId, id],
      );
    }
    await batch.commit(noResult: true);
  }
}
