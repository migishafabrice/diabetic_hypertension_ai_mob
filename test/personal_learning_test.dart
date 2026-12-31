import 'package:diacare/models/local_blood_pressure.dart';
import 'package:diacare/models/local_medication.dart';
import 'package:diacare/models/local_medication_intake.dart';
import 'package:diacare/models/local_physical_activity.dart';
import 'package:diacare/models/score_basis.dart';
import 'package:diacare/services/clinical_scoring_service.dart';
import 'package:diacare/widgets/date_picker.dart';
import 'package:diacare/widgets/score_basis_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 12, 30);
String _daysAgo(int days) =>
    Datepicker.formatIsoDate(DateTime(_today.year, _today.month, _today.day - days));

ClinicalSummary _summary({
  Map<int, int> systolicByDaysAgo = const {0: 118},
  List<int> doseDaysAgo = const [],
  List<int> activityDaysAgo = const [],
  int windowDays = 7,
}) =>
    ClinicalScoringService.computeSummary(
      bloodSugars: const [],
      bloodPressures: [
        for (final e in systolicByDaysAgo.entries)
          LocalBloodPressure(
              userid: 1, systolic: e.value, diastolic: 74, dateTakenOn: _daysAgo(e.key)),
      ],
      foodIntakes: const [],
      activities: [
        for (final d in activityDaysAgo)
          LocalPhysicalActivity(
            userid: 1,
            exerciseType: 'Walking',
            durationMinutes: 30,
            exerciseDate: _daysAgo(d),
            exerciseTime: '08:00:00',
          ),
      ],
      prescriptions: [
        LocalMedication(
          id: 1,
          userid: 1,
          medicationName: 'Metformin',
          medicationType: 'Tablet',
          dosage: '500mg',
          frequency: 1,
        ),
      ],
      medicationIntakes: [
        for (final d in doseDaysAgo)
          LocalMedicationIntake(
            userid: 1,
            medicationId: 1,
            dosageTaken: '500mg',
            session: 'Morning',
            intakeDate: _daysAgo(d),
            intakeTime: '08:00:00',
          ),
      ],
      bodyMeasurements: const [],
      symptoms: const [],
      startDate: DateTime(_today.year, _today.month, _today.day - windowDays + 1),
      endDate: _today,
    );

void main() {
  test('one day of records is an early estimate and never low adherence', () {
    final s = _summary(doseDaysAgo: [0]);
    expect(s.basis.stage, 'early');
    expect(s.ratingLabel, 'Good So Far');
    expect(s.medicationAdherence, isNull);
    expect(s.subRisks.containsKey('medication_adherence'), isFalse);
    expect(s.attentionPoints.where((p) => p.contains('Medication')), isEmpty);
    expect(s.basis.learningHabit('medicationAdherence')!.daysLogged, 1);

    final ai = s.toLocalAiAnalysisResult();
    expect(ai.confidence.level, 'Low');
    final med =
        ai.selfManagement!.behaviors.singleWhere((b) => b.area == 'medicationAdherence');
    expect(med.status, 'notApplicable');
    expect(med.guidance, contains('Good start'));
  });

  test('a dangerous reading still warns on the first day', () {
    final s = _summary(systolicByDaysAgo: {0: 190});
    expect(s.basis.stage, 'early');
    expect(s.riskLevel, 'High');
    expect(s.controlScore, lessThanOrEqualTo(30));
    expect(s.ratingLabel, 'Needs Attention');
    expect(s.redFlags, isNotEmpty);
  });

  test('consecutive days count from the first dose, not from a full week', () {
    final s = _summary(doseDaysAgo: [0, 1, 2]);
    expect(s.expectedDoses, 3);
    expect(s.medicationAdherence, 1.0);
    expect(s.basis.streakDays, 3);
    expect(s.basis.learningHabit('medicationAdherence'), isNull);
  });

  test('today does not count as missed until it is over', () {
    expect(_summary(doseDaysAgo: [1, 2, 3]).medicationAdherence, 1.0);
  });

  test('doses missed after the habit is known do lower adherence', () {
    // Daily for two weeks, then only one dose in the last seven days
    final s = _summary(doseDaysAgo: [3, for (var d = 7; d < 21; d++) d]);
    expect(s.basis.stage, 'familiar');
    expect(s.dosesTaken, 1);
    expect(s.expectedDoses, 6);
    expect(s.medicationAdherence, closeTo(0.1667, 0.0001));
    expect(s.attentionPoints.any((p) => p.contains('Medication')), isTrue);
  });

  test('the activity target covers the days the user has been logging activity', () {
    expect(_summary(activityDaysAgo: [0, 1, 2]).whoTargetMinutes, closeTo(64.3, 0.01));
    expect(
      _summary(activityDaysAgo: [0, 20, 40], windowDays: 30).whoTargetMinutes,
      closeTo(642.9, 0.01),
    );
  });

  group('trends against the usual readings of the user', () {
    Map<int, int> readings(int usual, int recent) => {
          for (var d = 0; d < 5; d++) d: recent,
          for (var d = 10; d < 20; d++) d: usual,
        };
    String? direction(int usual, int recent) =>
        _summary(systolicByDaysAgo: readings(usual, recent)).basis.trends.firstOrNull?.direction;

    test('improving, worsening and steady', () {
      expect(direction(150, 138), 'improving');
      expect(direction(128, 142), 'worsening');
      expect(direction(142, 143), 'steady');
      expect(direction(110, 125), 'steady');
    });
    test('none without enough history', () {
      expect(_summary(systolicByDaysAgo: {0: 120, 1: 120, 2: 120}).basis.trends, isEmpty);
    });
    test('none next to a safety alert', () => expect(direction(150, 185), isNull));
  });

  testWidgets('the panel explains the score, and an older server is accepted', (tester) async {
    expect(ScoreBasis.fromJson(null), isNull);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ScoreBasisPanel(basis: _summary(doseDaysAgo: [0]).basis)),
    ));
    expect(find.text('Early estimate'), findsOneWidget);
    expect(find.textContaining('from 1 day of records'), findsOneWidget);
    expect(find.text('Counted: blood pressure'), findsOneWidget);
    expect(find.textContaining('medication (1 of 3 days)'), findsOneWidget);
  });
}
