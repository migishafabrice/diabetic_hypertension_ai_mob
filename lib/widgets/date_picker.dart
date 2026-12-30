import 'package:flutter/material.dart';
import 'components.dart';

class Datepicker extends StatelessWidget {
  final TextEditingController dateController;
  final TextEditingController timeController;

  const Datepicker({
    super.key,
    required this.dateController,
    required this.timeController,
  });

  static String todayIso() {
    final now = DateTime.now();
    return formatIsoDate(now);
  }

  static String formatIsoDate(DateTime d) {
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static String nowTimeIso() {
    final now = TimeOfDay.now();
    return formatIsoTime(now);
  }

  static String formatIsoTime(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}:00';
  }

  static String normalizeTimeIso(String? raw) {
    final parsed = parseFlexibleTime(raw);
    if (parsed == null) return nowTimeIso();
    return formatIsoTime(parsed);
  }

  static String formatDisplayTime(String? raw) {
    final parsed = parseFlexibleTime(raw);
    if (parsed == null) return raw ?? '';
    return '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
  }

  static Future<void> selectDate(
    BuildContext context,
    TextEditingController controller,
  ) async {
    final existing = DateTime.tryParse(controller.text.trim());
    final now = DateTime.now();
    final initial = (existing != null && !existing.isAfter(now)) ? existing : now;

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: now,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF2E7D32),
            onPrimary: Colors.white,
            onSurface: Colors.black,
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF2E7D32),
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      controller.text = formatIsoDate(picked);
    }
  }

  /// Stores canonical 24-hour ISO time (`HH:mm:ss`) so sorting and sync never break.
  static Future<void> selectTime(
    BuildContext context,
    TextEditingController controller,
  ) async {
    final existing = parseFlexibleTime(controller.text);
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: existing ?? TimeOfDay.now(),
    );
    if (picked != null) {
      controller.text = formatIsoTime(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: dateController,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Date',
              prefixIcon: Icon(Icons.calendar_today),
            ),
            onTap: () => selectDate(context, dateController),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: timeController,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Time (24h)',
              prefixIcon: Icon(Icons.access_time),
            ),
            onTap: () => selectTime(context, timeController),
          ),
        ),
      ],
    );
  }
}
