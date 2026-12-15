import 'package:budget/struct/tripSummary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('totals per day and per category', () {
    TripSummaryNumbers s = buildTripSummary(
      [
        TripSpend(
            date: DateTime(2026, 12, 15, 9), amount: 3200, category: "Travel"),
        TripSpend(
            date: DateTime(2026, 12, 15, 20), amount: 600, category: "Dining"),
        TripSpend(
            date: DateTime(2026, 12, 17, 13), amount: 420, category: "Dining"),
      ],
      start: DateTime(2026, 12, 15),
      end: DateTime(2026, 12, 21, 23, 59),
      now: DateTime(2026, 12, 17, 18),
    );
    expect(s.total, 4220);
    expect(s.byCategory.map((e) => "${e.key} ${e.value}").toList(),
        ["Travel 3200.0", "Dining 1020.0"]);
    // 15th, 16th (nothing) and 17th
    expect(s.byDay.map((e) => e.value).toList(), [3800, 0, 420]);
    expect(s.days, 3);
    expect(s.perDay, closeTo(4220 / 3, 1e-9));
    expect(s.count, 3);
  });

  test('a finished trip covers all its days, an empty one has one day', () {
    TripSummaryNumbers done = buildTripSummary([],
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 4, 23, 59),
        now: DateTime(2026, 12, 1));
    expect(done.days, 4);
    expect(done.total, 0);
    TripSummaryNumbers future = buildTripSummary([],
        start: DateTime(2027, 1, 10),
        end: DateTime(2027, 1, 17),
        now: DateTime(2026, 12, 15));
    expect(future.days, 1);
    expect(future.perDay, 0);
  });
}
