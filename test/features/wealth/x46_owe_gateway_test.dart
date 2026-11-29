// X46 (SPEC 6.6; SCREENS X46): the What you owe gateway.
//
// The tests use a real in-memory vault with the Appendix A debts: Car loan
// $8,400 left of $20,000 and a Visa card $1,240 of $6,000.

import 'package:contour/app/owe_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/payments_read.dart';
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _checking = '00000000-0000-7000-8000-0000000000a1';
const String _loan = '00000000-0000-7000-8000-0000000000b1';
const String _visa = '00000000-0000-7000-8000-0000000000c1';
const String _receipt = '00000000-0000-7000-8000-0000000000f0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late AccountRepository accounts;
  late SqlOweGateway gateway;
  var nextId = 300;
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
    gateway = SqlOweGateway(
      accounts: accounts,
      payments: PaymentReadRepository(db: vault.database),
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

  Future<void> addAccount({
    required String id,
    required String name,
    required String type,
    required bool liability,
    int? balanceMinor,
    String? institution,
  }) async {
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, 'USD', ?, ?, 0, 1, 0)",
      [
        id,
        nowMs,
        nowMs,
        name,
        type,
        institution,
        liability ? 1 : 0,
      ],
    );
    if (balanceMinor == null) {
      return;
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
  }

  Future<void> seedDebts() async {
    await addAccount(
      id: _checking,
      name: 'Checking',
      type: 'bank',
      liability: false,
      balanceMinor: 645000,
    );
    await addAccount(
      id: _loan,
      name: 'Car loan',
      type: 'loan',
      liability: true,
      balanceMinor: -840000,
      institution: 'City Auto Finance',
    );
    await vault.database.customStatement(
      'INSERT INTO loan_details (id, created_at, updated_at, deleted_at, '
      'revision, account_id, original_minor, rate_decimal, rate_type, '
      'next_reset_date, emi_minor, emi_day, end_date, prepayment_rule, '
      'paying_account_id, linked_asset_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, 2000000, '0.07', 'fixed', NULL, 42000, "
      '30, NULL, NULL, ?, NULL)',
      [_id(nextId++), nowMs, nowMs, _loan, _checking],
    );
    await addAccount(
      id: _visa,
      name: 'Visa card',
      type: 'card',
      liability: true,
      balanceMinor: -124000,
      institution: 'First Bank',
    );
    await vault.database.customStatement(
      'INSERT INTO card_details (id, created_at, updated_at, deleted_at, '
      'revision, account_id, credit_limit_minor, statement_day, due_day, '
      'minimum_rule_json, paying_account_id, annual_fee_minor, '
      'annual_fee_date) '
      'VALUES (?, ?, ?, NULL, 1, ?, 600000, 12, 22, ?, ?, 9500, ?)',
      <Object?>[
        _id(nextId++),
        nowMs,
        nowMs,
        _visa,
        '{"v":1,"source":"statement"}',
        _checking,
        '2027-02-02',
      ],
    );
    await vault.database.customStatement(
      'INSERT INTO card_statements (id, created_at, updated_at, deleted_at, '
      'revision, account_id, close_date, due_date, full_amount_minor, '
      'minimum_minor, currency, source_identity_id, supersedes_statement_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-10-12', '2026-10-22', 124000, 4000, "
      "'USD', NULL, NULL)",
      [_id(nextId++), nowMs, nowMs, _visa],
    );
  }

  test(r'the Appendix A debts give $9,640 owed', () async {
    await seedDebts();
    final view = await gateway.load();

    expect(view.totalMinor, 964000);
    expect(view.loans, hasLength(1));
    expect(view.cards, hasLength(1));

    final loan = view.loans.single;
    expect(loan.name, 'Car loan');
    expect(loan.leftMinor, 840000);
    expect(loan.borrowedMinor, 2000000);
    expect(loan.paidOffMinor, 1160000);
    expect(loan.paidOffShare!.value.toString(), startsWith('58'));
    expect(loan.emiMinor, 42000);
    expect(loan.rateType, 'fixed');
    expect(loan.institution, 'City Auto Finance');

    final card = view.cards.single;
    expect(card.balanceMinor, 124000);
    expect(card.fullAmountMinor, 124000);
    expect(card.minimumMinor, 4000);
    expect(card.dueDate, LocalDate(2026, 10, 22));
    expect(card.limitMinor, 600000);
    expect(card.limitLeftMinor, 476000);
    expect(card.annualFeeMinor, 9500);
    expect(card.payingAccountName, 'Checking');

    expect(view.paymentsPerMonthMinor, 166000);
    expect(view.feesYearMinor, 0);
    expect(view.otherCount, 0);
    expect(view.itemCount, 2);
    expect(
      <String>[for (final share in view.splitShares) share.value.toString()],
      <String>['87.1', '12.9'],
    );
  });

  test('a liability without a balance makes the total Missing', () async {
    await seedDebts();
    await vault.database.customStatement(
      'DELETE FROM current_balance_anchors WHERE account_id = ?',
      [_visa],
    );
    final view = await gateway.load();

    expect(view.totalMinor, isNull);
    expect(view.cards.single.balanceMinor, isNull);
  });

  test('a money-borrowed account is listed as other', () async {
    await seedDebts();
    await addAccount(
      id: _id(nextId++),
      name: 'Loan from Sam',
      type: 'moneyBorrowed',
      liability: true,
      balanceMinor: -50000,
    );
    final view = await gateway.load();

    expect(view.otherCount, 1);
    expect(view.otherNames, <String>['Loan from Sam']);
    expect(view.totalMinor, 1014000);
  });
}
