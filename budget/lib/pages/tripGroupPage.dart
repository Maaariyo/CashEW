import 'package:budget/widgets/upiPay.dart';
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/friendsPage.dart';
import 'package:budget/struct/friends.dart';
import 'package:budget/struct/groupTrips.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splits.dart';
import 'package:budget/struct/tripLedger.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectChips.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// A group trip: who's on it, who owes whom for the trip, and the fewest
// payments that settle it
class TripGroupPage extends StatefulWidget {
  const TripGroupPage({required this.trip, super.key});
  final Budget trip;

  @override
  State<TripGroupPage> createState() => _TripGroupPageState();
}

class _TripGroupPageState extends State<TripGroupPage> {
  List<Objective> friends = [];
  List<String> members = [];
  List<TripLedgerEntry> ledger = [];
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future load() async {
    List<Objective> list = await getFriends();
    if (!mounted) return;
    List<TripLedgerEntry> entries = await loadTripLedgerInPrimary(
        widget.trip.budgetPk, Provider.of<AllWallets>(context, listen: false));
    // Members whose friend was deleted drop off the trip
    List<String> stored = getTripMembers(widget.trip.budgetPk);
    List<String> current =
        stored.where((id) => list.any((f) => f.objectivePk == id)).toList();
    if (current.length != stored.length)
      await setTripMembers(widget.trip.budgetPk, current);
    if (!mounted) return;
    setState(() {
      friends = list;
      members = current;
      ledger = entries;
      loaded = true;
    });
  }

  String nameOf(String id) => id == splitMeId
      ? "You"
      : friends
              .where((f) => f.objectivePk == id)
              .map((f) => f.name)
              .firstOrNull ??
          "Removed friend";

  Future toggleMember(Objective friend) async {
    List<String> updated = members.contains(friend.objectivePk)
        ? (List.of(members)..remove(friend.objectivePk))
        : [...members, friend.objectivePk];
    await setTripMembers(widget.trip.budgetPk, updated);
    if (mounted) setState(() => members = updated);
  }

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    int decimals = allWallets
            .indexedByPk[appStateSettings["selectedWalletPk"]]?.decimals ??
        2;
    String money(double amount) => convertToMoney(allWallets, amount);
    Map<String, double> net = tripNetBalances(ledger, decimals: decimals);
    // Everyone on the trip shows, even before the first expense: you first,
    // then members, then anyone else in the ledger
    Map<String, double> ordered = {
      for (String id in [splitMeId, ...members]) id: net[id] ?? 0
    };
    for (MapEntry<String, double> entry in net.entries)
      ordered.putIfAbsent(entry.key, () => entry.value);
    net = ordered;
    // Your part matches Friends (pairwise); the rest is simplified
    List<TripTransfer> plan =
        tripSettlePlan(ledger, meId: splitMeId, decimals: decimals);
    List<TripLedgerEntry> expenses =
        ledger.where((e) => e.settlement == false).toList().reversed.toList();
    double spent = expenses.fold(0, (a, e) => a + e.total);

    Widget label(String text) => Padding(
          padding: const EdgeInsetsDirectional.only(
              start: 20, end: 20, top: 18, bottom: 6),
          child: TextFont(
            text: text,
            fontSize: 15,
            fontWeight: FontWeight.bold,
            textColor: getColor(context, "textLight"),
          ),
        );
    Widget card(List<Widget> children) => Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 4),
          child: Container(
            decoration: BoxDecoration(
              color: getColor(context, "standardContainerColor"),
              borderRadius: BorderRadiusDirectional.circular(18),
            ),
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        );
    Widget line(String left, String right, {Color? color}) => Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: TextFont(text: left, fontSize: 15, maxLines: 2),
              ),
              TextFont(
                text: right,
                fontSize: 15,
                fontWeight: FontWeight.bold,
                textColor: color,
              ),
            ],
          ),
        );

    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: widget.trip.name + " group",
      listWidgets: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 20, vertical: 4),
          child: TextFont(
            text:
                "While this trip is active, shared expenses from Friends → Add expense, or Quick Add with @all (\"900 dinner @all\"), are split between everyone on the trip. This page tracks what everyone owes, not just what involves you.",
            fontSize: 14,
            maxLines: 6,
            textColor: getColor(context, "textLight"),
          ),
        ),
        label("Who's on this trip"),
        if (loaded && friends.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
            child: TextFont(
              text: "Add friends first",
              fontSize: 15,
              textColor: getColor(context, "textLight"),
            ),
          ),
        SelectChips(
          allowMultipleSelected: true,
          items: friends,
          getLabel: (Objective f) => f.name,
          getSelected: (Objective f) => members.contains(f.objectivePk),
          onSelected: (Objective f) => toggleMember(f),
          extraWidgetAfter: SelectChipsAddButtonExtraWidget(
            openPage: null,
            onTap: () async {
              Objective? friend = await openAddFriendPopup(context);
              if (friend == null) return;
              await load();
              if (!members.contains(friend.objectivePk)) toggleMember(friend);
            },
          ),
        ),
        if (members.isNotEmpty) ...[
          label("Balances"),
          card([
            for (MapEntry<String, double> entry in net.entries)
              line(
                nameOf(entry.key),
                entry.value > 0.004
                    ? "gets back " + money(entry.value)
                    : entry.value < -0.004
                        ? "owes " + money(-entry.value)
                        : "settled",
                color: entry.value > 0.004
                    ? getColor(context, "incomeAmount")
                    : entry.value < -0.004
                        ? getColor(context, "expenseAmount")
                        : getColor(context, "textLight"),
              ),
            if (spent > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 6),
                child: TextFont(
                  text: "Shared expenses: " + money(spent),
                  fontSize: 13,
                  textColor: getColor(context, "textLight"),
                ),
              ),
          ]),
          label("To settle the trip"),
          card([
            if (plan.isEmpty)
              TextFont(
                text: "Everyone is settled",
                fontSize: 15,
                textColor: getColor(context, "textLight"),
              ),
            for (TripTransfer transfer in plan)
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFont(
                        text: nameOf(transfer.from) +
                            (transfer.from == splitMeId ? " pay " : " pays ") +
                            nameOf(transfer.to) +
                            " " +
                            money(transfer.amount),
                        fontSize: 15,
                        maxLines: 2,
                      ),
                    ),
                    // UPI (rupees only): pay from a UPI app, or ask to be paid
                    if (upiAvailable(context) &&
                        transfer.from == splitMeId &&
                        friendById(transfer.to) != null) ...[
                      LowKeyButton(
                        text: "Pay",
                        onTap: () => payWithUpi(transfer),
                      ),
                      SizedBox(width: 6),
                    ],
                    if (upiAvailable(context) && transfer.to == splitMeId) ...[
                      LowKeyButton(
                        text: "Ask",
                        onTap: () => requestWithUpi(context,
                            friendName: nameOf(transfer.from),
                            amount: transfer.amount,
                            note: widget.trip.name),
                      ),
                      SizedBox(width: 6),
                    ],
                    LowKeyButton(
                      text: "Paid",
                      onTap: () => markPaid(transfer, money(transfer.amount)),
                    ),
                  ],
                ),
              ),
          ]),
        ],
        if (expenses.isNotEmpty) ...[
          label("Shared expenses"),
          card([
            for (TripLedgerEntry entry in expenses)
              GestureDetector(
                // Expenses you weren't part of have no transaction to delete,
                // so they're removed here
                onLongPress: entry.transactionPks.isEmpty
                    ? () => removeGroupOnly(entry)
                    : null,
                child: line(
                  entry.title +
                      "\n" +
                      DateFormat.MMMd(context.locale.toString())
                          .format(entry.date) +
                      " • paid by " +
                      nameOf(entry.payerId),
                  money(entry.total),
                ),
              ),
          ]),
        ],
        SizedBox(height: 40),
      ],
    );
  }

  Future removeGroupOnly(TripLedgerEntry entry) async {
    dynamic result = await openPopup(
      context,
      title: "Remove " + entry.title + "?",
      description: "It's removed from the trip's balances.",
      onSubmitLabel: "Remove",
      onSubmit: () => popRoute(context, true),
      onCancelLabel: "cancel".tr(),
      onCancel: () => popRoute(context),
    );
    if (result != true) return;
    await saveTripLedger(widget.trip.budgetPk, [
      for (TripLedgerEntry e in getTripLedger(widget.trip.budgetPk))
        if (e.id != entry.id) e
    ]);
    await load();
  }

  Future markPaid(TripTransfer transfer, String amountText) async {
    bool involvesYou = transfer.from == splitMeId || transfer.to == splitMeId;
    dynamic result = await openPopup(
      context,
      title: nameOf(transfer.from) +
          " paid " +
          nameOf(transfer.to) +
          " " +
          amountText +
          "?",
      description: involvesYou
          ? "Recorded for the trip, and as a repayment in Friends."
          : "Recorded for the trip.",
      onSubmitLabel: "Mark paid",
      onSubmit: () => popRoute(context, true),
      onCancelLabel: "cancel".tr(),
      onCancel: () => popRoute(context),
    );
    if (result != true || !mounted) return;
    await recordPaid(transfer);
  }

  Objective? friendById(String id) =>
      friends.where((f) => f.objectivePk == id).firstOrNull;

  Future payWithUpi(TripTransfer transfer) async {
    Objective? friend = friendById(transfer.to);
    if (friend == null) return;
    bool paid = await payFriendWithUpi(context,
        friend: friend, amount: transfer.amount, note: widget.trip.name);
    if (paid && mounted) await recordPaid(transfer);
  }

  Future recordPaid(TripTransfer transfer) async {
    AllWallets allWallets = Provider.of<AllWallets>(context, listen: false);
    TransactionWallet? wallet =
        allWallets.indexedByPk[appStateSettings["selectedWalletPk"]];
    if (wallet == null) return;
    await recordTripSettlement(
      trip: widget.trip,
      transfer: transfer,
      friendsById: {for (Objective f in friends) f.objectivePk: f},
      wallet: wallet,
    );
    await load();
  }
}
