import 'package:budget/struct/captureRules.dart';
import 'package:budget/struct/paymentCapture.dart';
import 'package:flutter_test/flutter_test.dart';

CapturedPayment payment(String payee,
        {bool income = false, String? account, double amount = 100}) =>
    CapturedPayment(
      ids: [payee],
      amount: amount,
      income: income,
      payee: payee,
      time: DateTime(2026, 12, 16, 12),
      source: "PhonePe",
      reference: null,
      accountHint: account,
    );

void main() {
  test('payee and account matching', () {
    CaptureRule swiggy = CaptureRule(
        id: "1", payeeContains: "swiggy", categoryPk: "food", autoAdd: true);
    expect(swiggy.matches(payment("SWIGGY LIMITED")), true);
    expect(swiggy.matches(payment("Swiggy")), true);
    expect(swiggy.matches(payment("Zomato")), false);
    // Spaces and dots don't matter
    expect(
        CaptureRule(id: "2", payeeContains: "Tea Stall")
            .matches(payment("TEA-STALL")),
        true);

    CaptureRule card =
        CaptureRule(id: "3", accountEndsWith: "1234", walletPk: "hdfc");
    expect(card.matches(payment("Uber", account: "1234")), true);
    expect(card.matches(payment("Uber", account: "XX1234")), true);
    expect(card.matches(payment("Uber", account: "5678")), false);
    expect(card.matches(payment("Uber")), false);

    // Direction
    CaptureRule salary = CaptureRule(
        id: "4", payeeContains: "acme", income: true, categoryPk: "salary");
    expect(salary.matches(payment("Acme Pvt Ltd", income: true)), true);
    expect(salary.matches(payment("Acme Pvt Ltd")), false);

    // Payees in any script
    CaptureRule hindi =
        CaptureRule(id: "6", payeeContains: "राहुल", accountEndsWith: "1234");
    expect(hindi.isUsable, true);
    expect(hindi.matches(payment("राहुल शर्मा", account: "1234")), true);
    expect(hindi.matches(payment("Swiggy", account: "1234")), false);
    // A rule with nothing to match never matches
    expect(CaptureRule(id: "5", categoryPk: "x").matches(payment("Anything")),
        false);
  });

  test('rules combine, the most specific first', () {
    List<CaptureRule> rules = [
      CaptureRule(id: "card", accountEndsWith: "1234", walletPk: "hdfc"),
      CaptureRule(id: "food", payeeContains: "swiggy", categoryPk: "food"),
      CaptureRule(
          id: "instamart",
          payeeContains: "swiggy instamart",
          categoryPk: "groceries",
          title: "Groceries",
          autoAdd: true),
    ];
    CaptureRuleResult result =
        applyCaptureRules(rules, payment("SWIGGY INSTAMART", account: "1234"));
    expect(result.categoryPk, "groceries");
    expect(result.walletPk, "hdfc");
    expect(result.title, "Groceries");
    expect(result.autoAdd, true);
    expect(result.ruleIds.first, "instamart");

    CaptureRuleResult food = applyCaptureRules(rules, payment("Swiggy"));
    expect(food.categoryPk, "food");
    expect(food.walletPk, null);
    expect(food.autoAdd, false);

    // Auto-add needs a category
    CaptureRuleResult walletOnly = applyCaptureRules([
      CaptureRule(
          id: "c", accountEndsWith: "1234", walletPk: "hdfc", autoAdd: true)
    ], payment("Uber", account: "1234"));
    expect(walletOnly.walletPk, "hdfc");
    expect(walletOnly.autoAdd, false);

    expect(applyCaptureRules(rules, payment("Ola")).isEmpty, true);
  });

  test('rules survive a round trip through settings', () {
    CaptureRule rule = CaptureRule(
        id: "1",
        payeeContains: "Swiggy",
        accountEndsWith: "1234",
        income: false,
        categoryPk: "food",
        subCategoryPk: "delivery",
        walletPk: "hdfc",
        title: "Food delivery",
        autoAdd: true);
    CaptureRule back = captureRulesFromJson([rule.toJson(), "junk", {}]).single;
    expect(back.toJson(), rule.toJson());
    expect(back.copyWith(income: () => null).income, null);
  });

  test('suggested payee for a new rule', () {
    expect(suggestedRulePayee("SWIGGY LIMITED"), "SWIGGY");
    expect(suggestedRulePayee("Acme Technologies Pvt Ltd"), "Acme");
    expect(suggestedRulePayee("Rahul Sharma"), "Rahul Sharma");
  });
}
