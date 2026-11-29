// X50b (SPEC 4.8; flow F14): the cash flow gateway.
//
// The tests use a real in-memory vault with the Appendix A schedule: Checking
// $6,450, five payments before 1 Nov totalling $2,415, the salary on 1 Nov and
// a Netflix charge on the card (not from Checking).

import 'package:contour/app/cash_flow_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/occurrences.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _checking = '00000000-0000-7000-8000-0000000000a1';
const String _savings = '00000000-0000-7000-8000-0000000000a2';
const String _visa = '00000000-0000-7000-8000-0000000000a3';
const String _receipt = '00000000-0000-7000-8000-0000000000f0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late AccountRepository accounts;
  late OccurrenceRepository occurrences;
  late SqlCashFlowGateway gateway;
  var nextId = 200;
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
    occurrences = OccurrenceRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      newId: () => _id(nextId++),
    );
    gateway = SqlCashFlowGateway(
      accounts: accounts,
      occurrences: occurrences,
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
    required bool liquid,
    int? balanceMinor,
    String date = '2026-10-13',
  }) async {
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, 'USD', NULL, ?, ?, 1, 0)",
      [id, nowMs, nowMs, name, type, liability ? 1 : 0, liquid ? 1 : 0],
    );
    if (balanceMinor == null) {
      return;
    }
    final anchor = _id(nextId++);
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, ?, 'USD', 'manual', NULL, 1, NULL)",
      [anchor, nowMs, nowMs, id, date, balanceMinor],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [id, anchor, _receipt],
    );
  }

  Future<void> addOccurrence({
    required String scheduleId,
    required String name,
    required String kind,
    required String date,
    required int? amountMinor,
    String? accountId,
    String amountState = 'known',
    String key = 'k1',
  }) async {
    await vault.database.customStatement(
      'INSERT INTO schedules (id, created_at, updated_at, deleted_at, '
      'revision, name, kind, account_id, amount_minor, currency, amount_state, '
      'start_date, end_date, rrule, is_one_off, auto_create) '
      'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, ?, NULL, ?, 0, 0)',
      [
        scheduleId,
        nowMs,
        nowMs,
        name,
        kind,
        accountId,
        amountMinor,
        'USD',
        amountState,
        date,
        'FREQ=MONTHLY',
      ],
    );
    await vault.database.customStatement(
      'INSERT INTO scheduled_occurrences (id, created_at, updated_at, '
      'deleted_at, revision, schedule_id, schedule_revision, occurrence_key, '
      'date, amount_minor, currency, amount_state, status) '
      "VALUES (?, ?, ?, NULL, 1, ?, 1, ?, ?, ?, 'USD', ?, 'expected')",
      [
        _id(nextId++),
        nowMs,
        nowMs,
        scheduleId,
        key,
        date,
        amountMinor,
        amountState,
      ],
    );
  }

  Future<void> seedAppendixA() async {
    await addAccount(
      id: _checking,
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 645000,
    );
    await addAccount(
      id: _savings,
      name: 'Savings',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 1500000,
    );
    await addAccount(
      id: _visa,
      name: 'Visa',
      type: 'card',
      liability: true,
      liquid: false,
      balanceMinor: -124000,
    );
    final payments = <(String, String, int, String, String)>[
      ('Phone', 'bill', 4500, '2026-10-20', '2026-10'),
      ('Visa card', 'bill', 124000, '2026-10-22', '2026-10b'),
      ('VTI', 'investment', 50000, '2026-10-25', '2026-10c'),
      ('Health insurance', 'premium', 21000, '2026-10-28', '2026-10d'),
      ('Car loan', 'emi', 42000, '2026-10-30', '2026-10e'),
    ];
    for (final payment in payments) {
      await addOccurrence(
        scheduleId: _id(nextId++),
        name: payment.$1,
        kind: payment.$2,
        amountMinor: payment.$3,
        date: payment.$4,
        accountId: _checking,
        key: payment.$5,
      );
    }
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Salary',
      kind: 'income',
      amountMinor: 820000,
      date: '2026-11-01',
      accountId: _checking,
      key: '2026-11',
    );
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Netflix',
      kind: 'subscription',
      amountMinor: 1799,
      date: '2026-10-18',
      accountId: _visa,
      key: '2026-10',
    );
  }

  test('the Appendix A window gives the lowest on 30 Oct', () async {
    await seedAppendixA();
    final view = await gateway.load();
    expect(view, isNotNull);
    expect(view!.accountName, 'Checking');
    expect(view.currencyCode, 'USD');
    expect(view.today, LocalDate(2026, 10, 13));
    expect(view.nextIncomeDate, LocalDate(2026, 11, 1));
    expect(view.horizonEnd, LocalDate(2026, 11, 1));
    expect(view.isMissing, isFalse);

    final lowest = view.forecast.lowest!;
    expect(lowest.balance, Money.fromMinor(403500, Currency.usd));
    expect(lowest.date, LocalDate(2026, 10, 30));

    expect(view.forecast.points.last.balance?.minor, 1223500);
    expect(view.payments, hasLength(5));
    var total = 0;
    for (final payment in view.payments) {
      total -= payment.amount!.minor;
    }
    expect(total, 241500);
    expect(view.payments.first.name, 'Phone');
    expect(view.payments.last.name, 'Car loan');
    expect(view.otherAccountEvents, 1);
  });

  test('the card charge stays on the card', () async {
    await seedAppendixA();
    final view = await gateway.load();
    expect(
      view!.forecast.points.where(
        (point) => point.date == LocalDate(2026, 10, 18),
      ),
      isEmpty,
    );
    expect(
      view.payments.where((event) => event.name == 'Netflix'),
      isEmpty,
    );
  });

  test('no income uses the 30-day horizon', () async {
    await addAccount(
      id: _checking,
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 645000,
    );
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Phone',
      kind: 'bill',
      amountMinor: 4500,
      date: '2026-10-20',
      accountId: _checking,
    );
    final view = await gateway.load();
    expect(view!.nextIncomeDate, isNull);
    expect(view.horizonEnd, LocalDate(2026, 11, 12));
    expect(view.forecast.lowest!.balance?.minor, 640500);
  });

  test('an account can be chosen and a Missing amount propagates', () async {
    await seedAppendixA();
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Unknown bill',
      kind: 'bill',
      amountMinor: null,
      amountState: 'missing',
      date: '2026-10-27',
      accountId: _checking,
      key: '2026-10m',
    );
    final view = await gateway.load(accountId: _checking);
    expect(view!.isMissing, isTrue);
    expect(
      view.forecast.points
          .firstWhere((point) => point.date == LocalDate(2026, 10, 27))
          .balance,
      isNull,
    );
  });

  test('an estimated amount is marked estimated', () async {
    await addAccount(
      id: _checking,
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 645000,
    );
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Phone',
      kind: 'bill',
      amountMinor: 4500,
      amountState: 'estimated',
      date: '2026-10-20',
      accountId: _checking,
    );
    final view = await gateway.load();
    expect(view!.payments.single.estimated, isTrue);
  });

  test('a settled occurrence is not forecast again', () async {
    await addAccount(
      id: _checking,
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
      balanceMinor: 645000,
    );
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Phone',
      kind: 'bill',
      amountMinor: 4500,
      date: '2026-10-20',
      accountId: _checking,
    );
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Visa card',
      kind: 'bill',
      amountMinor: 124000,
      date: '2026-10-22',
      accountId: _checking,
      key: 'k2',
    );
    final occurrence = await vault.database.customSelect(
      'SELECT id FROM scheduled_occurrences WHERE occurrence_key = ?',
      variables: <Variable<Object>>[const Variable<String>('k2')],
    ).getSingle();
    final occurrenceId = occurrence.data['id'] as String;
    final decision = _id(nextId++);
    await vault.database.customStatement(
      'INSERT INTO occurrence_decisions (id, created_at, updated_at, '
      'deleted_at, revision, occurrence_id, operation_id, decision_type, '
      'account_id, effective_date, amount_minor, currency, amount_state, '
      'obligation_id, settlement_allocation_id, supersedes_decision_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, 'accepted', ?, '2026-10-22', 124000, "
      "'USD', 'known', NULL, NULL, NULL)",
      [decision, nowMs, nowMs, occurrenceId, _receipt, _checking],
    );
    await vault.database.customStatement(
      'INSERT INTO current_occurrence_decisions (occurrence_id, decision_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [occurrenceId, decision, _receipt],
    );

    final view = await gateway.load();
    expect(view!.payments, hasLength(1));
    expect(view.payments.single.name, 'Phone');
    expect(view.forecast.lowest!.balance?.minor, 640500);
  });

  test('loadAll gives the Appendix A available until 1 Nov', () async {
    await seedAppendixA();
    final view = await gateway.loadAll();
    expect(view, isNotNull);
    expect(view!.accountCount, 2);
    expect(
      <String>[for (final account in view.accounts) account.accountName],
      <String>['Checking', 'Savings'],
    );
    expect(view.cashTotal, Money.fromMinor(2145000, Currency.usd));
    expect(view.dueTotal, Money.fromMinor(241500, Currency.usd));
    expect(view.availableUntil, Money.fromMinor(1903500, Currency.usd));
    expect(view.nextIncomeDate, LocalDate(2026, 11, 1));
    expect(view.lowest!.account.accountName, 'Checking');
    expect(view.lowest!.point.balance?.minor, 403500);
    expect(view.lowest!.point.date, LocalDate(2026, 10, 30));
  });

  test('a payment on the income day is not due before it', () async {
    await seedAppendixA();
    await addOccurrence(
      scheduleId: _id(nextId++),
      name: 'Insurance',
      kind: 'premium',
      amountMinor: 10000,
      date: '2026-11-01',
      accountId: _checking,
      key: '2026-11d',
    );
    final view = await gateway.loadAll();
    // The payment is in the chart on 1 Nov but not in the due total.
    expect(view!.dueTotal, Money.fromMinor(241500, Currency.usd));
    expect(
      view.accounts.first.payments.where((e) => e.name == 'Insurance'),
      isEmpty,
    );
    expect(
      view.accounts.first.forecast.points.last.balance?.minor,
      1213500,
    );
  });

  test('a Missing balance makes cash and available Missing', () async {
    await seedAppendixA();
    // The Savings account has no selected anchor: its balance is Missing.
    await vault.database.customStatement(
      'DELETE FROM current_balance_anchors WHERE account_id = ?',
      [_savings],
    );
    final view = await gateway.loadAll();
    expect(view!.cashTotal, isNull);
    expect(view.availableUntil, isNull);
    expect(view.dueTotal, Money.fromMinor(241500, Currency.usd));
    expect(view.lowest, isNull);
  });

  test('a vault without a cash account returns null', () async {
    await addAccount(
      id: _visa,
      name: 'Visa',
      type: 'card',
      liability: true,
      liquid: false,
      balanceMinor: -124000,
    );
    expect(await gateway.load(), isNull);
  });

  test('a cash account without a balance is Missing, never zero', () async {
    await addAccount(
      id: _checking,
      name: 'Checking',
      type: 'bank',
      liability: false,
      liquid: true,
    );
    final view = await gateway.load();
    expect(view, isNotNull);
    expect(view!.forecast.opening, isNull);
    expect(view.isMissing, isTrue);
  });
}
