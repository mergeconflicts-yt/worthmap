// X43 (SPEC 6.7, 4.5; SCREENS X43; flow F11): the read model of the
// investments hub.
//
// The screen reads one prepared view. The view carries the value and its
// today's change, the holdings the filters keep, the currency split and the
// facts. Every number is exact: money in minor units, shares and percentages
// from `Percent`. A value that is not known is null and shows Missing, never
// zero (SPEC 4.9).

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';

/// SCREENS X43: the period control of the hero.
enum PortfolioPeriod { oneDay, oneMonth, oneYear, all }

/// One period change: the amount and the percentage of the period start.
final class PeriodChange {
  const PeriodChange({required this.amount, required this.percent});

  final Money amount;
  final Percent percent;
}

/// One holding row in the list view.
final class PortfolioHoldingView {
  const PortfolioHoldingView({
    required this.symbol,
    required this.name,
    required this.assetClass,
    required this.value,
    this.currencyCode = 'USD',
    this.todayChange,
    this.todayPercent,
  });

  final String symbol;
  final String name;

  /// SPEC 6.7: the class that the badge colour and monogram use.
  final String assetClass;

  /// SPEC 4.5: the security's currency, or the account currency for cash.
  final String currencyCode;

  /// The value in the main currency, or null when Missing.
  final Money? value;

  /// The signed change today, or null when no previous price is known.
  final Money? todayChange;
  final Percent? todayPercent;
}

/// One repeating investment rule or scheduled vest (SCREENS X43).
final class PortfolioRegularView {
  const PortfolioRegularView({
    required this.name,
    required this.currency,
    this.amountMinor,
    this.date,
  });

  final String name;
  final String currency;
  final int? amountMinor;

  /// The next expected date, or null when the rule has no date in the
  /// horizon.
  final LocalDate? date;
}

/// One currency group of the value.
final class PortfolioCurrencyView {
  const PortfolioCurrencyView({
    required this.code,
    required this.value,
    required this.share,
  });

  final String code;
  final Money value;
  final Percent share;
}

/// One point of the hero line: a session time and the value at that time.
final class PortfolioPoint {
  const PortfolioPoint({required this.label, required this.amount});

  /// The axis label, for example "9:30 AM".
  final String label;

  /// The value at that time, or null when Missing.
  final Money? amount;
}

/// X43: the prepared investments hub.
final class PortfolioView {
  const PortfolioView({
    required this.mainCurrency,
    required this.holdings,
    required this.currencies,
    this.value,
    this.valueMissing = false,
    this.valueEstimated = false,
    this.todayChange,
    this.todayPercent,
    this.unrealised,
    this.unrealisedPercent,
    this.realisedThisYear,
    this.year,
    this.largestSymbol,
    this.largestShare,
    this.priceDate,
    this.investedMissing = true,
    this.regularInvestments = const <PortfolioRegularView>[],
    this.heroSeries = const <PortfolioPoint>[],
  });

  final Currency mainCurrency;

  /// The value of every held holding and the cash in investment accounts.
  final Money? value;

  /// A held holding or the cash is Missing: the total is Missing.
  final bool valueMissing;

  /// SPEC 4.9: an old price or an earlier rate.
  final bool valueEstimated;

  /// The change today, or null when Missing.
  final Money? todayChange;
  final Percent? todayPercent;

  /// SPEC 4.5: value less invested. Null until the cost basis is known in the
  /// main currency.
  final Money? unrealised;
  final Percent? unrealisedPercent;

  /// SPEC 4.5: realised gain this year.
  final Money? realisedThisYear;

  /// The year of [realisedThisYear] and [largestShare]'s headings.
  final int? year;

  /// The largest holding by value, or null when the value is Missing or empty.
  final String? largestSymbol;
  final Percent? largestShare;

  /// The newest local quote date; the header names it.
  final LocalDate? priceDate;

  /// True while Invested and Unrealised are not known in the main currency.
  final bool investedMissing;

  final List<PortfolioHoldingView> holdings;
  final List<PortfolioCurrencyView> currencies;

  /// The repeating investment rules (`REGULAR-INVEST`).
  final List<PortfolioRegularView> regularInvestments;

  /// The hero line for the chosen period. Empty until the app records a value
  /// history (`X43-PERIOD-HISTORY`); the demo seeds a 1D session.
  final List<PortfolioPoint> heroSeries;

  /// SPEC 6.7: the number of holdings with shares.
  int get heldCount => holdings.length;

  bool get isEmpty => holdings.isEmpty && !valueMissing;

  /// SCREENS X43: the hero change for [period]. Only today is recorded until
  /// the value history exists.
  PeriodChange? changeFor(PortfolioPeriod period) {
    if (period != PortfolioPeriod.oneDay) {
      return null;
    }
    final amount = todayChange;
    final percent = todayPercent;
    if (amount == null || percent == null) {
      return null;
    }
    return PeriodChange(amount: amount, percent: percent);
  }
}
