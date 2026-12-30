import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:diacare/auth/login.dart';
import 'package:diacare/database/blood_pressure_dao.dart';
import 'package:diacare/database/local_database_service.dart';
import 'package:diacare/database/sync_service.dart';
import 'package:diacare/database/user_dao.dart';
import 'package:diacare/models/local_blood_pressure.dart';
import 'package:diacare/models/local_user.dart';
import 'package:diacare/provider/auth_provider.dart';
import 'package:diacare/provider/sync_provider.dart';
import 'package:diacare/services/api_service.dart';
import 'package:diacare/services/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _email = 'patient@example.com';
const _password = 'StrongPass123!';
const _newPassword = 'EvenStronger456!';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, Object> _tokens(String name) => {
      'access_token': 'access-$name',
      'refresh_token': 'refresh-$name',
      'user_id': 42,
      'user_uuid': 'cloud-uuid',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;

  void serve(Future<http.Response> Function(http.Request) handler) =>
      ApiService().configureForTesting(client: MockClient(handler), baseUrl: 'http://test');

  AuthNotifier auth() => container.read(authProvider.notifier);

  Future<int> addUser(String email, {int? cloudId}) => UserDao().insertUser(
        LocalUser(
          username: email,
          password: BCrypt.hashpw(_password, BCrypt.gensalt(logRounds: 4)),
          cloudId: cloudId,
        ),
      );

  Future<void> addReading(int userId) => BloodPressureDao().insertBloodPressure(
        LocalBloodPressure(
          userid: userId,
          systolic: 120,
          diastolic: 80,
          dateTakenOn: '2026-12-01',
          timeTakenOn: '08:00',
        ),
      );

  Future<int> readings(int userId) async => (await (await LocalDatabaseService.instance.database)
          .query('bloodpressure', where: 'userid = ?', whereArgs: [userId]))
      .length;

  /// Signs in through a server that accepts [_password], then answers with [handler].
  Future<void> signIn([Future<http.Response> Function(http.Request)? handler]) async {
    serve((req) async => req.url.path.endsWith('/login')
        ? _json(200, _tokens('1'))
        : _json(200, {'nickname': 'Pat'}));
    expect((await auth().authenticateUser(_email, _password))['success'], isTrue);
    if (handler != null) serve(handler);
  }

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

  test('signing out ends the session on the server, and works offline too', () async {
    final sent = Completer<Object?>();
    await signIn((req) async {
      sent.complete((jsonDecode(req.body) as Map)['refresh_token']);
      expect(req.url.path, endsWith('/logout'));
      return _json(200, {'detail': 'Signed out'});
    });
    await auth().logout();
    expect(await sent.future, 'refresh-1');
    expect(await TokenStorage.instance.getAccessToken(), isNull);

    await signIn((_) async => throw const SocketException('unreachable'));
    await auth().logout();
    await pumpEventQueue();
    expect(container.read(authProvider), isNull);
  });

  test('requests that expire together refresh the session once', () async {
    var refreshes = 0;
    await signIn((req) async {
      if (req.url.path.endsWith('/refresh')) {
        refreshes++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return _json(200, _tokens('2'));
      }
      return req.headers['Authorization'] == 'Bearer access-2'
          ? _json(200, {'ok': true})
          : _json(401, {'detail': 'expired'});
    });
    await Future.wait([for (var i = 0; i < 4; i++) ApiService().getMyProfile()]);
    expect(refreshes, 1);
    expect(await TokenStorage.instance.getRefreshToken(), 'refresh-2');
  });

  test('a refresh that finishes after sign-out does not sign back in', () async {
    final refreshStarted = Completer<void>();
    final answerRefresh = Completer<void>();
    await signIn((req) async {
      if (req.url.path.endsWith('/refresh')) {
        refreshStarted.complete();
        await answerRefresh.future;
        return _json(200, _tokens('2'));
      }
      return _json(req.url.path.endsWith('/logout') ? 200 : 401, {'detail': ''});
    });
    final request = expectLater(
      ApiService().getMyProfile(),
      throwsA(isA<ApiUnauthorizedException>()),
    );
    await refreshStarted.future;
    await auth().logout();
    answerRefresh.complete();
    await request;
    expect(await TokenStorage.instance.getAccessToken(), isNull);
  });

  test('changing the password updates the server, the tokens and this phone', () async {
    await signIn((req) async {
      final body = jsonDecode(req.body) as Map;
      return body['current_password'] == _password
          ? _json(200, _tokens('2'))
          : _json(403, {'detail': 'Incorrect password'});
    });
    final wrong =
        await auth().changePassword(currentPassword: 'nope', newPassword: _newPassword);
    expect(wrong['error'], 'Incorrect password');

    final result =
        await auth().changePassword(currentPassword: _password, newPassword: _newPassword);
    expect(result['success'], isTrue);
    expect(await TokenStorage.instance.getRefreshToken(), 'refresh-2');

    serve((_) async => throw const SocketException('unreachable'));
    expect((await auth().authenticateUser(_email, _password))['success'], isFalse);
    expect((await auth().authenticateUser(_email, _newPassword))['success'], isTrue);
  });

  test('deleting the account removes only that user from the phone', () async {
    final keeper = await addUser('keeper@example.com');
    await addReading(keeper);
    await signIn((req) async {
      final password = (jsonDecode(req.body) as Map)['password'];
      return req.url.path.endsWith('/delete-account') && password != _password
          ? _json(403, {'detail': 'Incorrect password'})
          : _json(200, {'detail': 'ok'});
    });
    final userId = container.read(authProvider)!.id!;
    await addReading(userId);

    expect((await auth().deleteAccount('nope'))['error'], 'Incorrect password');
    expect(await readings(userId), 1);

    expect((await auth().deleteAccount(_password))['success'], isTrue);
    expect(container.read(authProvider), isNull);
    expect(await readings(userId), 0);
    expect(await UserDao().getUserByUsername(_email), isNull);
    expect(await readings(keeper), 1);
  });

  test('nothing is deleted from the phone when the server cannot be reached', () async {
    await signIn((_) async => throw const SocketException('unreachable'));
    final userId = container.read(authProvider)!.id!;
    await addReading(userId);

    final result = await auth().deleteAccount(_password);
    expect(result['error'], contains('Could not reach the server'));
    expect(await readings(userId), 1);
    expect(container.read(authProvider), isNotNull);
  });

  test('a phone-only account can be changed and deleted without a server', () async {
    final userId = await addUser(_email);
    serve((_) async => throw const SocketException('unreachable'));
    await auth().authenticateUser(_email, _password);

    expect(
      (await auth().changePassword(currentPassword: 'nope', newPassword: _newPassword))['success'],
      isFalse,
    );
    expect(
      (await auth().changePassword(
        currentPassword: _password,
        newPassword: _newPassword,
      ))['success'],
      isTrue,
    );
    expect((await auth().deleteAccount(_password))['success'], isFalse);
    expect((await auth().deleteAccount(_newPassword))['success'], isTrue);
    expect(await UserDao().getUserById(userId), isNull);
  });

  test('the user is warned when the server refuses the password this phone accepts', () async {
    await addUser(_email, cloudId: 42);
    serve((_) async => _json(401, {'detail': 'Incorrect username or password'}));
    final result = await auth().authenticateUser(_email, _password);
    expect(result['success'], isTrue);
    expect(result['warning'], contains('sign in with the new one'));
  });

  testWidgets('a forgotten password is reset with an emailed code', (tester) async {
    final requests = <String, Map<String, dynamic>>{};
    serve((req) async {
      requests[req.url.path.split('/').last] = jsonDecode(req.body) as Map<String, dynamic>;
      return req.url.path.endsWith('/request')
          ? _json(202, {'detail': 'If this email has an account, a reset code is on its way.'})
          : _json(200, {'detail': 'Your password has been changed. Please sign in.'});
    });
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: Login())));
    await tester.enterText(find.byType(TextFormField).first, 'Patient@Example.com');
    await tester.ensureVisible(find.text('Forgot Password?'));
    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send Code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Code'), '12345678');
    await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'short');
    await tester.tap(find.text('Set Password'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(requests.containsKey('confirm'), isFalse);

    await tester.enterText(find.widgetWithText(TextFormField, 'New password'), _newPassword);
    await tester.tap(find.text('Set Password'));
    await tester.pumpAndSettle();
    expect(requests['request'], {'username': _email});
    expect(requests['confirm'],
        {'username': _email, 'code': '12345678', 'new_password': _newPassword});
    expect(find.text('Your password has been changed. Please sign in.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
