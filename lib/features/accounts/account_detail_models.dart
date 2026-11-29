// X41 (SPEC 6.6; SCREENS X41; flow F10): the account detail contract.
//
// The read model holds one account, its selected value, the recorded balance
// points of the last 30 days, the two switches and the newest postings. The
// screen talks to one port; the app composition supplies the SQL adapter.
library;

import '../../core/dates.dart';
import 'account_models.dart';

/// One recorded balance point (X41 "Last 30 days").
final class AccountBalancePoint {
  const AccountBalancePoint({required this.date, required this.amountMinor});

  final LocalDate date;
  final int amountMinor;
}

/// One posting of the account (X41 "Recent").
final class AccountRecentPayment {
  const AccountRecentPayment({
    required this.id,
    required this.date,
    required this.amountMinor,
    required this.currencyCode,
    required this.kind,
    this.merchantName,
    this.categoryName,
  });

  final String id;
  final LocalDate date;
  final int amountMinor;
  final String currencyCode;

  /// The stored `transactions.kind` (expense, income, transfer).
  final String kind;
  final String? merchantName;
  final String? categoryName;
}

/// X41: one account and its value at the read date.
final class AccountDetailView {
  const AccountDetailView({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.revision,
    required this.countsAsCash,
    required this.includeInNetWorth,
    required this.series,
    required this.recent,
    this.institution,
    this.valueMinor,
    this.valueDate,
    this.estimated = false,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final String currencyCode;
  final int revision;
  final bool countsAsCash;
  final bool includeInNetWorth;
  final List<AccountBalancePoint> series;
  final List<AccountRecentPayment> recent;
  final String? institution;

  /// The selected value. Null is Missing, never zero (G01-E).
  final int? valueMinor;
  final LocalDate? valueDate;

  /// True when a rule projected the value since [valueDate].
  final bool estimated;
}

/// X41c: one retirement account and its contribution estimate.
final class RetirementDetailView {
  const RetirementDetailView({
    required this.id,
    required this.name,
    required this.currencyCode,
    required this.includeInNetWorth,
    required this.statementValueMinor,
    required this.statementDate,
    this.institution,
    this.valueMinor,
    this.contributedMinor,
    this.grownMinor,
    this.monthlyContributionMinor,
    this.annualRateText,
  });

  final String id;
  final String name;
  final String currencyCode;
  final bool includeInNetWorth;
  final String? institution;

  /// The last real value and its statement date.
  final int statementValueMinor;
  final LocalDate statementDate;

  /// The value today. It equals [statementValueMinor] when no rule exists.
  final int? valueMinor;

  /// The contributed and grown parts of the change, when a rule exists.
  final int? contributedMinor;
  final int? grownMinor;
  final int? monthlyContributionMinor;

  /// The annual rate as a fraction (0.05 is 5%).
  final String? annualRateText;

  /// True when a rule projects the value.
  bool get hasEstimate => contributedMinor != null;
}

/// X41f: one term deposit and its interest rule.
final class DepositDetailView {
  const DepositDetailView({
    required this.id,
    required this.name,
    required this.currencyCode,
    required this.includeInNetWorth,
    required this.principalMinor,
    required this.valueMinor,
    this.institution,
    this.start,
    this.maturity,
    this.valueDate,
    this.interestMinor,
    this.maturityValueMinor,
    this.annualRateText,
    this.compounding,
    this.daysPassed = 0,
    this.termDays = 0,
  });

  final String id;
  final String name;
  final String currencyCode;
  final bool includeInNetWorth;
  final String? institution;

  /// The amount put in at the term start.
  final int principalMinor;

  /// The value today.
  final int valueMinor;
  final LocalDate? start;
  final LocalDate? maturity;

  /// The date of the last real value (the anchor the estimate starts from).
  final LocalDate? valueDate;
  final int? interestMinor;
  final int? maturityValueMinor;

  /// The annual rate as a fraction (0.041 is 4.1%).
  final String? annualRateText;
  final String? compounding;
  final int daysPassed;
  final int termDays;

  bool get hasRule => start != null && maturity != null;
}

/// X41e: one vehicle and its depreciation estimate.
final class VehicleDetailView {
  const VehicleDetailView({
    required this.id,
    required this.name,
    required this.currencyCode,
    required this.includeInNetWorth,
    required this.anchorValueMinor,
    required this.anchorDate,
    required this.valueMinor,
    this.annualRateText,
  });

  final String id;
  final String name;
  final String currencyCode;
  final bool includeInNetWorth;

  /// The last real valuation (the solid point) and its date.
  final int anchorValueMinor;
  final LocalDate anchorDate;

  /// The value today. It equals [anchorValueMinor] when no rule exists.
  final int valueMinor;

  /// The depreciation as a fraction (0.10 is 10%).
  final String? annualRateText;

  /// True when a rule projects the value.
  bool get hasEstimate => annualRateText != null;
}

/// The X41 data port. One call is one commit boundary group.
abstract interface class AccountDetailGateway {
  /// One account, or null when it is absent.
  Future<AccountDetailView?> load(String accountId);

  /// X41c: one retirement account with its estimate, or null when absent.
  Future<RetirementDetailView?> loadRetirement(String accountId);

  /// X41f: one term deposit with its estimate, or null when absent.
  Future<DepositDetailView?> loadDeposit(String accountId);

  /// X41e: one vehicle with its estimate, or null when absent.
  Future<VehicleDetailView?> loadVehicle(String accountId);

  /// X41b: records a real value and its date. The estimate restarts here.
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  });

  /// F10 step 5: changes aggregates only.
  Future<void> setCountsAsCash(String accountId, bool value);

  /// F10 step 5: changes aggregates only.
  Future<void> setIncludeInNetWorth(String accountId, bool value);
}

/// The placeholder gateway before the app composition mounts the vault.
final class UnavailableAccountDetailGateway implements AccountDetailGateway {
  const UnavailableAccountDetailGateway();

  @override
  Future<AccountDetailView?> load(String accountId) async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  }) async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}
