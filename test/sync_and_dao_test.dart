import 'package:diacare/database/blood_sugar_dao.dart';
import 'package:diacare/database/food_intake_dao.dart';
import 'package:diacare/database/local_database_service.dart';
import 'package:diacare/database/sync_service.dart';
import 'package:diacare/database/user_dao.dart';
import 'package:diacare/models/local_blood_sugar.dart';
import 'package:diacare/models/local_food_intake.dart';
import 'package:diacare/models/local_user.dart';
import 'package:diacare/services/token_storage.dart';
import 'package:diacare/widgets/date_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    TokenStorage.instance.enableMemoryFallbackForTesting();
    await LocalDatabaseService.setCustomPathForTesting(inMemoryDatabasePath);
  });

  tearDown(() async {
    await LocalDatabaseService.instance.close();
  });

  test('DAOs isolate unsynced records strictly per user and reset syncStatus on edit', () async {
    final userDao = UserDao();
    final bsDao = BloodSugarDao();

    final u1 = await userDao.insertUser(
      LocalUser(username: 'alice@example.com', password: 'h1'),
    );
    final u2 = await userDao.insertUser(
      LocalUser(username: 'bob@example.com', password: 'h2'),
    );

    final idA = await bsDao.insertBloodSugar(
      LocalBloodSugar(
        userid: u1,
        level: 112.0,
        unit: 'mg/dL',
        typeMeasurement: 'Fasting',
        dateTakenOn: '2026-12-04',
        timeTakenOn: '07:30:00',
        syncStatus: 0,
      ),
    );
    await bsDao.insertBloodSugar(
      LocalBloodSugar(
        userid: u2,
        level: 210.0,
        unit: 'mg/dL',
        typeMeasurement: 'Fasting',
        dateTakenOn: '2026-12-04',
        timeTakenOn: '07:45:00',
        syncStatus: 0,
      ),
    );

    // Cross-user isolation check: User 1 sync must NEVER include User 2's rows!
    final u1Unsynced = await bsDao.getUnsyncedBloodSugar(u1);
    expect(u1Unsynced.length, 1);
    expect(u1Unsynced.first.userid, u1);
    expect(u1Unsynced.first.level, 112.0);

    // Mark synced -> unsynced list becomes empty
    await bsDao.markSynced(u1, [idA], [u1Unsynced.first.recordUuid]);
    expect(await bsDao.getUnsyncedBloodSugar(u1), isEmpty);

    // Edit record -> DAO automatically resets sync_status = 0 so edit is pushed!
    final loaded = (await bsDao.getAllBloodSugarForUser(u1)).first;
    expect(loaded.syncStatus, 1);
    await bsDao.updateBloodSugar(loaded.copyWith(level: 124.0));
    final dirtyAfterEdit = await bsDao.getUnsyncedBloodSugar(u1);
    expect(dirtyAfterEdit.length, 1);
    expect(dirtyAfterEdit.first.level, 124.0);
    expect(dirtyAfterEdit.first.syncStatus, 0);
  });

  test('SyncService UUID upsert is idempotent, preserves portion_size, and purges deletes', () async {
    final userDao = UserDao();
    final bsDao = BloodSugarDao();
    final foodDao = FoodIntakeDao();
    final syncService = SyncService();

    final u1 = await userDao.insertUser(
      LocalUser(username: 'syncuser@example.com', password: 'h'),
    );

    final localBs = LocalBloodSugar(
      userid: u1,
      level: 118.0,
      unit: 'mg/dL',
      typeMeasurement: 'Fasting',
      dateTakenOn: '2026-12-04',
      timeTakenOn: Datepicker.normalizeTimeIso('2:30 PM'),
    );
    expect(localBs.timeTakenOn, '14:30:00');
    final bsId = await bsDao.insertBloodSugar(localBs);

    final localFood = LocalFoodIntake(
      userid: u1,
      foodDescription: 'Oatmeal',
      mealType: 'Breakfast',
      portionSize: 'Moderate',
      intakeDate: '2026-12-04',
      intakeTime: '08:00:00',
    );
    final foodId = await foodDao.insertFoodIntake(localFood);

    final payload = await syncService.buildSyncPayload(u1);
    expect((payload['food_intake'] as List).first['portion_size'], 'Moderate');

    // Apply identical server response TWICE -> zero duplicates!
    final serverResp = {
      'success': true,
      'synced_ids': {
        'blood_sugar': [bsId],
        'food_intake': [foodId],
      },
      'synced_uuids': {
        'blood_sugar': [localBs.recordUuid],
        'food_intake': [localFood.recordUuid],
      },
      'deleted_ids': {},
      'server_data': {
        'blood_sugar': [
          {
            'id': 9001,
            'record_uuid': localBs.recordUuid,
            'level': 118.0,
            'unit': 'mg/dL',
            'type_measurement': 'Fasting',
            'date_taken_on': '2026-12-04',
            'time_taken_on': '14:30:00',
          }
        ],
        'food_intake': [
          {
            'id': 9002,
            'record_uuid': localFood.recordUuid,
            'food_description': 'Oatmeal',
            'meal_type': 'Breakfast',
            'portion_size': 'Moderate',
            'intake_date': '2026-12-04',
            'intake_time': '08:00:00',
          }
        ],
      },
    };

    await syncService.applyServerResponse(serverResp, u1);
    await syncService.applyServerResponse(serverResp, u1);

    final bsAfter = await bsDao.getAllBloodSugarForUser(u1);
    expect(bsAfter.length, 1);
    expect(bsAfter.first.cloudId, 9001);
    expect(bsAfter.first.syncStatus, 1);

    final foodAfter = await foodDao.getAllFoodForUser(u1);
    expect(foodAfter.length, 1);
    expect(foodAfter.first.portionSize, 'Moderate');

    // Delete locally -> tombstone purged once server confirms deletion (never resurrects)
    await bsDao.deleteBloodSugar(bsAfter.first.id!);
    expect(await bsDao.getAllBloodSugarForUser(u1), isEmpty);

    await syncService.applyServerResponse(
      {
        'success': true,
        'synced_ids': {},
        'deleted_ids': {
          'blood_sugar': [bsAfter.first.id!],
        },
        'server_data': {},
      },
      u1,
    );
    expect(await bsDao.getUnsyncedBloodSugar(u1), isEmpty);
  });
}
