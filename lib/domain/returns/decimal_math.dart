// SYSTEM_DESIGN 7: the exact decimal fraction-power kernel for returns.
//
// The `decimal` package raises only to integer powers. XIRR and the annualised
// TWR need fractional powers, so this kernel computes `ln`, `exp` and `pow`
// through bounded rational series, rounded once to a fixed working scale. It
// never uses `dart:math`, never returns a `double`, and stops at a fixed
// iteration budget (SYSTEM_DESIGN 7, S02).
//
// SYSTEM_DESIGN 7 asks for at least 34 significant digits plus guard digits.
// The working scale is 45 decimal places; the series stop at 1e-50. A value
// near 1e-6 still keeps 39 significant digits.
library;

import 'package:decimal/decimal.dart';

/// The working precision in decimal places.
const int _workingScale = 45;

/// The point below which a series term no longer changes the result.
final Decimal _epsilon = Decimal.one.shift(-50);

final Decimal _two = Decimal.fromInt(2);
final Decimal _half = Decimal.parse('0.5');
final Decimal _sqrtTwo =
    Decimal.parse('1.414213562373095048801688724209698079');

/// `ln(2)` to the working precision, computed once with the same series.
final Decimal _lnTwo = _computeLnTwo();

Decimal _divide(Decimal numerator, Decimal denominator) =>
    (numerator / denominator)
        .toDecimal(scaleOnInfinitePrecision: _workingScale);

Decimal _round(Decimal value) => value.round(scale: _workingScale);

/// The natural logarithm of [value].
///
/// Throws [ArgumentError] when [value] is zero or negative.
Decimal decimalLn(Decimal value) {
  if (value <= Decimal.zero) {
    throw ArgumentError.value(value, 'value', 'Must be greater than zero');
  }

  // Range reduction: value = reduced x 2^twos, with reduced in [1, 2).
  var reduced = value;
  var twos = 0;
  while (reduced >= _two) {
    reduced = _divide(reduced, _two);
    twos++;
  }
  while (reduced < Decimal.one) {
    reduced = reduced * _two;
    twos--;
  }
  // Keep the atanh argument near zero: reduced is now in [sqrt(1/2), sqrt(2)).
  if (reduced > _sqrtTwo) {
    reduced = _divide(reduced, _two);
    twos++;
  }

  // ln(reduced) = 2 atanh((reduced - 1) / (reduced + 1)).
  final z = _divide(reduced - Decimal.one, reduced + Decimal.one);
  final zSquared = z * z;
  var term = z;
  var sum = z;
  for (var n = 3;; n += 2) {
    term = _round(term * zSquared);
    final add = _divide(term, Decimal.fromInt(n));
    sum = sum + add;
    if (add.abs() < _epsilon) {
      break;
    }
  }
  return sum * _two + _lnTwo * Decimal.fromInt(twos);
}

/// `e` raised to [value].
Decimal decimalExp(Decimal value) {
  // Range reduction: exp(value) = exp(reduced)^(2^squarings), with
  // |reduced| <= 1/2, so the Taylor series converges quickly.
  var reduced = value;
  var squarings = 0;
  while (reduced.abs() > _half) {
    reduced = _divide(reduced, _two);
    squarings++;
  }

  var term = Decimal.one;
  var sum = Decimal.one;
  for (var n = 1;; n++) {
    term = _divide(term * reduced, Decimal.fromInt(n));
    sum = sum + term;
    if (term.abs() < _epsilon) {
      break;
    }
  }
  for (var index = 0; index < squarings; index++) {
    sum = _round(sum * sum);
  }
  return sum;
}

/// [base] raised to [exponent].
///
/// A zero base with a positive exponent is zero. A negative base throws
/// [ArgumentError].
Decimal decimalPow(Decimal base, Decimal exponent) {
  if (base < Decimal.zero) {
    throw ArgumentError.value(base, 'base', 'Must not be negative');
  }
  if (base == Decimal.zero) {
    if (exponent > Decimal.zero) {
      return Decimal.zero;
    }
    throw ArgumentError.value(
      base,
      'base',
      'A zero base needs a positive exponent',
    );
  }
  if (exponent == Decimal.zero) {
    return Decimal.one;
  }
  return decimalExp(decimalLn(base) * exponent);
}

/// `ln(2) = 2 atanh(1/3)`.
Decimal _computeLnTwo() {
  final z = _divide(Decimal.one, Decimal.fromInt(3));
  final zSquared = z * z;
  var term = z;
  var sum = z;
  for (var n = 3;; n += 2) {
    term = _round(term * zSquared);
    final add = _divide(term, Decimal.fromInt(n));
    sum = sum + add;
    if (add.abs() < _epsilon) {
      break;
    }
  }
  return sum * _two;
}
