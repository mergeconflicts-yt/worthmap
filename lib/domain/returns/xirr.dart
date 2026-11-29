// SPEC 13.12; SYSTEM_DESIGN 7: the XIRR solver.
//
// Cash flows are dated and signed for the investor: money put in is negative,
// money taken out or held at the end is positive. The solver tries
// Newton-Raphson, then bisection, over a bounded rate domain. It returns no
// result for no root and for more than one root: a bounded search cannot prove
// uniqueness, and non-convergence is never 0% (SYSTEM_DESIGN 7).
//
// The day base is 365 for an annual result. For a period under one full year
// the caller passes the period length, so the root is the period return and is
// never labelled XIRR (SPEC 13.12, `CLOSED-G04`).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../periods/period_math.dart';
import 'decimal_math.dart';

/// One dated cash flow in minor units, signed for the investor.
final class XirrFlow {
  const XirrFlow({required this.date, required this.amount});

  final LocalDate date;
  final BigInt amount;
}

/// The result of the XIRR search.
enum XirrStatus { solved, noRoot, ambiguous }

/// A solved rate, or the reason no single rate exists.
final class XirrOutcome {
  const XirrOutcome.solved(this.rate) : status = XirrStatus.solved;

  const XirrOutcome.noRoot()
      : status = XirrStatus.noRoot,
        rate = null;

  const XirrOutcome.ambiguous()
      : status = XirrStatus.ambiguous,
        rate = null;

  final XirrStatus status;

  /// The rate for [XirrStatus.solved], otherwise null.
  final Decimal? rate;
}

/// Solves the dated [flows] from [start] with [dayBase] days in the rate.
///
/// [dayBase] is 365 for a rate per year and the period length for a period
/// return. It must be positive. A flow before [start] throws [ArgumentError].
XirrOutcome solveXirr({
  required LocalDate start,
  required int dayBase,
  required List<XirrFlow> flows,
}) {
  if (dayBase <= 0) {
    throw ArgumentError.value(dayBase, 'dayBase', 'Must be greater than zero');
  }

  final aggregated = <int, BigInt>{};
  for (final flow in flows) {
    if (flow.date.compareTo(start) < 0) {
      throw ArgumentError.value(flow.date, 'flows', 'Before the start date');
    }
    final day = daysBetween(start, flow.date);
    aggregated.update(
      day,
      (value) => value + flow.amount,
      ifAbsent: () => flow.amount,
    );
  }

  final dated = <_DatedFlow>[
    for (final entry in aggregated.entries)
      if (entry.value != BigInt.zero) _DatedFlow(entry.key, entry.value),
  ]..sort((left, right) => left.day.compareTo(right.day));

  var hasPositive = false;
  var hasNegative = false;
  for (final flow in dated) {
    if (flow.amount > BigInt.zero) {
      hasPositive = true;
    } else {
      hasNegative = true;
    }
  }
  if (!hasPositive || !hasNegative) {
    return const XirrOutcome.noRoot();
  }

  // A single sign change gives at most one root: the endpoints bracket it and
  // the search does not need the full grid (the common investor case).
  if (_signChanges(dated) <= 1) {
    return _solveUnique(dated, dayBase);
  }

  final scan = _scan(dated, dayBase);
  if (scan.ambiguous) {
    return const XirrOutcome.ambiguous();
  }

  final bracket = scan.bracket;
  if (bracket == null) {
    final zero = scan.zero;
    if (zero == null) {
      return const XirrOutcome.noRoot();
    }
    final refined = _newton(dated, dayBase, zero) ?? zero;
    if (_isRoot(dated, dayBase, refined)) {
      return XirrOutcome.solved(refined);
    }
    return const XirrOutcome.noRoot();
  }

  final midpoint = _divide(bracket.low + bracket.high, Decimal.fromInt(2));
  final newton = _newton(dated, dayBase, midpoint);
  if (newton != null &&
      newton > bracket.low &&
      newton < bracket.high &&
      _isRoot(dated, dayBase, newton)) {
    return XirrOutcome.solved(newton);
  }
  return XirrOutcome.solved(_bisect(dated, dayBase, bracket));
}

/// The number of sign changes in date order, ignoring zero amounts (already
/// removed). One change means at most one root.
int _signChanges(List<_DatedFlow> flows) {
  var changes = 0;
  int? previous;
  for (final flow in flows) {
    final sign = flow.amount.sign;
    if (previous != null && sign != previous) {
      changes++;
    }
    previous = sign;
  }
  return changes;
}

/// A single-sign-change history: the endpoints bracket the one root.
XirrOutcome _solveUnique(List<_DatedFlow> flows, int dayBase) {
  final low = _evaluate(flows, dayBase, _lowerRate);
  final high = _evaluate(flows, dayBase, _upperRate);
  if (low.isZero) {
    return XirrOutcome.solved(_lowerRate);
  }
  if (high.isZero) {
    return XirrOutcome.solved(_upperRate);
  }
  if (low.value.signum == high.value.signum) {
    return const XirrOutcome.noRoot();
  }
  final bracket = _Bracket(_lowerRate, _upperRate, low.value);
  final newton = _newton(flows, dayBase, Decimal.parse('0.1'));
  if (newton != null && _isRoot(flows, dayBase, newton)) {
    return XirrOutcome.solved(newton);
  }
  return XirrOutcome.solved(_bisect(flows, dayBase, bracket));
}

/// The bounded rate search. A grid point near a root is one root; two roots or
/// two brackets are ambiguous.
final class _Scan {
  const _Scan({this.bracket, this.zero, required this.ambiguous});

  final _Bracket? bracket;
  final Decimal? zero;
  final bool ambiguous;
}

final class _Bracket {
  const _Bracket(this.low, this.high, this.lowValue);

  final Decimal low;
  final Decimal high;
  final Decimal lowValue;
}

_Scan _scan(List<_DatedFlow> flows, int dayBase) {
  _Bracket? bracket;
  Decimal? zero;
  Decimal? previousRate;
  int? previousSign;
  var roots = 0;

  for (final rate in _grid) {
    final evaluation = _evaluate(flows, dayBase, rate);
    final sign = evaluation.value.signum;
    if (evaluation.isZero) {
      roots++;
      zero = rate;
    }
    if (!evaluation.isZero &&
        previousRate != null &&
        previousSign != null &&
        previousSign != 0 &&
        sign != 0 &&
        sign != previousSign) {
      roots++;
      bracket = _Bracket(
        previousRate,
        rate,
        _evaluate(
          flows,
          dayBase,
          previousRate,
        ).value,
      );
    }
    previousRate = rate;
    previousSign = evaluation.isZero ? 0 : sign;
  }

  if (roots > 1) {
    return const _Scan(ambiguous: true);
  }
  return _Scan(bracket: bracket, zero: zero, ambiguous: false);
}

final class _DatedFlow {
  const _DatedFlow(this.day, this.amount);

  final int day;
  final BigInt amount;
}

final class _Evaluation {
  const _Evaluation(this.value, this.scale);

  final Decimal value;
  final Decimal scale;

  bool get isZero => value.abs() <= scale * _residual;
}

/// The lower rate bound: 1 + rate is still positive.
final Decimal _lowerRate = Decimal.parse('-0.999999999');

/// The upper rate bound. Annual rates stop far above any recorded result.
final Decimal _upperRate = Decimal.fromInt(1000000);

final Decimal _convergence = Decimal.one.shift(-20);
final Decimal _residual = Decimal.one.shift(-30);

/// The bounded search grid. It includes 0 and 0.1, the common result range.
final List<Decimal> _grid = <Decimal>[
  _lowerRate,
  Decimal.parse('-0.999999'),
  Decimal.parse('-0.9999'),
  Decimal.parse('-0.999'),
  Decimal.parse('-0.99'),
  Decimal.parse('-0.95'),
  Decimal.parse('-0.9'),
  Decimal.parse('-0.8'),
  Decimal.parse('-0.7'),
  Decimal.parse('-0.6'),
  Decimal.parse('-0.5'),
  Decimal.parse('-0.4'),
  Decimal.parse('-0.3'),
  Decimal.parse('-0.2'),
  Decimal.parse('-0.15'),
  Decimal.parse('-0.1'),
  Decimal.parse('-0.05'),
  Decimal.parse('-0.02'),
  Decimal.zero,
  Decimal.parse('0.02'),
  Decimal.parse('0.05'),
  Decimal.parse('0.1'),
  Decimal.parse('0.15'),
  Decimal.parse('0.2'),
  Decimal.parse('0.3'),
  Decimal.parse('0.4'),
  Decimal.parse('0.5'),
  Decimal.parse('0.75'),
  Decimal.one,
  Decimal.parse('1.5'),
  Decimal.fromInt(2),
  Decimal.fromInt(3),
  Decimal.fromInt(5),
  Decimal.parse('7.5'),
  Decimal.fromInt(10),
  Decimal.fromInt(20),
  Decimal.fromInt(50),
  Decimal.fromInt(100),
  Decimal.fromInt(1000),
  Decimal.fromInt(10000),
  _upperRate,
];

Decimal _divide(Decimal numerator, Decimal denominator) =>
    (numerator / denominator).toDecimal(scaleOnInfinitePrecision: 45);

Decimal _exponent(int day, int dayBase) =>
    _divide(Decimal.fromInt(-day), Decimal.fromInt(dayBase));

_Evaluation _evaluate(
  List<_DatedFlow> flows,
  int dayBase,
  Decimal rate,
) {
  final x = Decimal.one + rate;
  final lnX = decimalLn(x);
  var value = Decimal.zero;
  var scale = Decimal.zero;
  for (final flow in flows) {
    final factor = decimalExp(lnX * _exponent(flow.day, dayBase));
    final term = Decimal.fromBigInt(flow.amount) * factor;
    value = value + term;
    scale = scale + term.abs();
  }
  return _Evaluation(value, scale);
}

Decimal _derivative(
  List<_DatedFlow> flows,
  int dayBase,
  Decimal rate,
) {
  final x = Decimal.one + rate;
  final lnX = decimalLn(x);
  var sum = Decimal.zero;
  for (final flow in flows) {
    final factor = decimalExp(lnX * _exponent(flow.day, dayBase));
    final term =
        Decimal.fromBigInt(flow.amount) * factor * Decimal.fromInt(-flow.day);
    sum = sum + _divide(term, Decimal.fromInt(dayBase) * x);
  }
  return sum;
}

bool _isRoot(List<_DatedFlow> flows, int dayBase, Decimal rate) =>
    rate > _lowerRate &&
    rate < _upperRate &&
    _evaluate(flows, dayBase, rate).isZero;

Decimal? _newton(
  List<_DatedFlow> flows,
  int dayBase,
  Decimal initial,
) {
  var rate = initial;
  for (var iteration = 0; iteration < 100; iteration++) {
    final evaluation = _evaluate(flows, dayBase, rate);
    if (evaluation.isZero) {
      return rate;
    }
    final derivative = _derivative(flows, dayBase, rate);
    if (derivative == Decimal.zero) {
      return null;
    }
    final next = rate - _divide(evaluation.value, derivative);
    if (next <= _lowerRate || next >= _upperRate) {
      return null;
    }
    if ((next - rate).abs() <= _convergence) {
      return next;
    }
    rate = next;
  }
  return null;
}

Decimal _bisect(
  List<_DatedFlow> flows,
  int dayBase,
  _Bracket bracket,
) {
  var low = bracket.low;
  var high = bracket.high;
  var lowValue = bracket.lowValue;
  for (var iteration = 0; iteration < 300; iteration++) {
    final midpoint = _divide(low + high, Decimal.fromInt(2));
    final evaluation = _evaluate(flows, dayBase, midpoint);
    if (evaluation.isZero) {
      return midpoint;
    }
    if ((high - low).abs() <= _convergence) {
      return midpoint;
    }
    if (lowValue.signum == evaluation.value.signum) {
      low = midpoint;
      lowValue = evaluation.value;
    } else {
      high = midpoint;
    }
  }
  return _divide(low + high, Decimal.fromInt(2));
}
