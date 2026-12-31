import 'dart:math' as math;

import '../models/local_medication.dart';
import '../models/score_basis.dart';

/// How well DiaCare knows a user, and what it can fairly say from their records so far.
///
/// The server has the same rules in `app/services/personal_learning.py`; change both
/// together, or the dashboard and the AI Coach will show different scores.
class PersonalLearning {
  /// A habit is judged only after records on this many different days.
  static const int habitMinDays = 3;

  /// Days of records needed before the app is familiar with the user's routine.
  static const int familiarDays = 14;
  static const int historyDays = 90;

  /// "Your usual" is the average of this many days before the selected period.
  static const int usualDays = 30;

  static const Map<String, String> indicatorLabels = {
    'glucose': 'blood sugar',
    'hba1c': 'HbA1c',
    'blood_pressure': 'blood pressure',
    'medication_adherence': 'medication',
    'physical_activity': 'activity',
    'dietary_behaviour': 'meals',
    'bmi': 'BMI',
    'reported_symptoms': 'symptoms',
  };

  // Rounded, because a day is 23 or 25 hours long when the clocks change
  static int daysBetween(DateTime from, DateTime to) =>
      (to.difference(from).inHours / 24).round();

  static DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

  static DateTime _earliest(Iterable<DateTime> dates) =>
      dates.reduce((a, b) => a.isBefore(b) ? a : b);

  static DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  /// Different days logged so far, and the days to judge the habit over.
  ///
  /// Days before the first record are not held against the user, and neither is the
  /// last day of the period while nothing is logged on it: it may not be over yet.
  static ({int logged, int tracked}) habitDays(
    Iterable<DateTime?> dates,
    DateTime start,
    DateTime end,
  ) {
    final logged = dates.whereType<DateTime>().where((d) => !d.isAfter(end)).toSet();
    if (logged.isEmpty) return (logged: 0, tracked: 0);
    final begin = _latest(start, _earliest(logged));
    return (
      logged: logged.length,
      tracked: daysBetween(begin, end) + (logged.contains(end) ? 1 : 0),
    );
  }

  /// Doses logged against doses expected, each medicine counted from its own first dose.
  static ({double? adherence, int taken, int expected, int daysLogged}) medicationAdherence(
    List<LocalMedication> activePrescriptions,
    List<({int medicationId, DateTime? date})> intakes,
    DateTime start,
    DateTime end,
  ) {
    var taken = 0, expected = 0, daysLogged = 0;
    for (final rx in activePrescriptions) {
      final dates = [
        for (final i in intakes)
          if (i.medicationId == rx.id && i.date != null && !i.date!.isAfter(end)) i.date!,
      ];
      final days = dates.toSet().length;
      daysLogged = math.max(daysLogged, days);
      if (days < habitMinDays) continue;
      final int frequency = math.max(1, rx.frequency);
      final begin = _latest(start, _earliest(dates));
      // On the last day only the doses already logged are expected
      final int rxExpected = frequency * daysBetween(begin, end) +
          math.min(frequency, dates.where((d) => d == end).length);
      taken += math.min(rxExpected, dates.where((d) => !d.isBefore(start)).length);
      expected += rxExpected;
    }
    return (
      adherence: expected == 0 ? null : double.parse((taken / expected).toStringAsFixed(4)),
      taken: taken,
      expected: expected,
      daysLogged: daysLogged,
    );
  }

  /// Rating for a score that rests on very few days, so it does not sound final.
  static String earlyRatingLabel(int controlScore) {
    if (controlScore >= 70) return 'Good So Far';
    if (controlScore >= 46) return 'Fair So Far';
    return 'Needs Attention';
  }

  /// Compares the period with the user's own earlier readings.
  static PersonalTrend? _trend(
    String label,
    String unit,
    List<(DateTime, double)> readings,
    DateTime start,
    DateTime end, {
    required double targetLow,
    required double targetHigh,
    required double minChange,
  }) {
    final usualStart = _addDays(start, -usualDays);
    final now = readings.where((r) => !r.$1.isBefore(start) && !r.$1.isAfter(end)).toList();
    final before =
        readings.where((r) => !r.$1.isBefore(usualStart) && r.$1.isBefore(start)).toList();
    int days(List<(DateTime, double)> list) => list.map((r) => r.$1).toSet().length;
    if (days(now) < habitMinDays || days(before) < habitMinDays) return null;

    double mean(List<(DateTime, double)> list) =>
        list.fold<double>(0, (sum, r) => sum + r.$2) / list.length;
    double offTarget(double v) => math.max(math.max(targetLow - v, v - targetHigh), 0.0);
    final average = mean(now);
    final usual = mean(before);

    final text = '$label averages ${average.round()} $unit';
    final usualText = 'your usual ${usual.round()}';
    if (offTarget(average) == 0 && offTarget(usual) == 0) {
      return PersonalTrend(direction: 'steady', text: '$text, within target like $usualText.');
    }
    if ((average - usual).abs() < minChange) {
      return PersonalTrend(direction: 'steady', text: '$text, close to $usualText.');
    }
    if (offTarget(average) < offTarget(usual)) {
      return PersonalTrend(
        direction: 'improving',
        text: '$text, closer to target than $usualText. '
            'If this continues, your score is likely to rise.',
      );
    }
    return PersonalTrend(
      direction: 'worsening',
      text: '$text, further from target than $usualText. '
          'If this continues, your score is likely to drop.',
    );
  }

  static List<PersonalTrend> trends({
    required List<(DateTime, double)> fasting,
    required List<(DateTime, double)> otherGlucose,
    required List<(DateTime, double)> systolic,
    required DateTime start,
    required DateTime end,
  }) =>
      [
        _trend('Fasting blood sugar', 'mg/dL', fasting, start, end,
            targetLow: 80, targetHigh: 130, minChange: 10),
        _trend('Blood sugar after meals', 'mg/dL', otherGlucose, start, end,
            targetLow: 70, targetHigh: 180, minChange: 10),
        _trend('Upper blood pressure', 'mmHg', systolic, start, end,
            targetLow: 90, targetHigh: 130, minChange: 5),
      ].whereType<PersonalTrend>().toList();

  /// What the score rests on, in words the user can follow.
  static ScoreBasis buildBasis({
    required Iterable<DateTime?> recordDates,
    required DateTime end,
    required Iterable<String> counted,
    required Map<String, int> habitDaysLogged,
    required List<PersonalTrend> trends,
  }) {
    final oldest = _addDays(end, -(historyDays - 1));
    final days = recordDates
        .whereType<DateTime>()
        .where((d) => !d.isBefore(oldest) && !d.isAfter(end))
        .toSet();

    // Today may not be logged yet, so a streak can also end yesterday
    var day = days.contains(end) ? end : _addDays(end, -1);
    var streak = 0;
    while (days.contains(day)) {
      streak++;
      day = _addDays(day, -1);
    }

    final n = days.length;
    final (stage, note) = n < habitMinDays
        ? (
            'early',
            'Early estimate from $n day${n == 1 ? '' : 's'} of records. '
                'It will become more accurate as you keep logging.',
          )
        : n < familiarDays
            ? ('learning', 'Based on $n days of records. DiaCare is still learning your routine.')
            : (
                'familiar',
                'Based on $n days of records. DiaCare is now familiar with your routine.',
              );

    return ScoreBasis(
      stage: stage,
      daysRecorded: n,
      streakDays: streak,
      note: note,
      counted: [
        for (final e in indicatorLabels.entries)
          if (counted.contains(e.key)) e.value,
      ],
      learning: [
        for (final e in habitDaysLogged.entries)
          if (e.value < habitMinDays)
            LearningHabit(area: e.key, daysLogged: e.value, daysNeeded: habitMinDays),
      ],
      trends: trends,
    );
  }
}
