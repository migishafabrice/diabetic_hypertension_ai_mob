import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/sync_service.dart';
import '../services/api_service.dart';
import '../services/token_storage.dart';
import 'ai_provider.dart';
import 'auth_provider.dart';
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

/// Online means that the DiaCare server answers, not just that Wi-Fi is on.
enum ConnectionStatus { checking, online, noInternet, serverUnreachable }

class SyncState {
  final SyncStatus status;
  final String? errorMessage;
  final DateTime? lastSyncTime;
  final int syncedRecordsCount;
  final ConnectionStatus connection;

  /// Records saved on this phone that the cloud does not have yet.
  final int pendingCount;

  /// How many records the server refused in the last sync.
  final int rejectedCount;

  /// The server answers, but no longer accepts this session.
  final bool needsSignIn;

  const SyncState({
    this.status = SyncStatus.idle,
    this.errorMessage,
    this.lastSyncTime,
    this.syncedRecordsCount = 0,
    this.connection = ConnectionStatus.checking,
    this.pendingCount = 0,
    this.rejectedCount = 0,
    this.needsSignIn = false,
  });

  bool get isOnline => connection == ConnectionStatus.online;
  bool get isOffline =>
      connection == ConnectionStatus.noInternet ||
      connection == ConnectionStatus.serverUnreachable;

  SyncState copyWith({
    SyncStatus? status,
    String? errorMessage,
    bool clearError = false,
    DateTime? lastSyncTime,
    int? syncedRecordsCount,
    ConnectionStatus? connection,
    int? pendingCount,
    int? rejectedCount,
    bool? needsSignIn,
  }) {
    return SyncState(
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      syncedRecordsCount: syncedRecordsCount ?? this.syncedRecordsCount,
      connection: connection ?? this.connection,
      pendingCount: pendingCount ?? this.pendingCount,
      rejectedCount: rejectedCount ?? this.rejectedCount,
      needsSignIn: needsSignIn ?? this.needsSignIn,
    );
  }
}

/// Keeps this phone and the cloud in step: uploads new records soon after they are saved,
/// or as soon as the server can be reached again, and stores the cloud analysis.
class SyncNotifier extends StateNotifier<SyncState> {
  /// Each cloud analysis uses the AI quota, so a series of entries shares one.
  static const Duration _analysisInterval = Duration(minutes: 5);

  final Ref _ref;
  final SyncService _syncService;
  final bool _background;
  final Duration saveDelay;
  final Duration checkInterval;

  Timer? _periodicTimer;
  Timer? _checkTimer;
  Timer? _saveTimer;
  Timer? _analysisTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Future<void>? _checking;
  Future<void>? _syncing;
  int? _currentUserId;
  bool _inForeground = true;

  /// Goes up when the network changes, so an answer from the old network is not trusted.
  int _networkChanges = 0;

  /// Goes up at sign-out, so a sync still running cannot touch the next user's state.
  int _session = 0;

  /// The changes in the last upload attempt: they are not retried on every save.
  Map<String, String> _attempted = const {};
  DateTime? _lastAnalysisAt;

  SyncNotifier(
    this._ref,
    this._syncService, {
    bool enableBackgroundSync = true,
    this.saveDelay = const Duration(seconds: 2),
    this.checkInterval = const Duration(seconds: 10),
  })  : _background = enableBackgroundSync,
        super(const SyncState()) {
    if (enableBackgroundSync) {
      _listenToNetwork();
      _listenToRecords();
      _startTimers();
      unawaited(checkConnection());
    }
  }

  // ── Online or offline ───────────────────────────────────────────────────────

  void _listenToNetwork() {
    _connectivitySub = Connectivity().onConnectivityChanged.listen(
      (result) {
        if (!mounted) return;
        _networkChanges++;
        if (result.contains(ConnectivityResult.none)) {
          _setConnection(ConnectionStatus.noInternet);
        }
        checkConnection();
      },
      // Not available on this device: the regular checks below still work
      onError: (Object e) => debugPrint('Network changes unavailable: $e'),
    );
  }

  void _startTimers() {
    var ticks = 0;
    _checkTimer = Timer.periodic(checkInterval, (_) {
      // Once a minute is enough while online, which saves battery
      ticks++;
      if (_inForeground && (ticks % 6 == 0 || !state.isOnline)) checkConnection();
    });
    _periodicTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      final userId = _currentUserId;
      if (_inForeground && userId != null && state.isOnline) syncNow(userId, silent: true);
    });
  }

  void setForeground(bool value) {
    _inForeground = value;
    if (value && _background) checkConnection();
  }

  /// Asks the server whether it is there, and uploads waiting records if it is back.
  Future<void> checkConnection() =>
      _checking ??= _checkConnection().whenComplete(() => _checking = null);

  Future<void> _checkConnection() async {
    int before;
    ConnectionStatus result;
    do {
      before = _networkChanges;
      if (await ApiService().isServerReachable()) {
        result = ConnectionStatus.online;
      } else {
        result = await _hasNetwork()
            ? ConnectionStatus.serverUnreachable
            : ConnectionStatus.noInternet;
      }
    } while (mounted && before != _networkChanges);
    _setConnection(result);
  }

  Future<bool> _hasNetwork() async {
    try {
      final result = await Connectivity().checkConnectivity();
      return !result.contains(ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  void _setConnection(ConnectionStatus connection) {
    if (!mounted || state.connection == connection) return;
    final cameOnline = !state.isOnline && connection == ConnectionStatus.online;
    state = state.copyWith(connection: connection);
    final userId = _currentUserId;
    if (cameOnline && _background && userId != null) syncNow(userId, silent: true);
  }

  // ── Uploading new records ───────────────────────────────────────────────────

  void _listenToRecords() {
    for (final provider in <ProviderListenable<Object?>>[
      bloodSugarProvider,
      bloodPressureProvider,
      foodProvider,
      exerciseProvider,
      medicationProvider,
      medicationIntakeProvider,
      bodyMeasurementProvider,
      symptomProvider,
    ]) {
      _ref.listen<Object?>(provider, (_, _) => _onRecordsChanged());
    }
  }

  void _onRecordsChanged() {
    // After a sync, _runSync looks for new changes itself
    if (_currentUserId == null || _syncing != null) return;
    unawaited(_refreshPending());
    _scheduleUpload();
  }

  void _scheduleUpload() {
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, () async {
      final pending = await _refreshPending();
      final userId = _currentUserId;
      if (!mounted || userId == null || !state.isOnline) return;
      if (_hasNew(pending)) await syncNow(userId, silent: true);
    });
  }

  bool _hasNew(Map<String, String> pending) =>
      pending.entries.any((e) => _attempted[e.key] != e.value);

  Future<Map<String, String>> _refreshPending() async {
    final userId = _currentUserId;
    if (userId == null) return const {};
    try {
      final pending = await _syncService.pendingChanges(userId);
      if (!mounted || _currentUserId != userId) return const {};
      if (state.pendingCount != pending.length) {
        state = state.copyWith(pendingCount: pending.length);
      }
      return pending;
    } catch (e) {
      debugPrint('Could not count waiting records: $e');
      return const {};
    }
  }

  void setCurrentUser(int? userId) {
    if (userId == null) {
      resetState();
      return;
    }
    _currentUserId = userId;
    if (_background) unawaited(_refreshPending());
    if (!state.isOffline) syncNow(userId, silent: true);
  }

  /// If a sync is already running, waits for that one.
  Future<void> syncNow(int userId, {bool silent = false}) {
    if (!mounted) return Future.value();
    return _syncing ??= _runSync(userId, silent: silent);
  }

  Future<void> _runSync(int userId, {required bool silent}) async {
    final session = _session;
    bool current() => mounted && _session == session;
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    try {
      await _sync(userId, silent: silent, current: current);
    } catch (e) {
      if (current()) await _onSyncFailed(e, silent: silent);
    } finally {
      _syncing = null;
    }
    if (!mounted) return;
    if (!_background) return;

    final nextUser = _currentUserId;
    if (nextUser == null) return;
    if (!current()) {
      // Someone signed in while this was running
      unawaited(syncNow(nextUser, silent: true));
      return;
    }
    // Saved or edited while this was running
    if (_hasNew(await _refreshPending())) _scheduleUpload();
    if (current() && state.status != SyncStatus.error && state.isOnline) {
      unawaited(_storeCloudAnalysis(nextUser));
    }
  }

  Future<void> _sync(
    int userId, {
    required bool silent,
    required bool Function() current,
  }) async {
    final token = await TokenStorage.instance.getAccessToken();
    if (token == null || token.isEmpty) {
      // Signed in while offline: sign in to the cloud now
      await _ref.read(authProvider.notifier).restoreCloudSession();
      if (!current()) return;
    }

    _attempted = await _syncService.pendingChanges(userId);
    final result = await _syncService.syncAll(userId);
    if (!current()) return;

    final syncedMap = (result['synced_ids'] as Map<String, dynamic>?) ?? {};
    final count = syncedMap.values.fold<int>(
      0,
      (sum, list) => sum + (list is List ? list.length : 0),
    );

    // Reload local Riverpod providers so server updates are reflected immediately
    await _reloadAllUserProviders(userId);
    if (!current()) return;

    final rejected = (result['rejected_count'] as int?) ?? 0;
    final showRejected = rejected > 0 && !silent;
    state = state.copyWith(
      status: showRejected ? SyncStatus.error : SyncStatus.success,
      connection: ConnectionStatus.online,
      lastSyncTime: DateTime.now(),
      syncedRecordsCount: count,
      rejectedCount: rejected,
      needsSignIn: false,
      clearError: true,
    );
    if (showRejected) {
      state = state.copyWith(
        errorMessage:
            '$rejected ${rejected == 1 ? 'record was' : 'records were'} not accepted by the '
            'server and ${rejected == 1 ? 'is' : 'are'} saved on this phone only. '
            'Please check for unusual values.',
      );
      return;
    }

    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && state.status == SyncStatus.success) {
        state = state.copyWith(status: SyncStatus.idle);
      }
    });
  }

  Future<void> _onSyncFailed(Object error, {required bool silent}) async {
    final refusedSession = error is ApiUnauthorizedException;
    state = state.copyWith(
      status: silent ? SyncStatus.idle : SyncStatus.error,
      errorMessage: silent
          ? null
          : error.toString().replaceAll('Exception: ', '').replaceAll('Sync error: ', ''),
      needsSignIn: refusedSession ? true : null,
    );
    // Without an answer from the server, this phone may have gone offline
    if (_background && !refusedSession && error is! ApiHttpException) {
      await checkConnection();
    }
  }

  // ── Cloud analysis kept on this phone ───────────────────────────────────────

  Future<void> _storeCloudAnalysis(int userId) async {
    final user = _ref.read(authProvider);
    if (user == null || user.id != userId) return;
    // An analysis that misses readings would not be stored
    if (state.pendingCount > 0) return;
    final repository = _ref.read(aiAnalysisRepositoryProvider);
    try {
      if (await repository.hasCurrentAnalysis(userId)) return;
      if (!mounted || _currentUserId != userId) return;

      final last = _lastAnalysisAt;
      final wait = last == null
          ? Duration.zero
          : _analysisInterval - DateTime.now().difference(last);
      _analysisTimer?.cancel();
      if (wait > Duration.zero) {
        _analysisTimer = Timer(wait, () {
          if (mounted && _currentUserId == userId && state.isOnline) {
            _storeCloudAnalysis(userId);
          }
        });
        return;
      }
      _lastAnalysisAt = DateTime.now();
      await repository.fetchLast7Days(user);
    } catch (e) {
      debugPrint('Cloud analysis not stored: $e');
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
    _session++;
    _attempted = const {};
    _lastAnalysisAt = null;
    _saveTimer?.cancel();
    _analysisTimer?.cancel();
    state = SyncState(connection: state.connection);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _checkTimer?.cancel();
    _saveTimer?.cancel();
    _analysisTimer?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }
}
