import 'package:diacare/models/ai_analysis_models.dart';
import 'package:diacare/models/local_user.dart';
import 'package:diacare/services/ai_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AiServiceException does not retry quota errors and hides debug traces', () {
    const error = AiServiceException(
      type: AiFailureType.quotaExceeded,
      message: 'quota exceeded internal stack detail',
      userMessage: 'AI service rate limit reached. Please retry shortly.',
      statusCode: 429,
    );

    expect(error.isRetryable, isFalse);
    expect(error.shouldFailFast, isTrue);
    expect(error.userMessage, isNot(contains('Debug:')));
  });

  test('AiServiceException maps quota errors from message cleanly', () {
    const message =
        'You exceeded your current quota, please check your plan. Please retry in 36s.';
    final error = AiServiceException.fromError(message);

    expect(error.type, AiFailureType.quotaExceeded);
    expect(error.statusCode, 429);
    expect(error.retryAfter, isNotNull);
    expect(error.userMessage.toLowerCase(), contains('rate limit'));
    expect(error.userMessage, isNot(contains('Debug:')));
  });

  test('AiAnalysisResult parses backend controlScore, cdriScore, and redFlags', () {
    final result = AiAnalysisResult.fromJson(
      {
        'controlScore': 68,
        'cdriScore': 0.32,
        'riskClassification': 'Moderate',
        'ratingLabel': 'Moderate Control',
        'advisoryMlRiskLevel': 'Moderate',
        'redFlags': [],
        'contributingFactors': ['Elevated HbA1c'],
        'recommendations': ['Increase daily walking'],
        'summary': 'Moderate risk profile.',
      },
      provider: 'gemini',
      model: 'gemini-4-hydrogen',
    );

    result.validate();

    expect(result.effectiveControlScore, 68);
    expect(result.cdriScore, 0.32);
    expect(result.riskClassification, 'Moderate');
    expect(result.advisoryMlRiskLevel, 'Moderate');
    expect(result.recommendations, ['Increase daily walking']);
    expect(result.formattedText, contains('Control Score'));
  });

  test('LocalUser serializes sex and UUID fields', () {
    final user = LocalUser(
      username: 'patient@example.com',
      password: 'hash',
      sex: 'Female',
      smokingStatus: 'Never Smoked',
      alcoholConsumption: 'Occasionally',
    );

    final map = user.toMap();
    expect(map['sex'], 'Female');
    expect((map['user_uuid'] as String).isNotEmpty, isTrue);

    final restored = LocalUser.fromMap(map);
    expect(restored.sex, 'Female');
    expect(restored.userUuid, user.userUuid);
  });
}
