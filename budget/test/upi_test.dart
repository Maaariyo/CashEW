import 'package:budget/struct/upi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UPI IDs', () {
    expect(isValidUpiId("rahul.sharma@okaxis"), true);
    expect(isValidUpiId(" Riya_99@YBL "), true);
    expect(isValidUpiId("9876543210@paytm"), true);
    expect(isValidUpiId("rahul"), false);
    expect(isValidUpiId("rahul@"), false);
    expect(isValidUpiId("@okaxis"), false);
    expect(isValidUpiId("rahul@ok axis"), false);
    expect(isValidUpiId("rahul@1bank"), false);
    expect(normalizeUpiId(" Riya_99@YBL "), "riya_99@ybl");
  });

  test('pay links', () {
    expect(
        buildUpiPayLink(
            upiId: "Riya@okaxis",
            name: "Riya Sharma",
            amount: 600,
            note: "Goa trip"),
        "upi://pay?pa=riya@okaxis&pn=Riya%20Sharma&am=600.00&cu=INR&tn=Goa%20trip");
    // No amount: the payer types it
    expect(buildUpiPayLink(upiId: "me@ybl", name: ""),
        "upi://pay?pa=me@ybl&cu=INR");
    expect(upiAmount(1234.5), "1234.50");
    // Long notes are shortened, symbols encoded
    String link = buildUpiPayLink(
        upiId: "a@ybl",
        name: "A & B",
        amount: 10,
        note: "Dinner at the beach shack & drinks & the taxi back to the hotel");
    expect(link.contains("pn=A%20%26%20B"), true);
    expect(Uri.decodeComponent(link.split("tn=").last).length, 50);
  });

  test('a name from the UPI ID', () {
    expect(upiIdDisplayName("aarav.mehta@okaxis"), "Aarav Mehta");
    expect(upiIdDisplayName("riya_99@ybl"), "Riya");
    expect(upiIdDisplayName("9876543210@paytm"), "");
  });

  test('rupees only', () {
    expect(isUpiCurrency("inr"), true);
    expect(isUpiCurrency("INR"), true);
    expect(isUpiCurrency("usd"), false);
    expect(isUpiCurrency(null), false);
  });
}
