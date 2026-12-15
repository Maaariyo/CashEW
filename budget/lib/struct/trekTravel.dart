// Trek & Travel: a trip is an "added transactions only" budget over the trip
// dates. Its transactions stay in the main ledger, accounts and other budgets,
// and the trip groups them so it works like its own book.
//
// Which budgets are trips, and which trip is active, is stored in settings
// ("trekTravelTrips", "trekTravelActiveTrip"), which are saved in the database
// and included in backups. No schema change is needed.
import 'package:budget/database/tables.dart';
import 'package:budget/struct/dailyLog.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splitPayments.dart';
import 'package:drift/drift.dart' show Value;

// Categories with this key are balance corrections and transfers
const String balanceCorrectionCategoryPk = "0";

List<String> getTripPks() =>
    List<String>.from(appStateSettings["trekTravelTrips"] ?? []);

String? getActiveTripPk() => appStateSettings["trekTravelActiveTrip"];

Future setTripPks(List<String> tripPks) =>
    updateSettings("trekTravelTrips", List<String>.from(tripPks),
        updateGlobalState: false);

Future setActiveTripPk(String? tripPk) =>
    updateSettings("trekTravelActiveTrip", tripPk, updateGlobalState: false);

bool isTrip(String budgetPk) => getTripPks().contains(budgetPk);

// Trips made before v5.4.3-ew.9 were saved with an empty transaction filter
// list, which Cashew reads as "exclude transactions added to a budget", so
// they always showed 0 spent. Added only budgets use no filters (null).
// Safe to run on every start
Future repairTripBudgetFilters() async {
  List<String> tripPks = getTripPks();
  if (tripPks.isEmpty) return;
  try {
    for (Budget budget in await database.getAllBudgets()) {
      if (tripPks.contains(budget.budgetPk) &&
          budget.addedTransactionsOnly &&
          budget.budgetTransactionFilters != null &&
          budget.budgetTransactionFilters!.isEmpty) {
        await database.createOrUpdateBudget(
          budget.copyWith(budgetTransactionFilters: Value(null)),
          updateSharedEntry: false,
        );
      }
    }
  } catch (e) {
    // Never block start up; the trip just keeps showing 0 spent
    print("Couldn't repair trip budgets: " + e.toString());
  }
}

// Trips that still exist, newest first. Deleted budgets are forgotten.
Future<List<Budget>> getTrips() async {
  List<String> tripPks = getTripPks();
  List<Budget> trips = (await database.getAllBudgets())
      .where((budget) => tripPks.contains(budget.budgetPk))
      .toList();
  if (trips.length != tripPks.length) {
    await setTripPks(trips.map((trip) => trip.budgetPk).toList());
    if (trips.any((trip) => trip.budgetPk == getActiveTripPk()) == false)
      await setActiveTripPk(null);
  }
  trips.sort((a, b) => b.startDate.compareTo(a.startDate));
  return trips;
}

// Added only budgets that could be turned into trips
Future<List<Budget>> getTripCandidates() async {
  List<String> tripPks = getTripPks();
  return (await database.getAllBudgetsAddedTransactionsOnly())
      .where((budget) => tripPks.contains(budget.budgetPk) == false)
      .toList();
}

DateTime endOfDay(DateTime date) =>
    DateTime(date.year, date.month, date.day, 23, 59, 59);

bool tripIsOver(Budget trip) => DateTime.now().isAfter(endOfDay(trip.endDate));

// Whether a transaction on this date belongs to the trip's dates
bool tripCoversDate(Budget trip, DateTime date) =>
    date.isBefore(DateTime(
            trip.startDate.year, trip.startDate.month, trip.startDate.day)) ==
        false &&
    date.isAfter(endOfDay(trip.endDate)) == false;

// The budget behind a trip: added transactions only, over the trip dates.
// budgetTransactionFilters must be null like every added only budget
Budget newTripBudget({
  required String budgetPk,
  required String name,
  required DateTime startDate,
  required DateTime endDate,
  required double amount,
  required int order,
  required String walletFk,
  String? colour,
}) =>
    Budget(
      budgetPk: budgetPk,
      name: name,
      amount: amount,
      colour: colour,
      startDate: DateTime(startDate.year, startDate.month, startDate.day),
      endDate: endOfDay(endDate),
      walletFks: null,
      categoryFks: null,
      categoryFksExclude: null,
      income: false,
      archived: false,
      addedTransactionsOnly: true,
      periodLength: 1,
      reoccurrence: BudgetReoccurence.custom,
      dateCreated: DateTime.now(),
      dateTimeModified: null,
      pinned: true,
      order: order,
      walletFk: walletFk,
      budgetTransactionFilters: null,
      memberTransactionFilters: null,
      isAbsoluteSpendingLimit: false,
    );

Future<Budget> createTrip({
  required String name,
  required DateTime startDate,
  required DateTime endDate,
  required double amount,
  String? colour,
}) async {
  Budget trip = newTripBudget(
    budgetPk: uuid.v4(),
    name: name,
    startDate: startDate,
    endDate: endDate,
    amount: amount,
    colour: colour,
    order: await database.getAmountOfBudgets(),
    walletFk: appStateSettings["selectedWalletPk"] ?? "0",
  );
  await database.createOrUpdateBudget(trip, updateSharedEntry: false);
  await addTrip(trip);
  return trip;
}

Future addTrip(Budget budget) async {
  await setTripPks([...getTripPks(), budget.budgetPk]);
  if (tripIsOver(budget) == false) await setActiveTripPk(budget.budgetPk);
}

// The budget stays, it just stops being listed as a trip
Future removeTrip(String budgetPk) async {
  await setTripPks(getTripPks()..remove(budgetPk));
  if (getActiveTripPk() == budgetPk) await setActiveTripPk(null);
}

// New transactions dated within the active trip are added to it, so a trip
// planned ahead doesn't collect everyday spending before it starts, and a
// back-dated transaction isn't put on it. date defaults to now
Future<Budget?> getActiveTripForNewTransaction({DateTime? date}) async {
  Budget? trip = await getActiveTrip();
  if (trip == null || tripCoversDate(trip, date ?? DateTime.now()) == false)
    return null;
  return trip;
}

// The active trip while it isn't over, whatever the date of a transaction
Future<Budget?> getActiveTrip() async {
  String? activeTripPk = getActiveTripPk();
  if (activeTripPk == null || isTrip(activeTripPk) == false) return null;
  try {
    Budget trip = await database.getBudgetInstance(activeTripPk);
    if (trip.archived || tripIsOver(trip)) return null;
    return trip;
  } catch (e) {
    return null;
  }
}

// Key of the log that combines every account
const String dailyLogAllWalletsKey = "all-wallets";

class DailyLogAccount {
  DailyLogAccount({
    required this.key,
    required this.name,
    required this.decimals,
    required this.days,
    this.wallet,
  });
  // The wallet's id, or dailyLogAllWalletsKey
  final String key;
  final String name;
  final int decimals;
  // Null for all accounts together
  final TransactionWallet? wallet;
  // Oldest first
  final List<DailyLogDay> days;

  bool get isAllWallets => wallet == null;
}

// Daily logs for every account that has logged expenses, and one for all
// accounts together in the primary currency (first, when there is more than
// one account). With a trip, only the trip's expenses are listed, but the
// balance is still the account's.
Future<List<DailyLogAccount>> loadDailyLogs(
    {String? tripBudgetPk, AllWallets? allWallets}) async {
  Map<String, String> categoryNames = {
    for (TransactionCategory category
        in await database.getAllCategories(includeSubCategories: true))
      category.categoryPk: category.name
  };
  // Parts of payments split across wallets
  Map<String, String> splitGroups = splitPaymentGroupByTransaction();
  // One query for every wallet, grouped here
  Map<String, List<DailyLogEntry>> entriesByWallet = {};
  List<DailyLogEntry> allEntries = [];
  for (Transaction transaction in await (database.select(database.transactions)
        ..where((t) => t.paid.equals(true)))
      .get()) {
    String name = transaction.name.trim() != ""
        ? transaction.name.trim()
        : (categoryNames[transaction.categoryFk] ?? "");
    bool isActivity = transaction.income == false &&
        transaction.amount < 0 &&
        transaction.categoryFk != balanceCorrectionCategoryPk &&
        (tripBudgetPk == null ||
            (transaction.sharedReferenceBudgetPk == tripBudgetPk &&
                // Money lent to or borrowed from a friend isn't a
                // trip expense
                transaction.objectiveLoanFk == null));
    String? groupKey = splitGroups[transaction.transactionPk];
    entriesByWallet.putIfAbsent(transaction.walletFk, () => []).add(
          DailyLogEntry(
            date: transaction.dateCreated,
            amount: transaction.amount,
            name: name,
            isActivity: isActivity,
            groupKey: groupKey,
          ),
        );
    // Transfers between wallets cancel out in the total
    double ratio = allWallets == null
        ? 1
        : amountRatioToPrimaryCurrencyGivenPk(allWallets, transaction.walletFk);
    allEntries.add(DailyLogEntry(
      date: transaction.dateCreated,
      amount: transaction.amount * ratio,
      name: name,
      isActivity: isActivity,
      groupKey: groupKey,
    ));
  }
  List<DailyLogAccount> accounts = [];
  int maxDecimals = 0;
  for (TransactionWallet wallet in await database.getAllWallets()) {
    List<DailyLogDay> days =
        buildDailyLogDays(entriesByWallet[wallet.walletPk] ?? []);
    if (days.isNotEmpty) {
      accounts.add(DailyLogAccount(
        key: wallet.walletPk,
        name: wallet.name,
        decimals: wallet.decimals,
        wallet: wallet,
        days: days,
      ));
      if (wallet.decimals > maxDecimals) maxDecimals = wallet.decimals;
    }
  }
  // Offered whenever more than one wallet has transactions, since its
  // balance is the total of all of them
  List<DailyLogDay> allDays = buildDailyLogDays(allEntries);
  if (entriesByWallet.length > 1 && allDays.isNotEmpty) {
    accounts.insert(
      0,
      DailyLogAccount(
        key: dailyLogAllWalletsKey,
        name: "All wallets",
        decimals: maxDecimals,
        days: allDays,
      ),
    );
  }
  return accounts;
}
