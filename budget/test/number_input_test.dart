import 'package:budget/struct/numberInput.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decimal point phones', () {
    expect(parseTypedNumber("12.50"), 12.5);
    expect(parseTypedNumber("1,299"), 1299);
    expect(parseTypedNumber("1,50,000"), 150000);
    expect(parseTypedNumber("1,234.56"), 1234.56);
    expect(parseTypedNumber("12,5"), 12.5);
    expect(parseTypedNumber(" 300 "), 300);
    expect(parseTypedNumber(""), null);
    expect(parseTypedNumber("abc"), null);
  });

  test('decimal comma phones', () {
    double? parse(String text) => parseTypedNumber(text, decimalSeparator: ",");
    expect(parse("12,50"), 12.5);
    expect(parse("1.299"), 1299);
    expect(parse("1.234,56"), 1234.56);
    expect(parse("12.50"), 12.5);
    expect(parse("1.000.000"), 1000000);
    expect(parse("0,005"), 0.005);
    expect(parse("1 234,5"), 1234.5);
  });
}
