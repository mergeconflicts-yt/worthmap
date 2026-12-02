// SPEC 6.9; DECISIONS `CLOSED-G10`: the saved month close.
//
// A save writes sequence 1 and the next save writes sequence 2 with a link to
// sequence 1. The older revision never changes. Totals are null exactly when
// the value state is missing.

import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/month_close.dart';
import 'package:contour/data/repositories/write_plan.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

const String _month = '2026-09';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late MonthCloseRepository closes;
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
    closes = MonthCloseRepository(
      db: vault.database,
      clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
  });

  Future<void> run(WritePlan Function(String operationId) buildPlan) async {
    final operation = _id(90 + nextId++);
    final plan = buildPlan(operation);
    await commands.prepare(
      operationId: operation,
      commandType: 'close.save',
      draftId: _id(90 + nextId++),
      formType: 'close',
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

  WritePlan plan({
    required String revisionId,
    String? operationId,
    String month = _month,
    int? assets = 18233200,
    int? liabilities = 515500,
    String? valueState,
    String steps = '{"steps":[]}',
  }) =>
      closes.planSaveClose(
        closeId: _id(1),
        revisionId: revisionId,
        month: month,
        cutoffDate: '2026-09-30',
        currency: 'USD',
        totalAssetsMinor: assets,
        totalLiabilitiesMinor: liabilities,
        valueState: valueState ?? (assets == null ? 'missing' : 'known'),
        coverageJson: '{"accounts":["Checking"]}',
        resultJson: '{"keptMinor":388000}',
        stepsJson: steps,
        operationId: operationId ?? _id(90 + nextId++),
        sourceCommitSequence: 0,
      );

  test('the first save writes sequence 1 with no previous revision', () async {
    await run((String op) => plan(revisionId: _id(10), operationId: op));

    final saved = await closes.latest(_month);
    expect(saved, isNotNull);
    expect(saved!.sequence, 1);
    expect(saved.valueState, 'known');
    expect(saved.totalAssetsMinor, 18233200);
    expect(saved.coverageJson, contains('Checking'));
    expect(await closes.isClosed(_month), isTrue);
  });

  test('a second save adds sequence 2 and links sequence 1', () async {
    await run((String op) => plan(revisionId: _id(10), operationId: op));
    await run(
      (String op) => plan(
        revisionId: _id(11),
        operationId: op,
        assets: 18300000,
        steps: '{"steps":[1]}',
      ),
    );

    final latest = await closes.latest(_month);
    expect(latest!.sequence, 2);
    expect(latest.totalAssetsMinor, 18300000);

    final rows = await vault.database
        .customSelect(
          'SELECT sequence, previous_revision_id FROM close_revisions '
          'ORDER BY sequence',
        )
        .get();
    expect(rows, hasLength(2));
    expect(rows.first.read<int>('sequence'), 1);
    expect(rows.first.readNullable<String>('previous_revision_id'), isNull);
    expect(rows.last.readNullable<String>('previous_revision_id'), _id(10));
  });

  test('the progress row keeps its revision count', () async {
    await run((String op) => plan(revisionId: _id(10), operationId: op));
    await run((String op) => plan(revisionId: _id(11), operationId: op));

    final row = await vault.database.customSelect(
      'SELECT revision FROM month_closes WHERE month = ?',
      variables: const <Variable<Object>>[Variable<String>(_month)],
    ).getSingle();
    expect(row.read<int>('revision'), 2);
  });

  test('a missing close has no totals', () async {
    await run(
      (String op) => plan(
        revisionId: _id(10),
        operationId: op,
        assets: null,
        liabilities: null,
      ),
    );
    final saved = await closes.latest(_month);
    expect(saved!.valueState, 'missing');
    expect(saved.totalAssetsMinor, isNull);
  });

  test('a missing state with totals is refused', () {
    expect(
      () => plan(
        revisionId: _id(10),
        valueState: 'missing',
      ),
      throwsArgumentError,
    );
  });

  test('a known state without totals is refused', () {
    expect(
      () => plan(
        revisionId: _id(10),
        assets: null,
        liabilities: null,
        valueState: 'known',
      ),
      throwsArgumentError,
    );
  });

  test('an unknown month has no close', () async {
    expect(await closes.latest('2026-01'), isNull);
    expect(await closes.isClosed('2026-01'), isFalse);
  });

  test('progress writes once and then advances its revision', () async {
    await run(
      (String op) => closes.planSaveProgress(
        closeId: _id(2),
        month: _month,
        stepsJson: '{"skipped":["inbox"]}',
        expectedRevision: null,
      ),
    );
    final first = await closes.progress(_month);
    expect(first, isNotNull);
    expect(first!.revision, 1);
    expect(first.stepsJson, contains('inbox'));

    await run(
      (String op) => closes.planSaveProgress(
        closeId: first.id,
        month: _month,
        stepsJson: '{"skipped":["inbox","openItems"]}',
        expectedRevision: first.revision,
      ),
    );
    final second = await closes.progress(_month);
    expect(second!.revision, 2);
    expect(second.stepsJson, contains('openItems'));

    // Progress alone never closes the month (CLOSED-G10).
    expect(await closes.isClosed(_month), isFalse);
  });

  test('a stale progress revision writes nothing', () async {
    await run(
      (String op) => closes.planSaveProgress(
        closeId: _id(2),
        month: _month,
        stepsJson: '{"skipped":["inbox"]}',
        expectedRevision: null,
      ),
    );
    final first = await closes.progress(_month);

    await expectLater(
      run(
        (String op) => closes.planSaveProgress(
          closeId: first!.id,
          month: _month,
          stepsJson: '{"skipped":[]}',
          expectedRevision: first.revision + 5,
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect((await closes.progress(_month))!.stepsJson, contains('inbox'));
  });

  test('a close pins the evidence rows it consumed', () async {
    await run(
      (String op) => closes.planSaveProgress(
        closeId: _id(2),
        month: _month,
        stepsJson: '{"skipped":[]}',
        expectedRevision: null,
      ),
    );
    final found = await closes.latestChangeLogId(_id(2));
    expect(found, isNotNull);
    final pin = found!;

    final revision = _id(11);
    await run(
      (String op) => closes.planSaveClose(
        closeId: _id(2),
        revisionId: revision,
        month: _month,
        cutoffDate: '2026-09-30',
        currency: 'USD',
        totalAssetsMinor: 18233200,
        totalLiabilitiesMinor: 515500,
        valueState: 'known',
        coverageJson: '{}',
        resultJson: '{}',
        stepsJson: '{"skipped":[]}',
        operationId: op,
        sourceCommitSequence: 0,
        pins: <int>[pin],
      ),
    );

    expect(await closes.pinsFor(revision), <int>[pin]);

    // A later revision pins its own evidence; the first pins do not change.
    final next = _id(12);
    await run(
      (String op) => closes.planSaveClose(
        closeId: _id(2),
        revisionId: next,
        month: _month,
        cutoffDate: '2026-09-30',
        currency: 'USD',
        totalAssetsMinor: 18233200,
        totalLiabilitiesMinor: 515500,
        valueState: 'known',
        coverageJson: '{}',
        resultJson: '{}',
        stepsJson: '{"skipped":[]}',
        operationId: op,
        sourceCommitSequence: 0,
      ),
    );
    expect(await closes.pinsFor(revision), <int>[pin]);
    expect(await closes.pinsFor(next), isEmpty);
  });
}
