// Password-encrypted backups. Pure Dart, no Flutter.
//
// File layout (big-endian), the same as android/.../BackupCrypto.kt writes:
//   "CWBK" | version 1 (1 byte) | PBKDF2 iterations (4 bytes) | salt (16) |
//   nonce (12) | AES-256-GCM ciphertext | GCM tag (16)
// The 37 header bytes are authenticated too (GCM additional data). The key is
// PBKDF2-HMAC-SHA256 of the password, 32 bytes.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

const List<int> backupMagic = [0x43, 0x57, 0x42, 0x4B]; // CWBK
const int backupFormatVersion = 1;
const int backupHeaderLength = 4 + 1 + 4 + 16 + 12;
const int backupTagLength = 16;
// About 1 s on a laptop, a few on a phone; stored in each file, so it can change
const int defaultBackupIterations = 210000;
const String encryptedBackupExtension = ".cwbak";

class WrongBackupPassword implements Exception {
  @override
  String toString() => "Wrong password, or the file is damaged";
}

class BackupHeader {
  BackupHeader(
      {required this.iterations, required this.salt, required this.nonce});
  final int iterations;
  final Uint8List salt;
  final Uint8List nonce;

  Uint8List toBytes() {
    BytesBuilder builder = BytesBuilder()
      ..add(backupMagic)
      ..addByte(backupFormatVersion)
      ..add((ByteData(4)..setUint32(0, iterations)).buffer.asUint8List())
      ..add(salt)
      ..add(nonce);
    return builder.toBytes();
  }
}

// The key from a password, with the salt and iterations it needs
class BackupKey {
  BackupKey({required this.key, required this.salt, required this.iterations});
  final Uint8List key;
  final Uint8List salt;
  final int iterations;

  bool fits(BackupHeader header) =>
      header.iterations == iterations && _sameBytes(header.salt, salt);
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) if (a[i] != b[i]) return false;
  return true;
}

Uint8List randomBytes(int length) {
  Random random = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

bool isEncryptedBackup(List<int> bytes) =>
    bytes.length >= backupHeaderLength + backupTagLength &&
    _sameBytes(bytes.sublist(0, 4), backupMagic);

BackupHeader readBackupHeader(Uint8List bytes) {
  if (!isEncryptedBackup(bytes))
    throw FormatException("Not an encrypted backup");
  if (bytes[4] != backupFormatVersion)
    throw FormatException("Made by a newer version of the app");
  return BackupHeader(
    iterations: ByteData.sublistView(bytes, 5, 9).getUint32(0),
    salt: Uint8List.fromList(bytes.sublist(9, 25)),
    nonce: Uint8List.fromList(bytes.sublist(25, backupHeaderLength)),
  );
}

// Slow on purpose (iterations): run it in an isolate in the app
Future<BackupKey> deriveBackupKey(String password,
    {Uint8List? salt, int iterations = defaultBackupIterations}) async {
  Uint8List useSalt = salt ?? randomBytes(16);
  SecretKey key = await DartPbkdf2(
    macAlgorithm: DartHmac.sha256(),
    iterations: iterations,
    bits: 256,
  ).deriveKeyFromPassword(password: password, nonce: useSalt);
  return BackupKey(
    key: Uint8List.fromList(await key.extractBytes()),
    salt: useSalt,
    iterations: iterations,
  );
}

Future<Uint8List> encryptBackup(Uint8List plain, BackupKey key,
    {Uint8List? nonce}) async {
  BackupHeader header = BackupHeader(
      iterations: key.iterations,
      salt: key.salt,
      nonce: nonce ?? randomBytes(12));
  Uint8List headerBytes = header.toBytes();
  SecretBox box = await DartAesGcm.with256bits().encrypt(
    plain,
    secretKey: SecretKey(key.key),
    nonce: header.nonce,
    aad: headerBytes,
  );
  return (BytesBuilder()
        ..add(headerBytes)
        ..add(box.cipherText)
        ..add(box.mac.bytes))
      .toBytes();
}

// keyFor gives the key for the file's salt: the one stored on the phone, or
// one from a password the person types
Future<Uint8List> decryptBackup(Uint8List data,
    Future<BackupKey> Function(BackupHeader header) keyFor) async {
  BackupHeader header = readBackupHeader(data);
  BackupKey key = await keyFor(header);
  try {
    List<int> plain = await DartAesGcm.with256bits().decrypt(
      SecretBox(
        data.sublist(backupHeaderLength, data.length - backupTagLength),
        nonce: header.nonce,
        mac: Mac(data.sublist(data.length - backupTagLength)),
      ),
      secretKey: SecretKey(key.key),
      aad: data.sublist(0, backupHeaderLength),
    );
    return Uint8List.fromList(plain);
  } on SecretBoxAuthenticationError {
    throw WrongBackupPassword();
  }
}

// For storing the key on the phone (never the password)
String backupKeyToJson(BackupKey key) => jsonEncode({
      "key": base64Encode(key.key),
      "salt": base64Encode(key.salt),
      "iterations": key.iterations,
    });

BackupKey? backupKeyFromJson(String? json) {
  if (json == null || json == "") return null;
  try {
    Map<String, dynamic> map = jsonDecode(json);
    return BackupKey(
      key: base64Decode(map["key"]),
      salt: base64Decode(map["salt"]),
      iterations: (map["iterations"] as num).toInt(),
    );
  } catch (e) {
    return null;
  }
}
