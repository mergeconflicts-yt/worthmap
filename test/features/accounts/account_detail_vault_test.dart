// X41 (SPEC 6.6; flow F10): the account detail gateway.
//
// The tests use a real in-memory vault. They assert the loaded view, the new
// real value and the two switches. They never read the wall clock.

import 'package:contour/app/account_detail_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/payments_read.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

const String _checking = '00000000-0000-7000-8000-0000000000a1';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late AccountRepository accounts;
  late SqlAccountDetailGateway gateway;
  var nextId = 100;
  var nowMs = 1700000000000;
  var operation = 0;
  const receipt = '00000000-0000-7000-8000-0000000000f0';
  const event = '00000000-0000-7000-8000-0000000000e0';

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
    accounts = AccountRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    gateway = SqlAccountDetailGateway(
      accounts: accounts,
      commands: commands,
      payments: PaymentReadRepository(db: vault.database),
      today: () => LocalDate(2026, 10, 14),
      newId: () => _id(nextId++),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO operation_intents (operation_id, command_type, '
      'payload_digest, payload_version, draft_id, submitted_at, state, '
      "state_version) VALUES (?, 'seed', randomblob(32), 1, NULL, 0, "
      "'committed', 1)",
      [receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO operation_receipts (operation_id, commit_sequence, '
      "committed_at, result_version, result_json) VALUES (?, 1000, 0, 1, '{}')",
      [receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO financial_events (id, created_at, updated_at, deleted_at, '
      'revision, event_type, date, operation_id, supersedes_event_id) '
      "VALUES (?, ?, ?, NULL, 1, 'payment', '2026-10-14', ?, NULL)",
      [event, nowMs, nowMs, receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Checking', 'bank', 'USD', 'First Bank', "
      '0, 1, 1, 0)',
      [_checking, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-10-13', 645000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(1), nowMs, nowMs, _checking],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [_checking, _id(1), receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO transactions (id, created_at, updated_at, deleted_at, '
      'revision, event_id, account_id, date, amount_minor, currency, kind, '
      'merchant_name, note, category_id, source, is_estimated) '
      "VALUES (?, ?, ?, NULL, 1, ?, ?, '2026-10-14', -640, 'USD', 'expense', "
      "'Starbucks', NULL, NULL, 'manual', 0)",
      [_id(2), nowMs, nowMs, event, _checking],
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  test('load returns the value, the series and the newest posting', () async {
    final view = await gateway.load(_checking);
    expect(view, isNotNull);
    expect(view!.name, 'Checking');
    expect(view.institution, 'First Bank');
    expect(view.countsAsCash, isTrue);
    expect(view.valueMinor, 644360);
    expect(view.valueDate, LocalDate(2026, 10, 13));
    expect(view.series.map((point) => point.date), <LocalDate>[
      LocalDate(2026, 10, 13),
      LocalDate(2026, 10, 14),
    ]);
    expect(view.series.last.amountMinor, 644360);
    expect(view.recent, hasLength(1));
    expect(view.recent.single.merchantName, 'Starbucks');
  });

  test('setValue writes a new anchor and the balance restarts', () async {
    await gateway.setValue(
      accountId: _checking,
      valueMinor: 650000,
      date: LocalDate(2026, 10, 14),
    );
    final after = await gateway.load(_checking);
    expect(after!.valueMinor, 650000);
    expect(after.valueDate, LocalDate(2026, 10, 14));
    expect(after.series.length, greaterThanOrEqualTo(1));

    final pointer = await accounts.currentAnchor(_checking);
    expect(pointer!.date, '2026-10-14');
    expect(pointer.balanceMinor, 650000);
    final row = await vault.database.customSelect(
      'SELECT supersedes_anchor_id FROM balance_anchors WHERE id = ?',
      variables: <Variable<Object>>[Variable<String>(pointer.id)],
    ).getSingle();
    expect(row.data['supersedes_anchor_id'], _id(1));
  });

  test('a liability value is stored signed and read back as owed', () async {
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Visa', 'card', 'USD', NULL, 1, 0, 1, 0)",
      [_id(9), nowMs, nowMs],
    );
    await gateway.setValue(
      accountId: _id(9),
      valueMinor: 124000,
      date: LocalDate(2026, 10, 14),
    );
    final view = await gateway.load(_id(9));
    expect(view!.valueMinor, -124000);
  });

  test('the switches change aggregates only', () async {
    await gateway.setCountsAsCash(_checking, false);
    await gateway.setIncludeInNetWorth(_checking, false);
    final view = await gateway.load(_checking);
    expect(view!.countsAsCash, isFalse);
    expect(view.includeInNetWorth, isFalse);
    final row = await vault.database.customSelect(
      'SELECT revision FROM accounts WHERE id = ?',
      variables: <Variable<Object>>[const Variable<String>(_checking)],
    ).getSingle();
    expect(row.data['revision'], 3);
  });

  test('a pension estimates the value and the two parts', () async {
    const pension = '00000000-0000-7000-8000-0000000000b1';
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Workplace pension', 'pension', 'USD', NULL, "
      '0, 0, 1, 0)',
      [pension, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-07-31', 2270000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(50), nowMs, nowMs, pension],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [pension, _id(50), receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO valuation_rules (id, created_at, updated_at, deleted_at, '
      'revision, account_id, method, parameters_json) '
      "VALUES (?, ?, ?, NULL, 1, ?, 'contribution', ?)",
      [
        _id(51),
        nowMs,
        nowMs,
        pension,
        '{"v":1,"monthlyContributionMinor":50000,'
            '"employerContributionMinor":0,"annualRate":"0.05",'
            '"contributionDay":31}',
      ],
    );

    final view = await gateway.loadRetirement(pension);
    expect(view, isNotNull);
    expect(view!.statementValueMinor, 2270000);
    expect(view.statementDate, LocalDate(2026, 7, 31));
    // The read date is 14 October: 22,700 + 1,000 contributed + 237.19 grown.
    expect(view.valueMinor, 2393719);
    expect(view.contributedMinor, 100000);
    expect(view.grownMinor, 23719);
    expect(view.monthlyContributionMinor, 50000);
    expect(view.annualRateText, '0.05');
    expect(view.hasEstimate, isTrue);
  });

  test('a pension without a rule has no estimate', () async {
    const pension = '00000000-0000-7000-8000-0000000000b2';
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Old pension', 'pension', 'USD', NULL, "
      '0, 0, 1, 0)',
      [pension, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-09-30', 100000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(52), nowMs, nowMs, pension],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [pension, _id(52), receipt],
    );
    final view = await gateway.loadRetirement(pension);
    expect(view!.valueMinor, 100000);
    expect(view.hasEstimate, isFalse);
    expect(view.contributedMinor, isNull);
  });

  test('a deposit estimates the value, the parts and the term', () async {
    const deposit = '00000000-0000-7000-8000-0000000000c1';
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Harbor term deposit', 'deposit', 'USD', "
      "'Harbor Bank', 0, 0, 1, 0)",
      [deposit, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-02-12', 1000000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(60), nowMs, nowMs, deposit],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [deposit, _id(60), receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO valuation_rules (id, created_at, updated_at, deleted_at, '
      'revision, account_id, method, parameters_json) '
      "VALUES (?, ?, ?, NULL, 1, ?, 'interest', ?)",
      [
        _id(61),
        nowMs,
        nowMs,
        deposit,
        '{"v":1,"annualRate":"0.041","compounding":"monthly",'
            '"start":"2026-02-12","maturity":"2026-11-12",'
            '"renewsAutomatically":false}',
      ],
    );

    final view = await gateway.loadDeposit(deposit);
    expect(view, isNotNull);
    expect(view!.principalMinor, 1000000);
    expect(view.valueMinor, 1027893);
    expect(view.interestMinor, 27893);
    expect(view.maturityValueMinor, 1031174);
    expect(view.start, LocalDate(2026, 2, 12));
    expect(view.maturity, LocalDate(2026, 11, 12));
    expect(view.valueDate, LocalDate(2026, 2, 12));
    expect(view.termDays, 273);
    expect(view.daysPassed, 244);
    expect(view.annualRateText, '0.041');
    expect(view.compounding, 'monthly');
  });

  test('a new real value restarts the deposit estimate', () async {
    const deposit = '00000000-0000-7000-8000-0000000000c2';
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Term deposit', 'deposit', 'USD', NULL, "
      '0, 0, 1, 0)',
      [deposit, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-02-12', 1000000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(62), nowMs, nowMs, deposit],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [deposit, _id(62), receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO valuation_rules (id, created_at, updated_at, deleted_at, '
      'revision, account_id, method, parameters_json) '
      "VALUES (?, ?, ?, NULL, 1, ?, 'interest', ?)",
      [
        _id(63),
        nowMs,
        nowMs,
        deposit,
        '{"v":1,"annualRate":"0.041","compounding":"monthly",'
            '"start":"2026-02-12","maturity":"2026-11-12",'
            '"renewsAutomatically":false}',
      ],
    );
    await gateway.setValue(
      accountId: deposit,
      valueMinor: 1020000,
      date: LocalDate(2026, 9, 1),
    );
    final view = await gateway.loadDeposit(deposit);
    expect(view!.principalMinor, 1000000);
    expect(view.interestMinor, greaterThan(20000));
    expect(view.valueMinor, greaterThan(1020000));
    expect(view.valueDate, LocalDate(2026, 9, 1));
    expect(view.daysPassed, 244);
  });

  test('a vehicle depreciates from its last valuation', () async {
    const car = '00000000-0000-7000-8000-0000000000d1';
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Car', 'vehicle', 'USD', NULL, 0, 0, 1, 0)",
      [car, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-05-21', 1250000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(70), nowMs, nowMs, car],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [car, _id(70), receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO valuation_rules (id, created_at, updated_at, deleted_at, '
      'revision, account_id, method, parameters_json) '
      "VALUES (?, ?, ?, NULL, 1, ?, 'depreciation', ?)",
      [_id(71), nowMs, nowMs, car, '{"v":1,"annualRate":"0.10"}'],
    );

    final view = await gateway.loadVehicle(car);
    expect(view, isNotNull);
    expect(view!.anchorValueMinor, 1250000);
    expect(view.anchorDate, LocalDate(2026, 5, 21));
    // 146 days at 10% a year: 12,500 less 500.
    expect(view.valueMinor, 1200000);
    expect(view.annualRateText, '0.10');
    expect(view.hasEstimate, isTrue);
  });

  test('a vehicle without a rule keeps its last valuation', () async {
    const car = '00000000-0000-7000-8000-0000000000d2';
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Old car', 'vehicle', 'USD', NULL, 0, 0, 1, "
      '0)',
      [car, nowMs, nowMs],
    );
    await vault.database.customStatement(
      'INSERT INTO balance_anchors (id, created_at, updated_at, deleted_at, '
      'revision, account_id, date, balance_minor, currency, source, '
      'source_identity_id, inclusive, supersedes_anchor_id) '
      "VALUES (?, ?, ?, NULL, 1, ?, '2026-09-30', 500000, 'USD', 'manual', "
      'NULL, 1, NULL)',
      [_id(72), nowMs, nowMs, car],
    );
    await vault.database.customStatement(
      'INSERT INTO current_balance_anchors (account_id, anchor_id, '
      'selected_operation_id) VALUES (?, ?, ?)',
      [car, _id(72), receipt],
    );

    final view = await gateway.loadVehicle(car);
    expect(view!.valueMinor, 500000);
    expect(view.anchorDate, LocalDate(2026, 9, 30));
    expect(view.hasEstimate, isFalse);
    expect(view.annualRateText, isNull);
  });
}
