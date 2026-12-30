import 'dart:convert';

import 'package:sqflite_sqlcipher/sqflite.dart';

import '../widgets/date_picker.dart';
import 'local_database_service.dart';

/// An analysis made in the cloud and kept on this phone for offline use.
class StoredAnalysis {
  final Map<String, dynamic> data;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime analyzedAt;

  const StoredAnalysis({
    required this.data,
    required this.startDate,
    required this.endDate,
    required this.analyzedAt,
  });
}

class CloudAnalysisDao {
  static const int _keepPerUser = 20;

  final LocalDatabaseService _dbService = LocalDatabaseService.instance;

  /// [dataVersion] identifies the readings the analysis was made from.
  Future<void> save({
    required int userId,
    required DateTime startDate,
    required DateTime endDate,
    required String dataVersion,
    required Map<String, dynamic> data,
  }) async {
    final db = await _dbService.database;
    await db.insert(
      'cloud_analysis',
      {
        'userid': userId,
        'start_date': Datepicker.formatIsoDate(startDate),
        'end_date': Datepicker.formatIsoDate(endDate),
        'data_version': dataVersion,
        'result_json': jsonEncode(data),
        'analyzed_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.rawDelete(
      'DELETE FROM cloud_analysis WHERE userid = ? AND rowid NOT IN '
      '(SELECT rowid FROM cloud_analysis WHERE userid = ? ORDER BY analyzed_at DESC LIMIT ?)',
      [userId, userId, _keepPerUser],
    );
  }

  /// The analysis of these dates, if it was made from exactly [dataVersion].
  /// With [maxDaysOld], a period of the same length that ended up to that many days
  /// earlier also counts, so "last 7 days" still works on the next offline day.
  Future<StoredAnalysis?> find({
    required int userId,
    required DateTime startDate,
    required DateTime endDate,
    required String dataVersion,
    int maxDaysOld = 0,
  }) async {
    final db = await _dbService.database;
    for (var shift = 0; shift <= maxDaysOld; shift++) {
      final start = DateTime(startDate.year, startDate.month, startDate.day - shift);
      final end = DateTime(endDate.year, endDate.month, endDate.day - shift);
      final rows = await db.query(
        'cloud_analysis',
        where: 'userid = ? AND start_date = ? AND end_date = ? AND data_version = ?',
        whereArgs: [
          userId,
          Datepicker.formatIsoDate(start),
          Datepicker.formatIsoDate(end),
          dataVersion,
        ],
      );
      if (rows.isEmpty) continue;
      return StoredAnalysis(
        data: jsonDecode(rows.first['result_json'] as String) as Map<String, dynamic>,
        startDate: start,
        endDate: end,
        analyzedAt: DateTime.parse(rows.first['analyzed_at'] as String).toLocal(),
      );
    }
    return null;
  }
}
