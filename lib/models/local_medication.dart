import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalMedication {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final String medicationName;
  final String medicationType;
  final String dosage;
  final int frequency;
  final String? note;
  final bool active;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalMedication({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.medicationName,
    required this.medicationType,
    required this.dosage,
    required this.frequency,
    this.note,
    this.active = true,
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
      'medication_name': medicationName,
      'medication_type': medicationType,
      'dosage': dosage,
      'frequency': frequency,
      'note': note,
      'active': active ? 1 : 0,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalMedication.fromMap(Map<String, dynamic> map) {
    final activeRaw = map['active'];
    final activeVal = activeRaw == true || (activeRaw is num && activeRaw.toInt() == 1);
    return LocalMedication(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      medicationName: map['medication_name'] as String,
      medicationType: map['medication_type'] as String,
      dosage: map['dosage'] as String,
      frequency: (map['frequency'] as num).toInt(),
      note: map['note'] as String?,
      active: activeVal,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalMedication copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    String? medicationName,
    String? medicationType,
    String? dosage,
    int? frequency,
    String? note,
    bool? active,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalMedication(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      medicationName: medicationName ?? this.medicationName,
      medicationType: medicationType ?? this.medicationType,
      dosage: dosage ?? this.dosage,
      frequency: frequency ?? this.frequency,
      note: note ?? this.note,
      active: active ?? this.active,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
