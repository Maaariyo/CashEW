// Attachments (receipt photos, PDFs) kept on the phone instead of Google
// Drive. The file is saved in the app's folder and the transaction's note
// gets a link to it, "attachment://receipt-20261215-101500-ab12.jpg", the
// same way Drive attachments add a link. Automatic backups copy the files to
// Download/Cashew-Wise/attachments, and Restore attachments brings them back
// after reinstalling.
import 'dart:math';

import 'package:budget/struct/backupCrypto.dart';
import 'package:budget/struct/backupEncryption.dart';
import 'package:budget/struct/nativeBridge.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:universal_io/io.dart';

const String localAttachmentScheme = "attachment://";
const String backupFolder = "Cashew-Wise";
const String attachmentsBackupFolder = "Cashew-Wise/attachments";

// Not on the web, which has no folder to keep them in
bool get localAttachmentsAvailable => kIsWeb == false;

bool isLocalAttachmentLink(String link) =>
    link.startsWith(localAttachmentScheme);

String localAttachmentName(String link) =>
    link.substring(localAttachmentScheme.length).trim();

bool _isImage(String name) =>
    RegExp(r'\.(jpe?g|png|webp|gif|heic)$', caseSensitive: false)
        .hasMatch(name);

Future<Directory> localAttachmentsDirectory() async {
  Directory folder = Directory(
      (await getApplicationDocumentsDirectory()).path + "/attachments");
  if (!await folder.exists()) await folder.create(recursive: true);
  return folder;
}

String _newName(String originalName) {
  String extension = originalName.contains(".")
      ? originalName.substring(originalName.lastIndexOf(".")).toLowerCase()
      : "";
  if (extension.length > 6) extension = "";
  DateTime now = DateTime.now();
  String stamp = now.year.toString() +
      now.month.toString().padLeft(2, "0") +
      now.day.toString().padLeft(2, "0") +
      "-" +
      now.hour.toString().padLeft(2, "0") +
      now.minute.toString().padLeft(2, "0") +
      now.second.toString().padLeft(2, "0");
  String random = Random().nextInt(1 << 16).toRadixString(16).padLeft(4, "0");
  return "receipt-" + stamp + "-" + random + extension;
}

// Saves the bytes and returns the link to put in the note
Future<String> saveLocalAttachment(Uint8List bytes, String originalName) async {
  String name = _newName(originalName);
  File file = File((await localAttachmentsDirectory()).path + "/" + name);
  await file.writeAsBytes(bytes);
  return localAttachmentScheme + name;
}

Future<File?> localAttachmentFile(String link) async {
  String name = localAttachmentName(link);
  // Only plain file names, never paths
  if (name.contains("/") || name.contains("..")) return null;
  File file = File((await localAttachmentsDirectory()).path + "/" + name);
  return await file.exists() ? file : null;
}

// Images open in the app, other files in an app that can open them
Future openLocalAttachment(BuildContext context, String link) async {
  // The web version keeps no files: the attachment is on the phone
  if (!localAttachmentsAvailable) {
    openSnackbar(SnackbarMessage(
      title: "Attachment is on your phone",
      description:
          "Attachments are kept in the app on the phone they were added on",
      icon: appStateSettings["outlinedIcons"]
          ? Icons.image_not_supported_outlined
          : Icons.image_not_supported_rounded,
    ));
    return;
  }
  File? file = await localAttachmentFile(link);
  if (file == null) {
    openSnackbar(SnackbarMessage(
      title: "Attachment not on this phone",
      description:
          "After reinstalling, use Settings → Restore attachments and pick the files from Download/Cashew-Wise/attachments",
      icon: appStateSettings["outlinedIcons"]
          ? Icons.image_not_supported_outlined
          : Icons.image_not_supported_rounded,
    ));
    return;
  }
  if (_isImage(file.path)) {
    Uint8List bytes = await file.readAsBytes();
    openBottomSheet(
      context,
      PopupFramework(
        child: ClipRRect(
          borderRadius: BorderRadiusDirectional.circular(15),
          child: RenderImageData(imageData: bytes, openLinkOnError: () {}),
        ),
      ),
    );
  } else {
    await Share.shareXFiles([XFile(file.path)]);
  }
}

// Copies attachments not in the backup folder yet. Returns how many
// Android adds " (1)" to a copy's name when the file exists already
String _withoutCopyNumber(String name) =>
    name.replaceFirst(RegExp(r' \(\d+\)(?=\.[^.]+$)'), "");

// The attachment's own name: without " (1)" and without .cwbak when the copy
// is encrypted
String backedUpAttachmentName(String name) {
  String plain = _withoutCopyNumber(name);
  return plain.endsWith(encryptedBackupExtension)
      ? plain.substring(0, plain.length - encryptedBackupExtension.length)
      : plain;
}

// Copies new attachments, encrypted when a backup password is set
Future<int> backupLocalAttachments({bool askPermission = true}) async {
  if (!nativeBridgeAvailable) return 0;
  Directory folder = await localAttachmentsDirectory();
  List<FileSystemEntity> files = await folder.list().toList();
  if (files.isEmpty) return 0;
  Set<String> backedUp = {
    for (DownloadFile file in await listDownloads(attachmentsBackupFolder))
      backedUpAttachmentName(file.name)
  };
  bool encrypt = backupEncryptionEnabled;
  int copied = 0;
  for (FileSystemEntity entity in files) {
    if (entity is! File) continue;
    String name = entity.uri.pathSegments.last;
    if (backedUp.contains(name)) continue;
    await saveToDownloads(
      subdir: attachmentsBackupFolder,
      name: encrypt ? name + encryptedBackupExtension : name,
      bytes: await entity.readAsBytes(),
      askPermission: askPermission,
      encrypt: encrypt,
    );
    copied++;
  }
  return copied;
}

// Picked files (from Download/Cashew-Wise/attachments) back into the app's
// folder under their own names, so the links in notes work again
// After the backup password is set, changed or removed: the copies of
// receipts still in the app are made again, so none stay readable without a
// password or locked with an old one. Copies whose receipt is no longer in
// the app are kept
Future<int> rewriteAttachmentCopies() async {
  if (!nativeBridgeAvailable) return 0;
  Directory folder = await localAttachmentsDirectory();
  Set<String> originals = {
    for (FileSystemEntity entity in await folder.list().toList())
      if (entity is File) entity.uri.pathSegments.last
  };
  for (DownloadFile copy in await listDownloads(attachmentsBackupFolder)) {
    if (!originals.contains(backedUpAttachmentName(copy.name))) continue;
    try {
      await deleteDownload(copy);
    } catch (e) {
      print("Couldn't replace " + copy.name + ": " + e.toString());
    }
  }
  return await backupLocalAttachments();
}

class AttachmentRestore {
  AttachmentRestore(this.restored, this.notOpened);
  final int restored;
  // Encrypted copies that the password didn't open, or none was entered
  final int notOpened;
}

// Encrypted copies ask for the backup password once (unless the key on this
// phone fits); one that can't be opened is skipped, not the whole restore
Future<AttachmentRestore> restoreLocalAttachments(
  List<String> pickedPaths, {
  required Future<String?> Function() askPassword,
}) async {
  Directory folder = await localAttachmentsDirectory();
  int restored = 0;
  int notOpened = 0;
  bool cancelled = false;
  List<BackupKey> keys = [];
  for (String path in pickedPaths) {
    File source = File(path);
    String name = backedUpAttachmentName(source.uri.pathSegments.last);
    if (!name.startsWith("receipt-")) continue;
    Uint8List bytes = await source.readAsBytes();
    if (isEncryptedBackup(bytes)) {
      try {
        BackupKey key = await backupKeyForFile(bytes,
            // Asked once: after Cancel, the rest are skipped
            askPassword: () async => cancelled ? null : await askPassword(),
            alreadyKnown: keys);
        bytes = await decryptBackup(bytes, (_) async => key);
      } on BackupPasswordCancelled {
        cancelled = true;
        notOpened++;
        continue;
      } on WrongBackupPassword {
        notOpened++;
        continue;
      }
    }
    await File(folder.path + "/" + name).writeAsBytes(bytes);
    restored++;
  }
  return AttachmentRestore(restored, notOpened);
}
