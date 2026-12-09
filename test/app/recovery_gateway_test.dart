// P4-22 (SPEC 14; SCREENS X83; DECISIONS `CLOSED-G11`): the recovery gateway.
//
// The first snapshot creates the independent recovery key. The list, the
// weekly choice and the restore all pass through one port with typed
// failures.

import 'dart:io';

import 'package:contour/app/recovery_gateway.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/keys/keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late String dbPath;
  late Vault vault;
  late InMemoryKeyStore keys;
  var ids = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('contour-gateway-');
    dbPath = '${root.path}/vault.sqlite';
    keys = InMemoryKeyStore();
    ids = 0;
    vault = await Vault.open(
      path: dbPath,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-0000000000e1',
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES ('00000000-0000-7000-8000-0000000000a1', 0, 0, NULL, 1, "
      "'Checking', 'bank', 'USD', NULL, 0, 1, 1, 0)",
    );
  });

  tearDown(() async {
    try {
      await vault.close();
    } on Object {
      // A restore test already closed the vault.
    }
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  SqlRecoveryGateway gateway({Future<void> Function()? close}) {
    return SqlRecoveryGateway(
      db: vault.database,
      dbPath: dbPath,
      directory: Directory('${root.path}/recovery'),
      keyStore: keys,
      clockUtc: () => DateTime.utc(2026, 12, 2, 9),
      newId: () {
        ids += 1;
        return '00000000-0000-7000-8000-00000000000$ids';
      },
      closeActive: close ?? vault.close,
    );
  }

  test('the first snapshot creates the recovery key', () async {
    expect(
      () => keys.readRecoveryKey(),
      throwsA(isA<KeyStoreError>()),
    );

    final result = await gateway().makeSnapshot();

    expect(result, isNull);
    expect(keys.readRecoveryKey().bytes.length, VaultKey.byteLength);
  });

  test('the view lists the snapshot and the weekly choice', () async {
    await gateway().makeSnapshot();
    await gateway().setWeekly(true);

    final view = await gateway().load();

    expect(view, isNotNull);
    expect(view!.snapshots.length, 1);
    expect(view.snapshots.first.label, startsWith('snap-'));
    expect(view.weekly, isTrue);
  });

  test('a staged snapshot replaces the file after confirmation', () async {
    final first = await gateway().makeSnapshot();
    expect(first, isNull);
    final view = await gateway().load();
    final label = view!.snapshots.first.label;

    await vault.database.customStatement(
      'INSERT INTO accounts (id, created_at, updated_at, deleted_at, '
      'revision, name, type, currency, institution, is_liability, is_liquid, '
      'include_in_net_worth, archived) '
      "VALUES ('00000000-0000-7000-8000-0000000000a2', 0, 0, NULL, 1, "
      "'Second', 'bank', 'USD', NULL, 0, 1, 1, 0)",
    );

    final (preview, failure) = await gateway().prepareRestore(label);
    expect(failure, isNull);
    expect(preview, isNotNull);

    final result = await gateway().applyRestore(preview!);
    expect(result, isNull);

    final reopened = await Vault.open(
      path: dbPath,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => 'unused',
    );
    try {
      final count = await reopened.database
          .customSelect('SELECT COUNT(*) AS n FROM accounts')
          .getSingle();
      expect(count.data['n'], 1);
    } finally {
      await reopened.close();
    }
  });

  test('a missing snapshot is a typed failure', () async {
    await gateway().makeSnapshot();
    final (preview, failure) = await gateway().prepareRestore('snap-none');

    expect(preview, isNull);
    expect(failure, RecoveryFailure.missing);
  });
}
