import 'package:diacare/models/local_blood_pressure.dart';
import 'package:diacare/models/local_blood_sugar.dart';
import 'package:diacare/models/local_body_measurement.dart';
import 'package:diacare/models/local_food_intake.dart';
import 'package:diacare/models/local_medication.dart';
import 'package:diacare/models/local_medication_intake.dart';
import 'package:diacare/models/local_physical_activity.dart';
import 'package:diacare/models/local_symptom.dart';
import 'package:diacare/services/clinical_scoring_service.dart';
import 'package:diacare/widgets/date_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 5);
  String isoDaysAgo(int days) =>
      Datepicker.formatIsoDate(today.subtract(Duration(days: days)));

  test('Empty logs return insufficientData=true instead of 100/100', () {
    final s = ClinicalScoringService.computeSummary(
      bloodSugars: const [],
      bloodPressures: const [],
      foodIntakes: const [],
      activities: const [],
      prescriptions: const [],
      medicationIntakes: const [],
      bodyMeasurements: const [],
      symptoms: const [],
      startDate: today.subtract(const Duration(days: 6)),
      endDate: today,
    );
    expect(s.insufficientData, isTrue);
    expect(s.controlScore, isNull);
    expect(s.cdriScore, isNull);
    expect(s.riskLevel, 'Insufficient Data');
    expect(s.medicationApplicable, isFalse);
  });

  test('Optimal mmol/L glucose, segregated HbA1c, lifestyle-only N/A meds, WHO 30d scaling', () {
    final sugars = [
      // 5.5 mmol/L ≈ 99.1 mg/dL (optimal fasting)
      LocalBloodSugar(
        userid: 1,
        typeMeasurement: 'Fasting',
        mealRelation: 'Before Breakfast',
        level: 5.5,
        unit: 'mmol/L',
        dateTakenOn: isoDaysAgo(0),
        timeTakenOn: '07:30:00',
      ),
      // HbA1c 6.4% must NEVER contaminate mg/dL glucose average
      LocalBloodSugar(
        userid: 1,
        typeMeasurement: 'HbA1c',
        level: 6.4,
        unit: '%',
        dateTakenOn: isoDaysAgo(10),
        timeTakenOn: '09:00:00',
      ),
    ];
    final bps = [
      LocalBloodPressure(
        userid: 1,
        systolic: 118,
        diastolic: 76,
        pulse: 68,
        dateTakenOn: isoDaysAgo(0),
        timeTakenOn: '08:00:00',
      ),
    ];
    final foods = List.generate(
      6,
      (i) => LocalFoodIntake(
        userid: 1,
        foodDescription: 'Balanced meal',
        mealType: 'Lunch',
        portionSize: 'Moderate',
        intakeDate: isoDaysAgo(i),
        intakeTime: '12:30:00',
      ),
    );
    final activities = List.generate(
      6,
      (i) => LocalPhysicalActivity(
        userid: 1,
        exerciseType: 'Walking',
        durationMinutes: 30,
        intensity: 'Moderate',
        exerciseDate: isoDaysAgo(i),
        exerciseTime: '17:00:00',
      ),
    );
    final bmis = [
      LocalBodyMeasurement(
        userid: 1,
        heightCm: 170,
        weightKg: 65,
        bmi: 22.5,
        measurementDate: isoDaysAgo(0),
        measurementTime: '08:00:00',
      ),
    ];
    final syms = [
      LocalSymptom(
        userid: 1,
        symptomName: 'Mild thirst',
        severity: 1,
        recordedDate: isoDaysAgo(0),
        recordedTime: '14:00:00',
      ),
    ];

    final s7 = ClinicalScoringService.computeSummary(
      bloodSugars: sugars,
      bloodPressures: bps,
      foodIntakes: foods,
      activities: activities,
      prescriptions: const [],
      medicationIntakes: const [],
      bodyMeasurements: bmis,
      symptoms: syms,
      startDate: today.subtract(const Duration(days: 6)),
      endDate: today,
    );

    expect(s7.insufficientData, isFalse);
    expect(s7.riskLevel, 'Low');
    expect(s7.controlScore, greaterThanOrEqualTo(85));
    expect(s7.redFlags, isEmpty);
    expect(s7.avgFastingMgdl, closeTo(99.1, 0.2));
    expect(s7.latestHba1c, 6.4);
    expect(s7.medicationApplicable, isFalse);
    expect(s7.medicationAdherence, isNull);
    expect(s7.latestPulse, 68);
    // Activity logged for 6 days so far: 150 min/week over 6 days
    expect(s7.whoTargetMinutes, 128.6);
    // Today bucket includes glucose + bp + food + activity + bmi + symptom = 6
    expect(s7.dailyCounts7d.last, 6.0);

    // A longer period does not add days from before the user started logging activity
    final s30 = ClinicalScoringService.computeSummary(
      bloodSugars: sugars,
      bloodPressures: bps,
      foodIntakes: foods,
      activities: activities,
      prescriptions: const [],
      medicationIntakes: const [],
      bodyMeasurements: bmis,
      symptoms: syms,
      startDate: today.subtract(const Duration(days: 29)),
      endDate: today,
    );
    expect(s30.whoTargetMinutes, 128.6);
    expect(s30.exerciseCompliance, 1.0);
  });

  test('Single severe hypoglycemia excursion cannot be averaged away', () {
    final s = ClinicalScoringService.computeSummary(
      bloodSugars: [
        LocalBloodSugar(
          userid: 1,
          typeMeasurement: 'Fasting',
          level: 110,
          unit: 'mg/dL',
          dateTakenOn: isoDaysAgo(2),
          timeTakenOn: '07:00:00',
        ),
        LocalBloodSugar(
          userid: 1,
          typeMeasurement: 'Fasting',
          level: 112,
          unit: 'mg/dL',
          dateTakenOn: isoDaysAgo(1),
          timeTakenOn: '07:00:00',
        ),
        LocalBloodSugar(
          userid: 1,
          typeMeasurement: 'Fasting',
          level: 48, // Level 2 Hypoglycemia!
          unit: 'mg/dL',
          dateTakenOn: isoDaysAgo(0),
          timeTakenOn: '07:00:00',
        ),
      ],
      bloodPressures: const [],
      foodIntakes: const [],
      activities: const [],
      prescriptions: const [],
      medicationIntakes: const [],
      bodyMeasurements: const [],
      symptoms: const [],
      startDate: today.subtract(const Duration(days: 6)),
      endDate: today,
    );

    expect(s.riskLevel, 'High');
    expect(s.controlScore, lessThanOrEqualTo(30));
    expect(s.redFlags.any((f) => f.toLowerCase().contains('hypoglycemia')), isTrue);

    final offlineAi = s.toLocalAiAnalysisResult();
    expect(offlineAi.controlScore, s.controlScore);
    expect(offlineAi.riskClassification, 'High');
    expect(offlineAi.redFlags, isNotEmpty);
  });

  test('Hypotension, underweight BMI, and active prescription adherence work accurately', () {
    final rx = [
      LocalMedication(
        id: 1,
        userid: 1,
        medicationName: 'Metformin',
        medicationType: 'Oral Tablet',
        dosage: '500mg',
        frequency: 2,
        active: true,
      ),
    ];
    // One of two daily doses for 7 days. Today's second dose is not missed yet: 7 of 13
    final intakes = List.generate(
      7,
      (i) => LocalMedicationIntake(
        userid: 1,
        medicationId: 1,
        dosageTaken: '500mg',
        session: 'Morning',
        intakeDate: isoDaysAgo(i),
        intakeTime: '08:00:00',
      ),
    );
    final s = ClinicalScoringService.computeSummary(
      bloodSugars: const [],
      bloodPressures: [
        LocalBloodPressure(
          userid: 1,
          systolic: 82,
          diastolic: 52,
          dateTakenOn: isoDaysAgo(0),
          timeTakenOn: '08:00:00',
        ),
      ],
      foodIntakes: const [],
      activities: const [],
      prescriptions: rx,
      medicationIntakes: intakes,
      bodyMeasurements: [
        LocalBodyMeasurement(
          userid: 1,
          heightCm: 175,
          weightKg: 48,
          bmi: 15.7, // Severe underweight
          measurementDate: isoDaysAgo(0),
          measurementTime: '08:00:00',
        ),
      ],
      symptoms: const [],
      startDate: today.subtract(const Duration(days: 6)),
      endDate: today,
    );

    expect(s.medicationApplicable, isTrue);
    expect(s.expectedDoses, 13);
    expect(s.medicationAdherence, closeTo(0.538, 0.001));
    expect(s.bmiCategory, 'Underweight');
    expect(s.riskLevel, 'High');
    expect(s.controlScore, lessThanOrEqualTo(30));
    expect(s.redFlags.any((f) => f.toLowerCase().contains('blood pressure')), isTrue);
    expect(s.redFlags.any((f) => f.toLowerCase().contains('underweight')), isTrue);
  });
}
