import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../database/sync_service.dart';

final syncProvider =
    StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  return SyncNotifier(SyncService());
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
    DateTime? lastSyncTime,
    int? syncedRecordsCount,
    bool? isOnline,
  }) {
    return SyncState(
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      syncedRecordsCount: syncedRecordsCount ?? this.syncedRecordsCount,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}

class SyncNotifier extends StateNotifier<SyncState> {
  final SyncService _syncService;
  Timer? _periodicTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  int? _currentUserId;

  SyncNotifier(this._syncService) : super(SyncState()) {
    _initConnectivityListener();
    _startPeriodicSync();
  }

  void _initConnectivityListener() {
    try {
      _connectivitySub = Connectivity()
          .onConnectivityChanged
          .listen((result) {
        final isOnline = !result.contains(ConnectivityResult.none);
        state = state.copyWith(isOnline: isOnline);
        if (isOnline && _currentUserId != null) {
          syncNow(_currentUserId!);
        }
      });
    } catch (_) {}
  }

  void _startPeriodicSync() {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      if (_currentUserId != null && state.isOnline) {
        syncNow(_currentUserId!, silent: true);
      }
    });
  }

  void setCurrentUser(int? userId) {
    _currentUserId = userId;
    if (userId != null && state.isOnline) {
      syncNow(userId, silent: true);
    }
  }

  Future<void> syncNow(int userId, {bool silent = false}) async {
    if (state.status == SyncStatus.syncing) return;
    state = state.copyWith(status: SyncStatus.syncing, errorMessage: null);

    await _executeSync(userId, silent: silent);
  }

  Future<void> _executeSync(int userId, {bool silent = false}) async {
    try {
      final result = await _syncService.syncAll(userId);
      final count =
          ((result['synced_ids'] as Map<String, dynamic>?) ?? {})
              .values
              .fold<int>(0, (sum, list) => sum + (list as List).length);

      state = state.copyWith(
        status: SyncStatus.success,
        lastSyncTime: DateTime.now(),
        errorMessage: null,
        syncedRecordsCount: count,
      );

      Future.delayed(const Duration(seconds: 4), () {
        if (state.status == SyncStatus.success) {
          state = state.copyWith(status: SyncStatus.idle);
        }
      });
    } catch (e) {
      final msg = e
          .toString()
          .replaceAll('Exception: ', '')
          .replaceAll('Sync error: ', '');
      state = state.copyWith(
        status: SyncStatus.error,
        errorMessage: msg,
      );
    }
  }

  Future<void> manualSync(int userId) => syncNow(userId, silent: false);

  void resetState() {
    state = SyncState(isOnline: state.isOnline);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }
}
