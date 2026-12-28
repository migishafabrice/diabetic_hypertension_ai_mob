import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalSymptom {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final String symptomName;
  final int? severity; // 1-5
  final String? note;
  final String? recordedDate;
  final String? recordedTime;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalSymptom({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.symptomName,
    this.severity,
    this.note,
    this.recordedDate,
    this.recordedTime,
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
      'symptom_name': symptomName,
      'severity': severity,
      'note': note,
      'recorded_date': recordedDate,
      'recorded_time': recordedTime,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalSymptom.fromMap(Map<String, dynamic> map) {
    return LocalSymptom(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      symptomName: map['symptom_name'] as String,
      severity: (map['severity'] as num?)?.toInt(),
      note: map['note'] as String?,
      recordedDate: map['recorded_date'] as String?,
      recordedTime: map['recorded_time'] as String?,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalSymptom copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    String? symptomName,
    int? severity,
    String? note,
    String? recordedDate,
    String? recordedTime,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalSymptom(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      symptomName: symptomName ?? this.symptomName,
      severity: severity ?? this.severity,
      note: note ?? this.note,
      recordedDate: recordedDate ?? this.recordedDate,
      recordedTime: recordedTime ?? this.recordedTime,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
