// SPEC 4.5, 13.12; SCREENS X43g; DECISIONS `X43-PERIOD-HISTORY`: the prepared
// Returns view.
//
// One request per period, with exactly that period's dates and currency. The
// values come from the recorded history; the flows are the external money in
// and out. A period whose opening or closing value is Missing keeps its Missing
// row, and a metric with no single result says Not available (SPEC 4.3).
library;

import '../core/dates.dart';
import '../core/money.dart';
import '../domain/investments/value_history.dart';
import '../domain/returns/returns.dart';
import '../features/investments/returns_models.dart';
import 'portfolio_history_source.dart';

/// The months a period reaches back.
int returnsPeriodMonths(ReturnsPeriod period) => switch (period) {
      ReturnsPeriod.oneMonth => 1,
      ReturnsPeriod.oneYear => 12,
      ReturnsPeriod.threeYears => 36,
      ReturnsPeriod.fiveYears || ReturnsPeriod.all => 60,
    };

/// The request for [period], or null when the period has no opening value.
///
/// The opening point is the closest at least [returnsPeriodMonths] back; All
/// opens at the first recorded value.
ReturnsRequest? returnsRequestFor({
  required ReturnsPeriod period,
  required List<PortfolioHistoryPoint> points,
  required List<ReturnFlow> flows,
  required Currency currency,
}) {
  if (points.length < 2) {
    return null;
  }
  final end = points.last;
  final closing = end.value;
  if (closing == null) {
    return null;
  }
  final months = returnsPeriodMonths(period);
  final start = _openingFor(period, points, months);
  if (start == null || start.date.compareTo(end.date) == 0) {
    return null;
  }
  final opening = start.value;
  if (opening == null) {
    return null;
  }
  final inPeriod = <ReturnFlow>[
    for (final flow in flows)
      if (flow.date.compareTo(start.date) > 0 &&
          flow.date.compareTo(end.date) <= 0)
        flow,
  ];
  final boundaries = <ReturnValuation>[
    for (final point in points)
      if (point.date.compareTo(start.date) > 0 &&
          point.date.compareTo(end.date) < 0)
        if (point.value case final value?)
          ReturnValuation(date: point.date, value: value),
  ];
  return ReturnsRequest(
    start: start.date,
    end: end.date,
    currency: currency,
    openingValue: opening,
    closingValue: closing,
    flows: inPeriod,
    boundaryValues: boundaries,
  );
}

/// All period requests of one read.
Map<ReturnsPeriod, ReturnsRequest> returnsRequestsFor({
  required List<PortfolioHistoryPoint> points,
  required List<ReturnFlow> flows,
  required Currency currency,
}) =>
    <ReturnsPeriod, ReturnsRequest>{
      for (final period in ReturnsPeriod.values)
        if (returnsRequestFor(
          period: period,
          points: points,
          flows: flows,
          currency: currency,
        )
            case final request?)
          period: request,
    };

/// The closest point at least [months] back, or the first recorded value for
/// All.
PortfolioHistoryPoint? _openingFor(
  ReturnsPeriod period,
  List<PortfolioHistoryPoint> points,
  int months,
) {
  if (period == ReturnsPeriod.all) {
    for (final point in points) {
      if (point.value != null) {
        return point;
      }
    }
    return null;
  }
  final end = points.last;
  PortfolioHistoryPoint? best;
  for (final point in points.reversed) {
    final back = (end.date.year - point.date.year) * 12 +
        (end.date.month - point.date.month);
    if (back >= months) {
      best = point;
      break;
    }
  }
  return best ?? points.first;
}

/// Reads the history and prepares one view.
final class SqlReturnsScreenGateway implements ReturnsGateway {
  SqlReturnsScreenGateway({
    required this.history,
    required this.today,
    required this.currency,
  });

  final PortfolioHistorySource history;
  final LocalDate Function() today;
  final Currency currency;

  @override
  Future<ReturnsView> load() async {
    final read = await history.load(today: today());
    final requests = returnsRequestsFor(
      points: read.points,
      flows: read.flows,
      currency: currency,
    );
    if (requests.isEmpty) {
      return ReturnsView.empty(currency);
    }
    return prepareReturnsView(currency: currency, requests: requests);
  }
}
