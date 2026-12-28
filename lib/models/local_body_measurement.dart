import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalBodyMeasurement {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final double heightCm;
  final double weightKg;
  final double bmi;
  final String measurementDate;
  final String measurementTime;
  final String? note;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalBodyMeasurement({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.heightCm,
    required this.weightKg,
    required this.bmi,
    required this.measurementDate,
    required this.measurementTime,
    this.note,
    String? updatedAt,
    this.syncStatus = 0,
  }) : recordUuid = (recordUuid != null && recordUuid.isNotEmpty)
           ? recordUuid
           : _uuid.v4(),
       updatedAt = updatedAt ?? DateTime.now().toUtc().toIso8601String();

  static double calculateBMI(double heightCm, double weightKg) {
    if (heightCm <= 0 || weightKg <= 0) return 0.0;
    final heightM = heightCm / 100.0;
    return double.parse((weightKg / (heightM * heightM)).toStringAsFixed(1));
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'cloud_id': cloudId,
      'record_uuid': recordUuid,
      'userid': userid,
      'height_cm': heightCm,
      'weight_kg': weightKg,
      'bmi': bmi,
      'measurement_date': measurementDate,
      'measurement_time': measurementTime,
      'note': note,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalBodyMeasurement.fromMap(Map<String, dynamic> map) {
    return LocalBodyMeasurement(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      heightCm: (map['height_cm'] as num).toDouble(),
      weightKg: (map['weight_kg'] as num).toDouble(),
      bmi: (map['bmi'] as num).toDouble(),
      measurementDate: map['measurement_date'] as String,
      measurementTime: map['measurement_time'] as String,
      note: map['note'] as String?,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalBodyMeasurement copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    double? heightCm,
    double? weightKg,
    double? bmi,
    String? measurementDate,
    String? measurementTime,
    String? note,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalBodyMeasurement(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      bmi: bmi ?? this.bmi,
      measurementDate: measurementDate ?? this.measurementDate,
      measurementTime: measurementTime ?? this.measurementTime,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
