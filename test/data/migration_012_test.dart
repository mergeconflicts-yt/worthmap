// P4-13: schema version 12 adds the optional sector of a security
// (SPEC 6.7, DESIGN 6.7 HoldingsCard).
//
// A fresh vault creates the reference body and migrations 6-12 in one
// transaction. A version 11 vault upgrades in place, keeps its securities and
// leaves the sector Missing (NULL), never a guessed class. A blank sector is
// refused.

import 'package:contour/data/db/db.dart';
import 'package:contour/data/db/migrations/v006_classification.dart';
import 'package:contour/data/db/migrations/v007_budgets.dart';
import 'package:contour/data/db/migrations/v008_repeating.dart';
import 'package:contour/data/db/migrations/v009_categories.dart';
import 'package:contour/data/db/migrations/v010_valuation_rules.dart';
import 'package:contour/data/db/migrations/v011_equity_grants.dart';
import 'package:contour/data/db/schema/reference_schema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

const String _epoch = '00000000-0000-7000-8000-000000000001';
const String _security = '00000000-0000-7000-8000-0000000000b1';

Database _versionElevenDatabase() {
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
  for (final statement in splitSqlStatements(migrationV11Sql)) {
    raw.execute(statement);
  }
  raw.execute(
    'INSERT INTO db_state (singleton, db_epoch, commit_sequence, '
    'schema_version, network_policy_epoch, network_enabled, read_revision) '
    'VALUES (1, ?, 0, 11, 0, 0, 0)',
    [_epoch],
  );
  return raw;
}

void _seedSecurity(Database raw) {
  raw.execute(
    'INSERT INTO currencies (code, minor_digits) VALUES (?, 2)',
    ['USD'],
  );
  raw.execute(
    'INSERT INTO securities (id, created_at, updated_at, deleted_at, '
    'revision, symbol, exchange, name, currency, type, asset_class, '
    "public_instrument_id) VALUES (?, 1, 1, NULL, 1, 'NVDA', 'US', "
    "'NVIDIA Corporation', 'USD', 'stock', 'stocks', NULL)",
    [_security],
  );
}

void main() {
  test('a fresh vault creates version 12 with the sector column', () {
    final raw = sqlite3.openInMemory();
    try {
      createFreshVault(raw, dbEpoch: _epoch);
      expect(
        raw
            .select('SELECT schema_version FROM db_state')
            .first['schema_version'],
        12,
      );
      expect(
        raw.select('PRAGMA table_info(securities)').map(
              (row) => row['name'],
            ),
        contains('sector'),
      );
    } finally {
      raw.close();
    }
  });

  test('a version 11 vault upgrades and keeps the sector Missing', () {
    final raw = _versionElevenDatabase();
    try {
      _seedSecurity(raw);
      final version = verifyExistingVault(raw);

      expect(version, 12);
      final kept = raw.select(
        'SELECT symbol, sector FROM securities WHERE id = ?',
        [_security],
      ).first;
      expect(kept['symbol'], 'NVDA');
      expect(kept['sector'], isNull);
    } finally {
      raw.close();
    }
  });

  test('a recorded sector is stored and a blank one is refused', () {
    final raw = sqlite3.openInMemory();
    try {
      createFreshVault(raw, dbEpoch: _epoch);
      _seedSecurity(raw);

      raw.execute(
        'UPDATE securities SET sector = ?, revision = revision + 1 '
        'WHERE id = ?',
        ['Technology', _security],
      );
      expect(
        raw.select(
          'SELECT sector FROM securities WHERE id = ?',
          [_security],
        ).first['sector'],
        'Technology',
      );

      expect(
        () => raw.execute(
          'UPDATE securities SET sector = ?, revision = revision + 1 '
          'WHERE id = ?',
          ['', _security],
        ),
        throwsA(isA<SqliteException>()),
      );
    } finally {
      raw.close();
    }
  });
}
