import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/numberInput.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splitPayments.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/selectAmount.dart';
import 'package:budget/widgets/selectChips.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// One expense paid from two wallets: e.g. a 1000 dinner, 600 from Bank and
// 400 from Cash. Saved as one transaction per wallet, linked so the all
// wallets daily log shows one line
class SplitPaymentPage extends StatefulWidget {
  const SplitPaymentPage({super.key});

  @override
  State<SplitPaymentPage> createState() => _SplitPaymentPageState();
}

class _SplitPaymentPageState extends State<SplitPaymentPage> {
  String description = "";
  String totalText = "";
  String firstText = "";
  String secondText = "";
  String? firstWalletPk;
  String? secondWalletPk;
  DateTime date = DateTime.now();
  TransactionCategory? category;
  TransactionCategory? subCategory;
  bool saving = false;

  double? parse(String text) =>
      parseTypedNumber(text, decimalSeparator: getDecimalSeparator());

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    List<TransactionWallet> wallets = allWallets.list;
    // The selected wallet first, then the next one
    firstWalletPk ??= appStateSettings["selectedWalletPk"];
    secondWalletPk ??= wallets
        .map((w) => w.walletPk)
        .firstWhere((pk) => pk != firstWalletPk, orElse: () => "");
    TransactionWallet? first = allWallets.indexedByPk[firstWalletPk];
    TransactionWallet? second = allWallets.indexedByPk[secondWalletPk];
    // With one currency you type the total and the first part; with two,
    // each part in its own wallet's currency
    bool sameCurrency = first?.currency == second?.currency;
    double total = parse(totalText) ?? 0;
    double firstAmount = parse(firstText) ?? 0;
    double secondAmount = sameCurrency
        ? splitPaymentRemainder(total, firstAmount)
        : (parse(secondText) ?? 0);
    String? problem = wallets.length < 2
        ? "Add a second wallet first (More → Wallets)"
        : first == null || second == null || first.walletPk == second.walletPk
            ? "Choose two different wallets"
            : sameCurrency && total <= 0
                ? "Enter the total"
                : firstAmount <= 0
                    ? "Enter how much " + first.name + " paid"
                    : sameCurrency && firstAmount >= total
                        ? first.name + " can't pay all of it, or it's not split"
                        : secondAmount <= 0
                            ? "Enter how much " + second.name + " paid"
                            : description.trim() == ""
                                ? "Add a description"
                                : null;

    String money(double amount, TransactionWallet? wallet) =>
        convertToMoney(allWallets, amount,
            currencyKey: wallet?.currency, decimals: wallet?.decimals);

    Widget label(String text) => Padding(
          padding: const EdgeInsetsDirectional.only(
              start: 20, end: 20, top: 16, bottom: 6),
          child: TextFont(
            text: text,
            fontSize: 15,
            fontWeight: FontWeight.bold,
            textColor: getColor(context, "textLight"),
          ),
        );
    Widget walletChips(String? selected, void Function(String) onSelected) =>
        SelectChips(
          allowMultipleSelected: false,
          items: wallets,
          getLabel: (TransactionWallet w) => w.name,
          getSelected: (TransactionWallet w) => w.walletPk == selected,
          onSelected: (TransactionWallet w) =>
              setState(() => onSelected(w.walletPk)),
        );
    // Keyed, so a field keeps its own text when the total field comes and goes
    TextInput amountInput(
            String key, String labelText, void Function(String) onChanged) =>
        TextInput(
          key: ValueKey(key),
          labelText: labelText,
          numbersOnly: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          onChanged: (value) => setState(() => onChanged(value)),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.payments_outlined
              : Icons.payments_rounded,
        );

    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Split payment",
      listWidgets: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 4),
          child: TextFont(
            text:
                "Paid for one thing from two wallets? Each wallet gets its own part, and the all wallets daily log shows it as one line.",
            fontSize: 14,
            maxLines: 5,
            textColor: getColor(context, "textLight"),
          ),
        ),
        SizedBox(height: 10),
        TextInput(
          key: ValueKey("description"),
          labelText: "Description",
          textCapitalization: TextCapitalization.sentences,
          onChanged: (value) => setState(() => description = value),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.description_outlined
              : Icons.description_rounded,
        ),
        if (sameCurrency) ...[
          SizedBox(height: 10),
          amountInput(
              "total",
              "Total" +
                  (first?.currency == null
                      ? ""
                      : " (" + first!.currency!.toUpperCase() + ")"),
              (value) => totalText = value),
        ],
        label("First wallet"),
        walletChips(firstWalletPk, (pk) => firstWalletPk = pk),
        SizedBox(height: 8),
        amountInput("first", (first?.name ?? "First wallet") + " paid",
            (value) => firstText = value),
        label("Second wallet"),
        walletChips(secondWalletPk, (pk) => secondWalletPk = pk),
        if (sameCurrency == false) ...[
          SizedBox(height: 8),
          amountInput(
              "second",
              (second?.name ?? "Second wallet") +
                  " paid (" +
                  (second?.currency?.toUpperCase() ?? "") +
                  ")",
              (value) => secondText = value),
        ],
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 14),
          child: Container(
            decoration: BoxDecoration(
              color: getColor(context, "standardContainerColor"),
              borderRadius: BorderRadiusDirectional.circular(18),
            ),
            padding: const EdgeInsetsDirectional.all(16),
            child: problem != null
                ? TextFont(
                    text: problem,
                    fontSize: 15,
                    maxLines: 3,
                    textColor: getColor(context, "textLight"),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFont(
                        text:
                            first!.name + " pays " + money(firstAmount, first),
                        fontSize: 16,
                      ),
                      TextFont(
                        text: second!.name +
                            " pays " +
                            money(secondAmount, second),
                        fontSize: 16,
                      ),
                      if (sameCurrency)
                        TextFont(
                          text: "Total " + money(total, first),
                          fontSize: 14,
                          textColor: getColor(context, "textLight"),
                        ),
                    ],
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
          child: Row(
            children: [
              Expanded(
                child: Button(
                  label: getWordedDate(date),
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  textColor: Theme.of(context).colorScheme.onSecondaryContainer,
                  icon: appStateSettings["outlinedIcons"]
                      ? Icons.calendar_month_outlined
                      : Icons.calendar_month_rounded,
                  onTap: () async {
                    DateTime? picked =
                        await showCustomDatePicker(context, date);
                    if (picked != null && mounted)
                      setState(() => date = DateTime(picked.year, picked.month,
                          picked.day, date.hour, date.minute));
                  },
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Button(
                  label: category?.name ?? "Category",
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  textColor: Theme.of(context).colorScheme.onSecondaryContainer,
                  onTap: pickCategory,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 12),
          child: Opacity(
            opacity: problem == null && !saving ? 1 : 0.5,
            child: Button(
              label: "Save",
              expandedLayout: true,
              onTap: () {
                if (problem != null || saving) return;
                save(firstAmount, secondAmount);
              },
            ),
          ),
        ),
        SizedBox(height: 40),
      ],
    );
  }

  Future<bool> pickCategory() async {
    MainAndSubcategory picked = await selectCategorySequence(
      context,
      selectedCategory: category,
      setSelectedCategory: (_) {},
      selectedSubCategory: subCategory,
      setSelectedSubCategory: (_) {},
      selectedIncomeInitial: false,
      allowReorder: false,
    );
    if (picked.main == null || !mounted) return false;
    setState(() {
      category = picked.main;
      subCategory = picked.sub;
    });
    return true;
  }

  Future save(double firstAmount, double secondAmount) async {
    setState(() => saving = true);
    try {
      // Learned from earlier titles, else ask, like the rest of the app
      category ??= (await database.getSimilarAssociatedTitles(
              title: description.trim(), limit: 1))
          .firstOrNull
          ?.category;
      if (category == null && await pickCategory() == false) return;
      await recordSplitPayment(
        name: description.trim(),
        note: "",
        categoryPk: category!.categoryPk,
        subCategoryPk: subCategory?.categoryPk,
        date: date,
        parts: [
          SplitPaymentPart(walletPk: firstWalletPk!, amount: firstAmount),
          SplitPaymentPart(walletPk: secondWalletPk!, amount: secondAmount),
        ],
      );
      openSnackbar(SnackbarMessage(
        title: "Split payment added",
        description: description.trim(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.call_split_outlined
            : Icons.call_split_rounded,
      ));
      if (mounted) popRoute(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}
