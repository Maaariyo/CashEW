import 'package:budget/database/tables.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Budget trip({List<BudgetTransactionFilters>? filters}) {
  Budget budget = newTripBudget(
    budgetPk: "trip",
    name: "Ladakh",
    startDate: DateTime(2026, 12, 1, 15),
    endDate: DateTime(2026, 12, 10),
    amount: 1000,
    order: 0,
    walletFk: "w",
  );
  return filters == null
      ? budget
      : budget.copyWith(budgetTransactionFilters: Value(filters));
}

void main() {
  test('a new trip is an added only budget over whole days, without filters',
      () {
    Budget budget = trip();
    expect(budget.addedTransactionsOnly, true);
    // An empty list would mean "leave out transactions added to a budget"
    expect(budget.budgetTransactionFilters, null);
    expect(budget.startDate, DateTime(2026, 12, 1));
    expect(budget.endDate, DateTime(2026, 12, 10, 23, 59, 59));
  });

  test('which dates belong to the trip', () {
    Budget budget = trip();
    expect(tripCoversDate(budget, DateTime(2026, 11, 30, 23, 59)), false);
    expect(tripCoversDate(budget, DateTime(2026, 12, 1)), true);
    expect(tripCoversDate(budget, DateTime(2026, 12, 10, 22)), true);
    expect(tripCoversDate(budget, DateTime(2026, 12, 11)), false);
  });

  test('a trip counts the expenses added to it', () async {
    FinanceDatabase db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
        walletPk: Value("w"), name: "Main", order: 0, currency: Value("usd")));
    TransactionWallet wallet = await db.select(db.wallets).getSingle();
    AllWallets allWallets =
        AllWallets(list: [wallet], indexedByPk: {"w": wallet});
    Future addExpense(String pk, double amount, String? budgetPk) =>
        db.into(db.transactions).insert(TransactionsCompanion.insert(
            transactionPk: Value(pk),
            name: "Hotel",
            amount: -amount,
            note: "",
            categoryFk: "1",
            walletFk: Value("w"),
            dateCreated: Value(DateTime(2026, 12, 5)),
            income: Value(false),
            paid: Value(true),
            sharedReferenceBudgetPk: Value(budgetPk)));
    await addExpense("onTrip", 100, "trip");
    await addExpense("notOnTrip", 40, null);

    Future<double?> spent(Budget budget) => db
        .watchTotalSpentInTimeRangeFromCategories(
          allWallets: allWallets,
          start: budget.startDate,
          end: budget.endDate,
          categoryFks: null,
          categoryFksExclude: null,
          budgetTransactionFilters: budget.budgetTransactionFilters,
          memberTransactionFilters: null,
          onlyShowTransactionsBelongingToBudgetPk: budget.budgetPk,
          budget: budget,
        )
        .first;

    expect(await spent(trip()), -100);
    // How trips were saved before v5.4.3-ew.9: nothing counted
    expect(await spent(trip(filters: [])), 0);
  });
}
