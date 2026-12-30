import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/sync_service.dart';
import 'blood_pressure_provider.dart';
import 'blood_sugar_provider.dart';
import 'body_measurement_provider.dart';
import 'exercise_provider.dart';
import 'food_provider.dart';
import 'medication_intake_provider.dart';
import 'medication_provider.dart';
import 'symptom_provider.dart';

final syncProvider = StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  return SyncNotifier(ref, SyncService());
});

enum SyncStatus {
  idle,
  syncing,
  success,
  error,
}

class SyncState {
  final SyncStatus status;
  final String? errorMessage;
  final DateTime? lastSyncTime;
  final int syncedRecordsCount;
  final bool isOnline;

  SyncState({
    this.status = SyncStatus.idle,
    this.errorMessage,
    this.lastSyncTime,
    this.syncedRecordsCount = 0,
    this.isOnline = true,
  });

  SyncState copyWith({
    SyncStatus? status,
    String? errorMessage,
    bool clearError = false,
    DateTime? lastSyncTime,
    int? syncedRecordsCount,
    bool? isOnline,
  }) {
    return SyncState(
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      syncedRecordsCount: syncedRecordsCount ?? this.syncedRecordsCount,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}

class SyncNotifier extends StateNotifier<SyncState> {
  final Ref _ref;
  final SyncService _syncService;
  Timer? _periodicTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  int? _currentUserId;

  SyncNotifier(
    this._ref,
    this._syncService, {
    bool enableBackgroundSync = true,
  }) : super(SyncState()) {
    if (enableBackgroundSync) {
      _initConnectivityListener();
      _startPeriodicSync();
    }
  }

  void _initConnectivityListener() {
    try {
      _connectivitySub =
          Connectivity().onConnectivityChanged.listen((result) {
        if (!mounted) return;
        final isOnline = !result.contains(ConnectivityResult.none);
        state = state.copyWith(isOnline: isOnline);
        if (isOnline && _currentUserId != null) {
          syncNow(_currentUserId!, silent: true);
        }
      });
    } catch (_) {}
  }

  void _startPeriodicSync() {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      if (!mounted) return;
      if (_currentUserId != null && state.isOnline) {
        syncNow(_currentUserId!, silent: true);
      }
    });
  }

  void setCurrentUser(int? userId) {
    _currentUserId = userId;
    if (userId == null) {
      resetState();
      return;
    }
    if (state.isOnline) {
      syncNow(userId, silent: true);
    }
  }

  Future<void> syncNow(int userId, {bool silent = false}) async {
    if (!mounted || state.status == SyncStatus.syncing) return;
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    await _executeSync(userId, silent: silent);
  }

  Future<void> _executeSync(int userId, {bool silent = false}) async {
    try {
      final result = await _syncService.syncAll(userId);
      if (!mounted) return;

      final syncedMap = (result['synced_ids'] as Map<String, dynamic>?) ?? {};
      final count = syncedMap.values.fold<int>(
        0,
        (sum, list) => sum + (list is List ? list.length : 0),
      );

      // Reload local Riverpod providers so server updates are reflected immediately
      await _reloadAllUserProviders(userId);
      if (!mounted) return;

      final rejected = (result['rejected_count'] as int?) ?? 0;
      if (rejected > 0 && !silent) {
        state = state.copyWith(
          status: SyncStatus.error,
          lastSyncTime: DateTime.now(),
          syncedRecordsCount: count,
          errorMessage:
              '$rejected ${rejected == 1 ? 'record was' : 'records were'} not accepted by the '
              'server and ${rejected == 1 ? 'is' : 'are'} saved on this phone only. '
              'Please check for unusual values.',
        );
        return;
      }

      state = state.copyWith(
        status: SyncStatus.success,
        lastSyncTime: DateTime.now(),
        clearError: true,
        syncedRecordsCount: count,
      );

      Future.delayed(const Duration(seconds: 4), () {
        if (mounted && state.status == SyncStatus.success) {
          state = state.copyWith(status: SyncStatus.idle);
        }
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e
          .toString()
          .replaceAll('Exception: ', '')
          .replaceAll('Sync error: ', '');
      if (silent) {
        state = state.copyWith(status: SyncStatus.idle, clearError: true);
      } else {
        state = state.copyWith(
          status: SyncStatus.error,
          errorMessage: msg,
        );
      }
    }
  }

  Future<void> _reloadAllUserProviders(int userId) async {
    try {
      await Future.wait([
        _ref.read(bloodSugarProvider.notifier).getBloodSugarEntries(userId),
        _ref.read(bloodPressureProvider.notifier).getBloodPressureEntries(userId),
        _ref.read(foodProvider.notifier).getFoodEntries(userId),
        _ref.read(exerciseProvider.notifier).getExerciseEntries(userId),
        _ref.read(medicationProvider.notifier).getMedicationEntries(userId),
        _ref
            .read(medicationIntakeProvider.notifier)
            .getMedicationIntakeEntries(userId),
        _ref.read(bodyMeasurementProvider.notifier).getBodyMeasurements(userId),
        _ref.read(symptomProvider.notifier).getSymptomEntries(userId),
      ]);
    } catch (_) {}
  }

  Future<void> manualSync(int userId) => syncNow(userId, silent: false);

  void resetState() {
    if (!mounted) return;
    _currentUserId = null;
    state = SyncState(isOnline: state.isOnline);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }
}
