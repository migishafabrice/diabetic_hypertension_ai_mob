import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

/// Keeps the health records on the phone encrypted. The key is random, stays in
/// the phone's secure storage and never leaves it.
class DatabaseEncryption {
  DatabaseEncryption._();

  static const _keyName = 'diacare_database_key';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// Returns the SQLCipher password for the database at [encryptedPath], moving
  /// an unencrypted database at [plainPath] there first if an older version of
  /// the app left one.
  ///
  /// Secure storage errors are thrown on purpose. Carrying on with a new key
  /// would make the existing records unreadable.
  static Future<String> prepare({
    required String plainPath,
    required String encryptedPath,
  }) async {
    var password = await _storage.read(key: _keyName);
    if (password == null) {
      final encrypted = File(encryptedPath);
      if (await encrypted.exists()) {
        // The key is gone, so the file cannot be opened. Signing in restores synced records.
        debugPrint('Database key missing: starting a new local database');
        await encrypted.rename('$encryptedPath.unreadable');
      }
      password = _newPassword();
      await _storage.write(key: _keyName, value: password);
      if (await _storage.read(key: _keyName) != password) {
        throw StateError('The phone could not store the database key.');
      }
    }

    if (await File(plainPath).exists()) {
      if (!await File(encryptedPath).exists()) {
        await _encryptExisting(plainPath, encryptedPath, password);
      }
      await deleteDatabase(plainPath);
    }
    return password;
  }

  /// A raw 256-bit key in SQLCipher's notation.
  static String _newPassword() {
    final random = Random.secure();
    final hex = [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    return "x'$hex'";
  }

  static Future<void> _encryptExisting(
    String plainPath,
    String encryptedPath,
    String password,
  ) async {
    // Copy to a temporary name, so an interrupted copy is never taken for the real one
    final partialPath = '$encryptedPath.partial';
    await deleteDatabase(partialPath);

    final plain = await openDatabase(plainPath, singleInstance: false);
    try {
      final version = await plain.getVersion();
      final escapedPath = partialPath.replaceAll("'", "''");
      await plain.execute('ATTACH DATABASE \'$escapedPath\' AS encrypted KEY "$password"');
      await plain.rawQuery("SELECT sqlcipher_export('encrypted')");
      await plain.execute('PRAGMA encrypted.user_version = $version');
      await plain.execute('DETACH DATABASE encrypted');
    } finally {
      await plain.close();
    }
    await File(partialPath).rename(encryptedPath);
  }
}
