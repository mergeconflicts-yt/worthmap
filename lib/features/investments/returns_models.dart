// P4-17 (SPEC 4.5, 13.12; SCREENS X43g): the Returns view.
//
// The screen reads one prepared view. Each period is calculated by the return
// engine with exactly its dates and currency. A period with no recorded value
// at its start or end stays Missing; a metric with no single result says "Not
// available". Neither is ever 0% (SPEC 4.3, 13.12).
//
// The app records no portfolio value history yet (DECISIONS
// `X43-PERIOD-HISTORY`), so the release view carries no requests and every
// period is Missing. Tests and the golden supply prepared requests.
library;

import '../../core/money.dart';
import '../../domain/returns/returns.dart';

/// SCREENS X43g: the five periods, in chip order.
enum ReturnsPeriod { oneMonth, oneYear, threeYears, fiveYears, all }

/// One row of the returns table. [result] is null when the period has no
/// recorded request; the screen then shows Missing.
final class ReturnsRow {
  const ReturnsRow({required this.period, this.result});

  final ReturnsPeriod period;
  final ReturnsResult? result;
}

/// The prepared Returns screen.
final class ReturnsView {
  const ReturnsView({
    required this.currency,
    required this.rows,
    this.selected = ReturnsPeriod.oneYear,
  });

  /// The release view before a value history exists: five Missing rows.
  factory ReturnsView.empty(Currency currency) {
    return ReturnsView(
      currency: currency,
      rows: <ReturnsRow>[
        for (final period in ReturnsPeriod.values) ReturnsRow(period: period),
      ],
    );
  }

  final Currency currency;
  final List<ReturnsRow> rows;
  final ReturnsPeriod selected;

  ReturnsRow rowFor(ReturnsPeriod period) => rows.firstWhere(
        (row) => row.period == period,
        orElse: () => ReturnsRow(period: period),
      );

  ReturnsView select(ReturnsPeriod period) => ReturnsView(
        currency: currency,
        rows: rows,
        selected: period,
      );

  /// True when a row or a metric has no value, so the caption explains why.
  bool get hasMissing {
    for (final row in rows) {
      final result = row.result;
      if (result == null ||
          !result.moneyWeighted.isAvailable ||
          !result.cumulativeTwr.isAvailable) {
        return true;
      }
    }
    return false;
  }
}

/// The X43g data port: one prepared view of the five periods.
abstract interface class ReturnsGateway {
  Future<ReturnsView> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailableReturnsGateway implements ReturnsGateway {
  const UnavailableReturnsGateway();

  @override
  Future<ReturnsView> load() async => ReturnsView.empty(Currency.usd);
}

/// Builds the view from one request per period. A period with no request
/// stays in the table as Missing, never as a zero (SPEC 4.3).
ReturnsView prepareReturnsView({
  required Currency currency,
  required Map<ReturnsPeriod, ReturnsRequest> requests,
  ReturnsPeriod selected = ReturnsPeriod.oneYear,
}) {
  return ReturnsView(
    currency: currency,
    selected: selected,
    rows: <ReturnsRow>[
      for (final period in ReturnsPeriod.values)
        ReturnsRow(
          period: period,
          result: requests[period] == null
              ? null
              : calculateReturns(requests[period]!),
        ),
    ],
  );
}
