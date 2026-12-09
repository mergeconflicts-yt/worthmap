// P21 (SPEC 6.6; flows C01; DECISIONS CLOSED-G01): the account setup feature
// contract.
//
// The feature talks to one port. The app composition (T07/T09) supplies the
// implementation over the account repository; tests supply one over an
// in-memory vault. No widget reads the database (AGENTS 6.2).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/values/value_projection.dart';

/// SPEC 6.6: the seven groups of the Add, choose type screen.
enum AccountGroup {
  cash,
  investments,
  retirement,
  deposits,
  things,
  owe,
  other
}

/// SPEC 6.6 and SPEC 9.2: one account type.
///
/// The authored `accounts.type` values are the database contract. A card, a
/// loan and money borrowed are liabilities; the screen shows their owed
/// amount as a positive value.
enum AccountKind {
  bank('bank'),
  cash('cash'),
  card('card'),
  brokerage('brokerage'),
  pension('pension'),
  deposit('deposit'),
  property('property'),
  vehicle('vehicle'),
  preciousMetal('preciousMetal'),
  loan('loan'),
  moneyLent('moneyLent'),
  moneyBorrowed('moneyBorrowed'),
  other('other');

  const AccountKind(this.databaseType);

  /// The authored `accounts.type` value.
  final String databaseType;

  /// Maps a stored type. An unknown stored type is Other, never a guess.
  static AccountKind fromDatabase(String type) {
    for (final kind in AccountKind.values) {
      if (kind.databaseType == type) {
        return kind;
      }
    }
    return AccountKind.other;
  }

  /// SPEC 6.6: a card, a loan and money borrowed are liabilities.
  bool get isLiability => switch (this) {
        AccountKind.card ||
        AccountKind.loan ||
        AccountKind.moneyBorrowed =>
          true,
        _ => false,
      };

  /// SPEC 6.6: the Add, choose type group.
  AccountGroup get group => switch (this) {
        AccountKind.bank || AccountKind.cash => AccountGroup.cash,
        AccountKind.brokerage ||
        AccountKind.preciousMetal =>
          AccountGroup.investments,
        AccountKind.pension => AccountGroup.retirement,
        AccountKind.deposit => AccountGroup.deposits,
        AccountKind.property || AccountKind.vehicle => AccountGroup.things,
        AccountKind.card ||
        AccountKind.loan ||
        AccountKind.moneyBorrowed =>
          AccountGroup.owe,
        AccountKind.moneyLent || AccountKind.other => AccountGroup.other,
      };

  /// SPEC 6.6: the balance counts as cash you can use by default.
  bool get isCashByDefault =>
      this == AccountKind.bank || this == AccountKind.cash;
}

/// SPEC 6.6, flow C01: one validated account and its inclusive opening
/// balance. The amount is in minor units of [currencyCode].
final class AccountSetup {
  const AccountSetup({
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.openingBalanceMinor,
    required this.openingDate,
    required this.countsAsCash,
    required this.includeInNetWorth,
  });

  final String name;
  final AccountKind kind;
  final String currencyCode;

  /// The entered balance. A zero is real (G01-E). A card balance is the owed
  /// amount, always zero or more.
  final int openingBalanceMinor;

  /// The inclusive anchor date (G01-A).
  final LocalDate openingDate;
  final bool countsAsCash;
  final bool includeInNetWorth;
}

/// One account row for the picker and the form result.
final class AccountSummary {
  const AccountSummary({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.balanceMinor,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final String currencyCode;

  /// The signed balance at the cut-off; null is Missing (never zero, G01-E).
  final int? balanceMinor;

  bool get isLiability => kind.isLiability;

  Money? get balance {
    final minor = balanceMinor;
    if (minor == null) {
      return null;
    }
    return Money.fromMinor(minor, Currency.of(currencyCode));
  }

  bool get owes => isLiability && (balanceMinor ?? 0) < 0;
}

/// SPEC 6.6, X42b: one term deposit and its interest rule.
///
/// The amount is the principal in minor units. The rate is a fraction (0.041
/// is 4.1%). The rule restarts from any later real value (P4-01).
final class DepositSetup {
  const DepositSetup({
    required this.name,
    required this.currencyCode,
    required this.amountMinor,
    required this.annualRate,
    required this.compounding,
    required this.start,
    required this.maturity,
    this.renewsAutomatically = false,
    this.countsAsCash = false,
    this.includeInNetWorth = true,
  });

  final String name;
  final String currencyCode;
  final int amountMinor;
  final Decimal annualRate;
  final Compounding compounding;
  final LocalDate start;
  final LocalDate maturity;
  final bool renewsAutomatically;

  /// SPEC 6.6: a term deposit is locked until maturity, so the default is off.
  final bool countsAsCash;
  final bool includeInNetWorth;
}

/// SPEC 6.6, X42b: the deposit save port.
///
/// One call writes the account, its inclusive anchor and its interest rule in
/// one commit. It changes no payment.
abstract interface class DepositGateway {
  Future<AccountSummary> createDeposit(DepositSetup setup);
}

/// SPEC 6.6, X42b: one pension and its contribution rule.
///
/// The value today is the last statement value and its date. The optional
/// parts add a monthly contribution at the statement day, clamped to the
/// month end (Appendix A: 31 July to 13 October). A rule needs a rate; without
/// one the account keeps its statement value.
final class PensionSetup {
  const PensionSetup({
    required this.name,
    required this.currencyCode,
    required this.valueMinor,
    required this.statementDate,
    this.contributionMinor,
    this.employerContributionMinor,
    this.annualRate,
    this.includeInNetWorth = true,
  });

  final String name;
  final String currencyCode;

  /// The statement value on [statementDate].
  final int valueMinor;
  final LocalDate statementDate;

  /// The monthly contribution and the employer part, in minor units.
  final int? contributionMinor;
  final int? employerContributionMinor;

  /// The growth rate as a fraction (0.05 is 5%). Null with no contributions
  /// means no rule.
  final Decimal? annualRate;

  final bool includeInNetWorth;

  /// A rule exists only when a contribution and a rate are both present.
  bool get hasRule =>
      annualRate != null &&
      ((contributionMinor ?? 0) > 0 || (employerContributionMinor ?? 0) > 0);
}

/// SPEC 6.6: the pension save port.
///
/// One call writes the account, its statement anchor and its contribution rule
/// in one commit.
abstract interface class PensionGateway {
  Future<AccountSummary> createPension(PensionSetup setup);
}

/// SPEC 9.2: how a loan rate moves.
enum LoanRateType {
  fixed('fixed'),
  floating('floating');

  const LoanRateType(this.databaseValue);

  final String databaseValue;

  /// Maps a stored type. An unknown value reads as fixed, never a guess.
  static LoanRateType fromDatabase(String value) =>
      value == floating.databaseValue ? floating : fixed;
}

/// SPEC 6.6, X42b: one loan and its repayment facts.
///
/// The amount left is owed, always zero or more. The original amount is the
/// amount borrowed; a new loan defaults it to the amount left.
final class LoanSetup {
  const LoanSetup({
    required this.name,
    required this.currencyCode,
    required this.amountLeftMinor,
    required this.emiMinor,
    required this.annualRate,
    required this.rateType,
    required this.emiDay,
    this.originalMinor,
    this.lender,
    this.endDate,
    this.payingAccountId,
    this.includeInNetWorth = true,
  });

  final String name;
  final String currencyCode;
  final int amountLeftMinor;
  final int emiMinor;

  /// The rate as a fraction (0.07 is 7%).
  final Decimal annualRate;
  final LoanRateType rateType;
  final int emiDay;

  /// The amount borrowed. Null uses [amountLeftMinor].
  final int? originalMinor;
  final String? lender;
  final LocalDate? endDate;
  final String? payingAccountId;
  final bool includeInNetWorth;

  int get originalAmountMinor => originalMinor ?? amountLeftMinor;
}

/// SPEC 6.6: the loan save port.
abstract interface class LoanGateway {
  Future<AccountSummary> createLoan(LoanSetup setup);
}

/// SPEC 6.6, X42b: one credit card and its statement facts.
///
/// The statement and due days are 1 to 31; the stored row requires both. The
/// balance is the owed amount, always zero or more.
final class CardSetup {
  const CardSetup({
    required this.name,
    required this.currencyCode,
    required this.balanceMinor,
    required this.creditLimitMinor,
    required this.statementDay,
    required this.dueDay,
    this.payingAccountId,
    this.annualFeeMinor,
    this.annualFeeDate,
    this.includeInNetWorth = true,
  });

  final String name;
  final String currencyCode;
  final int balanceMinor;
  final int creditLimitMinor;
  final int statementDay;
  final int dueDay;
  final String? payingAccountId;
  final int? annualFeeMinor;
  final LocalDate? annualFeeDate;
  final bool includeInNetWorth;
}

/// SPEC 6.6: the card save port.
abstract interface class CardGateway {
  Future<AccountSummary> createCard(CardSetup setup);
}

/// SPEC 6.6, X42b: one vehicle and its depreciation rule.
///
/// The value is the last valuation and its date is the save date. A rate
/// above zero makes a straight-line rule from that value (SPEC 9.2). An empty
/// rate, or a zero, writes no rule: a rule that changes nothing adds no
/// information, so the value stays real.
final class VehicleSetup {
  const VehicleSetup({
    required this.name,
    required this.currencyCode,
    required this.valueMinor,
    this.annualDepreciationRate,
    this.includeInNetWorth = true,
  });

  final String name;
  final String currencyCode;

  /// The value at the valuation date.
  final int valueMinor;

  /// The loss as a fraction of the value each year (0.10 is 10%).
  final Decimal? annualDepreciationRate;

  final bool includeInNetWorth;

  /// A rule exists only when the rate is above zero.
  bool get hasRule {
    final rate = annualDepreciationRate;
    return rate != null && rate > Decimal.zero;
  }
}

/// SPEC 6.6: the vehicle save port.
abstract interface class VehicleGateway {
  Future<AccountSummary> createVehicle(VehicleSetup setup);
}

/// SPEC 9.2 `weightPrice`: the unit the price is stated in.
enum WeightUnit {
  gram('g'),
  ounce('oz');

  const WeightUnit(this.jsonValue);

  /// The stored value in the valuation rule.
  final String jsonValue;
}

/// SPEC 6.6, X42b: gold or silver, its weight and its value method.
///
/// Weight x purity x the price per unit gives the value (SPEC 9.2). The
/// price is optional: without one the value is Missing, never zero.
final class PreciousMetalSetup {
  const PreciousMetalSetup({
    required this.name,
    required this.currencyCode,
    required this.weight,
    required this.unit,
    required this.purity,
    this.pricePerUnitMinor,
    this.includeInNetWorth = true,
  });

  final String name;
  final String currencyCode;

  /// The entered weight, above zero.
  final Decimal weight;
  final WeightUnit unit;

  /// The fraction of pure metal in the item (0.999 is 99.9%).
  final Decimal purity;

  /// The price of one [unit] in minor units of [currencyCode]. Null when no
  /// price is recorded, so the value stays Missing.
  final int? pricePerUnitMinor;

  final bool includeInNetWorth;
}

/// SPEC 6.6: the gold and silver save port.
abstract interface class PreciousMetalGateway {
  Future<AccountSummary> createPreciousMetal(PreciousMetalSetup setup);
}

/// The placeholder gold and silver gateway before the composition mounts the
/// vault.
final class UnavailablePreciousMetalGateway implements PreciousMetalGateway {
  const UnavailablePreciousMetalGateway();

  @override
  Future<AccountSummary> createPreciousMetal(PreciousMetalSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}

/// The account data port. One call is one commit boundary group.
abstract interface class AccountsGateway {
  /// Accounts by name. A closed or unreadable store returns an
  /// [AccountsError].
  Future<List<AccountSummary>> listAccounts();

  /// `CreateAccount` + `SetOpeningBalance` for one setup. The written records
  /// are the account, the inclusive anchor, the selected anchor pointer and
  /// the ChangeLog entries.
  Future<AccountSummary> createAccount(AccountSetup setup);
}

/// Typed, safe failure codes (no amount, name or id in the text).
enum AccountsErrorCode {
  /// The app composition has not mounted a gateway (vault closed or unwired).
  notWired,
  invalidSetup,
  saveFailed,
  loadFailed,
}

class AccountsError implements Exception {
  const AccountsError(this.code);

  final AccountsErrorCode code;

  @override
  String toString() => 'AccountsError(${code.name})';
}

/// The placeholder loan gateway before the app composition mounts the vault.
final class UnavailableLoanGateway implements LoanGateway {
  const UnavailableLoanGateway();

  @override
  Future<AccountSummary> createLoan(LoanSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}

/// The placeholder card gateway before the app composition mounts the vault.
final class UnavailableCardGateway implements CardGateway {
  const UnavailableCardGateway();

  @override
  Future<AccountSummary> createCard(CardSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}

/// The placeholder pension gateway before the app composition mounts the
/// vault.
final class UnavailablePensionGateway implements PensionGateway {
  const UnavailablePensionGateway();

  @override
  Future<AccountSummary> createPension(PensionSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}

/// The placeholder vehicle gateway before the app composition mounts the
/// vault.
final class UnavailableVehicleGateway implements VehicleGateway {
  const UnavailableVehicleGateway();

  @override
  Future<AccountSummary> createVehicle(VehicleSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}

/// The placeholder deposit gateway before the app composition mounts the
/// vault.
final class UnavailableDepositGateway implements DepositGateway {
  const UnavailableDepositGateway();

  @override
  Future<AccountSummary> createDeposit(DepositSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}

/// The placeholder gateway before the app composition mounts the vault.
final class UnavailableAccountsGateway implements AccountsGateway {
  const UnavailableAccountsGateway();

  @override
  Future<List<AccountSummary>> listAccounts() async =>
      throw const AccountsError(AccountsErrorCode.notWired);

  @override
  Future<AccountSummary> createAccount(AccountSetup setup) async =>
      throw const AccountsError(AccountsErrorCode.notWired);
}
