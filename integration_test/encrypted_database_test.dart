// Runs on a phone or emulator:
//   flutter test integration_test/encrypted_database_test.dart
// It uses its own database file, but shares the app's stored key.
import 'dart:convert';
import 'dart:io';

import 'package:diacare/database/local_database_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('an existing database is encrypted without losing records', () async {
    final folder = await getApplicationDocumentsDirectory();
    final plainPath = join(folder.path, "patient's test.db");
    final encryptedPath = join(folder.path, "patient's test_encrypted.db");
    await deleteDatabase(plainPath);
    await deleteDatabase(encryptedPath);

    final old = await openDatabase(
      plainPath,
      version: 9,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE profiles (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'cloud_id INTEGER, username TEXT NOT NULL UNIQUE, nickname TEXT, '
            'password TEXT NOT NULL, function TEXT, address TEXT, dob TEXT, created_at TEXT)');
        await db.insert('profiles', {'username': 'visible-name', 'password': 'x'});
      },
    );
    await old.close();
    expect(latin1.decode(await File(plainPath).readAsBytes()), contains('visible-name'));

    await LocalDatabaseService.setCustomPathForTesting(plainPath);
    addTearDown(() async {
      await LocalDatabaseService.setCustomPathForTesting(null);
      await deleteDatabase(encryptedPath);
    });
    final service = LocalDatabaseService.instance;

    // Screens open the database at the same moment
    final opened = await Future.wait([for (var i = 0; i < 4; i++) service.database]);
    expect(opened.toSet(), hasLength(1));
    expect(await opened.first.getVersion(), 11);
    expect((await opened.first.query('profiles')).single['username'], 'visible-name');
    expect(await opened.first.query('bloodpressure'), isEmpty);

    await service.close();
    expect(File(plainPath).existsSync(), isFalse);
    final bytes = latin1.decode(await File(encryptedPath).readAsBytes());
    expect(bytes, isNot(contains('visible-name')));
    expect(bytes, isNot(startsWith('SQLite format 3')));
    await expectLater(
      openDatabase(encryptedPath, password: 'wrong', singleInstance: false),
      throwsA(isA<DatabaseException>()),
    );

    final reopened = await service.database;
    expect((await reopened.query('profiles')).single['username'], 'visible-name');
  });
}
