// X44 (SPEC 4.5, 6.7; SCREENS X44; flow F11): the read model of one holding.
//
// One screen reads one prepared view: the hero, the price series of each
// period, the position facts, the lots and the origins. Money is in minor
// units and shares stay exact. A value that is not known is null and shows
// Missing, never zero (SPEC 4.3).

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../domain/investments/holding_detail.dart';

/// One point of the X44 price line, in the security's currency.
final class HoldingChartPoint {
  const HoldingChartPoint({required this.date, required this.price});

  final LocalDate date;
  final Money price;
}

/// SCREENS X44: one period's price line and its change.
final class HoldingChartSeries {
  const HoldingChartSeries({
    required this.points,
    this.change,
    this.changePercent,
  });

  /// Empty when fewer than two prices are recorded.
  final List<HoldingChartPoint> points;

  /// The last price less the first, in the security's currency.
  final Money? change;
  final Percent? changePercent;

  bool get hasLine => points.length >= 2;
}

/// X44: the prepared holding, or null when it is not held.
final class HoldingDetailView {
  const HoldingDetailView({
    required this.accountId,
    required this.securityId,
    required this.symbol,
    required this.name,
    required this.exchange,
    required this.currency,
    required this.mainCurrency,
    required this.quantity,
    required this.price,
    required this.value,
    required this.todayChange,
    required this.todayPercent,
    required this.yearChange,
    required this.yearPercent,
    required this.invested,
    required this.unrealised,
    required this.unrealisedPercent,
    required this.realisedAllTime,
    required this.dividends,
    required this.ofInvestments,
    required this.ofNetWorth,
    required this.averageCost,
    required this.priceDate,
    required this.isEstimated,
    required this.sector,
    required this.accountName,
    required this.lots,
    required this.origins,
    required this.series,
  });

  /// The holding's account and security, for the C04 preset
  /// (DECISIONS `C04-PRESET`).
  final String accountId;
  final String securityId;

  final String symbol;
  final String name;

  /// The listing venue, or empty when it is not recorded.
  final String exchange;

  /// The security's currency.
  final Currency currency;
  final Currency mainCurrency;
  final Decimal quantity;

  /// The last price of one share, in [currency], or null when Missing.
  final Decimal? price;

  /// The value in [mainCurrency], or null when Missing.
  final Money? value;
  final Money? todayChange;
  final Percent? todayPercent;
  final Money? yearChange;
  final Percent? yearPercent;

  /// The cost basis of the shares held now, in [mainCurrency].
  final Money? invested;
  final Money? unrealised;
  final Percent? unrealisedPercent;

  /// The realised gain of every sale, in [mainCurrency].
  final Money? realisedAllTime;

  /// Dividends received in [mainCurrency], or null when a rate is Missing.
  final Money? dividends;

  /// The holding's share of the investments value and of net worth.
  final Percent? ofInvestments;
  final Percent? ofNetWorth;

  /// The average cost of one share in [currency], or null when none is held.
  final Decimal? averageCost;

  /// The newest price date, or null when no price is recorded.
  final LocalDate? priceDate;

  /// True when the newest price is older than today.
  final bool isEstimated;

  /// SPEC 6.7: the recorded sector, or null when not recorded.
  final String? sector;
  final String accountName;

  /// SCREENS X44 "Lots": the recorded acquisitions, oldest first.
  final List<HoldingLot> lots;

  /// SCREENS X44 "Where the shares came from".
  final HoldingOrigins origins;

  /// The price series of each period.
  final Map<HoldingPeriod, HoldingChartSeries> series;

  /// The average cost as a price of one share, or null.
  Money? get averageCostMoney =>
      averageCost == null ? null : Money.fromDecimal(averageCost!, currency);

  HoldingChartSeries seriesFor(HoldingPeriod period) =>
      series[period] ?? const HoldingChartSeries(points: <HoldingChartPoint>[]);
}
