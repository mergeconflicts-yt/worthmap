// SPEC 6.9; SCREENS X71; DECISIONS `CLOSED-G10`: the month summary.
//
// Kept is money in less spending, and its share of money in. The summary keeps
// the six months before the close for the trend, the month's net worth and its
// change, spending against the limit, the largest category, and fees and
// interest. A value that is not known is null and shows Missing, never zero
// (SPEC 4.3).

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';

/// One month of the kept trend.
final class KeptMonth {
  const KeptMonth({required this.month, this.kept, this.moneyIn});

  /// The first day of the month.
  final LocalDate month;

  /// Kept that month, or null when Missing.
  final Money? kept;

  /// Money in that month, or null when Missing. It gives the kept share.
  final Money? moneyIn;

  /// Kept as a share of money in, or null when Missing or money in is zero.
  Percent? get keptPercent => keptShare(moneyIn, kept);
}

/// One category with its spending.
final class SummaryCategory {
  const SummaryCategory({required this.name, required this.spent});

  final String name;
  final Money spent;
}

/// X71: the saved summary of one close.
final class MonthSummary {
  const MonthSummary({
    required this.month,
    required this.currency,
    required this.moneyIn,
    required this.spent,
    required this.kept,
    required this.keptPercent,
    required this.previousKeptPercent,
    required this.trend,
    required this.netWorth,
    required this.netWorthChange,
    required this.limit,
    required this.largestCategory,
    required this.feesAndInterest,
  });

  /// The first day of the closed month.
  final LocalDate month;
  final Currency currency;

  /// Money in and spending of the month, or null when Missing.
  final Money? moneyIn;
  final Money? spent;

  /// Money in less spending, or null when either is Missing.
  final Money? kept;

  /// Kept as a share of money in, or null when Missing or money in is zero.
  final Percent? keptPercent;
  final Percent? previousKeptPercent;

  /// Six months up to the close month, oldest first.
  final List<KeptMonth> trend;

  final Money? netWorth;

  /// The net worth change in the month, or null when Missing.
  final Money? netWorthChange;
  final Money? limit;
  final SummaryCategory? largestCategory;

  /// Fees and interest paid in the month, or null when Missing.
  final Money? feesAndInterest;

  bool get isMissing => moneyIn == null || spent == null;
}

/// Builds the summary of [month].
///
/// Kept is [moneyIn] less [spent]; the percent is kept over money in. A zero
/// or missing money in leaves the percent Missing. The trend carries the six
/// months up to [month] and keeps a null month as Missing.
MonthSummary prepareMonthSummary({
  required LocalDate month,
  required Currency currency,
  required Money? moneyIn,
  required Money? spent,
  required Percent? previousKeptPercent,
  required List<KeptMonth> earlierMonths,
  required Money? netWorth,
  required Money? netWorthChange,
  required Money? limit,
  required SummaryCategory? largestCategory,
  required Money? feesAndInterest,
}) {
  final kept = moneyIn == null || spent == null ? null : moneyIn - spent;
  final keptPercent = kept == null || moneyIn == null || moneyIn.isZero
      ? null
      : Percent.fromFraction(
          (kept.toDecimal() / moneyIn.toDecimal())
              .toDecimal(scaleOnInfinitePrecision: 12),
        );
  final trend = <KeptMonth>[
    ...earlierMonths,
    KeptMonth(month: month, kept: kept, moneyIn: moneyIn),
  ];
  return MonthSummary(
    month: month,
    currency: currency,
    moneyIn: moneyIn,
    spent: spent,
    kept: kept,
    keptPercent: keptPercent,
    previousKeptPercent: previousKeptPercent,
    trend: trend,
    netWorth: netWorth,
    netWorthChange: netWorthChange,
    limit: limit,
    largestCategory: largestCategory,
    feesAndInterest: feesAndInterest,
  );
}

/// The largest category of [categories], or null when none is recorded.
SummaryCategory? largestCategoryOf(List<SummaryCategory> categories) {
  SummaryCategory? largest;
  for (final category in categories) {
    if (largest == null || category.spent.minor > largest.spent.minor) {
      largest = category;
    }
  }
  return largest;
}

/// Kept as a share of money in, or null (SPEC 4.5).
Percent? keptShare(Money? moneyIn, Money? kept) {
  if (moneyIn == null || kept == null || moneyIn.isZero) {
    return null;
  }
  return Percent.fromFraction(
    (kept.toDecimal() / moneyIn.toDecimal())
        .toDecimal(scaleOnInfinitePrecision: 12),
  );
}

/// Kept of one month, or null when either number is Missing.
Money? keptOf(Money? moneyIn, Money? spent) =>
    moneyIn == null || spent == null ? null : moneyIn - spent;

/// A percent from a decimal fraction, at no extra rounding.
Percent percentOf(Decimal fraction) => Percent.fromFraction(fraction);
