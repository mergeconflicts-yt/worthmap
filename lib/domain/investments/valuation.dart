// SPEC 4.5, 4.1; Appendix A: a held security valued in the main currency.
//
// value = quantity x price x FX rate, with one half-to-even round to the main
// currency's minor unit. The quantity and the price stay exact `Decimal`; the
// FX pair is the dated local pair. A missing price or rate gives a Missing
// value, never zero. A total that includes a held holding with a Missing value
// is Missing too: a partial sum never stands for the whole.
//
// A holding with no shares is not held. It does not make the total Missing and
// it is not counted in the number of holdings.
library;

import 'package:decimal/decimal.dart';

import '../../core/money.dart';
import '../prices/exchange_rate.dart';

/// One holding valued in the main currency.
final class HoldingValue {
  const HoldingValue._({
    required this.holdingId,
    required this.quantity,
    required this.currency,
    required this.price,
    required this.value,
    required this.priceEstimated,
    required this.rateEstimated,
  });

  final String holdingId;

  /// The shares or units held, exact.
  final Decimal quantity;

  /// The currency the security trades in.
  final Currency currency;

  /// The local price in [currency], or null when no price is known.
  final Decimal? price;

  /// The value in the main currency, or null when Missing.
  final Money? value;

  /// SPEC 4.9: the price is older than the last market close.
  final bool priceEstimated;

  /// SPEC 4.1: the rate is not for the value date.
  final bool rateEstimated;

  bool get isMissing => value == null;

  /// A holding with no shares is not held now.
  bool get isHeld => quantity > Decimal.zero;

  /// SPEC 4.9: a total that uses an old price or an earlier rate shows "Est.".
  bool get isEstimated => priceEstimated || rateEstimated;
}

/// SPEC 4.5: values one holding at [price] and the dated [rate].
///
/// [rate] is null for a holding in the main currency. A foreign holding with
/// no rate is Missing. A negative quantity or price throws [ArgumentError].
HoldingValue valueHolding({
  required String holdingId,
  required Decimal quantity,
  required Decimal? price,
  required Currency currency,
  required Currency mainCurrency,
  ExchangeRate? rate,
  bool priceEstimated = false,
  bool rateEstimated = false,
}) {
  if (quantity < Decimal.zero) {
    throw ArgumentError.value(quantity, 'quantity', 'Must not be negative');
  }
  if (price != null && price < Decimal.zero) {
    throw ArgumentError.value(price, 'price', 'Must not be negative');
  }

  Money? value;
  if (price != null) {
    final exactMajor = quantity * price;
    final mainMajor = currency == mainCurrency
        ? exactMajor
        : rate?.convertMajor(exactMajor, currency, mainCurrency);
    if (mainMajor != null) {
      value = Money.fromDecimal(mainMajor, mainCurrency);
    }
  }

  return HoldingValue._(
    holdingId: holdingId,
    quantity: quantity,
    currency: currency,
    price: price,
    value: value,
    priceEstimated: priceEstimated,
    rateEstimated: rateEstimated,
  );
}

/// The value of every holding and its total, in one main currency.
final class PortfolioValue {
  const PortfolioValue._({
    required this.holdings,
    required this.total,
    required this.isEmpty,
    required this.isMissing,
  });

  final List<HoldingValue> holdings;

  /// The total in the main currency, or null when Missing or empty.
  final Money? total;

  /// No holding has shares: None recorded.
  final bool isEmpty;

  /// A held holding has no value: the total is Missing.
  final bool isMissing;

  /// The number of holdings with shares.
  int get heldCount => holdings.where((holding) => holding.isHeld).length;
}

/// Values [holdings] and sums the held ones. An empty portfolio is None
/// recorded: its total is null, not zero. A held holding with a Missing value
/// makes the total Missing, never a partial sum.
PortfolioValue valueHoldings(
  List<HoldingValue> holdings,
  Currency mainCurrency,
) {
  final held = <HoldingValue>[
    for (final holding in holdings)
      if (holding.isHeld) holding,
  ];
  if (held.isEmpty) {
    return PortfolioValue._(
      holdings: holdings,
      total: null,
      isEmpty: true,
      isMissing: false,
    );
  }
  var sum = Money.zero(mainCurrency);
  for (final holding in held) {
    final value = holding.value;
    if (value == null) {
      return PortfolioValue._(
        holdings: holdings,
        total: null,
        isEmpty: false,
        isMissing: true,
      );
    }
    if (value.currency != mainCurrency) {
      throw ArgumentError.value(
        value.currency.code,
        'holdings',
        'Must be valued in the main currency',
      );
    }
    sum = sum + value;
  }
  return PortfolioValue._(
    holdings: holdings,
    total: sum,
    isEmpty: false,
    isMissing: false,
  );
}
