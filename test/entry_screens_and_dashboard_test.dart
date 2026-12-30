import 'package:diacare/database/blood_pressure_dao.dart';
import 'package:diacare/database/blood_sugar_dao.dart';
import 'package:diacare/database/local_database_service.dart';
import 'package:diacare/database/user_dao.dart';
import 'package:diacare/models/local_blood_pressure.dart';
import 'package:diacare/models/local_blood_sugar.dart';
import 'package:diacare/models/local_user.dart';
import 'package:diacare/database/sync_service.dart';
import 'package:diacare/provider/auth_provider.dart';
import 'package:diacare/provider/sync_provider.dart';
import 'package:diacare/services/token_storage.dart';
import 'package:diacare/uis/ai_recommendations.dart';
import 'package:diacare/uis/dashboard.dart';
import 'package:diacare/uis/data_entry.dart';
import 'package:diacare/widgets/date_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(super.ref, LocalUser initialUser) {
    state = initialUser;
  }
}

Future<LocalUser> _seedTestUser() async {
  final userDao = UserDao();
  final user = LocalUser(
    username: 'widget_patient@example.com',
    password: 'hashed_password',
    nickname: 'Test Patient',
  );
  final id = await userDao.insertUser(user);
  return user.copyWith(id: id);
}

Widget _wrapWithAuth(LocalUser user, Widget child) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => _TestAuthNotifier(ref, user)),
      syncProvider.overrideWith(
        (ref) => SyncNotifier(ref, SyncService(), enableBackgroundSync: false),
      ),
    ],
    child: MaterialApp(home: child),
  );
}

/// Waits for database-backed content instead of guessing how long loading takes.
Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets reloads still in progress finish before the test closes the database. Each query
/// here queues behind the screen's own, so this follows its progress, not the clock.
Future<void> _finishPendingLoads(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(() => UserDao().getAllUsers());
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    // Run SQLite in-process (no isolate hop) so Flutter testWidgets FakeAsync never deadlocks.
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    TokenStorage.instance.enableMemoryFallbackForTesting();
    await LocalDatabaseService.setCustomPathForTesting(inMemoryDatabasePath);
  });

  tearDown(() async {
    await LocalDatabaseService.instance.close();
  });

  testWidgets(
      'BloodPressureEntry rejects diastolic >= systolic and saves valid reading',
      (WidgetTester tester) async {
    final user = await tester.runAsync(_seedTestUser);
    await tester.pumpWidget(_wrapWithAuth(user!, const BloodPressureEntry()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final fields = find.byType(TextFormField);
    // Enter invalid BP (diastolic 130 > systolic 110)
    await tester.enterText(fields.at(0), '110');
    await tester.enterText(fields.at(1), '130');
    await tester.tap(find.text('Save Reading'));
    await tester.pump();

    expect(
      find.textContaining('Diastolic blood pressure must be lower'),
      findsOneWidget,
    );
    final emptyCheck = await tester.runAsync(
      () => BloodPressureDao().getAllBloodPressureForUser(user.id!),
    );
    expect(emptyCheck, isEmpty);

    // Enter valid BP with pulse
    await tester.enterText(fields.at(0), '122');
    await tester.enterText(fields.at(1), '78');
    await tester.enterText(fields.at(2), '74');
    await tester.tap(find.text('Save Reading'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    final saved = await tester.runAsync(
      () => BloodPressureDao().getAllBloodPressureForUser(user.id!),
    );
    expect(saved!.length, 1);
    expect(saved.first.systolic, 122);
    expect(saved.first.diastolic, 78);
    expect(saved.first.pulse, 74);
    expect(
      RegExp(r'^\d{2}:\d{2}:\d{2}$').hasMatch(saved.first.timeTakenOn ?? ''),
      isTrue,
    );
  });

  testWidgets(
      'BodyMeasurementEntry rejects zero inputs without crashing and shows live BMI',
      (WidgetTester tester) async {
    final user = await tester.runAsync(_seedTestUser);
    await tester.pumpWidget(_wrapWithAuth(user!, const BodyMeasurementEntry()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '0');
    await tester.enterText(fields.at(1), '0');
    await tester.tap(find.text('Save Measurement'));
    await tester.pump();

    expect(find.textContaining('Height (cm) must be between'), findsOneWidget);

    await tester.enterText(fields.at(0), '170');
    await tester.enterText(fields.at(1), '65');
    await tester.pump();

    expect(find.textContaining('22.5 kg/m² (Normal)'), findsOneWidget);
  });

  testWidgets(
      'Dashboard shows real pulse and Clinical Safety Alert on severe hypoglycemia',
      (WidgetTester tester) async {
    final user = await tester.runAsync(() async {
      final u = await _seedTestUser();
      final todayIso = Datepicker.todayIso();
      await BloodPressureDao().insertBloodPressure(
        LocalBloodPressure(
          userid: u.id!,
          systolic: 120,
          diastolic: 78,
          pulse: 74,
          dateTakenOn: todayIso,
          timeTakenOn: '08:00:00',
        ),
      );
      await BloodSugarDao().insertBloodSugar(
        LocalBloodSugar(
          userid: u.id!,
          typeMeasurement: 'Fasting',
          level: 49.0,
          unit: 'mg/dL',
          dateTakenOn: todayIso,
          timeTakenOn: '08:05:00',
        ),
      );
      return u;
    });

    await tester.pumpWidget(_wrapWithAuth(user!, const Dashboard(userData: {})));
    await _pumpUntilFound(tester, find.text('Clinical Safety Alert'));

    expect(find.text('DiaCare Dashboard'), findsOneWidget);
    expect(find.text('Clinical Safety Alert'), findsOneWidget);
    expect(find.text('74'), findsOneWidget);
    await _finishPendingLoads(tester);
  });

  testWidgets(
      'AIRecommendationsScreen keeps date selector visible when period has no data',
      (WidgetTester tester) async {
    final user = await tester.runAsync(_seedTestUser);
    await tester.pumpWidget(_wrapWithAuth(user!, const AIRecommendationsScreen()));
    await _pumpUntilFound(tester, find.text('No Core Vitals in Selected Period'));

    expect(find.text('Analysis Period'), findsOneWidget);
    expect(find.text('30D'), findsOneWidget);
    expect(find.text('90D'), findsOneWidget);
    expect(find.text('No Core Vitals in Selected Period'), findsOneWidget);
    await _finishPendingLoads(tester);
  });
}
