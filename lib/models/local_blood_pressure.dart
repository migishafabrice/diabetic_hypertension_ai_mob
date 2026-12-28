import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalBloodPressure {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final int systolic;
  final int diastolic;
  final int? pulse;
  final String? note;
  final String? dateTakenOn;
  final String? timeTakenOn;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalBloodPressure({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.systolic,
    required this.diastolic,
    this.pulse,
    this.note,
    this.dateTakenOn,
    this.timeTakenOn,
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
      'systolic': systolic,
      'diastolic': diastolic,
      'pulse': pulse,
      'note': note,
      'date_taken_on': dateTakenOn,
      'time_taken_on': timeTakenOn,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalBloodPressure.fromMap(Map<String, dynamic> map) {
    return LocalBloodPressure(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      systolic: (map['systolic'] as num).toInt(),
      diastolic: (map['diastolic'] as num).toInt(),
      pulse: (map['pulse'] as num?)?.toInt(),
      note: map['note'] as String?,
      dateTakenOn: map['date_taken_on'] as String?,
      timeTakenOn: map['time_taken_on'] as String?,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalBloodPressure copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    int? systolic,
    int? diastolic,
    int? pulse,
    String? note,
    String? dateTakenOn,
    String? timeTakenOn,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalBloodPressure(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      systolic: systolic ?? this.systolic,
      diastolic: diastolic ?? this.diastolic,
      pulse: pulse ?? this.pulse,
      note: note ?? this.note,
      dateTakenOn: dateTakenOn ?? this.dateTakenOn,
      timeTakenOn: timeTakenOn ?? this.timeTakenOn,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
