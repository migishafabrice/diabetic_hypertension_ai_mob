import '../database/cloud_analysis_dao.dart';
import '../database/sync_service.dart';
import '../models/ai_analysis_models.dart';
import '../models/local_user.dart';
import 'ai_exceptions.dart';
import 'ai_logger.dart';
import 'api_service.dart';
import 'clinical_scoring_service.dart';
import 'token_storage.dart';

class AiAnalysisRepository {
  /// How far a stored "until today" analysis may lag behind on later offline days.
  static const int _maxStoredAgeDays = 3;

  final ApiService _apiService;
  final SyncService _syncService;
  final CloudAnalysisDao _storedAnalyses = CloudAnalysisDao();

  AiAnalysisRepository({ApiService? apiService, SyncService? syncService})
      : _apiService = apiService ?? ApiService(),
        _syncService = syncService ?? SyncService();

  static (DateTime, DateTime) get _last7Days {
    final now = DateTime.now();
    return (
      DateTime(now.year, now.month, now.day - 6),
      DateTime(now.year, now.month, now.day),
    );
  }

  /// Whether the last 7 days are already analysed in the cloud and stored, with every reading.
  Future<bool> hasCurrentAnalysis(int userId) async {
    final (start, end) = _last7Days;
    return await _storedAnalyses.find(
          userId: userId,
          startDate: start,
          endDate: end,
          dataVersion: await _syncService.dataVersion(userId),
        ) !=
        null;
  }

  /// Gets the cloud analysis of the last 7 days and stores it on this phone.
  Future<AiAnalysisResult> fetchLast7Days(LocalUser user) {
    final (start, end) = _last7Days;
    return getRecommendations(user, startDate: start, endDate: end);
  }

  /// Requests authenticated AI coaching from the backend (passing selected date range)
  /// and stores it on this phone. When offline, returns the stored analysis if it includes
  /// every reading; otherwise the up-to-date local one from [ClinicalScoringService], so an
  /// old analysis never hides a new warning. Never holds client-side Gemini keys.
  Future<AiAnalysisResult> getRecommendations(
    LocalUser user, {
    DateTime? startDate,
    DateTime? endDate,
    bool useCloud = true,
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
      if (useCloud && token != null && token.isNotEmpty) {
        final version = await _syncService.dataVersion(user.id!);
        final hadPending = (await _syncService.pendingChanges(user.id!)).isNotEmpty;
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
          analyzedAt: DateTime.now(),
          missingReadings: hadPending,
        );
        // If backend has not synced local readings yet (returns insufficientData while local has data),
        // present the up-to-date local clinical summary instead of an empty screen.
        if (!backendResult.insufficientData) {
          if (!hadPending) {
            await _storedAnalyses.save(
              userId: user.id!,
              startDate: localSummary.startDate,
              endDate: localSummary.endDate,
              dataVersion: version,
              data: data,
            );
          }
          return backendResult;
        }
      }
    } catch (e) {
      AiLogger.warning(
        'Backend AI unavailable; falling back to local clinical engine',
        data: {'errorType': e.runtimeType.toString()},
      );
    }

    return await _storedAnalysis(user.id!, localSummary) ??
        localSummary.toLocalAiAnalysisResult();
  }

  Future<AiAnalysisResult?> _storedAnalysis(int userId, ClinicalSummary summary) async {
    if ((await _syncService.pendingChanges(userId)).isNotEmpty) return null;
    final (_, today) = _last7Days;
    final stored = await _storedAnalyses.find(
      userId: userId,
      startDate: summary.startDate,
      endDate: summary.endDate,
      dataVersion: await _syncService.dataVersion(userId),
      maxDaysOld: summary.endDate.isBefore(today) ? 0 : _maxStoredAgeDays,
    );
    if (stored == null) return null;
    return AiAnalysisResult.fromJson(
      stored.data,
      provider: 'backend',
      source: AnalysisSource.storedCloud,
      analyzedAt: stored.analyzedAt,
      startDate: stored.startDate,
      endDate: stored.endDate,
    );
  }
}
