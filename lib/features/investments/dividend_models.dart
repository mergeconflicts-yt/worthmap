// X43f (SPEC 4.5; SCREENS X43f; flow F11): the read model of the dividends
// screen.
//
// Recorded dividends stay received; the next six months repeat last year's
// dates and amounts as estimates. A total that is not known is null and shows
// Missing, never zero (SPEC 4.3).

import 'package:decimal/decimal.dart';

import '../../core/money.dart';
import '../../domain/investments/dividends.dart';

/// One holding and its recorded dividends in the year.
final class HoldingDividend {
  const HoldingDividend({
    required this.symbol,
    required this.name,
    required this.dividends,
    required this.invested,
    this.yieldOnCost,
  });

  final String symbol;
  final String name;
  final Money? dividends;
  final Money? invested;

  /// SPEC 4.5: dividends ÷ invested, or null when Missing.
  final Decimal? yieldOnCost;
}

/// X43f: the calendar, the totals and the holdings.
final class DividendsView {
  const DividendsView({
    required this.currency,
    required this.year,
    required this.months,
    required this.receivedThisYear,
    required this.last12Months,
    required this.expectedNext6Months,
    required this.holdings,
  });

  final Currency currency;
  final int year;

  /// Eighteen months: twelve received, then six expected.
  final List<DividendMonth> months;

  /// The recorded dividends of the year, or null when Missing.
  final Money? receivedThisYear;
  final Money? last12Months;

  /// The estimate of the next six months, or null when there is no basis.
  final Money? expectedNext6Months;

  /// The holdings with a recorded dividend, largest first.
  final List<HoldingDividend> holdings;

  bool get isMissing => receivedThisYear == null;
  int get holdingCount => holdings.length;

  /// True when at least one month is expected.
  bool get hasExpected => months.any(
        (month) => month.state == DividendMonthState.expected,
      );
}
