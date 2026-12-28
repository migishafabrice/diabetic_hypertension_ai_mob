import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure key-value storage for JWT tokens, sync cursors, and background
/// session grace timestamps. Falls back gracefully to an in-memory map in
/// headless unit tests where platform channels are unavailable.
class TokenStorage {
  static final TokenStorage instance = TokenStorage._internal();
  factory TokenStorage() => instance;
  TokenStorage._internal();

  static const _kAccessToken = 'diacare_access_token';
  static const _kRefreshToken = 'diacare_refresh_token';
  static const _kCloudUserId = 'diacare_cloud_user_id';
  static const _kUserUuid = 'diacare_user_uuid';
  static const _kLastSyncedPrefix = 'diacare_last_synced_';
  static const _kPausedAtMs = 'diacare_paused_at_ms';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  final Map<String, String> _memoryFallback = {};
  bool _useMemoryFallback = false;

  @visibleForTesting
  void enableMemoryFallbackForTesting() {
    _useMemoryFallback = true;
    _memoryFallback.clear();
  }

  Future<void> _write(String key, String? value) async {
    if (value == null) {
      await _delete(key);
      return;
    }
    if (_useMemoryFallback) {
      _memoryFallback[key] = value;
      return;
    }
    try {
      await _secureStorage.write(key: key, value: value);
    } catch (_) {
      _useMemoryFallback = true;
      _memoryFallback[key] = value;
    }
  }

  Future<String?> _read(String key) async {
    if (_useMemoryFallback) {
      return _memoryFallback[key];
    }
    try {
      return await _secureStorage.read(key: key);
    } catch (_) {
      _useMemoryFallback = true;
      return _memoryFallback[key];
    }
  }

  Future<void> _delete(String key) async {
    _memoryFallback.remove(key);
    if (_useMemoryFallback) return;
    try {
      await _secureStorage.delete(key: key);
    } catch (_) {
      _useMemoryFallback = true;
    }
  }

  Future<void> saveSession({
    required String accessToken,
    String? refreshToken,
    int? cloudUserId,
    String? userUuid,
  }) async {
    await _write(_kAccessToken, accessToken);
    if (refreshToken != null) {
      await _write(_kRefreshToken, refreshToken);
    }
    if (cloudUserId != null) {
      await _write(_kCloudUserId, cloudUserId.toString());
    }
    if (userUuid != null) {
      await _write(_kUserUuid, userUuid);
    }
  }

  Future<String?> getAccessToken() => _read(_kAccessToken);
  Future<String?> getRefreshToken() => _read(_kRefreshToken);

  Future<int?> getCloudUserId() async {
    final raw = await _read(_kCloudUserId);
    return raw != null ? int.tryParse(raw) : null;
  }

  Future<String?> getUserUuid() => _read(_kUserUuid);

  Future<void> saveLastSyncedAt(int localUserId, String isoTimestamp) {
    return _write('$_kLastSyncedPrefix$localUserId', isoTimestamp);
  }

  Future<String?> getLastSyncedAt(int localUserId) {
    return _read('$_kLastSyncedPrefix$localUserId');
  }

  Future<void> clearLastSyncedAt(int localUserId) {
    return _delete('$_kLastSyncedPrefix$localUserId');
  }

  Future<void> savePausedAt(DateTime timestamp) {
    return _write(_kPausedAtMs, timestamp.millisecondsSinceEpoch.toString());
  }

  Future<DateTime?> getPausedAt() async {
    final raw = await _read(_kPausedAtMs);
    final ms = raw != null ? int.tryParse(raw) : null;
    return ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  Future<void> clearPausedAt() => _delete(_kPausedAtMs);

  Future<void> clearSession() async {
    await _delete(_kAccessToken);
    await _delete(_kRefreshToken);
    await _delete(_kCloudUserId);
    await _delete(_kUserUuid);
    await _delete(_kPausedAtMs);
  }
}
