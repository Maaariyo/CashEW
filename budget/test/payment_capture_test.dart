import 'package:budget/struct/paymentCapture.dart';
import 'package:flutter_test/flutter_test.dart';

CapturedPayment? parse(String text,
        {String title = "",
        String package = "com.google.android.apps.messaging",
        DateTime? time}) =>
    parseCapturedNotification(CapturedNotification(
      id: text.hashCode.toString(),
      packageName: package,
      title: title,
      text: text,
      time: time ?? DateTime(2026, 12, 15, 12),
    ));

String describe(CapturedPayment? p) => p == null
    ? "ignored"
    : "${p.income ? "+" : "-"}${p.amount} '${p.payee}'"
        " ref=${p.reference} ac=${p.accountHint} ${p.source}";

void main() {
  test('UPI app notifications', () {
    expect(
        describe(parse("UPI transaction ID 412345678901",
            title: "₹250 paid to Rahul Sharma",
            package: "com.google.android.apps.nbu.paisa.user")),
        "-250.0 'Rahul Sharma' ref=412345678901 ac=null Google Pay");
    expect(describe(parse("Paid ₹500 to Swiggy", package: "com.phonepe.app")),
        "-500.0 'Swiggy' ref=null ac=null PhonePe");
    expect(
        describe(parse("Received ₹1,200 from Aman Verma",
            package: "com.phonepe.app")),
        "+1200.0 'Aman Verma' ref=null ac=null PhonePe");
  });

  test('bank SMS formats', () {
    // HDFC
    expect(
        describe(parse(
            "Sent Rs.500.00 From HDFC Bank A/C x1234 To SWIGGY On 15/12/26 Ref 412345678901 Not You? Call 18002586161/SMS BLOCK UPI to 7308080808")),
        "-500.0 'Swiggy' ref=412345678901 ac=1234 SMS");
    // SBI, no currency sign
    expect(
        describe(parse(
            "Dear UPI user A/C X1234 debited by 500.0 on date 15Dec26 trf to SWIGGY Refno 412345678901. If not u? call 1800111109. -SBI")),
        "-500.0 'Swiggy' ref=412345678901 ac=1234 SMS");
    // ICICI
    expect(
        describe(parse(
            "ICICI Bank Acct XX123 debited for Rs 500.00 on 15-Dec-26; SWIGGY credited. UPI:412345678901. Call 18002662 for dispute.")),
        "-500.0 'Swiggy' ref=null ac=123 SMS");
    // Axis
    expect(
        describe(parse(
            "INR 500.00 debited A/c no. XX1234 15-12-26, 12:00:00 UPI/P2M/412345678901/SWIGGY Not you? SMS BLOCKUPI Cust ID to 919951860002")),
        "-500.0 'Swiggy' ref=null ac=1234 SMS");
    // Kotak, payee is a VPA
    expect(
        describe(parse(
            "Sent Rs.250.00 from Kotak Bank AC X1234 to rahul.sharma@okaxis on 15-12-26.UPI Ref 412345678901. Not you, https://kotak.com/KBANKT/Fraud")),
        "-250.0 'Rahul Sharma' ref=412345678901 ac=1234 SMS");
    // Salary credit
    expect(
        describe(parse(
            "Your a/c XX1234 is credited with INR 85,000.00 by ACME PVT LTD on 01-12-26. Avl Bal INR 1,02,000.00")),
        "+85000.0 'Acme Pvt Ltd' ref=null ac=1234 SMS");
    // Card spend
    expect(
        describe(parse(
            "INR 1,250.00 spent on HDFC Bank Card x9876 at AMAZON on 2026-12-15:10:22:01. Not you? Call 18002586161")),
        "-1250.0 'Amazon' ref=null ac=9876 SMS");
  });

  test('not payments', () {
    expect(
        describe(parse(
            "123456 is your OTP for a txn of Rs 500 at Swiggy. Do not share")),
        "ignored");
    expect(describe(parse("Rahul has requested ₹500 from you on Google Pay")),
        "ignored");
    expect(
        describe(parse("Your payment of Rs 500 to Swiggy failed")), "ignored");
    expect(
        describe(parse(
            "Rs 1,499 will be debited on 20-12-26 for your Netflix mandate")),
        "ignored");
    expect(describe(parse("Credit card bill of Rs 12,000 is due on 20 Dec")),
        "ignored");
    expect(describe(parse("Your order of 3 items has shipped")), "ignored");
    expect(describe(parse("Rs 500 off on your next order")), "ignored");
  });

  test('a payment notified by the UPI app and the bank shows once', () {
    CapturedPayment app = parse("Paid ₹500 to Swiggy",
        package: "com.phonepe.app", time: DateTime(2026, 12, 15, 12, 0))!;
    CapturedPayment sms = parse(
        "Sent Rs.500.00 From HDFC Bank A/C x1234 To VPA swiggy@icici On 15/12/26 Ref 412345678901",
        time: DateTime(2026, 12, 15, 12, 1))!;
    CapturedPayment later = parse("Paid ₹500 to Swiggy",
        package: "com.phonepe.app", time: DateTime(2026, 12, 15, 20, 0))!;
    List<CapturedPayment> result = dedupeCapturedPayments([sms, later, app]);
    expect(result.length, 2);
    expect(result.first.ids.length, 2);
    expect(result.first.payee, "Swiggy");
    expect(result.first.reference, "412345678901");
    expect(result.first.accountHint, "1234");
    // Same reference number, even far apart
    CapturedPayment a = parse("Sent Rs.80.00 To TEA STALL Ref 999999999",
        time: DateTime(2026, 12, 15, 9))!;
    CapturedPayment b = parse("Paid ₹80 to Tea Stall UPI Ref 999999999",
        package: "net.one97.paytm", time: DateTime(2026, 12, 15, 9, 30))!;
    expect(dedupeCapturedPayments([a, b]).length, 1);
    // An SMS notification reposted when the conversation updates
    CapturedPayment first = parse("Sent Rs.120.00 To CHAI POINT On 15/12/26",
        time: DateTime(2026, 12, 15, 10, 0))!;
    CapturedPayment again = parse(
        "Sent Rs.120.00 To CHAI POINT On 15/12/26 + 1 more message",
        time: DateTime(2026, 12, 15, 10, 1))!;
    expect(dedupeCapturedPayments([first, again]).length, 1);
    // Two different shops, same amount, same minute: both kept
    CapturedPayment other = parse("Sent Rs.120.00 To BOOK STALL On 15/12/26",
        time: DateTime(2026, 12, 15, 10, 1))!;
    expect(dedupeCapturedPayments([first, other]).length, 2);
    // Two reference numbers are two payments, even at the same time
    CapturedPayment ref1 = parse("Sent Rs.50.00 To CANTEEN Ref 111111111",
        time: DateTime(2026, 12, 15, 13, 0))!;
    CapturedPayment ref2 = parse("Paid ₹50 to Canteen UPI Ref 222222222",
        package: "net.one97.paytm", time: DateTime(2026, 12, 15, 13, 1))!;
    expect(dedupeCapturedPayments([ref1, ref2]).length, 2);
    // Another app, same amount and minute, but a different payee
    CapturedPayment cab = parse("Paid ₹300 to Uber",
        package: "com.phonepe.app", time: DateTime(2026, 12, 15, 14, 0))!;
    CapturedPayment dinner = parse("Sent Rs.300.00 To DOMINOS PIZZA",
        time: DateTime(2026, 12, 15, 14, 1))!;
    expect(dedupeCapturedPayments([cab, dinner]).length, 2);
  });

  test('a later copy of a handled payment stays handled', () {
    CapturedPayment app = parse("Paid ₹450 to Swiggy",
        package: "com.phonepe.app", time: DateTime(2026, 12, 16, 12, 0))!;
    CapturedPayment sms = parse(
        "Sent Rs.450.00 From HDFC Bank A/C x1234 To VPA swiggy@icici On 16/12/26",
        time: DateTime(2026, 12, 16, 12, 1))!;
    CapturedPayment other = parse("Paid ₹90 to Chai Point",
        package: "com.phonepe.app", time: DateTime(2026, 12, 16, 12, 2))!;
    // The app's notice was added; the bank SMS came after
    var result = pendingCapturedPayments([app, sms, other], {...app.ids});
    expect(result.pending.map((p) => p.payee).toList(), ["Chai Point"]);
    expect(result.newlyHandled, sms.ids);
    // Nothing handled: both copies are one payment to review
    expect(pendingCapturedPayments([app, sms, other], {}).pending.length, 2);
  });

  test('money paid to you is income', () {
    expect(
        describe(parse("Rahul Sharma paid you ₹500",
            package: "com.google.android.apps.nbu.paisa.user")),
        "+500.0 'Rahul Sharma' ref=null ac=null Google Pay");
    expect(
        describe(parse("Aman Verma has sent you ₹1,000",
            package: "com.phonepe.app")),
        "+1000.0 'Aman Verma' ref=null ac=null PhonePe");
    // The app's name in the title isn't part of the payer's name
    expect(describe(parse("Rahul Sharma paid you Rs.600", title: "PhonePe")),
        "+600.0 'Rahul Sharma' ref=null ac=null SMS");
    // Still a payment when you paid
    expect(describe(parse("You paid ₹40 to Metro", package: "com.phonepe.app")),
        "-40.0 'Metro' ref=null ac=null PhonePe");
  });

  test('queue entries from the Android service', () {
    CapturedNotification? n = CapturedNotification.fromJson({
      "id": "x",
      "package": "com.phonepe.app",
      "title": "Paid ₹500",
      "text": "to Swiggy",
      "time": 1797300000000,
    });
    expect(n!.time.millisecondsSinceEpoch, 1797300000000);
    expect(CapturedNotification.fromJson({"id": "x"}), null);
  });
}
