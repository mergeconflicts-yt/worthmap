import 'dart:convert';

import 'package:contour/app/accounts_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/domain/values/value_projection.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/account_setup_controller.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late AccountRepository repository;
  late SqlAccountsGateway gateway;
  var nextId = 100;
  var nowMs = 1700000000000;
  var operation = 0;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    commands = CommandRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      newOperationId: () => _id(80 + operation++),
    );
    repository = AccountRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    gateway = SqlAccountsGateway(
      accounts: repository,
      commands: commands,
      today: () => LocalDate(2026, 10, 13),
      newId: () => _id(nextId++),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  Future<AccountSummary> save(
    AccountSetupController controller,
  ) async {
    final account = await controller.save();
    expect(account, isNotNull, reason: '${controller.errorCode}');
    return account!;
  }

  test('one save writes the account, the inclusive anchor and ChangeLog',
      () async {
    final controller = AccountSetupController(
      gateway: gateway,
      today: LocalDate(2026, 10, 13),
      kind: AccountKind.bank,
    )
      ..setName('Checking')
      ..setDate(LocalDate(2026, 10, 13));
    for (final key in <String>['6', '4', '5', '0']) {
      controller.pressKey(key);
    }
    final saved = await save(controller);

    expect(saved.name, 'Checking');
    expect(saved.balanceMinor, 645000);
    expect(saved.owes, isFalse);

    final accounts = await gateway.listAccounts();
    expect(accounts, hasLength(1));
    expect(accounts.single.name, 'Checking');
    expect(accounts.single.balanceMinor, 645000);

    final counts = await vault.database
        .customSelect(
          'SELECT (SELECT count(*) FROM accounts) AS accounts, '
          '(SELECT count(*) FROM balance_anchors) AS anchors, '
          '(SELECT count(*) FROM current_balance_anchors) AS selected, '
          '(SELECT count(*) FROM change_log) AS changes',
        )
        .getSingle();
    expect(counts.data['accounts'], 1);
    expect(counts.data['anchors'], 1);
    expect(counts.data['selected'], 1);
    expect(counts.data['changes'], 2);
  });

  test('an entered zero is a real anchor, not Missing', () async {
    final controller = AccountSetupController(
      gateway: gateway,
      today: LocalDate(2026, 10, 13),
      kind: AccountKind.cash,
    )
      ..setName('Wallet')
      ..pressKey('0');
    final saved = await save(controller);
    expect(saved.balanceMinor, 0);
    expect((await gateway.listAccounts()).single.balanceMinor, 0);
  });

  test('a card stores a liability and shows the owed amount', () async {
    final controller = AccountSetupController(
      gateway: gateway,
      today: LocalDate(2026, 10, 13),
      kind: AccountKind.card,
    )..setName('Visa');
    for (final key in <String>['1', '2', '4', '0']) {
      controller.pressKey(key);
    }
    final saved = await save(controller);
    expect(saved.balanceMinor, -124000);
    expect(saved.owes, isTrue);
    expect(saved.balance!.minor, -124000);

    final listed = (await gateway.listAccounts()).single;
    expect(listed.balanceMinor, -124000);
    expect(listed.owes, isTrue);
  });

  test('a broker account stores its value and not cash you can use', () async {
    final controller = AccountSetupController(
      gateway: gateway,
      today: LocalDate(2026, 10, 13),
      kind: AccountKind.brokerage,
    )..setName('Brokerage');
    for (final key in <String>['1', '2', '9', '8', '0', '0']) {
      controller.pressKey(key);
    }
    final saved = await save(controller);
    expect(saved.kind, AccountKind.brokerage);
    expect(saved.balanceMinor, 12980000);

    final row = await vault.database.customSelect(
      'SELECT type, is_liquid, include_in_net_worth FROM accounts WHERE id = ?',
      variables: <Variable<Object>>[Variable<String>(saved.id)],
    ).getSingle();
    expect(row.data['type'], 'brokerage');
    expect(row.data['is_liquid'], 0);
    expect(row.data['include_in_net_worth'], 1);
  });

  test('a posting on the anchor date is not added twice', () async {
    final controller = AccountSetupController(
      gateway: gateway,
      today: LocalDate(2026, 10, 13),
      kind: AccountKind.bank,
    )
      ..setName('Checking')
      ..setDate(LocalDate(2026, 10, 13));
    for (final key in <String>['6', '4', '5', '0']) {
      controller.pressKey(key);
    }
    final saved = await save(controller);
    final seedReceipt = _id(900);
    await vault.database.customStatement(
      'INSERT INTO operation_intents (operation_id, command_type, '
      'payload_digest, payload_version, draft_id, submitted_at, state, '
      "state_version) VALUES (?, 'seed', randomblob(32), 1, NULL, 0, "
      "'committed', 1)",
      [seedReceipt],
    );
    await vault.database.customStatement(
      'INSERT INTO operation_receipts (operation_id, commit_sequence, '
      "committed_at, result_version, result_json) VALUES (?, 1000, 0, 1, '{}')",
      [seedReceipt],
    );
    await vault.database.customStatement(
      'INSERT INTO financial_events (id, created_at, updated_at, deleted_at, '
      'revision, event_type, date, operation_id, supersedes_event_id) '
      "VALUES (?, ?, ?, NULL, 1, 'payment', '2026-10-13', ?, NULL)",
      [_id(500), nowMs, nowMs, seedReceipt],
    );
    await vault.database.customStatement(
      'INSERT INTO transactions (id, created_at, updated_at, deleted_at, '
      'revision, event_id, account_id, date, amount_minor, currency, kind, '
      'merchant_name, note, category_id, source, is_estimated) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, '2026-10-13', -1000, 'USD', "
      "'expense', NULL, NULL, NULL, 'manual', 0)",
      [_id(501), nowMs, nowMs, _id(500), saved.id],
    );
    final listed = (await gateway.listAccounts()).single;
    expect(listed.balanceMinor, 645000);
  });

  test('a deposit save writes the account, the anchor and the interest rule',
      () async {
    final saved = await gateway.createDeposit(
      DepositSetup(
        name: 'Harbor term deposit',
        currencyCode: 'USD',
        amountMinor: 1000000,
        annualRate: Decimal.parse('0.041'),
        compounding: Compounding.monthly,
        start: LocalDate(2026, 2, 12),
        maturity: LocalDate(2026, 11, 12),
      ),
    );
    expect(saved.kind, AccountKind.deposit);
    final listed = await gateway.listAccounts();
    expect(listed.single.kind, AccountKind.deposit);
    expect(listed.single.balanceMinor, 1000000);

    final rule = await repository.ruleFor(saved.id);
    expect(rule, isNotNull);
    expect(rule!.method, 'interest');
    final parameters = jsonDecode(rule.parametersJson) as Map<String, Object?>;
    expect(parameters['annualRate'], '0.041');
    expect(parameters['compounding'], 'monthly');
    expect(parameters['start'], '2026-02-12');
    expect(parameters['maturity'], '2026-11-12');
    expect(parameters['renewsAutomatically'], isFalse);

    final balance = await repository.balanceAt(
      accountId: saved.id,
      asOf: '2026-10-13',
    ) as KnownBalance;
    expect(balance.anchorDate, '2026-02-12');

    final row = await vault.database.customSelect(
      'SELECT is_liquid FROM accounts WHERE id = ?',
      variables: <Variable<Object>>[Variable<String>(saved.id)],
    ).getSingle();
    expect(row.data['is_liquid'], 0);
  });

  test('a deposit with a maturity before the start is rejected', () async {
    await expectLater(
      gateway.createDeposit(
        DepositSetup(
          name: 'Broken deposit',
          currencyCode: 'USD',
          amountMinor: 100,
          annualRate: Decimal.parse('0.04'),
          compounding: Compounding.simple,
          start: LocalDate(2026, 2, 12),
          maturity: LocalDate(2026, 2, 1),
        ),
      ),
      throwsArgumentError,
    );
    expect(await gateway.listAccounts(), isEmpty);
  });

  test('a pension save writes the account, the statement anchor and the rule',
      () async {
    final saved = await gateway.createPension(
      PensionSetup(
        name: 'Workplace pension',
        currencyCode: 'USD',
        valueMinor: 2270000,
        statementDate: LocalDate(2026, 7, 31),
        contributionMinor: 50000,
        annualRate: Decimal.parse('0.05'),
      ),
    );
    expect(saved.kind, AccountKind.pension);
    expect(saved.balanceMinor, 2270000);

    final listed = await gateway.listAccounts();
    expect(listed.single.kind, AccountKind.pension);
    expect(listed.single.balanceMinor, 2270000);

    final rule = await repository.ruleFor(saved.id);
    expect(rule, isNotNull);
    expect(rule!.method, 'contribution');
    final parameters = jsonDecode(rule.parametersJson) as Map<String, Object?>;
    expect(parameters['monthlyContributionMinor'], 50000);
    expect(parameters['employerContributionMinor'], 0);
    expect(parameters['annualRate'], '0.05');
    expect(parameters['contributionDay'], 31);

    final balance = await repository.balanceAt(
      accountId: saved.id,
      asOf: '2026-10-13',
    ) as KnownBalance;
    expect(balance.anchorDate, '2026-07-31');
  });

  test('a pension without a rate writes no rule', () async {
    final saved = await gateway.createPension(
      PensionSetup(
        name: 'Old pension',
        currencyCode: 'USD',
        valueMinor: 100000,
        statementDate: LocalDate(2026, 7, 31),
      ),
    );
    expect(await repository.ruleFor(saved.id), isNull);
    expect((await gateway.listAccounts()).single.balanceMinor, 100000);
  });

  test('a card save writes the account, the owed anchor and the details',
      () async {
    final saved = await gateway.createCard(
      const CardSetup(
        name: 'Visa',
        currencyCode: 'USD',
        balanceMinor: 124000,
        creditLimitMinor: 600000,
        statementDay: 12,
        dueDay: 22,
      ),
    );
    expect(saved.kind, AccountKind.card);
    expect(saved.balanceMinor, -124000);
    expect(saved.owes, isTrue);

    final listed = (await gateway.listAccounts()).single;
    expect(listed.balanceMinor, -124000);
    expect(listed.owes, isTrue);

    final details = await repository.cardDetailsFor(saved.id);
    expect(details, isNotNull);
    expect(details!.creditLimitMinor, 600000);
    expect(details.statementDay, 12);
    expect(details.dueDay, 22);
    expect(details.minimumRuleJson, contains('statement'));
    expect(details.annualFeeMinor, isNull);
  });

  test('a loan save writes the account, the owed anchor and the details',
      () async {
    final saved = await gateway.createLoan(
      LoanSetup(
        name: 'Car loan',
        currencyCode: 'USD',
        amountLeftMinor: 840000,
        emiMinor: 42000,
        annualRate: Decimal.parse('0.07'),
        rateType: LoanRateType.fixed,
        emiDay: 30,
        originalMinor: 2000000,
        lender: 'Harbor Bank',
        endDate: LocalDate(2028, 8, 30),
      ),
    );
    expect(saved.kind, AccountKind.loan);
    expect(saved.balanceMinor, -840000);

    final row = await vault.database.customSelect(
      'SELECT institution FROM accounts WHERE id = ?',
      variables: <Variable<Object>>[Variable<String>(saved.id)],
    ).getSingle();
    expect(row.data['institution'], 'Harbor Bank');

    final details = await repository.loanDetailsFor(saved.id);
    expect(details, isNotNull);
    expect(details!.originalMinor, 2000000);
    expect(details.rateDecimal, '0.07');
    expect(details.rateType, 'fixed');
    expect(details.emiMinor, 42000);
    expect(details.emiDay, 30);
    expect(details.endDate, '2028-08-30');
  });

  test('a loan without an original amount uses the amount left', () async {
    final saved = await gateway.createLoan(
      LoanSetup(
        name: 'Small loan',
        currencyCode: 'USD',
        amountLeftMinor: 100000,
        emiMinor: 10000,
        annualRate: Decimal.parse('0.05'),
        rateType: LoanRateType.floating,
        emiDay: 1,
      ),
    );
    final details = await repository.loanDetailsFor(saved.id);
    expect(details!.originalMinor, 100000);
    expect(details.rateType, 'floating');
  });
}
