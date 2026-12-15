// The numbers on a trip's shareable summary: total spent, per day and per
// category.
//
// Pure Dart so it can be unit tested.

class TripSpend {
  TripSpend({required this.date, required this.amount, required this.category});
  final DateTime date;
  // Spent, positive, in the primary currency
  final double amount;
  final String category;
}

class TripSummaryNumbers {
  TripSummaryNumbers({
    required this.total,
    required this.byCategory,
    required this.byDay,
    required this.days,
    required this.count,
  });
  final double total;
  // Largest first
  final List<MapEntry<String, double>> byCategory;
  // Every day of the trip so far, oldest first, including days with nothing
  final List<MapEntry<DateTime, double>> byDay;
  // Trip days so far (at least 1)
  final int days;
  final int count;

  double get perDay => days <= 0 ? 0 : total / days;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

// Days from the trip's start until its end or today, whichever is first
TripSummaryNumbers buildTripSummary(
  List<TripSpend> spends, {
  required DateTime start,
  required DateTime end,
  required DateTime now,
}) {
  DateTime first = _day(start);
  DateTime last = _day(now.isBefore(end) ? now : end);
  if (last.isBefore(first)) last = first;
  Map<String, double> categories = {};
  Map<DateTime, double> days = {};
  double total = 0;
  for (TripSpend spend in spends) {
    total += spend.amount;
    categories[spend.category] =
        (categories[spend.category] ?? 0) + spend.amount;
    DateTime day = _day(spend.date);
    days[day] = (days[day] ?? 0) + spend.amount;
    // Expenses dated after today still show
    if (day.isAfter(last)) last = day;
  }
  List<MapEntry<DateTime, double>> byDay = [];
  for (DateTime d = first;
      d.isAfter(last) == false;
      d = DateTime(d.year, d.month, d.day + 1)) {
    byDay.add(MapEntry(d, days[d] ?? 0));
  }
  return TripSummaryNumbers(
    total: total,
    byCategory: categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value)),
    byDay: byDay,
    days: byDay.length,
    count: spends.length,
  );
}
