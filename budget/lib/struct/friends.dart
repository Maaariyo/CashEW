// Friends & splits, Splitwise style, built on Cashew's per-person
// ("difference only") long term loans: each friend is a loan objective with
// amount -1, and everything owed between you is a transaction linked to it.
// So friends also show up under Loans, in the Bill Splitter and on Home, and
// no database change is needed.
import 'package:budget/database/tables.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/groupTrips.dart';
import 'package:budget/struct/tripLedger.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splits.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:drift/drift.dart' hide Column;

// The per-person loans are behind this upstream setting. It has to be on
// before a friend is saved, or the loan loses its marker amount
Future ensureFriendsEnabled() async {
  if (appStateSettings["longTermLoansDifferenceFeature"] != true)
    await updateSettings("longTermLoansDifferenceFeature", true,
        updateGlobalState: false);
}

Future<List<Objective>> getFriends() async {
  await ensureFriendsEnabled();
  List<Objective> friends = await database.getAllObjectives(
    objectiveType: ObjectiveType.loan,
    showDifferenceLoans: true,
    isArchived: false,
  );
  friends.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return friends;
}

// Returns the existing friend if one already has this name
Future<Objective> addFriend(String name) async {
  await ensureFriendsEnabled();
  Objective? existing =
      await database.getPersonsLongTermDifferenceLoanInstance(name);
  if (existing != null) {
    // Adding an archived friend again brings them back, otherwise they'd
    // stay hidden from Friends
    if (existing.archived) {
      existing = existing.copyWith(archived: false);
      await database.createOrUpdateObjective(existing);
    }
    return existing;
  }
  int count = (await database.getTotalCountOfObjectives(
          objectiveType: ObjectiveType.loan))[0] ??
      0;
  Objective friend = Objective(
    objectivePk: uuid.v4(),
    type: ObjectiveType.loan,
    name: name.trim(),
    // This marks a difference only loan
    amount: -1,
    order: count,
    colour: null,
    dateCreated: DateTime.now(),
    endDate: null,
    dateTimeModified: null,
    iconName: "user.png",
    emojiIconName: null,
    income: false,
    pinned: true,
    archived: false,
    walletFk: appStateSettings["selectedWalletPk"] ?? "0",
  );
  await database.createOrUpdateObjective(friend);
  return friend;
}

// objectivePk -> balance in the primary currency. Negative: they owe you
Future<Map<String, double>> loadFriendBalances(
    AllWallets allWallets, List<Objective> friends) async {
  Map<String, double> balances = {
    for (Objective friend in friends) friend.objectivePk: 0
  };
  if (friends.isEmpty) return balances;
  List<Transaction> linked = await (database.select(database.transactions)
        ..where(
            (t) => t.paid.equals(true) & t.objectiveLoanFk.isIn(balances.keys)))
      .get();
  for (Transaction t in linked) {
    balances[t.objectiveLoanFk!] = (balances[t.objectiveLoanFk!] ?? 0) +
        t.amount * amountRatioToPrimaryCurrencyGivenPk(allWallets, t.walletFk);
  }
  return balances;
}

Future<List<Transaction>> loadFriendActivity(String objectivePk) {
  return (database.select(database.transactions)
        ..where((t) => t.objectiveLoanFk.equals(objectivePk))
        ..orderBy([(t) => OrderingTerm.desc(t.dateCreated)]))
      .get();
}

// Records a shared expense: your share as a normal expense (also added to the
// active trip) and each friend's part linked to their loan, in one database
// transaction
Future recordSplitExpense({
  required String description,
  required String payerId,
  required SplitPlan plan,
  required Map<String, String> friendNames,
  required String note,
  required String categoryPk,
  required String? subCategoryPk,
  required String walletPk,
  required DateTime date,
  // Everyone's share, including friends' shares of what another friend paid.
  // On a group trip it is added to the trip's ledger
  Map<String, double>? groupShares,
}) async {
  Budget? trip = await getActiveTripForNewTransaction(date: date);
  List<String> transactionPks = [];
  Future record(Transaction transaction) async {
    int? rowId =
        await database.createOrUpdateTransaction(transaction, insert: true);
    if (rowId != null)
      transactionPks
          .add((await database.getTransactionFromRowId(rowId)).transactionPk);
  }

  // All or nothing, so a split is never half recorded
  await database.transaction(() async {
    String payerName = friendNames[payerId] ?? "";
    if (plan.myShare > 0) {
      await record(
        Transaction(
          transactionPk: "-1",
          name: description,
          amount: -plan.myShare,
          note: note,
          categoryFk: categoryPk,
          subCategoryFk: subCategoryPk,
          walletFk: walletPk,
          dateCreated: date,
          income: false,
          paid: true,
          skipPaid: false,
          sharedReferenceBudgetPk: trip?.budgetPk,
        ),
      );
    }
    int second = 1;
    for (MapEntry<String, double> entry in plan.friendAmounts.entries) {
      String name = friendNames[entry.key] ?? "";
      await record(
        Transaction(
          transactionPk: "-1",
          name: entry.value < 0
              ? description + " · " + name + "'s share"
              : description + " · paid by " + payerName,
          amount: entry.value,
          note: note,
          categoryFk: categoryPk,
          subCategoryFk: subCategoryPk,
          walletFk: walletPk,
          // Keeps a stable order in lists
          dateCreated: date.add(Duration(seconds: second++)),
          income: entry.value > 0,
          paid: true,
          skipPaid: false,
          objectiveLoanFk: entry.key,
        ),
      );
    }
  });

  // Group trip: the whole split, so the trip can be settled between everyone.
  // Only when everyone in it is on the trip (not, say, rent with a flatmate)
  if (trip != null &&
      groupShares != null &&
      isGroupTripSplit(trip.budgetPk, payerId, groupShares)) {
    await addTripLedgerEntry(
      trip.budgetPk,
      TripLedgerEntry(
        currency: (await database.getWalletInstanceOrNull(walletPk))?.currency,
        id: transactionPks.isNotEmpty
            ? transactionPks.first
            : DateTime.now().microsecondsSinceEpoch.toString(),
        date: date,
        title: description,
        payerId: payerId,
        shares: {
          for (MapEntry<String, double> share in groupShares.entries)
            if (share.value > 0) share.key: share.value
        },
        transactionPks: transactionPks,
      ),
    );
  }
}

// A repayment between you and a friend. Positive when they paid you,
// negative when you paid them. A balance correction, so it is neither income
// nor spending
Future settleUp({
  required Objective friend,
  required double amount,
  required TransactionWallet wallet,
  DateTime? date,
}) async {
  await createCorrectionTransaction(
    amount,
    wallet,
    title: amount > 0
        ? friend.name + " paid you back"
        : "You paid " + friend.name + " back",
    dateTime: date,
    objectiveLoanPk: friend.objectivePk,
  );
}
