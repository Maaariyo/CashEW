import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/captureRuleActions.dart';
import 'package:budget/struct/captureRules.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/paymentCapture.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/upi.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/noResults.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectChips.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// The rules for captured payments
class CaptureRulesPage extends StatefulWidget {
  const CaptureRulesPage({super.key});

  @override
  State<CaptureRulesPage> createState() => _CaptureRulesPageState();
}

class _CaptureRulesPageState extends State<CaptureRulesPage> {
  List<CaptureRule> rules = getCaptureRules();
  Map<String, String> categoryNames = {};

  @override
  void initState() {
    super.initState();
    loadCategories();
  }

  Future loadCategories() async {
    Map<String, String> names = {
      for (TransactionCategory c in await database.getAllCategories())
        c.categoryPk: c.name
    };
    if (mounted) setState(() => categoryNames = names);
  }

  Future open(CaptureRule? rule) async {
    await pushRoute(context, CaptureRulePage(rule: rule));
    if (mounted) setState(() => rules = getCaptureRules());
  }

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Capture rules",
      listWidgets: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 4),
          child: TextFont(
            text:
                "A rule picks the category, wallet and title for captured payments from a payee or card. With Add automatically, matching payments are added when you open the app, without asking.",
            fontSize: 14,
            maxLines: 6,
            textColor: getColor(context, "textLight"),
          ),
        ),
        if (rules.isEmpty) NoResults(message: "No rules yet"),
        for (CaptureRule rule in rules)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 13, vertical: 4),
            child: Tappable(
              color: getColor(context, "standardContainerColor"),
              borderRadius: 18,
              onTap: () => open(rule),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    if (rule.categoryPk != null) ...[
                      CategoryIcon(categoryPk: rule.categoryPk!, size: 30),
                      SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextFont(
                            text: describeRuleMatch(rule),
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            maxLines: 2,
                          ),
                          TextFont(
                            text: [
                              if (rule.categoryPk != null)
                                categoryNames[rule.categoryPk] ?? "Category",
                              if (rule.walletPk != null)
                                allWallets.indexedByPk[rule.walletPk]?.name ??
                                    "Removed wallet",
                              if (rule.title.trim() != "")
                                "“" + rule.title.trim() + "”",
                              if (rule.autoAdd) "adds automatically",
                            ].join(" • "),
                            fontSize: 13,
                            maxLines: 3,
                            textColor: getColor(context, "textLight"),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 12),
          child: Button(
            label: "Add rule",
            expandedLayout: true,
            onTap: () => open(null),
          ),
        ),
        SizedBox(height: 40),
      ],
    );
  }
}

String describeRuleMatch(CaptureRule rule) {
  String direction = rule.income == null
      ? ""
      : rule.income!
          ? " (received)"
          : " (payments)";
  if (rule.payeeContains.trim() != "" && rule.accountEndsWith.trim() != "")
    return rule.payeeContains.trim() +
        " from …" +
        rule.accountEndsWith.trim() +
        direction;
  if (rule.payeeContains.trim() != "")
    return rule.payeeContains.trim() + direction;
  return "Account …" + rule.accountEndsWith.trim() + direction;
}

// Make or change a rule; from a captured payment it starts with its payee
// and account
class CaptureRulePage extends StatefulWidget {
  const CaptureRulePage({this.rule, this.fromPayment, super.key});
  final CaptureRule? rule;
  final CapturedPayment? fromPayment;

  @override
  State<CaptureRulePage> createState() => _CaptureRulePageState();
}

class _CaptureRulePageState extends State<CaptureRulePage> {
  late CaptureRule rule = widget.rule ??
      CaptureRule(
        id: newCaptureRuleId(),
        payeeContains: widget.fromPayment == null
            ? ""
            : suggestedRulePayee(widget.fromPayment!.payee),
        accountEndsWith: "",
        income: widget.fromPayment?.income,
      );
  TransactionCategory? category;
  TransactionCategory? subCategory;
  String? problem;

  bool get isNew => widget.rule == null;

  @override
  void initState() {
    super.initState();
    loadCategory();
  }

  Future loadCategory() async {
    TransactionCategory? main = rule.categoryPk == null
        ? null
        : await database.getCategoryInstanceOrNull(rule.categoryPk!);
    TransactionCategory? sub = rule.subCategoryPk == null
        ? null
        : await database.getCategoryInstanceOrNull(rule.subCategoryPk!);
    if (mounted)
      setState(() {
        category = main;
        subCategory = sub;
      });
  }

  Future pickCategory() async {
    MainAndSubcategory picked = await selectCategorySequence(
      context,
      selectedCategory: category,
      setSelectedCategory: (_) {},
      selectedSubCategory: subCategory,
      setSelectedSubCategory: (_) {},
      selectedIncomeInitial: rule.income,
      allowReorder: false,
    );
    if (picked.main == null) return;
    setState(() {
      category = picked.main;
      subCategory = picked.sub;
      rule = rule.copyWith(
        categoryPk: () => picked.main!.categoryPk,
        subCategoryPk: () => picked.sub?.categoryPk,
      );
      problem = null;
    });
  }

  Future save() async {
    if (!rule.isUsable) {
      setState(() => problem = "Add a payee name or the account's last digits");
      return;
    }
    if (rule.categoryPk == null &&
        rule.walletPk == null &&
        rule.title.trim() == "") {
      setState(() => problem = "Pick a category, a wallet or a title");
      return;
    }
    if (rule.autoAdd && rule.categoryPk == null) {
      setState(() => problem = "Pick a category to add payments automatically");
      return;
    }
    await saveCaptureRule(rule);
    if (mounted) popRoute(context, true);
  }

  Future delete() async {
    dynamic result = await openPopup(
      context,
      title: "Delete this rule?",
      onSubmitLabel: "Delete",
      onSubmit: () => popRoute(context, true),
      onCancelLabel: "cancel".tr(),
      onCancel: () => popRoute(context, false),
    );
    if (result != true) return;
    await deleteCaptureRule(rule.id);
    if (mounted) popRoute(context, true);
  }

  @override
  Widget build(BuildContext context) {
    // Captured amounts are rupees: only rupee wallets
    List<TransactionWallet> wallets = Provider.of<AllWallets>(context)
        .list
        .where((w) => w.currency == null || isUpiCurrency(w.currency))
        .toList();
    Widget label(String text) => Padding(
          padding: const EdgeInsetsDirectional.only(
              start: 20, end: 20, top: 14, bottom: 4),
          child: TextFont(text: text, fontSize: 15),
        );
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: isNew ? "New rule" : "Edit rule",
      actions: [
        if (!isNew)
          IconButton(
            padding: EdgeInsetsDirectional.all(15),
            tooltip: "Delete",
            onPressed: delete,
            icon: Icon(appStateSettings["outlinedIcons"]
                ? Icons.delete_outlined
                : Icons.delete_rounded),
          ),
      ],
      listWidgets: [
        if (widget.fromPayment != null)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 20, vertical: 4),
            child: TextFont(
              text: "From “" +
                  widget.fromPayment!.payee +
                  "”" +
                  (widget.fromPayment!.accountHint == null
                      ? ""
                      : ", a/c …" + widget.fromPayment!.accountHint!),
              fontSize: 14,
              maxLines: 3,
              textColor: getColor(context, "textLight"),
            ),
          ),
        label("When the payee contains"),
        TextInput(
          key: ValueKey("payee"),
          labelText: "Payee, e.g. Swiggy",
          initialValue: rule.payeeContains,
          autocorrect: false,
          onChanged: (value) => setState(() {
            rule = rule.copyWith(payeeContains: value);
            problem = null;
          }),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.storefront_outlined
              : Icons.storefront_rounded,
        ),
        label("And the account or card ends with (optional)"),
        TextInput(
          key: ValueKey("account"),
          labelText: "Last digits, e.g. 1234",
          initialValue: rule.accountEndsWith,
          numbersOnly: true,
          keyboardType: TextInputType.number,
          onChanged: (value) => setState(() {
            rule = rule.copyWith(accountEndsWith: value);
            problem = null;
          }),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.credit_card_outlined
              : Icons.credit_card_rounded,
        ),
        if (widget.fromPayment?.accountHint != null &&
            rule.accountEndsWith.trim() == "")
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: LowKeyButton(
                text: "Use …" + widget.fromPayment!.accountHint!,
                onTap: () => setState(() => rule = rule.copyWith(
                    accountEndsWith: widget.fromPayment!.accountHint!)),
              ),
            ),
          ),
        label("For"),
        SelectChips(
          allowMultipleSelected: false,
          items: <bool?>[false, true, null],
          getLabel: (bool? income) => income == null
              ? "Both"
              : income
                  ? "Money received"
                  : "Payments",
          getSelected: (bool? income) => income == rule.income,
          onSelected: (bool? income) =>
              setState(() => rule = rule.copyWith(income: () => income)),
        ),
        label("Category"),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
          child: Tappable(
            color: getColor(context, "standardContainerColor"),
            borderRadius: 15,
            onTap: pickCategory,
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  if (category != null) ...[
                    CategoryIcon(categoryPk: category!.categoryPk, size: 28),
                    SizedBox(width: 12),
                  ],
                  Expanded(
                    child: TextFont(
                      text: category == null
                          ? "Pick a category"
                          : category!.name +
                              (subCategory == null
                                  ? ""
                                  : " › " + subCategory!.name),
                      fontSize: 16,
                    ),
                  ),
                  if (category != null)
                    IconButton(
                      tooltip: "Clear",
                      onPressed: () => setState(() {
                        category = null;
                        subCategory = null;
                        rule = rule.copyWith(
                          categoryPk: () => null,
                          subCategoryPk: () => null,
                          autoAdd: false,
                        );
                      }),
                      icon: Icon(Icons.close_rounded, size: 20),
                    ),
                ],
              ),
            ),
          ),
        ),
        label("Wallet"),
        SelectChips(
          allowMultipleSelected: false,
          items: <String?>[
            null,
            for (TransactionWallet w in wallets) w.walletPk
          ],
          getLabel: (String? pk) => pk == null
              ? "Primary"
              : wallets.where((w) => w.walletPk == pk).firstOrNull?.name ?? "",
          getSelected: (String? pk) => pk == rule.walletPk,
          onSelected: (String? pk) =>
              setState(() => rule = rule.copyWith(walletPk: () => pk)),
        ),
        label("Title (optional)"),
        TextInput(
          key: ValueKey("title"),
          labelText: "Instead of the payee's name",
          initialValue: rule.title,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (value) =>
              setState(() => rule = rule.copyWith(title: value)),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.title_outlined
              : Icons.title_rounded,
        ),
        SizedBox(height: 8),
        SettingsContainerSwitch(
          title: "Add automatically",
          description:
              "Matching payments are added when you open the app, without asking. Undo them on the Captured page",
          initialValue: rule.autoAdd,
          onSwitched: (value) {
            setState(() {
              rule = rule.copyWith(autoAdd: value);
              problem = null;
            });
          },
          icon: appStateSettings["outlinedIcons"]
              ? Icons.bolt_outlined
              : Icons.bolt_rounded,
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 20, vertical: 6),
            child: TextFont(
              text: problem!,
              fontSize: 14,
              maxLines: 3,
              textColor: getColor(context, "expenseAmount"),
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 14),
          child: Button(
            label: "Save rule",
            expandedLayout: true,
            onTap: save,
          ),
        ),
        SizedBox(height: 40),
      ],
    );
  }
}
