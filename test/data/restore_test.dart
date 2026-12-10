// P4-22 (SPEC 14; SYSTEM_DESIGN 13.2; DECISIONS `CLOSED-G11`): the local
// restore over a real vault.
//
// A validated snapshot replaces the active file. Cancel keeps the active
// data. A wrong key, damage and an unsupported schema never touch it. The
// restored database gets a fresh epoch, optional networking off, no pending
// job and no automatic import resume.

import 'dart:io';
import 'dart:typed_data';

import 'package:contour/data/backup/restore.dart';
import 'package:contour/data/backup/snapshot_container.dart';
import 'package:contour/data/backup/snapshot_writer.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/keys/keys.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

VaultKey _key(int seed) {
  final bytes = Uint8List(VaultKey.byteLength);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = (seed + i) & 0xff;
  }
  return VaultKey.fromBytes(bytes);
}

Future<void> _addAccount(Vault vault, String id, String name) async {
  await vault.database.customStatement(
    'INSERT INTO accounts (id, created_at, updated_at, deleted_at, revision, '
    'name, type, currency, institution, is_liability, is_liquid, '
    'include_in_net_worth, archived) '
    "VALUES ('$id', 0, 0, NULL, 1, '$name', 'bank', 'USD', NULL, 0, 1, 1, 0)",
  );
}

void main() {
  late Directory root;
  late Directory recovery;
  late String dbPath;
  late Vault vault;
  late InMemoryKeyStore keys;
  var labels = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('contour-restore-');
    recovery = Directory('${root.path}/recovery');
    dbPath = '${root.path}/vault.sqlite';
    keys = InMemoryKeyStore()..writeRecoveryKey(_key(7));
    labels = 0;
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
      // A test may already have closed the vault for a restore.
    }
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  SnapshotWriter writer() => SnapshotWriter(
        db: vault.database,
        directory: recovery,
        keyStore: keys,
        clockUtc: () => DateTime.utc(2026, 12, 2, 9),
        newLabel: () {
          labels += 1;
          return 'snap-$labels';
        },
      );

  SnapshotRestorer restorer() => SnapshotRestorer(
        dbPath: dbPath,
        directory: recovery,
        keyStore: keys,
        newEpoch: () => '00000000-0000-7000-8000-0000000000e2',
      );

  Future<SnapshotFile> makeSnapshot() async => writer().write();

  test('a validated snapshot replaces the active database', () async {
    await vault.database.customStatement(
      'UPDATE db_state SET network_enabled = 1, network_policy_epoch = 5',
    );
    final file = await makeSnapshot();
    await _addAccount(vault, '00000000-0000-7000-8000-0000000000a2', 'Changed');

    final preview = await restorer().prepare(file.label);
    expect(preview.label, file.label);
    expect(preview.accountCount, 1);
    expect(preview.paymentCount, 0);

    await restorer().apply(
      preview,
      closeActive: () => vault.close(),
    );

    final reopened = await Vault.open(
      path: dbPath,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => 'unused',
    );
    try {
      final row = await reopened.database
          .customSelect(
            'SELECT name FROM accounts WHERE id = '
            "'00000000-0000-7000-8000-0000000000a1'",
          )
          .getSingle();
      expect(row.data['name'], 'Checking');
      final count = await reopened.database
          .customSelect(
            'SELECT COUNT(*) AS n FROM accounts',
          )
          .getSingle();
      expect(count.data['n'], 1);

      final state = await reopened.database
          .customSelect(
            'SELECT db_epoch, network_enabled, network_policy_epoch '
            'FROM db_state WHERE singleton = 1',
          )
          .getSingle();
      expect(state.data['db_epoch'], '00000000-0000-7000-8000-0000000000e2');
      expect(state.data['network_enabled'], 0);
      expect(state.data['network_policy_epoch'], 6);
    } finally {
      await reopened.close();
    }
  });

  test('cancel keeps the active database', () async {
    final file = await makeSnapshot();
    final preview = await restorer().prepare(file.label);
    await _addAccount(vault, '00000000-0000-7000-8000-0000000000a2', 'Changed');

    await restorer().discard(preview);

    final count = await vault.database
        .customSelect(
          'SELECT COUNT(*) AS n FROM accounts',
        )
        .getSingle();
    expect(count.data['n'], 2);
    expect(File(dbPath).existsSync(), isTrue);
  });

  test('a wrong key never touches the active database', () async {
    final file = await makeSnapshot();
    keys.writeRecoveryKey(_key(9));

    await expectLater(
      restorer().prepare(file.label),
      throwsA(
        isA<RestoreException>().having(
          (RestoreException e) => e.error,
          'error',
          RestoreError.wrongKeyOrDamaged,
        ),
      ),
    );

    final row = await vault.database
        .customSelect(
          'SELECT name FROM accounts WHERE id = '
          "'00000000-0000-7000-8000-0000000000a1'",
        )
        .getSingle();
    expect(row.data['name'], 'Checking');
  });

  test('a damaged container never touches the active database', () async {
    final file = await makeSnapshot();
    final container = File('${recovery.path}/${file.label}$snapshotSuffix');
    final bytes = await container.readAsBytes();
    await container.writeAsBytes(bytes.sublist(0, bytes.length - 4));

    await expectLater(
      restorer().prepare(file.label),
      throwsA(
        isA<RestoreException>().having(
          (RestoreException e) => e.error,
          'error',
          RestoreError.wrongKeyOrDamaged,
        ),
      ),
    );
  });

  test('a newer schema is refused', () async {
    final file = await makeSnapshot();
    final container = File('${recovery.path}/${file.label}$snapshotSuffix');
    final plain = await openSnapshot(
      container: await container.readAsBytes(),
      key: SecretKey(_key(7).bytes),
    );
    final staged = File('${root.path}/newer.sqlite');
    await staged.writeAsBytes(plain);
    final handle = sqlite.sqlite3.open(staged.path);
    handle.execute('UPDATE db_state SET schema_version = 999');
    handle.close();
    final sealed = await sealSnapshot(
      plaintext: await staged.readAsBytes(),
      key: SecretKey(_key(7).bytes),
      label: file.label,
    );
    await container.writeAsBytes(sealed);

    await expectLater(
      restorer().prepare(file.label),
      throwsA(
        isA<RestoreException>().having(
          (RestoreException e) => e.error,
          'error',
          RestoreError.unsupportedSchema,
        ),
      ),
    );

    // The refused copy is a plaintext database; it must not stay.
    expect(Directory('${recovery.path}/restore').listSync(), isEmpty);
  });

  test('a non-database container is refused', () async {
    final sealed = await sealSnapshot(
      plaintext: <int>[1, 2, 3, 4],
      key: SecretKey(_key(7).bytes),
      label: 'snap-bad',
    );
    await recovery.create(recursive: true);
    await File('${recovery.path}/snap-bad$snapshotSuffix').writeAsBytes(sealed);

    await expectLater(
      restorer().prepare('snap-bad'),
      throwsA(
        isA<RestoreException>().having(
          (RestoreException e) => e.error,
          'error',
          RestoreError.notADatabase,
        ),
      ),
    );
  });

  test('pending work is cancelled and an import needs its source', () async {
    await vault.database.customStatement(
      'INSERT INTO local_jobs (id, kind, db_epoch, priority, state) '
      "VALUES ('job-1', 'projection', 'e1', 1, 'running')",
    );
    await vault.database.customStatement(
      'INSERT INTO operation_intents (operation_id, command_type, '
      'payload_digest, payload_version, submitted_at, state) '
      "VALUES ('op-1', 'payment.save', ?, 1, 0, 'submitted')",
      <Object?>[Uint8List(32)],
    );
    await vault.database.customStatement(
      'INSERT INTO import_parse_configs (id, parser_id, parser_version, '
      'identity_version, config_version, config_json, content_digest) '
      "VALUES ('cfg-1', 'pdf', 1, 1, 1, '{}', ?)",
      <Object?>[Uint8List(32)],
    );
    await vault.database.customStatement(
      'INSERT INTO import_batches (id, parse_config_id, source, parser_id, '
      'parser_version, created_at, status, payload_schema_version) '
      "VALUES ('batch-1', 'cfg-1', 'localFile', 'pdf', 1, 0, 'parsing', 1)",
    );

    final file = await makeSnapshot();
    await vault.database.customStatement(
      "UPDATE local_jobs SET state = 'running' WHERE id = 'job-1'",
    );
    final preview = await restorer().prepare(file.label);
    await restorer().apply(preview, closeActive: () => vault.close());

    final reopened = await Vault.open(
      path: dbPath,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => 'unused',
    );
    try {
      final job = await reopened.database
          .customSelect(
            "SELECT state FROM local_jobs WHERE id = 'job-1'",
          )
          .getSingle();
      expect(job.data['state'], 'cancelled');
      final intent = await reopened.database
          .customSelect(
            "SELECT state FROM operation_intents WHERE operation_id = 'op-1'",
          )
          .getSingle();
      expect(intent.data['state'], 'cancelled');
      final batch = await reopened.database
          .customSelect(
            "SELECT status FROM import_batches WHERE id = 'batch-1'",
          )
          .getSingle();
      expect(batch.data['status'], 'sourceNeeded');
    } finally {
      await reopened.close();
    }
  });

  test('an interrupted switch restores the previous file', () async {
    final folder = await Directory.systemTemp.createTemp('contour-journal-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/vault.sqlite';

    await _journalCase(folder, path, active: false, previous: true);

    expect(await File(path).readAsString(), 'previous');
    expect(File('$path.previous').existsSync(), isFalse);
    expect(File('$path$restoreJournalSuffix').existsSync(), isFalse);
  });

  test('an interrupted switch keeps an active file', () async {
    final folder = await Directory.systemTemp.createTemp('contour-journal-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/vault.sqlite';

    await _journalCase(folder, path, active: true, previous: true);

    expect(await File(path).readAsString(), 'active');
    expect(File('$path.previous').existsSync(), isTrue);
    expect(File('$path$restoreJournalSuffix').existsSync(), isFalse);
  });

  test('startup removes an abandoned staged copy', () async {
    final folder = await Directory.systemTemp.createTemp('contour-staging-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/vault.sqlite';
    await File(path).writeAsString('active');
    final staging = Directory('${folder.path}/recovery/restore');
    await staging.create(recursive: true);
    await File('${staging.path}/snap-1.sqlite').writeAsString('plain');

    await reconcileInterruptedRestore(path, stagingDirectory: staging);

    expect(staging.existsSync(), isTrue);
    expect(staging.listSync(), isEmpty);
    expect(await File(path).readAsString(), 'active');
  });

  test('a missing snapshot is a typed outcome', () async {
    await expectLater(
      restorer().prepare('snap-none'),
      throwsA(
        isA<RestoreException>().having(
          (RestoreException e) => e.error,
          'error',
          RestoreError.snapshotMissing,
        ),
      ),
    );
  });
}

Future<void> _journalCase(
  Directory root,
  String dbPath, {
  required bool active,
  required bool previous,
}) async {
  if (active) {
    await File(dbPath).writeAsString('active');
  }
  if (previous) {
    await File('$dbPath.previous').writeAsString('previous');
  }
  await File('$dbPath$restoreJournalSuffix').writeAsString('1');
  await reconcileInterruptedRestore(dbPath);
}
