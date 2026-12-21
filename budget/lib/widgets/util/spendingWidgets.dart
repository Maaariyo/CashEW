// Data for the home screen widgets added in Cashew - Wise (Android): Today,
// Trip and Friends. Saved with home_widget whenever transactions, trips or
// friends change, and when the app opens or goes to the background. The
// widgets themselves are drawn natively (android/.../SpendingWidgets.kt).
import 'dart:async';

import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/tripSummaryPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/friends.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:budget/struct/widgetSummary.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:provider/provider.dart';

const List<String> spendingWidgetProviders = [
  "QuickAddWidgetProvider",
  "TodayWidgetProvider",
  "TripWidgetProvider",
  "FriendsWidgetProvider",
];

// The widget classes keep the original Kotlin package, while the app's id
// changed (io.github.maaariyo.cashewew): by name alone the plugin looks in the
// wrong place and no widget is ever updated
Future updateHomeWidget(String provider) => HomeWidget.updateWidget(
      name: provider,
      qualifiedAndroidName: "com.budget.tracker_app." + provider,
    );

Future _save(String key, Object? value) async {
  if (value is int) {
    await HomeWidget.saveWidgetData<int>(key, value);
  } else if (value is bool) {
    await HomeWidget.saveWidgetData<bool>(key, value);
  } else {
    await HomeWidget.saveWidgetData<String>(key, value?.toString() ?? "");
  }
}

int _firstWeekday(BuildContext context) {
  int system = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  if (appStateSettings["firstDayOfWeek"] == -1) return system;
  return int.tryParse(appStateSettings["firstDayOfWeek"].toString()) ?? system;
}

String _count(int n, String one, String many) =>
    n.toString() + " " + (n == 1 ? one : many);

Future updateSpendingWidgets(BuildContext context) async {
  if (getPlatform(ignoreEmulation: true) != PlatformOS.isAndroid) return;
  AllWallets allWallets = Provider.of<AllWallets>(context, listen: false);
  String locale = context.locale.toString();
  int firstWeekday = _firstWeekday(context);
  String money(double amount) => convertToMoney(allWallets, amount);
  DateTime now = DateTime.now();

  // Today, this week, this month: paid expenses and income, not balance
  // corrections or transfers, not what friends owe (loans)
  Map<String, String> categoryNames = {
    for (TransactionCategory c in await database.getAllCategories())
      c.categoryPk: c.name
  };
  List<WidgetSpend> spends = [];
  for (Transaction t in await (database.select(database.transactions)
        ..where((t) =>
            t.dateCreated
                .isBiggerOrEqualValue(summaryRangeStart(now, firstWeekday)) &
            t.paid.equals(true)))
      .get()) {
    if (t.categoryFk == "0" || t.objectiveLoanFk != null) continue;
    double amount =
        t.amount * amountRatioToPrimaryCurrencyGivenPk(allWallets, t.walletFk);
    if (amount == 0) continue;
    spends.add(WidgetSpend(
      date: t.dateCreated,
      amount: amount.abs(),
      income: amount > 0,
      title: t.name.trim() != ""
          ? t.name.trim()
          : (categoryNames[t.categoryFk] ?? ""),
    ));
  }
  SpendingSummary summary =
      buildSpendingSummary(spends, now: now, firstWeekday: firstWeekday);
  await _save("today_day", widgetDayKey(summary.day));
  await _save("today_week_start", widgetDayKey(summary.weekStart));
  await _save("today_month_key", widgetDayKey(now).substring(0, 7));
  await _save("today_spent", money(summary.todaySpent));
  await _save("today_zero", money(0));
  await _save(
      "today_detail",
      summary.todayCount == 0
          ? "Nothing spent yet today"
          : _count(summary.todayCount, "transaction", "transactions") +
              (summary.todayIncome > 0
                  ? " • +" + money(summary.todayIncome) + " in"
                  : ""));
  await _save("today_week", money(summary.weekSpent));
  await _save("today_month", money(summary.monthSpent));
  await _save("today_month_label", DateFormat.MMMM(locale).format(now));
  await _save("today_items", summary.latestToday.length);
  for (int i = 0; i < 3; i++) {
    WidgetSpend? item =
        i < summary.latestToday.length ? summary.latestToday[i] : null;
    await _save("today_item_${i}_title", item?.title ?? "");
    await _save(
        "today_item_${i}_amount",
        item == null
            ? ""
            : (item.income ? "+" : "−") +
                money(item.amount).replaceAll("-", ""));
  }

  // The active Trek & Travel trip
  Budget? trip = await getActiveTrip();
  if (trip == null) {
    await _save("trip_active", false);
  } else {
    TripSummaryData data = await loadTripSummary(trip, allWallets);
    TripWidgetNumbers numbers = tripWidgetNumbers(
      spent: data.numbers.total,
      budget: budgetAmountToPrimaryCurrency(allWallets, trip),
      start: trip.startDate,
      end: trip.endDate,
      now: now,
    );
    await _save("trip_active", true);
    await _save("trip_end_day", widgetDayKey(trip.endDate));
    await _save("trip_name", trip.name);
    await _save("trip_spent", money(numbers.spent));
    await _save(
        "trip_left",
        numbers.left >= 0
            ? money(numbers.left) + " left of " + money(numbers.budget)
            : money(-numbers.left) + " over " + money(numbers.budget));
    // The widget works out "Day 2 of 7" itself; the amount a day is for today
    await _save("trip_start_day", widgetDayKey(trip.startDate));
    await _save("trip_days_total", numbers.days);
    await _save("trip_saved_day", widgetDayKey(now));
    await _save("trip_per_day",
        numbers.perDayLeft > 0 ? money(numbers.perDayLeft) : "");
    await _save("trip_progress",
        (numbers.progress * 100).round().clamp(0, 100).toInt());
    await _save("trip_over", numbers.left < 0);
  }

  // Friends: what you're owed and what you owe
  List<Objective> friends = await getFriends();
  Map<String, double> balances = await loadFriendBalances(allWallets, friends);
  double owed = 0, owe = 0;
  MapEntry<String, double>? biggest;
  for (MapEntry<String, double> balance in balances.entries) {
    if (balance.value < -0.004) owed += -balance.value;
    if (balance.value > 0.004) owe += balance.value;
    if (balance.value.abs() > 0.004 &&
        (biggest == null || balance.value.abs() > biggest.value.abs()))
      biggest = balance;
  }
  await _save("friends_owed", money(owed));
  await _save("friends_owe", money(owe));
  String? biggestName = biggest == null
      ? null
      : friends
          .where((f) => f.objectivePk == biggest!.key)
          .map((f) => f.name)
          .firstOrNull;
  await _save(
      "friends_detail",
      biggest == null || biggestName == null
          ? (friends.isEmpty
              ? "Add friends to split expenses"
              : "All settled up")
          : biggest.value < 0
              ? biggestName + " owes you " + money(-biggest.value)
              : "You owe " + biggestName + " " + money(biggest.value));

  for (String provider in spendingWidgetProviders) {
    await updateHomeWidget(provider);
  }
}

// Keeps the widgets up to date while the app runs: after changes to
// transactions, budgets (trips) or friends, and on opening and leaving
class RenderSpendingWidgets extends StatefulWidget {
  const RenderSpendingWidgets({super.key});

  @override
  State<RenderSpendingWidgets> createState() => _RenderSpendingWidgetsState();
}

class _RenderSpendingWidgetsState extends State<RenderSpendingWidgets>
    with WidgetsBindingObserver {
  StreamSubscription? changes;
  Timer? debounce;
  bool running = false;
  bool again = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    changes = database
        .tableUpdates(TableUpdateQuery.onAllTables([
          database.transactions,
          database.budgets,
          database.objectives,
          database.wallets,
        ]))
        .listen((_) => schedule());
    schedule(delay: Duration(seconds: 3));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    changes?.cancel();
    debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // After the app's own work on leaving and coming back (settings are
    // saved to the database then)
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused)
      schedule(delay: Duration(seconds: 2));
  }

  void schedule({Duration delay = const Duration(milliseconds: 1500)}) {
    debounce?.cancel();
    debounce = Timer(delay, run);
  }

  int failures = 0;

  // One update at a time; a change during one runs another after it. At
  // start up the database can be busy: tried again a few times
  Future run() async {
    if (!mounted) return;
    if (running) {
      again = true;
      return;
    }
    running = true;
    try {
      await updateSpendingWidgets(context);
      failures = 0;
    } catch (e) {
      print("Couldn't update the home screen widgets: " + e.toString());
      if (failures++ < 3) again = true;
    } finally {
      running = false;
      if (again && mounted) {
        again = false;
        schedule(
            delay: failures > 0
                ? Duration(seconds: 5)
                : Duration(milliseconds: 1500));
      }
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox.shrink();
}
