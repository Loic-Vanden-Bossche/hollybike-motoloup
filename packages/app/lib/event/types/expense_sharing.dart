import 'package:hollybike/shared/types/json_map.dart';

typedef ExpenseDraft = ({
  String name,
  String description,
  int amount,
  ExpenseSplit split,
});

enum SplitMode {
  budget('Association'),
  individual('Individuelle'),
  equal('Parts égales'),
  custom('Sur mesure');

  const SplitMode(this.label);
  final String label;
}

class ExpenseSplit {
  final SplitMode mode;
  final int? payer;
  final Map<int, int> shares;
  final int? service;
  const ExpenseSplit(this.mode, this.payer, this.shares, {this.service});

  factory ExpenseSplit.fromJson(JsonMap data) =>
      ExpenseSplit(SplitMode.values.byName(data['mode']), data['payer'], {
        for (final row in data['shares'] as List)
          row['user'] as int: row['amount'] as int,
      }, service: data['service']);

  JsonMap toJson() => {
    'mode': mode.name,
    if (service != null) 'service': service,
    if (payer != null) 'payer': payer,
    'shares': [
      for (final part in shares.entries)
        {'user': part.key, 'amount': part.value},
    ],
  };

  // Same ID order as the server, independent of the order of selection.
  static Map<int, int> divide(int cents, Iterable<int> members) {
    final ids = members.toList()..sort();
    return {
      for (final (i, id) in ids.indexed)
        id: cents ~/ ids.length + (i < cents % ids.length ? 1 : 0),
    };
  }
}

typedef Repayment = ({int from, int to, int amount});
typedef PersonalExpense = ({String name, int paid, int share});

class ExpenseStatement {
  final int me;
  final bool manager;
  final int paid;
  final int share;
  final Map<int, String> members;
  final Set<int> active;
  final List<Repayment> transfers;
  final List<PersonalExpense> entries;

  final List<JsonMap> benefits;
  final List<JsonMap> payments;
  final bool tracking;
  final int net;
  String get balanceLabel => switch (net) {
    < 0 => 'À rembourser',
    > 0 => 'À recevoir',
    _ => 'Équilibré',
  };
  Iterable<Repayment> get myTransfers =>
      transfers.where((t) => t.from == me || t.to == me);

  String name(int id) => members[id] ?? 'Ancien participant #$id';

  ExpenseStatement.fromJson(JsonMap data)
    : benefits = (data['benefits'] as List? ?? []).cast<JsonMap>(),
      payments = (data['payments'] as List? ?? []).cast<JsonMap>(),
      tracking = data.containsKey('payments'),
      net = data['net'] ?? data['paid'] - data['share'],
      me = data['me'],
      manager = data['manager'],
      paid = data['paid'],
      share = data['share'],
      members = {
        for (final member in data['members'])
          member['id'] as int: member['name'] as String,
      },
      active = {
        for (final member in data['members'])
          if (member['active']) member['id'] as int,
      },
      transfers = [
        for (final t in data['suggestions'] ?? data['transfers'])
          (
            from: t['from'] as int,
            to: t['to'] as int,
            amount: t['amount'] as int,
          ),
      ],
      entries = [
        for (final e in data['entries'])
          (
            name: e['name'] as String,
            paid: e['paid'] as int,
            share: e['share'] as int,
          ),
      ];
}
