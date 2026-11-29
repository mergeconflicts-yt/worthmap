// SPEC 4.5, 13.12; F11; DECISIONS `CLOSED-G04`: the basic return engine.
//
// One period, one currency. The engine returns three metrics and the state of
// each on its own:
//
// - Cumulative TWR splits at every external flow and uses
//   r = end / (start + flow) - 1, with the flow at the start of the day
//   (FIN-3-01). TWR = product(1 + r) - 1.
// - Annualised TWR is (1 + TWR)^(365 / days) - 1, the CAGR of the return
//   index, only over one full year.
// - Money-weighted return solves the dated flows. Under one full year the
//   result is the period return and is never labelled XIRR.
//
// Missing inputs give Missing; a zero denominator or no single root gives Not
// available. Neither is ever 0% (SPEC 4.3, 13.12).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../periods/period_math.dart';
import 'decimal_math.dart';
import 'xirr.dart';

/// One external cash flow, dated and signed for the investor.
///
/// A deposit into the portfolio is negative; a withdrawal is positive
/// (SPEC 13.12).
final class ReturnFlow {
  const ReturnFlow({required this.date, required this.amount});

  final LocalDate date;
  final Money amount;
}

/// The portfolio value at the start of [date], before that day's flows.
final class ReturnValuation {
  const ReturnValuation({required this.date, required this.value});

  final LocalDate date;
  final Money value;
}

/// The exact inputs for one period and currency.
///
/// [openingValue] is the value at the start of [start], before that day's
/// flows. [closingValue] is the value at the end of [end], after that day's
/// flows. [boundaryValues] gives the value at the start of a flow day; TWR
/// needs one for every flow day after [start].
final class ReturnsRequest {
  const ReturnsRequest({
    required this.start,
    required this.end,
    required this.currency,
    required this.openingValue,
    required this.closingValue,
    this.flows = const <ReturnFlow>[],
    this.boundaryValues = const <ReturnValuation>[],
  });

  final LocalDate start;
  final LocalDate end;
  final Currency currency;

  /// The opening value, or null when it is Missing.
  final Money? openingValue;

  /// The closing value, or null when it is Missing.
  final Money? closingValue;

  final List<ReturnFlow> flows;
  final List<ReturnValuation> boundaryValues;
}

/// Why a return is Missing: an input is absent, never zero.
enum ReturnMissingReason { openingValue, closingValue, flowBoundary }

/// Why a return is Not available: the inputs are present but no single result
/// exists.
enum ReturnNotAvailableReason {
  periodUnderOneYear,
  periodTooShort,
  zeroDenominator,
  negativeIndex,
  noRoot,
  multipleRoots,
}

/// A metric value, or its factual state.
sealed class ReturnValue {
  const ReturnValue();

  bool get isAvailable;

  /// The value, or null when the metric is Missing or Not available.
  Percent? get percent;
}

/// A metric with a result.
final class AvailableReturn extends ReturnValue {
  const AvailableReturn(this.percent);

  @override
  final Percent percent;

  @override
  bool get isAvailable => true;
}

/// A metric whose input is absent.
final class MissingReturn extends ReturnValue {
  const MissingReturn(this.reason);

  final ReturnMissingReason reason;

  @override
  bool get isAvailable => false;

  @override
  Percent? get percent => null;
}

/// A metric with no single result.
final class NotAvailableReturn extends ReturnValue {
  const NotAvailableReturn(this.reason);

  final ReturnNotAvailableReason reason;

  @override
  bool get isAvailable => false;

  @override
  Percent? get percent => null;
}

/// The label for the money-weighted measure (SPEC 13.12, `CLOSED-G04`).
enum MoneyWeightedBasis {
  /// A period of one full year or more: XIRR per year.
  xirr,

  /// Under one full year: the return for the period, never XIRR.
  periodReturn,
}

/// The three metrics for one period and currency.
final class ReturnsResult {
  const ReturnsResult({
    required this.start,
    required this.end,
    required this.currency,
    required this.days,
    required this.cumulativeTwr,
    required this.annualisedTwr,
    required this.moneyWeighted,
    required this.moneyWeightedBasis,
  });

  final LocalDate start;
  final LocalDate end;
  final Currency currency;

  /// Whole days from [start] to [end].
  final int days;

  final ReturnValue cumulativeTwr;
  final ReturnValue annualisedTwr;
  final ReturnValue moneyWeighted;
  final MoneyWeightedBasis moneyWeightedBasis;
}

/// Calculates the three metrics for [request].
///
/// Throws [ArgumentError] for a reversed period, a flow or valuation outside
/// the period, a duplicate boundary date, or a mixed currency.
ReturnsResult calculateReturns(ReturnsRequest request) {
  _validate(request);
  final days = daysBetween(request.start, request.end);
  final twr = _twr(request, days);
  return ReturnsResult(
    start: request.start,
    end: request.end,
    currency: request.currency,
    days: days,
    cumulativeTwr: twr.cumulative,
    annualisedTwr: twr.annualised,
    moneyWeighted: _moneyWeighted(request, days),
    moneyWeightedBasis:
        days < 365 ? MoneyWeightedBasis.periodReturn : MoneyWeightedBasis.xirr,
  );
}

final class _TwrOutcome {
  const _TwrOutcome(this.cumulative, this.annualised);

  final ReturnValue cumulative;
  final ReturnValue annualised;
}

_TwrOutcome _twr(ReturnsRequest request, int days) {
  final opening = request.openingValue;
  if (opening == null) {
    const missing = MissingReturn(ReturnMissingReason.openingValue);
    return const _TwrOutcome(missing, missing);
  }
  final closing = request.closingValue;
  if (closing == null) {
    const missing = MissingReturn(ReturnMissingReason.closingValue);
    return const _TwrOutcome(missing, missing);
  }

  final contributions = _contributions(request);
  final boundaryValues = <LocalDate, Money>{
    for (final valuation in request.boundaryValues)
      valuation.date: valuation.value,
  };
  final required = <LocalDate>[
    for (final entry in contributions.entries)
      if (entry.value != BigInt.zero &&
          entry.key.compareTo(request.start) > 0 &&
          entry.key.compareTo(request.end) <= 0)
        entry.key,
  ]..sort();
  for (final date in required) {
    if (!boundaryValues.containsKey(date)) {
      const missing = MissingReturn(ReturnMissingReason.flowBoundary);
      return const _TwrOutcome(missing, missing);
    }
  }

  if (request.start == request.end) {
    final denominator = BigInt.from(opening.minor) +
        (contributions[request.start] ?? BigInt.zero);
    if (denominator <= BigInt.zero) {
      const unavailable =
          NotAvailableReturn(ReturnNotAvailableReason.zeroDenominator);
      return const _TwrOutcome(unavailable, unavailable);
    }
    final index = _ratio(BigInt.from(closing.minor), denominator);
    return _TwrOutcome(
      AvailableReturn(_percent(index - Decimal.one)),
      const NotAvailableReturn(ReturnNotAvailableReason.periodUnderOneYear),
    );
  }

  final boundaries = <LocalDate>[request.start];
  for (final date in required) {
    if (date.compareTo(request.end) < 0) {
      boundaries.add(date);
    }
  }
  final endFlow = contributions[request.end] ?? BigInt.zero;
  if (endFlow != BigInt.zero) {
    boundaries.add(request.end);
  }
  boundaries.add(request.end);

  var index = Decimal.one;
  for (var position = 0; position < boundaries.length - 1; position++) {
    final startDate = boundaries[position];
    final endDate = boundaries[position + 1];
    final startValue = position == 0
        ? BigInt.from(opening.minor)
        : BigInt.from(boundaryValues[startDate]!.minor);
    final denominator = startValue + (contributions[startDate] ?? BigInt.zero);
    if (denominator <= BigInt.zero) {
      const unavailable =
          NotAvailableReturn(ReturnNotAvailableReason.zeroDenominator);
      return const _TwrOutcome(unavailable, unavailable);
    }
    final endValue = position == boundaries.length - 2
        ? BigInt.from(closing.minor)
        : BigInt.from(boundaryValues[endDate]!.minor);
    index = (index * _ratio(endValue, denominator)).round(scale: 45);
    if (index < Decimal.zero) {
      const unavailable =
          NotAvailableReturn(ReturnNotAvailableReason.negativeIndex);
      return const _TwrOutcome(unavailable, unavailable);
    }
  }

  final cumulative = AvailableReturn(_percent(index - Decimal.one));
  if (days < 365) {
    return _TwrOutcome(
      cumulative,
      const NotAvailableReturn(ReturnNotAvailableReason.periodUnderOneYear),
    );
  }
  final exponent = (Decimal.fromInt(365) / Decimal.fromInt(days)).toDecimal(
    scaleOnInfinitePrecision: 45,
  );
  final annualIndex = decimalPow(index, exponent);
  return _TwrOutcome(
    cumulative,
    AvailableReturn(_percent(annualIndex - Decimal.one)),
  );
}

ReturnValue _moneyWeighted(ReturnsRequest request, int days) {
  final opening = request.openingValue;
  if (opening == null) {
    return const MissingReturn(ReturnMissingReason.openingValue);
  }
  final closing = request.closingValue;
  if (closing == null) {
    return const MissingReturn(ReturnMissingReason.closingValue);
  }
  if (days <= 0) {
    return const NotAvailableReturn(ReturnNotAvailableReason.periodTooShort);
  }

  final dayBase = days < 365 ? days : 365;
  final flows = <XirrFlow>[
    XirrFlow(
      date: request.start,
      amount: -BigInt.from(opening.minor),
    ),
    for (final flow in request.flows)
      XirrFlow(date: flow.date, amount: BigInt.from(flow.amount.minor)),
    XirrFlow(date: request.end, amount: BigInt.from(closing.minor)),
  ];
  final outcome = solveXirr(
    start: request.start,
    dayBase: dayBase,
    flows: flows,
  );
  return switch (outcome.status) {
    XirrStatus.solved => AvailableReturn(_percent(outcome.rate!)),
    XirrStatus.noRoot =>
      const NotAvailableReturn(ReturnNotAvailableReason.noRoot),
    XirrStatus.ambiguous =>
      const NotAvailableReturn(ReturnNotAvailableReason.multipleRoots),
  };
}

/// Money added to the portfolio on each date: a deposit is positive, a
/// withdrawal negative.
Map<LocalDate, BigInt> _contributions(ReturnsRequest request) {
  final contributions = <LocalDate, BigInt>{};
  for (final flow in request.flows) {
    contributions.update(
      flow.date,
      (value) => value - BigInt.from(flow.amount.minor),
      ifAbsent: () => -BigInt.from(flow.amount.minor),
    );
  }
  return contributions;
}

Decimal _ratio(BigInt numerator, BigInt denominator) =>
    (Decimal.fromBigInt(numerator) / Decimal.fromBigInt(denominator))
        .toDecimal(scaleOnInfinitePrecision: 45);

/// Percentage points, rounded once for a stable result.
Percent _percent(Decimal fraction) => Percent.fromPoints(
      (fraction * Decimal.fromInt(100)).round(scale: 10),
    );

void _validate(ReturnsRequest request) {
  if (request.start.compareTo(request.end) > 0) {
    throw ArgumentError.value(request.start, 'start', 'After the end date');
  }
  _requireCurrency(request.openingValue, request.currency, 'openingValue');
  _requireCurrency(request.closingValue, request.currency, 'closingValue');

  for (final flow in request.flows) {
    if (flow.date.compareTo(request.start) < 0 ||
        flow.date.compareTo(request.end) > 0) {
      throw ArgumentError.value(flow.date, 'flows', 'Outside the period');
    }
    _requireCurrency(flow.amount, request.currency, 'flows');
  }

  final seen = <LocalDate>{};
  for (final valuation in request.boundaryValues) {
    if (valuation.date.compareTo(request.start) < 0 ||
        valuation.date.compareTo(request.end) > 0) {
      throw ArgumentError.value(
        valuation.date,
        'boundaryValues',
        'Outside the period',
      );
    }
    if (!seen.add(valuation.date)) {
      throw ArgumentError.value(
        valuation.date,
        'boundaryValues',
        'Two values for one date',
      );
    }
    _requireCurrency(valuation.value, request.currency, 'boundaryValues');
  }
}

void _requireCurrency(Money? amount, Currency currency, String field) {
  if (amount != null && amount.currency != currency) {
    throw ArgumentError.value(
      amount.currency.code,
      field,
      'Must use the request currency',
    );
  }
}
