import 'dart:async';

import 'package:bcrypt/bcrypt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/user_dao.dart';
import '../models/local_user.dart';
import '../services/api_service.dart';
import '../services/token_storage.dart';
import 'ai_provider.dart';
import 'blood_pressure_provider.dart';
import 'blood_sugar_provider.dart';
import 'body_measurement_provider.dart';
import 'exercise_provider.dart';
import 'food_provider.dart';
import 'medication_intake_provider.dart';
import 'medication_provider.dart';
import 'symptom_provider.dart';
import 'sync_provider.dart';

final authProvider = StateNotifierProvider<AuthNotifier, LocalUser?>((ref) {
  return AuthNotifier(ref);
});

class AuthNotifier extends StateNotifier<LocalUser?> {
  final Ref _ref;
  final UserDao _userDao;
  final ApiService _apiService;
  final Completer<void> _initCompleter = Completer<void>();
  bool _isInitialized = false;

  /// Kept in memory only, after signing in offline: it lets this phone sign in to the
  /// cloud by itself once there is a connection. Cleared by then, or on sign-out.
  String? _offlinePassword;

  AuthNotifier(
    this._ref, {
    UserDao? userDao,
    ApiService? apiService,
  })  : _userDao = userDao ?? UserDao(),
        _apiService = apiService ?? ApiService(),
        super(null) {
    _loadExistingUser();
  }

  bool get isInitialized => _isInitialized;
  Future<void> get initialized => _initCompleter.future;
  bool get isAuthenticated => state != null;

  Future<void> _loadExistingUser() async {
    try {
      // Explicit sign-in required on cold start for patient privacy.
    } catch (e) {
      debugPrint('AuthNotifier init error: $e');
    } finally {
      _isInitialized = true;
      if (!_initCompleter.isCompleted) {
        _initCompleter.complete();
      }
    }
  }

  Future<Map<String, dynamic>> authenticateUser(
    String username,
    String password,
  ) async {
    final cleanUsername = username.trim().toLowerCase();
    if (cleanUsername.isEmpty || password.isEmpty) {
      return {'success': false, 'error': 'Please enter your email and password.'};
    }

    // 1. Attempt cloud JWT login first so sync & AI/analytics have live tokens
    Map<String, dynamic>? cloudLogin;
    String? cloudError;
    int? cloudStatus;
    try {
      cloudLogin = await _apiService.loginUser({
        'username': cleanUsername,
        'password': password,
      });
    } catch (e) {
      if (e is ApiHttpException) cloudStatus = e.statusCode;
      cloudError = e.toString().replaceAll('Exception: ', '');
    }

    final localUser = await _userDao.getUserByUsername(cleanUsername);
    _offlinePassword = null;

    if (cloudLogin != null) {
      final cloudUserId = (cloudLogin['user_id'] as num?)?.toInt();
      final cloudUserUuid = cloudLogin['user_uuid'] as String?;

      // Fetch full cloud profile if available
      Map<String, dynamic>? cloudProfile;
      try {
        cloudProfile = await _apiService.getMyProfile();
      } catch (_) {}

      final hashedPassword = BCrypt.hashpw(password, BCrypt.gensalt());

      if (localUser != null) {
        final merged = localUser.copyWith(
          cloudId: cloudUserId ?? localUser.cloudId,
          userUuid: cloudUserUuid ?? localUser.userUuid,
          password: hashedPassword,
          nickname: (cloudProfile?['nickname'] as String?) ?? localUser.nickname,
          function: (cloudProfile?['function'] as String?) ?? localUser.function,
          address: (cloudProfile?['address'] as String?) ?? localUser.address,
          dob: (cloudProfile?['dob'] as String?) ?? localUser.dob,
          sex: (cloudProfile?['sex'] as String?) ?? localUser.sex,
          firstDiagnosisDate:
              (cloudProfile?['first_diagnosis_date'] as String?) ??
                  localUser.firstDiagnosisDate,
          smokingStatus: (cloudProfile?['smoking_status'] as String?) ??
              localUser.smokingStatus,
          alcoholConsumption:
              (cloudProfile?['alcohol_consumption'] as String?) ??
                  localUser.alcoholConsumption,
          isSynced: 1,
        );
        await _userDao.updateUser(merged);
        state = merged;
        return {'success': true, 'user': merged};
      } else {
        final created = LocalUser(
          cloudId: cloudUserId,
          userUuid: cloudUserUuid,
          username: cleanUsername,
          password: hashedPassword,
          nickname: (cloudProfile?['nickname'] as String?) ??
              cleanUsername.split('@').first,
          function: cloudProfile?['function'] as String?,
          address: cloudProfile?['address'] as String?,
          dob: cloudProfile?['dob'] as String?,
          sex: cloudProfile?['sex'] as String?,
          firstDiagnosisDate: cloudProfile?['first_diagnosis_date'] as String?,
          smokingStatus: cloudProfile?['smoking_status'] as String?,
          alcoholConsumption: cloudProfile?['alcohol_consumption'] as String?,
          createdAt: DateTime.now().toUtc().toIso8601String(),
          isSynced: 1,
        );
        final localId = await _userDao.insertUser(created);
        final saved = created.copyWith(id: localId);
        state = saved;
        return {'success': true, 'user': saved};
      }
    }

    // 2. Offline-first fallback for already-provisioned local account
    if (localUser != null) {
      if (verifyPassword(password, localUser.password)) {
        await _dropOtherSession(localUser);
        String? warning;
        var retryLater = cloudStatus != 401;
        // The server is reachable but does not know this account: it was created
        // while offline, so register it now. Otherwise it could never sync.
        if (cloudStatus == 401 && localUser.cloudId == null) {
          try {
            final linked = await _registerInCloud(localUser, password);
            await _userDao.updateUser(linked);
            await _keepPasswordIfNoSession(password);
            state = linked;
            return {'success': true, 'user': linked};
          } catch (e) {
            retryLater = !_isRefusal(e);
            warning =
                'Your data is saved on this phone only. Cloud backup failed: '
                '${e.toString().replaceAll('Exception: ', '')}';
          }
        } else if (cloudStatus == 401) {
          warning =
              'The server did not accept this password, so your data stays on this phone only. '
              'If you changed your password, sign in with the new one.';
        }
        if (retryLater) _offlinePassword = password;
        state = localUser;
        return {
          'success': true,
          'user': localUser,
          'offline': true,
          if (warning != null) 'warning': warning,
        };
      }
      return {'success': false, 'error': 'Invalid email or password.'};
    }

    return {
      'success': false,
      'error': cloudError ?? 'Account not found. Please register first.',
    };
  }

  static bool _isRefusal(Object error) =>
      error is ApiHttpException && error.statusCode < 500 && error.statusCode != 429;

  /// Without this, readings entered offline could be uploaded to the account of the
  /// person who used this phone before and closed the app without signing out.
  Future<void> _dropOtherSession(LocalUser user) async {
    final sessionUser = await TokenStorage.instance.getCloudUserId();
    if (user.cloudId == null || sessionUser != user.cloudId) {
      await TokenStorage.instance.clearSession();
    }
  }

  Future<void> _keepPasswordIfNoSession(String password) async {
    final token = await TokenStorage.instance.getAccessToken();
    if (token == null || token.isEmpty) _offlinePassword = password;
  }

  /// Signs in to the cloud after an offline sign-in, creating the cloud account if it
  /// was made offline. Does nothing if that is not needed. Throws when it fails.
  Future<void> restoreCloudSession() async {
    final user = state;
    final password = _offlinePassword;
    if (user?.id == null || password == null) return;
    bool stillSignedIn() =>
        mounted && state?.id == user!.id && _offlinePassword == password;

    try {
      int? cloudId;
      String? userUuid;
      try {
        final login = await _apiService.loginUser(
          {'username': user!.username, 'password': password},
          stillWanted: stillSignedIn,
        );
        cloudId = (login['user_id'] as num?)?.toInt();
        userUuid = login['user_uuid'] as String?;
      } on ApiHttpException catch (e) {
        if (e.statusCode != 401 || user!.cloudId != null || !stillSignedIn()) rethrow;
        final linked = await _registerInCloud(
          state!,
          password,
          stillWanted: stillSignedIn,
        );
        cloudId = linked.cloudId;
        userUuid = linked.userUuid;
      }
      if (!stillSignedIn()) return;
      final updated = state!.copyWith(cloudId: cloudId, userUuid: userUuid, isSynced: 1);
      await _userDao.updateUser(updated);
      if (!stillSignedIn()) return;
      final token = await TokenStorage.instance.getAccessToken();
      if (token != null && token.isNotEmpty) _offlinePassword = null;
      state = updated;
    } catch (e) {
      if (!_isRefusal(e)) rethrow;
      if (stillSignedIn()) _offlinePassword = null;
      throw ApiUnauthorizedException(
        'Cloud backup is off: $e. Please sign out and sign in again.',
      );
    }
  }

  /// Creates the account on the server, signs in, and returns it linked to its cloud ID.
  Future<LocalUser> _registerInCloud(
    LocalUser user,
    String password, {
    bool Function()? stillWanted,
  }) async {
    final optional = <String, String?>{
      'function': user.function,
      'address': user.address,
      'dob': user.dob,
      'sex': user.sex,
      'first_diagnosis_date': user.firstDiagnosisDate,
      'smoking_status': user.smokingStatus,
      'alcohol_consumption': user.alcoholConsumption,
    };
    final created = await _apiService.registerUser({
      'username': user.username,
      'password': password,
      'nickname': user.nickname,
      for (final field in optional.entries)
        if (field.value != null && field.value!.trim().isNotEmpty)
          field.key: field.value!.trim(),
    });
    final linked = user.copyWith(
      cloudId: (created['id'] as num?)?.toInt(),
      userUuid: created['user_uuid'] as String?,
      isSynced: 1,
    );
    try {
      await _apiService.loginUser(
        {'username': user.username, 'password': password},
        stillWanted: stillWanted,
      );
    } catch (e) {
      // The account exists; the next sign-in will fetch tokens.
      debugPrint('Cloud sign-in after registration deferred: $e');
    }
    return linked;
  }

  Future<Map<String, dynamic>> registerUser({
    required String username,
    required String password,
    required String nickname,
    String? function,
    String? address,
    String? dob,
    String? sex,
    String? firstDiagnosisDate,
    String? smokingStatus,
    String? alcoholConsumption,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    if (password.length < 8) {
      return {
        'success': false,
        'error': 'Password must be at least 8 characters long.',
      };
    }

    try {
      final existingUser = await _userDao.getUserByUsername(cleanUsername);
      if (existingUser != null) {
        return {'success': false, 'error': 'An account with this email already exists.'};
      }

      var newUser = LocalUser(
        username: cleanUsername,
        password: BCrypt.hashpw(password, BCrypt.gensalt()),
        nickname: nickname.trim(),
        function: function?.trim(),
        address: address?.trim(),
        dob: dob,
        sex: sex,
        firstDiagnosisDate: firstDiagnosisDate,
        smokingStatus: smokingStatus,
        alcoholConsumption: alcoholConsumption,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        isSynced: 0,
      );

      // Whoever used this phone before may still have a session here
      await TokenStorage.instance.clearSession();
      _offlinePassword = null;
      var offline = false;
      try {
        newUser = await _registerInCloud(newUser, password);
      } on ApiHttpException catch (e) {
        if (e.message.toLowerCase().contains('already registered')) {
          return {'success': false, 'error': 'This email is already registered. Please sign in.'};
        }
        // The server refused the details (or is rate limiting): let the user fix or retry
        if (e.statusCode < 500) return {'success': false, 'error': e.message};
        offline = true;
        debugPrint('Cloud registration deferred (HTTP ${e.statusCode})');
      } catch (e) {
        // Unreachable: keep a local account; the next online sign-in registers it
        offline = true;
        debugPrint('Cloud registration deferred (offline): $e');
      }

      final userId = await _userDao.insertUser(newUser);
      newUser = newUser.copyWith(id: userId);
      await _keepPasswordIfNoSession(password);
      state = newUser;
      return {'success': true, 'user': newUser, if (offline) 'offline': true};
    } catch (e) {
      debugPrint('Register error: $e');
      return {'success': false, 'error': 'Unable to complete registration. Please try again.'};
    }
  }

  Future<void> logout() async {
    _offlinePassword = null;
    final refreshToken = await TokenStorage.instance.getRefreshToken();
    await TokenStorage.instance.clearSession();
    if (refreshToken != null && refreshToken.isNotEmpty) {
      // Do not make the user wait for the server, or fail when offline
      unawaited(
        _apiService.logout(refreshToken).catchError(
              (Object e) => debugPrint('Cloud sign-out skipped: $e'),
            ),
      );
    }
    // Clear every in-memory health provider to prevent cross-account data bleed
    _ref.read(bloodSugarProvider.notifier).clearEntries();
    _ref.read(bloodPressureProvider.notifier).clearEntries();
    _ref.read(foodProvider.notifier).clearEntries();
    _ref.read(exerciseProvider.notifier).clearEntries();
    _ref.read(medicationProvider.notifier).clearEntries();
    _ref.read(medicationIntakeProvider.notifier).clearEntries();
    _ref.read(bodyMeasurementProvider.notifier).clearEntries();
    _ref.read(symptomProvider.notifier).clearEntries();
    _ref.read(aiRecommendationsProvider.notifier).clear();
    _ref.read(syncProvider.notifier).resetState();
    state = null;
  }

  /// Changes the password on the server (signing out other devices) and on this phone.
  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = state;
    if (user?.id == null) return {'success': false, 'error': 'Please sign in again.'};
    if (newPassword.length < 8) {
      return {'success': false, 'error': 'Password must be at least 8 characters long.'};
    }
    try {
      if (user!.cloudId != null) {
        await _apiService.changePassword(currentPassword, newPassword);
      } else if (!verifyPassword(currentPassword, user.password)) {
        return {'success': false, 'error': 'Incorrect password'};
      }
      final updated = user.copyWith(
        password: BCrypt.hashpw(newPassword, BCrypt.gensalt()),
      );
      await _userDao.updateUser(updated);
      if (_offlinePassword != null) _offlinePassword = newPassword;
      state = updated;
      return {'success': true};
    } catch (e) {
      return {'success': false, 'error': _accountError(e)};
    }
  }

  /// Permanently deletes the account and its records, on the server first and
  /// then on this phone, and signs out.
  Future<Map<String, dynamic>> deleteAccount(String password) async {
    final user = state;
    if (user?.id == null) return {'success': false, 'error': 'Please sign in again.'};
    try {
      if (user!.cloudId != null) {
        await _apiService.deleteAccount(password);
      } else if (!verifyPassword(password, user.password)) {
        return {'success': false, 'error': 'Incorrect password'};
      }
      await _userDao.deleteUser(user.id!);
      await TokenStorage.instance.clearLastSyncedAt(user.id!);
      await logout();
      return {'success': true};
    } catch (e) {
      return {'success': false, 'error': _accountError(e)};
    }
  }

  String _accountError(Object error) {
    if (error is ApiHttpException) return error.message;
    if (error is ApiUnauthorizedException) {
      return 'Your session has expired. Please sign out, sign in again and retry.';
    }
    debugPrint('Account change failed: $error');
    return 'Could not reach the server. Check your internet connection and try again.';
  }

  Future<Map<String, dynamic>> updateUser(LocalUser user) async {
    try {
      await _userDao.updateUser(user);
      state = user;
      // Best-effort sync to backend /api/v1/auth/me
      try {
        final token = await TokenStorage.instance.getAccessToken();
        if (token != null && token.isNotEmpty) {
          await _apiService.updateMyProfile({
            'nickname': user.nickname,
            'function': user.function,
            'address': user.address,
            'dob': (user.dob != null && user.dob!.isNotEmpty) ? user.dob : null,
            'sex': user.sex,
            'first_diagnosis_date': (user.firstDiagnosisDate != null &&
                    user.firstDiagnosisDate!.isNotEmpty)
                ? user.firstDiagnosisDate
                : null,
            'smoking_status': user.smokingStatus,
            'alcohol_consumption': user.alcoholConsumption,
          });
        }
      } catch (e) {
        debugPrint('Cloud profile update deferred: $e');
      }
      return {'success': true};
    } catch (e) {
      debugPrint('Update user error: $e');
      return {'success': false, 'error': 'Unable to update profile.'};
    }
  }

  static bool verifyPassword(String plainTextPassword, String hashedPassword) {
    try {
      return BCrypt.checkpw(plainTextPassword, hashedPassword);
    } catch (_) {
      return false;
    }
  }
}
