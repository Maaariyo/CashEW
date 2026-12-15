// One expense paid from two wallets, e.g. a 1000 dinner paid 600 from Bank
// and 400 from Cash. It is saved as one transaction per wallet, so every
// wallet's balance and its own daily log are right, and the parts are linked
// so the all wallets daily log shows a single line.
//
// The links are kept in settings ("splitPayments": group id -> transaction
// ids), which are saved in the database and in backups. No schema change.
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/trekTravel.dart';

class SplitPaymentPart {
  SplitPaymentPart({required this.walletPk, required this.amount});
  final String walletPk;
  // Positive, in the wallet's currency
  final double amount;
}

Map<String, List<String>> getSplitPaymentGroups() {
  Map<String, List<String>> groups = {};
  dynamic stored = appStateSettings["splitPayments"];
  if (stored is Map) {
    stored.forEach((key, value) {
      if (value is List)
        groups[key.toString()] = value.map((e) => "$e").toList();
    });
  }
  return groups;
}

// Transaction id -> the id of the split payment it belongs to
Map<String, String> splitPaymentGroupByTransaction() => {
      for (MapEntry<String, List<String>> group
          in getSplitPaymentGroups().entries)
        for (String transactionPk in group.value) transactionPk: group.key
    };

// What's left for the second wallet, never negative
double splitPaymentRemainder(double total, double firstAmount) {
  double rest = total - firstAmount;
  return rest < 0 ? 0 : double.parse(rest.toStringAsFixed(8));
}

// Saves the parts as transactions in one database transaction and links
// them. Expenses on the active trip's dates are added to the trip
Future<List<String>> recordSplitPayment({
  required String name,
  required String note,
  required String categoryPk,
  required String? subCategoryPk,
  required DateTime date,
  required List<SplitPaymentPart> parts,
}) async {
  List<String> transactionPks = [];
  Budget? trip = await getActiveTripForNewTransaction(date: date);
  await database.transaction(() async {
    for (SplitPaymentPart part in parts) {
      if (part.amount <= 0) continue;
      int? rowId = await database.createOrUpdateTransaction(
        insert: true,
        Transaction(
          transactionPk: "-1",
          name: name,
          amount: -part.amount,
          note: note,
          categoryFk: categoryPk,
          subCategoryFk: subCategoryPk,
          walletFk: part.walletPk,
          dateCreated: date,
          income: false,
          paid: true,
          skipPaid: false,
          sharedReferenceBudgetPk: trip?.budgetPk,
        ),
      );
      if (rowId != null)
        transactionPks
            .add((await database.getTransactionFromRowId(rowId)).transactionPk);
    }
  });
  if (transactionPks.length > 1) {
    Map<String, List<String>> groups = getSplitPaymentGroups();
    groups["split-" + transactionPks.first] = transactionPks;
    await updateSettings("splitPayments", groups, updateGlobalState: false);
  }
  return transactionPks;
}
