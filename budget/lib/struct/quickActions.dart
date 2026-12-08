import "package:budget/database/tables.dart";
import "package:budget/functions.dart";
import "package:budget/pages/addTransactionPage.dart";
import "package:budget/pages/budgetPage.dart";
import "package:budget/pages/quickAddPage.dart";
import "package:budget/struct/databaseGlobal.dart";
import "package:budget/struct/settings.dart";
import "package:budget/struct/throttler.dart";
import "package:budget/struct/trekTravel.dart";
import "package:budget/widgets/navigationFramework.dart";
import "package:budget/widgets/openBottomSheet.dart";
import "package:budget/widgets/openPopup.dart";
import "package:easy_localization/easy_localization.dart";
import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:provider/provider.dart";
import "package:quick_actions/quick_actions.dart";
import 'package:budget/pages/addWalletPage.dart';

Throttler quickActionThrottler =
    Throttler(duration: Duration(milliseconds: 350));

// Launchers show about 4 shortcuts, and Android rejects the whole list when
// it is over its limit (often 15), leaving no shortcuts at all. Every trip is
// a budget, so the list is capped
const int maxLauncherShortcuts = 5;

void runQuickActionsPayLoads(context) async {
  if (kIsWeb) return;
  final QuickActions quickActions = const QuickActions();
  quickActions.initialize((String quickAction) async {
    if (!quickActionThrottler.canProceed()) return;

    if (Navigator.of(context).canPop() == false || entireAppLoaded) {
      if (quickAction == "addTransaction") {
        // Add a delay so the keyboard can focus
        Future.delayed(Duration(milliseconds: 50), () {
          pushRoute(
            context,
            AddTransactionPage(
              routesToPopAfterDelete: RoutesToPopAfterDelete.None,
            ),
          );
        });
      } else if (quickAction == "quickAdd") {
        Future.delayed(Duration(milliseconds: 50), () {
          pushRoute(context, QuickAddPage());
        });
      } else if (quickAction == "transferTransaction") {
        openBottomSheet(
          context,
          fullSnap: true,
          TransferBalancePopup(
            allowEditWallet: true,
            wallet: Provider.of<AllWallets>(context, listen: false)
                .indexedByPk[appStateSettings["selectedWalletPk"]],
            showAllEditDetails: true,
          ),
        );
      } else if (quickAction.contains("openBudget")) {
        String budgetPk = quickAction.replaceAll("openBudget-", "");
        try {
          Budget budget = await database.getBudgetInstance(budgetPk);
          pushRoute(
            context,
            BudgetPage(
              budgetPk: budgetPk,
              dateForRange: DateTime.now(),
            ),
          );
        } catch (e) {
          print("Budget doesn't exist");
          print(e.toString());
        }
      }
    }
  });
  bool showTransfer = appStateSettings["showTransactionsBalanceTransferTab"] ==
          true &&
      Provider.of<AllWallets>(context, listen: false).indexedByPk.length > 1;
  // The active trip first, then budgets in their order. Archived budgets and
  // past or inactive trips are left out
  Budget? activeTrip = await getActiveTripForNewTransaction();
  List<Budget> budgets = [
    if (activeTrip != null) activeTrip,
    for (Budget budget in await database.getAllBudgets())
      if (budget.archived == false &&
          isTrip(budget.budgetPk) == false &&
          budget.budgetPk != activeTrip?.budgetPk)
        budget,
  ];
  List<ShortcutItem> shortcuts = <ShortcutItem>[
    ShortcutItem(
      type: "addTransaction",
      localizedTitle: "add-transaction".tr(),
      icon: "addtransaction",
    ),
    ShortcutItem(
      type: "quickAdd",
      localizedTitle: "Quick Add",
      icon: "quickadd",
    ),
    if (showTransfer)
      ShortcutItem(
        type: "transferTransaction",
        localizedTitle: "transfer".tr(),
        icon: "transfertransaction",
      ),
    for (Budget budget in budgets)
      ShortcutItem(
        type: "openBudget-" + budget.budgetPk.toString(),
        localizedTitle: budget.name,
        icon: "piggybank",
      ),
  ].take(maxLauncherShortcuts).toList();
  try {
    await quickActions.setShortcutItems(shortcuts);
  } catch (e) {
    print("Couldn't set launcher shortcuts: " + e.toString());
  }
}
