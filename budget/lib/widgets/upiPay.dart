// Paying friends with UPI and asking them to pay you: opens a UPI app (Google
// Pay, PhonePe, Paytm, BHIM…) with the UPI ID and amount filled in, or shows
// and shares a UPI QR code. UPI IDs are kept in settings (and backups).
import 'dart:ui' as ui;

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/upi.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/textPrompt.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/saveFile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

Map<String, dynamic> _friendUpiIds() {
  dynamic stored = appStateSettings["friendUpiIds"];
  return stored is Map ? Map<String, dynamic>.from(stored) : {};
}

String? friendUpiId(String friendPk) {
  String? id = _friendUpiIds()[friendPk]?.toString();
  return id == null || id == "" ? null : id;
}

Future setFriendUpiId(String friendPk, String? upiId) async {
  Map<String, dynamic> all = _friendUpiIds();
  if (upiId == null || upiId.trim() == "") {
    all.remove(friendPk);
  } else {
    all[friendPk] = normalizeUpiId(upiId);
  }
  await updateSettings("friendUpiIds", all, updateGlobalState: false);
}

String? get myUpiId {
  String id = (appStateSettings["myUpiId"] ?? "").toString();
  return id == "" ? null : id;
}

Future setMyUpiId(String? upiId) =>
    updateSettings("myUpiId", upiId == null ? "" : normalizeUpiId(upiId),
        updateGlobalState: false);

// UPI is rupees only: amounts are in the primary wallet's currency
bool upiAvailable(BuildContext context) =>
    isUpiCurrency(Provider.of<AllWallets>(context, listen: false)
        .indexedByPk[appStateSettings["selectedWalletPk"]]
        ?.currency);

String _rupees(double amount) =>
    "₹" +
    (amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2));

Future<String?> askUpiId(BuildContext context,
        {required String title, String? description, String? initial}) =>
    openTextPrompt(
      context,
      title: title,
      description: description,
      label: "UPI ID, e.g. name@okaxis",
      initialValue: initial ?? "",
      keyboardType: TextInputType.emailAddress,
      validate: (value) => isValidUpiId(value)
          ? null
          : "A UPI ID looks like name@okaxis or 98765xxxxx@ybl",
      icon: appStateSettings["outlinedIcons"]
          ? Icons.qr_code_outlined
          : Icons.qr_code_rounded,
    );

Future<String?> editFriendUpiId(BuildContext context, Objective friend) async {
  String? upiId = await askUpiId(
    context,
    title: friend.name + "'s UPI ID",
    description:
        "Find it in their UPI app (Google Pay, PhonePe, Paytm…) or ask them. Used to pay them from your UPI app.",
    initial: friendUpiId(friend.objectivePk),
  );
  if (upiId != null) await setFriendUpiId(friend.objectivePk, upiId);
  return upiId;
}

Future<String?> editMyUpiId(BuildContext context) async {
  String? upiId = await askUpiId(
    context,
    title: "Your UPI ID",
    description:
        "Friends pay you to this ID when you send a payment request. It's shown in your UPI app's profile.",
    initial: myUpiId,
  );
  if (upiId != null) await setMyUpiId(upiId);
  return upiId;
}

// Opens a UPI app to pay the friend. True once the person confirms the
// payment went through, to record it then
Future<bool> payFriendWithUpi(
  BuildContext context, {
  required Objective friend,
  required double amount,
  required String note,
}) async {
  String? upiId =
      friendUpiId(friend.objectivePk) ?? await editFriendUpiId(context, friend);
  if (upiId == null) return false;
  String link = buildUpiPayLink(
      upiId: upiId, name: friend.name, amount: amount, note: note);
  bool opened = false;
  try {
    opened = await launchUrl(Uri.parse(link),
        mode: LaunchMode.externalNonBrowserApplication);
  } catch (e) {
    opened = false;
  }
  if (!opened) {
    openSnackbar(SnackbarMessage(
      title: "No UPI app found",
      description: "Install Google Pay, PhonePe, Paytm or BHIM, or pay " +
          upiId +
          " another way and record it here",
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_outlined
          : Icons.warning_rounded,
    ));
    return false;
  }
  // Shown when they come back from the UPI app
  dynamic result = await openPopup(
    context,
    icon: appStateSettings["outlinedIcons"]
        ? Icons.payments_outlined
        : Icons.payments_rounded,
    title: "Did the " +
        _rupees(amount) +
        " payment to " +
        friend.name +
        " go through?",
    description:
        "Record it only when the UPI app showed it as successful. Some apps refuse payments to people started from another app: then pay from the UPI app directly and record it here.",
    onSubmitLabel: "Yes, record it",
    onSubmit: () => popRoute(context, true),
    onCancelLabel: "No",
    onCancel: () => popRoute(context, false),
  );
  return result == true;
}

// A QR code (and message) for a friend to pay you
Future requestWithUpi(
  BuildContext context, {
  required String friendName,
  required double amount,
  required String note,
}) async {
  String? upiId = myUpiId ?? await editMyUpiId(context);
  if (upiId == null) return;
  // UPI apps expect a payee name: yours, or one from the UPI ID
  String name = (appStateSettings["username"] ?? "").toString().trim();
  if (name == "") name = upiIdDisplayName(upiId);
  if (name == "") name = normalizeUpiId(upiId).split("@").first;
  String link =
      buildUpiPayLink(upiId: upiId, name: name, amount: amount, note: note);
  String message = "Hi " +
      friendName +
      ", please pay me " +
      _rupees(amount) +
      (note.trim() == "" ? "" : " for " + note.trim()) +
      ". UPI ID: " +
      upiId +
      " (or scan the QR code in any UPI app). Thanks!";
  await openBottomSheet(
    context,
    PopupFramework(
      title: "Ask " + friendName + " to pay",
      child: UpiRequest(
          link: link, message: message, amount: amount, upiId: upiId),
    ),
  );
}

// The QR as a white PNG, for sharing
Future<Uint8List> upiQrPng(String data, {double size = 720}) async {
  ui.PictureRecorder recorder = ui.PictureRecorder();
  Canvas canvas = Canvas(recorder);
  double padding = size * 0.08;
  canvas.drawRect(
      Rect.fromLTWH(0, 0, size, size), Paint()..color = Colors.white);
  canvas.translate(padding, padding);
  QrPainter(
    data: data,
    version: QrVersions.auto,
    gapless: true,
    eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
    dataModuleStyle: QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square, color: Colors.black),
  ).paint(canvas, Size(size - padding * 2, size - padding * 2));
  ui.Image image =
      await recorder.endRecording().toImage(size.toInt(), size.toInt());
  ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

class UpiRequest extends StatelessWidget {
  const UpiRequest({
    required this.link,
    required this.message,
    required this.amount,
    required this.upiId,
    super.key,
  });
  final String link;
  final String message;
  final double amount;
  final String upiId;

  Future share(BuildContext boxContext) async {
    try {
      Uint8List png = await upiQrPng(link);
      if (kIsWeb) {
        await saveFile(
          boxContext: boxContext,
          dataStore: png,
          dataString: null,
          fileName: "upi-request.png",
          successMessage: "QR code saved",
          errorMessage: "Couldn't save the QR code",
        );
        return;
      }
      RenderBox? box = boxContext.findRenderObject() as RenderBox?;
      await Share.shareXFiles(
        [XFile.fromData(png, name: "upi-request.png", mimeType: "image/png")],
        text: message,
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      openSnackbar(SnackbarMessage(
        title: "Couldn't share the request",
        description: e.toString(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.warning_outlined
            : Icons.warning_rounded,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadiusDirectional.circular(18),
          ),
          child: QrImageView(
            data: link,
            size: 220,
            backgroundColor: Colors.white,
            padding: EdgeInsets.zero,
          ),
        ),
        SizedBox(height: 12),
        TextFont(
          text: _rupees(amount) + " to " + upiId,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 4),
        TextFont(
          text: "They scan it in any UPI app, or you share it.",
          fontSize: 14,
          maxLines: 3,
          textAlign: TextAlign.center,
          textColor: getColor(context, "textLight"),
        ),
        SizedBox(height: 14),
        Builder(
          builder: (boxContext) => Button(
            label: kIsWeb ? "Save QR code" : "Share request",
            expandedLayout: true,
            onTap: () => share(boxContext),
          ),
        ),
      ],
    );
  }
}
