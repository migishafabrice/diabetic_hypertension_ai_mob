import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;

import 'token_storage.dart';

class ApiUnauthorizedException implements Exception {
  final String message;
  const ApiUnauthorizedException([this.message = 'Session expired. Please sign in again.']);
  @override
  String toString() => message;
}

/// The server was reached and answered with an error (unlike being offline).
class ApiHttpException implements Exception {
  final int statusCode;
  final String message;
  const ApiHttpException(this.statusCode, this.message);
  @override
  String toString() => message;
}

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  http.Client _httpClient = http.Client();
  String? _overrideBaseUrl;

  static const String _dartDefineBackendUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: '',
  );

  @visibleForTesting
  void configureForTesting({http.Client? client, String? baseUrl}) {
    if (client != null) _httpClient = client;
    _overrideBaseUrl = baseUrl;
  }

  /// Whether this build was given a server address with
  /// `--dart-define=BACKEND_API_URL=...`. Otherwise [baseUrl] is the local dev server.
  static bool get isBackendConfigured => _dartDefineBackendUrl.trim().isNotEmpty;

  String get baseUrl {
    final configured = (_overrideBaseUrl ?? _dartDefineBackendUrl).trim();
    if (configured.isNotEmpty) {
      final clean = configured.endsWith('/')
          ? configured.substring(0, configured.length - 1)
          : configured;
      if (!kIsWeb && !Platform.isAndroid && clean.contains('10.0.2.2')) {
        return clean.replaceAll('10.0.2.2', '127.0.0.1');
      }
      return clean;
    }
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  Future<Map<String, String>> _buildHeaders({bool authenticated = true}) async {
    final map = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (authenticated) {
      final token = await TokenStorage.instance.getAccessToken();
      if (token != null && token.isNotEmpty) {
        map['Authorization'] = 'Bearer $token';
      }
    }
    return map;
  }

  Future<bool>? _refreshing;

  /// Refreshes the session once, even when several requests fail at the same time.
  Future<bool> _tryRefreshToken() =>
      _refreshing ??= _refreshSession().whenComplete(() => _refreshing = null);

  Future<bool> _refreshSession() async {
    final refreshToken = await TokenStorage.instance.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;

    try {
      final resp = await _httpClient
          .post(
            Uri.parse('$baseUrl/api/v1/auth/refresh'),
            headers: await _buildHeaders(authenticated: false),
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200) {
        // The user signed out, or into another account, while this was running
        if (await TokenStorage.instance.getRefreshToken() != refreshToken) return false;
        return await _saveSession(jsonDecode(resp.body) as Map<String, dynamic>);
      }
    } catch (_) {}
    return false;
  }

  Future<bool> _saveSession(Map<String, dynamic> data) async {
    final access = data['access_token'] as String?;
    if (access == null || access.isEmpty) return false;
    await TokenStorage.instance.saveSession(
      accessToken: access,
      refreshToken: data['refresh_token'] as String?,
      cloudUserId: (data['user_id'] as num?)?.toInt(),
      userUuid: data['user_uuid'] as String?,
    );
    return true;
  }

  Future<http.Response> _sendAuthenticated(
    String method,
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    String? sentAuthorization;
    Future<http.Response> execute() async {
      final uri = Uri.parse('$baseUrl$path');
      final hdrs = await _buildHeaders(authenticated: true);
      sentAuthorization = hdrs['Authorization'];
      final encoded = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'GET':
          return _httpClient.get(uri, headers: hdrs).timeout(timeout);
        case 'PUT':
          return _httpClient.put(uri, headers: hdrs, body: encoded).timeout(timeout);
        case 'DELETE':
          return _httpClient.delete(uri, headers: hdrs).timeout(timeout);
        default:
          return _httpClient.post(uri, headers: hdrs, body: encoded).timeout(timeout);
      }
    }

    final account = await TokenStorage.instance.getCloudUserId();
    var response = await execute();
    if (response.statusCode == 401) {
      // Never resend one patient's data with the session of another who signed in meanwhile
      if (await TokenStorage.instance.getCloudUserId() != account) {
        throw const ApiUnauthorizedException();
      }
      // Another request may have refreshed the session while this one was on its way
      final current = (await _buildHeaders())['Authorization'];
      final alreadyRefreshed = current != null && current != sentAuthorization;
      if (alreadyRefreshed || await _tryRefreshToken()) {
        response = await execute();
      }
    }
    if (response.statusCode == 401) {
      throw const ApiUnauthorizedException();
    }
    return response;
  }

  String _extractErrorMessage(http.Response response, String fallback) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] is String) {
            return first['msg'] as String;
          }
        }
      }
    } catch (_) {}
    return '$fallback (HTTP ${response.statusCode})';
  }

  /// Whether the DiaCare server itself answers. Being on Wi-Fi is not enough:
  /// the network may have no internet, or show its own sign-in page.
  Future<bool> isServerReachable() async {
    try {
      final response = await _httpClient
          .get(Uri.parse('$baseUrl/'), headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body);
      return body is Map && body['status'] == 'healthy';
    } catch (_) {
      return false;
    }
  }

  // ── Authentication ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> registerUser(Map<String, dynamic> userData) async {
    try {
      final response = await _httpClient
          .post(
            Uri.parse('$baseUrl/api/v1/auth/register'),
            headers: await _buildHeaders(authenticated: false),
            body: jsonEncode(userData),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 201 || response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw ApiHttpException(
        response.statusCode,
        _extractErrorMessage(response, 'Registration failed'),
      );
    } on TimeoutException {
      throw Exception('Registration request timed out.');
    }
  }

  /// The session is kept only if [stillWanted] says so when the answer arrives.
  Future<Map<String, dynamic>> loginUser(
    Map<String, dynamic> credentials, {
    bool Function()? stillWanted,
  }) async {
    try {
      final response = await _httpClient
          .post(
            Uri.parse('$baseUrl/api/v1/auth/login'),
            headers: await _buildHeaders(authenticated: false),
            body: jsonEncode(credentials),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (stillWanted?.call() ?? true) await _saveSession(data);
        return data;
      }
      throw ApiHttpException(
        response.statusCode,
        _extractErrorMessage(response, 'Invalid email or password'),
      );
    } on TimeoutException {
      throw Exception('Login request timed out.');
    }
  }

  /// Ends the session on the server, so its tokens stop working everywhere.
  Future<void> logout(String refreshToken) async {
    await _httpClient
        .post(
          Uri.parse('$baseUrl/api/v1/auth/logout'),
          headers: await _buildHeaders(authenticated: false),
          body: jsonEncode({'refresh_token': refreshToken}),
        )
        .timeout(const Duration(seconds: 10));
  }

  /// Changes the password, which signs out every other device.
  Future<void> changePassword(String currentPassword, String newPassword) async {
    final response = await _sendAuthenticated(
      'POST',
      '/api/v1/auth/change-password',
      body: {'current_password': currentPassword, 'new_password': newPassword},
    );
    if (response.statusCode != 200) {
      throw ApiHttpException(
        response.statusCode,
        _extractErrorMessage(response, 'Failed to change the password'),
      );
    }
    await _saveSession(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteAccount(String password) async {
    final response = await _sendAuthenticated(
      'POST',
      '/api/v1/auth/delete-account',
      body: {'password': password},
    );
    if (response.statusCode != 200) {
      throw ApiHttpException(
        response.statusCode,
        _extractErrorMessage(response, 'Failed to delete the account'),
      );
    }
  }

  Future<String> requestPasswordReset(String username) =>
      _postPublic('/api/v1/auth/password-reset/request', {'username': username});

  Future<String> confirmPasswordReset({
    required String username,
    required String code,
    required String newPassword,
  }) =>
      _postPublic('/api/v1/auth/password-reset/confirm', {
        'username': username,
        'code': code,
        'new_password': newPassword,
      });

  /// Posts without signing in and returns the server's message.
  Future<String> _postPublic(String path, Map<String, dynamic> body) async {
    final response = await _httpClient
        .post(
          Uri.parse('$baseUrl$path'),
          headers: await _buildHeaders(authenticated: false),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    final message = _extractErrorMessage(response, 'Request failed');
    if (response.statusCode >= 300) {
      throw ApiHttpException(response.statusCode, message);
    }
    return message;
  }

  Future<Map<String, dynamic>> getMyProfile() async {
    final response = await _sendAuthenticated(
      'GET',
      '/api/v1/auth/me',
      timeout: const Duration(seconds: 12),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load profile'));
  }

  Future<Map<String, dynamic>> updateMyProfile(Map<String, dynamic> profileData) async {
    final response = await _sendAuthenticated(
      'PUT',
      '/api/v1/auth/me',
      body: profileData,
      timeout: const Duration(seconds: 12),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update profile'));
  }

  // ── Synchronization ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> syncData(Map<String, dynamic> syncPayload) async {
    try {
      final response = await _sendAuthenticated(
        'POST',
        '/api/v1/sync',
        body: syncPayload,
        timeout: const Duration(seconds: 30),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw ApiHttpException(
        response.statusCode,
        _extractErrorMessage(response, 'Sync failed'),
      );
    } on TimeoutException {
      throw Exception('Server connection timed out while syncing.');
    }
  }

  // ── Unified Clinical Analytics & AI / ML ────────────────────────────────────

  Future<Map<String, dynamic>> getAnalyticsSummary({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final params = <String>[];
    if (startDate != null) {
      params.add('start_date=${_isoDate(startDate)}');
    }
    if (endDate != null) {
      params.add('end_date=${_isoDate(endDate)}');
    }
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    final response = await _sendAuthenticated(
      'GET',
      '/api/v1/analytics/summary$query',
      timeout: const Duration(seconds: 15),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load analytics'));
  }

  Future<Map<String, dynamic>> getAIRecommendations({
    int? userId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final payload = <String, dynamic>{
        if (userId != null) 'user_id': userId,
        if (startDate != null) 'start_date': _isoDate(startDate),
        if (endDate != null) 'end_date': _isoDate(endDate),
      };
      final response = await _sendAuthenticated(
        'POST',
        '/api/v1/ai/recommendations',
        body: payload,
        timeout: const Duration(seconds: 25),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw Exception(_extractErrorMessage(response, 'Failed to generate AI insights'));
    } on TimeoutException {
      throw Exception('AI analysis request timed out.');
    }
  }

  Future<Map<String, dynamic>> getUserRiskAssessment(int cloudUserId) async {
    final response = await _sendAuthenticated(
      'POST',
      '/api/v1/ml/user-risk/$cloudUserId',
      timeout: const Duration(seconds: 15),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to get risk assessment'));
  }

  Future<Map<String, dynamic>> predictComplicationRisk(
    Map<String, dynamic> monitoringData,
  ) async {
    final response = await _sendAuthenticated(
      'POST',
      '/api/v1/ml/predict-risk',
      body: monitoringData,
      timeout: const Duration(seconds: 15),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to predict risk'));
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
