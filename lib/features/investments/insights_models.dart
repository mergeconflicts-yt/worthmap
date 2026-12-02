// X43h (SPEC 4.5, 6.7; SCREENS X43h; flow F11): the read model of the
// insights screen.
//
// Every fact is calculated on the phone from recorded data: the top movers,
// the largest holding, the currency split and effect, the money added by
// regular investments, the lots, the fees and the corporate actions. A fact
// that is not known is null and shows Missing, never zero (SPEC 4.3).

import '../../core/money.dart';
import '../../core/percent.dart';
import '../../domain/investments/allocation.dart';

/// One of the two largest moves of the day.
final class InsightMover {
  const InsightMover({required this.symbol, this.todayPercent});

  final String symbol;
  final Percent? todayPercent;
}

/// X43h: the prepared insights.
final class InsightsView {
  const InsightsView({
    required this.currency,
    required this.year,
    required this.movers,
    required this.largestSymbol,
    required this.largestShare,
    required this.currencies,
    required this.currencyEffect,
    required this.effectCurrencies,
    required this.monthlyAdded,
    required this.monthlyNames,
    required this.lots,
    required this.lotsOverOneYear,
    required this.feesThisYear,
    required this.splitsThisYear,
  });

  final Currency currency;
  final int year;

  /// Up to two holdings with the largest move today.
  final List<InsightMover> movers;

  /// The largest holding and its share of the investments.
  final String? largestSymbol;
  final Percent? largestShare;

  /// The currency split, largest first.
  final List<AllocationGroup> currencies;

  /// SPEC 4.5: the exchange-rate part of the gain, or null when Missing.
  final Money? currencyEffect;

  /// The currencies of the foreign holdings the effect covers.
  final List<String> effectCurrencies;

  /// The regular investment amount a month, or null when none is recorded.
  final Money? monthlyAdded;
  final List<String> monthlyNames;

  final int lots;
  final int lotsOverOneYear;
  final Money? feesThisYear;
  final int splitsThisYear;
}
