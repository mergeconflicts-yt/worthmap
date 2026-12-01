// SPEC 4.5, 9.4; DATABASE_DESIGN 4.4–4.6: the average-cost position engine.
//
// The engine reads authored investment transactions and produces the position
// of each security: quantity, cost basis, realised gain and the total
// dividends. It never reads a position observation as a trade and never
// invents cost (DECISIONS `CLOSED-G03`).
//
// Average cost is the v1 default (FIFO per account comes later). Buy fees and
// taxes stay in cost basis; a sale's fees and tax reduce its proceeds; the
// realised gain is fixed at the sale. Quantity and price are `Decimal`; money
// rounds once to the minor unit (AGENTS 2.3, SPEC 4.1).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/decimal.dart';
import '../../core/money.dart';

/// SPEC 9.4: the kinds of investment transaction.
enum InvestmentTransactionType {
  /// Shares bought with cash. Fees stay in cost basis.
  buy,

  /// Shares sold for cash. Fees and tax reduce the proceeds.
  sell,

  /// Cash dividend or interest. It changes no quantity and no cost.
  dividend,

  /// A share split. Quantity times [InvestmentTransaction.splitFactor].
  split,

  /// Shares moved in from another account, keeping their cost basis.
  transferIn,

  /// Shares moved out to another account, keeping their cost basis.
  transferOut,

  /// Shares received as a vest. The value at vest is their cost basis.
  vest,

  /// Shares bought through a share purchase plan at the plan price. It is an
  /// acquisition like [buy]; the plan discount is not modelled (DECISIONS
  /// `X44-LOTS-BASIS`).
  esppPurchase,
}

/// One authored investment transaction.
final class InvestmentTransaction {
  const InvestmentTransaction({
    required this.id,
    required this.type,
    required this.date,
    required this.accountId,
    required this.securityId,
    required this.quantity,
    required this.currency,
    this.price,
    this.amount,
    this.fees,
    this.tax,
    this.splitFactor,
    this.estimated = false,
  });

  final String id;
  final InvestmentTransactionType type;
  final LocalDate date;
  final String accountId;
  final String securityId;

  /// The share quantity as a positive magnitude.
  final Decimal quantity;

  final Currency currency;

  /// The price per share, when one was recorded.
  final Decimal? price;

  /// The cash amount, when it was recorded. A sell uses the gross proceeds.
  final Money? amount;

  /// Fees paid. A buy adds them to cost basis; a sale subtracts them.
  final Money? fees;

  /// Tax withheld. A buy adds it to cost basis; a sale subtracts it.
  final Money? tax;

  /// The split factor: 2 for a two-for-one split.
  final Decimal? splitFactor;

  /// True when the figure is estimated rather than recorded.
  final bool estimated;
}

/// One holding at the read date.
final class HoldingPosition {
  const HoldingPosition({
    required this.securityId,
    required this.currency,
    required this.quantity,
    required this.costBasis,
    required this.realisedGain,
  });

  final String securityId;
  final Currency currency;
  final Decimal quantity;

  /// The cost of the shares held now, including buy fees and taxes.
  final Money costBasis;

  /// The realised gain of every sale so far, fixed at each sale.
  final Money realisedGain;

  /// The average cost of one share, or null when no share is held.
  Decimal? get averageCost {
    if (quantity <= Decimal.zero) {
      return null;
    }
    return (costBasis.toDecimal() / quantity).toDecimal(
      scaleOnInfinitePrecision: 6,
    );
  }

  /// The market value at [price], or null when no price is known.
  Money? valueAt(Decimal? price) {
    if (price == null) {
      return null;
    }
    return _toMoney(quantity * price, currency);
  }

  /// SPEC 4.5: value less invested, or null when the value is Missing.
  Money? unrealisedGainAt(Decimal? price) {
    final value = valueAt(price);
    return value == null ? null : value - costBasis;
  }
}

/// The result of applying transactions: positions, dividends and the
/// currency of the book.
final class PositionBook {
  const PositionBook({
    required this.currency,
    required this.positions,
    required this.dividends,
    required this.realisedGain,
  });

  final Currency currency;

  /// By security id, in no particular order.
  final Map<String, HoldingPosition> positions;

  /// Cash dividends and interest received.
  final Money dividends;
  final Money realisedGain;
}

/// Applies [transactions] in date order (then in list order) to one currency.
///
/// Throws [ArgumentError] for a sale or transfer out above the shares held, a
/// mixed currency, or a non-positive quantity. A split needs a factor above
/// zero.
PositionBook buildPositions({
  required List<InvestmentTransaction> transactions,
  required Currency currency,
}) {
  // Date order, then the order supplied: two transactions on one day keep
  // their authored sequence.
  final ordered = <InvestmentTransaction>[
    for (final entry in transactions.asMap().entries) entry.value,
  ];
  final order = <int>[for (var i = 0; i < transactions.length; i++) i]
    ..sort((a, b) {
      final byDate = transactions[a].date.compareTo(transactions[b].date);
      return byDate != 0 ? byDate : a.compareTo(b);
    });
  ordered
    ..clear()
    ..addAll(<InvestmentTransaction>[
      for (final index in order) transactions[index],
    ]);

  final state = <String, _State>{};
  var dividends = Money.fromMinor(0, currency);
  var realised = Money.fromMinor(0, currency);

  for (final transaction in ordered) {
    if (transaction.currency != currency) {
      throw ArgumentError.value(
        transaction.currency.code,
        'transactions',
        'Must use the book currency',
      );
    }
    if (transaction.quantity < Decimal.zero) {
      throw ArgumentError.value(
        transaction.quantity,
        'quantity',
        'Not negative',
      );
    }
    final current = state.putIfAbsent(
      transaction.securityId,
      () => _State(currency),
    );
    switch (transaction.type) {
      case InvestmentTransactionType.buy:
        current.quantity = current.quantity + transaction.quantity;
        current.costBasis = current.costBasis + _costOf(transaction);
      case InvestmentTransactionType.esppPurchase:
        current.quantity = current.quantity + transaction.quantity;
        current.costBasis = current.costBasis + _costOf(transaction);
      case InvestmentTransactionType.vest:
        current.quantity = current.quantity + transaction.quantity;
        current.costBasis = current.costBasis + _costOf(transaction);
      case InvestmentTransactionType.transferIn:
        current.quantity = current.quantity + transaction.quantity;
        current.costBasis = current.costBasis + _costOf(transaction);
      case InvestmentTransactionType.sell:
        final costSold = _costOfShares(current, transaction.quantity);
        _remove(current, transaction.quantity);
        final proceeds = (transaction.amount ??
                _toMoney(
                  transaction.quantity * (transaction.price ?? Decimal.zero),
                  currency,
                )) -
            (transaction.fees ?? Money.fromMinor(0, currency)) -
            (transaction.tax ?? Money.fromMinor(0, currency));
        final gain = proceeds - costSold;
        current.costBasis = current.costBasis - costSold;
        current.realisedGain = current.realisedGain + gain;
        realised = realised + gain;
      case InvestmentTransactionType.transferOut:
        final costMoved = _costOfShares(current, transaction.quantity);
        _remove(current, transaction.quantity);
        current.costBasis = current.costBasis - costMoved;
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
        final amount = transaction.amount;
        if (amount != null) {
          dividends = dividends + amount;
        }
    }
  }

  return PositionBook(
    currency: currency,
    positions: <String, HoldingPosition>{
      for (final entry in state.entries)
        entry.key: HoldingPosition(
          securityId: entry.key,
          currency: currency,
          quantity: entry.value.quantity,
          costBasis: entry.value.costBasis,
          realisedGain: entry.value.realisedGain,
        ),
    },
    dividends: dividends,
    realisedGain: realised,
  );
}

/// The cost added by a buy, a vest or a transfer in: shares at the price, plus
/// fees and tax, or the recorded amount when one exists.
Money _costOf(InvestmentTransaction transaction) {
  final recorded = transaction.amount;
  final gross = recorded ??
      _toMoney(
        transaction.quantity * (transaction.price ?? Decimal.zero),
        transaction.currency,
      );
  return gross +
      (transaction.fees ?? Money.fromMinor(0, transaction.currency)) +
      (transaction.tax ?? Money.fromMinor(0, transaction.currency));
}

void _remove(_State current, Decimal quantity) {
  if (quantity > current.quantity) {
    throw ArgumentError.value(
      quantity,
      'quantity',
      'More shares than the position holds',
    );
  }
  current.quantity = current.quantity - quantity;
}

/// The average cost of [quantity] shares, one half-even round.
Money _costOfShares(_State current, Decimal quantity) {
  if (quantity == Decimal.zero || current.quantity == Decimal.zero) {
    return Money.fromMinor(0, current.costBasis.currency);
  }
  final average = (current.costBasis.toDecimal() / current.quantity)
      .toDecimal(scaleOnInfinitePrecision: 12);
  return _toMoney(average * quantity, current.costBasis.currency);
}

Money _toMoney(Decimal amount, Currency currency) {
  final major =
      roundToScale(amount, currency.minorUnits, RoundingMode.halfEven);
  return Money.fromDecimal(major, currency);
}

final class _State {
  _State(Currency currency)
      : costBasis = Money.fromMinor(0, currency),
        realisedGain = Money.fromMinor(0, currency);

  Decimal quantity = Decimal.zero;
  Money costBasis;
  Money realisedGain;
}
