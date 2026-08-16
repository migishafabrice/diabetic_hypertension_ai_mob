import '../models/ai_analysis_models.dart';
import '../models/local_user.dart';
import 'ai_exceptions.dart';
import 'gemini_ai_service.dart';
import 'health_data_aggregator.dart';
import 'api_service.dart';

class AiAnalysisRepository {
  final HealthDataAggregator _aggregator;
  final AiAnalysisService _fallbackService;
  final ApiService _apiService;

  AiAnalysisRepository({
    HealthDataAggregator? aggregator,
    AiAnalysisService? primaryService,
    ApiService? apiService,
  })  : _aggregator = aggregator ?? HealthDataAggregator(),
        _fallbackService = primaryService ?? GeminiAiAnalysisService(),
        _apiService = apiService ?? ApiService();

  Future<AiAnalysisResult> getRecommendations(
    LocalUser user, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (user.id == null) {
      throw const AiServiceException(
        type: AiFailureType.configuration,
        message: 'User ID is required for AI analysis',
        userMessage: 'Please log in before requesting AI recommendations.',
      );
    }

    final request = await _aggregator.buildRequest(
      user,
      startDate: startDate,
      endDate: endDate,
    );

    if (_hasNoData(request)) {
      return const AiAnalysisResult(
        provider: 'local',
        formattedText: '',
        recommendations: [],
      );
    }

    try {
      if (_apiService.baseUrl != null && _apiService.baseUrl!.isNotEmpty) {
        final backendResult = await _tryBackendAnalysis(user.id!, request);
        if (backendResult != null) {
          return backendResult;
        }
      }
    } on AiServiceException {
      rethrow;
    } catch (_) {}

    return _fallbackService.analyze(request);
  }

  bool _hasNoData(AiAnalysisRequest request) {
    final m = request.monitoring;
    final h = request.history;
    final hasBp = m['bloodPressure'] != null;
    final hasGlucose = m['fastingGlucose'] != null ||
        m['randomGlucose'] != null ||
        m['hba1c'] != null;
    final hasFood = m['foodIntake'] != null;
    final hasExercise = m['exercise'] != null;
    final hasSymptoms = (m['symptoms'] as List?)?.isNotEmpty ?? false;
    final hasHistory = h.isNotEmpty;
    return !hasBp &&
        !hasGlucose &&
        !hasFood &&
        !hasExercise &&
        !hasSymptoms &&
        !hasHistory;
  }

  Future<AiAnalysisResult?> _tryBackendAnalysis(
    int userId,
    AiAnalysisRequest request,
  ) async {
    try {
      final response = await _apiService.getAIRecommendations(userId);

      if (response['success'] == false) {
        return null;
      }

      final data = response['data'] ?? response;
      if (data is! Map<String, dynamic>) {
        return null;
      }

      return AiAnalysisResult.fromJson(
        data,
        provider: (data['provider'] as String?) ?? 'backend',
        model: data['model'] as String?,
      );
    } catch (e) {
      return null;
    }
  }
}
