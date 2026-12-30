import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ai_analysis_models.dart';
import '../models/local_user.dart';
import '../services/ai_analysis_repository.dart';
import '../services/ai_exceptions.dart';
import '../services/ai_logger.dart';
import 'auth_provider.dart';
import 'sync_provider.dart';

final aiAnalysisRepositoryProvider = Provider<AiAnalysisRepository>((ref) {
  return AiAnalysisRepository();
});

final aiRecommendationsProvider = StateNotifierProvider<
    AiRecommendationsNotifier, AsyncValue<AiAnalysisResult?>>(
  (ref) => AiRecommendationsNotifier(ref),
);

class AiRecommendationsNotifier
    extends StateNotifier<AsyncValue<AiAnalysisResult?>> {
  final Ref _ref;
  bool _isLoading = false;
  DateTime? _startDate;
  DateTime? _endDate;

  AiRecommendationsNotifier(this._ref) : super(const AsyncValue.data(null));

  DateTime? get startDate => _startDate;
  DateTime? get endDate => _endDate;

  void setDateRange({DateTime? startDate, DateTime? endDate}) {
    _startDate = startDate;
    _endDate = endDate;
  }

  void clear() {
    _isLoading = false;
    _startDate = null;
    _endDate = null;
    state = const AsyncValue.data(null);
  }

  Future<void> loadRecommendations({
    bool force = false,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_isLoading && !force) return;

    if (startDate != null || endDate != null) {
      setDateRange(startDate: startDate, endDate: endDate);
    }

    final user = _ref.read(authProvider);
    if (user == null) {
      state = AsyncValue.error(
        const AiServiceException(
          type: AiFailureType.configuration,
          message: 'User not logged in',
          userMessage: 'Please sign in before requesting AI recommendations.',
        ),
        StackTrace.current,
      );
      return;
    }

    _isLoading = true;
    state = const AsyncValue.loading();

    try {
      // Upload new readings first, so the cloud analysis includes them
      final sync = _ref.read(syncProvider);
      if (sync.isOnline && sync.pendingCount > 0) {
        await _ref.read(syncProvider.notifier).syncNow(user.id!, silent: true);
        if (!mounted || _ref.read(authProvider)?.id != user.id) return;
      }
      final repository = _ref.read(aiAnalysisRepositoryProvider);
      final result = await repository.getRecommendations(
        user,
        startDate: _startDate,
        endDate: _endDate,
        useCloud: !_ref.read(syncProvider).isOffline,
      );
      if (mounted && _ref.read(authProvider)?.id == user.id) {
        state = AsyncValue.data(result);
      }
    } on AiServiceException catch (error, stackTrace) {
      AiLogger.error('AI recommendations failed', error: error, stackTrace: stackTrace);
      if (mounted) {
        state = AsyncValue.error(error, stackTrace);
      }
    } catch (error, stackTrace) {
      AiLogger.error('Unexpected AI recommendations error', error: error, stackTrace: stackTrace);
      if (mounted) {
        state = AsyncValue.error(
          AiServiceException.fromError(error, stackTrace: stackTrace),
          stackTrace,
        );
      }
    } finally {
      _isLoading = false;
    }
  }

  Future<void> refresh() => loadRecommendations(force: true);
}

Future<AiAnalysisResult> getAiRecommendationsForUser(LocalUser user) {
  return AiAnalysisRepository().getRecommendations(user);
}
