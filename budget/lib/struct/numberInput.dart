// Reads a number typed by hand, whatever the phone's number format: "12,50"
// is 12.5 where the decimal separator is a comma, and "1,299" or "1.299" is
// a thousand-something where it is used as a thousands separator.
//
// - With both "," and ".", the last one is the decimal separator.
// - One kind used more than once ("1,50,000") separates thousands.
// - Used once: the phone's decimal separator is a decimal point, and the
//   other one is too, unless exactly 3 digits follow it ("1,299").
//
// Pure Dart so it can be unit tested.
double? parseTypedNumber(String text, {String decimalSeparator = "."}) {
  String value = text.trim().replaceAll(RegExp(r'[\s  ]'), "");
  if (value.isEmpty) return null;
  int lastComma = value.lastIndexOf(",");
  int lastDot = value.lastIndexOf(".");
  String? decimal;
  if (lastComma >= 0 && lastDot >= 0) {
    decimal = lastComma > lastDot ? "," : ".";
  } else if (lastComma >= 0 || lastDot >= 0) {
    String separator = lastComma >= 0 ? "," : ".";
    int count = separator.allMatches(value).length;
    int digitsAfter = value.length - value.lastIndexOf(separator) - 1;
    if (count == 1 && (separator == decimalSeparator || digitsAfter != 3))
      decimal = separator;
  }
  String thousands = decimal == "," ? "." : ",";
  if (decimal == null) {
    value = value.replaceAll(",", "").replaceAll(".", "");
  } else {
    value = value.replaceAll(thousands, "").replaceAll(decimal, ".");
  }
  return double.tryParse(value);
}
