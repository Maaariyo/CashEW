// Rules for captured payments: "Swiggy -> Food", "card ...1234 -> HDFC
// wallet", optionally added without asking. Pure Dart, no Flutter.
import 'package:budget/struct/paymentCapture.dart';

class CaptureRule {
  CaptureRule({
    required this.id,
    this.payeeContains = "",
    this.accountEndsWith = "",
    this.income,
    this.categoryPk,
    this.subCategoryPk,
    this.walletPk,
    this.title = "",
    this.autoAdd = false,
  });

  final String id;
  // Part of the payee's name, any case ("swiggy" matches "SWIGGY LIMITED")
  final String payeeContains;
  // Last digits of the account or card in the notification ("1234")
  final String accountEndsWith;
  // null: payments and money received
  final bool? income;
  final String? categoryPk;
  final String? subCategoryPk;
  final String? walletPk;
  // Instead of the payee's name, "" keeps it
  final String title;
  // Added without asking, when the rule also has a category
  final bool autoAdd;

  bool get isUsable =>
      _letters(payeeContains) != "" || _digits(accountEndsWith) != "";

  bool matches(CapturedPayment payment) {
    if (!isUsable) return false;
    if (income != null && income != payment.income) return false;
    String payee = _letters(payeeContains);
    if (payee != "" && !_letters(payment.payee).contains(payee)) return false;
    String account = _digits(accountEndsWith);
    if (account != "") {
      String hint = _digits(payment.accountHint ?? "");
      // "1234" and a/c "XX1234", or the rule's "34" against "1234"
      if (hint == "" || !(hint.endsWith(account) || account.endsWith(hint)))
        return false;
    }
    return true;
  }

  // Rules naming both payee and account first, then the longest payee
  int get _specificity =>
      (_letters(payeeContains) != "" ? 1000 : 0) +
      (_digits(accountEndsWith) != "" ? 500 : 0) +
      _letters(payeeContains).length;

  CaptureRule copyWith({
    String? payeeContains,
    String? accountEndsWith,
    bool? Function()? income,
    String? Function()? categoryPk,
    String? Function()? subCategoryPk,
    String? Function()? walletPk,
    String? title,
    bool? autoAdd,
  }) =>
      CaptureRule(
        id: id,
        payeeContains: payeeContains ?? this.payeeContains,
        accountEndsWith: accountEndsWith ?? this.accountEndsWith,
        income: income == null ? this.income : income(),
        categoryPk: categoryPk == null ? this.categoryPk : categoryPk(),
        subCategoryPk:
            subCategoryPk == null ? this.subCategoryPk : subCategoryPk(),
        walletPk: walletPk == null ? this.walletPk : walletPk(),
        title: title ?? this.title,
        autoAdd: autoAdd ?? this.autoAdd,
      );

  Map<String, dynamic> toJson() => {
        "id": id,
        "payee": payeeContains,
        "account": accountEndsWith,
        "income": income,
        "category": categoryPk,
        "subcategory": subCategoryPk,
        "wallet": walletPk,
        "title": title,
        "autoAdd": autoAdd,
      };

  static CaptureRule? fromJson(dynamic json) {
    if (json is! Map || json["id"] == null) return null;
    dynamic income = json["income"];
    return CaptureRule(
      id: json["id"].toString(),
      payeeContains: (json["payee"] ?? "").toString(),
      accountEndsWith: (json["account"] ?? "").toString(),
      income: income is bool ? income : null,
      categoryPk: json["category"]?.toString(),
      subCategoryPk: json["subcategory"]?.toString(),
      walletPk: json["wallet"]?.toString(),
      title: (json["title"] ?? "").toString(),
      autoAdd: json["autoAdd"] == true,
    );
  }
}

// Letters and digits of any script ("राहुल", "Swiggy"), lower case
String _letters(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), "");

String _digits(String text) => text.replaceAll(RegExp(r'[^0-9]'), "");

// What the matching rules say about a payment. Each field comes from the most
// specific rule that sets it, so "Swiggy -> Food" and "...1234 -> HDFC" both
// apply to a Swiggy payment from card 1234
class CaptureRuleResult {
  const CaptureRuleResult({
    this.categoryPk,
    this.subCategoryPk,
    this.walletPk,
    this.title,
    this.autoAdd = false,
    this.ruleIds = const [],
  });
  final String? categoryPk;
  final String? subCategoryPk;
  final String? walletPk;
  final String? title;
  final bool autoAdd;
  final List<String> ruleIds;

  bool get isEmpty => ruleIds.isEmpty;
}

CaptureRuleResult applyCaptureRules(
    List<CaptureRule> rules, CapturedPayment payment) {
  List<CaptureRule> matching = [
    for (CaptureRule rule in rules)
      if (rule.matches(payment)) rule
  ];
  if (matching.isEmpty) return CaptureRuleResult();
  // Stable: equally specific rules keep the order they were made in
  List<int> order = List.generate(matching.length, (i) => i)
    ..sort((a, b) {
      int bySpecificity =
          matching[b]._specificity.compareTo(matching[a]._specificity);
      return bySpecificity != 0 ? bySpecificity : a.compareTo(b);
    });
  List<CaptureRule> sorted = [for (int i in order) matching[i]];
  CaptureRule? categoryRule =
      sorted.where((r) => r.categoryPk != null).firstOrNull;
  CaptureRule? walletRule = sorted.where((r) => r.walletPk != null).firstOrNull;
  String? title = sorted.where((r) => r.title.trim() != "").firstOrNull?.title;
  return CaptureRuleResult(
    categoryPk: categoryRule?.categoryPk,
    subCategoryPk: categoryRule?.subCategoryPk,
    walletPk: walletRule?.walletPk,
    title: title?.trim(),
    // Only with a category, and only when a matching rule asks for it
    autoAdd: categoryRule != null && sorted.any((r) => r.autoAdd),
    ruleIds: [for (CaptureRule rule in sorted) rule.id],
  );
}

List<CaptureRule> captureRulesFromJson(dynamic json) => [
      if (json is List)
        for (dynamic item in json)
          if (CaptureRule.fromJson(item) != null) CaptureRule.fromJson(item)!
    ];

// The words of a payee that make a good rule: "SWIGGY LIMITED" -> "Swiggy"
String suggestedRulePayee(String payee) {
  List<String> words = payee
      .split(RegExp(r'\s+'))
      .where((w) => w.trim() != "")
      .where((w) => !RegExp(
              r'^(ltd|limited|pvt|private|llp|inc|india|technologies|services|the)\.?$',
              caseSensitive: false)
          .hasMatch(w))
      .toList();
  if (words.isEmpty) return payee.trim();
  return words.take(2).join(" ");
}
