import 'package:sqflite_sqlcipher/sqflite.dart';
import '../models/local_food_intake.dart';
import 'local_database_service.dart';

class FoodIntakeDao {
  final LocalDatabaseService _dbService = LocalDatabaseService.instance;

  Future<int> insertFoodIntake(LocalFoodIntake food) async {
    final db = await _dbService.database;
    final data = Map<String, dynamic>.from(food.toMap())..remove('id');
    return await db.insert(
      'food_intake',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<LocalFoodIntake>> getAllFoodForUser(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'food_intake',
      where: 'userid = ? AND sync_status != ?',
      whereArgs: [userId, 2],
      orderBy: 'intake_date DESC, intake_time DESC, id DESC',
    );
    return List.generate(maps.length, (i) => LocalFoodIntake.fromMap(maps[i]));
  }

  Future<int> updateFoodIntake(
    LocalFoodIntake food, {
    bool preserveSyncStatus = false,
  }) async {
    final db = await _dbService.database;
    final updated = food.copyWith(
      syncStatus: preserveSyncStatus ? food.syncStatus : 0,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final data = Map<String, dynamic>.from(updated.toMap())..remove('id');
    return await db.update(
      'food_intake',
      data,
      where: 'id = ?',
      whereArgs: [food.id],
    );
  }

  Future<int> deleteFoodIntake(int id) async {
    final db = await _dbService.database;
    return await db.update(
      'food_intake',
      {'sync_status': 2, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LocalFoodIntake>> getUnsyncedFoodIntake(int userId) async {
    final db = await _dbService.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'food_intake',
      where: 'userid = ? AND sync_status IN (?, ?)',
      whereArgs: [userId, 0, 2],
    );
    return List.generate(maps.length, (i) => LocalFoodIntake.fromMap(maps[i]));
  }

  Future<void> upsertFromServer(
    LocalFoodIntake serverItem, {
    bool isDeleted = false,
  }) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'food_intake',
      where: 'userid = ? AND (record_uuid = ? OR (cloud_id IS NOT NULL AND cloud_id = ?))',
      whereArgs: [serverItem.userid, serverItem.recordUuid, serverItem.cloudId ?? -1],
      limit: 1,
    );

    if (isDeleted) {
      if (existing.isNotEmpty) {
        await db.delete('food_intake', where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      return;
    }

    final data = Map<String, dynamic>.from(serverItem.copyWith(syncStatus: 1).toMap())
      ..remove('id');
    if (existing.isNotEmpty) {
      if ((existing.first['sync_status'] as num?)?.toInt() == 2) return;
      await db.update('food_intake', data, where: 'id = ?', whereArgs: [existing.first['id']]);
    } else {
      await db.insert('food_intake', data, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> markSynced(int userId, Iterable<int> localIds, Iterable<String> uuids) async {
    final db = await _dbService.database;
    final batch = db.batch();
    for (final id in localIds) {
      batch.update(
        'food_intake',
        {'sync_status': 1},
        where: 'userid = ? AND id = ? AND sync_status = 0',
        whereArgs: [userId, id],
      );
    }
    for (final u in uuids) {
      batch.update(
        'food_intake',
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
        'food_intake',
        where: 'userid = ? AND id = ? AND sync_status = 2',
        whereArgs: [userId, id],
      );
    }
    await batch.commit(noResult: true);
  }
}
