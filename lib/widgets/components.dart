import 'package:flutter/material.dart';

void showErrorSnackBar(
  BuildContext context,
  String text,
  IconData icon,
  Color color,
) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, color: Colors.white),
            ),
          ),
        ],
      ),
      duration: const Duration(seconds: 4),
    ),
  );
}

void dashboardWidget(BuildContext context, int index) {
  switch (index) {
    case 0:
      Navigator.pushReplacementNamed(context, '/Dashboard');
      break;
    case 1:
      Navigator.pushReplacementNamed(context, '/BloodPressureEntry');
      break;
    case 2:
      Navigator.pushReplacementNamed(context, '/BloodSugarEntry');
      break;
    case 3:
      Navigator.pushReplacementNamed(context, '/FoodIntakeEntry');
      break;
    case 4:
      Navigator.pushReplacementNamed(context, '/ActivityEntry');
      break;
    case 5:
      Navigator.pushReplacementNamed(context, '/MedicationEntry');
      break;
    case 6:
      Navigator.pushReplacementNamed(context, '/BodyMeasurementEntry');
      break;
    case 7:
      Navigator.pushReplacementNamed(context, '/SymptomsEntry');
      break;
    case 8:
      Navigator.pushReplacementNamed(context, '/Report');
      break;
  }
}

int? safeParseInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is String) return int.tryParse(value.trim());
  if (value is double) return value.toInt();
  if (value is bool) return value ? 1 : 0;
  return null;
}

String safeParseString(dynamic value) {
  if (value == null) return '';
  if (value is String) return value;
  return value.toString();
}

DateTime safeParseDateTime(dynamic value) {
  if (value == null) return DateTime.now();
  if (value is DateTime) return value;
  if (value is String) {
    return DateTime.tryParse(value) ?? DateTime.now();
  }
  return DateTime.now();
}

TimeOfDay postgresStringToTimeOfDay(String timeString) {
  final parsed = parseFlexibleTime(timeString);
  return parsed ?? TimeOfDay.now();
}

/// Parses either 24h ("14:30", "14:30:00") or 12h ("2:30 PM") strings safely.
TimeOfDay? parseFlexibleTime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final s = raw.trim().toUpperCase();
  final match12 = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)$').firstMatch(s);
  if (match12 != null) {
    var h = int.tryParse(match12.group(1)!) ?? 0;
    final m = int.tryParse(match12.group(2)!) ?? 0;
    final mer = match12.group(3)!;
    if (mer == 'PM' && h < 12) h += 12;
    if (mer == 'AM' && h == 12) h = 0;
    if (h >= 0 && h < 24 && m >= 0 && m < 60) {
      return TimeOfDay(hour: h, minute: m);
    }
  }
  final parts = s.split(':');
  if (parts.length >= 2) {
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
      return TimeOfDay(hour: h, minute: m);
    }
  }
  return null;
}

double safeParseDouble(dynamic value) {
  if (value == null) return 0.0;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) {
    return double.tryParse(value.trim()) ?? 0.0;
  }
  return 0.0;
}

String timeOfDayToPostgresString(TimeOfDay timeOfDay) {
  return '${timeOfDay.hour.toString().padLeft(2, '0')}:${timeOfDay.minute.toString().padLeft(2, '0')}:00';
}
