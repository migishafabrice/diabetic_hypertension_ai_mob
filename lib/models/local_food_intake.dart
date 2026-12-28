import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class LocalFoodIntake {
  final int? id;
  final int? cloudId;
  final String recordUuid;
  final int userid;
  final String foodDescription;
  final int? quantity;
  final int? calories;
  final String? portionSize; // 'Light', 'Moderate', 'Heavy'
  final String? mealType; // 'Breakfast', 'Lunch', 'Dinner', 'Snack'
  final String intakeDate;
  final String? intakeTime;
  final String? note;
  final String updatedAt;
  final int syncStatus; // 0=unsynced, 1=synced, 2=deleted

  LocalFoodIntake({
    this.id,
    this.cloudId,
    String? recordUuid,
    required this.userid,
    required this.foodDescription,
    this.quantity,
    this.calories,
    this.portionSize,
    this.mealType,
    required this.intakeDate,
    this.intakeTime,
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
      'food_description': foodDescription,
      'quantity': quantity,
      'calories': calories,
      'portion_size': portionSize,
      'meal_type': mealType,
      'intake_date': intakeDate,
      'intake_time': intakeTime,
      'note': note,
      'updated_at': updatedAt,
      'sync_status': syncStatus,
    };
  }

  factory LocalFoodIntake.fromMap(Map<String, dynamic> map) {
    return LocalFoodIntake(
      id: (map['id'] as num?)?.toInt(),
      cloudId: (map['cloud_id'] as num?)?.toInt(),
      recordUuid: map['record_uuid'] as String?,
      userid: (map['userid'] as num).toInt(),
      foodDescription: map['food_description'] as String,
      quantity: (map['quantity'] as num?)?.toInt(),
      calories: (map['calories'] as num?)?.toInt(),
      portionSize: map['portion_size'] as String?,
      mealType: map['meal_type'] as String?,
      intakeDate: map['intake_date'] as String,
      intakeTime: map['intake_time'] as String?,
      note: map['note'] as String?,
      updatedAt: map['updated_at'] as String?,
      syncStatus: (map['sync_status'] as num?)?.toInt() ?? 0,
    );
  }

  LocalFoodIntake copyWith({
    int? id,
    int? cloudId,
    String? recordUuid,
    int? userid,
    String? foodDescription,
    int? quantity,
    int? calories,
    String? portionSize,
    String? mealType,
    String? intakeDate,
    String? intakeTime,
    String? note,
    String? updatedAt,
    int? syncStatus,
  }) {
    return LocalFoodIntake(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      recordUuid: recordUuid ?? this.recordUuid,
      userid: userid ?? this.userid,
      foodDescription: foodDescription ?? this.foodDescription,
      quantity: quantity ?? this.quantity,
      calories: calories ?? this.calories,
      portionSize: portionSize ?? this.portionSize,
      mealType: mealType ?? this.mealType,
      intakeDate: intakeDate ?? this.intakeDate,
      intakeTime: intakeTime ?? this.intakeTime,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
