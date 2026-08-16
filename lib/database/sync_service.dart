import '../models/local_blood_sugar.dart';
import '../models/local_blood_pressure.dart';
import '../models/local_food_intake.dart';
import '../models/local_physical_activity.dart';
import '../models/local_medication.dart';
import '../models/local_medication_intake.dart';
import '../models/local_body_measurement.dart';
import '../models/local_symptom.dart';
import 'user_dao.dart';
import 'blood_pressure_dao.dart';
import 'blood_sugar_dao.dart';
import 'physical_activity_dao.dart';
import 'food_intake_dao.dart';
import 'medication_dao.dart';
import 'medication_intake_dao.dart';
import 'body_measurement_dao.dart';
import 'symptom_dao.dart';
import '../services/api_service.dart';

class SyncService {
  final UserDao _userDao = UserDao();
  final BloodPressureDao _bloodPressureDao = BloodPressureDao();
  final BloodSugarDao _bloodSugarDao = BloodSugarDao();
  final PhysicalActivityDao _physicalActivityDao = PhysicalActivityDao();
  final FoodIntakeDao _foodIntakeDao = FoodIntakeDao();
  final MedicationDao _medicationDao = MedicationDao();
  final MedicationIntakeDao _medicationIntakeDao = MedicationIntakeDao();
  final BodyMeasurementDao _bodyMeasurementDao = BodyMeasurementDao();
  final SymptomDao _symptomDao = SymptomDao();
  final ApiService _apiService = ApiService();

  Future<Map<String, dynamic>> syncAll(int userId) async {
    try {
      final syncPayload = await _buildSyncPayload(userId);
      final response = await _apiService.syncData(syncPayload);

      if (response['success'] == true || response['synced_ids'] != null) {
        await _processServerData(response['server_data'] ?? {}, userId);
        await _markAsSynced(response['synced_ids'] ?? {}, userId);
        return {
          'success': true,
          'synced_ids': response['synced_ids'],
          'lastSyncTime': DateTime.now().toIso8601String(),
        };
      }

      return response;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _buildSyncPayload(int userId) async {
    final unsyncedBloodSugar = await _bloodSugarDao.getUnsyncedBloodSugar();
    final unsyncedBloodPressure =
        await _bloodPressureDao.getUnsyncedBloodPressure();
    final unsyncedFood = await _foodIntakeDao.getUnsyncedFoodIntake();
    final unsyncedActivity = await _physicalActivityDao.getUnsyncedActivity();
    final unsyncedMeds = await _medicationDao.getUnsyncedMedications();
    final unsyncedMedIntakes =
        await _medicationIntakeDao.getUnsyncedIntake();
    final unsyncedMeasurements =
        await _bodyMeasurementDao.getUnsyncedMeasurements();
    final unsyncedSymptoms = await _symptomDao.getUnsyncedSymptoms();

    return {
      'user_id': userId,
      'blood_sugar': unsyncedBloodSugar
          .map((e) => _bloodSugarToJson(e))
          .toList(),
      'blood_pressure': unsyncedBloodPressure
          .map((e) => _bloodPressureToJson(e))
          .toList(),
      'food_intake': unsyncedFood.map((e) => _foodIntakeToJson(e)).toList(),
      'physical_activity':
          unsyncedActivity.map((e) => _activityToJson(e)).toList(),
      'medication_prescriptions':
          unsyncedMeds.map((e) => _medicationToJson(e)).toList(),
      'medication_intake':
          unsyncedMedIntakes.map((e) => _medIntakeToJson(e)).toList(),
      'body_measurements':
          unsyncedMeasurements.map((e) => _measurementToJson(e)).toList(),
      'symptoms': unsyncedSymptoms.map((e) => _symptomToJson(e)).toList(),
    };
  }

  Map<String, dynamic> _bloodSugarToJson(LocalBloodSugar bs) {
    return {
      'id': bs.cloudId,
      'local_id': bs.id,
      'user_id': bs.userid,
      'blood_sugar_level': bs.level,
      'blood_measurement_unit': bs.unit,
      'blood_measurement_context': bs.mealRelation,
      'type_measurement': bs.typeMeasurement,
      'date_taken_on': bs.dateTakenOn,
      'time_taken_on': bs.timeTakenOn,
      'note': bs.note,
      'sync_status': bs.syncStatus,
    };
  }

  Map<String, dynamic> _bloodPressureToJson(LocalBloodPressure bp) {
    return {
      'id': bp.cloudId,
      'local_id': bp.id,
      'user_id': bp.userid,
      'systolic': bp.systolic,
      'diastolic': bp.diastolic,
      'pulse': bp.pulse,
      'date_taken_on': bp.dateTakenOn,
      'time_taken_on': bp.timeTakenOn,
      'note': bp.note,
      'sync_status': bp.syncStatus,
    };
  }

  Map<String, dynamic> _foodIntakeToJson(LocalFoodIntake f) {
    return {
      'id': f.cloudId,
      'local_id': f.id,
      'user_id': f.userid,
      'food_description': f.foodDescription,
      'quantity': f.quantity,
      'calories': f.calories,
      'meal_type': f.mealType,
      'intake_date': f.intakeDate,
      'intake_time': f.intakeTime,
      'note': f.note,
      'sync_status': f.syncStatus,
    };
  }

  Map<String, dynamic> _activityToJson(LocalPhysicalActivity a) {
    return {
      'id': a.cloudId,
      'local_id': a.id,
      'user_id': a.userid,
      'exercise_type': a.exerciseType,
      'intensity_level': a.intensity,
      'duration_minutes': a.durationMinutes,
      'exercise_date': a.exerciseDate,
      'exercise_time': a.exerciseTime,
      'calories_burned': a.caloriesBurned,
      'note': a.note,
      'sync_status': a.syncStatus,
    };
  }

  Map<String, dynamic> _medicationToJson(LocalMedication m) {
    return {
      'id': m.cloudId,
      'local_id': m.id,
      'user_id': m.userid,
      'medication_name': m.medicationName,
      'medication_type': m.medicationType,
      'dosage': m.dosage,
      'frequency': m.frequency,
      'note': m.note,
      'active': m.active,
      'sync_status': m.syncStatus,
    };
  }

  Map<String, dynamic> _medIntakeToJson(LocalMedicationIntake mi) {
    return {
      'id': mi.cloudId,
      'local_id': mi.id,
      'user_id': mi.userid,
      'medication_id': mi.medicationId,
      'dosage_taken': mi.dosageTaken,
      'session': mi.session,
      'intake_date': mi.intakeDate,
      'intake_time': mi.intakeTime,
      'note': mi.note,
      'sync_status': mi.syncStatus,
    };
  }

  Map<String, dynamic> _measurementToJson(LocalBodyMeasurement bm) {
    return {
      'id': bm.cloudId,
      'local_id': bm.id,
      'user_id': bm.userid,
      'height_cm': bm.heightCm,
      'weight_kg': bm.weightKg,
      'bmi': bm.bmi,
      'measurement_date': bm.measurementDate,
      'measurement_time': bm.measurementTime,
      'note': bm.note,
      'sync_status': bm.syncStatus,
    };
  }

  Map<String, dynamic> _symptomToJson(LocalSymptom s) {
    return {
      'id': s.cloudId,
      'local_id': s.id,
      'user_id': s.userid,
      'symptom_name': s.symptomName,
      'severity': s.severity,
      'recorded_date': s.recordedDate,
      'recorded_time': s.recordedTime,
      'note': s.note,
      'sync_status': s.syncStatus,
    };
  }

  Future<void> _processServerData(
    Map<String, dynamic> serverData,
    int userId,
  ) async {
    if (serverData['blood_sugar'] != null) {
      for (var item in serverData['blood_sugar']) {
        final bs = LocalBloodSugar(
          cloudId: item['id'],
          userid: userId,
          level:
              (item['level'] ?? item['blood_sugar_level'])?.toDouble() ?? 0.0,
          unit: item['unit'] ?? item['blood_measurement_unit'],
          mealRelation:
              item['meal_relation'] ?? item['blood_measurement_context'],
          typeMeasurement: item['type_measurement'],
          dateTakenOn: item['date_taken_on']?.toString().split('T').first ??
              item['blood_measurement_time']?.toString().split('T').first,
          timeTakenOn: item['time_taken_on']?.toString() ??
              item['blood_measurement_time']?.toString().split('T').last,
          note: item['note'] ?? item['notes'],
          syncStatus: 1,
        );
        await _bloodSugarDao.insertBloodSugar(bs);
      }
    }

    if (serverData['blood_pressure'] != null) {
      for (var item in serverData['blood_pressure']) {
        final bp = LocalBloodPressure(
          cloudId: item['id'],
          userid: userId,
          systolic: item['systolic'] as int? ?? 0,
          diastolic: item['diastolic'] as int? ?? 0,
          pulse: item['pulse'] as int?,
          dateTakenOn: item['date_taken_on']?.toString().split('T').first ??
              item['blood_pressure_time']?.toString().split('T').first,
          timeTakenOn: item['time_taken_on']?.toString() ??
              item['blood_pressure_time']?.toString().split('T').last,
          note: item['note'],
          syncStatus: 1,
        );
        await _bloodPressureDao.insertBloodPressure(bp);
      }
    }

    if (serverData['food_intake'] != null) {
      for (var item in serverData['food_intake']) {
        final f = LocalFoodIntake(
          cloudId: item['id'],
          userid: userId,
          foodDescription: item['food_description'] ?? '',
          quantity: item['quantity'] as int?,
          calories: item['calories'] as int?,
          mealType: item['meal_type'] as String?,
          intakeDate: item['intake_date']?.toString().split('T').first ?? '',
          intakeTime: item['intake_time']?.toString(),
          note: item['note'] as String?,
          syncStatus: 1,
        );
        await _foodIntakeDao.insertFoodIntake(f);
      }
    }

    if (serverData['physical_activity'] != null) {
      for (var item in serverData['physical_activity']) {
        final a = LocalPhysicalActivity(
          cloudId: item['id'],
          userid: userId,
          exerciseType: item['exercise_type'] ?? '',
          durationMinutes: item['duration_minutes'] as int? ?? 0,
          intensity: item['intensity_level'] as String?,
          caloriesBurned: item['calories_burned'] as int?,
          exerciseDate:
              item['exercise_date']?.toString().split('T').first ?? '',
          exerciseTime: item['exercise_time']?.toString() ?? '',
          note: item['note'] as String?,
          syncStatus: 1,
        );
        await _physicalActivityDao.insertPhysicalActivity(a);
      }
    }

    if (serverData['medication_prescriptions'] != null) {
      for (var item in serverData['medication_prescriptions']) {
        final m = LocalMedication(
          cloudId: item['id'],
          userid: userId,
          medicationName: item['medication_name'] ?? '',
          medicationType: item['medication_type'] ?? '',
          dosage: item['dosage'] ?? '',
          frequency: item['frequency'] as int? ?? 1,
          note: item['note'] as String?,
          active: (item['active'] == true || item['active'] == 1),
          syncStatus: 1,
        );
        await _medicationDao.insertMedication(m);
      }
    }

    if (serverData['medication_intake'] != null) {
      for (var item in serverData['medication_intake']) {
        final mi = LocalMedicationIntake(
          cloudId: item['id'],
          userid: userId,
          medicationId: (item['medication_id'] as int?) ?? 0,
          dosageTaken: item['dosage_taken'] ?? '',
          session: item['session'] ?? '',
          intakeDate:
              item['intake_date']?.toString().split('T').first ?? '',
          intakeTime: item['intake_time']?.toString() ?? '',
          note: item['note'] as String?,
          syncStatus: 1,
        );
        await _medicationIntakeDao.insertMedicationIntake(mi);
      }
    }

    if (serverData['body_measurements'] != null) {
      for (var item in serverData['body_measurements']) {
        final bm = LocalBodyMeasurement(
          cloudId: item['id'],
          userid: userId,
          heightCm:
              (item['height_cm'] ?? item['height'])?.toDouble() ?? 0.0,
          weightKg:
              (item['weight_kg'] ?? item['weight'])?.toDouble() ?? 0.0,
          bmi: (item['bmi'])?.toDouble() ?? 0.0,
          measurementDate:
              item['measurement_date']?.toString().split('T').first ?? '',
          measurementTime: item['measurement_time']?.toString() ?? '',
          note: item['note'] as String?,
          syncStatus: 1,
        );
        await _bodyMeasurementDao.insertMeasurement(bm);
      }
    }

    if (serverData['symptoms'] != null) {
      for (var item in serverData['symptoms']) {
        final s = LocalSymptom(
          cloudId: item['id'],
          userid: userId,
          symptomName: item['symptom_name'] ?? '',
          severity: item['severity'] as int?,
          recordedDate: item['recorded_date']?.toString().split('T').first,
          recordedTime: item['recorded_time']?.toString(),
          note: item['note'] as String?,
          syncStatus: 1,
        );
        await _symptomDao.insertSymptom(s);
      }
    }
  }

  Future<void> _markAsSynced(
      Map<String, dynamic> syncedIds, int userId) async {
    Set<String> _toSet(dynamic rawList) {
      if (rawList is! List) return {};
      return rawList.map((e) => e.toString()).toSet();
    }

    final bsSet = _toSet(syncedIds['blood_sugar']);
    if (bsSet.isNotEmpty) {
      final all = await _bloodSugarDao.getAllBloodSugarForUser(userId);
      for (var bs in all) {
        if (bsSet.contains(bs.id.toString()) || (bs.cloudId != null && bsSet.contains(bs.cloudId.toString()))) {
          final updated = bs.copyWith(syncStatus: 1);
          await _bloodSugarDao.updateBloodSugar(updated);
        }
      }
    }

    final bpSet = _toSet(syncedIds['blood_pressure']);
    if (bpSet.isNotEmpty) {
      final all = await _bloodPressureDao.getAllBloodPressureForUser(userId);
      for (var bp in all) {
        if (bpSet.contains(bp.id.toString()) || (bp.cloudId != null && bpSet.contains(bp.cloudId.toString()))) {
          final updated = bp.copyWith(syncStatus: 1);
          await _bloodPressureDao.updateBloodPressure(updated);
        }
      }
    }

    final foodSet = _toSet(syncedIds['food_intake']);
    if (foodSet.isNotEmpty) {
      final all = await _foodIntakeDao.getAllFoodForUser(userId);
      for (var f in all) {
        if (foodSet.contains(f.id.toString()) || (f.cloudId != null && foodSet.contains(f.cloudId.toString()))) {
          final updated = f.copyWith(syncStatus: 1);
          await _foodIntakeDao.updateFoodIntake(updated);
        }
      }
    }

    final actSet = _toSet(syncedIds['physical_activity'] ?? syncedIds['exercises']);
    if (actSet.isNotEmpty) {
      final all = await _physicalActivityDao.getAllActivityForUser(userId);
      for (var a in all) {
        if (actSet.contains(a.id.toString()) || (a.cloudId != null && actSet.contains(a.cloudId.toString()))) {
          final updated = a.copyWith(syncStatus: 1);
          await _physicalActivityDao.updatePhysicalActivity(updated);
        }
      }
    }

    final medSet = _toSet(syncedIds['medication_prescriptions']);
    if (medSet.isNotEmpty) {
      final all = await _medicationDao.getAllMedicationsForUser(userId);
      for (var m in all) {
        if (medSet.contains(m.id.toString()) || (m.cloudId != null && medSet.contains(m.cloudId.toString()))) {
          final updated = m.copyWith(syncStatus: 1);
          await _medicationDao.updateMedication(updated);
        }
      }
    }

    final medIntakeSet = _toSet(syncedIds['medication_intake'] ?? syncedIds['medication_dosages']);
    if (medIntakeSet.isNotEmpty) {
      final all = await _medicationIntakeDao.getAllIntakeForUser(userId);
      for (var mi in all) {
        if (medIntakeSet.contains(mi.id.toString()) || (mi.cloudId != null && medIntakeSet.contains(mi.cloudId.toString()))) {
          final updated = mi.copyWith(syncStatus: 1);
          await _medicationIntakeDao.updateMedicationIntake(updated);
        }
      }
    }

    final bmSet = _toSet(syncedIds['body_measurements']);
    if (bmSet.isNotEmpty) {
      final all = await _bodyMeasurementDao.getMeasurementsByUserId(userId);
      for (var bm in all) {
        if (bmSet.contains(bm.id.toString()) || (bm.cloudId != null && bmSet.contains(bm.cloudId.toString()))) {
          final updated = bm.copyWith(syncStatus: 1);
          await _bodyMeasurementDao.updateMeasurement(updated);
        }
      }
    }

    final symSet = _toSet(syncedIds['symptoms']);
    if (symSet.isNotEmpty) {
      final all = await _symptomDao.getAllSymptomsForUser(userId);
      for (var s in all) {
        if (symSet.contains(s.id.toString()) || (s.cloudId != null && symSet.contains(s.cloudId.toString()))) {
          final updated = s.copyWith(syncStatus: 1);
          await _symptomDao.updateSymptom(updated);
        }
      }
    }
  }
}
