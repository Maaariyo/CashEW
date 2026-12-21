import 'package:budget/struct/widgetSummary.dart';
import 'package:flutter_test/flutter_test.dart';

WidgetSpend spend(DateTime date, double amount, String title,
        {bool income = false}) =>
    WidgetSpend(date: date, amount: amount, income: income, title: title);

void main() {
  test('weeks start on the chosen day', () {
    // Monday 21 December 2026
    DateTime monday = DateTime(2026, 12, 21, 15);
    expect(startOfWeek(monday, 1), DateTime(2026, 12, 21));
    expect(startOfWeek(monday, 0), DateTime(2026, 12, 20));
    expect(startOfWeek(DateTime(2026, 12, 27, 9), 1), DateTime(2026, 12, 21));
    expect(startOfWeek(DateTime(2026, 12, 27, 9), 0), DateTime(2026, 12, 27));
    // Saturday weeks
    expect(startOfWeek(monday, 6), DateTime(2026, 12, 19));
    // A week that started last month
    expect(summaryRangeStart(DateTime(2026, 12, 2), 1), DateTime(2026, 11, 30));
    expect(summaryRangeStart(DateTime(2026, 12, 20), 1), DateTime(2026, 12, 1));
  });

  test('today, this week and this month', () {
    DateTime now = DateTime(2026, 12, 21, 18, 30);
    SpendingSummary summary = buildSpendingSummary([
      spend(DateTime(2026, 12, 21, 9), 120, "Chai and breakfast"),
      spend(DateTime(2026, 12, 21, 13), 450, "Swiggy"),
      spend(DateTime(2026, 12, 21, 17), 85000, "Salary", income: true),
      spend(DateTime(2026, 12, 21, 23, 59), 200, "Cab home"),
      spend(DateTime(2026, 12, 20, 20), 1000, "Dinner"),
      spend(DateTime(2026, 12, 2), 3000, "Rent share"),
      spend(DateTime(2026, 11, 30), 999, "Last month"),
      // Tomorrow doesn't count
      spend(DateTime(2026, 12, 22, 0, 1), 5000, "Tomorrow"),
    ], now: now, firstWeekday: 1);
    expect(summary.todaySpent, 770);
    expect(summary.todayIncome, 85000);
    expect(summary.todayCount, 4);
    // Week from Monday 21st
    expect(summary.weekSpent, 770);
    expect(summary.monthSpent, 770 + 1000 + 3000);
    expect(summary.latestToday.map((s) => s.title).toList(),
        ["Cab home", "Salary", "Swiggy"]);
    expect(summary.day, DateTime(2026, 12, 21));
    // Sunday weeks include yesterday
    expect(
        buildSpendingSummary([
          spend(DateTime(2026, 12, 21, 9), 120, "Chai"),
          spend(DateTime(2026, 12, 20, 20), 1000, "Dinner"),
        ], now: now, firstWeekday: 0)
            .weekSpent,
        1120);
    expect(widgetDayKey(DateTime(2026, 1, 5)), "2026-01-05");
  });

  test('nothing yet today', () {
    SpendingSummary summary =
        buildSpendingSummary([], now: DateTime(2026, 12, 21), firstWeekday: 1);
    expect(summary.todaySpent, 0);
    expect(summary.latestToday, isEmpty);
  });

  test('trip progress', () {
    TripWidgetNumbers trip = tripWidgetNumbers(
      spent: 7670,
      budget: 25000,
      start: DateTime(2026, 12, 20),
      end: DateTime(2026, 12, 26),
      now: DateTime(2026, 12, 21, 10),
    );
    expect(trip.days, 7);
    expect(trip.dayNumber, 2);
    expect(trip.daysLeft, 6);
    expect(trip.left, 17330);
    expect(trip.perDayLeft.round(), 2888);
    expect(trip.progress, closeTo(0.3068, 0.001));
    // Over budget: nothing left per day
    expect(
        tripWidgetNumbers(
                spent: 30000,
                budget: 25000,
                start: DateTime(2026, 12, 20),
                end: DateTime(2026, 12, 26),
                now: DateTime(2026, 12, 26))
            .perDayLeft,
        0);
  });
}
