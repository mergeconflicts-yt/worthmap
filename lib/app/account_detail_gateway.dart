// X41 (SPEC 6.6; flow F10): the app composition for the account detail.
//
// This is the only adapter between the X41 port and the data layer. It holds
// no state and logs nothing (AGENTS 2.6).
library;

import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/db/command_repository.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/payments_read.dart';
import '../domain/periods/period_math.dart';
import '../domain/values/value_projection.dart';
import '../features/accounts/account_detail_models.dart';
import '../features/accounts/account_models.dart';

/// The window of the X41 "Last 30 days" card.
const int kAccountDetailWindowDays = 30;

final class SqlAccountDetailGateway implements AccountDetailGateway {
  SqlAccountDetailGateway({
    required this.accounts,
    required this.commands,
    required this.payments,
    required this.today,
    required this.newId,
  });

  final AccountRepository accounts;
  final CommandRepository commands;
  final PaymentReadRepository payments;
  final LocalDate Function() today;
  final String Function() newId;

  @override
  Future<AccountDetailView?> load(String accountId) async {
    final asOf = today();
    final detail = await accounts.findById(
      id: accountId,
      asOf: asOf.toString(),
    );
    if (detail == null) {
      return null;
    }
    final account = detail.account;
    final from = _daysBefore(asOf, kAccountDetailWindowDays);
    final points = await accounts.valueSeries(
      accountId: accountId,
      from: from.toString(),
      to: asOf.toString(),
    );
    final recent = await payments.recentForAccount(
      accountId: accountId,
      from: from.toString(),
      to: asOf.toString(),
    );
    final balance = detail.balance;
    return AccountDetailView(
      id: account.id,
      name: account.name,
      kind: AccountKind.fromDatabase(account.type),
      currencyCode: account.currency,
      revision: account.revision,
      countsAsCash: account.isLiquid,
      includeInNetWorth: account.includeInNetWorth,
      institution: account.institution,
      valueMinor: balance is KnownBalance ? balance.amount.minor : null,
      valueDate: balance is KnownBalance
          ? LocalDate.tryParse(balance.anchorDate)
          : null,
      series: <AccountBalancePoint>[
        for (final point in points)
          AccountBalancePoint(
            date: LocalDate.tryParse(point.date) ?? asOf,
            amountMinor: point.amountMinor,
          ),
      ],
      recent: <AccountRecentPayment>[
        for (final row in recent)
          AccountRecentPayment(
            id: row.id,
            date: LocalDate.tryParse(row.date) ?? asOf,
            amountMinor: row.amountMinor,
            currencyCode: row.currency,
            kind: row.kind,
            merchantName: row.merchantName,
            categoryName: row.categoryName,
          ),
      ],
    );
  }

  @override
  Future<RetirementDetailView?> loadRetirement(String accountId) async {
    final asOf = today();
    final detail = await accounts.findById(
      id: accountId,
      asOf: asOf.toString(),
    );
    if (detail == null) {
      return null;
    }
    final anchor = await accounts.currentAnchor(accountId);
    if (anchor == null) {
      return null;
    }
    final account = detail.account;
    final currency = Currency.of(account.currency);
    final statement = Money.fromMinor(anchor.balanceMinor, currency);
    final statementDate = LocalDate.tryParse(anchor.date) ?? asOf;
    final rule = await accounts.ruleFor(accountId);
    if (rule == null || rule.method != 'contribution') {
      return RetirementDetailView(
        id: account.id,
        name: account.name,
        currencyCode: account.currency,
        includeInNetWorth: account.includeInNetWorth,
        institution: account.institution,
        statementValueMinor: statement.minor,
        statementDate: statementDate,
        valueMinor: statement.minor,
      );
    }
    final parameters = jsonDecode(rule.parametersJson) as Map<String, Object?>;
    final monthly = (parameters['monthlyContributionMinor'] as num?)?.toInt();
    final employer = (parameters['employerContributionMinor'] as num?)?.toInt();
    final rateText = parameters['annualRate'] as String?;
    final day = (parameters['contributionDay'] as num?)?.toInt();
    if (monthly == null || rateText == null || day == null) {
      return RetirementDetailView(
        id: account.id,
        name: account.name,
        currencyCode: account.currency,
        includeInNetWorth: account.includeInNetWorth,
        institution: account.institution,
        statementValueMinor: statement.minor,
        statementDate: statementDate,
        valueMinor: statement.minor,
      );
    }
    final projected = projectContribution(
      lastValue: statement,
      lastValueDate: statementDate,
      monthlyContribution: Money.fromMinor(monthly, currency),
      employerContribution: Money.fromMinor(employer ?? 0, currency),
      annualRate: Decimal.parse(rateText),
      contributionDay: day,
      asOf: asOf,
    );
    final split = contributionSplit(
      lastValue: statement,
      lastValueDate: statementDate,
      monthlyContribution: Money.fromMinor(monthly, currency),
      employerContribution: Money.fromMinor(employer ?? 0, currency),
      annualRate: Decimal.parse(rateText),
      contributionDay: day,
      asOf: asOf,
    );
    return RetirementDetailView(
      id: account.id,
      name: account.name,
      currencyCode: account.currency,
      includeInNetWorth: account.includeInNetWorth,
      institution: account.institution,
      statementValueMinor: statement.minor,
      statementDate: statementDate,
      valueMinor: projected is EstimatedValue
          ? projected.amount.minor
          : statement.minor,
      contributedMinor: split?.contributed.minor,
      grownMinor: split?.grown.minor,
      monthlyContributionMinor: monthly,
      annualRateText: rateText,
    );
  }

  @override
  Future<DepositDetailView?> loadDeposit(String accountId) async {
    final asOf = today();
    final detail = await accounts.findById(
      id: accountId,
      asOf: asOf.toString(),
    );
    if (detail == null) {
      return null;
    }
    final anchor = await accounts.currentAnchor(accountId);
    if (anchor == null) {
      return null;
    }
    final account = detail.account;
    final currency = Currency.of(account.currency);
    final anchorDate = LocalDate.tryParse(anchor.date);
    final rule = await accounts.ruleFor(accountId);
    if (rule == null || rule.method != 'interest') {
      return DepositDetailView(
        id: account.id,
        name: account.name,
        currencyCode: account.currency,
        includeInNetWorth: account.includeInNetWorth,
        institution: account.institution,
        principalMinor: anchor.balanceMinor,
        valueMinor: anchor.balanceMinor,
        valueDate: anchorDate,
      );
    }
    final parameters = jsonDecode(rule.parametersJson) as Map<String, Object?>;
    final start = LocalDate.tryParse(parameters['start'] as String? ?? '');
    final maturity =
        LocalDate.tryParse(parameters['maturity'] as String? ?? '');
    final rateText = parameters['annualRate'] as String?;
    if (start == null || maturity == null || rateText == null) {
      return DepositDetailView(
        id: account.id,
        name: account.name,
        currencyCode: account.currency,
        includeInNetWorth: account.includeInNetWorth,
        institution: account.institution,
        principalMinor: anchor.balanceMinor,
        valueMinor: anchor.balanceMinor,
        valueDate: anchorDate,
      );
    }
    final annualRate = Decimal.parse(rateText);
    final compounding = Compounding.values
            .where((value) => value.name == parameters['compounding'])
            .firstOrNull ??
        Compounding.monthly;
    final startAnchor = await accounts.anchorOn(
      accountId: accountId,
      date: start.toString(),
    );
    final principal = Money.fromMinor(
      startAnchor?.balanceMinor ?? anchor.balanceMinor,
      currency,
    );
    final valueDate = anchorDate ?? start;
    final anchorValue = Money.fromMinor(anchor.balanceMinor, currency);
    final termDays = daysBetween(start, maturity);
    final valueToday = valueDate.compareTo(maturity) > 0
        ? KnownValue(amount: anchorValue, date: valueDate)
        : projectInterest(
            principal: anchorValue,
            annualRate: annualRate,
            compounding: compounding,
            start: valueDate,
            asOf: asOf,
            maturity: maturity,
          );
    final atMaturity = valueDate.compareTo(maturity) > 0
        ? KnownValue(amount: anchorValue, date: maturity)
        : projectInterest(
            principal: anchorValue,
            annualRate: annualRate,
            compounding: compounding,
            start: valueDate,
            asOf: maturity,
            maturity: maturity,
          );
    final valueMinor = valueToday is EstimatedValue || valueToday is KnownValue
        ? _amountOf(valueToday)!.minor
        : anchorValue.minor;
    final maturityMinor =
        atMaturity is EstimatedValue || atMaturity is KnownValue
            ? _amountOf(atMaturity)!.minor
            : anchorValue.minor;
    final passed = daysBetween(start, asOf);
    return DepositDetailView(
      id: account.id,
      name: account.name,
      currencyCode: account.currency,
      includeInNetWorth: account.includeInNetWorth,
      institution: account.institution,
      principalMinor: principal.minor,
      valueMinor: valueMinor,
      start: start,
      maturity: maturity,
      valueDate: valueDate,
      interestMinor: valueMinor - principal.minor,
      maturityValueMinor: maturityMinor,
      annualRateText: rateText,
      compounding: compounding.name,
      daysPassed: passed < 0 ? 0 : (passed > termDays ? termDays : passed),
      termDays: termDays,
    );
  }

  Money? _amountOf(ProjectedValue value) => switch (value) {
        KnownValue(:final amount) => amount,
        EstimatedValue(:final amount) => amount,
        UnavailableValue() => null,
      };

  @override
  Future<VehicleDetailView?> loadVehicle(String accountId) async {
    final asOf = today();
    final detail = await accounts.findById(
      id: accountId,
      asOf: asOf.toString(),
    );
    if (detail == null) {
      return null;
    }
    final anchor = await accounts.currentAnchor(accountId);
    if (anchor == null) {
      return null;
    }
    final account = detail.account;
    final currency = Currency.of(account.currency);
    final anchorDate = LocalDate.tryParse(anchor.date) ?? asOf;
    final anchorValue = Money.fromMinor(anchor.balanceMinor, currency);
    final rule = await accounts.ruleFor(accountId);
    final rateText = rule == null || rule.method != 'depreciation'
        ? null
        : (jsonDecode(rule.parametersJson)
            as Map<String, Object?>?)?['annualRate'] as String?;
    if (rateText == null) {
      return VehicleDetailView(
        id: account.id,
        name: account.name,
        currencyCode: account.currency,
        includeInNetWorth: account.includeInNetWorth,
        anchorValueMinor: anchorValue.minor,
        anchorDate: anchorDate,
        valueMinor: anchorValue.minor,
      );
    }
    final projected = projectDepreciation(
      purchaseValue: anchorValue,
      purchaseDate: anchorDate,
      yearlyRate: Decimal.parse(rateText),
      asOf: asOf,
    );
    return VehicleDetailView(
      id: account.id,
      name: account.name,
      currencyCode: account.currency,
      includeInNetWorth: account.includeInNetWorth,
      anchorValueMinor: anchorValue.minor,
      anchorDate: anchorDate,
      valueMinor: _amountOf(projected)?.minor ?? anchorValue.minor,
      annualRateText: rateText,
    );
  }

  @override
  Future<void> setValue({
    required String accountId,
    required int valueMinor,
    required LocalDate date,
  }) async {
    final detail = await accounts.findById(
      id: accountId,
      asOf: today().toString(),
    );
    if (detail == null) {
      throw const AccountsError(AccountsErrorCode.invalidSetup);
    }
    final signed = detail.account.isLiability ? -valueMinor : valueMinor;
    final anchor = await accounts.currentAnchor(accountId);
    final operationId = newId();
    final plan = accounts.planSetOpeningBalance(
      accountId: accountId,
      anchorId: newId(),
      date: date.toString(),
      balanceMinor: signed,
      currency: detail.account.currency,
      supersedesAnchorId: anchor?.id,
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.setValue',
      draftId: newId(),
      formType: 'accountValue',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: plan.changes,
      effects: plan.apply,
      resultJson: '{}',
    );
  }

  @override
  Future<void> setCountsAsCash(String accountId, bool value) async {
    final detail = await accounts.findById(
      id: accountId,
      asOf: today().toString(),
    );
    if (detail == null) {
      throw const AccountsError(AccountsErrorCode.invalidSetup);
    }
    await _applyFlags(
      detail: detail.account,
      countsAsCash: value,
      includeInNetWorth: detail.account.includeInNetWorth,
    );
  }

  @override
  Future<void> setIncludeInNetWorth(String accountId, bool value) async {
    final detail = await accounts.findById(
      id: accountId,
      asOf: today().toString(),
    );
    if (detail == null) {
      throw const AccountsError(AccountsErrorCode.invalidSetup);
    }
    await _applyFlags(
      detail: detail.account,
      countsAsCash: detail.account.isLiquid,
      includeInNetWorth: value,
    );
  }

  Future<void> _applyFlags({
    required AccountRow detail,
    required bool countsAsCash,
    required bool includeInNetWorth,
  }) async {
    final operationId = newId();
    final plan = accounts.planUpdateFlags(
      accountId: detail.id,
      currentRevision: detail.revision,
      countsAsCash: countsAsCash,
      includeInNetWorth: includeInNetWorth,
    );
    await commands.prepare(
      operationId: operationId,
      commandType: 'account.setFlags',
      draftId: newId(),
      formType: 'accountFlags',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operationId,
      changes: plan.changes,
      effects: plan.apply,
      resultJson: '{}',
    );
  }

  /// A local date [days] before [date], for the 30-day window.
  LocalDate _daysBefore(LocalDate date, int days) {
    final value = DateTime.utc(date.year, date.month, date.day - days);
    return LocalDate(value.year, value.month, value.day);
  }
}
