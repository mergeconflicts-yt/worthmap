// P4-22 (SPEC 14; SCREENS X83; DECISIONS `CLOSED-G11`): the recovery screen's
// data port and its debug composition.
//
// The screen never opens a file or a database. The gateway lists the sealed
// snapshots, writes one, stages a chosen snapshot and switches to it after
// confirmation. All failures are typed and carry no detail.
library;

import 'dart:io';
import 'dart:math';

import '../data/backup/restore.dart';
import '../data/backup/snapshot_store.dart';
import '../data/backup/snapshot_writer.dart';
import '../data/db/db.dart';
import '../data/keys/keys.dart';
import 'recovery_schedule.dart';

/// One published snapshot, as X83 shows it.
final class RecoverySnapshot {
  const RecoverySnapshot({
    required this.label,
    required this.createdAt,
    required this.bytes,
  });

  final String label;
  final DateTime createdAt;
  final int bytes;
}

/// The X83 read.
final class RecoveryView {
  const RecoveryView({
    required this.snapshots,
    required this.weekly,
  });

  /// Newest first.
  final List<RecoverySnapshot> snapshots;

  /// The stored weekly choice.
  final bool weekly;

  RecoverySnapshot? get latest => snapshots.isEmpty ? null : snapshots.first;
}

/// What a restore replaces, for the confirmation sheet.
final class RecoveryPreview {
  const RecoveryPreview({
    required this.label,
    required this.createdAt,
    required this.bytes,
    required this.accountCount,
    required this.paymentCount,
  });

  final String label;
  final DateTime createdAt;
  final int bytes;
  final int accountCount;
  final int paymentCount;

  RestorePreview get _data => RestorePreview(
        label: label,
        bytes: bytes,
        createdAtMs: createdAt.millisecondsSinceEpoch,
        accountCount: accountCount,
        paymentCount: paymentCount,
      );
}

/// Why a recovery action did not complete. No detail, so nothing leaks.
enum RecoveryFailure {
  keyAbsent,
  spaceShort,
  captureFailed,
  invalidSnapshot,
  unsupportedSchema,
  stagingFailed,
  switchFailed,
  missing,
  unavailable,
}

/// The X83 port.
abstract interface class RecoveryGateway {
  /// The snapshot list, or null when recovery is unavailable.
  Future<RecoveryView?> load();

  /// Writes one snapshot and keeps the eight newest. Null on success.
  Future<RecoveryFailure?> makeSnapshot();

  /// Opens and stages one snapshot. Only a staging copy is written.
  Future<(RecoveryPreview?, RecoveryFailure?)> prepareRestore(String label);

  /// Switches to the staged snapshot after confirmation.
  Future<RecoveryFailure?> applyRestore(RecoveryPreview preview);

  /// Removes the staging copy after Cancel.
  Future<void> cancelRestore(RecoveryPreview preview);

  /// Stores the weekly choice.
  Future<void> setWeekly(bool value);
}

/// The release default until the vault composition supplies recovery.
final class UnavailableRecoveryGateway implements RecoveryGateway {
  const UnavailableRecoveryGateway();

  @override
  Future<RecoveryView?> load() async => null;

  @override
  Future<RecoveryFailure?> makeSnapshot() async => RecoveryFailure.unavailable;

  @override
  Future<(RecoveryPreview?, RecoveryFailure?)> prepareRestore(
    String label,
  ) async =>
      (null, RecoveryFailure.unavailable);

  @override
  Future<RecoveryFailure?> applyRestore(RecoveryPreview preview) async =>
      RecoveryFailure.unavailable;

  @override
  Future<void> cancelRestore(RecoveryPreview preview) async {}

  @override
  Future<void> setWeekly(bool value) async {}
}

/// The SQL composition of the recovery screen.
final class SqlRecoveryGateway implements RecoveryGateway {
  SqlRecoveryGateway({
    required this.db,
    required this.dbPath,
    required this.directory,
    required this.keyStore,
    required this.clockUtc,
    required this.newId,
    required this.closeActive,
    this.freeBytes,
    this.flushKeyStore,
    RecoveryScheduleStore? schedule,
  }) : schedule = schedule ?? RecoveryScheduleStore.at(directory.parent.path);

  final AppDatabase db;
  final String dbPath;
  final Directory directory;
  final KeyStore keyStore;
  final DateTime Function() clockUtc;
  final String Function() newId;

  /// Quiesces writers and closes the active database. It runs only after the
  /// staged snapshot passed validation.
  final Future<void> Function() closeActive;

  final Future<int?> Function()? freeBytes;

  /// Flushes a newly written recovery key before the snapshot needs it.
  final Future<void> Function()? flushKeyStore;
  final RecoveryScheduleStore schedule;

  SnapshotStore get _store => SnapshotStore(directory: directory);

  @override
  Future<RecoveryView?> load() async {
    try {
      final files = await _store.list();
      return RecoveryView(
        snapshots: <RecoverySnapshot>[
          for (final file in files)
            RecoverySnapshot(
              label: file.label,
              createdAt: DateTime.fromMillisecondsSinceEpoch(file.createdAtMs),
              bytes: file.bytes,
            ),
        ],
        weekly: schedule.readWeekly(),
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<RecoveryFailure?> makeSnapshot() async {
    try {
      await ensureRecoveryKey();
      final writer = SnapshotWriter(
        db: db,
        directory: directory,
        keyStore: keyStore,
        clockUtc: clockUtc,
        newLabel: () => 'snap-${newId()}',
        freeBytes: freeBytes,
      );
      await writer.write();
      try {
        await _store.enforceRetention();
      } on Object {
        // The snapshot is published; a failed cleanup keeps the others.
      }
      return null;
    } on SnapshotWriteException catch (error) {
      return _mapWrite(error.error);
    } on Object {
      return RecoveryFailure.captureFailed;
    }
  }

  @override
  Future<(RecoveryPreview?, RecoveryFailure?)> prepareRestore(
    String label,
  ) async {
    try {
      final preview = await _restorer.prepare(label);
      return (
        RecoveryPreview(
          label: preview.label,
          createdAt: DateTime.fromMillisecondsSinceEpoch(preview.createdAtMs),
          bytes: preview.bytes,
          accountCount: preview.accountCount,
          paymentCount: preview.paymentCount,
        ),
        null,
      );
    } on RestoreException catch (error) {
      return (null, _mapRestore(error.error));
    } on Object {
      return (null, RecoveryFailure.invalidSnapshot);
    }
  }

  @override
  Future<RecoveryFailure?> applyRestore(RecoveryPreview preview) async {
    try {
      await _restorer.apply(preview._data, closeActive: closeActive);
      return null;
    } on RestoreException catch (error) {
      return _mapRestore(error.error);
    } on Object {
      return RecoveryFailure.switchFailed;
    }
  }

  @override
  Future<void> cancelRestore(RecoveryPreview preview) =>
      _restorer.discard(preview._data);

  @override
  Future<void> setWeekly(bool value) => schedule.writeWeekly(value);

  SnapshotRestorer get _restorer => SnapshotRestorer(
        dbPath: dbPath,
        directory: directory,
        keyStore: keyStore,
        newEpoch: newId,
        freeBytes: freeBytes,
      );

  /// A recovery key is created at the first snapshot. It is independent of
  /// the database key and never leaves the device (SYSTEM_DESIGN 12.1).
  Future<void> ensureRecoveryKey() async {
    try {
      keyStore.readRecoveryKey();
      return;
    } on KeyStoreError catch (error) {
      if (error.code != KeyStoreErrorCode.absent) {
        rethrow;
      }
    }
    keyStore.writeRecoveryKey(generateVaultKey(Random.secure()));
    await flushKeyStore?.call();
  }

  static RecoveryFailure _mapWrite(SnapshotWriteError error) => switch (error) {
        SnapshotWriteError.keyAbsent => RecoveryFailure.keyAbsent,
        SnapshotWriteError.spaceShort => RecoveryFailure.spaceShort,
        SnapshotWriteError.captureFailed => RecoveryFailure.captureFailed,
        SnapshotWriteError.validateFailed => RecoveryFailure.invalidSnapshot,
        SnapshotWriteError.publishFailed => RecoveryFailure.invalidSnapshot,
      };

  static RecoveryFailure _mapRestore(RestoreError error) => switch (error) {
        RestoreError.keyAbsent => RecoveryFailure.keyAbsent,
        RestoreError.snapshotMissing => RecoveryFailure.missing,
        RestoreError.wrongKeyOrDamaged => RecoveryFailure.invalidSnapshot,
        RestoreError.tooLarge => RecoveryFailure.invalidSnapshot,
        RestoreError.notADatabase => RecoveryFailure.invalidSnapshot,
        RestoreError.unsupportedSchema => RecoveryFailure.unsupportedSchema,
        RestoreError.invalidDatabase => RecoveryFailure.invalidSnapshot,
        RestoreError.stagingFailed => RecoveryFailure.stagingFailed,
        RestoreError.switchFailed => RecoveryFailure.switchFailed,
      };
}
