// X43e, X43f, X43h (SPEC 4.5, 6.7; SCREENS X43e–X43h; flow F11): the read
// models of gains, dividends and insights.
//
// Every figure comes from recorded transactions, local quotes and the
// portfolio value. A value that is not known is null and shows Missing, never
// zero (SPEC 4.3).

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';

/// SCREENS X43e: the period control.
enum GainsPeriod { thisYear, allTime }

/// One holding and its gain today.
final class HoldingGain {
  const HoldingGain({
    required this.symbol,
    required this.name,
    required this.value,
    required this.invested,
    this.gain,
    this.gainPercent,
  });

  final String symbol;
  final String name;

  /// The value in the main currency, or null when Missing.
  final Money? value;

  /// The cost basis of the shares held now, or null when Missing.
  final Money? invested;

  /// Value less invested, or null when Missing.
  final Money? gain;
  final Percent? gainPercent;
}

/// One sale in the chosen period.
final class SaleView {
  const SaleView({
    required this.symbol,
    required this.date,
    required this.quantity,
    required this.gain,
  });

  final String symbol;
  final LocalDate date;
  final Decimal quantity;

  /// The realised gain, or null when Missing.
  final Money? gain;
}

/// X43e: the gains and the flows of the portfolio.
final class GainsView {
  const GainsView({
    required this.currency,
    required this.year,
    required this.value,
    required this.invested,
    required this.unrealised,
    required this.unrealisedPercent,
    required this.realisedThisYear,
    required this.realisedAllTime,
    required this.dividendsThisYear,
    required this.dividendsAllTime,
    required this.feesThisYear,
    required this.feesAllTime,
    required this.holdings,
    required this.salesThisYear,
    required this.salesAllTime,
    required this.lots,
    required this.lotsOverOneYear,
    required this.cash,
    this.splitsThisYear = 0,
  });

  final Currency currency;
  final int year;
  final Money? value;
  final Money? invested;
  final Money? unrealised;
  final Percent? unrealisedPercent;
  final Money? realisedThisYear;
  final Money? realisedAllTime;
  final Money? dividendsThisYear;
  final Money? dividendsAllTime;
  final Money? feesThisYear;
  final Money? feesAllTime;

  /// The holdings with a gain, largest gain first.
  final List<HoldingGain> holdings;
  final List<SaleView> salesThisYear;
  final List<SaleView> salesAllTime;

  /// The recorded acquisition lots and those held over one year.
  final int lots;
  final int lotsOverOneYear;

  /// The recorded share splits in the year.
  final int splitsThisYear;

  /// Cash in the investment accounts, or null when Missing.
  final Money? cash;

  bool get isMissing => value == null || invested == null;

  /// The realised gain of [period], or null when Missing.
  Money? realisedFor(GainsPeriod period) => switch (period) {
        GainsPeriod.thisYear => realisedThisYear,
        GainsPeriod.allTime => realisedAllTime,
      };

  /// The dividends of [period], or null when Missing.
  Money? dividendsFor(GainsPeriod period) => switch (period) {
        GainsPeriod.thisYear => dividendsThisYear,
        GainsPeriod.allTime => dividendsAllTime,
      };

  /// The fees of [period], or null when Missing.
  Money? feesFor(GainsPeriod period) => switch (period) {
        GainsPeriod.thisYear => feesThisYear,
        GainsPeriod.allTime => feesAllTime,
      };

  /// The sales of [period].
  List<SaleView> salesFor(GainsPeriod period) => switch (period) {
        GainsPeriod.thisYear => salesThisYear,
        GainsPeriod.allTime => salesAllTime,
      };
}
