import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalPhysicalActivity {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final String exerciseType;
  final int durationMinutes;
  final String? intensity;
  final int? caloriesBurned;
  final String exerciseDate;
  final String exerciseTime;
  final String? note;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalPhysicalActivity({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.exerciseType,
    required this.durationMinutes,
    this.intensity,
    this.caloriesBurned,
    required this.exerciseDate,
    required this.exerciseTime,
    this.note,
    String? updatedAt,
    this.syncStatus = 0,
  }) : recordUuid = (recordUuid != null && recordUuid.isNotEmpty)
           ? recordUuid
           : _uuid.v4(),
       updatedAt = updatedAt ?? DateTime.now().toUtc().toIso8601String();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'cloud_id': cloudId,
      'record_uuid': recordUuid,
      'userid': userid,
      'exercise_type': exerciseType,
      'intensity_level': intensity,
      'duration_minutes': durationMinutes,
      'calories_burned': caloriesBurned,
      'exercise_date': exerciseDate,
      'exercise_time': exerciseTime,
      'note': note,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalPhysicalActivity.fromMap(Map<String, dynamic> map) {
    return LocalPhysicalActivity(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      exerciseType: map['exercise_type'] as String,
      durationMinutes: (map['duration_minutes'] as num).toInt(),
      intensity: map['intensity_level'] as String?,
      caloriesBurned: (map['calories_burned'] as num?)?.toInt(),
      exerciseDate: map['exercise_date'] as String,
      exerciseTime: map['exercise_time'] as String,
      note: map['note'] as String?,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalPhysicalActivity copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    String? exerciseType,
    int? durationMinutes,
    String? intensity,
    int? caloriesBurned,
    String? exerciseDate,
    String? exerciseTime,
    String? note,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalPhysicalActivity(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      exerciseType: exerciseType ?? this.exerciseType,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      intensity: intensity ?? this.intensity,
      caloriesBurned: caloriesBurned ?? this.caloriesBurned,
      exerciseDate: exerciseDate ?? this.exerciseDate,
      exerciseTime: exerciseTime ?? this.exerciseTime,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
