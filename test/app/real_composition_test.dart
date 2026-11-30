// DEV-REAL-SIMULATOR-APP: the real entry starts empty and keeps rows.
//
// The vault is the same debug file vault the demo uses (PF-01: no cipher
// build yet). The real composition must not seed the demo rows.
import 'dart:io';

import 'package:contour/app/composition/app_composition.dart';
import 'package:contour/data/db/db.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a fresh real vault is empty and reopens with its rows',
    () async {
      final directory = await Directory.systemTemp.createTemp('contour-real');
      addTearDown(() async {
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      });
      final path = '${directory.path}/vault.sqlite';

      late Vault first;
      await AppComposition.build(
        dbPath: path,
        keySource: _testKeySource,
        newId: _nextId,
        seed: false,
        syntheticSamples: false,
        gallery: null,
        onVault: (Vault vault) => first = vault,
      );
      expect(await _count(first, 'accounts'), 0);
      // The real composition inserts the main currency row before any read
      // (SPEC 4.4). No other demo row exists.
      expect(await _count(first, 'currencies'), 1);
      expect(await _count(first, 'transactions'), 0);

      await first.database.customStatement(
        'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
        'revision, name, type, currency, is_liability, is_liquid, '
        'include_in_net_worth, ownership_percent_decimal) '
        "VALUES ('0190a000-0000-7000-8000-000000000001', 0, 0, NULL, 1, "
        "'Test', 'bank', 'USD', 0, 1, 1, '100')",
      );
      await first.close();

      // A second start reopens the same file. No seed runs.
      late Vault second;
      await AppComposition.build(
        dbPath: path,
        keySource: _testKeySource,
        newId: _nextId,
        seed: false,
        syntheticSamples: false,
        gallery: null,
        onVault: (Vault vault) => second = vault,
      );
      expect(await _count(second, 'accounts'), 1);
      await second.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'a real vault carries the chosen main currency',
    () async {
      final directory = await Directory.systemTemp.createTemp('contour-eur');
      addTearDown(() async {
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      });
      late Vault vault;
      await AppComposition.build(
        dbPath: '${directory.path}/vault.sqlite',
        keySource: _testKeySource,
        newId: _nextId,
        seed: false,
        syntheticSamples: false,
        gallery: null,
        mainCurrency: 'EUR',
        onVault: (Vault opened) => vault = opened,
      );
      final rows = await vault.database
          .customSelect('SELECT code, minor_digits FROM currencies')
          .get();
      expect(rows, hasLength(1));
      expect(rows.first.data['code'], 'EUR');
      expect(rows.first.data['minor_digits'], 2);
      await vault.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

Future<int> _count(Vault vault, String table) async {
  final row = await vault.database
      .customSelect('SELECT COUNT(*) AS n FROM $table')
      .getSingle();
  return row.data['n'] as int;
}

var _ids = 0;
String _nextId() {
  _ids += 1;
  return '0190a000-0000-7000-8000-${_ids.toRadixString(16).padLeft(12, '0')}';
}

/// A fixed 32-byte key for the test vault. Top-level, so the isolate setup
/// closure captures no test context.
const String _testKey =
    '1111111111111111111111111111111111111111111111111111111111111111';

String _testKeySource() => _testKey;
