// SPEC 4.8: the cash flow forecast for one paying account.
//
// The forecast walks the unsettled cash events day by day from the balance at
// the read date. It makes one point per event day only: a day without an event
// has no point, so no daily value is invented (SCREENS X50b).
//
// Money is integer minor units; no `double` (AGENTS 2.3). An amount that
// cannot be applied is Missing, never zero, and every later balance stays
// Missing (SPEC 4.9; F14-C).
library;

import '../../core/dates.dart';
import '../../core/money.dart';

/// One unsettled cash event that moves the balance of the paying account.
///
/// [amount] is signed: income is positive and a payment is negative. A null
/// amount is Missing, or an amount in another currency that needs a rate the
/// app does not have.
final class CashEvent {
  const CashEvent({
    required this.date,
    required this.name,
    required this.amount,
    this.estimated = false,
    this.kind,
  });

  final LocalDate date;
  final String name;
  final Money? amount;

  /// True for an estimated amount or an income without a fixed date.
  final bool estimated;

  /// The stored schedule kind, for a row label. The projection ignores it.
  final String? kind;
}

/// One event day of the forecast.
final class CashFlowPoint {
  const CashFlowPoint({
    required this.date,
    required this.balance,
    required this.change,
    required this.events,
    required this.estimated,
  });

  final LocalDate date;

  /// The balance at the end of [date]. Null is Missing from this day on.
  final Money? balance;

  /// The day's net change. Null when an amount cannot be applied.
  final Money? change;

  /// The events of the day, in the order supplied.
  final List<CashEvent> events;

  /// True when any event of the day is estimated.
  final bool estimated;
}

/// SPEC 4.8: the expected balance of one account, event day by event day.
final class CashFlowForecast {
  const CashFlowForecast({
    required this.currency,
    required this.from,
    required this.to,
    required this.opening,
    required this.points,
    required this.lowest,
  });

  final Currency currency;
  final LocalDate from;
  final LocalDate to;

  /// The balance today, before today's unsettled events. Null is Missing.
  final Money? opening;

  /// One point per event day, oldest first.
  final List<CashFlowPoint> points;

  /// The lowest expected balance. Null when it cannot be known.
  final CashFlowPoint? lowest;

  bool get isMissing => lowest == null;
}

/// SPEC 4.8: projects [opening] through [events] from [from] to [to].
///
/// Events outside the window are ignored. Events are grouped by date. A null
/// amount, or an amount in another currency, makes that day's change and every
/// later balance Missing. The lowest point is the smallest known balance,
/// including the opening balance at [from]; a tie keeps the earlier date.
CashFlowForecast projectCashFlow({
  required Money? opening,
  required List<CashEvent> events,
  required LocalDate from,
  required LocalDate to,
  required Currency currency,
}) {
  if (to.compareTo(from) < 0) {
    throw ArgumentError.value(to, 'to', 'Must not be before from');
  }
  if (opening != null && opening.currency != currency) {
    throw ArgumentError.value(
      opening.currency.code,
      'opening',
      'Must use the account currency',
    );
  }

  final window = <CashEvent>[
    for (final event in events)
      if (event.date.compareTo(from) >= 0 && event.date.compareTo(to) <= 0)
        event,
  ]..sort((a, b) => a.date.compareTo(b.date));

  final points = <CashFlowPoint>[];
  Money? balance = opening;
  var index = 0;
  while (index < window.length) {
    final date = window[index].date;
    final day = <CashEvent>[];
    while (index < window.length && window[index].date == date) {
      day.add(window[index]);
      index++;
    }
    Money? change;
    if (balance != null) {
      var sum = Money.fromMinor(0, currency);
      var usable = true;
      for (final event in day) {
        final amount = event.amount;
        if (amount == null || amount.currency != currency) {
          usable = false;
          break;
        }
        sum = sum + amount;
      }
      if (usable) {
        change = sum;
        balance = balance + sum;
      } else {
        balance = null;
      }
    }
    points.add(
      CashFlowPoint(
        date: date,
        balance: balance,
        change: change,
        events: List<CashEvent>.unmodifiable(day),
        estimated: day.any((event) => event.estimated),
      ),
    );
  }

  return CashFlowForecast(
    currency: currency,
    from: from,
    to: to,
    opening: opening,
    points: List<CashFlowPoint>.unmodifiable(points),
    lowest: _lowest(opening, from, points),
  );
}

CashFlowPoint? _lowest(
  Money? opening,
  LocalDate from,
  List<CashFlowPoint> points,
) {
  if (opening == null || points.any((point) => point.balance == null)) {
    return null;
  }
  var lowest = CashFlowPoint(
    date: from,
    balance: opening,
    change: null,
    events: const <CashEvent>[],
    estimated: false,
  );
  for (final point in points) {
    if (point.balance!.compareTo(lowest.balance!) < 0) {
      lowest = point;
    }
  }
  return lowest;
}
