import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalMedicationIntake {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final int medicationId;
  final String dosageTaken;
  final String session;
  final String? note;
  final String intakeDate;
  final String intakeTime;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalMedicationIntake({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.medicationId,
    required this.dosageTaken,
    required this.session,
    this.note,
    required this.intakeDate,
    required this.intakeTime,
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
      'medication_id': medicationId,
      'dosage_taken': dosageTaken,
      'session': session,
      'note': note,
      'intake_date': intakeDate,
      'intake_time': intakeTime,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalMedicationIntake.fromMap(Map<String, dynamic> map) {
    return LocalMedicationIntake(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      medicationId: (map['medication_id'] as num).toInt(),
      dosageTaken: map['dosage_taken'] as String,
      session: map['session'] as String,
      note: map['note'] as String?,
      intakeDate: map['intake_date'] as String,
      intakeTime: map['intake_time'] as String,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalMedicationIntake copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    int? medicationId,
    String? dosageTaken,
    String? session,
    String? note,
    String? intakeDate,
    String? intakeTime,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalMedicationIntake(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      medicationId: medicationId ?? this.medicationId,
      dosageTaken: dosageTaken ?? this.dosageTaken,
      session: session ?? this.session,
      note: note ?? this.note,
      intakeDate: intakeDate ?? this.intakeDate,
      intakeTime: intakeTime ?? this.intakeTime,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
