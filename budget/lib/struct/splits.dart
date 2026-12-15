// Splitwise style splitting of a shared expense: equally, by exact amounts,
// by percentages or by shares, and what it means for balances between you
// and each friend.
//
// Balances follow Cashew's per-person ("difference") loans: the balance with a
// friend is the sum of the transactions linked to them. Negative means they
// owe you, positive means you owe them.
//
// Pure Dart so it can be unit tested.

enum SplitMethod { equally, exact, percent, shares }

// Participant id for yourself; friends use their loan's objectivePk
const String splitMeId = "me";

class SplitParticipant {
  SplitParticipant(this.id, {this.value = 0});
  final String id;
  // Exact amount, percent or number of shares, unused when splitting equally
  final double value;
}

class SplitResult {
  SplitResult({this.shares = const {}, this.error});
  // Participant id -> share of the total
  final Map<String, double> shares;
  final String? error;
  bool get isValid => error == null;
}

int _toUnits(double amount, int decimals) =>
    (amount * _scale(decimals)).round();

double _fromUnits(int units, int decimals) => units / _scale(decimals);

int _scale(int decimals) {
  int scale = 1;
  for (int i = 0; i < decimals; i++) scale *= 10;
  return scale;
}

// Splits by weights in whole cents. Leftover cents go to the largest
// remainders first, then to the earliest participants, so shares always add
// up to the total exactly.
Map<String, int> _splitUnits(
    int totalUnits, List<SplitParticipant> participants, List<double> weights) {
  double weightSum = weights.fold(0, (a, b) => a + b);
  List<int> units = [];
  List<double> remainders = [];
  for (double weight in weights) {
    double exact = totalUnits * weight / weightSum;
    units.add(exact.floor());
    remainders.add(exact - exact.floor());
  }
  int leftover = totalUnits - units.fold(0, (a, b) => a + b);
  List<int> order = List.generate(participants.length, (i) => i)
    ..sort((a, b) {
      int byRemainder = remainders[b].compareTo(remainders[a]);
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });
  for (int i = 0; i < leftover; i++) {
    units[order[i % order.length]]++;
  }
  return {
    for (int i = 0; i < participants.length; i++) participants[i].id: units[i]
  };
}

SplitResult splitExpense({
  required double total,
  required SplitMethod method,
  required List<SplitParticipant> participants,
  int decimals = 2,
}) {
  if (total <= 0) return SplitResult(error: "Enter an amount");
  if (participants.isEmpty)
    return SplitResult(error: "Choose who to split with");
  int totalUnits = _toUnits(total, decimals);

  Map<String, int> units;
  switch (method) {
    case SplitMethod.equally:
      units = _splitUnits(
          totalUnits, participants, List.filled(participants.length, 1.0));
      break;
    case SplitMethod.exact:
      units = {
        for (SplitParticipant p in participants)
          p.id: _toUnits(p.value, decimals)
      };
      if (units.values.any((u) => u < 0))
        return SplitResult(error: "Amounts can't be negative");
      int sum = units.values.fold(0, (a, b) => a + b);
      if (sum != totalUnits) {
        double difference = _fromUnits(totalUnits - sum, decimals);
        return SplitResult(
          error: difference > 0
              ? "${_format(difference, decimals)} left to assign"
              : "${_format(-difference, decimals)} over the total",
        );
      }
      break;
    case SplitMethod.percent:
      double percentSum = participants.fold(0, (a, p) => a + p.value);
      if (participants.any((p) => p.value < 0))
        return SplitResult(error: "Percentages can't be negative");
      if ((percentSum - 100).abs() > 0.001)
        return SplitResult(
            error:
                "Percentages add up to ${_format(percentSum, 2)}%, not 100%");
      units = _splitUnits(
          totalUnits, participants, participants.map((p) => p.value).toList());
      break;
    case SplitMethod.shares:
      if (participants.any((p) => p.value < 0))
        return SplitResult(error: "Shares can't be negative");
      if (participants.every((p) => p.value <= 0))
        return SplitResult(error: "Give at least one person a share");
      units = _splitUnits(
          totalUnits, participants, participants.map((p) => p.value).toList());
      break;
  }
  return SplitResult(shares: {
    for (MapEntry<String, int> entry in units.entries)
      entry.key: _fromUnits(entry.value, decimals)
  });
}

String _format(double value, int decimals) {
  String text = value.toStringAsFixed(decimals);
  if (text.contains(".")) text = text.replaceFirst(RegExp(r'\.?0+$'), "");
  return text;
}

// What to record for you: your own share as an expense, and the amounts
// linked to each friend's loan (signed as stored: negative means they owe
// you more, positive means you owe them more)
class SplitPlan {
  SplitPlan({required this.myShare, required this.friendAmounts});
  final double myShare;
  final Map<String, double> friendAmounts;

  bool get isEmpty => myShare == 0 && friendAmounts.isEmpty;
}

SplitPlan planSplit(
    {required String payerId, required Map<String, double> shares}) {
  double myShare = shares[splitMeId] ?? 0;
  Map<String, double> friendAmounts = {};
  if (payerId == splitMeId) {
    // You paid: everyone else now owes you their share
    shares.forEach((id, share) {
      if (id != splitMeId && share > 0) friendAmounts[id] = -share;
    });
  } else if (myShare > 0) {
    // A friend paid: you owe them your share. What other friends owe them
    // isn't between you and them, so it isn't recorded
    friendAmounts[payerId] = myShare;
  }
  return SplitPlan(myShare: myShare, friendAmounts: friendAmounts);
}

class FriendBalances {
  FriendBalances({required this.owedToYou, required this.youOwe});
  final double owedToYou;
  final double youOwe;
  double get net => owedToYou - youOwe;
}

// Totals across friends, like Splitwise's "you are owed / you owe"
FriendBalances totalBalances(Iterable<double> balances) {
  double owedToYou = 0;
  double youOwe = 0;
  for (double balance in balances) {
    if (balance < 0) owedToYou += -balance;
    if (balance > 0) youOwe += balance;
  }
  return FriendBalances(owedToYou: owedToYou, youOwe: youOwe);
}

// Finds the friend each typed name refers to, ignoring case: the full name,
// else a first name only one friend has. Null for a name that matches no one
// or more than one friend. friends maps id -> name
Map<String, String?> matchFriendNames(
    List<String> names, Map<String, String> friends) {
  String clean(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  Map<String, String?> result = {};
  for (String name in names) {
    String wanted = clean(name);
    List<String> full = [
      for (MapEntry<String, String> f in friends.entries)
        if (clean(f.value) == wanted) f.key
    ];
    List<String> first = [
      for (MapEntry<String, String> f in friends.entries)
        if (clean(f.value).split(' ').first == wanted) f.key
    ];
    result[name] = full.length == 1
        ? full.first
        : full.isEmpty && first.length == 1
            ? first.first
            : null;
  }
  return result;
}

// "@all" style mentions meaning everyone on the group trip
bool isGroupMention(String name) => const ["all", "everyone", "group", "trip"]
    .contains(name.trim().toLowerCase());
