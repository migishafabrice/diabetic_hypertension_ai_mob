import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode;

/// Privacy-safe logger for AI operations.
/// Never logs Protected Health Information (PHI), credentials, or raw payloads.
class AiLogger {
  static const _name = 'AiService';

  static const Set<String> _sensitiveKeys = {
    'patientprofile',
    'monitoring',
    'history',
    'username',
    'nickname',
    'email',
    'password',
    'address',
    'dob',
    'note',
    'notes',
    'foodintake',
    'food_description',
    'symptoms',
    'symptomname',
    'bloodpressure',
    'fastingglucose',
    'randomglucose',
    'hba1c',
    'bmi',
    'authorization',
    'token',
    'access_token',
    'refresh_token',
    'api_key',
    'apikey',
  };

  static void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? data,
  }) {
    if (!kDebugMode) return;
    developer.log(
      _format(message, _redactMap(data)),
      name: _name,
      level: 1000,
      error: error?.runtimeType.toString(),
      stackTrace: stackTrace,
    );
  }

  static void info(String message, {Map<String, Object?>? data}) {
    if (!kDebugMode) return;
    developer.log(_format(message, _redactMap(data)), name: _name);
  }

  static void warning(String message, {Map<String, Object?>? data}) {
    if (!kDebugMode) return;
    developer.log(
      _format(message, _redactMap(data)),
      name: _name,
      level: 900,
    );
  }

  static void logRequest({
    required String provider,
    required String model,
    required Map<String, dynamic> payload,
  }) {
    info(
      'AI request prepared',
      data: {
        'provider': provider,
        'model': model,
        'payloadKeys': payload.keys.toList(),
        'historyCount': (payload['history'] as List?)?.length ?? 0,
      },
    );
  }

  static void logResponse({
    required String provider,
    required String model,
    required String responsePreview,
    int? statusCode,
  }) {
    info(
      'AI response received',
      data: {
        'provider': provider,
        'model': model,
        'statusCode': statusCode,
        'responseLength': responsePreview.length,
      },
    );
  }

  static Map<String, Object?>? _redactMap(Map<String, Object?>? data) {
    if (data == null || data.isEmpty) return data;
    final redacted = <String, Object?>{};
    data.forEach((key, value) {
      if (_sensitiveKeys.contains(key.toLowerCase())) {
        redacted[key] = '[REDACTED]';
      } else if (value is Map) {
        redacted[key] = _redactMap(
          value.map((k, v) => MapEntry(k.toString(), v)),
        );
      } else {
        redacted[key] = value;
      }
    });
    return redacted;
  }

  static String _format(String message, Map<String, Object?>? data) {
    if (data == null || data.isEmpty) return message;
    return '$message | ${jsonEncode(data)}';
  }
}
