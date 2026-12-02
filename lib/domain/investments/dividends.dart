// X43f (SPEC 4.5; SCREENS X43f; flow F11): the dividend summary.
//
// Recorded cash dividends become one entry each, in the main currency at the
// dividend date. The calendar shows twelve received months and six expected
// months: SCREENS X43f states that an expected dividend repeats last year's
// date and amount, so it is an estimate and never a recorded payment. A
// missing rate makes the affected total Missing, never zero (SPEC 4.3).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../prices/exchange_rate.dart';
import 'position.dart';

/// SCREENS X43f: whether a calendar month is received or expected.
enum DividendMonthState { received, expected }

/// One month of the dividend calendar.
final class DividendMonth {
  const DividendMonth({
    required this.month,
    required this.state,
    this.amount,
  });

  /// The first day of the month.
  final LocalDate month;
  final DividendMonthState state;

  /// The total for the month, or null when no dividend falls in it.
  final Money? amount;
}

/// X43f: the months, the totals and the holdings of the dividend screen.
final class DividendsSummary {
  const DividendsSummary({
    required this.currency,
    required this.year,
    required this.months,
    required this.receivedThisYear,
    required this.last12Months,
    required this.expectedNext6Months,
    required this.bySecurity,
  });

  final Currency currency;
  final int year;

  /// Eighteen months: twelve received, then six expected.
  final List<DividendMonth> months;

  /// The dividends recorded in [year], or null when Missing.
  final Money? receivedThisYear;

  /// The dividends recorded in the last twelve months, or null.
  final Money? last12Months;

  /// The expected dividends of the next six months, or null.
  final Money? expectedNext6Months;

  /// The recorded dividends of [year] per security id.
  final Map<String, Money> bySecurity;

  bool get isMissing => receivedThisYear == null;

  /// The number of securities with a recorded dividend in [year].
  int get holdingCount => bySecurity.length;

  /// The months that carry an amount, received first.
  List<DividendMonth> get withAmounts => <DividendMonth>[
        for (final month in months)
          if (month.amount != null) month,
      ];
}

/// SPEC 4.5; SCREENS X43f: the dividend summary of [transactions].
///
/// An expected month repeats the dividend of the same month one year earlier.
/// A month with no earlier dividend carries no amount, which is different from
/// a recorded zero.
DividendsSummary dividendsSummary({
  required List<InvestmentTransaction> transactions,
  required Currency mainCurrency,
  required LocalDate today,
  required ExchangeRate? Function(
    String securityId,
    Currency currency,
    LocalDate date,
  ) rateOn,
}) {
  final entries = <({LocalDate date, Money amount, String securityId})>[];
  var missing = false;
  for (final transaction in transactions) {
    if (transaction.type != InvestmentTransactionType.dividend) {
      continue;
    }
    final amount = transaction.amount;
    if (amount == null) {
      continue;
    }
    final converted = transaction.currency == mainCurrency
        ? amount
        : rateOn(
            transaction.securityId,
            transaction.currency,
            transaction.date,
          )?.convert(amount, mainCurrency);
    if (converted == null) {
      missing = true;
      continue;
    }
    entries.add(
      (
        date: transaction.date,
        amount: converted,
        securityId: transaction.securityId
      ),
    );
  }

  final firstMonth = _addMonths(LocalDate(today.year, today.month, 1), -11);
  final months = <DividendMonth>[];
  for (var index = 0; index < 18; index++) {
    final month = _addMonths(firstMonth, index);
    final expected = index >= 12;
    final sourceMonth = expected ? _addMonths(month, -12) : month;
    var total = 0;
    var found = false;
    for (final entry in entries) {
      if (entry.date.year == sourceMonth.year &&
          entry.date.month == sourceMonth.month) {
        total += entry.amount.minor;
        found = true;
      }
    }
    months.add(
      DividendMonth(
        month: month,
        state: expected
            ? DividendMonthState.expected
            : DividendMonthState.received,
        amount: found ? Money.fromMinor(total, mainCurrency) : null,
      ),
    );
  }

  final yearStart = LocalDate(today.year, 1, 1);
  final yearEnd = LocalDate(today.year, 12, 31);
  final twelveMonthsAgo =
      _addMonths(LocalDate(today.year, today.month, 1), -12);

  var yearMinor = 0;
  var last12Minor = 0;
  var expectedMinor = 0;
  var yearFound = false;
  var last12Found = false;
  var expectedFound = false;
  final bySecurity = <String, int>{};
  for (final entry in entries) {
    if (entry.date.compareTo(yearStart) >= 0 &&
        entry.date.compareTo(yearEnd) <= 0) {
      yearMinor += entry.amount.minor;
      yearFound = true;
      bySecurity[entry.securityId] =
          (bySecurity[entry.securityId] ?? 0) + entry.amount.minor;
    }
    if (entry.date.compareTo(twelveMonthsAgo) >= 0 &&
        entry.date.compareTo(today) <= 0) {
      last12Minor += entry.amount.minor;
      last12Found = true;
    }
  }
  for (final month in months) {
    if (month.state == DividendMonthState.expected && month.amount != null) {
      expectedMinor += month.amount!.minor;
      expectedFound = true;
    }
  }

  if (missing) {
    return DividendsSummary(
      currency: mainCurrency,
      year: today.year,
      months: months,
      receivedThisYear: null,
      last12Months: null,
      expectedNext6Months: null,
      bySecurity: const <String, Money>{},
    );
  }

  return DividendsSummary(
    currency: mainCurrency,
    year: today.year,
    months: months,
    receivedThisYear:
        yearFound ? Money.fromMinor(yearMinor, mainCurrency) : null,
    last12Months:
        last12Found ? Money.fromMinor(last12Minor, mainCurrency) : null,
    expectedNext6Months:
        expectedFound ? Money.fromMinor(expectedMinor, mainCurrency) : null,
    bySecurity: <String, Money>{
      for (final entry in bySecurity.entries)
        entry.key: Money.fromMinor(entry.value, mainCurrency),
    },
  );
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

/// The yield on cost of one holding: dividends ÷ invested (SPEC 4.5).
Decimal? yieldOnCost(Money? dividends, Money? invested) {
  if (dividends == null || invested == null || invested.isZero) {
    return null;
  }
  return (dividends.toDecimal() / invested.toDecimal())
      .toDecimal(scaleOnInfinitePrecision: 12);
}
