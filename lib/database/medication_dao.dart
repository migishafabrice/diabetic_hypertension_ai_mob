import 'package:sqflite_sqlcipher/sqflite.dart';
import '../models/local_medication.dart';
import 'local_database_service.dart';

class MedicationDao {
  final LocalDatabaseService _dbService = LocalDatabaseService.instance;

  Future<int> insertMedication(LocalMedication med) async {
    final db = await _dbService.database;
    final data = Map<String, dynamic>.from(med.toMap())..remove('id');
    return await db.insert(
      'medication_prescriptions',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<LocalMedication>> getAllMedicationsForUser(int userid) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'medication_prescriptions',
      where: 'userid = ? AND sync_status != ?',
      whereArgs: [userid, 2],
      orderBy: 'id DESC',
    );
    return List.generate(maps.length, (i) => LocalMedication.fromMap(maps[i]));
  }

  Future<LocalMedication?> findByLocalOrCloudOrUuid({
    required int userId,
    int? localId,
    int? cloudId,
    String? recordUuid,
  }) async {
    final db = await _dbService.database;
    if (recordUuid != null && recordUuid.isNotEmpty) {
      final rows = await db.query(
        'medication_prescriptions',
        where: 'userid = ? AND record_uuid = ?',
        whereArgs: [userId, recordUuid],
        limit: 1,
      );
      if (rows.isNotEmpty) return LocalMedication.fromMap(rows.first);
    }
    if (cloudId != null) {
      final rows = await db.query(
        'medication_prescriptions',
        where: 'userid = ? AND cloud_id = ?',
        whereArgs: [userId, cloudId],
        limit: 1,
      );
      if (rows.isNotEmpty) return LocalMedication.fromMap(rows.first);
    }
    if (localId != null) {
      final rows = await db.query(
        'medication_prescriptions',
        where: 'userid = ? AND id = ?',
        whereArgs: [userId, localId],
        limit: 1,
      );
      if (rows.isNotEmpty) return LocalMedication.fromMap(rows.first);
    }
    return null;
  }

  Future<int> updateMedication(
    LocalMedication med, {
    bool preserveSyncStatus = false,
  }) async {
    final db = await _dbService.database;
    final updated = med.copyWith(
      syncStatus: preserveSyncStatus ? med.syncStatus : 0,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final data = Map<String, dynamic>.from(updated.toMap())..remove('id');
    return await db.update(
      'medication_prescriptions',
      data,
      where: 'id = ?',
      whereArgs: [med.id],
    );
  }

  Future<int> deleteMedication(int id) async {
    final db = await _dbService.database;
    return await db.update(
      'medication_prescriptions',
      {'sync_status': 2, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LocalMedication>> getUnsyncedMedications(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'medication_prescriptions',
      where: 'userid = ? AND sync_status IN (?, ?)',
      whereArgs: [userId, 0, 2],
    );
    return List.generate(maps.length, (i) => LocalMedication.fromMap(maps[i]));
  }

  Future<int?> upsertFromServer(
    LocalMedication serverItem, {
    bool isDeleted = false,
  }) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'medication_prescriptions',
      where: 'userid = ? AND (record_uuid = ? OR (cloud_id IS NOT NULL AND cloud_id = ?))',
      whereArgs: [serverItem.userid, serverItem.recordUuid, serverItem.cloudId ?? -1],
      limit: 1,
    );

    if (isDeleted) {
      if (existing.isNotEmpty) {
        await db.delete(
          'medication_prescriptions',
          where: 'id = ?',
          whereArgs: [existing.first['id']],
        );
      }
      return null;
    }

    final data = Map<String, dynamic>.from(serverItem.copyWith(syncStatus: 1).toMap())
      ..remove('id');
    if (existing.isNotEmpty) {
      if ((existing.first['sync_status'] as num?)?.toInt() == 2) {
        return (existing.first['id'] as num).toInt();
      }
      await db.update(
        'medication_prescriptions',
        data,
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
      return (existing.first['id'] as num).toInt();
    } else {
      return await db.insert(
        'medication_prescriptions',
        data,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> markSynced(int userId, Iterable<int> localIds, Iterable<String> uuids) async {
    final db = await _dbService.database;
    final batch = db.batch();
    for (final id in localIds) {
      batch.update(
        'medication_prescriptions',
        {'sync_status': 1},
        where: 'userid = ? AND id = ? AND sync_status = 0',
        whereArgs: [userId, id],
      );
    }
    for (final u in uuids) {
      batch.update(
        'medication_prescriptions',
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
        'medication_prescriptions',
        where: 'userid = ? AND id = ? AND sync_status = 2',
        whereArgs: [userId, id],
      );
    }
    await batch.commit(noResult: true);
  }
}
