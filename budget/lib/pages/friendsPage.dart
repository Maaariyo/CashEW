import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:budget/widgets/upiPay.dart';
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/billSplitter.dart';
import 'package:budget/pages/objectivePage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/friends.dart';
import 'package:budget/struct/groupTrips.dart';
import 'package:budget/struct/numberInput.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splits.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/noResults.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectAmount.dart';
import 'package:budget/widgets/selectChips.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

String _money(BuildContext context, double amount) =>
    convertToMoney(Provider.of<AllWallets>(context, listen: false), amount);

// "owes you", "you owe" or "settled up", with a colour
(String, Color) balanceStatus(BuildContext context, double balance) {
  if (balance < -0.004)
    return (
      "owes you " + _money(context, -balance),
      getColor(context, "incomeAmount")
    );
  if (balance > 0.004)
    return (
      "you owe " + _money(context, balance),
      getColor(context, "expenseAmount")
    );
  return ("settled up", getColor(context, "textLight"));
}

// "Riya owes you ₹900", "You owe Aman ₹100", "Settled up with Riya"
String balanceSentence(String name, String status) {
  if (status == "settled up") return "Settled up with " + name;
  if (status.startsWith("you owe "))
    return "You owe " + name + " " + status.substring("you owe ".length);
  return name + " " + status;
}

Future<Objective?> openAddFriendPopup(BuildContext context) async {
  String name = "";
  // Let go of the text field before the popup closes, so focus doesn't stay
  // on a removed field ("RenderBox was not laid out" on the next tap)
  void submit() {
    minimizeKeyboard(context);
    popRoute(context, true);
  }

  dynamic result = await openPopup(
    context,
    title: "Add a friend",
    descriptionWidget: Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 10),
      child: TextInput(
        labelText: "Name",
        autoFocus: true,
        padding: EdgeInsetsDirectional.zero,
        textCapitalization: TextCapitalization.words,
        onChanged: (value) => name = value,
        onSubmitted: (_) => submit(),
      ),
    ),
    onSubmitLabel: "Add",
    onSubmit: submit,
    onCancelLabel: "cancel".tr(),
    onCancel: () {
      minimizeKeyboard(context);
      popRoute(context);
    },
  );
  if (result != true || name.trim() == "") return null;
  return await addFriend(name);
}

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  Future<(List<Objective>, Map<String, double>)>? future;

  Future<(List<Objective>, Map<String, double>)> load() async {
    List<Objective> friends = await getFriends();
    AllWallets allWallets = Provider.of<AllWallets>(context, listen: false);
    return (friends, await loadFriendBalances(allWallets, friends));
  }

  // Pages can be closed while another page is open (deleting the loan closes
  // every page), so check before updating
  void refresh() {
    if (mounted) setState(() => future = load());
  }

  Future open(Widget page) async {
    await pushRoute(context, page);
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    future ??= load();
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Friends",
      actions: [
        IconButton(
          padding: EdgeInsetsDirectional.all(15),
          tooltip: "Your UPI ID",
          onPressed: () => editMyUpiId(context),
          icon: Icon(appStateSettings["outlinedIcons"]
              ? Icons.qr_code_outlined
              : Icons.qr_code_rounded),
        ),
        IconButton(
          padding: EdgeInsetsDirectional.all(15),
          tooltip: "Add a friend",
          onPressed: () async {
            await openAddFriendPopup(context);
            refresh();
          },
          icon: Icon(appStateSettings["outlinedIcons"]
              ? Icons.person_add_outlined
              : Icons.person_add_rounded),
        ),
      ],
      listWidgets: [
        FutureBuilder<(List<Objective>, Map<String, double>)>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return SizedBox.shrink();
            List<Objective> friends = snapshot.data?.$1 ?? [];
            Map<String, double> balances = snapshot.data?.$2 ?? {};
            FriendBalances totals = totalBalances(balances.values);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (friends.isNotEmpty) FriendsSummary(totals: totals),
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 13, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Button(
                          label: "Add expense",
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.call_split_outlined
                              : Icons.call_split_rounded,
                          onTap: () => open(AddSplitExpensePage()),
                        ),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Button(
                          label: "Bill splitter",
                          color:
                              Theme.of(context).colorScheme.secondaryContainer,
                          textColor: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.receipt_outlined
                              : Icons.receipt_rounded,
                          onTap: () => open(BillSplitter()),
                        ),
                      ),
                    ],
                  ),
                ),
                if (friends.isEmpty)
                  NoResults(
                    message:
                        "Add friends to split expenses with them and keep track of who owes whom",
                  ),
                for (Objective friend in friends)
                  FriendEntry(
                    friend: friend,
                    balance: balances[friend.objectivePk] ?? 0,
                    onTap: () => open(FriendPage(friend: friend)),
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 20, vertical: 14),
                  child: TextFont(
                    text:
                        "Friends are per-person loans, so they also appear under Loans and in the Bill Splitter. Your own share of a shared expense counts as your spending; what friends owe doesn't.",
                    fontSize: 13,
                    maxLines: 6,
                    textColor: getColor(context, "textLight"),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class FriendsSummary extends StatelessWidget {
  const FriendsSummary({required this.totals, super.key});
  final FriendBalances totals;

  @override
  Widget build(BuildContext context) {
    Widget column(String label, double amount, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFont(
                text: label,
                fontSize: 14,
                textColor: getColor(context, "textLight"),
              ),
              TextFont(
                text: _money(context, amount),
                fontSize: 24,
                fontWeight: FontWeight.bold,
                textColor: color,
              ),
            ],
          ),
        );
    return Padding(
      padding:
          const EdgeInsetsDirectional.symmetric(horizontal: 13, vertical: 6),
      child: Container(
        decoration: BoxDecoration(
          color: getColor(context, "standardContainerColor"),
          borderRadius: BorderRadiusDirectional.circular(18),
          boxShadow: boxShadowCheck(boxShadowGeneral(context)),
        ),
        padding: const EdgeInsetsDirectional.all(18),
        child: Row(
          children: [
            column("You are owed", totals.owedToYou,
                getColor(context, "incomeAmount")),
            column(
                "You owe", totals.youOwe, getColor(context, "expenseAmount")),
          ],
        ),
      ),
    );
  }
}

class FriendAvatar extends StatelessWidget {
  const FriendAvatar({required this.name, this.size = 42, super.key});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).colorScheme.primary.withOpacity(0.18),
      ),
      child: TextFont(
        text: name.trim().isEmpty ? "?" : name.trim()[0].toUpperCase(),
        fontSize: size * 0.42,
        fontWeight: FontWeight.bold,
        textColor: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class FriendEntry extends StatelessWidget {
  const FriendEntry(
      {required this.friend,
      required this.balance,
      required this.onTap,
      super.key});
  final Objective friend;
  final double balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    (String, Color) status = balanceStatus(context, balance);
    return Padding(
      padding:
          const EdgeInsetsDirectional.symmetric(horizontal: 13, vertical: 3),
      child: Tappable(
        onTap: onTap,
        borderRadius: 15,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 10, vertical: 10),
          child: Row(
            children: [
              FriendAvatar(name: friend.name),
              SizedBox(width: 14),
              Expanded(
                child: TextFont(
                  text: friend.name,
                  fontSize: 17,
                  maxLines: 1,
                ),
              ),
              TextFont(
                text: status.$1,
                fontSize: 15,
                fontWeight: FontWeight.bold,
                textColor: status.$2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FriendPage extends StatefulWidget {
  const FriendPage({required this.friend, super.key});
  final Objective friend;

  @override
  State<FriendPage> createState() => _FriendPageState();
}

class _FriendPageState extends State<FriendPage> {
  Future<(double, List<Transaction>)>? future;

  Future<(double, List<Transaction>)> load() async {
    AllWallets allWallets = Provider.of<AllWallets>(context, listen: false);
    Map<String, double> balances =
        await loadFriendBalances(allWallets, [widget.friend]);
    return (
      balances[widget.friend.objectivePk] ?? 0,
      await loadFriendActivity(widget.friend.objectivePk)
    );
  }

  Future open(Widget page) async {
    await pushRoute(context, page);
    if (mounted) setState(() => future = load());
  }

  @override
  Widget build(BuildContext context) {
    future ??= load();
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: widget.friend.name,
      actions: [
        IconButton(
          padding: EdgeInsetsDirectional.all(15),
          tooltip: "Open in Loans",
          onPressed: () =>
              open(ObjectivePage(objectivePk: widget.friend.objectivePk)),
          icon: Icon(appStateSettings["outlinedIcons"]
              ? Icons.open_in_new_outlined
              : Icons.open_in_new_rounded),
        ),
      ],
      listWidgets: [
        FutureBuilder<(double, List<Transaction>)>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return SizedBox.shrink();
            double balance = snapshot.data?.$1 ?? 0;
            List<Transaction> activity = snapshot.data?.$2 ?? [];
            (String, Color) status = balanceStatus(context, balance);
            AllWallets allWallets = Provider.of<AllWallets>(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 20, vertical: 4),
                  child: TextFont(
                    text: status.$1 == "settled up"
                        ? "You're settled up"
                        : balanceSentence(widget.friend.name, status.$1),
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    maxLines: 2,
                    textColor: status.$2,
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 13, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Button(
                          label: "Settle up",
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.handshake_outlined
                              : Icons.handshake_rounded,
                          onTap: () => open(SettleUpPage(
                              friend: widget.friend, balance: balance)),
                        ),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Button(
                          label: "Add expense",
                          color:
                              Theme.of(context).colorScheme.secondaryContainer,
                          textColor: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                          onTap: () => open(AddSplitExpensePage(
                              initialFriend: widget.friend)),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                      start: 13, end: 13, bottom: 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: LowKeyButton(
                      text: friendUpiId(widget.friend.objectivePk) == null
                          ? "Add UPI ID"
                          : "UPI ID: " +
                              friendUpiId(widget.friend.objectivePk)!,
                      onTap: () async {
                        await editFriendUpiId(context, widget.friend);
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
                // Splitwise style reminder through the share sheet
                if (balance < -0.004)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                        start: 13, end: 13, bottom: 8),
                    child: Builder(builder: (boxContext) {
                      return Button(
                        label: "Remind " + widget.friend.name,
                        expandedLayout: true,
                        color: Theme.of(context).colorScheme.secondaryContainer,
                        textColor:
                            Theme.of(context).colorScheme.onSecondaryContainer,
                        icon: appStateSettings["outlinedIcons"]
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_active_rounded,
                        onTap: () => shareToClipboard(
                          "Hi " +
                              widget.friend.name +
                              ", just a reminder that you owe me " +
                              _money(context, -balance) +
                              (activity.isNotEmpty &&
                                      activity.first.categoryFk != "0"
                                  ? " (latest: " +
                                      activity.first.name.split(" · ").first +
                                      ")"
                                  : "") +
                              ". Thanks!",
                          context: boxContext,
                        ),
                      );
                    }),
                  ),
                if (activity.isEmpty)
                  NoResults(
                      message: "Nothing with " + widget.friend.name + " yet"),
                for (Transaction t in activity)
                  Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 20, vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextFont(text: t.name, fontSize: 16, maxLines: 2),
                              TextFont(
                                text: getWordedDate(t.dateCreated),
                                fontSize: 13,
                                textColor: getColor(context, "textLight"),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            TextFont(
                              text: t.categoryFk == "0"
                                  ? "settled"
                                  : t.amount < 0
                                      ? "you lent"
                                      : "you borrowed",
                              fontSize: 12,
                              textColor: getColor(context, "textLight"),
                            ),
                            TextFont(
                              text: convertToMoney(allWallets, t.amount.abs(),
                                  currencyKey: allWallets
                                      .indexedByPk[t.walletFk]?.currency),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              textColor: t.categoryFk == "0"
                                  ? getColor(context, "textLight")
                                  : t.amount < 0
                                      ? getColor(context, "incomeAmount")
                                      : getColor(context, "expenseAmount"),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class AddSplitExpensePage extends StatefulWidget {
  const AddSplitExpensePage({this.initialFriend, super.key});
  final Objective? initialFriend;

  @override
  State<AddSplitExpensePage> createState() => _AddSplitExpensePageState();
}

class _AddSplitExpensePageState extends State<AddSplitExpensePage> {
  List<Objective> friends = [];
  String description = "";
  String amountText = "";
  String payerId = splitMeId;
  late List<String> participantIds = [
    splitMeId,
    if (widget.initialFriend != null) widget.initialFriend!.objectivePk
  ];
  SplitMethod method = SplitMethod.equally;
  // Typed numbers per split method, so switching Exact -> Percent doesn't
  // reuse amounts as percentages
  Map<SplitMethod, Map<String, String>> valuesByMethod = {};
  Map<String, String> get values => valuesByMethod[method] ??= {};
  DateTime date = DateTime.now();
  TransactionCategory? category;
  TransactionCategory? subCategory;
  bool saving = false;

  // The active group trip, whose members are preselected
  Budget? groupTrip;

  @override
  void initState() {
    super.initState();
    getFriends().then((list) {
      if (mounted) setState(() => friends = list);
    });
    if (widget.initialFriend == null)
      getGroupTripForDate(date).then((trip) async {
        if (trip == null || mounted == false) return;
        // Only members whose friend still exists
        Set<String> known = {
          for (Objective f in await getFriends()) f.objectivePk
        };
        if (mounted == false) return;
        setState(() {
          groupTrip = trip;
          participantIds = [
            splitMeId,
            ...getTripMembers(trip.budgetPk).where(known.contains)
          ];
        });
      });
  }

  String nameOf(String id) => id == splitMeId
      ? "You"
      : friends
              .where((f) => f.objectivePk == id)
              .map((f) => f.name)
              .firstOrNull ??
          "";

  // Participants in a stable order: you first, then friends by name
  List<String> get orderedParticipants => [
        if (participantIds.contains(splitMeId)) splitMeId,
        for (Objective friend in friends)
          if (participantIds.contains(friend.objectivePk)) friend.objectivePk,
      ];

  TransactionWallet? get wallet =>
      Provider.of<AllWallets>(context, listen: false)
          .indexedByPk[appStateSettings["selectedWalletPk"]];

  SplitResult get result => splitExpense(
        total: parseTypedNumber(amountText,
                decimalSeparator: getDecimalSeparator()) ??
            0,
        method: method,
        participants: [
          for (String id in orderedParticipants)
            SplitParticipant(id, value: valueFor(id))
        ],
        decimals: wallet?.decimals ?? 2,
      );

  // A blank shares box counts as 1 share; blanks elsewhere count as 0
  double valueFor(String id) {
    String text = values[id]?.trim() ?? "";
    if (text == "" && method == SplitMethod.shares) return 1;
    return parseTypedNumber(text, decimalSeparator: getDecimalSeparator()) ?? 0;
  }

  String methodLabel(SplitMethod m) => m == SplitMethod.equally
      ? "Equally"
      : m == SplitMethod.exact
          ? "Exact amounts"
          : m == SplitMethod.percent
              ? "Percentages"
              : "Shares";

  Future save() async {
    SplitResult split = result;
    if (!split.isValid || saving) return;
    if (description.trim() == "") {
      openSnackbarMessage("Add a description");
      return;
    }
    SplitPlan plan = planSplit(payerId: payerId, shares: split.shares);
    if (plan.isEmpty) {
      // On a group trip it still counts for settling the trip
      Budget? trip = groupTrip;
      if (trip != null &&
          isGroupTripSplit(trip.budgetPk, payerId, split.shares)) {
        setState(() => saving = true);
        try {
          await recordGroupOnlyExpense(
            trip: trip,
            description: description.trim(),
            payerId: payerId,
            shares: split.shares,
            date: date,
            currency: wallet?.currency,
          );
          if (mounted) popRoute(context);
        } finally {
          if (mounted) setState(() => saving = false);
        }
        return;
      }
      openSnackbarMessage(
          "You didn't pay and aren't part of the split, so nothing changes for you");
      return;
    }
    setState(() => saving = true);
    try {
      if (category == null) {
        // Like the rest of the app: learned from earlier titles, else ask
        category = (await database.getSimilarAssociatedTitles(
                    title: description.trim(), limit: 1))
                .firstOrNull
                ?.category ??
            (await selectCategorySequence(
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
      if (category == null) return;
      String note = "Split " +
          methodLabel(method).toLowerCase() +
          ", paid by " +
          nameOf(payerId) +
          ": " +
          [
            for (String id in orderedParticipants)
              nameOf(id) + " " + _money(context, split.shares[id] ?? 0)
          ].join(", ");
      await recordSplitExpense(
        description: description.trim(),
        payerId: payerId,
        plan: plan,
        friendNames: {for (Objective f in friends) f.objectivePk: f.name},
        note: note,
        categoryPk: category!.categoryPk,
        subCategoryPk: subCategory?.categoryPk,
        walletPk: wallet?.walletPk ?? appStateSettings["selectedWalletPk"],
        date: date,
        groupShares: split.shares,
      );
      if (mounted) popRoute(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void openSnackbarMessage(String message) {
    openPopup(context,
        title: message, onSubmitLabel: "OK", onSubmit: () => popRoute(context));
  }

  @override
  Widget build(BuildContext context) {
    List<String> everyone = [
      splitMeId,
      for (Objective f in friends) f.objectivePk
    ];
    SplitResult split = result;
    SplitPlan? plan = split.isValid
        ? planSplit(payerId: payerId, shares: split.shares)
        : null;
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
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Add expense",
      listWidgets: [
        TextInput(
          labelText: "Description",
          autoFocus: true,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (value) => setState(() => description = value),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.description_outlined
              : Icons.description_rounded,
        ),
        SizedBox(height: 10),
        TextInput(
          labelText: "Amount" +
              (wallet?.currency == null
                  ? ""
                  : " (" + wallet!.currency!.toUpperCase() + ")"),
          numbersOnly: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          onChanged: (value) => setState(() => amountText = value),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.payments_outlined
              : Icons.payments_rounded,
        ),
        label("Paid by"),
        SelectChips(
          allowMultipleSelected: false,
          items: everyone,
          getLabel: nameOf,
          getSelected: (String id) => id == payerId,
          onSelected: (String id) => setState(() => payerId = id),
        ),
        label("Split between" +
            (groupTrip == null ? "" : " (" + groupTrip!.name + " group)")),
        SelectChips(
          items: everyone,
          getLabel: nameOf,
          getSelected: (String id) => participantIds.contains(id),
          onSelected: (String id) => setState(() {
            participantIds.contains(id)
                ? participantIds.remove(id)
                : participantIds.add(id);
          }),
          extraWidgetAfter: SelectChipsAddButtonExtraWidget(
            openPage: null,
            onTap: () async {
              Objective? friend = await openAddFriendPopup(context);
              if (friend == null) return;
              List<Objective> list = await getFriends();
              setState(() {
                friends = list;
                if (!participantIds.contains(friend.objectivePk))
                  participantIds.add(friend.objectivePk);
              });
            },
          ),
        ),
        label("Split"),
        SelectChips(
          allowMultipleSelected: false,
          items: SplitMethod.values,
          getLabel: methodLabel,
          getSelected: (SplitMethod m) => m == method,
          onSelected: (SplitMethod m) => setState(() => method = m),
        ),
        if (method != SplitMethod.equally)
          for (String id in orderedParticipants)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8),
              child: TextInput(
                key: ValueKey(method.toString() + id),
                labelText: nameOf(id) +
                    (method == SplitMethod.exact
                        ? (id == splitMeId ? " pay" : " pays")
                        : method == SplitMethod.percent
                            ? " %"
                            : " shares (blank = 1)"),
                initialValue: values[id],
                numbersOnly: true,
                keyboardType: TextInputType.numberWithOptions(decimal: true),
                onChanged: (value) => setState(() => values[id] = value),
              ),
            ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 14),
          child: Container(
            decoration: BoxDecoration(
              color: getColor(context, "standardContainerColor"),
              borderRadius: BorderRadiusDirectional.circular(18),
            ),
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!split.isValid)
                  TextFont(
                    text: split.error!,
                    fontSize: 15,
                    maxLines: 3,
                    textColor: getColor(context, "expenseAmount"),
                  ),
                if (split.isValid) ...[
                  for (String id in orderedParticipants)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                              child: TextFont(text: nameOf(id), fontSize: 15)),
                          TextFont(
                            text: _money(context, split.shares[id] ?? 0),
                            fontSize: 15,
                          ),
                        ],
                      ),
                    ),
                  SizedBox(height: 10),
                  if (plan!.isEmpty)
                    TextFont(
                      text: "Nothing changes for you",
                      fontSize: 14,
                      textColor: getColor(context, "textLight"),
                    ),
                  for (MapEntry<String, double> entry
                      in plan.friendAmounts.entries)
                    TextFont(
                      text: entry.value < 0
                          ? nameOf(entry.key) +
                              " owes you " +
                              _money(context, -entry.value)
                          : "You owe " +
                              nameOf(entry.key) +
                              " " +
                              _money(context, entry.value),
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      textColor: entry.value < 0
                          ? getColor(context, "incomeAmount")
                          : getColor(context, "expenseAmount"),
                    ),
                  if (plan.myShare > 0)
                    TextFont(
                      text: "Your share of " +
                          _money(context, plan.myShare) +
                          " counts as your spending",
                      fontSize: 13,
                      maxLines: 2,
                      textColor: getColor(context, "textLight"),
                    ),
                ],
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
                    if (picked != null)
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
                  onTap: () async {
                    MainAndSubcategory picked = await selectCategorySequence(
                      context,
                      selectedCategory: category,
                      setSelectedCategory: (_) {},
                      selectedSubCategory: subCategory,
                      setSelectedSubCategory: (_) {},
                      selectedIncomeInitial: false,
                      allowReorder: false,
                    );
                    if (picked.main != null)
                      setState(() {
                        category = picked.main;
                        subCategory = picked.sub;
                      });
                  },
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 12),
          child: Opacity(
            opacity:
                split.isValid && description.trim() != "" && !saving ? 1 : 0.5,
            child: Button(
              label: "Save",
              expandedLayout: true,
              onTap: save,
            ),
          ),
        ),
        SizedBox(height: 40),
      ],
    );
  }
}

class SettleUpPage extends StatefulWidget {
  const SettleUpPage({required this.friend, required this.balance, super.key});
  final Objective friend;
  final double balance;

  @override
  State<SettleUpPage> createState() => _SettleUpPageState();
}

class _SettleUpPageState extends State<SettleUpPage> {
  // They paid you when they owe you (negative balance)
  late bool theyPaid = widget.balance <= 0;
  // In the wallet's decimals (3 for KWD) and the phone's decimal separator
  late String amountText = widget.balance.abs() < 0.0005
      ? ""
      : widget.balance
          .abs()
          .toStringAsFixed(Provider.of<AllWallets>(context, listen: false)
                  .indexedByPk[appStateSettings["selectedWalletPk"]]
                  ?.decimals ??
              2)
          .replaceAll(".", getDecimalSeparator());
  bool saving = false;

  double get amount =>
      parseTypedNumber(amountText, decimalSeparator: getDecimalSeparator()) ??
      0;

  @override
  Widget build(BuildContext context) {
    TransactionWallet? wallet = Provider.of<AllWallets>(context)
        .indexedByPk[appStateSettings["selectedWalletPk"]];
    double after = widget.balance + (theyPaid ? amount : -amount);
    (String, Color) status = balanceStatus(context, after);
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Settle up",
      listWidgets: [
        SelectChips(
          allowMultipleSelected: false,
          items: [true, false],
          getLabel: (bool they) => they
              ? widget.friend.name + " paid you"
              : "You paid " + widget.friend.name,
          getSelected: (bool they) => they == theyPaid,
          onSelected: (bool they) => setState(() => theyPaid = they),
        ),
        SizedBox(height: 10),
        TextInput(
          labelText: "Amount",
          initialValue: amountText,
          numbersOnly: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          onChanged: (value) => setState(() => amountText = value),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.payments_outlined
              : Icons.payments_rounded,
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 14),
          child: TextFont(
            text: "Afterwards: " +
                (status.$1 == "settled up"
                    ? "settled up"
                    : balanceSentence(widget.friend.name, status.$1)) +
                (wallet == null ? "" : "\nRecorded in " + wallet.name),
            fontSize: 15,
            maxLines: 3,
            textColor: status.$2,
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
          child: Opacity(
            opacity: amount > 0 && wallet != null && !saving ? 1 : 0.5,
            child: Button(
              label: "Record payment",
              expandedLayout: true,
              onTap: () async {
                if (amount <= 0 || wallet == null || saving) return;
                setState(() => saving = true);
                try {
                  await settleUp(
                    friend: widget.friend,
                    amount: theyPaid ? amount : -amount,
                    wallet: wallet,
                  );
                  if (mounted) popRoute(context);
                } finally {
                  if (mounted) setState(() => saving = false);
                }
              },
            ),
          ),
        ),
        // UPI (rupees only): pay from a UPI app, or ask them to pay you
        if (upiAvailable(context))
          Padding(
            padding:
                const EdgeInsetsDirectional.only(start: 13, end: 13, top: 10),
            child: Opacity(
              opacity: amount > 0 && wallet != null && !saving ? 1 : 0.5,
              child: Button(
                label: theyPaid
                    ? "Ask " + widget.friend.name + " to pay with UPI"
                    : "Pay " + _money(context, amount) + " with UPI",
                expandedLayout: true,
                color: Theme.of(context).colorScheme.secondaryContainer,
                textColor: Theme.of(context).colorScheme.onSecondaryContainer,
                icon: appStateSettings["outlinedIcons"]
                    ? Icons.qr_code_outlined
                    : Icons.qr_code_rounded,
                onTap: () async {
                  if (amount <= 0 || wallet == null || saving) return;
                  if (theyPaid) {
                    await requestWithUpi(context,
                        friendName: widget.friend.name,
                        amount: amount,
                        note: "Settle up");
                    return;
                  }
                  bool paid = await payFriendWithUpi(context,
                      friend: widget.friend, amount: amount, note: "Settle up");
                  if (!paid || !mounted) return;
                  setState(() => saving = true);
                  try {
                    await settleUp(
                        friend: widget.friend, amount: -amount, wallet: wallet);
                    if (mounted) popRoute(context);
                  } finally {
                    if (mounted) setState(() => saving = false);
                  }
                },
              ),
            ),
          ),
      ],
    );
  }
}
