import 'package:budget/struct/captureRules.dart';
import 'package:budget/struct/captureRuleActions.dart';
import 'package:budget/pages/captureRulesPage.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/nativeBridge.dart';
import 'package:budget/struct/paymentCapture.dart';
import 'package:budget/struct/paymentCaptureQueue.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/appLinks.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// Payments captured from UPI, bank and SMS notifications, to add or dismiss
class CapturedPaymentsPage extends StatefulWidget {
  const CapturedPaymentsPage({super.key});

  @override
  State<CapturedPaymentsPage> createState() => _CapturedPaymentsPageState();
}

class _CapturedPaymentsPageState extends State<CapturedPaymentsPage>
    with WidgetsBindingObserver {
  bool? accessEnabled;
  bool allApps = paymentCaptureAllApps;
  List<CapturedPayment> pending = [];
  List<AutoAddedPayment> autoAdded = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from Android's Notification access settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future refresh() async {
    bool enabled = await paymentCaptureAccessEnabled();
    // Rules that add without asking go first
    try {
      await autoAddCapturedPayments();
    } catch (e) {
      print("Couldn't add captured payments: " + e.toString());
    }
    List<CapturedPayment> list = await loadPendingCapturedPayments();
    if (!mounted) return;
    setState(() {
      accessEnabled = enabled;
      pending = list.reversed.toList();
      autoAdded = getAutoAddedPayments().reversed.toList();
    });
  }

  Future makeRule(CapturedPayment payment) async {
    await pushRoute(context, CaptureRulePage(fromPayment: payment));
    await refresh();
  }

  Future undo(AutoAddedPayment payment) async {
    await undoAutoAddedPayment(payment);
    await refresh();
  }

  Future forget(AutoAddedPayment payment) async {
    await forgetAutoAddedPayment(payment);
    await refresh();
  }

  Future add(CapturedPayment payment) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      CaptureRuleResult rule = captureRuleFor(payment);
      // A rule with a category: added straight away
      if (rule.categoryPk != null) {
        Transaction? added = await addCapturedPaymentWithRule(payment, rule);
        if (added != null) {
          openSnackbar(SnackbarMessage(
            title: "added-transaction".tr(),
            description: added.name,
            icon: appStateSettings["outlinedIcons"]
                ? Icons.post_add_outlined
                : Icons.post_add_rounded,
          ));
          return;
        }
      }
      Budget? trip = payment.income
          ? null
          : await getActiveTripForNewTransaction(date: payment.time);
      String title = rule.title ?? payment.payee;
      Transaction? added = await processAddTransactionFromParams(
        context,
        {
          "amount": payment.signedAmount.toString(),
          if (title != "") "title": title,
          if (rule.walletPk != null) "walletPk": rule.walletPk,
          "date": payment.time.toIso8601String(),
          "notes": "Captured from " +
              payment.source +
              (payment.reference == null ? "" : ", ref " + payment.reference!),
        },
        sharedReferenceBudgetPk: trip?.budgetPk,
      );
      if (added != null) await markCapturedPaymentsHandled(payment.ids);
    } finally {
      if (mounted) setState(() => busy = false);
      await refresh();
    }
  }

  Future edit(CapturedPayment payment) async {
    await pushRoute(
      context,
      AddTransactionPage(
        routesToPopAfterDelete: RoutesToPopAfterDelete.None,
        selectedAmount: payment.amount,
        selectedIncome: payment.income,
        selectedTitle: payment.payee == "" ? null : payment.payee,
        selectedDate: payment.time,
      ),
    );
    // Opened in the full form: it's handled there
    await markCapturedPaymentsHandled(payment.ids);
    await refresh();
  }

  Future dismiss(Iterable<CapturedPayment> payments) async {
    await markCapturedPaymentsHandled([for (var p in payments) ...p.ids]);
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    String locale = context.locale.toString();
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Captured payments",
      listWidgets: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 4),
          child: TextFont(
            text:
                "Payments from Google Pay, PhonePe, Paytm, bank apps and bank SMS show up here to add with one tap. Only notifications that look like a payment are kept, in the app on this phone. The app doesn't send them anywhere (Android's own phone backup may include app data).",
            fontSize: 14,
            maxLines: 6,
            textColor: getColor(context, "textLight"),
          ),
        ),
        if (!nativeBridgeAvailable)
          Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: TextFont(
              text: "Payment capture works on Android.",
              fontSize: 16,
              maxLines: 3,
            ),
          ),
        if (nativeBridgeAvailable && accessEnabled == false)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 13, vertical: 10),
            child: Container(
              decoration: BoxDecoration(
                color: getColor(context, "standardContainerColor"),
                borderRadius: BorderRadiusDirectional.circular(18),
              ),
              padding: const EdgeInsetsDirectional.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFont(
                    text: "Turn on payment capture",
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  SizedBox(height: 6),
                  TextFont(
                    text:
                        "In Notification access, switch on \"Cashew - Wise payment capture\", then come back here.",
                    fontSize: 14,
                    maxLines: 4,
                    textColor: getColor(context, "textLight"),
                  ),
                  SizedBox(height: 12),
                  Button(
                    label: "Open Notification access",
                    expandedLayout: true,
                    onTap: openPaymentCaptureSettings,
                  ),
                  SizedBox(height: 12),
                  // Android 13+ blocks this for apps installed from an APK
                  TextFont(
                    text:
                        "Switch greyed out (\"Restricted setting\")? Open App info, tap ⋮ at the top, choose \"Allow restricted settings\", then try again.",
                    fontSize: 13,
                    maxLines: 5,
                    textColor: getColor(context, "textLight"),
                  ),
                  SizedBox(height: 8),
                  Button(
                    label: "Open App info",
                    expandedLayout: true,
                    onTap: openAppInfo,
                  ),
                ],
              ),
            ),
          ),
        if (nativeBridgeAvailable)
          SettingsContainerOpenPage(
            openPage: CaptureRulesPage(),
            onClosed: refresh,
            title: "Rules",
            description: getCaptureRules().isEmpty
                ? "Category and wallet by payee or card, or add without asking"
                : getCaptureRules().length.toString() +
                    (getCaptureRules().length == 1 ? " rule" : " rules"),
            icon: appStateSettings["outlinedIcons"]
                ? Icons.rule_outlined
                : Icons.rule_rounded,
          ),
        if (nativeBridgeAvailable)
          SettingsContainerSwitch(
            title: "Capture from all apps",
            description:
                "Also other banks and wallets not on the built-in list. Still only payment-like notifications",
            initialValue: allApps,
            onSwitched: (value) async {
              await setPaymentCaptureAllApps(value);
              setState(() => allApps = value);
            },
            icon: appStateSettings["outlinedIcons"]
                ? Icons.apps_outlined
                : Icons.apps_rounded,
          ),
        if (nativeBridgeAvailable && accessEnabled == true && pending.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.all(20),
            child: TextFont(
              text: "Nothing to review. New payments appear here.",
              fontSize: 15,
              maxLines: 3,
              textColor: getColor(context, "textLight"),
            ),
          ),
        if (pending.length > 1)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
              child: LowKeyButton(
                text: "Dismiss all",
                onTap: () => dismiss(pending),
              ),
            ),
          ),
        for (CapturedPayment payment in pending)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 13, vertical: 5),
            child: Container(
              decoration: BoxDecoration(
                color: getColor(context, "standardContainerColor"),
                borderRadius: BorderRadiusDirectional.circular(18),
              ),
              padding: const EdgeInsetsDirectional.only(
                  start: 16, end: 12, top: 12, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFont(
                          text: payment.payee == ""
                              ? (payment.income ? "Money received" : "Payment")
                              : payment.payee,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          maxLines: 2,
                        ),
                      ),
                      TextFont(
                        text: (payment.income ? "+" : "-") +
                            convertToMoney(allWallets, payment.amount),
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        textColor: payment.income
                            ? getColor(context, "incomeAmount")
                            : getColor(context, "expenseAmount"),
                      ),
                    ],
                  ),
                  SizedBox(height: 2),
                  TextFont(
                    text:
                        DateFormat.MMMd(locale).add_jm().format(payment.time) +
                            " • " +
                            payment.source +
                            (payment.accountHint == null
                                ? ""
                                : " • a/c …" + payment.accountHint!),
                    fontSize: 13,
                    maxLines: 2,
                    textColor: getColor(context, "textLight"),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      LowKeyButton(
                        text: "Dismiss",
                        onTap: () => dismiss([payment]),
                      ),
                      SizedBox(width: 6),
                      LowKeyButton(
                        text: "Rule",
                        onTap: () => makeRule(payment),
                      ),
                      SizedBox(width: 6),
                      LowKeyButton(
                        text: "Edit",
                        onTap: () => edit(payment),
                      ),
                      SizedBox(width: 6),
                      LowKeyButton(
                        text: "Add",
                        onTap: () => add(payment),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (autoAdded.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 20, end: 20, top: 18, bottom: 6),
            child: TextFont(
              text: "Added automatically",
              fontSize: 15,
              fontWeight: FontWeight.bold,
              textColor: getColor(context, "textLight"),
            ),
          ),
          for (AutoAddedPayment payment in autoAdded)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFont(
                            text: payment.title, fontSize: 15, maxLines: 2),
                        TextFont(
                          text: (payment.amount > 0 ? "+" : "-") +
                              convertToMoney(allWallets, payment.amount.abs()) +
                              " • " +
                              DateFormat.MMMd(locale)
                                  .add_jm()
                                  .format(payment.time),
                          fontSize: 13,
                          textColor: getColor(context, "textLight"),
                        ),
                      ],
                    ),
                  ),
                  LowKeyButton(text: "Undo", onTap: () => undo(payment)),
                  SizedBox(width: 6),
                  LowKeyButton(text: "OK", onTap: () => forget(payment)),
                ],
              ),
            ),
        ],
        SizedBox(height: 40),
      ],
    );
  }
}

// At start up: a tap-to-review message when payments were captured
Future notifyCapturedPayments(BuildContext context) async {
  if (!nativeBridgeAvailable || !await paymentCaptureAccessEnabled()) return;
  List<AutoAddedPayment> added = [];
  try {
    added = await autoAddCapturedPayments();
  } catch (e) {
    print("Couldn't add captured payments: " + e.toString());
  }
  int count = (await loadPendingCapturedPayments()).length;
  if (added.isNotEmpty) {
    openSnackbar(SnackbarMessage(
      title: added.length == 1
          ? "Added 1 captured payment"
          : "Added " + added.length.toString() + " captured payments",
      description: (count > 0 ? count.toString() + " more to review. " : "") +
          "Tap to see or undo",
      icon: appStateSettings["outlinedIcons"]
          ? Icons.bolt_outlined
          : Icons.bolt_rounded,
      onTap: () => pushRoute(context, CapturedPaymentsPage()),
    ));
    return;
  }
  if (count == 0) return;
  openSnackbar(SnackbarMessage(
    title: count == 1
        ? "1 payment captured"
        : count.toString() + " payments captured",
    description: "Tap to review and add",
    icon: appStateSettings["outlinedIcons"]
        ? Icons.mark_chat_read_outlined
        : Icons.mark_chat_read_rounded,
    onTap: () => pushRoute(context, CapturedPaymentsPage()),
  ));
}
