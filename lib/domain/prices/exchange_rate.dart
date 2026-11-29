// SPEC 4.1, 4.5: one exchange-rate pair and its exact conversion.
//
// A pair is directional: [rate] is the number of [quote] major units that one
// [base] major unit buys (Appendix A: INR 84.00 per USD). A conversion divides
// when the amount is in the quote currency and multiplies when it is in the
// base currency. A pair that does not cover both currencies converts nothing:
// the caller keeps its value Missing. No triangulation, no invented rate.
//
// The conversion keeps the exact major-unit amount and rounds once, half to
// even, to the target's minor unit (SPEC 4.1).
library;

import 'package:decimal/decimal.dart';

import '../../core/money.dart';

/// The precision kept for a division that has no finite decimal form. Far
/// above the largest supported price or rate precision, so the final minor-unit
/// round is the only round that can move a digit.
const int _divisionScale = 30;

final class ExchangeRate {
  ExchangeRate({
    required this.base,
    required this.quote,
    required this.rate,
  }) {
    if (base == quote) {
      throw ArgumentError('An exchange-rate pair needs two currencies');
    }
    if (rate <= Decimal.zero) {
      throw ArgumentError.value(rate, 'rate', 'Must be greater than zero');
    }
  }

  /// The currency one unit of [rate] counts.
  final Currency base;

  /// The currency [rate] is quoted in.
  final Currency quote;

  /// [quote] major units per one [base] major unit.
  final Decimal rate;

  /// Converts [amount] to [target] when this pair covers both currencies.
  /// Null means no conversion: the caller keeps the value Missing.
  Money? convert(Money amount, Currency target) {
    final converted = convertMajor(amount.toDecimal(), amount.currency, target);
    return converted == null ? null : Money.fromDecimal(converted, target);
  }

  /// The exact major-unit conversion, or null when the pair does not cover
  /// [source] and [target]. The caller rounds once.
  Decimal? convertMajor(Decimal amount, Currency source, Currency target) {
    if (source == target) {
      return amount;
    }
    if (source == base && target == quote) {
      return amount * rate;
    }
    if (source == quote && target == base) {
      return (amount / rate)
          .toDecimal(scaleOnInfinitePrecision: _divisionScale);
    }
    return null;
  }
}
