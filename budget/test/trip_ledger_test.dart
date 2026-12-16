import 'package:budget/struct/tripLedger.dart';
import 'package:flutter_test/flutter_test.dart';

TripLedgerEntry expense(String payer, Map<String, double> shares,
        {bool settlement = false}) =>
    TripLedgerEntry(
      id: "${payer}${shares.hashCode}",
      date: DateTime(2026, 12, 15),
      title: "x",
      payerId: payer,
      shares: shares,
      settlement: settlement,
    );

void main() {
  test('net balances add up to zero', () {
    Map<String, double> net = tripNetBalances([
      // You paid dinner 1800, split three ways
      expense("me", {"me": 600, "riya": 600, "aman": 600}),
      // Aman paid the bike rental 900, split three ways
      expense("aman", {"me": 300, "riya": 300, "aman": 300}),
    ]);
    expect(net["me"], 900); // paid 1800, share 900
    expect(net["aman"], 0); // paid 900, share 900
    expect(net["riya"], -900);
    expect(net.values.fold<double>(0, (a, b) => a + b), 0);
  });

  test('fewest payments settle the trip', () {
    Map<String, double> net = {"me": 900, "aman": 0, "riya": -900};
    List<TripTransfer> plan = settleTripTransfers(net);
    expect(plan.map((t) => t.toString()).toList(), ["riya -> me 900.0"]);

    // Four people: at most three payments
    Map<String, double> four = {"a": 50, "b": 30, "c": -60, "d": -20};
    List<TripTransfer> plan4 = settleTripTransfers(four);
    expect(plan4.length, lessThanOrEqualTo(3));
    Map<String, double> after = Map.of(four);
    for (TripTransfer t in plan4) {
      after[t.from] = after[t.from]! + t.amount;
      after[t.to] = after[t.to]! - t.amount;
    }
    expect(after.values.every((v) => v.abs() < 0.001), true);
  });

  test('a settlement moves money between members', () {
    List<TripLedgerEntry> entries = [
      expense("me", {"me": 600, "riya": 600, "aman": 600}),
      // Riya paid you back 600
      expense("riya", {"me": 600}, settlement: true),
    ];
    Map<String, double> net = tripNetBalances(entries);
    expect(net["me"], 600);
    expect(net["riya"], 0);
    expect(net["aman"], -600);
    expect(settleTripTransfers(net).single.toString(), "aman -> me 600.0");
  });

  test('cents stay exact', () {
    Map<String, double> net = tripNetBalances([
      expense("me", {"me": 33.33, "a": 33.33, "b": 33.34}),
    ]);
    expect(net["me"], 66.67);
    List<TripTransfer> plan = settleTripTransfers(net);
    expect(plan.fold<double>(0, (a, t) => a + t.amount), closeTo(66.67, 1e-9));
    expect(settleTripTransfers({"me": 0, "a": 0}), isEmpty);
  });

  test('entries survive a round trip through settings', () {
    TripLedgerEntry entry = TripLedgerEntry(
      id: "1",
      date: DateTime(2026, 12, 15, 20, 5),
      title: "Dinner",
      payerId: "aman",
      shares: {"me": 300, "aman": 300},
      transactionPks: ["t1", "t2"],
    );
    TripLedgerEntry back = TripLedgerEntry.fromJson(entry.toJson())!;
    expect(back.title, "Dinner");
    expect(back.date, DateTime(2026, 12, 15, 20, 5));
    expect(back.shares, {"me": 300.0, "aman": 300.0});
    expect(back.transactionPks, ["t1", "t2"]);
    expect(back.settlement, false);
    expect(TripLedgerEntry.fromJson({"id": 1}), null);
    expect(TripLedgerEntry.fromJson("nope"), null);
  });

  test('your part of the plan matches Friends, pairwise', () {
    List<TripLedgerEntry> entries = [
      // You pay 300 for you, a and b
      expense("me", {"me": 100, "a": 100, "b": 100}),
      // a pays 600 for everyone
      expense("a", {"me": 200, "a": 200, "b": 200}),
    ];
    List<String> plan = settleTripPlanStrings(entries);
    // Friends: you owe a 100, b owes you 100; b owes a 200 between them
    expect(plan, ["me -> a 100.0", "b -> me 100.0", "b -> a 200.0"]);

    // Paying a back clears it in the plan
    plan = settleTripPlanStrings([
      ...entries,
      expense("me", {"a": 100}, settlement: true),
    ]);
    expect(plan, ["b -> me 100.0", "b -> a 200.0"]);
  });

  test('friends owing each other are simplified', () {
    List<String> plan = settleTripPlanStrings([
      // a paid 300 for a, b, c; b paid 300 for a, b, c
      expense("a", {"a": 100, "b": 100, "c": 100}),
      expense("b", {"a": 100, "b": 100, "c": 100}),
    ]);
    // a and b are even with each other: c pays each 100
    expect(plan.length, 2);
    expect(plan.every((t) => t.startsWith("c -> ")), true);
  });

  test('converted entries keep their currency', () {
    TripLedgerEntry entry = TripLedgerEntry(
      id: "1",
      date: DateTime(2026, 12, 15),
      title: "Hotel",
      payerId: "me",
      shares: {"me": 50, "a": 50},
      currency: "eur",
    );
    TripLedgerEntry inInr = entry.converted(90);
    expect(inInr.shares, {"me": 4500.0, "a": 4500.0});
    expect(TripLedgerEntry.fromJson(entry.toJson())!.currency, "eur");
  });
}

List<String> settleTripPlanStrings(List<TripLedgerEntry> entries) =>
    tripSettlePlan(entries, meId: "me").map((t) => t.toString()).toList();
