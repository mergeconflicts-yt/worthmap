// P4-09 (SPEC 9.5; DATABASE_DESIGN 4.11): shares-from-work reads and writes.
//
// A grant names its account and security. A schedule holds the RRULE, the
// shares per event and the tax method only. An event stays Expected until a
// confirmation records the shares received, the shares sold for tax and the
// withholding. A second event on the same date is refused; a write bumps the
// revision.

import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/equity.dart';
import 'package:contour/data/repositories/write_plan.dart';
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _receipt = '00000000-0000-7000-8000-0000000000f0';
const String _account = '00000000-0000-7000-8000-0000000000a1';
const String _security = '00000000-0000-7000-8000-0000000000a0';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late EquityRepository equity;
  var nextId = 700;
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
    equity = EquityRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, '
      'is_liquid, include_in_net_worth, archived) '
      "VALUES (?, 1, 1, NULL, 1, 'Employer plan', 'equityplan', 'USD', "
      "'NVIDIA', 0, 0, 1, 0)",
      [_account],
    );
    await vault.database.customStatement(
      'INSERT INTO securities (id, created_at, updated_at, deleted_at, '
      'revision, symbol, exchange, name, currency, type, asset_class, '
      'public_instrument_id) VALUES (?, 1, 1, NULL, 1, ?, ?, ?, ?, ?, ?, '
      'NULL)',
      [
        _security,
        'NVDA',
        'Nasdaq',
        'NVIDIA Corporation',
        'USD',
        'stock',
        'stocks',
      ],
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

  Future<void> run(WritePlan plan) async {
    final operation = _id(90 + nextId++);
    await commands.prepare(
      operationId: operation,
      commandType: 'equity.seed',
      draftId: _id(90 + nextId++),
      formType: 'equity',
      payloadJson: '{"v":1}',
      payloadVersion: 1,
      codecVersion: 1,
      schemaVersion: 1,
    );
    nowMs += 1000;
    await commands.execute(
      operationId: operation,
      changes: plan.changes,
      effects: plan.apply,
      resultJson: '{}',
    );
  }

  Future<String> seedGrant() async {
    final grantId = _id(nextId++);
    await run(
      equity.planCreateGrant(
        id: grantId,
        accountId: _account,
        employer: 'NVIDIA',
        securityId: _security,
        type: 'rsu',
        grantDate: '2023-02-15',
        totalSharesDecimal: '240',
      ),
    );
    await run(
      equity.planCreateSchedule(
        id: _id(nextId++),
        grantId: grantId,
        rrule: 'FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15',
        sharesPerEventDecimal: '20',
        firstDate: '2023-05-15',
        taxWithholdingMethod: 'sellToCover',
      ),
    );
    return grantId;
  }

  test('a grant, its schedule and its events round-trip', () async {
    final grantId = await seedGrant();
    await run(
      equity.planCreateEvent(
        id: _id(nextId++),
        grantId: grantId,
        date: '2026-11-15',
        sharesExpectedDecimal: '20',
        currency: 'USD',
      ),
    );

    final grants = await equity.grants();
    expect(grants, hasLength(1));
    expect(grants.single.symbol, 'NVDA');
    expect(grants.single.accountName, 'Employer plan');
    expect(grants.single.totalSharesDecimal, '240');

    final schedules = await equity.schedulesFor(grantId);
    expect(schedules, hasLength(1));
    expect(schedules.single.sharesPerEventDecimal, '20');
    expect(schedules.single.taxWithholdingMethod, 'sellToCover');

    final events = await equity.eventsFor(grantId);
    expect(events, hasLength(1));
    expect(events.single.status, 'upcoming');
    expect(events.single.date, '2026-11-15');
    expect(events.single.sharesReceivedDecimal, isNull);
  });

  test('generation marks each passed slot once', () async {
    final grantId = await seedGrant();
    final grant = (await equity.grants()).single;
    final schedule = (await equity.schedulesFor(grantId)).single;
    final today = LocalDate(2024, 1, 1);

    final plans = equity.planPassedEvents(
      grant: grant,
      schedule: schedule,
      events: const <VestEventRow>[],
      today: today,
      newId: () => _id(nextId++),
    );
    expect(plans, hasLength(3));
    for (final plan in plans) {
      await run(plan);
    }

    final events = await equity.eventsFor(grantId);
    expect(events, hasLength(3));
    expect(events.every((event) => event.status == 'toConfirm'), isTrue);

    final again = equity.planPassedEvents(
      grant: grant,
      schedule: schedule,
      events: await equity.eventsFor(grantId),
      today: today,
      newId: () => _id(nextId++),
    );
    expect(again, isEmpty);
  });

  test('a passed date is created as toConfirm', () async {
    final grantId = await seedGrant();
    await run(
      equity.planCreateEvent(
        id: _id(nextId++),
        grantId: grantId,
        date: '2026-08-15',
        sharesExpectedDecimal: '20',
        currency: 'USD',
        status: 'toConfirm',
      ),
    );

    final event = await equity.eventOn(grantId, '2026-08-15');
    expect(event, isNotNull);
    expect(event!.status, 'toConfirm');
    expect(event.isConfirmed, isFalse);
  });

  test('a confirmation records the net shares and the withholding', () async {
    final grantId = await seedGrant();
    final eventId = _id(nextId++);
    await run(
      equity.planCreateEvent(
        id: eventId,
        grantId: grantId,
        date: '2026-11-15',
        sharesExpectedDecimal: '20',
        currency: 'USD',
      ),
    );

    await run(
      equity.planConfirmEvent(
        id: eventId,
        grantId: grantId,
        date: '2026-11-15',
        sharesReceivedDecimal: '12',
        sharesSoldForTaxDecimal: '8',
        taxWithheldMinor: 296000,
      ),
    );

    final event = await equity.eventOn(grantId, '2026-11-15');
    expect(event, isNotNull);
    expect(event!.status, 'confirmed');
    expect(event.sharesReceivedDecimal, '12');
    expect(event.sharesSoldForTaxDecimal, '8');
    expect(event.taxWithheldMinor, 296000);

    // A second confirmation of the same event writes nothing.
    await expectLater(
      run(
        equity.planConfirmEvent(
          id: eventId,
          grantId: grantId,
          date: '2026-11-15',
          sharesReceivedDecimal: '12',
        ),
      ),
      throwsA(anything),
    );
  });

  test('one event per grant and date', () async {
    final grantId = await seedGrant();
    await run(
      equity.planCreateEvent(
        id: _id(nextId++),
        grantId: grantId,
        date: '2026-11-15',
        sharesExpectedDecimal: '20',
        currency: 'USD',
      ),
    );

    await expectLater(
      run(
        equity.planCreateEvent(
          id: _id(nextId++),
          grantId: grantId,
          date: '2026-11-15',
          sharesExpectedDecimal: '20',
          currency: 'USD',
        ),
      ),
      throwsA(anything),
    );
  });

  test('a bad grant type, tax method or share count is refused', () async {
    expect(
      () => equity.planCreateGrant(
        id: _id(nextId++),
        accountId: _account,
        employer: 'NVIDIA',
        securityId: _security,
        type: 'bonus',
        grantDate: '2023-02-15',
        totalSharesDecimal: '240',
      ),
      throwsArgumentError,
    );
    final grantId = await seedGrant();
    expect(
      () => equity.planCreateSchedule(
        id: _id(nextId++),
        grantId: grantId,
        rrule: 'FREQ=YEARLY',
        sharesPerEventDecimal: '20',
        firstDate: '2026-01-01',
        taxWithholdingMethod: 'withhold',
      ),
      throwsArgumentError,
    );
    expect(
      () => equity.planCreateEvent(
        id: _id(nextId++),
        grantId: grantId,
        date: '2026-11-15',
        sharesExpectedDecimal: '0',
        currency: 'USD',
      ),
      throwsArgumentError,
    );
  });

  test('sold shares never exceed the shares received', () async {
    final grantId = await seedGrant();
    expect(
      () => equity.planConfirmEvent(
        id: _id(nextId++),
        grantId: grantId,
        date: '2026-11-15',
        sharesReceivedDecimal: '12',
        sharesSoldForTaxDecimal: '13',
        taxWithheldMinor: 100,
      ),
      throwsArgumentError,
    );
    expect(
      () => equity.planConfirmEvent(
        id: _id(nextId++),
        grantId: grantId,
        date: '2026-11-15',
        sharesReceivedDecimal: '12',
        sharesSoldForTaxDecimal: null,
        taxWithheldMinor: 100,
      ),
      throwsArgumentError,
    );
  });
}
