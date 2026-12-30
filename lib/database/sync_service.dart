import 'package:sqflite_sqlcipher/sqflite.dart';

import '../models/local_blood_pressure.dart';
import '../models/local_blood_sugar.dart';
import '../models/local_body_measurement.dart';
import '../models/local_food_intake.dart';
import '../models/local_medication.dart';
import '../models/local_medication_intake.dart';
import '../models/local_physical_activity.dart';
import '../models/local_symptom.dart';
import '../services/api_service.dart';
import '../services/token_storage.dart';
import 'blood_pressure_dao.dart';
import 'blood_sugar_dao.dart';
import 'body_measurement_dao.dart';
import 'food_intake_dao.dart';
import 'local_database_service.dart';
import 'medication_dao.dart';
import 'medication_intake_dao.dart';
import 'physical_activity_dao.dart';
import 'symptom_dao.dart';

class SyncService {
  static const _healthTables = [
    'bloodsugar',
    'bloodpressure',
    'food_intake',
    'physical_activity',
    'medication_prescriptions',
    'medication_intake',
    'body_measurements',
    'symptoms',
  ];

  final BloodPressureDao _bloodPressureDao = BloodPressureDao();
  final BloodSugarDao _bloodSugarDao = BloodSugarDao();
  final PhysicalActivityDao _physicalActivityDao = PhysicalActivityDao();
  final FoodIntakeDao _foodIntakeDao = FoodIntakeDao();
  final MedicationDao _medicationDao = MedicationDao();
  final MedicationIntakeDao _medicationIntakeDao = MedicationIntakeDao();
  final BodyMeasurementDao _bodyMeasurementDao = BodyMeasurementDao();
  final SymptomDao _symptomDao = SymptomDao();
  final ApiService _apiService;

  SyncService({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  /// Records on this phone that the cloud does not have yet, as UUID -> time of last change.
  Future<Map<String, String>> pendingChanges(int localUserId) async {
    final db = await LocalDatabaseService.instance.database;
    final pending = <String, String>{};
    for (final table in _healthTables) {
      final rows = await db.query(
        table,
        columns: ['record_uuid', 'updated_at', 'sync_status'],
        where: 'userid = ? AND sync_status IN (0, 2)',
        whereArgs: [localUserId],
      );
      for (final row in rows) {
        pending['${row['record_uuid']}'] = '${row['updated_at']}/${row['sync_status']}';
      }
    }
    return pending;
  }

  /// Changes whenever a synced record is added, changed or removed.
  Future<String> dataVersion(int localUserId) async {
    final db = await LocalDatabaseService.instance.database;
    final parts = <String>[];
    for (final table in _healthTables) {
      final row = (await db.rawQuery(
        'SELECT COUNT(*) AS n, MAX(updated_at) AS latest FROM $table '
        'WHERE userid = ? AND sync_status != 2',
        [localUserId],
      ))
          .first;
      parts.add('${row['n']}@${row['latest'] ?? ''}');
    }
    return parts.join('|');
  }

  /// Full rows the user added or edited after [before] was taken.
  Future<List<(String, Map<String, Object?>)>> _rowsChangedSince(
    Map<String, String> before,
    int localUserId,
  ) async {
    final db = await LocalDatabaseService.instance.database;
    final changed = <(String, Map<String, Object?>)>[];
    for (final table in _healthTables) {
      final rows = await db.query(
        table,
        where: 'userid = ? AND sync_status = 0',
        whereArgs: [localUserId],
      );
      for (final row in rows) {
        if (before['${row['record_uuid']}'] != '${row['updated_at']}/0') {
          changed.add((table, row));
        }
      }
    }
    return changed;
  }

  /// Puts back edits made while the server was answering, so the next sync sends them.
  Future<void> _restoreRows(
    List<(String, Map<String, Object?>)> rows,
    String serverTimestamp,
  ) async {
    if (rows.isEmpty) return;
    final db = await LocalDatabaseService.instance.database;
    // The server ignores edits that look older than its own copy
    final afterServer = DateTime.tryParse(serverTimestamp)
        ?.toUtc()
        .add(const Duration(milliseconds: 1));
    for (final (table, row) in rows) {
      final editedAt = DateTime.tryParse('${row['updated_at']}')?.toUtc();
      final useServerTime =
          afterServer != null && (editedAt == null || editedAt.isBefore(afterServer));
      await db.update(
        table,
        {
          ...row,
          if (useServerTime) 'updated_at': afterServer.toIso8601String(),
        }
          ..remove('id')
          ..remove('cloud_id'),
        where: 'userid = ? AND record_uuid = ?',
        whereArgs: [row['userid'], row['record_uuid']],
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<Map<String, dynamic>> syncAll(int localUserId) async {
    final token = await TokenStorage.instance.getAccessToken();
    if (token == null || token.isEmpty) {
      throw const ApiUnauthorizedException(
        'Sign in while online to sync your data to the cloud.',
      );
    }

    final before = await pendingChanges(localUserId);
    final syncPayload = await buildSyncPayload(localUserId);
    final response = await _apiService.syncData(syncPayload);

    if (response['success'] == true || response['synced_ids'] != null) {
      final serverTs =
          response['server_timestamp'] as String? ??
          DateTime.now().toUtc().toIso8601String();
      final editedMeanwhile = await _rowsChangedSince(before, localUserId);
      await applyServerResponse(response, localUserId);
      await _restoreRows(editedMeanwhile, serverTs);
      await TokenStorage.instance.saveLastSyncedAt(localUserId, serverTs);

      final rejected = _asStringMap(response['rejected']);
      return {
        'success': true,
        'rejected_count': rejected.values.fold<int>(
          0,
          (sum, list) => sum + (list is List ? list.length : 0),
        ),
        'synced_ids': _asStringMap(response['synced_ids']),
        'deleted_ids': _asStringMap(response['deleted_ids']),
        'lastSyncTime': serverTs,
      };
    }

    return response;
  }

  Future<Map<String, dynamic>> buildSyncPayload(int localUserId) async {
    final unsyncedBloodSugar =
        await _bloodSugarDao.getUnsyncedBloodSugar(localUserId);
    final unsyncedBloodPressure =
        await _bloodPressureDao.getUnsyncedBloodPressure(localUserId);
    final unsyncedFood =
        await _foodIntakeDao.getUnsyncedFoodIntake(localUserId);
    final unsyncedActivity =
        await _physicalActivityDao.getUnsyncedActivity(localUserId);
    final unsyncedMeds =
        await _medicationDao.getUnsyncedMedications(localUserId);
    final unsyncedMedIntakes =
        await _medicationIntakeDao.getUnsyncedIntake(localUserId);
    final unsyncedMeasurements =
        await _bodyMeasurementDao.getUnsyncedMeasurements(localUserId);
    final unsyncedSymptoms =
        await _symptomDao.getUnsyncedSymptoms(localUserId);

    // Map local medication IDs -> prescription UUID & cloud ID for intake FK resolution
    final allUserMeds =
        await _medicationDao.getAllMedicationsForUser(localUserId);
    final medByLocalId = <int, LocalMedication>{
      for (final m in allUserMeds)
        if (m.id != null) m.id!: m,
    };

    final lastSyncedAt = await TokenStorage.instance.getLastSyncedAt(localUserId);

    return {
      if (lastSyncedAt != null) 'last_synced_at': lastSyncedAt,
      'blood_sugar': unsyncedBloodSugar.map(_bloodSugarToJson).toList(),
      'blood_pressure':
          unsyncedBloodPressure.map(_bloodPressureToJson).toList(),
      'food_intake': unsyncedFood.map(_foodIntakeToJson).toList(),
      'physical_activity': unsyncedActivity.map(_activityToJson).toList(),
      'medication_prescriptions': unsyncedMeds.map(_medicationToJson).toList(),
      'medication_intake': unsyncedMedIntakes
          .map((mi) => _medIntakeToJson(mi, medByLocalId[mi.medicationId]))
          .toList(),
      'body_measurements':
          unsyncedMeasurements.map(_measurementToJson).toList(),
      'symptoms': unsyncedSymptoms.map(_symptomToJson).toList(),
    };
  }

  Map<String, dynamic> _bloodSugarToJson(LocalBloodSugar bs) => {
        'id': bs.cloudId,
        'local_id': bs.id,
        'record_uuid': bs.recordUuid,
        'blood_sugar_level': bs.level,
        'blood_measurement_unit': bs.unit ?? 'mg/dL',
        'blood_measurement_context': bs.mealRelation,
        'type_measurement': bs.typeMeasurement,
        'date_taken_on': bs.dateTakenOn,
        'time_taken_on': bs.timeTakenOn,
        'note': bs.note,
        'updated_at': bs.updatedAt,
        'sync_status': bs.syncStatus,
      };

  Map<String, dynamic> _bloodPressureToJson(LocalBloodPressure bp) => {
        'id': bp.cloudId,
        'local_id': bp.id,
        'record_uuid': bp.recordUuid,
        'systolic': bp.systolic,
        'diastolic': bp.diastolic,
        'pulse': bp.pulse,
        'date_taken_on': bp.dateTakenOn,
        'time_taken_on': bp.timeTakenOn,
        'note': bp.note,
        'updated_at': bp.updatedAt,
        'sync_status': bp.syncStatus,
      };

  Map<String, dynamic> _foodIntakeToJson(LocalFoodIntake f) => {
        'id': f.cloudId,
        'local_id': f.id,
        'record_uuid': f.recordUuid,
        'food_description': f.foodDescription,
        'quantity': f.quantity,
        'calories': f.calories,
        'portion_size': f.portionSize,
        'meal_type': f.mealType,
        'intake_date': f.intakeDate,
        'intake_time': f.intakeTime,
        'note': f.note,
        'updated_at': f.updatedAt,
        'sync_status': f.syncStatus,
      };

  Map<String, dynamic> _activityToJson(LocalPhysicalActivity a) => {
        'id': a.cloudId,
        'local_id': a.id,
        'record_uuid': a.recordUuid,
        'exercise_type': a.exerciseType,
        'intensity_level': a.intensity,
        'duration_minutes': a.durationMinutes,
        'exercise_date': a.exerciseDate,
        'exercise_time': a.exerciseTime,
        'calories_burned': a.caloriesBurned,
        'note': a.note,
        'updated_at': a.updatedAt,
        'sync_status': a.syncStatus,
      };

  Map<String, dynamic> _medicationToJson(LocalMedication m) => {
        'id': m.cloudId,
        'local_id': m.id,
        'prescription_uuid': m.recordUuid,
        'record_uuid': m.recordUuid,
        'medication_name': m.medicationName,
        'medication_type': m.medicationType,
        'dosage': m.dosage,
        'frequency': m.frequency,
        'note': m.note,
        'active': m.active,
        'updated_at': m.updatedAt,
        'sync_status': m.syncStatus,
      };

  Map<String, dynamic> _medIntakeToJson(
    LocalMedicationIntake mi,
    LocalMedication? parentMed,
  ) => {
        'id': mi.cloudId,
        'local_id': mi.id,
        'intake_uuid': mi.recordUuid,
        'record_uuid': mi.recordUuid,
        'medication_id': parentMed?.cloudId,
        'local_medication_id': mi.medicationId,
        'prescription_uuid': parentMed?.recordUuid,
        'dosage_taken': mi.dosageTaken,
        'session': mi.session,
        'intake_date': mi.intakeDate,
        'intake_time': mi.intakeTime,
        'note': mi.note,
        'updated_at': mi.updatedAt,
        'sync_status': mi.syncStatus,
      };

  Map<String, dynamic> _measurementToJson(LocalBodyMeasurement bm) => {
        'id': bm.cloudId,
        'local_id': bm.id,
        'measurement_uuid': bm.recordUuid,
        'record_uuid': bm.recordUuid,
        'height_cm': bm.heightCm,
        'weight_kg': bm.weightKg,
        'bmi': bm.bmi,
        'measurement_date': bm.measurementDate,
        'measurement_time': bm.measurementTime,
        'note': bm.note,
        'updated_at': bm.updatedAt,
        'sync_status': bm.syncStatus,
      };

  Map<String, dynamic> _symptomToJson(LocalSymptom s) => {
        'id': s.cloudId,
        'local_id': s.id,
        'symptom_uuid': s.recordUuid,
        'record_uuid': s.recordUuid,
        'symptom_name': s.symptomName,
        'severity': s.severity,
        'recorded_date': s.recordedDate,
        'recorded_time': s.recordedTime,
        'note': s.note,
        'updated_at': s.updatedAt,
        'sync_status': s.syncStatus,
      };

  Map<String, dynamic> _asStringMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    return <String, dynamic>{};
  }

  Future<void> applyServerResponse(
    Map<String, dynamic> response,
    int localUserId,
  ) async {
    final deletedIds = _asStringMap(response['deleted_ids']);
    final syncedIds = _asStringMap(response['synced_ids']);
    final syncedUuids = _asStringMap(response['synced_uuids']);
    final serverData = _asStringMap(response['server_data']);

    // 1. Purge confirmed soft-deleted tombstones BEFORE upserting server data
    await _purgeConfirmedDeletes(deletedIds, localUserId);

    // 2. Mark pushed dirty rows as synced
    await _markSyncedRows(syncedIds, syncedUuids, localUserId);

    // 3. Idempotent UUID/cloudId upsert of server delta (zero duplicates!)
    await _upsertServerData(serverData, localUserId);
  }

  List<int> _intList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e is num ? e.toInt() : int.tryParse(e.toString()))
        .whereType<int>()
        .toList();
  }

  List<String> _strList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }

  Future<void> _purgeConfirmedDeletes(
    Map<String, dynamic> deletedIds,
    int userId,
  ) async {
    await _bloodSugarDao.purgeDeleted(userId, _intList(deletedIds['blood_sugar']));
    await _bloodPressureDao.purgeDeleted(userId, _intList(deletedIds['blood_pressure']));
    await _foodIntakeDao.purgeDeleted(userId, _intList(deletedIds['food_intake']));
    await _physicalActivityDao.purgeDeleted(
      userId,
      _intList(deletedIds['physical_activity'] ?? deletedIds['exercises']),
    );
    await _medicationIntakeDao.purgeDeleted(
      userId,
      _intList(deletedIds['medication_intake'] ?? deletedIds['medication_dosages']),
    );
    await _medicationDao.purgeDeleted(
      userId,
      _intList(deletedIds['medication_prescriptions']),
    );
    await _bodyMeasurementDao.purgeDeleted(
      userId,
      _intList(deletedIds['body_measurements']),
    );
    await _symptomDao.purgeDeleted(userId, _intList(deletedIds['symptoms']));
  }

  Future<void> _markSyncedRows(
    Map<String, dynamic> syncedIds,
    Map<String, dynamic> syncedUuids,
    int userId,
  ) async {
    await _bloodSugarDao.markSynced(
      userId,
      _intList(syncedIds['blood_sugar']),
      _strList(syncedUuids['blood_sugar']),
    );
    await _bloodPressureDao.markSynced(
      userId,
      _intList(syncedIds['blood_pressure']),
      _strList(syncedUuids['blood_pressure']),
    );
    await _foodIntakeDao.markSynced(
      userId,
      _intList(syncedIds['food_intake']),
      _strList(syncedUuids['food_intake']),
    );
    await _physicalActivityDao.markSynced(
      userId,
      _intList(syncedIds['physical_activity'] ?? syncedIds['exercises']),
      _strList(syncedUuids['physical_activity']),
    );
    await _medicationDao.markSynced(
      userId,
      _intList(syncedIds['medication_prescriptions']),
      _strList(syncedUuids['medication_prescriptions']),
    );
    await _medicationIntakeDao.markSynced(
      userId,
      _intList(syncedIds['medication_intake'] ?? syncedIds['medication_dosages']),
      _strList(syncedUuids['medication_intake']),
    );
    await _bodyMeasurementDao.markSynced(
      userId,
      _intList(syncedIds['body_measurements']),
      _strList(syncedUuids['body_measurements']),
    );
    await _symptomDao.markSynced(
      userId,
      _intList(syncedIds['symptoms']),
      _strList(syncedUuids['symptoms']),
    );
  }

  Future<void> _upsertServerData(
    Map<String, dynamic> serverData,
    int userId,
  ) async {
    // Process prescriptions BEFORE medication intakes so local FK resolution always succeeds
    final meds = serverData['medication_prescriptions'];
    final cloudMedToLocalId = <int, int>{};
    if (meds is List) {
      for (final raw in meds) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final cloudId = (raw['id'] as num?)?.toInt();
        final m = LocalMedication(
          cloudId: cloudId,
          recordUuid:
              (raw['record_uuid'] ?? raw['prescription_uuid']) as String?,
          userid: userId,
          medicationName: (raw['medication_name'] as String?) ?? '',
          medicationType: (raw['medication_type'] as String?) ?? '',
          dosage: (raw['dosage'] as String?) ?? '',
          frequency: (raw['frequency'] as num?)?.toInt() ?? 1,
          note: raw['note'] as String?,
          active: raw['active'] == true || raw['active'] == 1,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        final localId =
            await _medicationDao.upsertFromServer(m, isDeleted: isDeleted);
        if (cloudId != null && localId != null) {
          cloudMedToLocalId[cloudId] = localId;
        }
      }
    }

    final intakes =
        serverData['medication_intake'] ?? serverData['medication_dosages'];
    if (intakes is List) {
      for (final raw in intakes) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final cloudMedId = (raw['medication_id'] as num?)?.toInt();
        int? localMedId =
            cloudMedId != null ? cloudMedToLocalId[cloudMedId] : null;
        if (localMedId == null && cloudMedId != null) {
          final resolved = await _medicationDao.findByLocalOrCloudOrUuid(
            userId: userId,
            cloudId: cloudMedId,
          );
          localMedId = resolved?.id;
        }
        if (localMedId == null && !isDeleted) {
          // Cannot insert orphaned intake violating FK constraint
          continue;
        }
        final mi = LocalMedicationIntake(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid: (raw['record_uuid'] ?? raw['intake_uuid']) as String?,
          userid: userId,
          medicationId: localMedId ?? 0,
          dosageTaken: (raw['dosage_taken'] as String?) ?? '',
          session: (raw['session'] as String?) ?? '',
          intakeDate:
              raw['intake_date']?.toString().split('T').first ?? '',
          intakeTime: raw['intake_time']?.toString() ?? '',
          note: raw['note'] as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _medicationIntakeDao.upsertFromServer(mi, isDeleted: isDeleted);
      }
    }

    final bloodSugars = serverData['blood_sugar'];
    if (bloodSugars is List) {
      for (final raw in bloodSugars) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final bs = LocalBloodSugar(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid: raw['record_uuid'] as String?,
          userid: userId,
          level: ((raw['level'] ?? raw['blood_sugar_level']) as num?)
                  ?.toDouble() ??
              0.0,
          unit: (raw['unit'] ?? raw['blood_measurement_unit']) as String?,
          mealRelation:
              (raw['meal_relation'] ?? raw['blood_measurement_context'])
                  as String?,
          typeMeasurement: raw['type_measurement'] as String?,
          dateTakenOn: raw['date_taken_on']?.toString().split('T').first,
          timeTakenOn: raw['time_taken_on']?.toString(),
          note: (raw['note'] ?? raw['notes']) as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _bloodSugarDao.upsertFromServer(bs, isDeleted: isDeleted);
      }
    }

    final bloodPressures = serverData['blood_pressure'];
    if (bloodPressures is List) {
      for (final raw in bloodPressures) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final bp = LocalBloodPressure(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid: raw['record_uuid'] as String?,
          userid: userId,
          systolic: (raw['systolic'] as num?)?.toInt() ?? 0,
          diastolic: (raw['diastolic'] as num?)?.toInt() ?? 0,
          pulse: (raw['pulse'] as num?)?.toInt(),
          dateTakenOn: raw['date_taken_on']?.toString().split('T').first,
          timeTakenOn: raw['time_taken_on']?.toString(),
          note: raw['note'] as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _bloodPressureDao.upsertFromServer(bp, isDeleted: isDeleted);
      }
    }

    final foods = serverData['food_intake'];
    if (foods is List) {
      for (final raw in foods) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final f = LocalFoodIntake(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid: raw['record_uuid'] as String?,
          userid: userId,
          foodDescription: (raw['food_description'] as String?) ?? '',
          quantity: (raw['quantity'] as num?)?.toInt(),
          calories: (raw['calories'] as num?)?.toInt(),
          portionSize: raw['portion_size'] as String?,
          mealType: raw['meal_type'] as String?,
          intakeDate:
              raw['intake_date']?.toString().split('T').first ?? '',
          intakeTime: raw['intake_time']?.toString(),
          note: raw['note'] as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _foodIntakeDao.upsertFromServer(f, isDeleted: isDeleted);
      }
    }

    final activities =
        serverData['physical_activity'] ?? serverData['exercises'];
    if (activities is List) {
      for (final raw in activities) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final a = LocalPhysicalActivity(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid: raw['record_uuid'] as String?,
          userid: userId,
          exerciseType: (raw['exercise_type'] as String?) ?? '',
          durationMinutes: (raw['duration_minutes'] as num?)?.toInt() ?? 0,
          intensity: raw['intensity_level'] as String?,
          caloriesBurned: (raw['calories_burned'] as num?)?.toInt(),
          exerciseDate:
              raw['exercise_date']?.toString().split('T').first ?? '',
          exerciseTime: raw['exercise_time']?.toString() ?? '',
          note: raw['note'] as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _physicalActivityDao.upsertFromServer(a, isDeleted: isDeleted);
      }
    }

    final measurements = serverData['body_measurements'];
    if (measurements is List) {
      for (final raw in measurements) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final bm = LocalBodyMeasurement(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid:
              (raw['record_uuid'] ?? raw['measurement_uuid']) as String?,
          userid: userId,
          heightCm:
              ((raw['height_cm'] ?? raw['height']) as num?)?.toDouble() ?? 0.0,
          weightKg:
              ((raw['weight_kg'] ?? raw['weight']) as num?)?.toDouble() ?? 0.0,
          bmi: (raw['bmi'] as num?)?.toDouble() ?? 0.0,
          measurementDate:
              raw['measurement_date']?.toString().split('T').first ?? '',
          measurementTime: raw['measurement_time']?.toString() ?? '',
          note: raw['note'] as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _bodyMeasurementDao.upsertFromServer(bm, isDeleted: isDeleted);
      }
    }

    final symptoms = serverData['symptoms'];
    if (symptoms is List) {
      for (final raw in symptoms) {
        if (raw is! Map<String, dynamic>) continue;
        final isDeleted = raw['deleted_at'] != null;
        final s = LocalSymptom(
          cloudId: (raw['id'] as num?)?.toInt(),
          recordUuid: (raw['record_uuid'] ?? raw['symptom_uuid']) as String?,
          userid: userId,
          symptomName: (raw['symptom_name'] as String?) ?? '',
          severity: (raw['severity'] as num?)?.toInt(),
          recordedDate: raw['recorded_date']?.toString().split('T').first,
          recordedTime: raw['recorded_time']?.toString(),
          note: raw['note'] as String?,
          updatedAt: raw['updated_at'] as String?,
          syncStatus: 1,
        );
        await _symptomDao.upsertFromServer(s, isDeleted: isDeleted);
      }
    }
  }
}
