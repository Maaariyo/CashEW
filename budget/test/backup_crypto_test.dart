import 'dart:convert';
import 'dart:typed_data';

import 'package:budget/struct/backupCrypto.dart';
import 'package:flutter_test/flutter_test.dart';

// Made by the app's Android code (BackupCrypto.kt, compiled and run on the
// JVM with the key from javax PBKDF2WithHmacSHA256): password
// "correct horse battery", salt 0..15, 1000 iterations, nonce A0..AB
const String kotlinFile =
    "Q1dCSwEAAAPoAAECAwQFBgcICQoLDA0OD6ChoqOkpaanqKmqqzqeezrEbWGJCHtItMyjZnp/UxUPK5fXeBlzX6w/LodBjIUaS1qtdPCpE8STUqhp1hE=";
const String kotlinKey = "AhaeZ02AwPxykuhhDI8XvhQN8GKvmqM+qF6qvs/98I0=";
const String plainText = "SQLite format 3\u0000 cashew wise test";

void main() {
  Uint8List salt = Uint8List.fromList(List.generate(16, (i) => i));
  Uint8List nonce = Uint8List.fromList(List.generate(12, (i) => 0xA0 + i));

  test('the same key and file as the Android code', () async {
    BackupKey key = await deriveBackupKey("correct horse battery",
        salt: salt, iterations: 1000);
    expect(base64Encode(key.key), kotlinKey);
    Uint8List file = await encryptBackup(
        Uint8List.fromList(utf8.encode(plainText)), key,
        nonce: nonce);
    expect(base64Encode(file), kotlinFile);
  });

  test('a file from the Android code opens with the password', () async {
    Uint8List file = base64Decode(kotlinFile);
    expect(isEncryptedBackup(file), true);
    BackupHeader header = readBackupHeader(file);
    expect(header.iterations, 1000);
    Uint8List plain = await decryptBackup(
        file,
        (h) => deriveBackupKey("correct horse battery",
            salt: h.salt, iterations: h.iterations));
    expect(utf8.decode(plain), plainText);
  });

  test('a wrong password or a changed file is refused', () async {
    Uint8List file = base64Decode(kotlinFile);
    await expectLater(
        decryptBackup(
            file,
            (h) => deriveBackupKey("wrong password",
                salt: h.salt, iterations: h.iterations)),
        throwsA(isA<WrongBackupPassword>()));
    BackupKey right = await deriveBackupKey("correct horse battery",
        salt: salt, iterations: 1000);
    // A changed header (here the iterations) is caught too
    Uint8List changed = Uint8List.fromList(file)..[8] = 0xE9;
    await expectLater(decryptBackup(changed, (h) async => right),
        throwsA(isA<WrongBackupPassword>()));
    Uint8List cut = Uint8List.fromList(file.sublist(0, file.length - 1));
    await expectLater(decryptBackup(cut, (h) async => right),
        throwsA(isA<WrongBackupPassword>()));
  });

  test('round trip, and plain backups are told apart', () async {
    BackupKey key = await deriveBackupKey("p4ssw0rd", iterations: 2000);
    Uint8List data = Uint8List.fromList(List.generate(300000, (i) => i % 251));
    Uint8List file = await encryptBackup(data, key);
    expect(key.fits(readBackupHeader(file)), true);
    expect(await decryptBackup(file, (h) async => key), data);
    // Every file gets its own nonce
    expect(base64Encode(await encryptBackup(data, key)) == base64Encode(file),
        false);
    expect(isEncryptedBackup(utf8.encode("SQLite format 3\u0000...")), false);
    expect(backupKeyFromJson(backupKeyToJson(key))!.key, key.key);
    expect(backupKeyFromJson("not json"), null);
  });
}
