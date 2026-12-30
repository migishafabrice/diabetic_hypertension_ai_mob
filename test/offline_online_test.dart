import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:diacare/database/local_database_service.dart';
import 'package:diacare/database/sync_service.dart';
import 'package:diacare/database/user_dao.dart';
import 'package:diacare/models/ai_analysis_models.dart';
import 'package:diacare/models/local_blood_pressure.dart';
import 'package:diacare/models/local_user.dart';
import 'package:diacare/provider/ai_provider.dart';
import 'package:diacare/provider/auth_provider.dart';
import 'package:diacare/provider/blood_pressure_provider.dart';
import 'package:diacare/provider/sync_provider.dart';
import 'package:diacare/services/api_service.dart';
import 'package:diacare/services/token_storage.dart';
import 'package:diacare/widgets/date_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _email = 'patient@example.com';
const _password = 'StrongPass123!';

/// A small stand-in for the DiaCare server that can be switched off.
class _Server {
  bool up = false;
  bool knowsAccount = true;
  int cloudId = 42;
  int analyses = 0;
  final List<String> tokensUsed = [];
  final Map<String, Map<String, dynamic>> bloodPressure = {};
  Future<void> Function()? duringSync;

  Future<http.Response> handle(http.Request req) async {
    if (!up) throw const SocketException('unreachable');
    http.Response json(int status, Object body) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
    switch (req.url.path) {
      case '/':
        return json(200, {'status': 'healthy'});
      case '/api/v1/auth/login':
        return knowsAccount
            ? json(200, {
                'access_token': 'token-$cloudId',
                'refresh_token': 'refresh-$cloudId',
                'user_id': cloudId,
              })
            : json(401, {'detail': 'Incorrect username or password'});
      case '/api/v1/auth/register':
        knowsAccount = true;
        return json(201, {'id': cloudId, 'user_uuid': 'cloud-uuid'});
      case '/api/v1/sync':
        tokensUsed.add(req.headers['Authorization'] ?? '');
        final now = DateTime.now().toUtc().toIso8601String();
        final sent = ((jsonDecode(req.body) as Map)['blood_pressure'] as List)
            .cast<Map<String, dynamic>>();
        for (final r in sent) {
          bloodPressure[r['record_uuid'] as String] = {...r, 'id': 1, 'updated_at': now};
        }
        await duringSync?.call();
        return json(200, {
          'success': true,
          'server_timestamp': now,
          'synced_ids': {
            'blood_pressure': [for (final r in sent) r['local_id']],
          },
          'server_data': {
            'blood_pressure': [for (final r in sent) bloodPressure[r['record_uuid']]],
          },
        });
      case '/api/v1/ai/recommendations':
        analyses++;
        return json(200, {
          'provider': 'gemini',
          'controlScore': 80,
          'riskClassification': 'Low',
          'summary': 'From the cloud',
        });
      default:
        return json(200, {'nickname': 'Pat'});
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late _Server server;

  Future<void> until(FutureOr<bool> Function() condition, String what) async {
    for (var i = 0; i < 250; i++) {
      if (await condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('Timed out waiting for: $what (${container.read(syncProvider).connection})');
  }

  SyncState sync() => container.read(syncProvider);

  Future<int> addAccount({int? cloudId}) => UserDao().insertUser(
        LocalUser(
          username: _email,
          password: BCrypt.hashpw(_password, BCrypt.gensalt(logRounds: 4)),
          cloudId: cloudId,
        ),
      );

  Future<void> signIn() async {
    final result =
        await container.read(authProvider.notifier).authenticateUser(_email, _password);
    expect(result['success'], isTrue);
  }

  Future<void> addReading({int systolic = 120}) {
    final user = container.read(authProvider)!;
    return container.read(bloodPressureProvider.notifier).addBloodPressureEntry(
          LocalBloodPressure(
            userid: user.id!,
            systolic: systolic,
            diastolic: 80,
            dateTakenOn: Datepicker.todayIso(),
            timeTakenOn: '08:00:00',
          ),
        );
  }

  Future<AiAnalysisResult> analysis() async {
    await container.read(aiRecommendationsProvider.notifier).loadRecommendations();
    return container.read(aiRecommendationsProvider).value!;
  }

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => server.up ? ['wifi'] : ['none'],
    );
    messenger.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    server = _Server();
    ApiService().configureForTesting(client: MockClient(server.handle), baseUrl: 'http://test');
    TokenStorage.instance.enableMemoryFallbackForTesting();
    await LocalDatabaseService.setCustomPathForTesting(inMemoryDatabasePath);
    container = ProviderContainer(
      overrides: [
        syncProvider.overrideWith(
          (ref) => SyncNotifier(
            ref,
            SyncService(),
            saveDelay: const Duration(milliseconds: 40),
            checkInterval: const Duration(milliseconds: 60),
          ),
        ),
      ],
    );
    // As in main.dart
    container.listen<LocalUser?>(
      authProvider,
      (_, user) => container.read(syncProvider.notifier).setCurrentUser(user?.id),
    );
    container.read(syncProvider);
  });

  tearDown(() async {
    container.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await LocalDatabaseService.instance.close();
  });

  test('records saved offline upload by themselves, and the cloud analysis is kept', () async {
    await addAccount(cloudId: 42);
    await until(() => sync().isOffline, 'offline');
    expect(sync().connection, ConnectionStatus.noInternet);
    await signIn();
    await addReading();
    await until(() => sync().pendingCount == 1, 'one waiting record');
    expect(server.bloodPressure, isEmpty);
    expect((await analysis()).source, AnalysisSource.phone);

    server.up = true;
    await until(() => sync().isOnline && sync().pendingCount == 0, 'upload');
    expect(server.bloodPressure, hasLength(1));
    await until(() => server.analyses == 1, 'cloud analysis');
    final userId = container.read(authProvider)!.id!;
    await until(
      () => container.read(aiAnalysisRepositoryProvider).hasCurrentAnalysis(userId),
      'stored analysis',
    );

    server.up = false;
    await until(() => sync().isOffline, 'offline again');
    final stored = await analysis();
    expect(stored.source, AnalysisSource.storedCloud);
    expect(stored.summary, 'From the cloud');

    // A stored analysis must not hide a dangerous new reading
    await addReading(systolic: 200);
    final local = await analysis();
    expect(local.source, AnalysisSource.phone);
    expect(local.redFlags, isNotEmpty);
  });

  test('a record saved online uploads without pressing anything', () async {
    server.up = true;
    await addAccount(cloudId: 42);
    await signIn();
    await until(() => sync().isOnline && sync().lastSyncTime != null, 'first sync');
    await addReading();
    await until(() => server.bloodPressure.length == 1 && sync().pendingCount == 0, 'upload');
  });

  test('an account made offline is created in the cloud when internet returns', () async {
    server.knowsAccount = false;
    await until(() => sync().isOffline, 'offline');
    final result = await container
        .read(authProvider.notifier)
        .registerUser(username: _email, password: _password, nickname: 'Pat');
    expect(result['offline'], isTrue);
    await addReading();

    server.up = true;
    await until(() => server.bloodPressure.length == 1, 'upload');
    expect((await UserDao().getUserByUsername(_email))!.cloudId, 42);
  });

  test('an edit made while a sync is running is uploaded too', () async {
    server.up = true;
    await addAccount(cloudId: 42);
    await signIn();
    await until(() => sync().isOnline && sync().lastSyncTime != null, 'first sync');

    server.duringSync = () async {
      server.duringSync = null;
      final saved = container.read(bloodPressureProvider).single;
      await container
          .read(bloodPressureProvider.notifier)
          .updateBloodPressureEntry(saved.copyWith(systolic: 135));
    };
    await addReading();
    await until(
      () => server.bloodPressure.values.any((r) => r['systolic'] == 135),
      'the edit in the cloud',
    );
    await until(() => sync().pendingCount == 0, 'nothing waiting');
    expect(container.read(bloodPressureProvider).single.systolic, 135);
  });

  test("an offline sign-in never uploads to the previous person's account", () async {
    await TokenStorage.instance.saveSession(
      accessToken: 'token-7',
      refreshToken: 'refresh-7',
      cloudUserId: 7,
    );
    await addAccount(cloudId: 42);
    await until(() => sync().isOffline, 'offline');
    await signIn();
    await addReading();
    server.up = true;
    await until(() => server.bloodPressure.length == 1, 'upload');
    expect(server.tokensUsed.toSet(), {'Bearer token-42'});
  });

  test('signing out offline keeps the records but stops the uploads', () async {
    await addAccount(cloudId: 42);
    await until(() => sync().isOffline, 'offline');
    await signIn();
    await addReading();
    await container.read(authProvider.notifier).logout();
    server.up = true;
    await until(() => sync().isOnline, 'online');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(server.bloodPressure, isEmpty);
    await signIn();
    await until(() => server.bloodPressure.length == 1, 'upload after signing in');
  });
}
