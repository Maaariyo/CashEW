// The backup password on this phone: only the key made from it is kept, in
// the app's private preferences (not in the database, so not in backups or
// exports). Android's background backup reads the same key.

import 'package:budget/struct/backupCrypto.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:flutter/foundation.dart';

const String backupKeyPreference = "cw_backup_key";

BackupKey? get storedBackupKey =>
    backupKeyFromJson(sharedPreferences.getString(backupKeyPreference));

bool get backupEncryptionEnabled => storedBackupKey != null;

// Slow on purpose, so off the UI thread
Future<BackupKey> _derive(List<dynamic> args) => deriveBackupKey(
      args[0] as String,
      salt: args[1] as Uint8List?,
      iterations: args[2] as int,
    );

Future<BackupKey> deriveBackupKeyInBackground(String password,
        {Uint8List? salt, int iterations = defaultBackupIterations}) =>
    compute(_derive, [password, salt, iterations]);

Future setBackupPassword(String password) async {
  BackupKey key = await deriveBackupKeyInBackground(password);
  await sharedPreferences.setString(backupKeyPreference, backupKeyToJson(key));
}

Future clearBackupPassword() async {
  await sharedPreferences.remove(backupKeyPreference);
}

class BackupPasswordCancelled implements Exception {
  @override
  String toString() => "No password entered";
}

Future<Uint8List> _decrypt(List<dynamic> args) =>
    decryptBackup(args[0] as Uint8List, (_) async => args[1] as BackupKey);

// The file's contents: as is when it isn't encrypted, else decrypted with
// the key on this phone when it fits, or with a password asked for
// With keepPassword, a restore on a phone without a backup password (after
// reinstalling) keeps protecting new backups with the password just typed
Future<Uint8List> openBackupBytes(
  Uint8List bytes, {
  required Future<String?> Function() askPassword,
  bool keepPassword = false,
}) async {
  if (!isEncryptedBackup(bytes)) return bytes;
  bool hadKey = storedBackupKey != null;
  BackupKey key = await backupKeyForFile(bytes, askPassword: askPassword);
  Uint8List plain = await compute(_decrypt, [bytes, key]);
  if (keepPassword && !hadKey)
    await sharedPreferences.setString(
        backupKeyPreference, backupKeyToJson(key));
  return plain;
}

// Several files (attachments) share one password prompt
Future<BackupKey> backupKeyForFile(
  Uint8List bytes, {
  required Future<String?> Function() askPassword,
  List<BackupKey>? alreadyKnown,
}) async {
  BackupHeader header = readBackupHeader(bytes);
  for (BackupKey key in [
    if (storedBackupKey != null) storedBackupKey!,
    ...?alreadyKnown
  ]) if (key.fits(header)) return key;
  String? password = await askPassword();
  if (password == null) throw BackupPasswordCancelled();
  BackupKey key = await deriveBackupKeyInBackground(password,
      salt: header.salt, iterations: header.iterations);
  alreadyKnown?.add(key);
  return key;
}
