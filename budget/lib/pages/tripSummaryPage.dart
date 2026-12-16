import 'dart:ui' as ui;

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/friends.dart';
import 'package:budget/struct/groupTrips.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splits.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:budget/struct/tripLedger.dart';
import 'package:budget/struct/tripSummary.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/saveFile.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

// Everything the summary card shows
class TripSummaryData {
  TripSummaryData({
    required this.numbers,
    required this.transfers,
    required this.names,
  });
  final TripSummaryNumbers numbers;
  // Group trips: the fewest payments that settle the trip
  final List<TripTransfer> transfers;
  final Map<String, String> names;
}

Future<TripSummaryData> loadTripSummary(
    Budget trip, AllWallets allWallets) async {
  Map<String, String> categoryNames = {
    for (TransactionCategory category in await database.getAllCategories())
      category.categoryPk: category.name
  };
  List<TripSpend> spends = [];
  for (Transaction t in await (database.select(database.transactions)
        ..where((t) =>
            t.sharedReferenceBudgetPk.equals(trip.budgetPk) &
            t.paid.equals(true)))
      .get()) {
    // Expenses only: not income, balance corrections or money lent
    if (t.income || t.amount >= 0) continue;
    if (t.categoryFk == balanceCorrectionCategoryPk) continue;
    if (t.objectiveLoanFk != null) continue;
    spends.add(TripSpend(
      date: t.dateCreated,
      amount: -t.amount *
          amountRatioToPrimaryCurrencyGivenPk(allWallets, t.walletFk),
      category: categoryNames[t.categoryFk] ?? "Other",
    ));
  }
  TripSummaryNumbers numbers = buildTripSummary(
    spends,
    start: trip.startDate,
    end: trip.endDate,
    now: DateTime.now(),
  );
  List<TripTransfer> transfers = [];
  Map<String, String> names = {splitMeId: "You"};
  if (isGroupTrip(trip.budgetPk)) {
    for (Objective friend in await getFriends()) {
      names[friend.objectivePk] = friend.name;
    }
    // Same plan as the trip's group page: your part matches Friends
    transfers = tripSettlePlan(
      await loadTripLedgerInPrimary(trip.budgetPk, allWallets),
      meId: splitMeId,
      decimals: allWallets
              .indexedByPk[appStateSettings["selectedWalletPk"]]?.decimals ??
          2,
    );
  }
  return TripSummaryData(numbers: numbers, transfers: transfers, names: names);
}

// A shareable picture of a trip: what it cost, per day and per category,
// and who still owes whom
class TripSummaryPage extends StatefulWidget {
  const TripSummaryPage({required this.trip, super.key});
  final Budget trip;

  @override
  State<TripSummaryPage> createState() => _TripSummaryPageState();
}

class _TripSummaryPageState extends State<TripSummaryPage> {
  final GlobalKey cardKey = GlobalKey();
  late Future<TripSummaryData> future = loadTripSummary(
      widget.trip, Provider.of<AllWallets>(context, listen: false));
  bool sharing = false;

  String get fileName =>
      widget.trip.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), "-") +
      "-trip-summary.png";

  Future share(BuildContext boxContext) async {
    if (sharing) return;
    setState(() => sharing = true);
    try {
      RenderRepaintBoundary boundary =
          cardKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 3);
      ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw ("Couldn't draw the summary");
      Uint8List bytes = data.buffer.asUint8List();
      if (kIsWeb) {
        await saveFile(
          boxContext: boxContext,
          dataStore: bytes,
          dataString: null,
          fileName: fileName,
          successMessage: "Trip summary saved",
          errorMessage: "Couldn't save the trip summary",
        );
      } else {
        RenderBox? box = boxContext.findRenderObject() as RenderBox?;
        await Share.shareXFiles(
          [XFile.fromData(bytes, name: fileName, mimeType: "image/png")],
          fileNameOverrides: [fileName],
          sharePositionOrigin:
              box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        );
      }
    } catch (e) {
      openSnackbar(SnackbarMessage(
        title: "Couldn't share the trip summary",
        description: e.toString(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.warning_outlined
            : Icons.warning_rounded,
      ));
    } finally {
      if (mounted) setState(() => sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageFramework(
      horizontalPaddingConstrained: true,
      dragDownToDismiss: true,
      title: "Trip summary",
      listWidgets: [
        FutureBuilder<TripSummaryData>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.data == null) return SizedBox.shrink();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 13, vertical: 4),
                  child: RepaintBoundary(
                    key: cardKey,
                    child: TripSummaryCard(
                      trip: widget.trip,
                      data: snapshot.data!,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 13, vertical: 12),
                  child: Builder(builder: (boxContext) {
                    return Opacity(
                      opacity: sharing ? 0.5 : 1,
                      child: Button(
                        label: kIsWeb ? "Save image" : "Share image",
                        expandedLayout: true,
                        icon: appStateSettings["outlinedIcons"]
                            ? Icons.ios_share_outlined
                            : Icons.ios_share_rounded,
                        onTap: () => share(boxContext),
                      ),
                    );
                  }),
                ),
              ],
            );
          },
        ),
        SizedBox(height: 40),
      ],
    );
  }
}

class TripSummaryCard extends StatelessWidget {
  const TripSummaryCard({required this.trip, required this.data, super.key});
  final Budget trip;
  final TripSummaryData data;

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    String money(double amount) => convertToMoney(allWallets, amount);
    String locale = context.locale.toString();
    TripSummaryNumbers numbers = data.numbers;
    Color primary = Theme.of(context).colorScheme.primary;
    Color light = getColor(context, "textLight");
    double maxDay = numbers.byDay.fold(0, (a, d) => d.value > a ? d.value : a);
    double maxCategory =
        numbers.byCategory.isEmpty ? 0 : numbers.byCategory.first.value;

    Widget heading(String text) => Padding(
          padding: const EdgeInsetsDirectional.only(top: 16, bottom: 6),
          child: TextFont(
            text: text,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            textColor: light,
          ),
        );
    Widget bar(String label, double value, double max, String amount) =>
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 92,
                child: TextFont(text: label, fontSize: 13, maxLines: 1),
              ),
              Expanded(
                child: LayoutBuilder(builder: (context, constraints) {
                  double width = max <= 0
                      ? 0
                      : constraints.maxWidth * (value / max).clamp(0, 1);
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      height: 10,
                      width: width < 3 && value > 0 ? 3 : width,
                      decoration: BoxDecoration(
                        color: primary.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  );
                }),
              ),
              SizedBox(width: 8),
              TextFont(text: amount, fontSize: 13),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: primary.withOpacity(0.25)),
      ),
      padding: const EdgeInsetsDirectional.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFont(
            text: trip.name,
            fontSize: 28,
            fontWeight: FontWeight.bold,
            maxLines: 2,
          ),
          TextFont(
            text: DateFormat.MMMd(locale).format(trip.startDate) +
                " – " +
                DateFormat.yMMMd(locale).format(trip.endDate),
            fontSize: 14,
            textColor: light,
          ),
          SizedBox(height: 14),
          TextFont(
            text: money(numbers.total),
            fontSize: 34,
            fontWeight: FontWeight.bold,
            textColor: primary,
          ),
          TextFont(
            text: "spent of " +
                money(budgetAmountToPrimaryCurrency(allWallets, trip)) +
                " • " +
                numbers.days.toString() +
                (numbers.days == 1 ? " day" : " days") +
                " • " +
                money(numbers.perDay) +
                " a day",
            fontSize: 14,
            maxLines: 2,
            textColor: light,
          ),
          if (numbers.byCategory.isNotEmpty) ...[
            heading("By category"),
            for (MapEntry<String, double> c in numbers.byCategory.take(6))
              bar(c.key, c.value, maxCategory, money(c.value)),
          ],
          if (numbers.byDay.length > 1) ...[
            heading("By day"),
            // Long trips: the last three weeks
            if (numbers.byDay.length > 21)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 4),
                child: TextFont(
                  text:
                      "Last 21 of " + numbers.byDay.length.toString() + " days",
                  fontSize: 12,
                  textColor: light,
                ),
              ),
            for (MapEntry<DateTime, double> d in numbers.byDay.skip(
                numbers.byDay.length > 21 ? numbers.byDay.length - 21 : 0))
              bar(DateFormat.MMMd(locale).format(d.key), d.value, maxDay,
                  money(d.value)),
          ],
          if (data.transfers.isNotEmpty) ...[
            heading("To settle the trip"),
            for (TripTransfer t in data.transfers)
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 2),
                child: TextFont(
                  text: (data.names[t.from] ?? "?") +
                      (t.from == splitMeId ? " pay " : " pays ") +
                      (data.names[t.to] ?? "?") +
                      " " +
                      money(t.amount),
                  fontSize: 14,
                  maxLines: 2,
                ),
              ),
          ],
          SizedBox(height: 16),
          TextFont(
            text: "Made with Cashew - Wise",
            fontSize: 12,
            textColor: light,
          ),
        ],
      ),
    );
  }
}
