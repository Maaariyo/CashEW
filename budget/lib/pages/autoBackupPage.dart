import 'package:budget/functions.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/importDB.dart';
import 'package:budget/widgets/textPrompt.dart';
import 'package:budget/struct/backupEncryption.dart';
import 'package:budget/struct/backupCrypto.dart';
import 'package:budget/colors.dart';
import 'package:budget/struct/autoBackup.dart';
import 'package:budget/struct/localAttachments.dart';
import 'package:budget/struct/nativeBridge.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/selectChips.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class AutoBackupPage extends StatefulWidget {
  const AutoBackupPage({super.key});

  @override
  State<AutoBackupPage> createState() => _AutoBackupPageState();
}

class _AutoBackupPageState extends State<AutoBackupPage> {
  List<DownloadFile> backups = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future refresh() async {
    // The background backup may have run since
    await reloadAutoBackupState();
    List<DownloadFile> list = [];
    try {
      list = await listAutoBackups();
    } catch (e) {
      print("Couldn't list backups: " + e.toString());
    }
    if (mounted) setState(() => backups = list);
  }

  Future backUpNow() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      String path = await runAutoBackup();
      openSnackbar(SnackbarMessage(
        title: "Backed up",
        description: path,
        icon: appStateSettings["outlinedIcons"]
            ? Icons.cloud_done_outlined
            : Icons.cloud_done_rounded,
      ));
    } catch (e) {
      openSnackbar(SnackbarMessage(
        title: "Backup didn't work",
        description: e.toString(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.warning_outlined
            : Icons.warning_rounded,
      ));
    } finally {
      if (mounted) setState(() => busy = false);
      await refresh();
    }
  }

  // A new password: backups from now on are encrypted with it
  Future<bool> choosePassword({required bool changing}) async {
    String? password = await openTextPrompt(
      context,
      title: changing ? "New backup password" : "Protect backups",
      description:
          "Backups and receipt copies in Download are encrypted with this password. Without it they can't be restored, and it can't be recovered: keep it somewhere safe." +
              (changing ? " Older backups still need the old password." : ""),
      label: "Password",
      obscure: true,
      confirm: true,
      validate: (value) => value.length < 8 ? "At least 8 characters" : null,
    );
    if (password == null) return false;
    bool saved = false;
    await openLoadingPopupTryCatch(() async {
      await setBackupPassword(password);
      saved = true;
    }, context: context);
    if (!saved) return false;
    if (mounted) setState(() {});
    // A protected backup first, then receipt copies with the new password,
    // and only then the old unprotected backups can go
    await backUpNow();
    await rewriteCopies();
    await offerToDeleteUnprotected();
    return true;
  }

  Future rewriteCopies() async {
    try {
      await rewriteAttachmentCopies();
    } catch (e) {
      print("Couldn't copy attachments again: " + e.toString());
    }
  }

  // Backups made before the password was set are still readable
  Future offerToDeleteUnprotected() async {
    List<DownloadFile> backupsNow = [];
    try {
      backupsNow = await listAutoBackups();
    } catch (e) {
      print("Couldn't list backups: " + e.toString());
    }
    // Never without a protected backup to fall back on
    if (!backupsNow.any((f) => f.name.endsWith(encryptedBackupExtension)))
      return;
    List<DownloadFile> unprotected = [
      for (DownloadFile f in backupsNow)
        if (!f.name.endsWith(encryptedBackupExtension)) f
    ];
    if (unprotected.isEmpty || !mounted) return;
    dynamic result = await openPopup(
      context,
      title: "Delete unprotected backups?",
      description: unprotected.length.toString() +
          (unprotected.length == 1 ? " backup" : " backups") +
          " in Download/Cashew-Wise were made without a password. A protected one was just made. Delete them?",
      onSubmitLabel: "Delete",
      onSubmit: () => popRoute(context, true),
      onCancelLabel: "Keep",
      onCancel: () => popRoute(context, false),
    );
    if (result != true) return;
    for (DownloadFile file in unprotected) {
      try {
        await deleteDownload(file);
      } catch (e) {
        print("Couldn't delete " + file.name + ": " + e.toString());
      }
    }
  }

  Future<bool> stopProtecting() async {
    dynamic result = await openPopup(
      context,
      title: "Stop protecting backups?",
      description:
          "New backups won't have a password. Backups made with one still need it.",
      onSubmitLabel: "Stop",
      onSubmit: () => popRoute(context, true),
      onCancelLabel: "cancel".tr(),
      onCancel: () => popRoute(context, false),
    );
    if (result != true) return false;
    await clearBackupPassword();
    if (mounted) setState(() {});
    await rewriteCopies();
    return true;
  }

  Future restoreAttachments() async {
    FilePickerResult? result =
        await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null) return;
    AttachmentRestore restore;
    try {
      restore = await restoreLocalAttachments(
        [
          for (PlatformFile file in result.files)
            if (file.path != null) file.path!
        ],
        askPassword: () => askBackupPassword(context),
      );
    } catch (e) {
      openSnackbar(SnackbarMessage(
        title: "Couldn't restore attachments",
        description: e.toString(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.warning_outlined
            : Icons.warning_rounded,
      ));
      return;
    }
    int restored = restore.restored;
    openSnackbar(SnackbarMessage(
      title: restored == 1
          ? "1 attachment restored"
          : restored.toString() + " attachments restored",
      description: restore.notOpened > 0
          ? restore.notOpened.toString() +
              " couldn't be opened: they need the password they were made with"
          : restored == 0
              ? "Pick the receipt-… files in Download/Cashew-Wise/attachments"
              : null,
      icon: appStateSettings["outlinedIcons"]
          ? Icons.attachment_outlined
          : Icons.attachment_rounded,
    ));
  }

  @override
  Widget build(BuildContext context) {
    String locale = context.locale.toString();
    DateTime? last = lastAutoBackup;
    Widget hint(String text) => Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 6),
          child: TextFont(
            text: text,
            fontSize: 14,
            maxLines: 8,
            textColor: getColor(context, "textLight"),
          ),
        );
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Automatic backups",
      listWidgets: [
        if (!autoBackupsAvailable)
          hint(
              "Automatic backups work on Android. Here, use Export Cashew - Wise Data File in Settings."),
        if (autoBackupsAvailable) ...[
          hint(
              "Your data file is saved to Download/Cashew-Wise on this phone. It stays there if you uninstall the app, so after installing an update: Settings → Import Cashew - Wise Data File and pick the newest backup."),
          SettingsContainerSwitch(
            title: "Automatic backups",
            description: last == null
                ? "No backup yet"
                : "Last backup " +
                    DateFormat.MMMd(locale).add_jm().format(last),
            initialValue: autoBackupsEnabled,
            onSwitched: (value) async {
              await updateSettings("localAutoBackups", value,
                  updateGlobalState: false);
              await scheduleNativeAutoBackups(value);
              setState(() {});
            },
            icon: appStateSettings["outlinedIcons"]
                ? Icons.backup_outlined
                : Icons.backup_rounded,
          ),
          SettingsContainerSwitch(
            title: "Password-protect backups",
            description: backupEncryptionEnabled
                ? "Encrypted (AES-256). Without the password they can't be restored"
                : "Anyone with the files, or a phone backup of Download, can read them",
            initialValue: backupEncryptionEnabled,
            onSwitched: (value) async => value
                ? await choosePassword(changing: false)
                : await stopProtecting(),
            icon: appStateSettings["outlinedIcons"]
                ? Icons.lock_outlined
                : Icons.lock_rounded,
          ),
          if (backupEncryptionEnabled)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: LowKeyButton(
                  text: "Change password",
                  onTap: () => choosePassword(changing: true),
                ),
              ),
            ),
          hint(
              "Backups also run in the background about once a day or week, even when the app stays closed."),
          Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 20, end: 20, top: 10, bottom: 4),
            child: TextFont(text: "How often", fontSize: 15),
          ),
          SelectChips(
            allowMultipleSelected: false,
            items: [1, 7],
            getLabel: (int days) => days == 1 ? "Daily" : "Weekly",
            getSelected: (int days) => days == autoBackupEveryDays,
            onSelected: (int days) async {
              await updateSettings("localAutoBackupDays", days,
                  updateGlobalState: false);
              setState(() {});
            },
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 20, end: 20, top: 10, bottom: 4),
            child: TextFont(text: "Backups to keep", fontSize: 15),
          ),
          SelectChips(
            allowMultipleSelected: false,
            items: [3, 5, 10],
            getLabel: (int keep) => keep.toString(),
            getSelected: (int keep) => keep == autoBackupKeep,
            onSelected: (int keep) async {
              await updateSettings("localAutoBackupKeep", keep,
                  updateGlobalState: false);
              setState(() {});
            },
          ),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 13, vertical: 14),
            child: Opacity(
              opacity: busy ? 0.5 : 1,
              child: Button(
                label: "Back up now",
                expandedLayout: true,
                onTap: backUpNow,
              ),
            ),
          ),
          for (DownloadFile file in backups)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  Icon(
                    file.name.endsWith(encryptedBackupExtension)
                        ? (appStateSettings["outlinedIcons"]
                            ? Icons.lock_outlined
                            : Icons.lock_rounded)
                        : (appStateSettings["outlinedIcons"]
                            ? Icons.description_outlined
                            : Icons.description_rounded),
                    size: 20,
                    color: getColor(context, "textLight"),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: TextFont(
                      text: file.name,
                      fontSize: 14,
                      maxLines: 2,
                    ),
                  ),
                  TextFont(
                    text: (file.size / 1024).toStringAsFixed(0) + " KB",
                    fontSize: 13,
                    textColor: getColor(context, "textLight"),
                  ),
                ],
              ),
            ),
          SizedBox(height: 10),
          hint(
              "Receipt photos are copied to Download/Cashew-Wise/attachments. After reinstalling, restore them so the links in notes work again."),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: LowKeyButton(
                text: "Restore attachments",
                onTap: restoreAttachments,
              ),
            ),
          ),
        ],
        SizedBox(height: 40),
      ],
    );
  }
}
