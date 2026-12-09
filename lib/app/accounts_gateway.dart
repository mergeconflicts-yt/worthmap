// P21 (SPEC 6.6; flow C01): the app composition for account setup.
//
// This is the only adapter between the account feature port and the data
// layer. The app mounts it when the vault is open; tests mount it over an
// in-memory vault. It holds no state and logs nothing (AGENTS 2.6).
//
// PF-01 / T07-CIPHER-BUILD still block the release path that would open a
// user vault, so `main` does not mount this adapter yet. The seam is ready
// and tested; `P21-UNWIRED-GATEWAY` records the gate.
library;

import 'dart:convert';
import 'dart:math';

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/ids.dart';
import '../core/money.dart';
import '../data/db/command_repository.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/write_plan.dart';
import '../domain/values/value_projection.dart';
import '../features/accounts/account_models.dart';

/// P14 + the single command writer behind the C01 port.
///
/// One [createAccount] call writes the account, the inclusive anchor, the
/// selected pointer and the ChangeLog entries in one command.
final class SqlAccountsGateway
    implements
        AccountsGateway,
        DepositGateway,
        PensionGateway,
        CardGateway,
        LoanGateway,
        VehicleGateway,
        PreciousMetalGateway {
  SqlAccountsGateway({
    required this.accounts,
    required this.commands,
    required this.today,
    required this.newId,
  });

  final AccountRepository accounts;
  final CommandRepository commands;

  /// The cut-off for a listed balance. The app passes the local today.
  final LocalDate Function() today;

  /// A UUID v7 source. The app boundary supplies the clock and randomness
  /// (AGENTS 6.3).
  final String Function() newId;

  @override
  Future<List<AccountSummary>> listAccounts() async {
    final rows = await accounts.list();
    final asOf = today().toString();
    return <AccountSummary>[
      for (final row in rows)
        AccountSummary(
          id: row.id,
          name: row.name,
          kind: _kind(row.type),
          currencyCode: row.currency,
          balanceMinor: await _balance(row.id, asOf),
        ),
    ];
  }

  @override
  Future<AccountSummary> createAccount(AccountSetup setup) async {
    final accountId = newId();
    final anchorId = newId();
    final operationId = newId();
    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: setup.kind.databaseType,
      currency: setup.currencyCode,
      isLiability: setup.kind.isLiability,
      isLiquid: setup.countsAsCash,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final signed = setup.kind.isLiability
        ? -setup.openingBalanceMinor
        : setup.openingBalanceMinor;
    final opening = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: anchorId,
      date: setup.openingDate.toString(),
      balanceMinor: signed,
      currency: setup.currencyCode,
    );
    final combined = WritePlan(
      changes: <ChangeLogEntry>[...create.changes, ...opening.changes],
      apply: () async {
        await create.apply();
        await opening.apply();
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.create',
      draftId: newId(),
      formType: 'account',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: setup.kind,
      currencyCode: setup.currencyCode,
      balanceMinor: signed,
    );
  }

  /// SPEC 6.6, X42b: the deposit, its anchor and its interest rule.
  ///
  /// The rule parameters are bounded JSON. The maturity must be after the
  /// start and the rate must not be negative; both are programmer errors.
  @override
  Future<AccountSummary> createDeposit(DepositSetup setup) async {
    if (setup.maturity.compareTo(setup.start) <= 0) {
      throw ArgumentError.value(
        setup.maturity,
        'maturity',
        'Must be after the start',
      );
    }
    if (setup.annualRate < Decimal.zero) {
      throw ArgumentError.value(setup.annualRate, 'annualRate', 'Negative');
    }
    final accountId = newId();
    final anchorId = newId();
    final ruleId = newId();
    final operationId = newId();
    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: AccountKind.deposit.databaseType,
      currency: setup.currencyCode,
      isLiquid: setup.countsAsCash,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final opening = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: anchorId,
      date: setup.start.toString(),
      balanceMinor: setup.amountMinor,
      currency: setup.currencyCode,
    );
    final rule = accounts.planSaveRule(
      id: ruleId,
      accountId: accountId,
      method: 'interest',
      parametersJson: jsonEncode(<String, Object?>{
        'v': 1,
        'annualRate': setup.annualRate.toString(),
        'compounding': setup.compounding.name,
        'start': setup.start.toString(),
        'maturity': setup.maturity.toString(),
        'renewsAutomatically': setup.renewsAutomatically,
      }),
    );
    final combined = WritePlan(
      changes: <ChangeLogEntry>[
        ...create.changes,
        ...opening.changes,
        ...rule.changes,
      ],
      apply: () async {
        await create.apply();
        await opening.apply();
        await rule.apply();
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.createDeposit',
      draftId: newId(),
      formType: 'deposit',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: AccountKind.deposit,
      currencyCode: setup.currencyCode,
      balanceMinor: setup.amountMinor,
    );
  }

  /// SPEC 6.6, X42b: the vehicle, its valuation anchor and its depreciation
  /// rule.
  ///
  /// A car never counts as cash you can use (SPEC 4.2). A rate above zero
  /// writes the `depreciation` rule; an empty rate or a zero writes none.
  @override
  Future<AccountSummary> createVehicle(VehicleSetup setup) async {
    if (setup.valueMinor < 0) {
      throw ArgumentError.value(setup.valueMinor, 'valueMinor', 'Negative');
    }
    final rate = setup.annualDepreciationRate;
    if (rate != null && rate < Decimal.zero) {
      throw ArgumentError.value(
        rate,
        'annualDepreciationRate',
        'Negative',
      );
    }
    final accountId = newId();
    final anchorId = newId();
    final operationId = newId();
    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: AccountKind.vehicle.databaseType,
      currency: setup.currencyCode,
      isLiquid: false,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final opening = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: anchorId,
      date: today().toString(),
      balanceMinor: setup.valueMinor,
      currency: setup.currencyCode,
    );
    final rule = setup.hasRule
        ? accounts.planSaveRule(
            id: newId(),
            accountId: accountId,
            method: 'depreciation',
            parametersJson: jsonEncode(<String, Object?>{
              'v': 1,
              'annualRate': rate!.toString(),
            }),
          )
        : null;
    final combined = WritePlan(
      changes: <ChangeLogEntry>[
        ...create.changes,
        ...opening.changes,
        if (rule != null) ...rule.changes,
      ],
      apply: () async {
        await create.apply();
        await opening.apply();
        if (rule != null) {
          await rule.apply();
        }
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.createVehicle',
      draftId: newId(),
      formType: 'vehicle',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: AccountKind.vehicle,
      currencyCode: setup.currencyCode,
      balanceMinor: setup.valueMinor,
    );
  }

  /// SPEC 6.6, 9.2, X42b: gold or silver, its valuation anchor and its
  /// weight-and-price rule.
  ///
  /// Value = weight x purity x the price per unit. A missing price writes no
  /// anchor, so the value is Missing, never zero. Gold and silver never count
  /// as cash you can use (SPEC 4.2).
  @override
  Future<AccountSummary> createPreciousMetal(PreciousMetalSetup setup) async {
    if (setup.weight <= Decimal.zero) {
      throw ArgumentError.value(setup.weight, 'weight', 'Must be positive');
    }
    if (setup.purity <= Decimal.zero || setup.purity > Decimal.one) {
      throw ArgumentError.value(
        setup.purity,
        'purity',
        'Must be above zero and at most one',
      );
    }
    final priceMinor = setup.pricePerUnitMinor;
    if (priceMinor != null && priceMinor <= 0) {
      throw ArgumentError.value(
        priceMinor,
        'pricePerUnitMinor',
        'Must be positive',
      );
    }

    final accountId = newId();
    final anchorId = newId();
    final operationId = newId();
    final todayDate = today();
    final currency = Currency.of(setup.currencyCode);
    final price =
        priceMinor == null ? null : Money.fromMinor(priceMinor, currency);
    final projected = projectWeightAndPrice(
      weight: setup.weight,
      purity: setup.purity,
      pricePerUnit: price,
      asOf: todayDate,
    );
    final amount = projected is EstimatedValue ? projected.amount : null;

    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: AccountKind.preciousMetal.databaseType,
      currency: setup.currencyCode,
      isLiquid: false,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final opening = amount == null
        ? null
        : accounts.planSetOpeningBalance(
            accountId: accountId,
            anchorId: anchorId,
            date: todayDate.toString(),
            balanceMinor: amount.minor,
            currency: setup.currencyCode,
          );
    final rule = accounts.planSaveRule(
      id: newId(),
      accountId: accountId,
      method: 'weightPrice',
      parametersJson: jsonEncode(<String, Object?>{
        'v': 1,
        'weight': setup.weight.toString(),
        'unit': setup.unit.jsonValue,
        'purity': setup.purity.toString(),
        if (priceMinor != null) 'pricePerUnitMinor': priceMinor,
        if (priceMinor != null) 'currency': setup.currencyCode,
      }),
    );
    final combined = WritePlan(
      changes: <ChangeLogEntry>[
        ...create.changes,
        if (opening != null) ...opening.changes,
        ...rule.changes,
      ],
      apply: () async {
        await create.apply();
        await opening?.apply();
        await rule.apply();
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.createPreciousMetal',
      draftId: newId(),
      formType: 'preciousMetal',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: AccountKind.preciousMetal,
      currencyCode: setup.currencyCode,
      balanceMinor: amount?.minor,
    );
  }

  /// SPEC 6.6, X42b: the pension, its statement anchor and its contribution
  /// rule. The contribution day is the statement day, clamped to the month end
  /// (Appendix A).
  @override
  Future<AccountSummary> createPension(PensionSetup setup) async {
    if (setup.valueMinor < 0) {
      throw ArgumentError.value(setup.valueMinor, 'valueMinor', 'Negative');
    }
    final rate = setup.annualRate;
    if (rate != null && rate < Decimal.zero) {
      throw ArgumentError.value(rate, 'annualRate', 'Negative');
    }
    final accountId = newId();
    final anchorId = newId();
    final operationId = newId();
    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: AccountKind.pension.databaseType,
      currency: setup.currencyCode,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final opening = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: anchorId,
      date: setup.statementDate.toString(),
      balanceMinor: setup.valueMinor,
      currency: setup.currencyCode,
    );
    final rule = setup.hasRule
        ? accounts.planSaveRule(
            id: newId(),
            accountId: accountId,
            method: 'contribution',
            parametersJson: jsonEncode(<String, Object?>{
              'v': 1,
              'monthlyContributionMinor': setup.contributionMinor ?? 0,
              'employerContributionMinor': setup.employerContributionMinor ?? 0,
              'annualRate': rate!.toString(),
              'contributionDay': setup.statementDate.day,
            }),
          )
        : null;
    final combined = WritePlan(
      changes: <ChangeLogEntry>[
        ...create.changes,
        ...opening.changes,
        if (rule != null) ...rule.changes,
      ],
      apply: () async {
        await create.apply();
        await opening.apply();
        if (rule != null) {
          await rule.apply();
        }
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.createPension',
      draftId: newId(),
      formType: 'pension',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: AccountKind.pension,
      currencyCode: setup.currencyCode,
      balanceMinor: setup.valueMinor,
    );
  }

  /// SPEC 6.6: one credit card with its limit and statement days.
  ///
  /// The balance is stored signed (a liability is negative). The minimum rule
  /// names the statement as its source (DECISIONS `P4-CARD-MINIMUM-RULE`).
  @override
  Future<AccountSummary> createCard(CardSetup setup) async {
    if (setup.balanceMinor < 0 || setup.creditLimitMinor < 0) {
      throw ArgumentError('A card amount is not negative');
    }
    final accountId = newId();
    final anchorId = newId();
    final operationId = newId();
    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: AccountKind.card.databaseType,
      currency: setup.currencyCode,
      isLiability: true,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final opening = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: anchorId,
      date: today().toString(),
      balanceMinor: -setup.balanceMinor,
      currency: setup.currencyCode,
    );
    final details = accounts.planSaveCardDetails(
      id: newId(),
      accountId: accountId,
      creditLimitMinor: setup.creditLimitMinor,
      statementDay: setup.statementDay,
      dueDay: setup.dueDay,
      minimumRuleJson: '{"v":1,"source":"statement"}',
      payingAccountId: setup.payingAccountId,
      annualFeeMinor: setup.annualFeeMinor,
      annualFeeDate: setup.annualFeeDate?.toString(),
    );
    final combined = WritePlan(
      changes: <ChangeLogEntry>[
        ...create.changes,
        ...opening.changes,
        ...details.changes,
      ],
      apply: () async {
        await create.apply();
        await opening.apply();
        await details.apply();
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.createCard',
      draftId: newId(),
      formType: 'card',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: AccountKind.card,
      currencyCode: setup.currencyCode,
      balanceMinor: -setup.balanceMinor,
    );
  }

  /// SPEC 6.6: one loan with its repayment facts.
  ///
  /// The amount left is stored signed (a liability is negative). The original
  /// amount defaults to the amount left for a new loan. The rate stays a
  /// decimal fraction in the stored row (SCHEMA-LOAN-RATE).
  @override
  Future<AccountSummary> createLoan(LoanSetup setup) async {
    if (setup.amountLeftMinor < 0 || setup.emiMinor < 0) {
      throw ArgumentError('A loan amount is not negative');
    }
    final accountId = newId();
    final anchorId = newId();
    final operationId = newId();
    final create = accounts.planCreateAccount(
      id: accountId,
      name: setup.name,
      type: AccountKind.loan.databaseType,
      currency: setup.currencyCode,
      institution: setup.lender,
      isLiability: true,
      includeInNetWorth: setup.includeInNetWorth,
    );
    final opening = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: anchorId,
      date: today().toString(),
      balanceMinor: -setup.amountLeftMinor,
      currency: setup.currencyCode,
    );
    final details = accounts.planSaveLoanDetails(
      id: newId(),
      accountId: accountId,
      originalMinor: setup.originalAmountMinor,
      rate: setup.annualRate,
      rateType: setup.rateType.databaseValue,
      emiMinor: setup.emiMinor,
      emiDay: setup.emiDay,
      endDate: setup.endDate?.toString(),
      payingAccountId: setup.payingAccountId,
    );
    final combined = WritePlan(
      changes: <ChangeLogEntry>[
        ...create.changes,
        ...opening.changes,
        ...details.changes,
      ],
      apply: () async {
        await create.apply();
        await opening.apply();
        await details.apply();
      },
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.createLoan',
      draftId: newId(),
      formType: 'loan',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: combined.changes,
      effects: combined.apply,
      resultJson: '{}',
    );
    return AccountSummary(
      id: accountId,
      name: setup.name,
      kind: AccountKind.loan,
      currencyCode: setup.currencyCode,
      balanceMinor: -setup.amountLeftMinor,
    );
  }

  Future<int?> _balance(String accountId, String asOf) async {
    final balance = await accounts.balanceAt(accountId: accountId, asOf: asOf);
    return switch (balance) {
      KnownBalance(:final amount) => amount.minor,
      MissingBalance() => null,
    };
  }

  static AccountKind _kind(String type) => AccountKind.fromDatabase(type);
}

/// A UUID v7 from the wall clock and secure randomness, for the app boundary.
String newAccountId() {
  final now = DateTime.now().toUtc();
  final random = Random.secure();
  return UuidV7.generate(
    unixMillis: now.millisecondsSinceEpoch,
    randomBytes: List<int>.generate(10, (_) => random.nextInt(256)),
  ).toString();
}

/// The production cut-off: the local calendar date.
LocalDate accountToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}
