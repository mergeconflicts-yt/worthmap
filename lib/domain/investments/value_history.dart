// SPEC 4.5, 6.7; SCREENS X43; DECISIONS `X43-PERIOD-HISTORY`: the portfolio
// value at a set of past dates.
//
// A value at a date is the shares held on that date times the price on or
// before it, converted at the dated local rate, plus the account cash on that
// date. Every part is a recorded fact: the quantity comes from the authored
// transactions, the price from the local quotes, the rate from the local FX
// records and the cash from the account balance read.
//
// A missing price, rate or cash value makes that point Missing. A partial sum
// never stands for the whole (SPEC 4.3, 4.5), and an empty portfolio is None
// recorded, not zero.
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../prices/exchange_rate.dart';
import 'position.dart';
import 'valuation.dart';

/// One holding with its recorded events and its dated lookups.
final class HoldingHistory {
  const HoldingHistory({
    required this.holdingId,
    required this.securityId,
    required this.currency,
    required this.transactions,
    required this.priceAt,
    required this.rateAt,
  });

  final String holdingId;
  final String securityId;
  final Currency currency;

  /// The authored transactions of this holding, any order.
  final List<InvestmentTransaction> transactions;

  /// The local price on or before the date, or null when none is known.
  final Decimal? Function(LocalDate date) priceAt;

  /// The local pair to the main currency on or before the date. Null for a
  /// holding in the main currency, and null when no rate is recorded.
  final ExchangeRate? Function(LocalDate date) rateAt;
}

/// One date and the portfolio value on it.
final class PortfolioHistoryPoint {
  const PortfolioHistoryPoint({
    required this.date,
    required this.value,
    required this.estimated,
  });

  final LocalDate date;

  /// The value on [date], or null when a part of it is Missing.
  final Money? value;

  /// SPEC 4.9: a price or a rate is older than the date.
  final bool estimated;
}

/// The shares of one holding on [date], before any later event.
///
/// A sale or transfer out above the shares held on that date throws, so an
/// inconsistent history is a programmer error, not a zero.
Decimal holdingQuantityAt({
  required List<InvestmentTransaction> transactions,
  required String securityId,
  required Currency currency,
  required LocalDate date,
}) {
  final upToDate = <InvestmentTransaction>[
    for (final transaction in transactions)
      if (transaction.date.compareTo(date) <= 0) transaction,
  ];
  if (upToDate.isEmpty) {
    return Decimal.zero;
  }
  final book = buildPositions(transactions: upToDate, currency: currency);
  return book.positions[securityId]?.quantity ?? Decimal.zero;
}

/// The value of every holding on [date], before the account cash.
///
/// An empty list is an empty portfolio. A held holding with no price makes
/// the total Missing.
PortfolioValue valueHoldingsAt({
  required List<HoldingHistory> holdings,
  required Currency mainCurrency,
  required LocalDate date,
}) {
  final values = <HoldingValue>[
    for (final holding in holdings)
      valueHolding(
        holdingId: holding.holdingId,
        quantity: holdingQuantityAt(
          transactions: holding.transactions,
          securityId: holding.securityId,
          currency: holding.currency,
          date: date,
        ),
        price: holding.priceAt(date),
        currency: holding.currency,
        mainCurrency: mainCurrency,
        rate: holding.currency == mainCurrency ? null : holding.rateAt(date),
      ),
  ];
  return valueHoldings(values, mainCurrency);
}

/// The portfolio value on [date]: the holdings plus the account cash.
///
/// [cashAt] returns the cash in the investment accounts on that date, or null
/// when a balance is Missing. A null cash value makes the point Missing, even
/// when every holding is valued.
Money? portfolioValueAt({
  required List<HoldingHistory> holdings,
  required Currency mainCurrency,
  required LocalDate date,
  required Money? Function(LocalDate date) cashAt,
}) {
  final cash = cashAt(date);
  if (cash == null) {
    return null;
  }
  final value = valueHoldingsAt(
    holdings: holdings,
    mainCurrency: mainCurrency,
    date: date,
  );
  if (value.isEmpty) {
    // None recorded plus a known cash is the cash alone.
    return cash;
  }
  if (value.total == null) {
    return null;
  }
  return value.total! + cash;
}

/// The value on each date in [dates], oldest first.
///
/// [estimatedAt] reports whether a price or a rate used on that date is older
/// than the date (SPEC 4.9). The caller keeps the rule, so the history stays
/// one definition.
List<PortfolioHistoryPoint> buildValueHistory({
  required List<HoldingHistory> holdings,
  required Currency mainCurrency,
  required List<LocalDate> dates,
  required Money? Function(LocalDate date) cashAt,
  bool Function(LocalDate date)? estimatedAt,
}) {
  final sorted = <LocalDate>[...dates]..sort((a, b) => a.compareTo(b));
  return <PortfolioHistoryPoint>[
    for (final date in sorted)
      PortfolioHistoryPoint(
        date: date,
        value: portfolioValueAt(
          holdings: holdings,
          mainCurrency: mainCurrency,
          date: date,
          cashAt: cashAt,
        ),
        estimated: estimatedAt?.call(date) ?? false,
      ),
  ];
}
