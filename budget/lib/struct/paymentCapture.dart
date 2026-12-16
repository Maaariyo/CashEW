// Turns UPI, bank and SMS payment notifications into payments to confirm:
//   "Paid ₹500 to Swiggy"                                   expense, Swiggy
//   "Rs.250.00 debited from A/c XX1234 to VPA rahul@okaxis
//    (UPI Ref No 412345678901)"                              expense, Rahul
//   "Your a/c XX1234 is credited with INR 85,000.00 by
//    ACME PVT LTD"                                           income, Acme Pvt Ltd
// Collect requests, reminders, failed payments and OTPs are ignored. A
// payment notified by both the UPI app and the bank is kept once.
//
// Pure Dart so it can be unit tested.

class CapturedNotification {
  CapturedNotification({
    required this.id,
    required this.packageName,
    required this.title,
    required this.text,
    required this.time,
  });
  final String id;
  final String packageName;
  final String title;
  final String text;
  final DateTime time;

  static CapturedNotification? fromJson(dynamic json) {
    if (json is! Map) return null;
    try {
      return CapturedNotification(
        id: json["id"].toString(),
        packageName: (json["package"] ?? "").toString(),
        title: (json["title"] ?? "").toString(),
        text: (json["text"] ?? "").toString(),
        time:
            DateTime.fromMillisecondsSinceEpoch((json["time"] as num).toInt()),
      );
    } catch (e) {
      return null;
    }
  }
}

class CapturedPayment {
  CapturedPayment({
    required this.ids,
    required this.amount,
    required this.income,
    required this.payee,
    required this.time,
    required this.source,
    this.reference,
    this.accountHint,
  });
  // Notification ids, more than one when the same payment was notified twice
  final List<String> ids;
  // Positive
  final double amount;
  final bool income;
  // "" when it couldn't be read
  final String payee;
  final DateTime time;
  // "Google Pay", "PhonePe", "SMS", ...
  final String source;
  final String? reference;
  // Last digits of the account or card, e.g. "1234"
  final String? accountHint;

  double get signedAmount => income ? amount : -amount;

  CapturedPayment mergedWith(CapturedPayment other) => CapturedPayment(
        ids: [...ids, ...other.ids],
        amount: amount,
        income: income,
        // The UPI app usually has the better name than the bank's VPA
        payee: payee != "" ? payee : other.payee,
        time: time.isBefore(other.time) ? time : other.time,
        source: source,
        reference: reference ?? other.reference,
        accountHint: accountHint ?? other.accountHint,
      );
}

const Map<String, String> _sources = {
  "com.google.android.apps.nbu.paisa.user": "Google Pay",
  "com.phonepe.app": "PhonePe",
  "net.one97.paytm": "Paytm",
  "in.org.npci.upiapp": "BHIM",
  "in.amazon.mShop.android.shopping": "Amazon Pay",
  "com.dreamplug.androidapp": "CRED",
  "com.google.android.apps.messaging": "SMS",
  "com.samsung.android.messaging": "SMS",
  "com.android.mms": "SMS",
  "com.android.messaging": "SMS",
  "com.oneplus.mms": "SMS",
  "com.truecaller": "SMS",
};

String captureSourceName(String packageName) =>
    _sources[packageName] ?? "Bank app";

final RegExp _amount = RegExp(
    r'(?:₹|\brs\.?|\binr)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false);
// SBI style without a currency sign: "debited by 500.0"
final RegExp _bareAmount = RegExp(
    r'(?:debited|credited)\s+(?:by|for|with)\s+([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false);
final RegExp _ignore = RegExp(
    r'\botp\b|one time password|verification code|has requested|is requesting|requested (?:₹|rs|inr|money|payment)|payment request|collect request|reminder|\bdue\b|will be (?:debited|deducted|charged)|failed|declined|unsuccessful|reversed|mandate|auto ?pay (?:set|scheduled)|cashback of',
    caseSensitive: false);
final RegExp _debit = RegExp(
    r'debited|\bpaid\b(?!\s+you)|\bsent\b(?!\s+you)|\bspent\b|withdrawn|purchase|transferred|payment of|\bdr\b',
    caseSensitive: false);
final RegExp _credit = RegExp(
    r'credited|received|deposited|refund|\bcr\b|added to (?:your|a\/c)|\b(?:paid|sent)\s+you\b',
    caseSensitive: false);
final RegExp _reference = RegExp(
    r'(?:upi\s*ref(?:erence)?|ref(?:erence)?|(?:upi\s*)?transaction\s*id|txn\s*(?:id)?|rrn|utr)\.?\s*(?:no\.?|number|id)?\s*[:#-]?\s*([0-9]{6,})',
    caseSensitive: false);
final RegExp _account = RegExp(
    r'(?:a\/c|acct|account|card|\bac)\s*(?:no\.?|number|ending(?: with)?)?\s*[x*.]*\s*([0-9]{3,6})\b',
    caseSensitive: false);
// Where a payee name ends
final RegExp _payeeEnd = RegExp(
    r'\s+(?:on|via|using|ref|refno|upi|from|for|avl|bal|at|txn|is|has|was|thru|through|not you|if not|call|sms)\b|[.,;:()\[\]|?!]|\s-\s|\s+\d{1,2}[-/]',
    caseSensitive: false);

String _titleCase(String s) => s
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(" ");

String _cleanPayee(String raw) {
  String name = raw.trim();
  name = name.replaceFirst(
      RegExp(r'^(?:vpa|upi id|mr\.?|ms\.?|m\/s)\s*', caseSensitive: false), "");
  // A VPA keeps its dots: rahul.sharma@okaxis
  RegExpMatch? vpa =
      RegExp(r'^([a-zA-Z0-9._\-]+@[a-zA-Z0-9]+)').firstMatch(name);
  if (vpa != null) {
    name = vpa.group(1)!;
  } else {
    int end = name.indexOf(_payeeEnd);
    if (end >= 0) name = name.substring(0, end);
  }
  // A VPA: rahul.sharma@okaxis -> Rahul Sharma
  if (name.contains("@")) {
    name = name.split("@").first.replaceAll(RegExp(r'[._\-]+'), " ");
    name = name.replaceAll(RegExp(r'[0-9]+'), " ").trim();
  }
  name = name.trim();
  if (name.length > 40) name = name.substring(0, 40).trim();
  // Shouting names from banks, keep names that are already mixed case
  if (name == name.toUpperCase() || name == name.toLowerCase())
    name = _titleCase(name);
  if (RegExp(r'^[x*0-9\s]+$', caseSensitive: false).hasMatch(name)) return "";
  return name;
}

// "Rahul Sharma paid you ₹500": in the title or the text on its own, so an
// app name in the title ("PhonePe") isn't taken for part of the name
final RegExp _paidYou =
    RegExp(r'^(.+?)\s+(?:has\s+)?(?:paid|sent)\s+you\b', caseSensitive: false);

String _payerOf(CapturedNotification notification) {
  for (String part in [notification.text, notification.title]) {
    RegExpMatch? match =
        _paidYou.firstMatch(part.replaceAll(RegExp(r'\s+'), " ").trim());
    if (match == null) continue;
    String name = _cleanPayee(match.group(1)!);
    if (name != "") return name;
  }
  return "";
}

String _payee(String text, bool income) {
  List<RegExp> patterns = income
      ? [
          RegExp(r'\b(?:from|by)\s+(.+)', caseSensitive: false),
        ]
      : [
          RegExp(r'\b(?:paid|sent|transferred)\s+to\s+(.+)',
              caseSensitive: false),
          RegExp(r'\b(?:to\s+vpa|vpa)\s+(.+)', caseSensitive: false),
          RegExp(r'\bto\s+(.+)', caseSensitive: false),
          RegExp(r'\bat\s+(.+)', caseSensitive: false),
          // Axis: UPI/P2M/412345678901/SWIGGY
          RegExp(r'\bUPI\/P2[AM]\/[0-9]+\/(.+)', caseSensitive: false),
          // ICICI: "...; SWIGGY credited"
          RegExp(r';\s*([A-Za-z][A-Za-z0-9 .&]*?)\s+credited',
              caseSensitive: false),
        ];
  for (RegExp pattern in patterns) {
    for (RegExpMatch match in pattern.allMatches(text)) {
      String name = _cleanPayee(match.group(1)!);
      // "to a/c XX5678" is the other account, not a name
      if (name == "" ||
          RegExp(r'^(?:a\/?c|your|you|acct|account)\b', caseSensitive: false)
              .hasMatch(name)) continue;
      return name;
    }
  }
  return "";
}

CapturedPayment? parseCapturedNotification(CapturedNotification notification) {
  String text = (notification.title + " " + notification.text)
      .replaceAll(RegExp(r'\s+'), " ")
      .trim();
  if (_ignore.hasMatch(text)) return null;
  RegExpMatch? amountMatch =
      _amount.firstMatch(text) ?? _bareAmount.firstMatch(text);
  if (amountMatch == null) return null;
  double? amount = double.tryParse(amountMatch.group(1)!.replaceAll(",", ""));
  if (amount == null || amount <= 0) return null;
  RegExpMatch? debit = _debit.firstMatch(text);
  RegExpMatch? credit = _credit.firstMatch(text);
  if (debit == null && credit == null) return null;
  // "debited ... and credited to a/c XX5678" is a payment: the first wins
  bool income = debit == null || (credit != null && credit.start < debit.start);
  return CapturedPayment(
    ids: [notification.id],
    amount: amount,
    income: income,
    payee: income && _payerOf(notification) != ""
        ? _payerOf(notification)
        : _payee(text, income),
    time: notification.time,
    source: captureSourceName(notification.packageName),
    reference: _reference.firstMatch(text)?.group(1),
    accountHint: _account.firstMatch(text)?.group(1),
  );
}

// Payee names from two apps for the same payment ("SWIGGY" and "Swiggy
// Limited"), or one of them unknown
bool _payeesMatch(String a, String b) {
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), "");
  String x = norm(a), y = norm(b);
  if (x == "" || y == "") return true;
  if (x.contains(y) || y.contains(x)) return true;
  String first(String s) => s.toLowerCase().trim().split(RegExp(r'\s+')).first;
  return first(a) == first(b);
}

// The payments still to review: the whole queue deduplicated first, so a bank
// SMS arriving after the UPI app's notice was added (or dismissed) doesn't
// come back on its own. newlyHandled: those later copies, to mark handled
({List<CapturedPayment> pending, List<String> newlyHandled})
    pendingCapturedPayments(List<CapturedPayment> all, Set<String> handled) {
  List<CapturedPayment> pending = [];
  List<String> newlyHandled = [];
  for (CapturedPayment payment in dedupeCapturedPayments(all)) {
    if (payment.ids.any(handled.contains)) {
      newlyHandled.addAll(payment.ids.where((id) => !handled.contains(id)));
    } else {
      pending.add(payment);
    }
  }
  return (pending: pending, newlyHandled: newlyHandled);
}

// One payment notified by the UPI app and by the bank's SMS shows once: the
// same reference number, or the same amount and direction within 3 minutes
// from another app (to a matching payee) or to the same payee. Two different
// reference numbers are always two payments
List<CapturedPayment> dedupeCapturedPayments(List<CapturedPayment> payments) {
  List<CapturedPayment> sorted = List.of(payments)
    ..sort((a, b) => a.time.compareTo(b.time));
  List<CapturedPayment> result = [];
  for (CapturedPayment payment in sorted) {
    int match = result.indexWhere((kept) =>
        (kept.reference != null && kept.reference == payment.reference) ||
        ((kept.reference == null || payment.reference == null) &&
            kept.amount == payment.amount &&
            kept.income == payment.income &&
            // Another app, or the same notification updated (SMS apps
            // repost a conversation when it changes)
            (kept.source != payment.source
                ? _payeesMatch(kept.payee, payment.payee)
                : kept.payee == payment.payee) &&
            payment.time.difference(kept.time).inMinutes.abs() <= 3));
    if (match >= 0) {
      result[match] = result[match].mergedWith(payment);
    } else {
      result.add(payment);
    }
  }
  return result;
}
