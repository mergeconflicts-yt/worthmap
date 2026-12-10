// P4-23 (SPEC 14, SPEC 17.1 Phase 4; flows F20-E; DECISIONS `CLOSED-G11`):
// the interrupted restore on a device.
//
// Runs on a simulator or emulator. For each durable step of the switch it
// stops the switch as a process kill would. The startup reconcile then runs
// and the test proves that one complete generation opens: the old one before
// the pointer switch, the new one after it. A rename alone is not evidence
// (`CLOSED-G11`), so every step is exercised here and not only on a desktop
// test.
import 'dart:io';
import 'dart:typed_data';

import 'package:contour/data/backup/restore.dart';
import 'package:contour/data/backup/snapshot_writer.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/keys/keys.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

const String _checking = '00000000-0000-7000-8000-0000000000a1';
const String _later = '00000000-0000-7000-8000-0000000000a2';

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

/// One complete generation at [path]: it opens and passes its check.
int _accountsAt(String path) {
  final handle = sqlite.sqlite3.open(path, mode: sqlite.OpenMode.readOnly);
  try {
    final integrity = handle.select('PRAGMA integrity_check;');
    expect(integrity.first.values.first, 'ok');
    expect(handle.select('PRAGMA foreign_key_check;'), isEmpty);
    final count = handle.select(
      'SELECT COUNT(*) AS n FROM accounts WHERE deleted_at IS NULL',
    );
    return count.first.values.first! as int;
  } finally {
    handle.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final step in RestoreSwitchStep.values) {
    // journalWritten, previousDeleted, activeRenamed and sidecarsDeleted
    // stop before the pointer switch: the old generation is selected.
    // stagedRenamed and verified stop after it: the new one is selected.
    final afterSwitch = step.index >= RestoreSwitchStep.stagedRenamed.index;

    testWidgets('an interruption at ${step.name} keeps one generation', (
      tester,
    ) async {
      final root = await Directory.systemTemp.createTemp('contour-f20e-');
      addTearDown(() async {
        if (root.existsSync()) {
          await root.delete(recursive: true);
        }
      });

      final recovery = Directory('${root.path}/recovery');
      final dbPath = '${root.path}/vault.sqlite';
      final keys = InMemoryKeyStore()..writeRecoveryKey(_key(7));
      final vault = await Vault.open(
        path: dbPath,
        cipher: const UnverifiedOpenCipher(),
        keySource: () => 'ff' * 32,
        dbEpochFactory: () => '00000000-0000-7000-8000-0000000000e1',
      );

      // The old generation holds two accounts; the snapshot holds one.
      await vault.database.customStatement(
        "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
      );
      await _addAccount(vault, _checking, 'Checking');
      final file = await SnapshotWriter(
        db: vault.database,
        directory: recovery,
        keyStore: keys,
        clockUtc: () => DateTime.utc(2026, 12, 11, 9),
        newLabel: () => 'snap-f20e',
      ).write();
      await _addAccount(vault, _later, 'Later');

      final restorer = SnapshotRestorer(
        dbPath: dbPath,
        directory: recovery,
        keyStore: keys,
        newEpoch: () => '00000000-0000-7000-8000-0000000000e2',
        onSwitchStep: (current) async {
          if (current == step) {
            throw RestoreInterruption(current);
          }
        },
      );
      final preview = await restorer.prepare(file.label);

      await expectLater(
        restorer.apply(preview, closeActive: () => vault.close()),
        throwsA(
          isA<RestoreInterruption>().having(
            (RestoreInterruption e) => e.step,
            'step',
            step,
          ),
        ),
      );

      // The next start reconciles the interrupted switch and removes the
      // plaintext staged copy.
      await reconcileInterruptedRestore(
        dbPath,
        stagingDirectory: restoreStagingDirectory(recovery),
      );
      expect(File('$dbPath$restoreJournalSuffix').existsSync(), isFalse);
      expect(restoreStagingDirectory(recovery).listSync(), isEmpty);

      expect(_accountsAt(dbPath), afterSwitch ? 1 : 2);

      // The old generation survives only after the pointer switch, and it
      // is complete, never partial.
      expect(File('$dbPath.previous').existsSync(), afterSwitch);
      if (afterSwitch) {
        expect(_accountsAt('$dbPath.previous'), 2);
      }

      final reopened = await Vault.open(
        path: dbPath,
        cipher: const UnverifiedOpenCipher(),
        keySource: () => 'ff' * 32,
        dbEpochFactory: () => 'unused',
      );
      try {
        final rows = await reopened.database
            .customSelect(
              'SELECT id FROM accounts WHERE deleted_at IS NULL ORDER BY id',
            )
            .get();
        expect(rows.length, afterSwitch ? 1 : 2);
        expect(rows.first.data['id'], _checking);
      } finally {
        await reopened.close();
      }
    });
  }
}
