import 'dart:convert';

import 'recommendation_categories.dart';
import 'score_basis.dart';

class AiAnalysisRequest {
  final Map<String, dynamic> patientProfile;
  final Map<String, dynamic> monitoring;
  final List<Map<String, dynamic>> history;

  const AiAnalysisRequest({
    required this.patientProfile,
    required this.monitoring,
    required this.history,
  });

  Map<String, dynamic> toJson() => {
        'patientProfile': patientProfile,
        'monitoring': monitoring,
        'history': history,
      };

  void validate() {
    if (patientProfile.isEmpty) {
      throw const FormatException('patientProfile cannot be empty');
    }
    try {
      jsonEncode(toJson());
    } catch (error) {
      throw FormatException('AI payload is not JSON-encodable: $error');
    }
  }
}

/// Where an analysis shown to the user was made.
enum AnalysisSource { cloud, storedCloud, phone }

class AiAnalysisResult {
  final AnalysisSource source;
  final DateTime? analyzedAt;

  /// The dates a stored analysis covers.
  final DateTime? startDate;
  final DateTime? endDate;

  /// Some readings on this phone had not reached the cloud when it was made.
  final bool missingReadings;
  final String provider;
  final String? model;
  final bool insufficientData;
  final int? controlScore; // 0 - 100 (higher = better)
  final double? cdriScore; // 0.0 - 1.0 (higher = worse)
  final String? riskClassification;
  final String? ratingLabel;
  final String? advisoryMlRiskLevel;
  final List<String> redFlags;
  final List<String> contributingFactors;
  final List<String> recommendations;
  final String formattedText;
  final CategorizedHealthInsights categorizedInsights;
  final ConfidenceInfo confidence;
  final ScoreBasis? basis;

  const AiAnalysisResult({
    this.source = AnalysisSource.phone,
    this.analyzedAt,
    this.startDate,
    this.endDate,
    this.missingReadings = false,
    required this.provider,
    this.model,
    this.insufficientData = false,
    this.controlScore,
    this.cdriScore,
    this.riskClassification,
    this.ratingLabel,
    this.advisoryMlRiskLevel,
    this.redFlags = const [],
    this.contributingFactors = const [],
    this.recommendations = const [],
    required this.formattedText,
    this.categorizedInsights = const CategorizedHealthInsights(),
    this.confidence = const ConfidenceInfo(),
    this.basis,
  });

  SelfManagementTips? get selfManagement =>
      categorizedInsights.selfManagement.isEmpty
          ? null
          : categorizedInsights.selfManagement;

  SymptomAnalysis? get symptomAnalysis =>
      categorizedInsights.symptomAnalysis.isEmpty
          ? null
          : categorizedInsights.symptomAnalysis;

  String? get summary => categorizedInsights.summary;

  /// Effective 0-100 control score (derives cleanly from CDRI [0..1] if only CDRI is set).
  int? get effectiveControlScore {
    if (insufficientData) return null;
    if (controlScore != null) return controlScore!.clamp(0, 100);
    if (cdriScore != null) {
      if (cdriScore! <= 1.0) {
        return ((1.0 - cdriScore!.clamp(0.0, 1.0)) * 100.0).round();
      }
      return cdriScore!.round().clamp(0, 100);
    }
    return null;
  }

  factory AiAnalysisResult.fromJson(
    Map<String, dynamic> json, {
    String provider = 'gemini',
    String? model,
    AnalysisSource source = AnalysisSource.cloud,
    DateTime? analyzedAt,
    DateTime? startDate,
    DateTime? endDate,
    bool missingReadings = false,
  }) {
    final factors = _parseStringList(
      json['contributingFactors'] ?? json['contributing_factors'],
    );
    final redFlags = _parseStringList(
      json['redFlags'] ?? json['red_flags'],
    );
    final recommendations = _parseRecommendations(json['recommendations']);
    final categorized = CategorizedHealthInsights.fromJson(
      json,
      source: provider,
    );
    final confidence = ConfidenceInfo.fromJson(json['confidence']);
    final rawFormattedText = json['formattedText'] ?? json['formatted_text'];

    final cdriScore = _parseDouble(
      json['cdriScore'] ?? json['cdri_score'] ?? json['cdri'],
    );
    final rawControl = json['controlScore'] ?? json['control_score'];
    int? controlScore;
    if (rawControl is num) {
      controlScore = rawControl.round().clamp(0, 100);
    } else if (rawControl != null) {
      controlScore = int.tryParse(rawControl.toString())?.clamp(0, 100);
    } else if (cdriScore != null && cdriScore <= 1.0) {
      controlScore = ((1.0 - cdriScore.clamp(0.0, 1.0)) * 100.0).round();
    }

    final riskClassification = (json['riskClassification'] ??
            json['risk_classification'] ??
            json['risk_level'])
        ?.toString();
    final ratingLabel =
        (json['ratingLabel'] ?? json['rating_label'])?.toString();
    final advisoryMl =
        (json['advisoryMlRiskLevel'] ?? json['advisory_ml_risk_level'])
            ?.toString();
    final insufficientData =
        json['insufficientData'] == true || json['insufficient_data'] == true;

    return AiAnalysisResult(
      source: source,
      analyzedAt: analyzedAt,
      startDate: startDate,
      endDate: endDate,
      missingReadings: missingReadings,
      provider: (json['provider'] as String?) ?? provider,
      model: (json['model'] as String?) ?? model,
      insufficientData: insufficientData,
      controlScore: controlScore,
      cdriScore: cdriScore,
      riskClassification: riskClassification,
      ratingLabel: ratingLabel,
      advisoryMlRiskLevel: advisoryMl,
      redFlags: redFlags,
      contributingFactors: factors,
      recommendations: recommendations,
      categorizedInsights: categorized,
      confidence: confidence,
      basis: ScoreBasis.fromJson(json['basis']),
      formattedText:
          (rawFormattedText is String && rawFormattedText.trim().isNotEmpty)
              ? rawFormattedText
              : _buildFormattedText(
                  controlScore: controlScore,
                  cdriScore: cdriScore,
                  riskClassification: riskClassification,
                  redFlags: redFlags,
                  recommendations: recommendations,
                  summary: json['summary'] as String?,
                ),
    );
  }

  factory AiAnalysisResult.fromBackendResponse(Map<String, dynamic> json) {
    return AiAnalysisResult.fromJson(
      json,
      provider: (json['provider'] as String?) ?? 'backend',
      model: json['model'] as String?,
    );
  }

  void validate() {
    if (!insufficientData &&
        formattedText.trim().isEmpty &&
        recommendations.isEmpty &&
        controlScore == null &&
        cdriScore == null &&
        riskClassification == null) {
      throw const FormatException('AI response did not contain usable data');
    }
  }

  Map<String, dynamic> toDisplayMap() => {
        'provider': provider,
        'model': model,
        'insufficientData': insufficientData,
        'controlScore': effectiveControlScore,
        'cdriScore': cdriScore,
        'riskClassification': riskClassification,
        'ratingLabel': ratingLabel,
        'advisoryMlRiskLevel': advisoryMlRiskLevel,
        'redFlags': redFlags,
        'recommendations': formattedText,
        'contributingFactors': contributingFactors,
      };

  static List<String> _parseStringList(dynamic value) {
    if (value is List) {
      return value.map((item) => item.toString()).where((s) => s.isNotEmpty).toList();
    }
    return [];
  }

  static List<String> _parseRecommendations(dynamic value) {
    if (value is List) {
      return value.map((item) => item.toString()).where((s) => s.isNotEmpty).toList();
    }
    if (value is String && value.isNotEmpty) {
      return value
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
    }
    return [];
  }

  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static String _buildFormattedText({
    int? controlScore,
    double? cdriScore,
    String? riskClassification,
    List<String> redFlags = const [],
    List<String> recommendations = const [],
    String? summary,
  }) {
    final buffer = StringBuffer();
    if (controlScore != null || riskClassification != null) {
      buffer.writeln('Overall Diabetes Control Assessment:');
      if (controlScore != null) {
        buffer.writeln('- Control Score: $controlScore/100');
      }
      if (cdriScore != null) {
        buffer.writeln('- CDRI Risk Index: ${cdriScore.toStringAsFixed(2)} (${riskClassification ?? ''})');
      }
      buffer.writeln();
    }
    if (redFlags.isNotEmpty) {
      buffer.writeln('Clinical Safety Alerts:');
      for (final f in redFlags) {
        buffer.writeln('- $f');
      }
      buffer.writeln();
    }
    if (summary != null && summary.isNotEmpty) {
      buffer.writeln(summary);
      buffer.writeln();
    }
    if (recommendations.isNotEmpty) {
      buffer.writeln('Actionable Steps:');
      for (final r in recommendations) {
        buffer.writeln('- $r');
      }
    }
    return buffer.toString().trim();
  }
}
