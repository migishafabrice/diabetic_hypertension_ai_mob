import 'dart:math' as math;

import '../database/blood_pressure_dao.dart';
import '../database/blood_sugar_dao.dart';
import '../database/body_measurement_dao.dart';
import '../database/food_intake_dao.dart';
import '../database/medication_dao.dart';
import '../database/medication_intake_dao.dart';
import '../database/physical_activity_dao.dart';
import '../database/symptom_dao.dart';
import '../models/ai_analysis_models.dart';
import '../models/local_blood_pressure.dart';
import '../models/local_blood_sugar.dart';
import '../models/local_body_measurement.dart';
import '../models/local_food_intake.dart';
import '../models/local_medication.dart';
import '../models/local_medication_intake.dart';
import '../models/local_physical_activity.dart';
import '../models/local_symptom.dart';
import '../models/local_user.dart';
import '../models/recommendation_categories.dart';
import '../models/score_basis.dart';
import '../widgets/components.dart';
import 'personal_learning.dart';

class GlucosePoint {
  final DateTime date;
  final double mgDl;
  final bool isFasting;
  const GlucosePoint({
    required this.date,
    required this.mgDl,
    required this.isFasting,
  });
}

class ClinicalSummary {
  final DateTime startDate;
  final DateTime endDate;
  final int windowDays;
  final bool insufficientData;
  final int? controlScore; // 0-100 (higher = better)
  final double? cdriScore; // 0.0-1.0 (higher = worse)
  final String riskLevel; // Low | Moderate | High | Insufficient Data
  final String ratingLabel; // Optimal Control | Good Control | Moderate Control | Needs Attention | No Data Yet
  final double completeness;
  final Map<String, double> subRisks;
  final List<String> redFlags;
  final List<String> dataGaps;
  final List<String> positivePoints;
  final List<String> attentionPoints;
  final List<String> recommendations;
  final String summaryExplanation;
  final ScoreBasis basis;

  // Normalized metrics
  final int glucoseCount;
  final double? avgFastingMgdl;
  final double? avgPostprandialMgdl;
  final double? avgGlucoseMgdl;
  final double? latestGlucoseMgdl;
  final bool latestGlucoseIsFasting;
  final double? latestHba1c;
  final List<GlucosePoint> glucoseTrend;

  final int bpCount;
  final double? avgSystolic;
  final double? avgDiastolic;
  final int? latestSystolic;
  final int? latestDiastolic;
  final int? latestPulse;
  final double? avgPulse;

  final int activityCount;
  final int totalActivityMinutes;
  final int totalCaloriesBurned;
  final double whoTargetMinutes;
  final double? exerciseCompliance;

  final int foodCount;
  final int totalCaloriesIntake;
  final double dietLoggingRate;
  final double? dietCompliance;
  final Map<String, int> portionBreakdown;

  final bool medicationApplicable;
  final int activePrescriptionCount;
  final int dosesTaken;
  final int expectedDoses;
  final double? medicationAdherence;

  final int bmiCount;
  final double? latestBmi;
  final String? bmiCategory;

  final int symptomCount;
  final double symptomBurden0To10;
  final bool severeSymptomFlag;
  final List<LocalSymptom> recentSymptoms;

  final int totalLogs;
  final List<double> dailyCounts7d; // ordered oldest -> newest (7 buckets ending at endDate)
  final List<String> dailyLabels7d;
  final DateTime? lastRecordedAt;

  const ClinicalSummary({
    required this.startDate,
    required this.endDate,
    required this.windowDays,
    required this.insufficientData,
    required this.controlScore,
    required this.cdriScore,
    required this.riskLevel,
    required this.ratingLabel,
    required this.completeness,
    required this.subRisks,
    required this.redFlags,
    required this.dataGaps,
    required this.positivePoints,
    required this.attentionPoints,
    required this.recommendations,
    required this.summaryExplanation,
    required this.basis,
    required this.glucoseCount,
    required this.avgFastingMgdl,
    required this.avgPostprandialMgdl,
    required this.avgGlucoseMgdl,
    required this.latestGlucoseMgdl,
    required this.latestGlucoseIsFasting,
    required this.latestHba1c,
    required this.glucoseTrend,
    required this.bpCount,
    required this.avgSystolic,
    required this.avgDiastolic,
    required this.latestSystolic,
    required this.latestDiastolic,
    required this.latestPulse,
    required this.avgPulse,
    required this.activityCount,
    required this.totalActivityMinutes,
    required this.totalCaloriesBurned,
    required this.whoTargetMinutes,
    required this.exerciseCompliance,
    required this.foodCount,
    required this.totalCaloriesIntake,
    required this.dietLoggingRate,
    required this.dietCompliance,
    required this.portionBreakdown,
    required this.medicationApplicable,
    required this.activePrescriptionCount,
    required this.dosesTaken,
    required this.expectedDoses,
    required this.medicationAdherence,
    required this.bmiCount,
    required this.latestBmi,
    required this.bmiCategory,
    required this.symptomCount,
    required this.symptomBurden0To10,
    required this.severeSymptomFlag,
    required this.recentSymptoms,
    required this.totalLogs,
    required this.dailyCounts7d,
    required this.dailyLabels7d,
    required this.lastRecordedAt,
  });

  /// Converts this local clinical summary into an offline-ready AiAnalysisResult
  /// with exact parity to backend `build_deterministic_analysis`.
  AiAnalysisResult toLocalAiAnalysisResult() {
    final confLevel = insufficientData
        ? 'Low'
        : basis.isEarly
            ? 'Low'
        : (completeness >= 0.75 && totalLogs >= 7 && basis.stage == 'familiar')
            ? 'High'
            : (completeness >= 0.45 && totalLogs >= 3)
                ? 'Moderate'
                : 'Low';
    final confReason = insufficientData
        ? 'Insufficient core vital sign logs in the selected date range.'
        : basis.isEarly
            ? basis.note
            : 'Offline clinical summary based on $totalLogs logs covering ${(completeness * 100).round()}% of indicators.';

    final confidence = ConfidenceInfo(
      level: confLevel,
      reason: confReason,
      dataGaps: dataGaps,
    );

    if (insufficientData) {
      return AiAnalysisResult(
        provider: 'clinical_engine_offline',
        model: 'deterministic-clinical-v2',
        insufficientData: true,
        controlScore: null,
        cdriScore: null,
        riskClassification: 'Insufficient Data',
        ratingLabel: 'No Data Yet',
        redFlags: redFlags,
        confidence: confidence,
        basis: basis,
        contributingFactors: const [],
        recommendations: recommendations,
        formattedText: summaryExplanation,
        categorizedInsights: CategorizedHealthInsights(
          summary: summaryExplanation,
          source: 'local',
        ),
      );
    }

    final vitals = <VitalSignInsight>[];
    final factors = <String>[...redFlags];

    if (avgFastingMgdl != null) {
      final g = avgFastingMgdl!;
      late String st;
      late String gd;
      if (g < 54) {
        st = 'critical';
        gd = 'Critically low fasting glucose (< 54 mg/dL). Treat immediately with 15g fast-acting carbs and seek medical guidance.';
        factors.add('Severe hypoglycemia (${g.round()} mg/dL)');
      } else if (g < 70) {
        st = 'low';
        gd = 'Low fasting glucose (< 70 mg/dL). Treat hypoglycemia promptly and review medications/meals with your clinician.';
        factors.add('Low blood glucose (${g.round()} mg/dL)');
      } else if (g <= 130) {
        st = 'good';
        gd = 'Within the ADA fasting target (80–130 mg/dL). Maintain your current routine.';
      } else if (g <= 180) {
        st = 'elevated';
        gd = 'Moderately above ADA fasting target (80–130 mg/dL). Review evening portions and daily activity.';
        factors.add('Elevated fasting glucose (${g.round()} mg/dL)');
      } else {
        st = g < 300 ? 'high' : 'critical';
        gd = 'Markedly elevated fasting glucose. Hydrate, recheck readings, and consult your healthcare provider.';
        factors.add('High fasting glucose (${g.round()} mg/dL)');
      }
      vitals.add(VitalSignInsight(
        metric: 'Fasting Glucose',
        valueLabel: '${g.round()} mg/dL',
        status: st,
        guidance: gd,
      ));
    } else if (avgPostprandialMgdl != null) {
      final g = avgPostprandialMgdl!;
      late String st;
      late String gd;
      if (g < 70) {
        st = g < 54 ? 'critical' : 'low';
        gd = 'Low blood glucose (< 70 mg/dL). Treat promptly and review with your clinician.';
        factors.add('Low blood glucose (${g.round()} mg/dL)');
      } else if (g < 180) {
        st = 'good';
        gd = 'Within the ADA post-meal target (< 180 mg/dL). Keep balancing portions and activity.';
      } else {
        st = g < 300 ? 'high' : 'critical';
        gd = 'Above the ADA post-meal target (< 180 mg/dL). Focus on lower-glycemic portions and post-meal walking.';
        factors.add('Elevated post-meal glucose (${g.round()} mg/dL)');
      }
      vitals.add(VitalSignInsight(
        metric: 'Post-Meal / Random Glucose',
        valueLabel: '${g.round()} mg/dL',
        status: st,
        guidance: gd,
      ));
    }

    if (latestHba1c != null) {
      final h = latestHba1c!;
      final st = h < 7.0
          ? 'good'
          : (h < 8.0 ? 'elevated' : (h < 10.0 ? 'high' : 'critical'));
      final gd = h < 7.0
          ? 'Meets the ADA T2D HbA1c target (< 7.0%).'
          : 'Above the ADA T2D HbA1c target (< 7.0%). Review long-term trends with your clinician.';
      if (h >= 7.0) factors.add('Above-target HbA1c (${h.toStringAsFixed(1)}%)');
      vitals.add(VitalSignInsight(
        metric: 'HbA1c',
        valueLabel: '${h.toStringAsFixed(1)}%',
        status: st,
        guidance: gd,
      ));
    }

    if (avgSystolic != null && avgDiastolic != null) {
      final s = avgSystolic!;
      final d = avgDiastolic!;
      late String st;
      late String gd;
      if (s < 90 || d < 60) {
        st = (s < 80 || d < 50) ? 'critical' : 'low';
        gd = 'Blood pressure is low (< 90/60 mmHg). Re-check while seated and consult a clinician if dizzy.';
        factors.add('Low blood pressure (${s.round()}/${d.round()} mmHg)');
      } else if (s >= 180 || d >= 120) {
        st = 'critical';
        gd = 'Severely elevated blood pressure (>= 180/120 mmHg). Rest and seek urgent medical evaluation.';
        factors.add('Severely high BP (${s.round()}/${d.round()} mmHg)');
      } else if (s >= 140 || d >= 90) {
        st = 'high';
        gd = 'High blood pressure (ADA/ACC target < 130/80 mmHg). Reduce sodium, monitor daily, and consult your clinician.';
        factors.add('High blood pressure (${s.round()}/${d.round()} mmHg)');
      } else if (s >= 130 || d >= 80) {
        st = 'elevated';
        gd = 'Mildly elevated above < 130/80 mmHg. Focus on sodium reduction and regular activity.';
        factors.add('Elevated BP (${s.round()}/${d.round()} mmHg)');
      } else {
        st = 'good';
        gd = 'Within the ADA/ACC target (< 130/80 mmHg). Maintain your current habits.';
      }
      vitals.add(VitalSignInsight(
        metric: 'Blood Pressure',
        valueLabel: '${s.round()}/${d.round()} mmHg',
        status: st,
        guidance: gd,
      ));
    }

    if (latestBmi != null) {
      final b = latestBmi!;
      final st = b < 18.5
          ? 'low'
          : (b < 25.0 ? 'good' : (b < 30.0 ? 'elevated' : 'high'));
      final gd = b < 18.5
          ? 'BMI is Underweight (< 18.5 kg/m²). Discuss healthy nutrition with your clinician.'
          : (b < 25.0
              ? 'Within the WHO healthy BMI range (18.5–24.9 kg/m²).'
              : 'Above WHO healthy BMI range (18.5–24.9 kg/m²). Gradual nutrition and activity habits improve insulin sensitivity.');
      vitals.add(VitalSignInsight(
        metric: 'BMI',
        valueLabel: '${b.toStringAsFixed(1)} kg/m² (${bmiCategory ?? ''})',
        status: st,
        guidance: gd,
      ));
    }

    final behaviors = <BehaviorInsight>[
      for (final habit in basis.learning)
        BehaviorInsight(area: habit.area, status: 'notApplicable', guidance: habit.guidance),
    ];
    if (!medicationApplicable) {
      behaviors.add(const BehaviorInsight(
        area: 'medicationAdherence',
        status: 'notApplicable',
        guidance: 'No active prescriptions logged. Managing diabetes through lifestyle; keep monitoring vitals regularly.',
      ));
    } else if (medicationAdherence != null) {
      final adh = medicationAdherence!;
      behaviors.add(BehaviorInsight(
        area: 'medicationAdherence',
        status: adh >= 0.85 ? 'good' : 'needsImprovement',
        guidance:
            'Medication adherence is ${(adh * 100).round()}% ($dosesTaken/$expectedDoses expected doses logged). '
            '${adh >= 0.85 ? 'Great consistency!' : 'Use daily reminders to improve consistency.'}',
      ));
    }

    final actOk = totalActivityMinutes >= whoTargetMinutes;
    if (basis.learningHabit('exercise') == null) {
      behaviors.add(BehaviorInsight(
        area: 'exercise',
        status: actOk ? 'good' : 'needsImprovement',
        guidance:
            'Logged $totalActivityMinutes min vs period target of ${whoTargetMinutes.round()} min (WHO 150 min/week). '
            '${actOk ? 'Target met!' : 'Build up gradually with brisk walking or cycling.'}',
      ));
    }

    if (dietCompliance != null) {
      behaviors.add(BehaviorInsight(
        area: 'diet',
        status: dietCompliance! >= 0.75 ? 'good' : 'needsImprovement',
        guidance:
            'Diet score ${(dietCompliance! * 100).round()}% (Portions — Light: ${portionBreakdown['Light'] ?? 0}, Moderate: ${portionBreakdown['Moderate'] ?? 0}, Heavy: ${portionBreakdown['Heavy'] ?? 0}).',
      ));
    }

    final symInsights = recentSymptoms.take(5).map((s) {
      final sev = s.severity ?? 1;
      return SymptomInsight(
        symptom: s.symptomName,
        status: sev >= 5 ? 'urgent' : (sev >= 3 ? 'concerning' : 'good'),
        guidance:
            'Logged with severity $sev/5 on ${s.recordedDate ?? 'recent date'}. '
            '${sev >= 4 ? 'Consult a clinician promptly.' : 'Monitor alongside glucose and meals.'}',
      );
    }).toList();

    final complications = <ComplicationInsight>[];
    if (riskLevel == 'Moderate' || riskLevel == 'High') {
      if ((avgFastingMgdl != null && avgFastingMgdl! > 180) ||
          (latestHba1c != null && latestHba1c! >= 8.0)) {
        complications.add(ComplicationInsight(
          area: 'retinopathy',
          riskLevel: riskLevel,
          insight: 'Sustained elevated glucose increases microvascular risk for eye and nerve health; keep up annual screenings.',
          requiresClinicianReview: true,
        ));
      }
      if ((avgSystolic != null && avgSystolic! >= 140) ||
          (avgDiastolic != null && avgDiastolic! >= 90)) {
        complications.add(ComplicationInsight(
          area: 'cardiovascular',
          riskLevel: (avgSystolic != null && avgSystolic! >= 160) ? 'High' : 'Moderate',
          insight: 'Elevated blood pressure alongside Type 2 Diabetes raises cardiovascular and kidney strain.',
          requiresClinicianReview: true,
        ));
      }
    }

    final uniqueFactors = factors.toSet().take(6).toList();

    return AiAnalysisResult(
      provider: 'clinical_engine_offline',
      model: 'deterministic-clinical-v2',
      insufficientData: false,
      controlScore: controlScore,
      cdriScore: cdriScore,
      riskClassification: riskLevel,
      ratingLabel: ratingLabel,
      redFlags: redFlags,
      confidence: confidence,
      basis: basis,
      contributingFactors: uniqueFactors,
      recommendations: recommendations,
      formattedText: summaryExplanation,
      categorizedInsights: CategorizedHealthInsights(
        cdriScore: cdriScore,
        riskClassification: riskLevel,
        summary: summaryExplanation,
        selfManagement: SelfManagementTips(
          vitalSigns: vitals,
          behaviors: behaviors,
        ),
        symptomAnalysis: SymptomAnalysis(
          symptoms: symInsights,
          complicationPredictions: complications,
        ),
        source: 'local',
      ),
    );
  }
}

/// Unified clinical scoring engine mirroring `diacare_ml/cdri/cdri_calculator.py`
/// and `health-backend/app/services/clinical_analytics_service.py` 1:1.
class ClinicalScoringService {
  static const double mmolToMgdl = 18.0182;

  static const Map<String, double> clinicalWeights = {
    'glucose': 0.26,
    'hba1c': 0.20,
    'blood_pressure': 0.14,
    'medication_adherence': 0.14,
    'physical_activity': 0.09,
    'dietary_behaviour': 0.07,
    'bmi': 0.05,
    'reported_symptoms': 0.05,
  };

  static const Map<String, double> _portionScores = {
    'light': 0.90,
    'moderate': 1.00,
    'heavy': 0.40,
  };

  static const Map<int, double> _severityWeights = {
    1: 0.15,
    2: 0.30,
    3: 0.55,
    4: 0.80,
    5: 1.00,
  };

  static double normalizeGlucoseMgdl(double level, String? unit) {
    final u = (unit ?? 'mg/dL').trim().toLowerCase();
    if (u.contains('mmol')) {
      return double.parse((level * mmolToMgdl).toStringAsFixed(2));
    }
    return level;
  }

  static bool isHbA1cRecord(String? typeMeasurement, [String? unit]) {
    final t = (typeMeasurement ?? '').trim().toLowerCase();
    final u = (unit ?? '').trim().toLowerCase();
    return u == '%' ||
        t.contains('hba1c') ||
        t.contains('h1ac') ||
        t.contains('a1c');
  }

  static bool isFastingReading(String? typeMeasurement, String? mealRelation) {
    final t = (typeMeasurement ?? '').trim().toLowerCase();
    final m = (mealRelation ?? '').trim().toLowerCase();
    return t.contains('fasting') ||
        m.contains('before breakfast') ||
        m.contains('fasting');
  }

  static String? bmiCategory(double? bmi) {
    if (bmi == null) return null;
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 25.0) return 'Normal';
    if (bmi < 30.0) return 'Overweight';
    return 'Obese';
  }

  static (double, String?) fastingGlucoseRisk(double mgDl) {
    if (mgDl < 54.0) {
      return (1.0, 'Severe hypoglycemia alert: fasting glucose ${mgDl.round()} mg/dL (< 54 mg/dL).');
    }
    if (mgDl < 70.0) {
      return (0.80, 'Hypoglycemia alert: fasting glucose ${mgDl.round()} mg/dL (< 70 mg/dL).');
    }
    if (mgDl < 80.0) {
      return (_round4(0.15 * (80.0 - mgDl) / 10.0), null);
    }
    if (mgDl <= 130.0) return (0.0, null);
    if (mgDl <= 180.0) {
      return (_round4(0.20 + 0.40 * (mgDl - 130.0) / 50.0), null);
    }
    if (mgDl <= 250.0) {
      return (_round4(0.60 + 0.30 * (mgDl - 180.0) / 70.0), null);
    }
    if (mgDl < 300.0) {
      return (_round4(0.90 + 0.10 * (mgDl - 250.0) / 50.0), null);
    }
    return (1.0, 'Severe hyperglycemia alert: fasting glucose ${mgDl.round()} mg/dL (>= 300 mg/dL).');
  }

  static (double, String?) postprandialGlucoseRisk(double mgDl) {
    if (mgDl < 54.0) {
      return (1.0, 'Severe hypoglycemia alert: blood glucose ${mgDl.round()} mg/dL (< 54 mg/dL).');
    }
    if (mgDl < 70.0) {
      return (0.80, 'Hypoglycemia alert: blood glucose ${mgDl.round()} mg/dL (< 70 mg/dL).');
    }
    if (mgDl <= 140.0) return (0.0, null);
    if (mgDl < 180.0) {
      return (_round4(0.15 * (mgDl - 140.0) / 40.0), null);
    }
    if (mgDl <= 250.0) {
      return (_round4(0.35 + 0.45 * (mgDl - 180.0) / 70.0), null);
    }
    if (mgDl < 300.0) {
      return (_round4(0.80 + 0.20 * (mgDl - 250.0) / 50.0), null);
    }
    return (1.0, 'Severe hyperglycemia alert: blood glucose ${mgDl.round()} mg/dL (>= 300 mg/dL).');
  }

  static (double, String?) hba1cRisk(double pct) {
    if (pct < 7.0) return (0.0, null);
    if (pct < 8.0) return (_round4(0.25 + 0.30 * (pct - 7.0)), null);
    if (pct < 9.0) return (_round4(0.55 + 0.25 * (pct - 8.0)), null);
    if (pct < 10.0) return (_round4(0.80 + 0.20 * (pct - 9.0)), null);
    return (1.0, 'Severely elevated HbA1c (${pct.toStringAsFixed(1)}% >= 10.0%): urgent clinical review advised.');
  }

  static (double, String?) bloodPressureRisk(double systolic, double? diastolic) {
    final label = diastolic != null
        ? '${systolic.round()}/${diastolic.round()}'
        : '${systolic.round()}';
    if (systolic < 80.0 || (diastolic != null && diastolic < 50.0)) {
      return (1.0, 'Severe hypotension alert: blood pressure $label mmHg.');
    }
    if (systolic < 90.0 || (diastolic != null && diastolic < 60.0)) {
      return (0.70, 'Low blood pressure alert: blood pressure $label mmHg (< 90/60 mmHg).');
    }
    if (systolic >= 180.0 || (diastolic != null && diastolic >= 120.0)) {
      return (1.0, 'Hypertensive crisis alert: blood pressure $label mmHg (>= 180/120 mmHg).');
    }
    if (systolic >= 140.0 || (diastolic != null && diastolic >= 90.0)) {
      final sysScore = math.min(0.90, 0.65 + math.max(0.0, systolic - 140.0) / 40.0 * 0.25);
      final diaScore = diastolic != null
          ? math.min(0.90, 0.65 + math.max(0.0, diastolic - 90.0) / 30.0 * 0.25)
          : 0.0;
      return (_round4(math.max(sysScore, diaScore)), null);
    }
    if (systolic >= 130.0 || (diastolic != null && diastolic >= 80.0)) {
      final sysScore = 0.30 + math.max(0.0, systolic - 130.0) / 10.0 * 0.20;
      final diaScore = diastolic != null
          ? 0.30 + math.max(0.0, diastolic - 80.0) / 10.0 * 0.20
          : 0.0;
      return (_round4(math.max(sysScore, diaScore)), null);
    }
    return (0.0, null);
  }

  static (double, String?) bmiRisk(double bmi) {
    if (bmi < 16.0) {
      return (0.85, 'Severe underweight alert: BMI ${bmi.toStringAsFixed(1)} kg/m² (< 16.0).');
    }
    if (bmi < 18.5) {
      return (_round4(0.35 + 0.50 * (18.5 - bmi) / 2.5), null);
    }
    if (bmi < 25.0) return (0.0, null);
    if (bmi < 30.0) {
      return (_round4(0.20 + 0.25 * (bmi - 25.0) / 5.0), null);
    }
    if (bmi < 35.0) {
      return (_round4(0.50 + 0.25 * (bmi - 30.0) / 5.0), null);
    }
    return (_round4(math.min(0.95, 0.75 + 0.20 * math.min(1.0, (bmi - 35.0) / 10.0))), null);
  }

  static String cdriCategory(double cdri) {
    if (cdri < 0.30) return 'Low';
    if (cdri < 0.55) return 'Moderate';
    return 'High';
  }

  static String controlRatingLabel(int controlScore) {
    if (controlScore >= 85) return 'Optimal Control';
    if (controlScore >= 70) return 'Good Control';
    if (controlScore >= 46) return 'Moderate Control';
    return 'Needs Attention';
  }

  /// Pure computation from in-memory lists — ideal for both UI and unit tests.
  static ClinicalSummary computeSummary({
    required List<LocalBloodSugar> bloodSugars,
    required List<LocalBloodPressure> bloodPressures,
    required List<LocalFoodIntake> foodIntakes,
    required List<LocalPhysicalActivity> activities,
    required List<LocalMedication> prescriptions,
    required List<LocalMedicationIntake> medicationIntakes,
    required List<LocalBodyMeasurement> bodyMeasurements,
    required List<LocalSymptom> symptoms,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    final now = DateTime.now();
    final rawEnd = endDate ?? now;
    final rawStart = startDate ?? rawEnd.subtract(const Duration(days: 6));
    var effStart = DateTime(rawStart.year, rawStart.month, rawStart.day);
    var effEnd = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
    if (effStart.isAfter(effEnd)) {
      final tmp = effStart;
      effStart = effEnd;
      effEnd = tmp;
    }
    final windowDays = effEnd.difference(effStart).inDays + 1;
    final hba1cLookback = effEnd.subtract(const Duration(days: 90));
    final bmiLookback = effEnd.subtract(const Duration(days: 180));

    bool inRange(String? dateStr, DateTime s, DateTime e) {
      final d = _parseDateOnly(dateStr);
      if (d == null) return false;
      return !d.isBefore(s) && !d.isAfter(e);
    }

    final bsWin = bloodSugars.where((r) => inRange(r.dateTakenOn, effStart, effEnd)).toList();
    final bpWin = bloodPressures.where((r) => inRange(r.dateTakenOn, effStart, effEnd)).toList();
    final fiWin = foodIntakes.where((r) => inRange(r.intakeDate, effStart, effEnd)).toList();
    final paWin = activities.where((r) => inRange(r.exerciseDate, effStart, effEnd)).toList();
    final miWin = medicationIntakes.where((r) => inRange(r.intakeDate, effStart, effEnd)).toList();
    final bmWin = bodyMeasurements.where((r) => inRange(r.measurementDate, effStart, effEnd)).toList();
    final symWin = symptoms.where((r) => inRange(r.recordedDate, effStart, effEnd)).toList();

    // HbA1c segregated (90-day clinical window)
    final hba1cRecs = bloodSugars
        .where((r) =>
            isHbA1cRecord(r.typeMeasurement, r.unit) &&
            inRange(r.dateTakenOn, hba1cLookback, effEnd))
        .toList();
    final latestHba1c = hba1cRecs.isNotEmpty
        ? double.parse(hba1cRecs.first.level.toStringAsFixed(2))
        : null;

    // Glucose normalized to mg/dL, strictly excluding HbA1c
    final fastingVals = <double>[];
    final postprandialVals = <double>[];
    final allGlucoseVals = <double>[];
    final trendPoints = <GlucosePoint>[];
    bool latestIsFasting = false;

    for (final r in bsWin) {
      if (isHbA1cRecord(r.typeMeasurement, r.unit)) continue;
      final mgDl = normalizeGlucoseMgdl(r.level, r.unit);
      final fasting = isFastingReading(r.typeMeasurement, r.mealRelation);
      if (allGlucoseVals.isEmpty) {
        latestIsFasting = fasting;
      }
      allGlucoseVals.add(mgDl);
      if (fasting) {
        fastingVals.add(mgDl);
      } else {
        postprandialVals.add(mgDl);
      }
      final dt = _combineDateTime(r.dateTakenOn, r.timeTakenOn);
      if (dt != null) {
        trendPoints.add(GlucosePoint(date: dt, mgDl: mgDl, isFasting: fasting));
      }
    }
    trendPoints.sort((a, b) => a.date.compareTo(b.date));

    final avgFasting = _avgDouble(fastingVals);
    final avgPost = _avgDouble(postprandialVals);
    final avgGlucose = _avgDouble(allGlucoseVals);
    final latestGlucose = allGlucoseVals.isNotEmpty ? allGlucoseVals.first : null;

    // BP & Heart Rate (pulse)
    final avgSys = bpWin.isNotEmpty
        ? _round1(bpWin.fold<int>(0, (s, r) => s + r.systolic) / bpWin.length)
        : null;
    final avgDia = bpWin.isNotEmpty
        ? _round1(bpWin.fold<int>(0, (s, r) => s + r.diastolic) / bpWin.length)
        : null;
    final pulses = bpWin.map((r) => r.pulse).whereType<int>().toList();
    final latestPulse = pulses.isNotEmpty ? pulses.first : null;
    final avgPulse = pulses.isNotEmpty
        ? _round1(pulses.fold<int>(0, (s, p) => s + p) / pulses.length)
        : null;

    // BMI (in-window else 180-day clinical lookback)
    final bmRecent = bmWin.isNotEmpty
        ? bmWin
        : bodyMeasurements
            .where((r) => inRange(r.measurementDate, bmiLookback, effEnd))
            .toList();
    final latestBmi =
        bmRecent.isNotEmpty ? _round1(bmRecent.first.bmi) : null;
    final bmiCat = bmiCategory(latestBmi);

    // Medication adherence: null when there is no active prescription, or too few days
    // of doses logged to judge it yet
    final activeRx = prescriptions.where((p) => p.active).toList();
    final bool medApplicable = activeRx.isNotEmpty;
    final med = PersonalLearning.medicationAdherence(
      activeRx,
      [
        for (final r in medicationIntakes)
          (medicationId: r.medicationId, date: _parseDateOnly(r.intakeDate)),
      ],
      effStart,
      effEnd,
    );
    final double? medAdherence = med.adherence;
    final int expectedDoses = med.expected;
    final int dosesTaken = medAdherence == null ? miWin.length : med.taken;

    // Physical activity scaled to WHO 150 min/week, over the days the user has been logging it
    final activityDays = PersonalLearning.habitDays(
      activities.map((r) => _parseDateOnly(r.exerciseDate)),
      effStart,
      effEnd,
    );
    final activityReady = activityDays.logged >= PersonalLearning.habitMinDays &&
        activityDays.tracked > 0;
    final totalActMins = paWin.fold<int>(0, (s, r) => s + r.durationMinutes);
    final totalCalsBurned =
        paWin.fold<int>(0, (s, r) => s + (r.caloriesBurned ?? 0));
    final whoTarget = _round1(
      150.0 * ((activityReady ? activityDays.tracked : windowDays) / 7.0),
    );
    final double? exerciseCompliance =
        activityReady &&
                (paWin.isNotEmpty || (bsWin.length + bpWin.length + fiWin.length) >= 3)
            ? _round4(math.min(1.0, totalActMins / math.max(1.0, whoTarget)))
            : null;

    // Diet compliance: 50% logging consistency + 50% portion balance
    final portionCounts = <String, int>{'Light': 0, 'Moderate': 0, 'Heavy': 0};
    final dietDays = PersonalLearning.habitDays(
      foodIntakes.map((r) => _parseDateOnly(r.intakeDate)),
      effStart,
      effEnd,
    );
    double dietLoggingRate = 0.0;
    double? dietCompliance;
    final totalCalsIntake = fiWin.fold<int>(0, (s, r) => s + (r.calories ?? 0));
    if (fiWin.isNotEmpty) {
      final distinctDays =
          fiWin.map((r) => r.intakeDate.trim()).where((s) => s.isNotEmpty).toSet();
      dietLoggingRate = _round4(math.min(1.0, distinctDays.length / math.max(1, dietDays.tracked)));
      final scores = <double>[];
      for (final r in fiWin) {
        final rawP = (r.portionSize ?? '').trim().toLowerCase();
        if (_portionScores.containsKey(rawP)) {
          scores.add(_portionScores[rawP]!);
          final cap = '${rawP[0].toUpperCase()}${rawP.substring(1)}';
          portionCounts[cap] = (portionCounts[cap] ?? 0) + 1;
        } else {
          scores.add(0.75);
        }
      }
      final portionBal = scores.fold<double>(0.0, (a, b) => a + b) / scores.length;
      if (dietDays.logged >= PersonalLearning.habitMinDays) {
        dietCompliance = _round4(0.50 * dietLoggingRate + 0.50 * portionBal);
      }
    }

    // Symptom severity burden [0.0 - 10.0]
    double symBurden = 0.0;
    bool severeSymFlag = false;
    if (symWin.isNotEmpty) {
      double weightedSum = 0.0;
      double maxWeight = 0.0;
      for (final r in symWin) {
        final sev = (r.severity ?? 2).clamp(1, 5);
        if (sev >= 5) severeSymFlag = true;
        final w = _severityWeights[sev] ?? 0.30;
        final d = _parseDateOnly(r.recordedDate);
        final daysAgo = d != null ? math.max(0, effEnd.difference(d).inDays) : 0;
        final recency = daysAgo <= 3 ? 1.0 : (daysAgo <= 7 ? 0.8 : 0.5);
        final contrib = w * recency;
        maxWeight = math.max(maxWeight, contrib);
        weightedSum += contrib;
      }
      final freqComp = math.min(1.0, weightedSum / 3.0);
      symBurden = double.parse(
        (math.min(1.0, 0.60 * maxWeight + 0.40 * freqComp) * 10.0).toStringAsFixed(2),
      );
    }

    // Sub-risks, acute single-reading red flags, & positive/attention points
    final subRisks = <String, double>{};
    final redFlags = <String>[];
    final dataGaps = <String>[];
    final positives = <String>[];
    final attentions = <String>[];
    final recs = <String>[];

    void addFlag(String? f) {
      if (f != null && f.isNotEmpty && !redFlags.contains(f)) {
        redFlags.add(f);
      }
    }

    // Single-reading acute excursions so dangerous highs/lows are never averaged away
    if (allGlucoseVals.isNotEmpty) {
      final minG = allGlucoseVals.reduce(math.min);
      final maxG = allGlucoseVals.reduce(math.max);
      if (minG < 54.0) {
        addFlag('Severe hypoglycemia alert: blood glucose ${minG.round()} mg/dL (< 54 mg/dL) logged in period.');
        recs.add('Treat hypoglycemia immediately with 15g fast-acting carbohydrates, recheck in 15 minutes, and contact your clinician.');
      } else if (minG < 70.0) {
        addFlag('Hypoglycemia alert: blood glucose ${minG.round()} mg/dL (< 70 mg/dL) logged in period.');
        recs.add('Address low glucose (< 70 mg/dL) promptly and discuss meal timing or medication doses with your clinician.');
      }
      if (maxG >= 300.0) {
        addFlag('Severe hyperglycemia alert: blood glucose ${maxG.round()} mg/dL (>= 300 mg/dL) logged in period.');
        recs.add('Blood glucose reached >= 300 mg/dL: hydrate, recheck readings, and seek prompt medical advice.');
      }
    }

    // Look for a severe reading first so a later, milder one cannot hide it
    final severeLow = bpWin.where((r) => r.systolic < 80 || r.diastolic < 50).firstOrNull;
    final mildLow = bpWin.where((r) => r.systolic < 90 || r.diastolic < 60).firstOrNull;
    if (severeLow != null) {
      addFlag('Severe hypotension alert: blood pressure ${severeLow.systolic}/${severeLow.diastolic} mmHg logged in period.');
    } else if (mildLow != null) {
      addFlag('Low blood pressure alert: blood pressure ${mildLow.systolic}/${mildLow.diastolic} mmHg (< 90/60 mmHg) logged in period.');
    }
    for (final r in bpWin) {
      if (r.systolic >= 180 || r.diastolic >= 120) {
        addFlag('Hypertensive crisis alert: blood pressure ${r.systolic}/${r.diastolic} mmHg (>= 180/120 mmHg) logged in period.');
        recs.add('Rest quietly, re-measure blood pressure after 5 minutes, and seek urgent clinical evaluation if >= 180/120 mmHg persists.');
        break;
      }
    }

    bool hasCoreVital = false;

    final gRisks = <double>[];
    if (avgFasting != null) {
      final (r, flag) = fastingGlucoseRisk(avgFasting);
      gRisks.add(r);
      hasCoreVital = true;
      addFlag(flag);
      if (avgFasting >= 80 && avgFasting <= 130) {
        positives.add('Fasting glucose (${avgFasting.round()} mg/dL) meets ADA target (80–130 mg/dL).');
      } else if (avgFasting < 70) {
        attentions.add('Average fasting glucose (${avgFasting.round()} mg/dL) is low (< 70 mg/dL).');
      } else if (avgFasting < 80) {
        positives.add('Fasting glucose (${avgFasting.round()} mg/dL) is near lower target; watch for low-sugar symptoms.');
      } else {
        attentions.add('Fasting glucose (${avgFasting.round()} mg/dL) is above ADA target (80–130 mg/dL).');
        recs.add('Review evening carbohydrate portions and add a 15–20 minute post-dinner walk to improve fasting glucose.');
      }
    }
    if (avgPost != null) {
      final (r, flag) = postprandialGlucoseRisk(avgPost);
      gRisks.add(r);
      hasCoreVital = true;
      addFlag(flag);
      if (avgPost >= 70 && avgPost < 180) {
        positives.add('Post-meal/random glucose (${avgPost.round()} mg/dL) meets ADA target (< 180 mg/dL).');
      } else if (avgPost >= 180) {
        attentions.add('Post-meal/random glucose (${avgPost.round()} mg/dL) exceeds ADA target (< 180 mg/dL).');
        recs.add('Pair carbohydrates with fiber and protein, and take a 15-minute walk after meals.');
      }
    }
    if (gRisks.isNotEmpty) {
      subRisks['glucose'] = gRisks.reduce(math.max);
    } else {
      dataGaps.add('No recent blood glucose readings');
    }

    if (latestHba1c != null) {
      final (r, flag) = hba1cRisk(latestHba1c);
      subRisks['hba1c'] = r;
      hasCoreVital = true;
      addFlag(flag);
      if (latestHba1c < 7.0) {
        positives.add('HbA1c (${latestHba1c.toStringAsFixed(1)}%) meets ADA T2D target (< 7.0%).');
      } else {
        attentions.add('HbA1c (${latestHba1c.toStringAsFixed(1)}%) is above ADA target (< 7.0%).');
        recs.add('Review your HbA1c trend with your clinician at your next appointment.');
      }
    } else {
      dataGaps.add('No HbA1c measurement in last 90 days');
    }

    if (avgSys != null && avgDia != null) {
      final (r, flag) = bloodPressureRisk(avgSys, avgDia);
      subRisks['blood_pressure'] = r;
      hasCoreVital = true;
      addFlag(flag);
      if (avgSys >= 90 && avgDia >= 60 && avgSys < 130 && avgDia < 80) {
        positives.add('Blood pressure (${avgSys.round()}/${avgDia.round()} mmHg) meets ADA/ACC target (< 130/80 mmHg).');
      } else if (avgSys < 90 || avgDia < 60) {
        attentions.add('Blood pressure (${avgSys.round()}/${avgDia.round()} mmHg) is below 90/60 mmHg.');
      } else {
        attentions.add('Blood pressure (${avgSys.round()}/${avgDia.round()} mmHg) is above target (< 130/80 mmHg).');
        recs.add('Reduce daily sodium intake, check BP seated at rest, and share trends with your clinician.');
      }
    } else {
      dataGaps.add('No recent blood pressure readings');
    }

    if (medAdherence != null) {
      subRisks['medication_adherence'] = _round4(1.0 - medAdherence.clamp(0.0, 1.0));
      if (medAdherence >= 0.85) {
        positives.add('Medication adherence (${(medAdherence * 100).round()}%) is on track.');
      } else {
        attentions.add('Medication adherence (${(medAdherence * 100).round()}%) is below the 85% target.');
        recs.add('Enable daily dose reminders to maintain >= 85% medication consistency.');
      }
    }

    if (exerciseCompliance != null) {
      subRisks['physical_activity'] = _round4(1.0 - exerciseCompliance.clamp(0.0, 1.0));
      if (totalActMins >= whoTarget) {
        positives.add('Physical activity ($totalActMins min) meets the WHO target (${whoTarget.round()} min for $windowDays days).');
      } else {
        attentions.add('Physical activity ($totalActMins min) is below the WHO period target (${whoTarget.round()} min).');
        recs.add('Aim for at least 150 minutes/week of moderate aerobic activity (e.g., 30 min brisk walks 5 days/week).');
      }
    } else {
      dataGaps.add('Not enough physical activity logs yet');
    }

    if (dietCompliance != null) {
      subRisks['dietary_behaviour'] = _round4(1.0 - dietCompliance.clamp(0.0, 1.0));
      if (dietCompliance >= 0.75) {
        positives.add('Meal logging and portion balance (${(dietCompliance * 100).round()}%) are strong.');
      } else {
        attentions.add('Diet consistency & portion balance (${(dietCompliance * 100).round()}%) have room to improve.');
        recs.add('Log meals daily and favor Light or Moderate portions rich in non-starchy vegetables.');
      }
    } else {
      dataGaps.add('Not enough meal logs yet');
    }

    if (latestBmi != null) {
      final (r, flag) = bmiRisk(latestBmi);
      subRisks['bmi'] = r;
      addFlag(flag);
      if (latestBmi >= 18.5 && latestBmi < 25.0) {
        positives.add('BMI (${latestBmi.toStringAsFixed(1)} kg/m²) is in the WHO Normal range (18.5–24.9).');
      } else {
        attentions.add('BMI (${latestBmi.toStringAsFixed(1)} kg/m²) is in the $bmiCat category.');
      }
    } else {
      dataGaps.add('No body measurement (BMI)');
    }

    if (symWin.isNotEmpty) {
      final sr = _round4(symBurden / 10.0);
      subRisks['reported_symptoms'] = sr;
      if (symBurden >= 8.0) {
        addFlag('High symptom burden reported (${symBurden.toStringAsFixed(1)}/10): clinical evaluation recommended.');
      }
      if (severeSymFlag) {
        addFlag('Severe symptom (5/5) reported: consult a healthcare clinician promptly.');
      }
      attentions.add('${symWin.length} symptom log(s) recorded (burden ${symBurden.toStringAsFixed(1)}/10).');
    }

    // Daily 7-day log counts ending at effEnd (includes ALL 7 daily log domains including symptoms!)
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dailyCounts = List<double>.filled(7, 0.0);
    final dailyLabels = List<String>.generate(7, (i) {
      final d = effEnd.subtract(Duration(days: 6 - i));
      return weekdays[d.weekday - 1];
    });
    void tallyDate(String? dateStr) {
      final d = _parseDateOnly(dateStr);
      if (d == null) return;
      final diff = effEnd.difference(d).inDays;
      if (diff >= 0 && diff < 7) {
        dailyCounts[6 - diff] += 1.0;
      }
    }

    for (final r in bsWin) { tallyDate(r.dateTakenOn); }
    for (final r in bpWin) { tallyDate(r.dateTakenOn); }
    for (final r in fiWin) { tallyDate(r.intakeDate); }
    for (final r in paWin) { tallyDate(r.exerciseDate); }
    for (final r in miWin) { tallyDate(r.intakeDate); }
    for (final r in bmWin) { tallyDate(r.measurementDate); }
    for (final r in symWin) { tallyDate(r.recordedDate); }

    final totalLogs = bsWin.length +
        bpWin.length +
        fiWin.length +
        paWin.length +
        miWin.length +
        bmWin.length +
        symWin.length;

    // Last recorded timestamp across all logs
    final allTimestamps = <DateTime>[];
    void addTs(String? d, String? t) {
      final dt = _combineDateTime(d, t);
      if (dt != null) allTimestamps.add(dt);
    }
    if (bloodSugars.isNotEmpty) addTs(bloodSugars.first.dateTakenOn, bloodSugars.first.timeTakenOn);
    if (bloodPressures.isNotEmpty) addTs(bloodPressures.first.dateTakenOn, bloodPressures.first.timeTakenOn);
    if (foodIntakes.isNotEmpty) addTs(foodIntakes.first.intakeDate, foodIntakes.first.intakeTime);
    if (activities.isNotEmpty) addTs(activities.first.exerciseDate, activities.first.exerciseTime);
    if (medicationIntakes.isNotEmpty) addTs(medicationIntakes.first.intakeDate, medicationIntakes.first.intakeTime);
    if (bodyMeasurements.isNotEmpty) addTs(bodyMeasurements.first.measurementDate, bodyMeasurements.first.measurementTime);
    if (symptoms.isNotEmpty) addTs(symptoms.first.recordedDate, symptoms.first.recordedTime);
    allTimestamps.sort((a, b) => b.compareTo(a));
    final lastRecorded = allTimestamps.isNotEmpty ? allTimestamps.first : null;

    final completeness = double.parse(
      (subRisks.length / clinicalWeights.length).toStringAsFixed(2),
    );

    // What the score rests on, and how this period compares with the user's own past
    List<(DateTime, double)> glucoseHistory({required bool fasting}) => [
          for (final r in bloodSugars)
            if (!isHbA1cRecord(r.typeMeasurement, r.unit) &&
                isFastingReading(r.typeMeasurement, r.mealRelation) == fasting)
              if (_parseDateOnly(r.dateTakenOn) case final date?)
                (date, normalizeGlucoseMgdl(r.level, r.unit)),
        ];
    final basis = PersonalLearning.buildBasis(
      recordDates: [
        for (final r in bloodSugars) _parseDateOnly(r.dateTakenOn),
        for (final r in bloodPressures) _parseDateOnly(r.dateTakenOn),
        for (final r in foodIntakes) _parseDateOnly(r.intakeDate),
        for (final r in activities) _parseDateOnly(r.exerciseDate),
        for (final r in medicationIntakes) _parseDateOnly(r.intakeDate),
        for (final r in bodyMeasurements) _parseDateOnly(r.measurementDate),
        for (final r in symptoms) _parseDateOnly(r.recordedDate),
      ],
      end: effEnd,
      counted: subRisks.keys,
      habitDaysLogged: {
        if (medApplicable) 'medicationAdherence': med.daysLogged,
        'diet': dietDays.logged,
        'exercise': activityDays.logged,
      },
      // An encouraging trend must never sit next to a safety alert
      trends: redFlags.isNotEmpty
          ? const []
          : PersonalLearning.trends(
              fasting: glucoseHistory(fasting: true),
              otherGlucose: glucoseHistory(fasting: false),
              systolic: [
                for (final r in bloodPressures)
                  if (_parseDateOnly(r.dateTakenOn) case final date?)
                    (date, r.systolic.toDouble()),
              ],
              start: effStart,
              end: effEnd,
            ),
    );

    if (!hasCoreVital) {
      return ClinicalSummary(
        startDate: effStart,
        endDate: effEnd,
        windowDays: windowDays,
        insufficientData: true,
        controlScore: null,
        cdriScore: null,
        riskLevel: 'Insufficient Data',
        ratingLabel: 'No Data Yet',
        completeness: completeness,
        subRisks: subRisks,
        redFlags: redFlags,
        dataGaps: dataGaps,
        positivePoints: positives,
        attentionPoints: attentions.isNotEmpty
            ? attentions
            : const ['Log at least one blood glucose, HbA1c, or blood pressure reading to compute your Control Score.'],
        recommendations: const [
          'Record your fasting or post-meal blood glucose and blood pressure to establish your personal DiaCare baseline.',
        ],
        summaryExplanation:
            'No core vital signs (blood glucose, HbA1c, or blood pressure) were logged in this period. Add a reading to calculate your Control Score and CDRI risk.',
        basis: basis,
        glucoseCount: allGlucoseVals.length,
        avgFastingMgdl: avgFasting,
        avgPostprandialMgdl: avgPost,
        avgGlucoseMgdl: avgGlucose,
        latestGlucoseMgdl: latestGlucose,
        latestGlucoseIsFasting: latestIsFasting,
        latestHba1c: latestHba1c,
        glucoseTrend: trendPoints,
        bpCount: bpWin.length,
        avgSystolic: avgSys,
        avgDiastolic: avgDia,
        latestSystolic: bpWin.isNotEmpty ? bpWin.first.systolic : null,
        latestDiastolic: bpWin.isNotEmpty ? bpWin.first.diastolic : null,
        latestPulse: latestPulse,
        avgPulse: avgPulse,
        activityCount: paWin.length,
        totalActivityMinutes: totalActMins,
        totalCaloriesBurned: totalCalsBurned,
        whoTargetMinutes: whoTarget,
        exerciseCompliance: exerciseCompliance,
        foodCount: fiWin.length,
        totalCaloriesIntake: totalCalsIntake,
        dietLoggingRate: dietLoggingRate,
        dietCompliance: dietCompliance,
        portionBreakdown: portionCounts,
        medicationApplicable: medApplicable,
        activePrescriptionCount: activeRx.length,
        dosesTaken: dosesTaken,
        expectedDoses: expectedDoses,
        medicationAdherence: medAdherence,
        bmiCount: bmWin.length,
        latestBmi: latestBmi,
        bmiCategory: bmiCat,
        symptomCount: symWin.length,
        symptomBurden0To10: symBurden,
        severeSymptomFlag: severeSymFlag,
        recentSymptoms: symWin,
        totalLogs: totalLogs,
        dailyCounts7d: dailyCounts,
        dailyLabels7d: dailyLabels,
        lastRecordedAt: lastRecorded,
      );
    }

    // Re-normalize weights over available indicators
    final totalWeight = subRisks.keys.fold<double>(
      0.0,
      (sum, k) => sum + (clinicalWeights[k] ?? 0.0),
    );
    var cdri = subRisks.entries.fold<double>(
      0.0,
      (sum, e) => sum + e.value * ((clinicalWeights[e.key] ?? 0.0) / totalWeight),
    );
    cdri = cdri.clamp(0.0, 1.0);
    if (redFlags.isNotEmpty) {
      cdri = math.max(cdri, 0.70);
    }
    final cdriRounded = _round4(cdri);
    var controlScore = ((1.0 - cdriRounded) * 100.0).round();
    if (redFlags.isNotEmpty) {
      controlScore = math.min(controlScore, 30);
    }
    controlScore = controlScore.clamp(0, 100);
    final riskLevel = redFlags.isNotEmpty ? 'High' : cdriCategory(cdriRounded);
    final ratingLabel = basis.isEarly && redFlags.isEmpty
        ? PersonalLearning.earlyRatingLabel(controlScore)
        : controlRatingLabel(controlScore);

    if (recs.isEmpty) {
      recs.add('Your indicators are well controlled — keep maintaining regular glucose checks, balanced meals, and weekly activity.');
    }

    final summaryBuffer = StringBuffer(
      'Your DiaCare Control Score is $controlScore/100 ($ratingLabel, CDRI ${cdriRounded.toStringAsFixed(2)} — $riskLevel risk).',
    );
    if (redFlags.isNotEmpty) {
      summaryBuffer.write(' Safety alert: ${redFlags.first}');
    } else if (positives.isNotEmpty) {
      summaryBuffer.write(' ${positives.first}');
    }

    return ClinicalSummary(
      startDate: effStart,
      endDate: effEnd,
      windowDays: windowDays,
      insufficientData: false,
      controlScore: controlScore,
      cdriScore: cdriRounded,
      riskLevel: riskLevel,
      ratingLabel: ratingLabel,
      completeness: completeness,
      subRisks: subRisks,
      redFlags: redFlags,
      dataGaps: dataGaps,
      positivePoints: positives,
      attentionPoints: attentions,
      recommendations: recs.toSet().toList(),
      summaryExplanation: summaryBuffer.toString(),
      basis: basis,
      glucoseCount: allGlucoseVals.length,
      avgFastingMgdl: avgFasting,
      avgPostprandialMgdl: avgPost,
      avgGlucoseMgdl: avgGlucose,
      latestGlucoseMgdl: latestGlucose,
      latestGlucoseIsFasting: latestIsFasting,
      latestHba1c: latestHba1c,
      glucoseTrend: trendPoints,
      bpCount: bpWin.length,
      avgSystolic: avgSys,
      avgDiastolic: avgDia,
      latestSystolic: bpWin.isNotEmpty ? bpWin.first.systolic : null,
      latestDiastolic: bpWin.isNotEmpty ? bpWin.first.diastolic : null,
      latestPulse: latestPulse,
      avgPulse: avgPulse,
      activityCount: paWin.length,
      totalActivityMinutes: totalActMins,
      totalCaloriesBurned: totalCalsBurned,
      whoTargetMinutes: whoTarget,
      exerciseCompliance: exerciseCompliance,
      foodCount: fiWin.length,
      totalCaloriesIntake: totalCalsIntake,
      dietLoggingRate: dietLoggingRate,
      dietCompliance: dietCompliance,
      portionBreakdown: portionCounts,
      medicationApplicable: medApplicable,
      activePrescriptionCount: activeRx.length,
      dosesTaken: dosesTaken,
      expectedDoses: expectedDoses,
      medicationAdherence: medAdherence,
      bmiCount: bmWin.length,
      latestBmi: latestBmi,
      bmiCategory: bmiCat,
      symptomCount: symWin.length,
      symptomBurden0To10: symBurden,
      severeSymptomFlag: severeSymFlag,
      recentSymptoms: symWin,
      totalLogs: totalLogs,
      dailyCounts7d: dailyCounts,
      dailyLabels7d: dailyLabels,
      lastRecordedAt: lastRecorded,
    );
  }

  /// Convenience loader querying all 8 DAOs ONCE in parallel.
  static Future<ClinicalSummary> buildLocalSummary(
    LocalUser user, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final uid = user.id!;
    final results = await Future.wait([
      BloodSugarDao().getAllBloodSugarForUser(uid),
      BloodPressureDao().getAllBloodPressureForUser(uid),
      FoodIntakeDao().getAllFoodForUser(uid),
      PhysicalActivityDao().getAllActivityForUser(uid),
      MedicationDao().getAllMedicationsForUser(uid),
      MedicationIntakeDao().getAllIntakeForUser(uid),
      BodyMeasurementDao().getMeasurementsByUserId(uid),
      SymptomDao().getAllSymptomsForUser(uid),
    ]);

    return computeSummary(
      bloodSugars: results[0] as List<LocalBloodSugar>,
      bloodPressures: results[1] as List<LocalBloodPressure>,
      foodIntakes: results[2] as List<LocalFoodIntake>,
      activities: results[3] as List<LocalPhysicalActivity>,
      prescriptions: results[4] as List<LocalMedication>,
      medicationIntakes: results[5] as List<LocalMedicationIntake>,
      bodyMeasurements: results[6] as List<LocalBodyMeasurement>,
      symptoms: results[7] as List<LocalSymptom>,
      startDate: startDate,
      endDate: endDate,
    );
  }

  static DateTime? _parseDateOnly(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim().split('T').first;
    final dt = DateTime.tryParse(clean);
    if (dt == null) return null;
    return DateTime(dt.year, dt.month, dt.day);
  }

  static DateTime? _combineDateTime(String? dateStr, String? timeStr) {
    final d = _parseDateOnly(dateStr);
    if (d == null) return null;
    final tod = parseFlexibleTime(timeStr);
    if (tod == null) return d;
    return DateTime(d.year, d.month, d.day, tod.hour, tod.minute);
  }

  static double? _avgDouble(List<double> vals) {
    if (vals.isEmpty) return null;
    return _round1(vals.fold<double>(0.0, (a, b) => a + b) / vals.length);
  }

  static double _round1(double v) => double.parse(v.toStringAsFixed(1));
  static double _round4(double v) => double.parse(v.toStringAsFixed(4));
}
