// SPEC 6.9; SCREENS X71; DECISIONS `CLOSE-SUMMARY-READ`: the close summary
// read.
//
// The ports evaluate at "today". This read names the close month's last day
// for every request, so the spending, money in and net worth are the values
// of the completed month, not of today. The six-month trend uses the same
// rule for each month.
library;

import '../core/dates.dart';
import '../core/money.dart';
import '../features/plan/close_summary.dart';
import '../features/spending/spending_models.dart';
import '../features/wealth/wealth_models.dart';

/// The close summary read, or null when it is not available.
abstract interface class CloseSummaryGateway {
  Future<MonthSummary?> load();
}

/// The release default until the composition supplies the read.
final class UnavailableCloseSummaryGateway implements CloseSummaryGateway {
  const UnavailableCloseSummaryGateway();

  @override
  Future<MonthSummary?> load() async => null;
}

/// Fills the summary from the Spending and Wealth ports at [month]'s end.
final class SqlCloseSummaryGateway implements CloseSummaryGateway {
  SqlCloseSummaryGateway({
    required SpendingGateway spending,
    required WealthGateway wealth,
    required LocalDate Function() today,
    required LocalDate Function(LocalDate today) closeMonth,
    this.currencyCode = 'USD',
  })  : _spending = spending,
        _wealth = wealth,
        _today = today,
        _closeMonth = closeMonth;

  final SpendingGateway _spending;
  final WealthGateway _wealth;
  final LocalDate Function() _today;
  final LocalDate Function(LocalDate today) _closeMonth;
  final String currencyCode;

  Currency get _currency => Currency.of(currencyCode);

  @override
  Future<MonthSummary?> load() async {
    final month = _closeMonth(_today());
    try {
      final end = _lastDay(month);
      final spending = await _spending.loadSpending(
        SpendingPeriod.month,
        asOf: end,
      );
      final moneyIn = await _spending.loadMoneyIn(
        SpendingPeriod.month,
        asOf: end,
      );
      final wealth = await _wealth.load(WealthPeriod.oneMonth, asOf: end);

      final trend = <KeptMonth>[];
      Money? previousMoneyIn;
      Money? previousKept;
      for (var back = 5; back >= 1; back--) {
        final earlier = _addMonths(month, -back);
        final earlierEnd = _lastDay(earlier);
        final earlierSpending = await _spending.loadSpending(
          SpendingPeriod.month,
          asOf: earlierEnd,
        );
        final earlierMoneyIn = await _spending.loadMoneyIn(
          SpendingPeriod.month,
          asOf: earlierEnd,
        );
        final earlierMoney = _moneyOrNull(earlierMoneyIn.amountMinor);
        final earlierKept = keptOf(
          earlierMoney,
          _moneyOrNull(earlierSpending.moneyOutMinor),
        );
        trend.add(
          KeptMonth(
            month: earlier,
            kept: earlierKept,
            moneyIn: earlierMoney,
          ),
        );
        if (back == 1) {
          previousMoneyIn = earlierMoney;
          previousKept = earlierKept;
        }
      }

      final categories = <SummaryCategory>[
        for (final category in spending.categories)
          if (category.amountMinor > 0 && category.name.isNotEmpty)
            SummaryCategory(
              name: category.name,
              spent: Money.fromMinor(category.amountMinor, _currency),
            ),
      ];

      return prepareMonthSummary(
        month: month,
        currency: _currency,
        moneyIn: _moneyOrNull(moneyIn.amountMinor),
        spent: _moneyOrNull(spending.moneyOutMinor),
        previousKeptPercent: keptShare(previousMoneyIn, previousKept),
        earlierMonths: trend,
        netWorth: _moneyOrNull(wealth.netWorthMinor),
        netWorthChange: _moneyOrNull(wealth.changeMinor),
        limit: _moneyOrNull(spending.limitMinor),
        largestCategory: largestCategoryOf(categories),
        feesAndInterest: null,
      );
    } on Object {
      return null;
    }
  }

  Money? _moneyOrNull(int? minor) =>
      minor == null ? null : Money.fromMinor(minor, _currency);

  static LocalDate _lastDay(LocalDate month) => LocalDate(
        month.year,
        month.month,
        LocalDate.daysInMonth(month.year, month.month),
      );

  static LocalDate _addMonths(LocalDate date, int months) {
    final total = date.year * 12 + (date.month - 1) + months;
    final year = total ~/ 12;
    final month = total % 12 + 1;
    return LocalDate(year, month, 1);
  }
}
