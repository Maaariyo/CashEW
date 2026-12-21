// What the home screen widgets show: today's spending, this week and month,
// the latest of today's transactions. Pure Dart, no Flutter.

class WidgetSpend {
  WidgetSpend({
    required this.date,
    required this.amount,
    required this.income,
    required this.title,
  });
  final DateTime date;
  // Positive, in the primary currency
  final double amount;
  final bool income;
  final String title;
}

class SpendingSummary {
  SpendingSummary({
    required this.day,
    required this.weekStart,
    required this.todaySpent,
    required this.todayIncome,
    required this.todayCount,
    required this.weekSpent,
    required this.monthSpent,
    required this.latestToday,
  });
  // Midnight of today, and of the first day of this week
  final DateTime day;
  final DateTime weekStart;
  final double todaySpent;
  final double todayIncome;
  // Expenses and income today
  final int todayCount;
  final double weekSpent;
  final double monthSpent;
  // Newest first, at most 3
  final List<WidgetSpend> latestToday;
}

DateTime _midnight(DateTime d) => DateTime(d.year, d.month, d.day);

// firstWeekday: 0 Sunday, 1 Monday … 6 Saturday (like MaterialLocalizations)
DateTime startOfWeek(DateTime now, int firstWeekday) {
  DateTime day = _midnight(now);
  int back = (day.weekday % 7 - firstWeekday + 7) % 7;
  return DateTime(day.year, day.month, day.day - back);
}

// The first day the summary needs transactions from
DateTime summaryRangeStart(DateTime now, int firstWeekday) {
  DateTime week = startOfWeek(now, firstWeekday);
  DateTime month = DateTime(now.year, now.month, 1);
  return week.isBefore(month) ? week : month;
}

SpendingSummary buildSpendingSummary(
  List<WidgetSpend> spends, {
  required DateTime now,
  required int firstWeekday,
}) {
  DateTime today = _midnight(now);
  DateTime tomorrow = DateTime(today.year, today.month, today.day + 1);
  DateTime week = startOfWeek(now, firstWeekday);
  DateTime month = DateTime(now.year, now.month, 1);
  double todaySpent = 0, todayIncome = 0, weekSpent = 0, monthSpent = 0;
  int todayCount = 0;
  List<WidgetSpend> todays = [];
  for (WidgetSpend spend in spends) {
    // Later today counts, tomorrow doesn't
    if (!spend.date.isBefore(tomorrow)) continue;
    bool isToday = !spend.date.isBefore(today);
    if (isToday) {
      todayCount++;
      todays.add(spend);
      if (spend.income) {
        todayIncome += spend.amount;
      } else {
        todaySpent += spend.amount;
      }
    }
    if (spend.income) continue;
    if (!spend.date.isBefore(week)) weekSpent += spend.amount;
    if (!spend.date.isBefore(month)) monthSpent += spend.amount;
  }
  todays.sort((a, b) => b.date.compareTo(a.date));
  return SpendingSummary(
    day: today,
    weekStart: week,
    todaySpent: todaySpent,
    todayIncome: todayIncome,
    todayCount: todayCount,
    weekSpent: weekSpent,
    monthSpent: monthSpent,
    latestToday: todays.take(3).toList(),
  );
}

// "2026-12-21": how the widgets compare days without time zones
String widgetDayKey(DateTime d) =>
    "${d.year.toString().padLeft(4, "0")}-${d.month.toString().padLeft(2, "0")}-${d.day.toString().padLeft(2, "0")}";

// Trip progress for the trip widget
class TripWidgetNumbers {
  TripWidgetNumbers({
    required this.spent,
    required this.budget,
    required this.dayNumber,
    required this.days,
  });
  final double spent;
  final double budget;
  // Day 2 of 7
  final int dayNumber;
  final int days;

  double get left => budget - spent;
  // 0..1, more than 1 when over budget
  double get progress => budget <= 0 ? 0 : spent / budget;
  int get daysLeft => days - dayNumber + 1;
  // What can still be spent each remaining day, today included
  double get perDayLeft => daysLeft <= 0 ? 0 : (left > 0 ? left / daysLeft : 0);
}

TripWidgetNumbers tripWidgetNumbers({
  required double spent,
  required double budget,
  required DateTime start,
  required DateTime end,
  required DateTime now,
}) {
  DateTime first = _midnight(start);
  DateTime last = _midnight(end);
  int days = last.difference(first).inDays + 1;
  int dayNumber = _midnight(now).difference(first).inDays + 1;
  return TripWidgetNumbers(
    spent: spent,
    budget: budget,
    dayNumber: dayNumber.clamp(1, days < 1 ? 1 : days),
    days: days < 1 ? 1 : days,
  );
}
