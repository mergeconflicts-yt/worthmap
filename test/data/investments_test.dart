// SPEC 9.4; DECISIONS `CLOSED-G03`: the investment reads and writes.
//
// A security, its holding, one buy and one position checkpoint round-trip
// through a real in-memory vault. A repeated source identity writes one row.

import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/write_plan.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _account = '00000000-0000-7000-8000-0000000000a1';
const String _receipt = '00000000-0000-7000-8000-0000000000f0';
const String _event = '00000000-0000-7000-8000-0000000000e0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late InvestmentRepository investments;
  var nextId = 500;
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
    investments = InvestmentRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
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
    await vault.database.customStatement(
      'INSERT INTO financial_events (id, created_at, updated_at, deleted_at, '
      'revision, event_type, date, operation_id, supersedes_event_id) '
      "VALUES (?, ?, ?, NULL, 1, 'investment', '2026-10-13', ?, NULL)",
      [_event, nowMs, nowMs, _receipt],
    );
    await vault.database.customStatement(
      'INSERT INTO source_identities (id, namespace, account_scope, '
      'source_record_id, identity_version, first_seen_at) '
      "VALUES (7, 'statement', 'brokerage', 'statement-2026-10-12', 1, 0)",
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Brokerage', 'brokerage', 'USD', NULL, 0, 0, "
      '1, 0)',
      [_account, nowMs, nowMs],
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  Future<void> run(WritePlan plan) async {
    final operation = _id(90 + nextId++);
    await commands.prepare(
      operationId: operation,
      commandType: 'investment.seed',
      draftId: _id(90 + nextId++),
      formType: 'investment',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    await commands.execute(
      operationId: operation,
      changes: plan.changes,
      effects: plan.apply,
      resultJson: '{}',
    );
  }

  Future<(String, String)> seedSecurity() async {
    final securityId = _id(nextId++);
    final holdingId = _id(nextId++);
    await run(
      investments.planCreateSecurity(
        id: securityId,
        symbol: 'VTI',
        exchange: 'US',
        name: 'Vanguard Total Stock Market ETF',
        currency: 'USD',
        type: 'etf',
        assetClass: 'equityEtfs',
      ),
    );
    await run(
      investments.planCreateHolding(
        id: holdingId,
        accountId: _account,
        securityId: securityId,
      ),
    );
    return (securityId, holdingId);
  }

  test('a security and a holding round-trip', () async {
    final (securityId, holdingId) = await seedSecurity();

    final security = await investments.securityById(securityId);
    expect(security!.symbol, 'VTI');
    expect(security.assetClass, 'equityEtfs');
    expect((await investments.listSecurities()).single.id, securityId);

    final holding = await investments.holdingFor(
      accountId: _account,
      securityId: securityId,
    );
    expect(holding!.id, holdingId);
    expect(holding.costMethod, 'average');
    expect(
      (await investments.holdingsForAccount(_account)).single.securityId,
      securityId,
    );
  });

  test('a buy transaction keeps its exact quantity and price', () async {
    final (_, holdingId) = await seedSecurity();
    await run(
      investments.planSaveTransaction(
        id: _id(nextId++),
        holdingId: holdingId,
        eventId: _event,
        date: '2026-10-13',
        type: 'buy',
        quantityDecimal: '10.5',
        priceDecimal: '270.123456',
        amountMinor: 283630,
        feeMinor: 500,
        currency: 'USD',
      ),
    );

    final rows = await investments.transactionsForHolding(holdingId);
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.type, 'buy');
    expect(row.quantityDecimal, '10.5');
    expect(row.priceDecimal, '270.123456');
    expect(row.amountMinor, 283630);
    expect(row.feeMinor, 500);
    expect(row.taxMinor, isNull);
    expect(row.source, 'manual');
  });

  test('a repeated source identity writes one observation', () async {
    final (_, holdingId) = await seedSecurity();
    for (var i = 0; i < 2; i++) {
      // F12-A: a repeated source identity is checked before the write.
      if (await investments.observationExists(
        holdingId: holdingId,
        sourceIdentityId: 7,
      )) {
        continue;
      }
      await run(
        investments.planSaveObservation(
          id: _id(nextId++),
          holdingId: holdingId,
          date: '2026-10-12',
          currency: 'USD',
          quantityDecimal: '158',
          valueMinor: 3120000,
          source: 'imported',
          sourceIdentityId: 7,
        ),
      );
    }

    final rows = await investments.observationsForHolding(holdingId);
    expect(rows, hasLength(1));
    expect(rows.single.quantityDecimal, '158');
    expect(rows.single.valueMinor, 3120000);
    expect(rows.single.valueState, 'known');
    expect(
      await investments.observationExists(
        holdingId: holdingId,
        sourceIdentityId: 7,
      ),
      isTrue,
    );
  });

  test('a missing checkpoint stores no value', () async {
    final (_, holdingId) = await seedSecurity();
    await run(
      investments.planSaveObservation(
        id: _id(nextId++),
        holdingId: holdingId,
        date: '2026-10-12',
        currency: 'USD',
        quantityDecimal: '158',
        valueState: 'missing',
      ),
    );
    final row = (await investments.observationsForHolding(holdingId)).single;
    expect(row.valueState, 'missing');
    expect(row.valueMinor, isNull);
    expect(row.quantityDecimal, '158');
  });

  test('a known checkpoint without a value is a programmer error', () {
    expect(
      () => investments.planSaveObservation(
        id: 'x',
        holdingId: 'h',
        date: '2026-10-12',
        currency: 'USD',
        quantityDecimal: '1',
      ),
      throwsArgumentError,
    );
  });

  test('a missing checkpoint with a value is a programmer error', () {
    expect(
      () => investments.planSaveObservation(
        id: 'x',
        holdingId: 'h',
        date: '2026-10-12',
        currency: 'USD',
        quantityDecimal: '1',
        valueMinor: 100,
        valueState: 'missing',
      ),
      throwsArgumentError,
    );
  });

  group('C04 recorded events', () {
    Future<_Recorded> record({
      String type = 'buy',
      String? quantityDecimal = '10',
      String? priceDecimal = '1.00',
      int cashMinor = -1000,
      String cashKind = 'transfer',
      int? feeMinor,
      int? taxMinor,
      String date = '2026-10-13',
      String eventType = 'investment',
      String? securityId,
    }) async {
      final holdingId = _id(nextId++);
      final security = securityId ?? _id(nextId++);
      final eventId = _id(nextId++);
      final cashId = _id(nextId++);
      final transactionId = _id(nextId++);
      if (securityId == null) {
        await run(
          investments.planCreateSecurity(
            id: security,
            symbol: 'VTI',
            exchange: 'US',
            name: 'Vanguard Total Stock Market ETF',
            currency: 'USD',
            type: 'etf',
            assetClass: 'equityEtfs',
          ),
        );
      }
      await run(
        investments.planRecordEvent(
          eventId: eventId,
          cashId: cashId,
          investmentTransactionId: transactionId,
          holdingId: holdingId,
          accountId: _account,
          securityId: security,
          date: date,
          type: type,
          quantityDecimal: quantityDecimal,
          priceDecimal: priceDecimal,
          currency: 'USD',
          cashMinor: cashMinor,
          cashKind: cashKind,
          feeMinor: feeMinor,
          taxMinor: taxMinor,
          eventType: eventType,
          createsHolding: true,
        ),
      );
      return _Recorded(
        holdingId: holdingId,
        securityId: security,
        eventId: eventId,
        cashId: cashId,
        transactionId: transactionId,
      );
    }

    test('a buy writes one event, one cash posting and the holding', () async {
      final r = await record(feeMinor: 100, taxMinor: 50);

      final event = await vault.database.customSelect(
        'SELECT event_type, date FROM financial_events WHERE id = ?',
        variables: [Variable(r.eventId)],
      ).getSingle();
      expect(event.data['event_type'], 'investment');
      expect(event.data['date'], '2026-10-13');

      final cash = await vault.database.customSelect(
        'SELECT account_id, amount_minor, currency, kind FROM transactions '
        'WHERE id = ?',
        variables: [Variable(r.cashId)],
      ).getSingle();
      expect(cash.data['account_id'], _account);
      expect(cash.data['amount_minor'], -1000);
      expect(cash.data['currency'], 'USD');
      // A buy is not spending: the projection maps expense, fee, refund and
      // income only (SPEC 4.4, 6.5).
      expect(cash.data['kind'], 'transfer');

      final investment = await vault.database.customSelect(
        'SELECT type, quantity_decimal, price_decimal, fee_minor, tax_minor, '
        'source FROM investment_transactions WHERE id = ?',
        variables: [Variable(r.transactionId)],
      ).getSingle();
      expect(investment.data['type'], 'buy');
      expect(investment.data['quantity_decimal'], '10');
      expect(investment.data['price_decimal'], '1.00');
      expect(investment.data['fee_minor'], 100);
      expect(investment.data['tax_minor'], 50);
      expect(investment.data['source'], 'manual');

      final holding = await vault.database.customSelect(
        'SELECT account_id, security_id, cost_method FROM holdings '
        'WHERE id = ? AND deleted_at IS NULL',
        variables: [Variable(r.holdingId)],
      ).getSingle();
      expect(holding.data['account_id'], _account);
      expect(holding.data['security_id'], r.securityId);
      expect(holding.data['cost_method'], 'average');

      final logs = await vault.database.customSelect(
        'SELECT count(*) AS n FROM change_log WHERE entity_id IN (?, ?, ?, ?)',
        variables: [
          Variable(r.eventId),
          Variable(r.cashId),
          Variable(r.transactionId),
          Variable(r.holdingId),
        ],
      ).getSingle();
      expect(logs.data['n'], 4);
    });

    test('a sell adds the proceeds and a dividend adds income', () async {
      final sale = await record(
        type: 'sell',
        quantityDecimal: '4',
        priceDecimal: '25.00',
        cashMinor: 9850,
        cashKind: 'saleProceeds',
      );
      final dividend = await record(
        type: 'dividend',
        quantityDecimal: null,
        priceDecimal: null,
        cashMinor: 4250,
        cashKind: 'income',
        taxMinor: 750,
        eventType: 'income',
        date: '2026-10-20',
      );

      final saleCash = await vault.database.customSelect(
        'SELECT amount_minor, kind FROM transactions WHERE id = ?',
        variables: [Variable(sale.cashId)],
      ).getSingle();
      expect(saleCash.data['amount_minor'], 9850);
      expect(saleCash.data['kind'], 'saleProceeds');

      final dividendCash = await vault.database.customSelect(
        'SELECT amount_minor, kind FROM transactions WHERE id = ?',
        variables: [Variable(dividend.cashId)],
      ).getSingle();
      expect(dividendCash.data['amount_minor'], 4250);
      expect(dividendCash.data['kind'], 'income');

      final events = await vault.database.customSelect(
        'SELECT event_type FROM financial_events WHERE id IN (?, ?) '
        'ORDER BY date',
        variables: [Variable(sale.eventId), Variable(dividend.eventId)],
      ).get();
      expect(events.first.data['event_type'], 'investment');
      expect(events.last.data['event_type'], 'income');

      final investment = await vault.database.customSelect(
        'SELECT type, quantity_decimal, tax_minor FROM investment_transactions '
        'WHERE id = ?',
        variables: [Variable(dividend.transactionId)],
      ).getSingle();
      expect(investment.data['type'], 'dividend');
      expect(investment.data['quantity_decimal'], isNull);
      expect(investment.data['tax_minor'], 750);
    });

    test('a second event on one holding keeps one holding row', () async {
      final first = await record();
      await run(
        investments.planRecordEvent(
          eventId: _id(nextId++),
          cashId: _id(nextId++),
          investmentTransactionId: _id(nextId++),
          holdingId: first.holdingId,
          accountId: _account,
          securityId: first.securityId,
          date: '2026-10-14',
          type: 'buy',
          quantityDecimal: '5',
          priceDecimal: '1.00',
          currency: 'USD',
          cashMinor: -500,
          cashKind: 'transfer',
        ),
      );

      final holdings = await vault.database.customSelect(
        'SELECT count(*) AS n FROM holdings '
        'WHERE security_id = ? AND deleted_at IS NULL',
        variables: [Variable(first.securityId)],
      ).getSingle();
      expect(holdings.data['n'], 1);
      final transactions = await vault.database.customSelect(
        'SELECT count(*) AS n FROM investment_transactions '
        'WHERE holding_id = ? AND deleted_at IS NULL',
        variables: [Variable(first.holdingId)],
      ).getSingle();
      expect(transactions.data['n'], 2);
    });

    test('a buy with a positive cash amount is a programmer error', () {
      expect(
        () => investments.planRecordEvent(
          eventId: 'e',
          cashId: 'c',
          investmentTransactionId: 't',
          holdingId: 'h',
          accountId: _account,
          securityId: 's',
          date: '2026-10-13',
          type: 'buy',
          quantityDecimal: '1',
          priceDecimal: '1.00',
          currency: 'USD',
          cashMinor: 100,
          cashKind: 'transfer',
        ),
        throwsArgumentError,
      );
    });

    test('an unknown event type is a programmer error', () {
      expect(
        () => investments.planRecordEvent(
          eventId: 'e',
          cashId: 'c',
          investmentTransactionId: 't',
          holdingId: 'h',
          accountId: _account,
          securityId: 's',
          date: '2026-10-13',
          type: 'vest',
          quantityDecimal: '1',
          currency: 'USD',
          cashMinor: 0,
          cashKind: 'transfer',
        ),
        throwsArgumentError,
      );
    });
  });
}

/// The ids one recorded event wrote.
final class _Recorded {
  const _Recorded({
    required this.holdingId,
    required this.securityId,
    required this.eventId,
    required this.cashId,
    required this.transactionId,
  });

  final String holdingId;
  final String securityId;
  final String eventId;
  final String cashId;
  final String transactionId;
}
