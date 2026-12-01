// SPEC 4.5, 13.13; Appendix A: invested and realised in the main currency.
//
// Invested is the cost basis of the shares held now, converted at each
// purchase-date rate. A sale removes the average share of that cost and fixes
// its realised gain at the sale date; fees and tax on a sale reduce the
// proceeds. A split changes the quantity only, and a transfer out removes its
// share of the cost with no gain.
//
// A missing rate for any acquisition, sale or transfer makes the whole result
// Missing. Missing is never zero (SPEC 4.9). Amounts stay exact `Decimal` and
// round once to the main currency's minor unit.
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../prices/exchange_rate.dart';
import 'position.dart';

/// SPEC 4.5: the invested cost and the realised gain of one holding book, in
/// the main currency. Null values mean Missing.
final class InvestedPosition {
  const InvestedPosition._({
    required this.invested,
    required this.realisedAllTime,
    required this.realisedThisYear,
  });

  /// The cost basis of the shares held now, or null when Missing.
  final Money? invested;

  /// The realised gain of every sale, or null when Missing.
  final Money? realisedAllTime;

  /// The realised gain of the sales in the asked year, or null when Missing.
  final Money? realisedThisYear;

  bool get isMissing => invested == null;
}

/// The precision kept for a proportional cost. Far above the minor unit, so
/// the final round is the only one that can move a digit.
const int _shareScale = 12;

/// Applies [transactions] in date order (then list order) and returns the
/// invested cost and the realised gain in [mainCurrency].
///
/// [rateOn] returns the pair that covers [mainCurrency] and the transaction
/// currency on a date, or null when no rate is recorded. A transaction in the
/// main currency needs no rate.
InvestedPosition investedInMain({
  required List<InvestmentTransaction> transactions,
  required Currency mainCurrency,
  required int year,
  required ExchangeRate? Function(Currency currency, LocalDate date) rateOn,
}) {
  final order = <int>[for (var i = 0; i < transactions.length; i++) i]
    ..sort((a, b) {
      final byDate = transactions[a].date.compareTo(transactions[b].date);
      return byDate != 0 ? byDate : a.compareTo(b);
    });

  final state = <String, _InvestedState>{};
  var realisedAll = Money.zero(mainCurrency);
  var realisedYear = Money.zero(mainCurrency);
  var missing = false;

  for (final index in order) {
    final transaction = transactions[index];
    if (transaction.quantity < Decimal.zero) {
      throw ArgumentError.value(
        transaction.quantity,
        'quantity',
        'Not negative',
      );
    }
    final current = state.putIfAbsent(
      transaction.securityId,
      _InvestedState.new,
    );
    switch (transaction.type) {
      case InvestmentTransactionType.buy:
      case InvestmentTransactionType.vest:
      case InvestmentTransactionType.transferIn:
      case InvestmentTransactionType.esppPurchase:
        final cost = _costOf(transaction);
        final converted = _convert(
          cost,
          transaction.currency,
          mainCurrency,
          rateOn,
          transaction.date,
        );
        current.quantity = current.quantity + transaction.quantity;
        if (converted == null) {
          missing = true;
        } else {
          current.cost = (current.cost ?? Money.zero(mainCurrency)) + converted;
        }
      case InvestmentTransactionType.sell:
        if (transaction.quantity > current.quantity) {
          throw ArgumentError.value(
            transaction.quantity,
            'quantity',
            'More shares than the position holds',
          );
        }
        final removed = _shareOfCost(
          current,
          transaction.quantity,
          mainCurrency,
        );
        final proceeds = (transaction.amount ??
                _toMoney(
                  transaction.quantity * (transaction.price ?? Decimal.zero),
                  transaction.currency,
                )) -
            (transaction.fees ?? Money.fromMinor(0, transaction.currency)) -
            (transaction.tax ?? Money.fromMinor(0, transaction.currency));
        final proceedsMain = _convert(
          proceeds,
          transaction.currency,
          mainCurrency,
          rateOn,
          transaction.date,
        );
        current.quantity = current.quantity - transaction.quantity;
        if (removed == null || proceedsMain == null) {
          missing = true;
          current.cost = null;
        } else {
          final gain = proceedsMain - removed;
          realisedAll = realisedAll + gain;
          if (transaction.date.year == year) {
            realisedYear = realisedYear + gain;
          }
          current.cost = current.cost! - removed;
        }
      case InvestmentTransactionType.transferOut:
        if (transaction.quantity > current.quantity) {
          throw ArgumentError.value(
            transaction.quantity,
            'quantity',
            'More shares than the position holds',
          );
        }
        final removed = _shareOfCost(
          current,
          transaction.quantity,
          mainCurrency,
        );
        current.quantity = current.quantity - transaction.quantity;
        if (removed == null) {
          missing = true;
          current.cost = null;
        } else {
          current.cost = current.cost! - removed;
        }
      case InvestmentTransactionType.split:
        final factor = transaction.splitFactor;
        if (factor == null || factor <= Decimal.zero) {
          throw ArgumentError.value(
            factor,
            'splitFactor',
            'A split needs a factor above zero',
          );
        }
        current.quantity = current.quantity * factor;
      case InvestmentTransactionType.dividend:
        break;
    }
  }

  if (missing) {
    return const InvestedPosition._(
      invested: null,
      realisedAllTime: null,
      realisedThisYear: null,
    );
  }

  var invested = Money.zero(mainCurrency);
  for (final position in state.values) {
    invested = invested + (position.cost ?? Money.zero(mainCurrency));
  }
  return InvestedPosition._(
    invested: invested,
    realisedAllTime: realisedAll,
    realisedThisYear: realisedYear,
  );
}

/// SPEC 4.5: the cost of one acquisition in its own currency, including fees
/// and tax.
Money _costOf(InvestmentTransaction transaction) {
  final gross = transaction.amount ??
      _toMoney(
        transaction.quantity * (transaction.price ?? Decimal.zero),
        transaction.currency,
      );
  return gross +
      (transaction.fees ?? Money.fromMinor(0, transaction.currency)) +
      (transaction.tax ?? Money.fromMinor(0, transaction.currency));
}

/// The average-cost share of the position for [quantity] shares, or null when
/// the cost is not known.
Money? _shareOfCost(
  _InvestedState current,
  Decimal quantity,
  Currency mainCurrency,
) {
  if (quantity == Decimal.zero ||
      current.quantity == Decimal.zero ||
      current.cost == null) {
    return Money.zero(mainCurrency);
  }
  final share = (quantity / current.quantity).toDecimal(
    scaleOnInfinitePrecision: _shareScale,
  );
  return Money.fromDecimal(current.cost!.toDecimal() * share, mainCurrency);
}

/// Converts [amount] to [mainCurrency] at the dated pair, or null when no pair
/// covers both currencies.
Money? _convert(
  Money amount,
  Currency currency,
  Currency mainCurrency,
  ExchangeRate? Function(Currency currency, LocalDate date) rateOn,
  LocalDate date,
) {
  if (currency == mainCurrency) {
    return amount;
  }
  return rateOn(currency, date)?.convert(amount, mainCurrency);
}

Money _toMoney(Decimal amount, Currency currency) =>
    Money.fromDecimal(amount, currency);

final class _InvestedState {
  Decimal quantity = Decimal.zero;
  Money? cost;
}
