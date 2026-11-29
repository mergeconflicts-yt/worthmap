// X40 (SPEC 6.6; SCREENS X40): the type totals from the account records.
//
// Every type total is the sum of its accounts; a Missing balance makes the
// type Missing; a single account gives the tile fact and its id.

import 'package:contour/app/wealth_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/inbox.dart';
import 'package:contour/features/wealth/wealth_models.dart';
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _receipt = '00000000-0000-7000-8000-0000000000f0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late AccountRepository accounts;
  late SqlWealthGateway gateway;
  var nextId = 400;
  var nowMs = 1700000000000;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    commands = CommandRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      newOperationId: () => _id(90 + nextId++),
    );
    accounts = AccountRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    gateway = SqlWealthGateway(
      accounts: accounts,
      inbox: InboxRepository(
        db: vault.database,
        commands: commands,
        clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      ),
      today: () => LocalDate(2026, 10, 13),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO operation_intents (operation_id, command_type, '
      'payload_digest, payload_version, draft_id, submitted_at, state, '
      "state_version) VALUES (?, 'seed', randomblob(32), 1, NULL, 0, "
      "'committed', 1)",
      [_receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO operation_receipts (operation_id, commit_sequence, '
      "committed_at, result_version, result_json) VALUES (?, 1000, 0, 1, '{}')",
      [_receipt],
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  Future<String> addAccount({
    required String name,
    required String type,
    required bool liability,
    required bool liquid,
    int? balanceMinor,
  }) async {
    final id = _id(nextId++);
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, 'USD', NULL, ?, ?, 1, 0)",
      [id, nowMs, nowMs, name, type, liability ? 1 : 0, liquid ? 1 : 0],
    );
    if (balanceMinor == null) {
      return id;
    }
    final anchor = _id(nextId++);
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-10-13', ?, 'USD', 'manual', NULL, "
      '1, NULL)',
      [anchor, nowMs, nowMs, id, balanceMinor],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [id, anchor, _receipt],
    );
    return id;
  }

  Future<void> addRule(
    String accountId,
    String method,
    String parameters,
  ) async {
    await vault.database.customStatement(
      'INSERT INTO valuation_rules (id, created_at, updated_at, deleted_at, '
      'revision, account_id, method, parameters_json) '
      'VALUES (?, ?, ?, NULL, 1, ?, ?, ?)',
      [_id(nextId++), nowMs, nowMs, accountId, method, parameters],
    );
  }

  WealthType? typeOf(List<WealthType> types, WealthTypeKind kind) {
    for (final type in types) {
      if (type.kind == kind) {
        return type;
      }
    }
    return null;
  }

  test('every type total is the sum of its accounts', () async {
    await addAccount(
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 645000,
    );
    await addAccount(
      name: 'Savings',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 1500000,
    );
    final pension = await addAccount(
      name: 'Workplace pension',
      type: 'pension',
      liability: false,
      liquid: false,
      balanceMinor: 2270000,
    );
    await addRule(
      pension,
      'contribution',
      '{"v":1,"monthlyContributionMinor":50000,'
          '"employerContributionMinor":0,"annualRate":"0.05",'
          '"contributionDay":31}',
    );
    final car = await addAccount(
      name: 'Car',
      type: 'vehicle',
      liability: false,
      liquid: false,
      balanceMinor: 1250000,
    );
    await addRule(car, 'depreciation', '{"v":1,"annualRate":"0.10"}');
    final loan = await addAccount(
      name: 'Car loan',
      type: 'loan',
      liability: true,
      liquid: false,
      balanceMinor: -840000,
    );
    await vault.database.customStatement(
      'INSERT INTO loan_details (id, created_at, updated_at, deleted_at, '
      'revision, account_id, original_minor, rate_decimal, rate_type, '
      'next_reset_date, emi_minor, emi_day, end_date, prepayment_rule, '
      'paying_account_id, linked_asset_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, 2000000, '0.07', 'fixed', NULL, 42000, "
      '30, NULL, NULL, NULL, NULL)',
      [_id(nextId++), nowMs, nowMs, loan],
    );
    final visa = await addAccount(
      name: 'Visa card',
      type: 'card',
      liability: true,
      liquid: false,
      balanceMinor: -124000,
    );
    await vault.database.customStatement(
      'INSERT INTO card_details (id, created_at, updated_at, deleted_at, '
      'revision, account_id, credit_limit_minor, statement_day, due_day, '
      'minimum_rule_json, paying_account_id, annual_fee_minor, '
      'annual_fee_date) '
      'VALUES (?, ?, ?, NULL, 1, ?, 600000, 12, 22, ?, NULL, NULL, NULL)',
      [_id(nextId++), nowMs, nowMs, visa, '{"v":1,"source":"statement"}'],
    );
    await vault.database.customStatement(
      'INSERT INTO card_statements (id, created_at, updated_at, deleted_at, '
      'revision, account_id, close_date, due_date, full_amount_minor, '
      'minimum_minor, currency, source_identity_id, supersedes_statement_id) '
      'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, 124000, 4000, ?, NULL, NULL)',
      [_id(nextId++), nowMs, nowMs, visa, '2026-10-12', '2026-10-22', 'USD'],
    );

    final view = await gateway.load(WealthPeriod.oneYear);

    final cash = typeOf(view.ownTypes, WealthTypeKind.cash)!;
    expect(cash.amountMinor, 2145000);
    expect(cash.count, 2);
    expect(cash.fact!.kind, WealthFactKind.accounts);
    expect(cash.fact!.count, 2);
    expect(cash.accountId, isNull);

    final retirement = typeOf(view.ownTypes, WealthTypeKind.retirement)!;
    expect(retirement.amountMinor, 2270000);
    expect(retirement.fact!.kind, WealthFactKind.estimated);
    expect(retirement.accountId, pension);

    final carType = typeOf(view.ownTypes, WealthTypeKind.car)!;
    expect(carType.amountMinor, 1250000);
    expect(carType.fact!.kind, WealthFactKind.estimated);

    final loanType = typeOf(view.oweTypes, WealthTypeKind.loan)!;
    expect(loanType.amountMinor, 840000);
    expect(loanType.fact!.kind, WealthFactKind.paymentsLeft);
    expect(loanType.fact!.count, 22);
    expect(loanType.accountId, loan);

    final cardType = typeOf(view.oweTypes, WealthTypeKind.card)!;
    expect(cardType.amountMinor, 124000);
    expect(cardType.fact!.kind, WealthFactKind.dueOn);
    expect(cardType.fact!.date, LocalDate(2026, 10, 22));

    expect(view.ownMinor, 2145000 + 2270000 + 1250000);
    expect(view.oweMinor, 840000 + 124000);
  });

  test('a Missing balance makes its type Missing', () async {
    final visa = await addAccount(
      name: 'Visa card',
      type: 'card',
      liability: true,
      liquid: false,
      balanceMinor: -124000,
    );
    await addAccount(
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 645000,
    );
    await vault.database.customStatement(
      'DELETE FROM current_balance_anchors WHERE account_id = ?',
      [visa],
    );

    final view = await gateway.load(WealthPeriod.oneYear);
    final cardType = typeOf(view.oweTypes, WealthTypeKind.card)!;
    expect(cardType.amountMinor, isNull);
    expect(view.oweMinor, isNull);
    // The known own total is unchanged by the owe gap.
    expect(view.ownMinor, 645000);
  });

  test('a deposit tile carries its maturity', () async {
    final deposit = await addAccount(
      name: 'Harbor term deposit',
      type: 'deposit',
      liability: false,
      liquid: false,
      balanceMinor: 1000000,
    );
    await addRule(
      deposit,
      'interest',
      '{"v":1,"annualRate":"0.041","compounding":"monthly",'
          '"start":"2026-02-12","maturity":"2026-11-12",'
          '"renewsAutomatically":false}',
    );

    final view = await gateway.load(WealthPeriod.oneYear);
    final type = typeOf(view.ownTypes, WealthTypeKind.deposits)!;
    expect(type.fact!.kind, WealthFactKind.estimatedOn);
    expect(type.fact!.date, LocalDate(2026, 11, 12));
  });
}
