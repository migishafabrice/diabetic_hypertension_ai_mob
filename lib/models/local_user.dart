import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalUser {
  final int? id;
  final int? cloudId;
  final String userUuid;
  final String username;
  final String? nickname;
  final String password;
  final String? function;
  final String? address;
  final String? dob;
  final String? sex;
  final String? firstDiagnosisDate;
  final String? smokingStatus;
  final String? alcoholConsumption;
  final String? createdAt;
  final String updatedAt;
  final int isSynced;

  LocalUser({
    this.id,
    this.cloudId,
    String? userUuid,
    required this.username,
    this.nickname,
    required this.password,
    this.function,
    this.address,
    this.dob,
    this.sex,
    this.firstDiagnosisDate,
    this.smokingStatus,
    this.alcoholConsumption,
    this.createdAt,
    String? updatedAt,
    this.isSynced = 0,
  }) : userUuid = (userUuid != null && userUuid.isNotEmpty) ? userUuid : _uuid.v4(),
       updatedAt = updatedAt ?? DateTime.now().toUtc().toIso8601String();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'cloud_id': cloudId,
      'user_uuid': userUuid,
      'username': username,
      'nickname': nickname,
      'password': password,
      'function': function,
      'address': address,
      'dob': dob,
      'sex': sex,
      'first_diagnosis_date': firstDiagnosisDate,
      'smoking_status': smokingStatus,
      'alcohol_consumption': alcoholConsumption,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'sync_status': isSynced,
    };
  }

  factory LocalUser.fromMap(Map<String, dynamic> map) {
    return LocalUser(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      userUuid: map['user_uuid'] as String?,
      username: map['username'] as String,
      nickname: map['nickname'] as String?,
      password: map['password'] as String,
      function: map['function'] as String?,
      address: map['address'] as String?,
      dob: map['dob'] as String?,
      sex: map['sex'] as String?,
      firstDiagnosisDate: map['first_diagnosis_date'] as String?,
      smokingStatus: map['smoking_status'] as String?,
      alcoholConsumption: map['alcohol_consumption'] as String?,
      createdAt: map['created_at'] as String?,
      updatedAt: map['updated_at'] as String?,
      isSynced:
          (map['sync_status'] as num?)?.toInt() ??
          (map['is_synced'] as num?)?.toInt() ??
          0,
    );
  }

  LocalUser copyWith({
    int? id,
    int? cloudId,
    String? userUuid,
    String? username,
    String? nickname,
    String? password,
    String? function,
    String? address,
    String? dob,
    String? sex,
    String? firstDiagnosisDate,
    String? smokingStatus,
    String? alcoholConsumption,
    String? createdAt,
    String? updatedAt,
    int? isSynced,
  }) {
    return LocalUser(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      userUuid: userUuid ?? this.userUuid,
      username: username ?? this.username,
      nickname: nickname ?? this.nickname,
      password: password ?? this.password,
      function: function ?? this.function,
      address: address ?? this.address,
      dob: dob ?? this.dob,
      sex: sex ?? this.sex,
      firstDiagnosisDate: firstDiagnosisDate ?? this.firstDiagnosisDate,
      smokingStatus: smokingStatus ?? this.smokingStatus,
      alcoholConsumption: alcoholConsumption ?? this.alcoholConsumption,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }
}
