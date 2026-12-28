import '../models/ai_analysis_models.dart';
import '../models/local_user.dart';
import 'ai_exceptions.dart';
import 'ai_logger.dart';
import 'api_service.dart';
import 'clinical_scoring_service.dart';
import 'token_storage.dart';

class AiAnalysisRepository {
  final ApiService _apiService;

  AiAnalysisRepository({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  /// Requests authenticated AI coaching from the backend (passing selected date range).
  /// When offline or backend is unreachable, returns the deterministic local clinical
  /// analysis from [ClinicalScoringService] — never holds client-side Gemini keys.
  Future<AiAnalysisResult> getRecommendations(
    LocalUser user, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (user.id == null) {
      throw const AiServiceException(
        type: AiFailureType.configuration,
        message: 'User ID is required for AI analysis',
        userMessage: 'Please sign in before requesting health insights.',
      );
    }

    final localSummary = await ClinicalScoringService.buildLocalSummary(
      user,
      startDate: startDate,
      endDate: endDate,
    );

    if (localSummary.insufficientData) {
      return localSummary.toLocalAiAnalysisResult();
    }

    // Attempt authenticated backend Gemini AI coaching when online with valid token
    try {
      final token = await TokenStorage.instance.getAccessToken();
      if (token != null && token.isNotEmpty) {
        final response = await _apiService.getAIRecommendations(
          userId: user.cloudId,
          startDate: localSummary.startDate,
          endDate: localSummary.endDate,
        );
        final data = response['data'] is Map<String, dynamic>
            ? response['data'] as Map<String, dynamic>
            : response;
        final backendResult = AiAnalysisResult.fromJson(
          data,
          provider: (data['provider'] as String?) ?? 'backend',
          model: data['model'] as String?,
        );
        // If backend has not synced local readings yet (returns insufficientData while local has data),
        // present the up-to-date local clinical summary instead of an empty screen.
        if (!backendResult.insufficientData) {
          return backendResult;
        }
      }
    } catch (e) {
      AiLogger.warning(
        'Backend AI unavailable; falling back to local clinical engine',
        data: {'errorType': e.runtimeType.toString()},
      );
    }

    return localSummary.toLocalAiAnalysisResult();
  }
}
