import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;
import 'package:uuid/uuid.dart';

import 'database_encryption.dart';

class LocalDatabaseService {
  static final LocalDatabaseService instance =
      LocalDatabaseService._privateConstructor();
  static Database? _database;
  static Future<Database>? _opening;
  static String? _customDbPathForTesting;
  static const Uuid _uuid = Uuid();

  LocalDatabaseService._privateConstructor();

  static const int _schemaVersion = 11;

  @visibleForTesting
  static Future<void> setCustomPathForTesting(String? dbPath) async {
    await instance.close();
    _customDbPathForTesting = dbPath;
  }

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    // Screens load in parallel: open (and encrypt) the file only once
    final opening = _opening ??= _initDatabase();
    try {
      return _database = await opening;
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
  }

  Future<Database> _initDatabase() async {
    // Computers (development and tests) use plain SQLite; phones use an encrypted file
    final isDesktop = !kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    if (isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    late final String dbPath;
    if (_customDbPathForTesting != null) {
      dbPath = _customDbPathForTesting!;
    } else {
      final Directory documentsDirectory =
          await getApplicationDocumentsDirectory();
      dbPath = join(documentsDirectory.path, 'health_app.db');
    }

    if (!isDesktop && dbPath != inMemoryDatabasePath) {
      final encryptedPath = '${withoutExtension(dbPath)}_encrypted.db';
      final password = await DatabaseEncryption.prepare(
        plainPath: dbPath,
        encryptedPath: encryptedPath,
      );
      return await sqlcipher.openDatabase(
        encryptedPath,
        password: password,
        version: _schemaVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onOpen: _onOpen,
      );
    }

    return await openDatabase(
      dbPath,
      version: _schemaVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onOpen(Database db) async {
    await _ensureAllColumnsAndIndexes(db);
  }

  Future<void> _createAllTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        user_uuid TEXT,
        username TEXT NOT NULL UNIQUE,
        nickname TEXT,
        password TEXT NOT NULL,
        function TEXT,
        address TEXT,
        dob TEXT,
        sex TEXT,
        first_diagnosis_date TEXT,
        smoking_status TEXT,
        alcohol_consumption TEXT,
        created_at TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bloodpressure (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        systolic INTEGER NOT NULL,
        diastolic INTEGER NOT NULL,
        pulse INTEGER,
        note TEXT,
        date_taken_on TEXT,
        time_taken_on TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bloodsugar (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        type_measurement TEXT,
        meal_relation TEXT,
        level REAL NOT NULL,
        date_taken_on TEXT,
        time_taken_on TEXT,
        note TEXT,
        unit TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS food_intake (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        food_description TEXT NOT NULL,
        quantity INTEGER,
        calories INTEGER,
        portion_size TEXT,
        meal_type TEXT,
        intake_date TEXT NOT NULL,
        intake_time TEXT,
        note TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS physical_activity (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        exercise_type TEXT NOT NULL,
        intensity_level TEXT,
        duration_minutes INTEGER NOT NULL,
        exercise_time TEXT NOT NULL,
        calories_burned INTEGER,
        exercise_date TEXT NOT NULL,
        note TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS medication_prescriptions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        medication_name TEXT NOT NULL,
        medication_type TEXT NOT NULL,
        dosage TEXT NOT NULL,
        frequency INTEGER NOT NULL,
        note TEXT,
        active INTEGER DEFAULT 1,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS medication_intake (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        medication_id INTEGER NOT NULL,
        dosage_taken TEXT NOT NULL,
        session TEXT NOT NULL,
        intake_date TEXT NOT NULL,
        intake_time TEXT NOT NULL,
        note TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE,
        FOREIGN KEY (medication_id) REFERENCES medication_prescriptions (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS body_measurements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        height_cm REAL NOT NULL,
        weight_kg REAL NOT NULL,
        bmi REAL NOT NULL,
        measurement_date TEXT NOT NULL,
        measurement_time TEXT NOT NULL,
        note TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS symptoms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cloud_id INTEGER,
        record_uuid TEXT,
        userid INTEGER NOT NULL,
        symptom_name TEXT NOT NULL,
        severity INTEGER,
        note TEXT,
        recorded_date TEXT,
        recorded_time TEXT,
        updated_at TEXT,
        sync_status INTEGER DEFAULT 0,
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');

    // Analyses made in the cloud, kept for offline use
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cloud_analysis (
        userid INTEGER NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        data_version TEXT NOT NULL,
        result_json TEXT NOT NULL,
        analyzed_at TEXT NOT NULL,
        PRIMARY KEY (userid, start_date, end_date),
        FOREIGN KEY (userid) REFERENCES profiles (id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createAllTables(db);
    await _ensureAllColumnsAndIndexes(db);
  }

  /// Strictly non-destructive upgrades: preserves all existing patient health
  /// history across every version increment (never drops tables).
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await _createAllTables(db);
    await _ensureAllColumnsAndIndexes(db);
  }

  Future<void> _ensureColumn(
    Database db,
    String table,
    String column,
    String typeDef,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final cols = info.map((c) => c['name'] as String).toSet();
    if (!cols.contains(column)) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $typeDef');
    }
  }

  Future<void> _backfillUuids(
    Database db,
    String table,
    String uuidColumn,
  ) async {
    final rows = await db.query(
      table,
      columns: ['id'],
      where: '$uuidColumn IS NULL OR $uuidColumn = ?',
      whereArgs: [''],
    );
    if (rows.isEmpty) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final batch = db.batch();
    for (final row in rows) {
      batch.update(
        table,
        {uuidColumn: _uuid.v4(), 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> _ensureAllColumnsAndIndexes(Database db) async {
    // Profiles columns
    await _ensureColumn(db, 'profiles', 'user_uuid', 'TEXT');
    await _ensureColumn(db, 'profiles', 'first_diagnosis_date', 'TEXT');
    await _ensureColumn(db, 'profiles', 'smoking_status', 'TEXT');
    await _ensureColumn(db, 'profiles', 'alcohol_consumption', 'TEXT');
    await _ensureColumn(db, 'profiles', 'sex', 'TEXT');
    await _ensureColumn(db, 'profiles', 'updated_at', 'TEXT');
    await _ensureColumn(db, 'profiles', 'sync_status', 'INTEGER DEFAULT 0');

    // Food intake portion_size
    await _ensureColumn(db, 'food_intake', 'portion_size', 'TEXT');

    const healthTables = <String, String>{
      'bloodpressure': 'date_taken_on',
      'bloodsugar': 'date_taken_on',
      'food_intake': 'intake_date',
      'physical_activity': 'exercise_date',
      'medication_prescriptions': 'id',
      'medication_intake': 'intake_date',
      'body_measurements': 'measurement_date',
      'symptoms': 'recorded_date',
    };

    for (final entry in healthTables.entries) {
      final table = entry.key;
      final dateCol = entry.value;
      await _ensureColumn(db, table, 'cloud_id', 'INTEGER');
      await _ensureColumn(db, table, 'record_uuid', 'TEXT');
      await _ensureColumn(db, table, 'updated_at', 'TEXT');
      await _ensureColumn(db, table, 'sync_status', 'INTEGER DEFAULT 0');
      await _backfillUuids(db, table, 'record_uuid');

      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_record_uuid ON $table(record_uuid)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_${table}_user_sync ON $table(userid, sync_status)',
      );
      if (dateCol != 'id') {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_${table}_user_date ON $table(userid, $dateCol)',
        );
      }
    }

    await _backfillUuids(db, 'profiles', 'user_uuid');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_user_uuid ON profiles(user_uuid)',
    );
  }

  /// Permanently removes a user's profile and all of their records from this phone.
  Future<void> deleteUserData(int userId) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in const [
        'cloud_analysis',
        'medication_intake',
        'medication_prescriptions',
        'bloodpressure',
        'bloodsugar',
        'food_intake',
        'physical_activity',
        'body_measurements',
        'symptoms',
      ]) {
        await txn.delete(table, where: 'userid = ?', whereArgs: [userId]);
      }
      await txn.delete('profiles', where: 'id = ?', whereArgs: [userId]);
    });
  }

  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
    }
    _database = null;
  }
}
