import 'package:sqflite_sqlcipher/sqflite.dart';
import '../models/local_blood_sugar.dart';
import 'local_database_service.dart';

class BloodSugarDao {
  final LocalDatabaseService _dbService = LocalDatabaseService.instance;

  Future<int> insertBloodSugar(LocalBloodSugar bs) async {
    final db = await _dbService.database;
    final data = Map<String, dynamic>.from(bs.toMap())..remove('id');
    return await db.insert(
      'bloodsugar',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<LocalBloodSugar>> getAllBloodSugarForUser(int userid) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'bloodsugar',
      where: 'userid = ? AND sync_status != ?',
      whereArgs: [userid, 2],
      orderBy: 'date_taken_on DESC, time_taken_on DESC, id DESC',
    );
    return List.generate(maps.length, (i) => LocalBloodSugar.fromMap(maps[i]));
  }

  Future<int> updateBloodSugar(
    LocalBloodSugar bs, {
    bool preserveSyncStatus = false,
  }) async {
    final db = await _dbService.database;
    final updated = bs.copyWith(
      syncStatus: preserveSyncStatus ? bs.syncStatus : 0,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final data = Map<String, dynamic>.from(updated.toMap())..remove('id');
    return await db.update(
      'bloodsugar',
      data,
      where: 'id = ?',
      whereArgs: [bs.id],
    );
  }

  Future<int> deleteBloodSugar(int id) async {
    final db = await _dbService.database;
    return await db.update(
      'bloodsugar',
      {'sync_status': 2, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LocalBloodSugar>> getUnsyncedBloodSugar(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'bloodsugar',
      where: 'userid = ? AND sync_status IN (?, ?)',
      whereArgs: [userId, 0, 2],
    );
    return List.generate(maps.length, (i) => LocalBloodSugar.fromMap(maps[i]));
  }

  Future<void> upsertFromServer(
    LocalBloodSugar serverItem, {
    bool isDeleted = false,
  }) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'bloodsugar',
      where: 'userid = ? AND (record_uuid = ? OR (cloud_id IS NOT NULL AND cloud_id = ?))',
      whereArgs: [serverItem.userid, serverItem.recordUuid, serverItem.cloudId ?? -1],
      limit: 1,
    );

    if (isDeleted) {
      if (existing.isNotEmpty) {
        await db.delete('bloodsugar', where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      return;
    }

    final data = Map<String, dynamic>.from(serverItem.copyWith(syncStatus: 1).toMap())
      ..remove('id');

    if (existing.isNotEmpty) {
      // Do not overwrite an unpushed local deletion
      if ((existing.first['sync_status'] as num?)?.toInt() == 2) return;
      await db.update(
        'bloodsugar',
        data,
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('bloodsugar', data, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> markSynced(int userId, Iterable<int> localIds, Iterable<String> uuids) async {
    final db = await _dbService.database;
    final batch = db.batch();
    for (final id in localIds) {
      batch.update(
        'bloodsugar',
        {'sync_status': 1},
        where: 'userid = ? AND id = ? AND sync_status = 0',
        whereArgs: [userId, id],
      );
    }
    for (final u in uuids) {
      batch.update(
        'bloodsugar',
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
        'bloodsugar',
        where: 'userid = ? AND id = ? AND sync_status = 2',
        whereArgs: [userId, id],
      );
    }
    await batch.commit(noResult: true);
  }
}
