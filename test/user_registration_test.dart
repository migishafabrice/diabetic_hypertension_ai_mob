import 'package:diacare/database/local_database_service.dart';
import 'package:diacare/database/user_dao.dart';
import 'package:diacare/models/local_user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await LocalDatabaseService.setCustomPathForTesting(inMemoryDatabasePath);
  });

  tearDown(() async {
    await LocalDatabaseService.instance.close();
  });

  test('insert user with lifestyle and UUID fields into profiles table', () async {
    final dao = UserDao();
    final user = LocalUser(
      username: 'test@example.com',
      password: 'hashed_password_placeholder',
      nickname: 'Test User',
      smokingStatus: 'Never Smoked',
      alcoholConsumption: 'Occasionally',
      sex: 'Female',
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );

    final id = await dao.insertUser(user);
    expect(id, greaterThan(0));

    final restored = await dao.getUserByUsername('TEST@example.com');
    expect(restored, isNotNull);
    expect(restored!.smokingStatus, 'Never Smoked');
    expect(restored.alcoholConsumption, 'Occasionally');
    expect(restored.sex, 'Female');
    expect(restored.userUuid, user.userUuid);
    expect(restored.isSynced, 0);
  });
}
