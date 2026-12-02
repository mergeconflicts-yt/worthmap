// P4-22 (SPEC 14; SYSTEM_DESIGN 13.1; DECISIONS `CLOSED-G11`): the snapshot
// writer over a real vault.
//
// A written snapshot opens with the recovery key and holds a SQLite database.
// No recovery key publishes nothing. A short volume publishes nothing. The
// staging copy never stays behind.

import 'dart:io';
import 'dart:typed_data';

import 'package:contour/data/backup/snapshot_container.dart';
import 'package:contour/data/backup/snapshot_writer.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/keys/keys.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

VaultKey _key(int seed) {
  final bytes = Uint8List(VaultKey.byteLength);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = (seed + i) & 0xff;
  }
  return VaultKey.fromBytes(bytes);
}

void main() {
  late Vault vault;
  late Directory directory;
  late InMemoryKeyStore keys;
  var labels = 0;

  setUp(() async {
    vault = await Vault.openInMemory(
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
    directory = await Directory.systemTemp.createTemp('contour-snap-');
    keys = InMemoryKeyStore();
    labels = 0;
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
    await vault.close();
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  SnapshotWriter writer({Future<int?> Function()? free}) => SnapshotWriter(
        db: vault.database,
        directory: directory,
        keyStore: keys,
        clockUtc: () => DateTime.utc(2026, 12, 2, 9),
        newLabel: () {
          labels += 1;
          return 'snap-$labels';
        },
        freeBytes: free,
      );

  test('a snapshot is published, sealed and holds the data', () async {
    keys.writeRecoveryKey(_key(7));

    final file = await writer().write();

    expect(file.label, 'snap-1');
    expect(file.bytes, greaterThan(0));
    final container = File('${directory.path}/snap-1$snapshotSuffix');
    expect(container.existsSync(), isTrue);
    expect(snapshotLabel(await container.readAsBytes()), 'snap-1');

    final plain = await openSnapshot(
      container: await container.readAsBytes(),
      key: SecretKey(keys.readRecoveryKey().bytes),
    );
    expect(plain.sublist(0, 15), 'SQLite format 3'.codeUnits);

    // The staging copy is gone in every path.
    expect(
      directory
          .listSync()
          .where((FileSystemEntity e) => e.path.contains('.part')),
      isEmpty,
    );
  });

  test('no recovery key publishes nothing', () async {
    await expectLater(
      writer().write(),
      throwsA(
        isA<SnapshotWriteException>().having(
          (SnapshotWriteException e) => e.error,
          'error',
          SnapshotWriteError.keyAbsent,
        ),
      ),
    );
    expect(
      directory
          .listSync()
          .where((FileSystemEntity e) => e.path.endsWith(snapshotSuffix)),
      isEmpty,
    );
  });

  test('a short volume publishes nothing', () async {
    keys.writeRecoveryKey(_key(7));
    await expectLater(
      writer(free: () async => 1).write(),
      throwsA(
        isA<SnapshotWriteException>().having(
          (SnapshotWriteException e) => e.error,
          'error',
          SnapshotWriteError.spaceShort,
        ),
      ),
    );
    expect(
      directory
          .listSync()
          .where((FileSystemEntity e) => e.path.endsWith(snapshotSuffix)),
      isEmpty,
    );
  });

  test('a second snapshot gets its own label and container', () async {
    keys.writeRecoveryKey(_key(7));
    final first = await writer().write();
    final second = await writer().write();

    expect(first.label, 'snap-1');
    expect(second.label, 'snap-2');
    expect(
      directory
          .listSync()
          .where((FileSystemEntity e) => e.path.endsWith(snapshotSuffix))
          .length,
      2,
    );
  });

  test('the copy is a valid database', () async {
    keys.writeRecoveryKey(_key(7));
    await writer().write();

    final container = File('${directory.path}/snap-1$snapshotSuffix');
    final plain = await openSnapshot(
      container: await container.readAsBytes(),
      key: SecretKey(keys.readRecoveryKey().bytes),
    );
    final copy = File('${directory.path}/verify.sqlite');
    await copy.writeAsBytes(plain, flush: true);
    final reopened = await Vault.open(
      path: copy.path,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000002',
    );
    final rows =
        await reopened.database.customSelect('SELECT name FROM accounts').get();
    expect(rows.single.data['name'], 'Checking');
    await reopened.close();
  });
}
