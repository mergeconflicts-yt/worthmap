// X50b (SCREENS; SPEC 4.8; flow F14): the cash flow contract.
//
// The read is one paying account, its balance today and its unsettled cash
// events until the next income (or 30 days). It writes nothing. A missing
// value stays Missing; the feature formats no money.
library;

import '../../core/dates.dart';
import '../../domain/forecast/cash_forecast.dart';

/// One loaded X50b screen.
final class CashFlowView {
  const CashFlowView({
    required this.accountId,
    required this.accountName,
    required this.currencyCode,
    required this.today,
    required this.horizonEnd,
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

  /// The day-by-day balances of this account (SPEC 4.8).
  final CashFlowForecast forecast;

  /// The money-out events before the horizon, oldest first (X50b list).
  final List<CashEvent> payments;

  /// The next income date, or null when no income is known.
  final LocalDate? nextIncomeDate;

  /// Events in the window on other accounts: card charges and other cash.
  final int otherAccountEvents;

  /// A balance Missing anywhere leaves the whole forecast Missing.
  bool get isMissing => forecast.isMissing;
}

/// The X50b data port.
abstract interface class CashFlowGateway {
  /// One paying account, or null when the vault holds no cash account.
  /// [accountId] selects the account; null takes the first cash account.
  Future<CashFlowView?> load({String? accountId});
}

/// The app composition has not mounted a gateway.
final class UnavailableCashFlowGateway implements CashFlowGateway {
  const UnavailableCashFlowGateway();

  @override
  Future<CashFlowView?> load({String? accountId}) async =>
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
