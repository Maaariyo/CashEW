import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/friends.dart';
import 'package:budget/struct/groupTrips.dart';
import 'package:budget/struct/quickAdd.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splits.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/selectAmount.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/appLinks.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

const List<String> quickAddExamples = [
  "250 taxi",
  "1.2k groceries yesterday",
  "80 coffee #dining",
  "+50000 salary",
  "450 dinner on friday",
];

// A line in "Added just now"
class QuickAddedRow {
  QuickAddedRow(this.name, this.amount, this.walletPk, {this.note});
  final String name;
  // Signed, what it cost you
  final double amount;
  final String? walletPk;
  // "Split with Riya, Aman" or "Riya paid, split with Riya, Aman"
  final String? note;
}

// Log a transaction from one line of text. The category comes from a
// #hashtag or from titles used before; otherwise it is asked for on save.
class QuickAddPage extends StatefulWidget {
  const QuickAddPage({super.key});

  @override
  State<QuickAddPage> createState() => _QuickAddPageState();
}

class _QuickAddPageState extends State<QuickAddPage> {
  TextEditingController controller = TextEditingController();
  FocusNode focusNode = FocusNode();
  QuickAddEntry? entry;
  String? guessedCategory;
  Budget? activeTrip;
  // Loaded the first time an @name is typed
  List<Objective>? friends;
  List<QuickAddedRow> added = [];
  bool saving = false;

  @override
  void initState() {
    super.initState();
    getActiveTrip().then((trip) {
      if (mounted) setState(() => activeTrip = trip);
    });
    // Friends already in use: load them now for the @name example. Otherwise
    // wait for an @name, since loading turns on per-person loans
    if (appStateSettings["longTermLoansDifferenceFeature"] == true)
      loadFriends();
  }

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  void onChanged(String text) {
    QuickAddEntry parsed = parseQuickAdd(text,
        now: DateTime.now(), decimalSeparator: getDecimalSeparator());
    setState(() => entry = text.trim() == "" ? null : parsed);
    guessCategory(parsed);
    if (parsed.isSplit && friends == null) loadFriends();
  }

  Future loadFriends() async {
    List<Objective> list = await getFriends();
    if (mounted) setState(() => friends = list);
  }

  // Typed name -> friend id, null when there's no single friend by that name
  Map<String, String?> matchedFriends(QuickAddEntry entry) => matchFriendNames([
        for (String name in entry.mentions)
          if (isGroupMention(name) == false) name
      ], {
        for (Objective f in friends ?? []) f.objectivePk: f.name
      });

  // "@all" (or @everyone, @group, @trip) is everyone on the group trip
  bool mentionsGroup(QuickAddEntry entry) => entry.mentions.any(isGroupMention);

  List<String> groupMembers(QuickAddEntry entry) {
    Budget? trip = tripFor(entry);
    if (trip == null) return [];
    // Only friends that still exist
    return getTripMembers(trip.budgetPk)
        .where((id) => (friends ?? []).any((f) => f.objectivePk == id))
        .toList();
  }

  // Why a split can't be added yet, null when it can
  String? splitProblem(QuickAddEntry entry) {
    if (!entry.isSplit) return null;
    if (entry.income) return "Splits are for expenses, remove the + or @names";
    if (friends == null) return "Finding your friends…";
    if (mentionsGroup(entry) && groupMembers(entry).isEmpty)
      return "@all splits with everyone on the trip: add members to the active trip in Trek & Travel → Group";
    List<String> unknown = [
      for (MapEntry<String, String?> match in matchedFriends(entry).entries)
        if (match.value == null) match.key
    ];
    if (unknown.isEmpty) return null;
    return "No single friend called " +
        unknown.map((name) => "\"" + name + "\"").join(", ") +
        ". Add them in Friends, or type a full name like @Riya_Sharma";
  }

  int walletDecimals() =>
      Provider.of<AllWallets>(context, listen: false)
          .indexedByPk[appStateSettings["selectedWalletPk"]]
          ?.decimals ??
      2;

  // Equal shares for you and everyone mentioned
  Map<String, double>? splitShares(QuickAddEntry entry) {
    if (splitProblem(entry) != null || (entry.amount ?? 0) <= 0) return null;
    List<String> ids = [
      splitMeId,
      if (mentionsGroup(entry)) ...groupMembers(entry),
      for (String? id in matchedFriends(entry).values)
        if (id != null) id
    ].toSet().toList();
    SplitResult result = splitExpense(
      total: entry.amount!,
      method: SplitMethod.equally,
      participants: [for (String id in ids) SplitParticipant(id)],
      decimals: walletDecimals(),
    );
    return result.isValid ? result.shares : null;
  }

  // Who paid: you, or the friend named with "@riya paid"
  String payerId(QuickAddEntry entry) => entry.payer == null
      ? splitMeId
      : matchedFriends(entry)[entry.payer!] ?? splitMeId;

  String friendName(String id) => id == splitMeId
      ? "You"
      : (friends ?? [])
              .where((f) => f.objectivePk == id)
              .map((f) => f.name)
              .firstOrNull ??
          "";

  // Shows which category will be used, like processAddTransactionFromParams
  // picks it
  Future guessCategory(QuickAddEntry parsed) async {
    String? name;
    if (parsed.category != null) {
      name = (await database.getRelatingCategory(parsed.category!))?.name;
    } else if (parsed.title != "") {
      name = (await database.getSimilarAssociatedTitles(
              title: parsed.title, limit: 1))
          .firstOrNull
          ?.category
          .name;
    }
    if (mounted && entry == parsed) setState(() => guessedCategory = name);
  }

  bool canAdd(QuickAddEntry? entry) =>
      entry != null && (entry.amount ?? 0) > 0 && splitProblem(entry) == null;

  // Split equally. If you paid, each friend owes you their share; if a friend
  // paid, you owe them yours. Your share is your expense either way, recorded
  // the same way as Friends > Add expense
  Future<QuickAddedRow?> addSplit(QuickAddEntry current, DateTime? date) async {
    Map<String, double>? shares = splitShares(current);
    if (shares == null) return null;
    String description = current.title == "" ? "Split" : current.title;
    TransactionCategory? category;
    if (current.category != null)
      category = await database.getRelatingCategory(current.category!);
    if (category == null && current.title != "")
      category = (await database.getSimilarAssociatedTitles(
              title: current.title, limit: 1))
          .firstOrNull
          ?.category;
    if (category == null) {
      category = (await selectCategorySequence(
        context,
        selectedCategory: null,
        setSelectedCategory: (_) {},
        selectedSubCategory: null,
        setSelectedSubCategory: (_) {},
        selectedIncomeInitial: false,
        allowReorder: false,
      ))
          .main;
    }
    if (category == null || !mounted) return null;
    List<String> ids = shares.keys.toList();
    String paidBy = payerId(current);
    AllWallets allWallets = Provider.of<AllWallets>(context, listen: false);
    String note = "Split equally, paid by " +
        friendName(paidBy) +
        ": " +
        [
          for (String id in ids)
            friendName(id) + " " + convertToMoney(allWallets, shares[id] ?? 0)
        ].join(", ");
    String walletPk = appStateSettings["selectedWalletPk"];
    await recordSplitExpense(
      description: description,
      payerId: paidBy,
      plan: planSplit(payerId: paidBy, shares: shares),
      groupShares: shares,
      friendNames: {for (Objective f in friends ?? []) f.objectivePk: f.name},
      note: note,
      categoryPk: category.categoryPk,
      subCategoryPk: null,
      walletPk: walletPk,
      date: date ?? DateTime.now(),
    );
    return QuickAddedRow(
      description,
      -(shares[splitMeId] ?? 0),
      walletPk,
      note: (paidBy == splitMeId
              ? "Split"
              : friendName(paidBy) + " paid, split") +
          " with " +
          [
            for (String id in ids)
              if (id != splitMeId) friendName(id)
          ].join(", "),
    );
  }

  Future add() async {
    QuickAddEntry? current = entry;
    if (current == null || !canAdd(current) || saving) return;
    setState(() => saving = true);
    Transaction? transaction;
    QuickAddedRow? row;
    try {
      DateTime now = DateTime.now();
      DateTime? date = current.date == null
          ? null
          : DateTime(current.date!.year, current.date!.month, current.date!.day,
              now.hour, now.minute, now.second);
      if (current.isSplit) {
        row = await addSplit(current, date);
      } else {
        transaction = await addSingle(current, date);
        if (transaction != null)
          row = QuickAddedRow(
              transaction.name, transaction.amount, transaction.walletFk);
      }
    } catch (e) {
      print("Quick Add failed: " + e.toString());
    }
    if (!mounted) return;
    setState(() {
      saving = false;
      if (row != null) {
        added.insert(0, row);
        controller.clear();
        entry = null;
        guessedCategory = null;
      }
    });
    focusNode.requestFocus();
  }

  // The active trip when this entry is an expense dated within it
  Budget? tripFor(QuickAddEntry entry) => activeTrip != null &&
          entry.income == false &&
          tripCoversDate(activeTrip!, entry.date ?? DateTime.now())
      ? activeTrip
      : null;

  Future<Transaction?> addSingle(QuickAddEntry current, DateTime? date) async {
    // Trek & Travel: added to the trip in the same write
    return await processAddTransactionFromParams(
      context,
      {
        "amount": current.signedAmount.toString(),
        if (current.title != "") "title": current.title,
        if (date != null) "date": date.toIso8601String(),
        if (current.category != null) "category": current.category,
      },
      sharedReferenceBudgetPk: tripFor(current)?.budgetPk,
    );
  }

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    TransactionWallet? wallet =
        allWallets.indexedByPk[appStateSettings["selectedWalletPk"]];
    QuickAddEntry? current = entry;
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Quick Add",
      listWidgets: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 4),
          child: TextFont(
            text:
                "Type an amount and what it was for. Add a date like \"yesterday\" or \"on friday\", a #category, + for income, or @names to split it equally with friends (\"@riya paid\" if they paid).",
            fontSize: 14,
            maxLines: 5,
            textColor: getColor(context, "textLight"),
          ),
        ),
        SizedBox(height: 10),
        TextInput(
          labelText: "250 taxi yesterday",
          controller: controller,
          focusNode: focusNode,
          autoFocus: true,
          onChanged: onChanged,
          onSubmitted: (_) => add(),
          textInputAction: TextInputAction.done,
          icon: appStateSettings["outlinedIcons"]
              ? Icons.bolt_outlined
              : Icons.bolt_rounded,
        ),
        if (current == null)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 13, vertical: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (String example in [
                  ...quickAddExamples,
                  if ((friends ?? []).isNotEmpty)
                    "900 dinner @" +
                        friends!.first.name.trim().split(RegExp(r'\s+')).first,
                ])
                  ActionChip(
                    label: TextFont(text: example, fontSize: 14),
                    onPressed: () {
                      controller.text = example;
                      onChanged(example);
                    },
                  ),
              ],
            ),
          ),
        if (current != null)
          QuickAddPreview(
            entry: current,
            category: guessedCategory,
            walletName: wallet?.name,
            tripName: tripFor(current)?.name,
            splitProblem: splitProblem(current),
            splitPayerName: friendName(payerId(current)),
            splitShares: [
              for (MapEntry<String, double> share
                  in splitShares(current)?.entries ?? [])
                (friendName(share.key), share.value)
            ],
          ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 8),
          child: Opacity(
            opacity: canAdd(current) && !saving ? 1 : 0.5,
            child: Button(
              label: current == null || canAdd(current)
                  ? (current?.isSplit == true ? "Add split" : "Add")
                  : (current.amount ?? 0) <= 0
                      ? "Add an amount"
                      : "Check the @names",
              expandedLayout: true,
              onTap: add,
            ),
          ),
        ),
        if (added.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 20, end: 20, top: 18, bottom: 4),
            child: TextFont(
              text: "Added just now",
              fontSize: 15,
              fontWeight: FontWeight.bold,
              textColor: getColor(context, "textLight"),
            ),
          ),
        for (QuickAddedRow row in added)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 20, vertical: 4),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: getColor(context, "incomeAmount"),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFont(
                        text: row.name == "" ? "—" : row.name,
                        fontSize: 15,
                      ),
                      if (row.note != null)
                        TextFont(
                          text: row.note!,
                          fontSize: 13,
                          maxLines: 2,
                          textColor: getColor(context, "textLight"),
                        ),
                    ],
                  ),
                ),
                TextFont(
                  text: convertToMoney(allWallets, row.amount,
                      currencyKey:
                          allWallets.indexedByPk[row.walletPk]?.currency),
                  fontSize: 15,
                  textColor: row.amount > 0
                      ? getColor(context, "incomeAmount")
                      : getColor(context, "expenseAmount"),
                ),
              ],
            ),
          ),
        SizedBox(height: 40),
      ],
    );
  }
}

class QuickAddPreview extends StatelessWidget {
  const QuickAddPreview({
    required this.entry,
    required this.category,
    required this.walletName,
    required this.tripName,
    this.splitProblem,
    this.splitPayerName = "You",
    this.splitShares = const [],
    super.key,
  });
  final QuickAddEntry entry;
  final String? category;
  final String? walletName;
  final String? tripName;
  // Set for a split that can't be added yet
  final String? splitProblem;
  // "You" or the friend who paid
  final String splitPayerName;
  // (name, share) for each person, you first
  final List<(String, double)> splitShares;

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    Widget row(String label, String value, {Color? color, int maxLines = 2}) =>
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 90,
                child: TextFont(
                  text: label,
                  fontSize: 14,
                  textColor: getColor(context, "textLight"),
                ),
              ),
              Expanded(
                child: TextFont(
                  text: value,
                  fontSize: 15,
                  maxLines: maxLines,
                  textColor: color,
                ),
              ),
            ],
          ),
        );
    return Padding(
      padding:
          const EdgeInsetsDirectional.symmetric(horizontal: 13, vertical: 10),
      child: Container(
        decoration: BoxDecoration(
          color: getColor(context, "standardContainerColor"),
          borderRadius: BorderRadiusDirectional.circular(18),
        ),
        padding:
            const EdgeInsetsDirectional.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          children: [
            row(
              entry.isSplit
                  ? "Total"
                  : entry.income
                      ? "Income"
                      : "Expense",
              entry.amount == null
                  ? "No amount yet"
                  : convertToMoney(allWallets, entry.amount!),
              color: entry.amount == null
                  ? getColor(context, "textLight")
                  : entry.income
                      ? getColor(context, "incomeAmount")
                      : getColor(context, "expenseAmount"),
            ),
            row("Title", entry.title == "" ? "—" : entry.title),
            row("Date", getWordedDate(entry.date ?? DateTime.now())),
            row(
              "Category",
              category ??
                  (entry.category != null
                      ? "No \"" +
                          entry.category! +
                          "\" category, asked when you add it"
                      : "Asked when you add it"),
            ),
            if (walletName != null) row("Wallet", walletName!),
            if (tripName != null) row("Trip", tripName!),
            if (entry.isSplit && splitProblem != null)
              row("Split", splitProblem!,
                  color: getColor(context, "expenseAmount"), maxLines: 5),
            if (entry.isSplit && splitProblem == null && splitShares.isNotEmpty)
              row(
                "Split",
                "Equally, " +
                    (splitPayerName == "You" ? "you" : splitPayerName) +
                    " paid: " +
                    [
                      for ((String, double) share in splitShares)
                        share.$1 + " " + convertToMoney(allWallets, share.$2)
                    ].join(" · "),
                maxLines: 5,
              ),
          ],
        ),
      ),
    );
  }
}
