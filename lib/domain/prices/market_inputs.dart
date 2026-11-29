// SPEC 4.1, 4.9, 12: the dated price or exchange rate that a total uses.
//
// One rule for every dated market input: use the value on the item's date. If
// no value exists for that date, use the nearest earlier value and mark the
// result Estimated. If no value exists on or before the date, the result is
// Missing. A later value is never used for an earlier date, and a missing
// value is never zero.
//
// A price is a market close: it is Real when it is the last market close or
// newer, and an old price (Estimated) when it is older (SPEC 4.9). An exchange
// rate is Real only on its own date (SPEC 4.1).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';

/// SPEC 4.9: the state of a dated market input.
enum MarketInputState { real, estimated, missing }

/// One dated exact value: a quote price or an exchange rate.
final class DatedMarketValue {
  DatedMarketValue({required this.date, required this.value}) {
    if (value <= Decimal.zero) {
      throw ArgumentError.value(value, 'value', 'Must be greater than zero');
    }
  }

  final LocalDate date;
  final Decimal value;
}

/// The value selected for a total, with its state and its own date.
final class SelectedMarketValue {
  const SelectedMarketValue._(this.state, this.value, this.date);

  /// SPEC 4.9: no value on or before the date.
  const SelectedMarketValue.missing()
      : state = MarketInputState.missing,
        value = null,
        date = null;

  final MarketInputState state;

  /// The exact value, or null when [state] is missing.
  final Decimal? value;

  /// The date of the selected value, or null when [state] is missing.
  final LocalDate? date;

  bool get isMissing => state == MarketInputState.missing;

  /// SPEC 4.9: an old price or an earlier rate shows "Est.".
  bool get isEstimated => state == MarketInputState.estimated;
}

/// SPEC 4.1: the exchange rate for [asOf].
///
/// The rate on [asOf] is Real. The nearest earlier rate is Estimated because
/// the conversion uses a rate that is not for that date. With no rate on or
/// before [asOf] the result is Missing.
SelectedMarketValue selectRate(
  List<DatedMarketValue> rates,
  LocalDate asOf,
) {
  final selected = _nearestOnOrBefore(rates, asOf);
  if (selected == null) {
    return const SelectedMarketValue.missing();
  }
  return SelectedMarketValue._(
    selected.date == asOf ? MarketInputState.real : MarketInputState.estimated,
    selected.value,
    selected.date,
  );
}

/// SPEC 4.9: the price for [asOf] with the last market close known.
///
/// A price at [lastClose] or newer is Real. A price older than [lastClose] is
/// an old price and is Estimated. With no price on or before [asOf] the result
/// is Missing, never zero.
SelectedMarketValue selectPrice(
  List<DatedMarketValue> prices, {
  required LocalDate asOf,
  required LocalDate lastClose,
}) {
  final selected = _nearestOnOrBefore(prices, asOf);
  if (selected == null) {
    return const SelectedMarketValue.missing();
  }
  return SelectedMarketValue._(
    selected.date.compareTo(lastClose) < 0
        ? MarketInputState.estimated
        : MarketInputState.real,
    selected.value,
    selected.date,
  );
}

/// The value with the latest date on or before [asOf]. Two values on one date:
/// the last written in the list wins. A value after [asOf] is never used.
DatedMarketValue? _nearestOnOrBefore(
  List<DatedMarketValue> values,
  LocalDate asOf,
) {
  DatedMarketValue? best;
  for (final value in values) {
    if (value.date.compareTo(asOf) > 0) {
      continue;
    }
    if (best == null || value.date.compareTo(best.date) >= 0) {
      best = value;
    }
  }
  return best;
}
