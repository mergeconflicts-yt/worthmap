// SPEC 4.7; NUM-001: the bridge for the current month.
//
// One snapshot at the month start and one at today, the flows between them,
// and the validated bridge. It reads only and never fills a part with a
// residual (AGENTS 2.6 keeps personal text out of logs).
library;

import '../core/dates.dart';
import '../domain/numbers/net_worth_bridge.dart';
import '../domain/numbers/net_worth_parts.dart';
import '../domain/periods/budget_month.dart';
import 'net_worth_flow_gateway.dart';
import 'net_worth_snapshot.dart';

/// X40b: the bridge from the month start to today.
final class SqlNetWorthBridgeGateway {
  SqlNetWorthBridgeGateway({
    required NetWorthSnapshotGateway snapshots,
    required SqlNetWorthFlowGateway flows,
    required LocalDate Function() today,
  })  : _snapshots = snapshots,
        _flows = flows,
        _today = today;

  final NetWorthSnapshotGateway _snapshots;
  final SqlNetWorthFlowGateway _flows;
  final LocalDate Function() _today;

  Future<NetWorthBridgeResult> load() async {
    final closing = _today();
    final opening = BudgetMonth.containing(closing).start;
    final before = await _snapshots.at(opening);
    final after = await _snapshots.at(closing);
    final flows = await _flows.between(from: opening, to: closing);
    return prepareNetWorthBridge(
      opening: before,
      closing: after,
      flows: flows,
    );
  }
}
