// Automatic backups of the data file (and attachments) to
// Download/Cashew-Wise on the phone, on a schedule. Files in Download stay
// when the app is uninstalled, so an update that needs a reinstall can be
// restored with Settings → Import Data File.
import 'package:flutter/services.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/backupCrypto.dart';
import 'package:budget/struct/backupEncryption.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/localAttachments.dart';
import 'package:budget/struct/nativeBridge.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:flutter/material.dart';

const String autoBackupPrefix = "cashew-wise-backup-";

bool get autoBackupsAvailable => nativeBridgeAvailable;

bool get autoBackupsEnabled =>
    autoBackupsAvailable && appStateSettings["localAutoBackups"] != false;

int get autoBackupEveryDays =>
    (appStateSettings["localAutoBackupDays"] as num?)?.toInt() ?? 7;

int get autoBackupKeep =>
    (appStateSettings["localAutoBackupKeep"] as num?)?.toInt() ?? 5;

// Shared with Android's background backup, which writes it too
const String lastAutoBackupPreference = "cw_last_backup_ms";

DateTime? get lastAutoBackup {
  int? ms = sharedPreferences.getInt(lastAutoBackupPreference);
  DateTime? fromSettings = DateTime.tryParse(
      (appStateSettings["lastLocalAutoBackup"] ?? "").toString());
  DateTime? fromPreference =
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  if (fromSettings == null) return fromPreference;
  if (fromPreference == null) return fromSettings;
  return fromPreference.isAfter(fromSettings) ? fromPreference : fromSettings;
}

// After the background backup ran, the cached preferences are old
Future reloadAutoBackupState() async {
  try {
    await sharedPreferences.reload();
  } catch (e) {}
}

bool autoBackupDue(DateTime now) {
  DateTime? last = lastAutoBackup;
  return last == null ||
      now.difference(last).inHours >= autoBackupEveryDays * 24 - 1;
}

String _two(int n) => n.toString().padLeft(2, "0");

String autoBackupFileName(DateTime now, {bool encrypted = false}) =>
    autoBackupPrefix +
    "${now.year}-${_two(now.month)}-${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}" +
    (encrypted ? encryptedBackupExtension : ".sql");

// The backups this install made, newest first
Future<List<DownloadFile>> listAutoBackups() async {
  if (!autoBackupsAvailable) return [];
  return (await listDownloads(backupFolder))
      .where((f) => f.name.startsWith(autoBackupPrefix))
      .toList()
    ..sort((a, b) => b.modified.compareTo(a.modified));
}

// Writes a backup now and keeps only the newest few. Returns where it went
// The settings (trips, rules, splits) live in the data file only when saved
// there, so the background backup has them: done when the app goes to the
// background
Future saveSettingsForBackgroundBackup() async {
  if (!autoBackupsEnabled) return;
  try {
    await backupSettings();
  } catch (e) {
    print("Couldn't save settings for the backup: " + e.toString());
  }
}

Future<String> runAutoBackup({bool askPermission = true}) async {
  try {
    // Settings (trips, groups, links between split payments) go in the file
    await backupSettings();
  } catch (e) {
    print("Error saving settings in the db: " + e.toString());
  }
  DBFileInfo info = await getCurrentDBFileInfo();
  List<int> bytes = [];
  await for (List<int> chunk in info.mediaStream) bytes.addAll(chunk);
  DateTime now = DateTime.now();
  bool encrypt = backupEncryptionEnabled;
  String path = await saveToDownloads(
    subdir: backupFolder,
    name: autoBackupFileName(now, encrypted: encrypt),
    bytes: Uint8List.fromList(bytes),
    askPermission: askPermission,
    encrypt: encrypt,
  );
  List<DownloadFile> backups = await listAutoBackups();
  for (DownloadFile old in backups.skip(autoBackupKeep)) {
    try {
      await deleteDownload(old);
    } catch (e) {
      print("Couldn't delete an old backup: " + e.toString());
    }
  }
  try {
    await backupLocalAttachments(askPermission: askPermission);
  } catch (e) {
    print("Couldn't back up attachments: " + e.toString());
  }
  await updateSettings("lastLocalAutoBackup", now.toIso8601String(),
      updateGlobalState: false);
  await sharedPreferences.setInt(
      lastAutoBackupPreference, now.millisecondsSinceEpoch);
  return path;
}

// At start up: back up when it's due, quietly unless it fails
Future runAutoBackupIfDue() async {
  await reloadAutoBackupState();
  if (!autoBackupsEnabled) {
    await scheduleNativeAutoBackups(false);
    return;
  }
  // New receipts are copied even when no backup is due (the background
  // backup only copies the data file)
  try {
    await backupLocalAttachments(askPermission: false);
  } catch (e) {
    print("Couldn't back up attachments: " + e.toString());
  }
  await _runAutoBackupIfDue();
  // Then while the app is closed too
  await scheduleNativeAutoBackups(true);
}

Future _runAutoBackupIfDue() async {
  if (!autoBackupDue(DateTime.now())) return;
  // Right after reinstalling, before importing a backup, the data is empty:
  // an empty file must never become the newest backup
  if ((await (database.select(database.transactions)..limit(1)).get()).isEmpty)
    return;
  // After a failure, wait a day before trying (and telling) again
  DateTime? failed = DateTime.tryParse(
      (appStateSettings["lastLocalAutoBackupFailure"] ?? "").toString());
  if (failed != null && DateTime.now().difference(failed).inHours < 24) return;
  try {
    String path = await runAutoBackup(askPermission: false);
    openSnackbar(SnackbarMessage(
      title: "Backed up",
      description: path,
      icon: appStateSettings["outlinedIcons"]
          ? Icons.cloud_done_outlined
          : Icons.cloud_done_rounded,
    ));
  } catch (e) {
    await updateSettings(
        "lastLocalAutoBackupFailure", DateTime.now().toIso8601String(),
        updateGlobalState: false);
    openSnackbar(SnackbarMessage(
      title: "Automatic backup didn't work",
      description: (e is PlatformException ? e.message : null) ?? e.toString(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_outlined
          : Icons.warning_rounded,
    ));
  }
}
