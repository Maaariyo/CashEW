// Capture rules in the app: stored in settings (so in backups), applied when
// adding a captured payment, and adding payments without asking when a rule
// says so (with undo).
import 'package:budget/database/tables.dart';
import 'package:budget/struct/captureRules.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/paymentCapture.dart';
import 'package:budget/struct/paymentCaptureQueue.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:budget/struct/upi.dart';

List<CaptureRule> getCaptureRules() =>
    captureRulesFromJson(appStateSettings["paymentCaptureRules"]);

Future saveCaptureRules(List<CaptureRule> rules) => updateSettings(
    "paymentCaptureRules", [for (CaptureRule rule in rules) rule.toJson()],
    updateGlobalState: false);

Future saveCaptureRule(CaptureRule rule) async {
  List<CaptureRule> rules = getCaptureRules();
  int index = rules.indexWhere((r) => r.id == rule.id);
  if (index >= 0) {
    rules[index] = rule;
  } else {
    rules.add(rule);
  }
  await saveCaptureRules(rules);
}

Future deleteCaptureRule(String id) async =>
    saveCaptureRules(getCaptureRules()..removeWhere((r) => r.id == id));

String newCaptureRuleId() =>
    "rule-" + DateTime.now().microsecondsSinceEpoch.toString();

CaptureRuleResult captureRuleFor(CapturedPayment payment) =>
    applyCaptureRules(getCaptureRules(), payment);

// Adds it with the rule's category (needed), wallet and title. Null when the
// rule's category no longer exists
Future<Transaction?> addCapturedPaymentWithRule(
    CapturedPayment payment, CaptureRuleResult rule) async {
  if (rule.categoryPk == null) return null;
  TransactionCategory? category =
      await database.getCategoryInstanceOrNull(rule.categoryPk!);
  if (category == null) return null;
  TransactionCategory? subCategory = rule.subCategoryPk == null
      ? null
      : await database.getCategoryInstanceOrNull(rule.subCategoryPk!);
  TransactionWallet? wallet = rule.walletPk == null
      ? null
      : await database.getWalletInstanceOrNull(rule.walletPk!);
  // Captured amounts are rupees: a deleted wallet, or one in another
  // currency, is left for review instead of guessed
  if (rule.walletPk != null &&
      (wallet == null ||
          (wallet.currency != null && !isUpiCurrency(wallet.currency))))
    return null;
  Budget? trip = payment.income
      ? null
      : await getActiveTripForNewTransaction(date: payment.time);
  String title = rule.title ?? payment.payee;
  int? rowId = await database.createOrUpdateTransaction(
    Transaction(
      transactionPk: "-1",
      name: title,
      amount: payment.signedAmount,
      note: "Captured from " +
          payment.source +
          (payment.reference == null ? "" : ", ref " + payment.reference!),
      categoryFk: category.categoryPk,
      subCategoryFk: subCategory?.mainCategoryPk == category.categoryPk
          ? subCategory?.categoryPk
          : null,
      walletFk: wallet?.walletPk ?? appStateSettings["selectedWalletPk"],
      dateCreated: payment.time,
      income: payment.income,
      paid: true,
      skipPaid: false,
      methodAdded: MethodAdded.appLink,
      sharedReferenceBudgetPk: trip?.budgetPk,
    ),
    insert: true,
  );
  if (rowId == null) return null;
  await markCapturedPaymentsHandled(payment.ids);
  return await database.getTransactionFromRowId(rowId);
}

// A payment added without asking, kept for a while so it can be undone
class AutoAddedPayment {
  AutoAddedPayment({
    required this.transactionPk,
    required this.ids,
    required this.title,
    required this.amount,
    required this.time,
  });
  final String transactionPk;
  final List<String> ids;
  final String title;
  // Signed, like the transaction
  final double amount;
  final DateTime time;

  Map<String, dynamic> toJson() => {
        "pk": transactionPk,
        "ids": ids,
        "title": title,
        "amount": amount,
        "time": time.toIso8601String(),
      };

  static AutoAddedPayment? fromJson(dynamic json) {
    if (json is! Map) return null;
    DateTime? time = DateTime.tryParse((json["time"] ?? "").toString());
    if (json["pk"] == null || time == null) return null;
    return AutoAddedPayment(
      transactionPk: json["pk"].toString(),
      ids: [for (dynamic id in (json["ids"] ?? [])) id.toString()],
      title: (json["title"] ?? "").toString(),
      amount: (json["amount"] as num?)?.toDouble() ?? 0,
      time: time,
    );
  }
}

List<AutoAddedPayment> getAutoAddedPayments() => [
      for (dynamic json in (appStateSettings["paymentCaptureAutoAdded"] ?? []))
        if (AutoAddedPayment.fromJson(json) != null)
          AutoAddedPayment.fromJson(json)!
    ];

Future _saveAutoAdded(List<AutoAddedPayment> list) => updateSettings(
    "paymentCaptureAutoAdded",
    [
      // The newest 30
      for (AutoAddedPayment p
          in list.length > 30 ? list.sublist(list.length - 30) : list)
        p.toJson()
    ],
    updateGlobalState: false);

// Payments whose automatic add was undone: never added automatically again
Set<String> _undoneIds() => {
      for (dynamic id in (appStateSettings["paymentCaptureUndone"] ?? []))
        id.toString()
    };

Future<List<AutoAddedPayment>>? _autoAdding;

// Adds the captured payments a rule says to add without asking. Returns them.
// One run at a time (start up and the Captured page can both ask)
Future<List<AutoAddedPayment>> autoAddCapturedPayments() {
  Future<List<AutoAddedPayment>>? running = _autoAdding;
  if (running != null) return running.then((_) => <AutoAddedPayment>[]);
  Future<List<AutoAddedPayment>> run =
      _autoAddCapturedPayments().whenComplete(() => _autoAdding = null);
  _autoAdding = run;
  return run;
}

Future<List<AutoAddedPayment>> _autoAddCapturedPayments() async {
  List<CaptureRule> rules = getCaptureRules();
  if (!rules.any((r) => r.autoAdd)) return [];
  Set<String> undone = _undoneIds();
  List<AutoAddedPayment> added = [];
  for (CapturedPayment payment in await loadPendingCapturedPayments()) {
    if (payment.ids.any(undone.contains)) continue;
    CaptureRuleResult rule = applyCaptureRules(rules, payment);
    if (!rule.autoAdd) continue;
    Transaction? transaction = await addCapturedPaymentWithRule(payment, rule);
    if (transaction == null) continue;
    added.add(AutoAddedPayment(
      transactionPk: transaction.transactionPk,
      ids: payment.ids,
      title: transaction.name,
      amount: transaction.amount,
      time: DateTime.now(),
    ));
  }
  if (added.isNotEmpty)
    await _saveAutoAdded([...getAutoAddedPayments(), ...added]);
  return added;
}

// Deletes the transaction and puts the payment back in the list to review
Future undoAutoAddedPayment(AutoAddedPayment payment) async {
  try {
    await database.deleteTransaction(payment.transactionPk);
  } catch (e) {
    // Already deleted
    print("Couldn't delete the added payment: " + e.toString());
  }
  await unmarkCapturedPaymentsHandled(payment.ids);
  // Back to review, not added again on the next refresh
  List<String> undone = [..._undoneIds(), ...payment.ids];
  await updateSettings("paymentCaptureUndone",
      undone.length > 200 ? undone.sublist(undone.length - 200) : undone,
      updateGlobalState: false);
  await _saveAutoAdded([
    for (AutoAddedPayment p in getAutoAddedPayments())
      if (p.transactionPk != payment.transactionPk) p
  ]);
}

// Hides it from the list (keeps the transaction)
Future forgetAutoAddedPayment(AutoAddedPayment payment) => _saveAutoAdded([
      for (AutoAddedPayment p in getAutoAddedPayments())
        if (p.transactionPk != payment.transactionPk) p
    ]);
