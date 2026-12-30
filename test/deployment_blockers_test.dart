import 'dart:convert';
import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:diacare/database/blood_pressure_dao.dart';
import 'package:diacare/database/local_database_service.dart';
import 'package:diacare/database/sync_service.dart';
import 'package:diacare/database/user_dao.dart';
import 'package:diacare/models/local_blood_pressure.dart';
import 'package:diacare/models/local_user.dart';
import 'package:diacare/provider/auth_provider.dart';
import 'package:diacare/provider/sync_provider.dart';
import 'package:diacare/services/api_service.dart';
import 'package:diacare/services/clinical_scoring_service.dart';
import 'package:diacare/services/token_storage.dart';
import 'package:diacare/uis/entries/entry_common.dart';
import 'package:diacare/widgets/date_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _email = 'patient@example.com';
const _password = 'StrongPass123!';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;

  void serve(Future<http.Response> Function(http.Request) handler) =>
      ApiService().configureForTesting(client: MockClient(handler), baseUrl: 'http://test');

  AuthNotifier auth() => container.read(authProvider.notifier);

  Future<int> seedOfflineUser() => UserDao().insertUser(
        LocalUser(
          username: _email,
          password: BCrypt.hashpw(_password, BCrypt.gensalt(logRounds: 4)),
          nickname: 'Pat',
          sex: 'Female',
        ),
      );

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    TokenStorage.instance.enableMemoryFallbackForTesting();
    await LocalDatabaseService.setCustomPathForTesting(inMemoryDatabasePath);
    container = ProviderContainer(
      overrides: [
        syncProvider.overrideWith(
          (ref) => SyncNotifier(ref, SyncService(), enableBackgroundSync: false),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await LocalDatabaseService.instance.close();
  });

  test('sign-in registers an account that was created offline', () async {
    await seedOfflineUser();
    Map<String, dynamic>? registered;
    serve((req) async {
      if (req.url.path.endsWith('/register')) {
        registered = jsonDecode(req.body) as Map<String, dynamic>;
        return _json(201, {'id': 42, 'user_uuid': 'cloud-uuid'});
      }
      return registered == null
          ? _json(401, {'detail': 'Incorrect username or password'})
          : _json(200, {'access_token': 'token', 'refresh_token': 'refresh', 'user_id': 42});
    });

    final result = await auth().authenticateUser(_email, _password);

    expect(result['success'], isTrue);
    expect(result['offline'], isNull);
    expect(registered, containsPair('sex', 'Female'));
    expect((await UserDao().getUserByUsername(_email))!.cloudId, 42);
    expect(await TokenStorage.instance.getAccessToken(), 'token');
  });

  test('a wrong password never registers the offline account', () async {
    await seedOfflineUser();
    final paths = <String>[];
    serve((req) async {
      paths.add(req.url.path);
      return _json(401, {'detail': 'Incorrect username or password'});
    });

    expect((await auth().authenticateUser(_email, 'wrong-password'))['success'], isFalse);
    expect(paths.where((p) => p.endsWith('/register')), isEmpty);
  });

  test('the user is told when the offline account cannot be linked', () async {
    await seedOfflineUser();
    serve((req) async => req.url.path.endsWith('/register')
        ? _json(400, {'detail': 'Username already registered'})
        : _json(401, {'detail': 'Incorrect username or password'}));

    final result = await auth().authenticateUser(_email, _password);
    expect(result['success'], isTrue);
    expect(result['warning'], contains('this phone only'));
  });

  test('registration refused by the server shows the reason and creates no local account', () async {
    serve((_) async => _json(429, {'detail': 'Too many requests. Please try again later.'}));

    final result =
        await auth().registerUser(username: _email, password: _password, nickname: 'Pat');
    expect(result['success'], isFalse);
    expect(result['error'], contains('Too many requests'));
    expect(await UserDao().getUserByUsername(_email), isNull);
  });

  test('registration without a connection still works and says it is offline', () async {
    serve((_) async => throw const SocketException('unreachable'));

    final result =
        await auth().registerUser(username: _email, password: _password, nickname: 'Pat');
    expect(result['success'], isTrue);
    expect(result['offline'], isTrue);
    expect((await UserDao().getUserByUsername(_email))!.cloudId, isNull);
  });

  test('a manual sync reports records the server rejected', () async {
    final userId = await seedOfflineUser();
    await TokenStorage.instance.saveSession(accessToken: 'token');
    serve((_) async => _json(200, {
          'success': true,
          'rejected': {
            'blood_pressure': [
              {'local_id': 1, 'record_uuid': null},
            ],
          },
        }));

    await container.read(syncProvider.notifier).manualSync(userId);
    final state = container.read(syncProvider);
    expect(state.status, SyncStatus.error);
    expect(state.errorMessage, contains('1 record was not accepted'));
  });

  test('a severe low blood pressure is not hidden by a milder later reading', () async {
    final userId = await seedOfflineUser();
    for (final (sys, dia, time) in [
      (70, 40, '08:00:00'),
      (88, 58, '12:00:00'),
      (120, 78, '18:00:00'),
    ]) {
      await BloodPressureDao().insertBloodPressure(
        LocalBloodPressure(
          userid: userId,
          systolic: sys,
          diastolic: dia,
          dateTakenOn: Datepicker.todayIso(),
          timeTakenOn: time,
        ),
      );
    }

    final user = await UserDao().getUserById(userId);
    final summary = await ClinicalScoringService.buildLocalSummary(user!);
    expect(summary.redFlags, contains(allOf(contains('Severe hypotension'), contains('70/40'))));
  });

  test('entry limits match what the server can store', () {
    expect(EntryValidators.weightKg('150', height: '100'), contains('Check height and weight'));
    expect(EntryValidators.weightKg('70', height: '170'), isNull);
    expect(EntryValidators.requiredText('x' * 101, 'dosage'), contains('at most 100'));
    expect(EntryValidators.requiredText('500 mg', 'dosage'), isNull);
  });
}
