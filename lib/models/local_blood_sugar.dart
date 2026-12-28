import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalBloodSugar {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final String? typeMeasurement;
  final String? mealRelation;
  final double level;
  final String? dateTakenOn;
  final String? timeTakenOn;
  final String? note;
  final String? unit;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalBloodSugar({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    this.typeMeasurement,
    this.mealRelation,
    required this.level,
    this.dateTakenOn,
    this.timeTakenOn,
    this.note,
    this.unit,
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
      'type_measurement': typeMeasurement,
      'meal_relation': mealRelation,
      'level': level,
      'date_taken_on': dateTakenOn,
      'time_taken_on': timeTakenOn,
      'note': note,
      'unit': unit,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalBloodSugar.fromMap(Map<String, dynamic> map) {
    return LocalBloodSugar(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      typeMeasurement: map['type_measurement'] as String?,
      mealRelation: map['meal_relation'] as String?,
      level: (map['level'] as num).toDouble(),
      dateTakenOn: map['date_taken_on'] as String?,
      timeTakenOn: map['time_taken_on'] as String?,
      note: map['note'] as String?,
      unit: map['unit'] as String?,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalBloodSugar copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    String? typeMeasurement,
    String? mealRelation,
    double? level,
    String? dateTakenOn,
    String? timeTakenOn,
    String? note,
    String? unit,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalBloodSugar(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      typeMeasurement: typeMeasurement ?? this.typeMeasurement,
      mealRelation: mealRelation ?? this.mealRelation,
      level: level ?? this.level,
      dateTakenOn: dateTakenOn ?? this.dateTakenOn,
      timeTakenOn: timeTakenOn ?? this.timeTakenOn,
      note: note ?? this.note,
      unit: unit ?? this.unit,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
