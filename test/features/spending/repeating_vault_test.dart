// C02 (SPEC 5.3, 5.5; F09; DECISIONS `C02-KIND`): the schedule write.
//
// The editor writes the kind it shows. An expense schedule keeps the
// `subscription` word that Home counts as a monthly out; a salary is an
// `income` schedule, so the money-out reads skip it and the cash flow read
// treats it as money in. A saved schedule still writes no payment (F09-A).

import 'package:contour/app/repeating_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/data/repositories/categories.dart';
import 'package:contour/data/repositories/occurrences.dart';
import 'package:contour/data/repositories/schedules.dart';
import 'package:contour/features/spending/repeating_models.dart';
import 'package:flutter_test/flutter_test.dart';

const String _account = '00000000-0000-7000-8000-0000000000a1';

String _uuid(String prefix, int n) =>
    '00000000-0000-7000-8000-$prefix${n.toString().padLeft(11, '0')}';

void main() {
  late Vault vault;
  late CommandRepository commands;
  late ScheduleRepository schedules;
  late SqlRepeatingGateway gateway;
  var nowMs = 1700000000000;
  var operation = 0;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    DateTime clock() => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true);
    commands = CommandRepository(
      db: vault.database,
      clockUtc: clock,
      newOperationId: () {
        operation += 1;
        return _uuid('d', operation);
      },
    );
    schedules = ScheduleRepository(
      db: vault.database,
      clockUtc: clock,
      newId: () => _uuid('c', 1),
    );
    gateway = SqlRepeatingGateway(
      schedules: schedules,
      occurrences: OccurrenceRepository(db: vault.database, clockUtc: clock),
      categories: CategoryRepository(db: vault.database, clockUtc: clock),
      accounts: AccountRepository(db: vault.database, clockUtc: clock),
      commands: commands,
      today: () => LocalDate(2026, 11, 22),
      newOperationId: () {
        operation += 1;
        return _uuid('d', operation);
      },
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES (?, ?, ?, NULL, 1, 'Checking', 'bank', 'USD', NULL, 0, 1, 1, 0)",
      [_account, nowMs, nowMs],
    );
  });

  tearDown(() async {
    await commands.dispose();
    await vault.close();
  });

  Future<void> save(String name, ScheduleKind kind, int amount) async {
    await gateway.saveSchedule(
      ScheduleDraft(
        name: name,
        amountMinor: amount,
        currencyCode: 'USD',
        frequency: RepeatFrequency.monthly,
        startDate: LocalDate(2026, 12, 25),
        accountId: _account,
        kind: kind,
      ),
    );
  }

  test('a salary schedule stores the income kind', () async {
    await save('Acme salary', ScheduleKind.income, 820000);

    final rows = await schedules.list();
    expect(rows, hasLength(1));
    expect(rows.single.kind, 'income');
    expect(rows.single.name, 'Acme salary');

    final detail = await gateway.loadSchedule(rows.single.id);
    expect(detail!.kind, 'income');
    expect(detail.amountMinor, 820000);
  });

  test('an expense schedule stores the subscription kind', () async {
    await save('Netflix', ScheduleKind.expense, 1799);

    final rows = await schedules.list();
    expect(rows.single.kind, 'subscription');
  });

  test('a saved schedule still writes no payment and no occurrence', () async {
    await save('Acme salary', ScheduleKind.income, 820000);

    final occurrences = await vault.database
        .customSelect('SELECT count(*) AS n FROM scheduled_occurrences')
        .getSingle();
    expect(occurrences.data['n'], 0);
    final payments = await vault.database
        .customSelect('SELECT count(*) AS n FROM transactions')
        .getSingle();
    expect(payments.data['n'], 0);
  });
}
