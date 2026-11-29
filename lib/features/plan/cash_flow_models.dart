// X50b, X41d (SCREENS; SPEC 4.4, 4.8; flows F14, F10): the cash flow contract.
//
// The read is the cash accounts, their balances today and their unsettled cash
// events until the next income (or 30 days). It writes nothing. A missing
// value stays Missing; the feature formats no money.
library;

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/forecast/cash_forecast.dart';
import '../../domain/numbers/available_until.dart';

/// One loaded X50b screen: one paying account.
final class CashFlowView {
  const CashFlowView({
    required this.accountId,
    required this.accountName,
    required this.currencyCode,
    required this.today,
    required this.horizonEnd,
    required this.dueEnd,
    required this.forecast,
    required this.payments,
    this.nextIncomeDate,
    this.otherAccountEvents = 0,
  });

  final String accountId;
  final String accountName;
  final String currencyCode;
  final LocalDate today;

  /// The next income date, or 30 days from [today] when none is known
  /// (F14-D).
  final LocalDate horizonEnd;

  /// SPEC 4.4: the last day that is "due before the next income": the day
  /// before the income, or [horizonEnd] with no income.
  final LocalDate dueEnd;

  /// The day-by-day balances of this account (SPEC 4.8).
  final CashFlowForecast forecast;

  /// The money-out events due before the next income, oldest first.
  final List<CashEvent> payments;

  /// The next income date, or null when no income is known.
  final LocalDate? nextIncomeDate;

  /// Events in the window on other accounts: card charges and other cash.
  final int otherAccountEvents;

  /// A balance Missing anywhere leaves the whole forecast Missing.
  bool get isMissing => forecast.isMissing;
}

/// X41d: every cash account with its forecast (SPEC 4.4, 4.8).
final class CashAccountsView {
  const CashAccountsView({
    required this.currencyCode,
    required this.today,
    required this.horizonEnd,
    required this.accounts,
    this.nextIncomeDate,
    this.otherAccountEvents = 0,
  });

  final String currencyCode;
  final LocalDate today;
  final LocalDate horizonEnd;
  final LocalDate? nextIncomeDate;

  /// One view per cash account, by name. Never empty.
  final List<CashFlowView> accounts;

  /// Events in the window on other accounts.
  final int otherAccountEvents;

  int get accountCount => accounts.length;

  /// SPEC 4.4: cash you can use. Null when any balance is Missing.
  Money? get cashTotal => cashYouCanUse(
        <Money?>[
          for (final account in accounts) account.forecast.opening,
        ],
        currency: Currency.of(currencyCode),
      );

  /// SPEC 4.4: due before the next income. Null when any amount is Missing.
  Money? get dueTotal {
    final currency = Currency.of(currencyCode);
    var total = Money.fromMinor(0, currency);
    for (final account in accounts) {
      for (final event in account.payments) {
        final amount = event.amount;
        if (amount == null || amount.currency != currency) {
          return null;
        }
        total = total + (-amount);
      }
    }
    return total;
  }

  /// SPEC 4.4: cash you can use less due before the next income.
  Money? get availableUntil => availableUntilOf(
        cashYouCanUse: cashTotal,
        dueBeforeIncome: dueTotal,
      );

  /// The lowest expected balance of any account, or null when it cannot be
  /// known (any account Missing).
  ({CashFlowView account, CashFlowPoint point})? get lowest {
    ({CashFlowView account, CashFlowPoint point})? lowest;
    for (final account in accounts) {
      final point = account.forecast.lowest;
      if (point == null) {
        return null;
      }
      if (lowest == null ||
          point.balance!.minor < lowest.point.balance!.minor) {
        lowest = (account: account, point: point);
      }
    }
    return lowest;
  }

  /// The income on the next income date. Null when it is Missing or absent.
  Money? get nextIncomeAmount {
    final date = nextIncomeDate;
    if (date == null) {
      return null;
    }
    final currency = Currency.of(currencyCode);
    var total = Money.fromMinor(0, currency);
    var found = false;
    for (final account in accounts) {
      for (final point in account.forecast.points) {
        if (point.date != date) {
          continue;
        }
        for (final event in point.events) {
          final amount = event.amount;
          if (amount == null || amount.currency != currency) {
            return null;
          }
          if (amount.minor > 0) {
            total = total + amount;
            found = true;
          }
        }
      }
    }
    return found ? total : null;
  }
}

/// SPEC 4.4: available until, with a distinct name from the domain function.
Money? availableUntilOf({
  required Money? cashYouCanUse,
  required Money? dueBeforeIncome,
}) =>
    availableUntil(
      cashYouCanUse: cashYouCanUse,
      dueBeforeIncome: dueBeforeIncome,
    );

/// The X50b, X41d data port.
abstract interface class CashFlowGateway {
  /// One paying account, or null when the vault holds no cash account.
  /// [accountId] selects the account; null takes the first cash account.
  Future<CashFlowView?> load({String? accountId});

  /// Every cash account, or null when the vault holds no cash account.
  Future<CashAccountsView?> loadAll();
}

/// The app composition has not mounted a gateway.
final class UnavailableCashFlowGateway implements CashFlowGateway {
  const UnavailableCashFlowGateway();

  @override
  Future<CashFlowView?> load({String? accountId}) async =>
      throw const CashFlowError(CashFlowErrorCode.notWired);

  @override
  Future<CashAccountsView?> loadAll() async =>
      throw const CashFlowError(CashFlowErrorCode.notWired);
}

/// Typed, safe failure codes (no amount or name in the text).
enum CashFlowErrorCode { notWired, loadFailed }

class CashFlowError implements Exception {
  const CashFlowError(this.code);

  final CashFlowErrorCode code;

  @override
  String toString() => 'CashFlowError(${code.name})';
}
