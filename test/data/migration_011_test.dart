// P4-09: schema version 11 adds the shares-from-work records (version 12 adds the sector) (SPEC 9.5).
//
// A fresh vault creates the reference body and migrations 6-12 in one
// transaction. A version 10 vault upgrades in place and keeps its accounts.
// A grant, its schedule and its events are authored rows: a confirmed event
// needs the shares received, a duplicate grant date is refused and a hard
// delete is refused.

import 'package:contour/data/db/db.dart';
import 'package:contour/data/db/migrations/v006_classification.dart';
import 'package:contour/data/db/migrations/v007_budgets.dart';
import 'package:contour/data/db/migrations/v008_repeating.dart';
import 'package:contour/data/db/migrations/v009_categories.dart';
import 'package:contour/data/db/migrations/v010_valuation_rules.dart';
import 'package:contour/data/db/schema/reference_schema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

const String _epoch = '00000000-0000-7000-8000-000000000001';
const String _account = '00000000-0000-7000-8000-0000000000a1';
const String _security = '00000000-0000-7000-8000-0000000000b1';
const String _grant = '00000000-0000-7000-8000-0000000000c1';
const String _schedule = '00000000-0000-7000-8000-0000000000d1';
const String _event = '00000000-0000-7000-8000-0000000000e1';

Database _versionTenDatabase() {
  final raw = sqlite3.openInMemory();
  for (final statement in splitSqlStatements(referenceSchemaSql)) {
    raw.execute(statement);
  }
  for (final statement in splitSqlStatements(migrationV6Sql)) {
    raw.execute(statement);
  }
  for (final statement in splitSqlStatements(migrationV7Sql)) {
    raw.execute(statement);
  }
  for (final statement in splitSqlStatements(migrationV8Sql)) {
    raw.execute(statement);
  }
  for (final statement in splitSqlStatements(migrationV9Sql)) {
    raw.execute(statement);
  }
  for (final statement in splitSqlStatements(migrationV10Sql)) {
    raw.execute(statement);
  }
  raw.execute(
    'INSERT INTO db_state (singleton, db_epoch, commit_sequence, '
    'schema_version, network_policy_epoch, network_enabled, read_revision) '
    'VALUES (1, ?, 0, 10, 0, 0, 0)',
    [_epoch],
  );
  return raw;
}

Set<String> _tables(Database raw) => <String>{
      for (final row in raw.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        row['name'] as String,
    };

void _seedAccountAndSecurity(Database raw) {
  raw.execute(
    'INSERT INTO currencies (code, minor_digits) VALUES (?, 2)',
    ['USD'],
  );
  raw.execute(
    'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
    'revision, name, type, currency, institution, is_liability, '
    'is_liquid, include_in_net_worth, archived) '
    "VALUES (?, 1, 1, NULL, 1, 'Employer plan', 'equityplan', 'USD', "
    "'NVIDIA', 0, 0, 1, 0)",
    [_account],
  );
  raw.execute(
    'INSERT INTO securities (id, created_at, updated_at, deleted_at, '
    'revision, symbol, exchange, name, currency, type, asset_class, '
    "public_instrument_id) VALUES (?, 1, 1, NULL, 1, 'NVDA', 'Nasdaq', "
    "'NVIDIA Corporation', 'USD', 'stock', 'stocks', NULL)",
    [_security],
  );
}

void _seedGrant(Database raw) {
  raw.execute(
    'INSERT INTO equity_grants (id, created_at, updated_at, deleted_at, '
    'revision, account_id, employer, security_id, type, grant_date, '
    'total_shares_decimal) VALUES (?, 1, 1, NULL, 1, ?, ?, ?, ?, ?, ?)',
    [_grant, _account, 'NVIDIA', _security, 'rsu', '2023-02-15', '240'],
  );
  raw.execute(
    'INSERT INTO vest_schedules (id, created_at, updated_at, deleted_at, '
    'revision, grant_id, rrule, shares_per_event_decimal, first_date, '
    'last_date, tax_withholding_method) '
    "VALUES (?, 1, 1, NULL, 1, ?, ?, ?, ?, NULL, 'sellToCover')",
    [
      _schedule,
      _grant,
      'FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15',
      '20',
      '2023-05-15',
    ],
  );
}

void main() {
  test('a fresh vault creates the current version with the three tables', () {
    final raw = sqlite3.openInMemory();
    try {
      createFreshVault(raw, dbEpoch: _epoch);
      final state = raw.select('SELECT schema_version FROM db_state').first;
      expect(state['schema_version'], 12);
      expect(
        _tables(raw),
        containsAll(<String>[
          'equity_grants',
          'vest_schedules',
          'vest_events',
        ]),
      );
    } finally {
      raw.close();
    }
  });

  test('a version 10 vault upgrades in place and keeps its accounts', () {
    final raw = _versionTenDatabase();
    try {
      _seedAccountAndSecurity(raw);
      expect(_tables(raw), isNot(contains('equity_grants')));

      final version = verifyExistingVault(raw);

      expect(version, 12);
      expect(_tables(raw), contains('equity_grants'));
      final kept = raw.select(
        'SELECT name, currency FROM accounts WHERE id = ?',
        [_account],
      ).first;
      expect(kept['name'], 'Employer plan');
      expect(kept['currency'], 'USD');
      expect(
        raw
            .select('SELECT schema_version FROM db_state')
            .first['schema_version'],
        12,
      );
    } finally {
      raw.close();
    }
  });

  test('a schedule holds the method only and a grant is one row', () {
    final raw = sqlite3.openInMemory();
    try {
      createFreshVault(raw, dbEpoch: _epoch);
      _seedAccountAndSecurity(raw);
      _seedGrant(raw);

      final stored = raw.select(
        'SELECT rrule, shares_per_event_decimal, tax_withholding_method '
        'FROM vest_schedules WHERE id = ?',
        [_schedule],
      ).first;
      expect(stored['shares_per_event_decimal'], '20');
      expect(stored['tax_withholding_method'], 'sellToCover');

      expect(
        () => raw.execute(
          'INSERT INTO vest_schedules (id, created_at, updated_at, '
          'deleted_at, revision, grant_id, rrule, shares_per_event_decimal, '
          'first_date, last_date, tax_withholding_method) '
          "VALUES (?, 1, 1, NULL, 1, ?, 'FREQ=YEARLY', '0', '2024-01-01', "
          "NULL, 'unknown')",
          ['00000000-0000-7000-8000-0000000000d2', _grant],
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => raw.execute('DELETE FROM equity_grants WHERE id = ?', [_grant]),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => raw.execute(
          'UPDATE vest_schedules SET shares_per_event_decimal = ?, '
          'revision = 1 WHERE id = ?',
          ['40', _schedule],
        ),
        throwsA(isA<SqliteException>()),
      );
    } finally {
      raw.close();
    }
  });

  test('a confirmed event needs the shares received', () {
    final raw = sqlite3.openInMemory();
    try {
      createFreshVault(raw, dbEpoch: _epoch);
      _seedAccountAndSecurity(raw);
      _seedGrant(raw);
      raw.execute(
        'INSERT INTO vest_events (id, created_at, updated_at, deleted_at, '
        'revision, grant_id, date, shares_expected_decimal, '
        'shares_received_decimal, shares_sold_for_tax_decimal, '
        'tax_withheld_minor, currency, status) '
        "VALUES (?, 1, 1, NULL, 1, ?, '2026-11-15', '20', NULL, NULL, "
        "NULL, 'USD', 'upcoming')",
        [_event, _grant],
      );

      expect(
        () => raw.execute(
          'UPDATE vest_events SET status = ?, revision = revision + 1 '
          'WHERE id = ?',
          ['confirmed', _event],
        ),
        throwsA(isA<SqliteException>()),
      );
      raw.execute(
        'UPDATE vest_events SET status = ?, shares_received_decimal = ?, '
        'shares_sold_for_tax_decimal = ?, tax_withheld_minor = ?, '
        'revision = revision + 1 WHERE id = ?',
        ['confirmed', '12', '8', 296000, _event],
      );
      final stored = raw.select(
        'SELECT status, shares_received_decimal, shares_sold_for_tax_decimal, '
        'tax_withheld_minor FROM vest_events WHERE id = ?',
        [_event],
      ).first;
      expect(stored['status'], 'confirmed');
      expect(stored['shares_received_decimal'], '12');
      expect(stored['tax_withheld_minor'], 296000);

      expect(
        () => raw.execute(
          'INSERT INTO vest_events (id, created_at, updated_at, deleted_at, '
          'revision, grant_id, date, shares_expected_decimal, '
          'shares_received_decimal, shares_sold_for_tax_decimal, '
          'tax_withheld_minor, currency, status) '
          "VALUES (?, 1, 1, NULL, 1, ?, '2026-11-15', '20', NULL, NULL, "
          "NULL, 'USD', 'upcoming')",
          ['00000000-0000-7000-8000-0000000000e2', _grant],
        ),
        throwsA(isA<SqliteException>()),
      );
    } finally {
      raw.close();
    }
  });
}
