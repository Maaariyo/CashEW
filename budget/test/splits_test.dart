import 'package:budget/struct/splits.dart';
import 'package:flutter_test/flutter_test.dart';

List<SplitParticipant> people(List<String> ids, [List<double>? values]) => [
      for (int i = 0; i < ids.length; i++)
        SplitParticipant(ids[i], value: values?[i] ?? 0)
    ];

double sum(Map<String, double> shares) =>
    shares.values.fold(0.0, (a, b) => a + b);

void main() {
  group('splitting', () {
    test('equally, with leftover cents going to the first people', () {
      SplitResult result = splitExpense(
        total: 100,
        method: SplitMethod.equally,
        participants: people([splitMeId, "riya", "aman"]),
      );
      expect(result.shares, {splitMeId: 33.34, "riya": 33.33, "aman": 33.33});
      expect(sum(result.shares), closeTo(100, 1e-9));
    });

    test('exact amounts must add up to the total', () {
      expect(
        splitExpense(
          total: 900,
          method: SplitMethod.exact,
          participants: people([splitMeId, "riya"], [400, 500]),
        ).shares,
        {splitMeId: 400, "riya": 500},
      );
      expect(
        splitExpense(
          total: 900,
          method: SplitMethod.exact,
          participants: people([splitMeId, "riya"], [400, 400]),
        ).error,
        "100 left to assign",
      );
      expect(
        splitExpense(
          total: 900,
          method: SplitMethod.exact,
          participants: people([splitMeId, "riya"], [400, 600.5]),
        ).error,
        "100.5 over the total",
      );
    });

    test('percentages must add up to 100', () {
      SplitResult result = splitExpense(
        total: 999,
        method: SplitMethod.percent,
        participants: people([splitMeId, "riya", "aman"], [50, 25, 25]),
      );
      expect(result.shares, {splitMeId: 499.5, "riya": 249.75, "aman": 249.75});
      expect(
        splitExpense(
          total: 100,
          method: SplitMethod.percent,
          participants: people([splitMeId, "riya"], [50, 40]),
        ).error,
        "Percentages add up to 90%, not 100%",
      );
    });

    test('shares, with exact cents', () {
      SplitResult result = splitExpense(
        total: 10,
        method: SplitMethod.shares,
        participants: people([splitMeId, "riya", "aman"], [1, 1, 1]),
      );
      expect(sum(result.shares), closeTo(10, 1e-9));
      expect(result.shares[splitMeId], 3.34);
      expect(
        splitExpense(
          total: 1200,
          method: SplitMethod.shares,
          participants: people([splitMeId, "riya"], [2, 1]),
        ).shares,
        {splitMeId: 800, "riya": 400},
      );
    });

    test('invalid input', () {
      expect(
          splitExpense(
              total: 0,
              method: SplitMethod.equally,
              participants: people([splitMeId])).isValid,
          false);
      expect(
          splitExpense(total: 10, method: SplitMethod.equally, participants: [])
              .isValid,
          false);
      expect(
          splitExpense(
              total: 10,
              method: SplitMethod.shares,
              participants: people([splitMeId, "riya"], [0, 0])).error,
          "Give at least one person a share");
    });

    test('currencies without decimals', () {
      SplitResult result = splitExpense(
        total: 1000,
        method: SplitMethod.equally,
        participants: people([splitMeId, "riya", "aman"]),
        decimals: 0,
      );
      expect(result.shares, {splitMeId: 334, "riya": 333, "aman": 333});
    });
  });

  group('what gets recorded', () {
    test('you paid: friends owe you their shares', () {
      SplitPlan plan = planSplit(
        payerId: splitMeId,
        shares: {splitMeId: 300, "riya": 300, "aman": 300},
      );
      expect(plan.myShare, 300);
      expect(plan.friendAmounts, {"riya": -300, "aman": -300});
    });

    test('you paid for others only', () {
      SplitPlan plan =
          planSplit(payerId: splitMeId, shares: {"riya": 450, "aman": 450});
      expect(plan.myShare, 0);
      expect(plan.friendAmounts, {"riya": -450, "aman": -450});
    });

    test('a friend paid: you owe them your share only', () {
      SplitPlan plan = planSplit(
        payerId: "riya",
        shares: {splitMeId: 300, "riya": 300, "aman": 300},
      );
      expect(plan.myShare, 300);
      expect(plan.friendAmounts, {"riya": 300});
    });

    test('a friend paid for others: nothing changes for you', () {
      SplitPlan plan =
          planSplit(payerId: "riya", shares: {"riya": 450, "aman": 450});
      expect(plan.isEmpty, true);
    });
  });

  test('overall balances', () {
    FriendBalances balances = totalBalances([-300, 120, 0, -50]);
    expect(balances.owedToYou, 350);
    expect(balances.youOwe, 120);
    expect(balances.net, 230);
  });

  test('typed names match friends by full name or a unique first name', () {
    Map<String, String> friends = {
      "a": "Riya Sharma",
      "b": "Aman",
      "c": "Riya Kapoor",
      "d": "aman",
    };
    Map<String, String?> matched = matchFriendNames(
        ["riya sharma", "RIYA", "Neha", "Riya  Kapoor", "aman"], friends);
    expect(matched["riya sharma"], "a");
    // Two Riyas, so a first name alone is ambiguous
    expect(matched["RIYA"], null);
    expect(matched["Neha"], null);
    expect(matched["Riya  Kapoor"], "c");
    // Two friends both called Aman
    expect(matched["aman"], null);
    expect(matchFriendNames(["kapoor"], friends)["kapoor"], null);
    expect(matchFriendNames(["sam"], {"x": "Sam Lee"})["sam"], "x");
  });
}
