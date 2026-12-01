// X44 (SPEC 4.5, 9.4; SCREENS X44; flow F11): the facts of one holding.
//
// The lots and the origin of the shares come from the authored transactions.
// An acquisition lot is a buy, a vest, a share-plan purchase or a transfer in.
// A sale, a dividend, a split or a fee is not a lot. The price series comes
// from the local quotes on or before today; a missing price is Missing, never
// zero (SPEC 4.3).
//
// The per-lot change is the recorded price against today's price. It is not a
// realised or unrealised gain: the cost method is average cost (DECISIONS
// `X44-LOTS-BASIS`).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import 'position.dart';

/// SCREENS X44 "Where the shares came from": the origin of an acquisition.
enum HoldingOrigin { vest, purchasePlan, bought, transferred }

/// SCREENS X44: the price-chart period control.
enum HoldingPeriod { oneDay, oneWeek, oneMonth, yearToDate, oneYear, all }

/// One acquisition lot of a holding.
final class HoldingLot {
  const HoldingLot({
    required this.id,
    required this.date,
    required this.origin,
    required this.shares,
    this.price,
    this.estimated = false,
  });

  final String id;
  final LocalDate date;
  final HoldingOrigin origin;

  /// The shares the acquisition recorded.
  final Decimal shares;

  /// The price per share at the acquisition, or null when Missing.
  final Decimal? price;
  final bool estimated;
}

/// One origin and its share of the acquired shares.
final class HoldingOriginShare {
  const HoldingOriginShare({
    required this.origin,
    required this.shares,
    required this.share,
  });

  final HoldingOrigin origin;
  final Decimal shares;
  final Percent share;
}

/// SCREENS X44: the origins of the shares held, in enum order.
final class HoldingOrigins {
  const HoldingOrigins({required this.shares, required this.rows});

  /// The sum of the recorded acquisitions.
  final Decimal shares;
  final List<HoldingOriginShare> rows;
}

/// One local price of a security, oldest first.
final class PriceObservation {
  const PriceObservation({required this.date, required this.price});

  final LocalDate date;
  final Decimal price;
}

/// SCREENS X44: the price points of one period and its change.
///
/// An empty [points] list means no line: fewer than two prices are recorded.
final class HoldingPriceSeries {
  const HoldingPriceSeries({
    required this.points,
    required this.change,
    required this.changePercent,
  });

  final List<PriceObservation> points;

  /// The last price less the first one, or null when the line is Missing.
  final Money? change;
  final Percent? changePercent;
}

/// The acquisition lots of [transactions], oldest first.
///
/// Two acquisitions on one date keep the order supplied. A price comes from
/// the transaction, or from its amount divided by its shares.
List<HoldingLot> holdingLots(List<InvestmentTransaction> transactions) {
  final order = <int>[for (var i = 0; i < transactions.length; i++) i]
    ..sort((a, b) {
      final byDate = transactions[a].date.compareTo(transactions[b].date);
      return byDate != 0 ? byDate : a.compareTo(b);
    });

  final lots = <HoldingLot>[];
  for (final index in order) {
    final transaction = transactions[index];
    final origin = _originOf(transaction.type);
    if (origin == null) {
      continue;
    }
    lots.add(
      HoldingLot(
        id: transaction.id,
        date: transaction.date,
        origin: origin,
        shares: transaction.quantity,
        price: _priceOf(transaction),
        estimated: transaction.estimated,
      ),
    );
  }
  return lots;
}

/// The shares of each origin and their whole-percent share of the total.
HoldingOrigins holdingOrigins(List<InvestmentTransaction> transactions) {
  final lots = holdingLots(transactions);
  if (lots.isEmpty) {
    return HoldingOrigins(
      shares: Decimal.zero,
      rows: const <HoldingOriginShare>[],
    );
  }
  final byOrigin = <HoldingOrigin, Decimal>{};
  var total = Decimal.zero;
  for (final lot in lots) {
    byOrigin[lot.origin] = (byOrigin[lot.origin] ?? Decimal.zero) + lot.shares;
    total = total + lot.shares;
  }
  if (total <= Decimal.zero) {
    return HoldingOrigins(
      shares: Decimal.zero,
      rows: const <HoldingOriginShare>[],
    );
  }
  final present = <HoldingOrigin>[
    for (final origin in HoldingOrigin.values)
      if ((byOrigin[origin] ?? Decimal.zero) > Decimal.zero) origin,
  ];
  final shares = Percent.split(
    <Decimal>[for (final origin in present) byOrigin[origin]!],
    scale: 0,
  );
  return HoldingOrigins(
    shares: total,
    rows: <HoldingOriginShare>[
      for (var i = 0; i < present.length; i++)
        HoldingOriginShare(
          origin: present[i],
          shares: byOrigin[present[i]]!,
          share: shares[i],
        ),
    ],
  );
}

/// The price points of [period] and the change from its first to its last.
///
/// A longer period keeps the last quote of each month, at most [maxPoints].
/// One day uses the two latest quotes, because a local series holds no
/// intraday values.
HoldingPriceSeries holdingPriceSeries({
  required List<PriceObservation> observations,
  required HoldingPeriod period,
  required LocalDate today,
  required Currency currency,
  int maxPoints = 12,
}) {
  if (maxPoints < 2) {
    throw ArgumentError.value(maxPoints, 'maxPoints', 'Must be two or more');
  }
  final usable = <PriceObservation>[
    for (final observation in observations)
      if (observation.date.compareTo(today) <= 0) observation,
  ]..sort((a, b) => a.date.compareTo(b.date));

  final List<PriceObservation> selected;
  if (period == HoldingPeriod.oneDay) {
    selected = usable.length < 2
        ? const <PriceObservation>[]
        : usable.sublist(usable.length - 2);
  } else {
    if (usable.isEmpty) {
      selected = const <PriceObservation>[];
    } else {
      final start = _startOf(period, today, usable.first.date);
      final inRange = <PriceObservation>[
        for (final observation in usable)
          if (observation.date.compareTo(start) >= 0) observation,
      ];
      selected = _monthEnds(inRange, maxPoints);
    }
  }

  if (selected.length < 2) {
    return const HoldingPriceSeries(
      points: <PriceObservation>[],
      change: null,
      changePercent: null,
    );
  }
  final first = selected.first.price;
  final last = selected.last.price;
  final difference = last - first;
  return HoldingPriceSeries(
    points: selected,
    change: Money.fromDecimal(difference, currency),
    changePercent: first == Decimal.zero
        ? null
        : Percent.fromFraction(
            (difference / first).toDecimal(scaleOnInfinitePrecision: 12),
          ),
  );
}

HoldingOrigin? _originOf(InvestmentTransactionType type) => switch (type) {
      InvestmentTransactionType.buy => HoldingOrigin.bought,
      InvestmentTransactionType.vest => HoldingOrigin.vest,
      InvestmentTransactionType.esppPurchase => HoldingOrigin.purchasePlan,
      InvestmentTransactionType.transferIn => HoldingOrigin.transferred,
      _ => null,
    };

Decimal? _priceOf(InvestmentTransaction transaction) {
  final recorded = transaction.price;
  if (recorded != null) {
    return recorded;
  }
  final amount = transaction.amount;
  if (amount == null || transaction.quantity <= Decimal.zero) {
    return null;
  }
  return (amount.toDecimal() / transaction.quantity)
      .toDecimal(scaleOnInfinitePrecision: 6);
}

LocalDate _startOf(HoldingPeriod period, LocalDate today, LocalDate first) =>
    switch (period) {
      HoldingPeriod.oneDay => first,
      HoldingPeriod.oneWeek => _addDays(today, -7),
      HoldingPeriod.oneMonth => _addMonths(today, -1),
      HoldingPeriod.yearToDate => LocalDate(today.year, 1, 1),
      HoldingPeriod.oneYear => _addMonths(today, -12),
      HoldingPeriod.all => first,
    };

/// The last quote of each month, then the latest quote. At most [maxPoints].
List<PriceObservation> _monthEnds(
  List<PriceObservation> source,
  int maxPoints,
) {
  if (source.length <= maxPoints) {
    return source;
  }
  final byMonth = <(int, int), PriceObservation>{};
  for (final observation in source) {
    byMonth[(observation.date.year, observation.date.month)] = observation;
  }
  final monthly = byMonth.values.toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final latest = source.last;
  final kept = <PriceObservation>[...monthly];
  if (kept.isEmpty || kept.last.date != latest.date) {
    kept.add(latest);
  }
  if (kept.length <= maxPoints) {
    return kept;
  }
  return kept.sublist(kept.length - maxPoints);
}

LocalDate _addDays(LocalDate date, int days) {
  var year = date.year;
  var month = date.month;
  var day = date.day + days;
  while (day < 1) {
    month--;
    if (month < 1) {
      month = 12;
      year--;
    }
    day += LocalDate.daysInMonth(year, month);
  }
  while (day > LocalDate.daysInMonth(year, month)) {
    day -= LocalDate.daysInMonth(year, month);
    month++;
    if (month > 12) {
      month = 1;
      year++;
    }
  }
  return LocalDate(year, month, day);
}

LocalDate _addMonths(LocalDate date, int months) {
  final total = date.year * 12 + (date.month - 1) + months;
  final year = total ~/ 12;
  final month = total % 12 + 1;
  final day = date.day > LocalDate.daysInMonth(year, month)
      ? LocalDate.daysInMonth(year, month)
      : date.day;
  return LocalDate(year, month, day);
}
