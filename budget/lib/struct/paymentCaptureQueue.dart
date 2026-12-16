// The payments captured by the Android service (PaymentCaptureService.kt),
// waiting to be added or dismissed. The service writes them to the app's
// preferences; handled ones are remembered in settings so they don't come
// back.
import 'dart:convert';

import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/nativeBridge.dart';
import 'package:budget/struct/paymentCapture.dart';
import 'package:budget/struct/settings.dart';

const String _queueKey = "paymentCaptureQueue";
const String _allAppsKey = "paymentCaptureAllApps";

bool get paymentCaptureAllApps =>
    nativeBridgeAvailable && (sharedPreferences.getBool(_allAppsKey) ?? false);

Future setPaymentCaptureAllApps(bool value) =>
    sharedPreferences.setBool(_allAppsKey, value);

Set<String> _handledIds() => {
      for (dynamic id in (appStateSettings["paymentCaptureHandled"] ?? []))
        id.toString()
    };

// Payments not added or dismissed yet, oldest first
Future<List<CapturedPayment>> loadPendingCapturedPayments() async {
  if (!nativeBridgeAvailable) return [];
  // The service writes from outside the app
  await sharedPreferences.reload();
  List<dynamic> queue;
  try {
    queue = jsonDecode(sharedPreferences.getString(_queueKey) ?? "[]");
  } catch (e) {
    return [];
  }
  List<CapturedPayment> payments = [];
  for (dynamic json in queue) {
    CapturedNotification? notification = CapturedNotification.fromJson(json);
    if (notification == null) continue;
    CapturedPayment? payment = parseCapturedNotification(notification);
    if (payment != null) payments.add(payment);
  }
  var result = pendingCapturedPayments(payments, _handledIds());
  if (result.newlyHandled.isNotEmpty)
    await markCapturedPaymentsHandled(result.newlyHandled);
  return result.pending;
}

// Shows them again (an automatic add was undone)
Future unmarkCapturedPaymentsHandled(Iterable<String> ids) async {
  Set<String> remove = ids.toSet();
  await updateSettings(
      "paymentCaptureHandled",
      [
        for (String id in _handledIds())
          if (!remove.contains(id)) id
      ],
      updateGlobalState: false);
}

Future markCapturedPaymentsHandled(Iterable<String> ids) async {
  List<String> handled = [..._handledIds(), ...ids];
  // The service keeps the last 100 notifications, so this is plenty
  if (handled.length > 400) handled = handled.sublist(handled.length - 400);
  await updateSettings("paymentCaptureHandled", handled,
      updateGlobalState: false);
}
