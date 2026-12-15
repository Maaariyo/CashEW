// Group trips: a trip's members (friends) and its shared expense ledger.
//
// Stored in settings ("trekTravelMembers": trip -> friend ids,
// "trekTravelLedger": trip -> ledger entries), which are saved in the
// database and in backups. No schema change.
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/friends.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/splits.dart';
import 'package:budget/struct/trekTravel.dart';
import 'package:budget/struct/tripLedger.dart';

Map<String, dynamic> _settingsMap(String key) {
  dynamic stored = appStateSettings[key];
  return stored is Map ? Map<String, dynamic>.from(stored) : {};
}

// Friends on the trip, not including you
List<String> getTripMembers(String tripPk) {
  dynamic members = _settingsMap("trekTravelMembers")[tripPk];
  return members is List ? members.map((e) => e.toString()).toList() : [];
}

Future setTripMembers(String tripPk, List<String> friendPks) async {
  Map<String, dynamic> all = _settingsMap("trekTravelMembers");
  all[tripPk] = friendPks;
  await updateSettings("trekTravelMembers", all, updateGlobalState: false);
}

bool isGroupTrip(String tripPk) => getTripMembers(tripPk).isNotEmpty;

// The active trip on this date, when it has members
Future<Budget?> getGroupTripForDate(DateTime date) async {
  Budget? trip = await getActiveTripForNewTransaction(date: date);
  if (trip == null || isGroupTrip(trip.budgetPk) == false) return null;
  return trip;
}

List<TripLedgerEntry> getTripLedger(String tripPk) {
  dynamic entries = _settingsMap("trekTravelLedger")[tripPk];
  if (entries is! List) return [];
  return [
    for (dynamic json in entries)
      if (TripLedgerEntry.fromJson(json) != null)
        TripLedgerEntry.fromJson(json)!
  ];
}

Future saveTripLedger(String tripPk, List<TripLedgerEntry> entries) async {
  Map<String, dynamic> all = _settingsMap("trekTravelLedger");
  all[tripPk] = [for (TripLedgerEntry entry in entries) entry.toJson()];
  await updateSettings("trekTravelLedger", all, updateGlobalState: false);
}

Future addTripLedgerEntry(String tripPk, TripLedgerEntry entry) async {
  await saveTripLedger(tripPk, [...getTripLedger(tripPk), entry]);
}

// The ledger without expenses whose transactions were all deleted since
Future<List<TripLedgerEntry>> loadTripLedger(String tripPk) async {
  List<TripLedgerEntry> entries = getTripLedger(tripPk);
  Set<String> wanted = {
    for (TripLedgerEntry entry in entries) ...entry.transactionPks
  };
  if (wanted.isEmpty) return entries;
  Set<String> existing = {};
  List<String> pks = wanted.toList();
  // In chunks, SQLite limits the number of variables
  for (int i = 0; i < pks.length; i += 500) {
    List<String> chunk =
        pks.sublist(i, i + 500 > pks.length ? pks.length : i + 500);
    for (Transaction t in await (database.select(database.transactions)
          ..where((t) => t.transactionPk.isIn(chunk)))
        .get()) existing.add(t.transactionPk);
  }
  List<TripLedgerEntry> kept = [
    for (TripLedgerEntry entry in entries)
      if (entry.transactionPks.isEmpty ||
          entry.transactionPks.any((pk) => existing.contains(pk)))
        entry
  ];
  if (kept.length != entries.length) await saveTripLedger(tripPk, kept);
  return kept;
}

// Records a repayment between two members of the trip. When it involves you
// it is also recorded against the friend, like Friends > Settle up
Future recordTripSettlement({
  required Budget trip,
  required TripTransfer transfer,
  required Map<String, Objective> friendsById,
  required TransactionWallet wallet,
}) async {
  if (transfer.from == splitMeId || transfer.to == splitMeId) {
    Objective? friend =
        friendsById[transfer.from == splitMeId ? transfer.to : transfer.from];
    if (friend != null) {
      await settleUp(
        friend: friend,
        // Positive when they paid you
        amount: transfer.to == splitMeId ? transfer.amount : -transfer.amount,
        wallet: wallet,
      );
    }
  }
  await addTripLedgerEntry(
    trip.budgetPk,
    TripLedgerEntry(
      id: "settle-" + DateTime.now().microsecondsSinceEpoch.toString(),
      date: DateTime.now(),
      title: "Settled",
      payerId: transfer.from,
      shares: {transfer.to: transfer.amount},
      settlement: true,
    ),
  );
}
