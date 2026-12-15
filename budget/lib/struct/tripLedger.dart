// The shared expenses of a group trip: who paid and everyone's share,
// including what friends owe each other (Friends only tracks what involves
// you). From it come each member's net balance and the fewest payments that
// settle the trip.
//
// Pure Dart so it can be unit tested.

class TripLedgerEntry {
  TripLedgerEntry({
    required this.id,
    required this.date,
    required this.title,
    required this.payerId,
    required this.shares,
    this.transactionPks = const [],
    this.settlement = false,
  });
  final String id;
  final DateTime date;
  final String title;
  // splitMeId ("me") or a friend's objectivePk
  final String payerId;
  // Member id -> share of the cost. For a settlement, who received the money
  final Map<String, double> shares;
  // The transactions recorded for you, so deleted ones can be dropped
  final List<String> transactionPks;
  // A repayment between members, not an expense
  final bool settlement;

  double get total => shares.values.fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        "id": id,
        "date": date.toIso8601String(),
        "title": title,
        "payer": payerId,
        "shares": shares,
        "transactions": transactionPks,
        if (settlement) "settlement": true,
      };

  static TripLedgerEntry? fromJson(dynamic json) {
    if (json is! Map) return null;
    try {
      return TripLedgerEntry(
        id: json["id"].toString(),
        date: DateTime.parse(json["date"].toString()),
        title: (json["title"] ?? "").toString(),
        payerId: json["payer"].toString(),
        shares: {
          for (MapEntry entry in (json["shares"] as Map).entries)
            entry.key.toString(): (entry.value as num).toDouble()
        },
        transactionPks: [
          for (dynamic pk in (json["transactions"] ?? [])) pk.toString()
        ],
        settlement: json["settlement"] == true,
      );
    } catch (e) {
      return null;
    }
  }
}

class TripTransfer {
  TripTransfer(this.from, this.to, this.amount);
  final String from;
  final String to;
  final double amount;

  @override
  String toString() => "$from -> $to $amount";
}

int _scale(int decimals) {
  int scale = 1;
  for (int i = 0; i < decimals; i++) scale *= 10;
  return scale;
}

// Member id -> net balance: positive means the group owes them, negative
// means they owe the group. Always adds up to zero
Map<String, double> tripNetBalances(Iterable<TripLedgerEntry> entries,
    {int decimals = 2}) {
  int scale = _scale(decimals);
  Map<String, int> units = {};
  for (TripLedgerEntry entry in entries) {
    for (MapEntry<String, double> share in entry.shares.entries) {
      int amount = (share.value * scale).round();
      units[entry.payerId] = (units[entry.payerId] ?? 0) + amount;
      units[share.key] = (units[share.key] ?? 0) - amount;
    }
  }
  return {
    for (MapEntry<String, int> entry in units.entries)
      entry.key: entry.value / scale
  };
}

// The fewest payments (at most members - 1) that settle everyone: the
// member who owes the most pays the one owed the most, repeatedly. Ties go
// to the order members are listed in, so the plan doesn't jump around
List<TripTransfer> settleTripTransfers(Map<String, double> net,
    {int decimals = 2}) {
  int scale = _scale(decimals);
  List<String> order = net.keys.toList();
  Map<String, int> units = {
    for (MapEntry<String, double> entry in net.entries)
      entry.key: (entry.value * scale).round()
  };
  List<TripTransfer> transfers = [];
  while (true) {
    String? debtor;
    String? creditor;
    for (String id in order) {
      int value = units[id]!;
      if (value < 0 && (debtor == null || value < units[debtor]!)) debtor = id;
      if (value > 0 && (creditor == null || value > units[creditor]!))
        creditor = id;
    }
    if (debtor == null || creditor == null) break;
    int amount =
        -units[debtor]! < units[creditor]! ? -units[debtor]! : units[creditor]!;
    transfers.add(TripTransfer(debtor, creditor, amount / scale));
    units[debtor] = units[debtor]! + amount;
    units[creditor] = units[creditor]! - amount;
  }
  return transfers;
}
