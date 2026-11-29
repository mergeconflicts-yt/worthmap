// X50b, X41d (SPEC 4.4, 4.8; flows F14, F10): the app composition for the
// cash flow forecast.
//
// It reads the cash accounts, their balances at the read date and the
// unsettled occurrences of the window. It writes nothing and logs nothing
// (AGENTS 2.6).
//
// Cash event kinds follow SPEC 4.8 (DECISIONS `X50B-CASH-KINDS`): expected
// income is money in; bills, subscriptions, premiums, EMIs, taxes, one-off
// payments and repeating investments are money out. An event applies to the
// account its rule names, so a card charge never reaches the paying account
// before the statement is paid.
library;

import '../core/dates.dart';
import '../core/money.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/occurrences.dart';
import '../domain/forecast/cash_forecast.dart';
import '../domain/periods/period_math.dart';
import '../features/plan/cash_flow_models.dart';

/// SPEC 4.8, F14-D: the fallback horizon when no income is known.
const int kCashFlowFallbackDays = 30;

/// How far ahead the read looks for the next income.
const int kCashFlowLookaheadDays = 60;

/// The money-out kinds of SPEC 4.8.
const Set<String> _kMoneyOutKinds = <String>{
  'bill',
  'subscription',
  'premium',
  'emi',
  'tax',
  'oneOff',
  'investment',
};

final class SqlCashFlowGateway implements CashFlowGateway {
  SqlCashFlowGateway({
    required this.accounts,
    required this.occurrences,
    required this.today,
  });

  final AccountRepository accounts;
  final OccurrenceRepository occurrences;
  final LocalDate Function() today;

  @override
  Future<CashFlowView?> load({String? accountId}) async {
    final all = await loadAll();
    if (all == null) {
      return null;
    }
    if (accountId == null) {
      return all.accounts.first;
    }
    for (final view in all.accounts) {
      if (view.accountId == accountId) {
        return view;
      }
    }
    return null;
  }

  @override
  Future<CashAccountsView?> loadAll() async {
    final date = today();
    final rows = await accounts.list();
    final cash = <AccountRow>[
      for (final row in rows)
        if (!row.isLiability && row.isLiquid) row,
    ];
    if (cash.isEmpty) {
      return null;
    }
    final lookahead = addDays(date, kCashFlowLookaheadDays);
    final window = await occurrences.upcomingBetween(from: date, to: lookahead);
    final nextIncome = _nextIncome(window, date);
    final horizon = nextIncome ?? addDays(date, kCashFlowFallbackDays);
    // SPEC 4.4: due before the next income, so the income day is not due.
    final dueEnd = nextIncome == null ? horizon : addDays(nextIncome, -1);

    final views = <CashFlowView>[];
    for (final account in cash) {
      views.add(
        await _view(
          account: account,
          window: window,
          date: date,
          nextIncome: nextIncome,
          horizon: horizon,
          dueEnd: dueEnd,
          cashIds: <String>{for (final row in cash) row.id},
        ),
      );
    }
    var others = 0;
    for (final row in window) {
      final eventDate = LocalDate.tryParse(row.date);
      if (eventDate == null || eventDate.compareTo(dueEnd) > 0) {
        continue;
      }
      if (row.accountId == null ||
          !cash.any((account) => account.id == row.accountId)) {
        others += 1;
      }
    }
    return CashAccountsView(
      currencyCode: cash.first.currency,
      today: date,
      horizonEnd: horizon,
      nextIncomeDate: nextIncome,
      accounts: List<CashFlowView>.unmodifiable(views),
      otherAccountEvents: others,
    );
  }

  Future<CashFlowView> _view({
    required AccountRow account,
    required List<UpcomingOccurrenceRow> window,
    required LocalDate date,
    required LocalDate? nextIncome,
    required LocalDate horizon,
    required LocalDate dueEnd,
    required Set<String> cashIds,
  }) async {
    final events = <CashEvent>[];
    final payments = <CashEvent>[];
    var others = 0;
    for (final row in window) {
      final eventDate = LocalDate.tryParse(row.date);
      if (eventDate == null) {
        continue;
      }
      if (row.accountId != account.id) {
        if (eventDate.compareTo(dueEnd) <= 0) {
          others += 1;
        }
        continue;
      }
      if (!_isCashKind(row.kind)) {
        continue;
      }
      final event = CashEvent(
        date: eventDate,
        name: row.name,
        amount: _signedAmount(row, account.currency),
        estimated:
            row.amountState == 'estimated' || row.amountState == 'missing',
        kind: row.kind,
      );
      events.add(event);
      if (_kMoneyOutKinds.contains(row.kind) &&
          eventDate.compareTo(dueEnd) <= 0) {
        payments.add(event);
      }
    }
    final detail = await accounts.findById(
      id: account.id,
      asOf: date.toString(),
    );
    final balance = detail?.balance;
    return CashFlowView(
      accountId: account.id,
      accountName: account.name,
      currencyCode: account.currency,
      today: date,
      horizonEnd: horizon,
      dueEnd: dueEnd,
      forecast: projectCashFlow(
        opening: balance is KnownBalance ? balance.amount : null,
        events: events,
        from: date,
        to: horizon,
        currency: Currency.of(account.currency),
      ),
      payments: List<CashEvent>.unmodifiable(payments),
      nextIncomeDate: nextIncome,
      otherAccountEvents: others,
    );
  }

  /// The first income occurrence on or after [date].
  LocalDate? _nextIncome(List<UpcomingOccurrenceRow> rows, LocalDate date) {
    LocalDate? next;
    for (final row in rows) {
      if (row.kind != 'income') {
        continue;
      }
      final eventDate = LocalDate.tryParse(row.date);
      if (eventDate == null || eventDate.compareTo(date) < 0) {
        continue;
      }
      if (next == null || eventDate.compareTo(next) < 0) {
        next = eventDate;
      }
    }
    return next;
  }

  bool _isCashKind(String kind) =>
      kind == 'income' || _kMoneyOutKinds.contains(kind);

  /// The signed amount in the account currency, or null when it cannot be
  /// applied (a Missing amount, another currency or a kind with no cash flow).
  Money? _signedAmount(UpcomingOccurrenceRow row, String currency) {
    final amount = row.amountMinor;
    if (amount == null || row.currency != currency) {
      return null;
    }
    final signed = row.kind == 'income' ? amount : -amount;
    return Money.fromMinor(signed, Currency.of(currency));
  }
}
