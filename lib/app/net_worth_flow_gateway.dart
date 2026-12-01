// SPEC 4.7; DECISIONS `P4-BRIDGE-RULES`: the item flows for one period.
//
// One row per account with the money that came in or went out from outside the
// person's own items (external) and from another own item (transfer). Amounts
// use the main currency; a foreign account's flow is left out, so its Values
// part stays Missing rather than turning into a residual.
//
// The read writes nothing and logs nothing (AGENTS 2.6).
library;

import 'package:drift/drift.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/db/app_database.dart';
import '../domain/numbers/net_worth_parts.dart';

/// The two flow totals of one account.
final class NetWorthFlowTotals {
  const NetWorthFlowTotals({
    required this.externalMinor,
    required this.transferMinor,
  });

  final int externalMinor;
  final int transferMinor;
}

/// SPEC 4.2: classifies one transaction amount for the bridge.
///
/// Transfers between own accounts are not money in or out. A loan paid into a
/// cash account and sale proceeds are transfers too. Income, spending, refunds
/// and fees are external.
NetWorthFlowTotals classifyNetWorthFlow(String kind, int amountMinor) {
  return switch (kind) {
    'transfer' ||
    'loanIn' ||
    'saleProceeds' =>
      NetWorthFlowTotals(externalMinor: 0, transferMinor: amountMinor),
    _ => NetWorthFlowTotals(externalMinor: amountMinor, transferMinor: 0),
  };
}

/// X40b: the flows of every account between two dates, in the main currency.
final class SqlNetWorthFlowGateway {
  SqlNetWorthFlowGateway({
    required AppDatabase db,
    required this.mainCurrency,
  }) : _db = db;

  final AppDatabase _db;
  final Currency mainCurrency;

  Future<Map<String, ItemFlow>> between({
    required LocalDate from,
    required LocalDate to,
  }) async {
    final rows = await _db.customSelect(
      'SELECT account_id, kind, amount_minor, currency FROM transactions '
      'WHERE deleted_at IS NULL AND date >= ? AND date <= ? '
      'AND amount_minor IS NOT NULL',
      variables: <Variable<Object>>[
        Variable<String>(from.toString()),
        Variable<String>(to.toString()),
      ],
    ).get();
    final external = <String, int>{};
    final transfer = <String, int>{};
    for (final row in rows) {
      if (row.read<String>('currency') != mainCurrency.code) {
        // No rate at the cut-off: the item's Values stays Missing.
        continue;
      }
      final id = row.read<String>('account_id');
      final totals = classifyNetWorthFlow(
        row.read<String>('kind'),
        row.read<int>('amount_minor'),
      );
      external[id] = (external[id] ?? 0) + totals.externalMinor;
      transfer[id] = (transfer[id] ?? 0) + totals.transferMinor;
    }
    return <String, ItemFlow>{
      for (final id in <String>{...external.keys, ...transfer.keys})
        id: ItemFlow(
          external: Money.fromMinor(external[id] ?? 0, mainCurrency),
          transfer: Money.fromMinor(transfer[id] ?? 0, mainCurrency),
        ),
    };
  }
}
