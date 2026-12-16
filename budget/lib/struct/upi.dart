// UPI payment links (NPCI's upi://pay deep link), to pay a friend from any
// UPI app or ask them to pay you. Pure Dart, no Flutter.

// name@handle: 2-256 letters, digits, dots, hyphens or underscores, then a
// bank or app handle of letters (okaxis, ybl, paytm, oksbi…)
final RegExp _upiId =
    RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z][a-zA-Z0-9]{1,63}$');

String normalizeUpiId(String text) => text.trim().toLowerCase();

bool isValidUpiId(String text) => _upiId.hasMatch(normalizeUpiId(text));

// "aarav.mehta@okaxis" -> "Aarav Mehta"; "" for numbers like 98765@ybl
String upiIdDisplayName(String upiId) => normalizeUpiId(upiId)
    .split("@")
    .first
    .split(RegExp(r'[._\-]+'))
    .where((w) => w != "" && !RegExp(r'^[0-9]+$').hasMatch(w))
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(" ");

// UPI is rupees only
bool isUpiCurrency(String? currency) => (currency ?? "").toLowerCase() == "inr";

// "500" -> "500.00": UPI apps expect two decimals
String upiAmount(double amount) => amount.toStringAsFixed(2);

// Notes longer than about 50 characters are cut by some apps
String _shortNote(String note) {
  String clean = note.replaceAll(RegExp(r'\s+'), " ").trim();
  return clean.length <= 50 ? clean : clean.substring(0, 49).trimRight() + "…";
}

// Spaces as %20, not "+", which some UPI apps show literally
String _encode(String value) => Uri.encodeComponent(value);

// upi://pay?pa=riya@okaxis&pn=Riya&am=600.00&cu=INR&tn=Goa%20trip
String buildUpiPayLink({
  required String upiId,
  required String name,
  double? amount,
  String note = "",
}) {
  List<String> parts = [
    // "@" stays as is, like in printed UPI QR codes
    "pa=" + _encode(normalizeUpiId(upiId)).replaceAll("%40", "@"),
    if (name.trim() != "") "pn=" + _encode(name.trim()),
    if (amount != null && amount > 0) "am=" + upiAmount(amount),
    "cu=INR",
    if (_shortNote(note) != "") "tn=" + _encode(_shortNote(note)),
  ];
  return "upi://pay?" + parts.join("&");
}
