import '../models/ai_analysis_models.dart';
import '../models/local_user.dart';
import '../widgets/date_picker.dart';
import 'clinical_scoring_service.dart';

/// Builds structured summaries from local SQLite using [ClinicalScoringService]
/// as the single source of truth (zero unit/HbA1c/date-window bugs).
class HealthDataAggregator {
  Future<AiAnalysisRequest> buildRequest(
    LocalUser user, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final summary = await ClinicalScoringService.buildLocalSummary(
      user,
      startDate: startDate,
      endDate: endDate,
    );

    return AiAnalysisRequest(
      patientProfile: {
        'age': _calculateAge(user.dob),
        'sex': user.sex,
        'bmi': summary.latestBmi,
        'bmiCategory': summary.bmiCategory,
        'smokingStatus': user.smokingStatus,
        'alcoholConsumption': user.alcoholConsumption,
      },
      monitoring: {
        'fastingGlucose': summary.avgFastingMgdl,
        'randomGlucose': summary.avgPostprandialMgdl,
        'hba1c': summary.latestHba1c,
        'analysisRange': {
          'startDate': Datepicker.formatIsoDate(summary.startDate),
          'endDate': Datepicker.formatIsoDate(summary.endDate),
          'days': summary.windowDays,
        },
        'weeklySummary': {
          'windowDays': summary.windowDays,
          'avgGlucose': summary.avgGlucoseMgdl,
          'avgSystolic': summary.avgSystolic,
          'avgDiastolic': summary.avgDiastolic,
          'medicationAdherenceRate': summary.medicationAdherence,
          'medicationApplicable': summary.medicationApplicable,
          'dietLoggingRate': summary.dietLoggingRate,
          'dietCompliance': summary.dietCompliance,
          'activityMinutes': summary.totalActivityMinutes,
          'whoTargetMinutes': summary.whoTargetMinutes,
          'symptomCount': summary.symptomCount,
        },
        'bloodPressure':
            (summary.latestSystolic != null && summary.latestDiastolic != null)
            ? {
                'systolic': summary.latestSystolic,
                'diastolic': summary.latestDiastolic,
                'pulse': summary.latestPulse,
              }
            : null,
        'controlScore': summary.controlScore,
        'cdriScore': summary.cdriScore,
        'riskLevel': summary.riskLevel,
        'redFlags': summary.redFlags,
        'recordedAt': summary.lastRecordedAt?.toIso8601String(),
      },
      history: summary.recentSymptoms
          .take(5)
          .map(
            (s) => {
              'type': 'symptom',
              'symptom': s.symptomName,
              'severity': s.severity,
              'recordedDate': s.recordedDate,
            },
          )
          .toList(),
    );
  }

  int? _calculateAge(String? dob) {
    if (dob == null || dob.isEmpty) return null;
    final birthDate = DateTime.tryParse(dob);
    if (birthDate == null) return null;
    final today = DateTime.now();
    var age = today.year - birthDate.year;
    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }
    return age;
  }
}

class HealthScoreEvaluation {
  final int controlScore;
  final double? cdriScore;
  final String riskLevel;
  final String ratingLabel;
  final String summaryExplanation;
  final List<String> positivePoints;
  final List<String> attentionPoints;
  final List<String> redFlags;
  final bool insufficientData;

  const HealthScoreEvaluation({
    required this.controlScore,
    this.cdriScore,
    this.riskLevel = 'Insufficient Data',
    required this.ratingLabel,
    required this.summaryExplanation,
    required this.positivePoints,
    required this.attentionPoints,
    this.redFlags = const [],
    this.insufficientData = false,
  });

  factory HealthScoreEvaluation.fromClinicalSummary(ClinicalSummary summary) {
    return HealthScoreEvaluation(
      controlScore: summary.controlScore ?? 0,
      cdriScore: summary.cdriScore,
      riskLevel: summary.riskLevel,
      ratingLabel: summary.ratingLabel,
      summaryExplanation: summary.summaryExplanation,
      positivePoints: summary.positivePoints,
      attentionPoints: summary.attentionPoints,
      redFlags: summary.redFlags,
      insufficientData: summary.insufficientData,
    );
  }
}
