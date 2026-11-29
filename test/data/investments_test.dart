// SPEC 9.4; DECISIONS `CLOSED-G03`: the investment reads and writes.
//
// A security, its holding, one buy and one position checkpoint round-trip
// through a real in-memory vault. A repeated source identity writes one row.

import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/write_plan.dart';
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
}
