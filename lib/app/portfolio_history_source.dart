// SPEC 4.5, 6.7; SCREENS X43, X43g; DECISIONS `X43-PERIOD-HISTORY`: one read
// of the recorded value history.
//
// The dates are the last five years of month ends, today, and every external
// flow date, so a flow always has a valuation at its boundary and the return
// engine can split the period there (SPEC 13.12). Nothing is invented: a date
// with no quote, rate or cash value stays Missing.
library;

import '../core/dates.dart';
import '../core/money.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/portfolio.dart';
import '../domain/investments/value_history.dart';
import '../domain/returns/returns.dart';
import 'portfolio_gateway.dart';
import 'portfolio_history.dart';

/// The prepared history and the flows over the same span.
final class PortfolioHistoryRead {
  const PortfolioHistoryRead({required this.points, required this.flows});

  /// Month ends and today, oldest first.
  final List<PortfolioHistoryPoint> points;

  /// External money in and out of the investment accounts, oldest first.
  final List<ReturnFlow> flows;
}

/// Reads the recorded value history of the investment accounts.
final class PortfolioHistorySource {
  PortfolioHistorySource({
    required this.portfolio,
    required this.accounts,
    required this.mainCurrency,
  });

  final PortfolioRepository portfolio;
  final AccountRepository accounts;
  final Currency mainCurrency;

  /// The history for [today], with one point on every flow date.
  Future<PortfolioHistoryRead> load({required LocalDate today}) async {
    final accountIds = <String>{};
    for (final account in await accounts.list()) {
      if (portfolioInvestmentAccountTypes.contains(account.type)) {
        accountIds.add(account.id);
      }
    }
    final rows = await portfolio.holdings(
      mainCurrency: mainCurrency.code,
      asOf: today,
    );
    final monthEnds = portfolioHistoryDates(today);
    final flows = await portfolio.externalFlows(
      accountIds: accountIds,
      from: monthEnds.isEmpty ? today : monthEnds.first,
    );
    final dates = <LocalDate>{
      ...monthEnds,
      today,
      for (final flow in flows)
        if (flow.date.compareTo(today) <= 0) flow.date,
    }.toList()
      ..sort((a, b) => a.compareTo(b));

    final inputs = <PortfolioHistoryInput>[
      for (final row in rows)
        PortfolioHistoryInput(
          holding: row,
          quotes: await portfolio.quotesFor(securityId: row.security.id),
        ),
    ];
    final cashByDate = <LocalDate, Money?>{};
    for (final date in dates) {
      cashByDate[date] = await _cashAt(accountIds, date);
    }
    return PortfolioHistoryRead(
      points: preparePortfolioHistory(
        inputs: inputs,
        mainCurrency: mainCurrency,
        dates: dates,
        cashAt: (LocalDate date) => cashByDate[date],
      ),
      flows: flows,
    );
  }

  /// The cash of every investment account on [date], or null when one account
  /// has no balance for it.
  Future<Money?> _cashAt(Set<String> accountIds, LocalDate date) async {
    var total = Money.zero(mainCurrency);
    for (final id in accountIds) {
      final balance = await accounts.balanceAt(
        accountId: id,
        asOf: date.toString(),
      );
      if (balance is! KnownBalance) {
        return null;
      }
      total = total + balance.amount;
    }
    return total;
  }
}
