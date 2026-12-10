// P4-22 (SPEC 14; SYSTEM_DESIGN 13.2; DATABASE_DESIGN 10; DECISIONS
// `CLOSED-G11`): the local restore.
//
// Order: open the sealed container, validate the database, stage a complete
// generation, prepare its epoch and policy, then switch the active file.
// Nothing touches the active database before the switch, and a failure
// before the switch keeps it (`CLOSED-G11`: restore replaces; it never
// merges).
//
// The restored database is opened with a fresh epoch. Pending jobs and
// receipt-less intents are cancelled, an incomplete import becomes
// sourceNeeded, and optional networking is forced off before activation.
// No row is merged and no value leaves the phone.
library;

import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../db/migration.dart';
import '../keys/keys.dart';
import 'snapshot_container.dart';
import 'snapshot_writer.dart';

/// Why a snapshot was not restored. No detail, so nothing leaks.
enum RestoreError {
  /// No recovery key is stored.
  keyAbsent,

  /// The named snapshot is not in the recovery directory.
  snapshotMissing,

  /// The container did not open: a wrong key or a damaged file.
  wrongKeyOrDamaged,

  /// The container is above the supported size.
  tooLarge,

  /// The plaintext is not a SQLite database.
  notADatabase,

  /// The database schema is newer than this build supports.
  unsupportedSchema,

  /// The database failed its integrity, foreign-key or state check.
  invalidDatabase,

  /// The staged copy could not be written.
  stagingFailed,

  /// The active file could not be switched, so it was put back.
  switchFailed,
}

class RestoreException implements Exception {
  const RestoreException(this.error);

  final RestoreError error;

  @override
  String toString() => 'RestoreException(${error.name})';
}

/// What a restore will replace. It holds counts and structural values only,
/// never a merchant, an account name or an amount.
final class RestorePreview {
  const RestorePreview({
    required this.label,
    required this.bytes,
    required this.createdAtMs,
    required this.accountCount,
    required this.paymentCount,
  });

  final String label;

  /// The container size on disk.
  final int bytes;
  final int createdAtMs;

  /// Active accounts in the snapshot (not deleted).
  final int accountCount;

  /// Recorded payments in the snapshot.
  final int paymentCount;
}

/// The journal of one switch. Its presence means a restore did not finish.
const String restoreJournalSuffix = '.restore-journal';

/// The restorer's staging folder inside the private recovery directory.
///
/// One layout for the restorer and for the startup cleanup. A stopped switch
/// leaves a plaintext database here (`RESTORE-FAULT-SEAM`).
Directory restoreStagingDirectory(Directory recoveryDirectory) =>
    Directory('${recoveryDirectory.path}/restore');

/// A durable point in the switch. F20-E uses it to stop the switch where a
/// process kill would. A release path names no step.
enum RestoreSwitchStep {
  /// The journal file exists; the active file is still the old generation.
  journalWritten,

  /// A previous recovery file, if any, is gone.
  previousDeleted,

  /// The active file is renamed to the previous recovery name.
  activeRenamed,

  /// The sidecars of the active path are gone.
  sidecarsDeleted,

  /// The staged generation now holds the active path.
  stagedRenamed,

  /// The new active file passed its integrity check.
  verified,
}

/// Stops a switch at a step, as a process kill would. It is not a restore
/// error: the switch does not roll back and the journal stays.
final class RestoreInterruption implements Exception {
  const RestoreInterruption(this.step);

  final RestoreSwitchStep step;

  @override
  String toString() => 'RestoreInterruption(${step.name})';
}

/// Reconciles a switch that stopped before it finished.
///
/// Called before the vault opens. When the active file is absent and the
/// previous file exists, the previous file goes back. The journal is removed
/// in every path; no content is read and nothing is logged.
///
/// [stagingDirectory] is the restorer's private staging folder. A stopped
/// switch leaves a plaintext staged copy there, and that copy is never
/// needed again because `prepare` stages a fresh one. A start deletes the
/// files; a failure leaves them for the next start.
Future<void> reconcileInterruptedRestore(
  String dbPath, {
  Directory? stagingDirectory,
}) async {
  final journal = File('$dbPath$restoreJournalSuffix');
  if (journal.existsSync()) {
    final active = File(dbPath);
    final previous = File('$dbPath.previous');
    try {
      if (!active.existsSync() && previous.existsSync()) {
        await previous.rename(dbPath);
      }
      if (journal.existsSync()) {
        await journal.delete();
      }
    } on Object {
      // The journal stays, so the next start tries again.
    }
  }
  if (stagingDirectory != null) {
    try {
      if (stagingDirectory.existsSync()) {
        for (final entity in stagingDirectory.listSync()) {
          if (entity is File) {
            entity.deleteSync();
          }
        }
      }
    } on Object {
      // A leftover staged copy stays; the next prepare deletes it.
    }
  }
}

/// A verified snapshot that is ready to activate.
final class SnapshotRestorer {
  SnapshotRestorer({
    required this.dbPath,
    required this.directory,
    required this.keyStore,
    required this.newEpoch,
    this.freeBytes,
    this.onSwitchStep,
  });

  /// The active database file.
  final String dbPath;

  /// The private recovery directory.
  final Directory directory;
  final KeyStore keyStore;

  /// A fresh UUID v7 for the restored generation (`CLOSED-G11`).
  final String Function() newEpoch;

  /// The free bytes of the volume, or null when it cannot be measured.
  final Future<int?> Function()? freeBytes;

  /// Test only. Called after each durable switch step; a test throws
  /// [RestoreInterruption] to stop the switch as a crash would. A release
  /// path must pass null (DECISIONS `RESTORE-FAULT-SEAM`).
  final Future<void> Function(RestoreSwitchStep step)? onSwitchStep;

  /// The staging directory inside the recovery directory.
  Directory get _stagingDirectory => restoreStagingDirectory(directory);

  /// Opens and validates one snapshot, then stages it. Writes only the
  /// staging copy; the active database is untouched.
  ///
  /// Throws [RestoreException] with a typed reason.
  Future<RestorePreview> prepare(String label) async {
    final SecretKey key;
    try {
      key = SecretKey(keyStore.readRecoveryKey().bytes);
    } on KeyStoreError {
      throw const RestoreException(RestoreError.keyAbsent);
    }

    final container = File('${directory.path}/$label$snapshotSuffix');
    if (!container.existsSync()) {
      throw const RestoreException(RestoreError.snapshotMissing);
    }
    if (await container.length() > maxSnapshotBytes + 1024) {
      throw const RestoreException(RestoreError.tooLarge);
    }

    final List<int> plain;
    try {
      plain = await openSnapshot(
        container: await container.readAsBytes(),
        key: key,
      );
    } on SnapshotOpenException {
      throw const RestoreException(RestoreError.wrongKeyOrDamaged);
    }
    if (plain.length > maxSnapshotBytes) {
      throw const RestoreException(RestoreError.tooLarge);
    }
    if (!_isSqlite(plain)) {
      throw const RestoreException(RestoreError.notADatabase);
    }

    final staged = _stagedFile(label);
    await _stagingDirectory.create(recursive: true);
    await _clearStaging();
    try {
      await staged.writeAsBytes(plain, flush: true);
    } on Object {
      await _deleteQuietly(staged);
      throw const RestoreException(RestoreError.stagingFailed);
    }

    final free = await freeBytes?.call();
    final active = File(dbPath);
    final needed =
        (active.existsSync() ? active.lengthSync() : 0) + plain.length;
    if (free != null && free < needed) {
      await _deleteQuietly(staged);
      throw const RestoreException(RestoreError.stagingFailed);
    }

    final _StagedRead read;
    try {
      read = _inspect(staged.path);
    } on RestoreException {
      // A refused copy is a plaintext database. It must not stay.
      await _deleteQuietly(staged);
      rethrow;
    }
    final created = container.statSync().modified.millisecondsSinceEpoch;
    return RestorePreview(
      label: label,
      bytes: await container.length(),
      createdAtMs: created,
      accountCount: read.accountCount,
      paymentCount: read.paymentCount,
    );
  }

  /// Removes a staged copy after Cancel. The active database is untouched.
  Future<void> discard(RestorePreview preview) async {
    await _deleteQuietly(_stagedFile(preview.label));
  }

  /// Prepares the staged generation, closes the active database and switches
  /// the file. [closeActive] must quiesce every writer and close the active
  /// database; it runs only after the staged generation passed validation.
  ///
  /// The previous file is kept until the restored file passes its own check,
  /// then removed. A failure before the switch keeps the active database; a
  /// failure after it puts the previous file back.
  Future<void> apply(
    RestorePreview preview, {
    required Future<void> Function() closeActive,
  }) async {
    final staged = _stagedFile(preview.label);
    if (!staged.existsSync()) {
      throw const RestoreException(RestoreError.stagingFailed);
    }

    _prepareStaged(staged.path);

    final active = File(dbPath);
    final previous = File('$dbPath.previous');
    final journal = File('$dbPath$restoreJournalSuffix');
    try {
      await closeActive();
    } on Object {
      throw const RestoreException(RestoreError.switchFailed);
    }

    try {
      await journal.writeAsString('1', flush: true);
      await _switchStep(RestoreSwitchStep.journalWritten);
      if (previous.existsSync()) {
        await previous.delete();
      }
      await _switchStep(RestoreSwitchStep.previousDeleted);
      if (active.existsSync()) {
        await active.rename(previous.path);
      }
      await _switchStep(RestoreSwitchStep.activeRenamed);
      _deleteSidecars(dbPath);
      await _switchStep(RestoreSwitchStep.sidecarsDeleted);
      await staged.rename(dbPath);
      await _switchStep(RestoreSwitchStep.stagedRenamed);

      final check = _inspect(dbPath);
      if (check.integrity != 'ok') {
        throw const RestoreException(RestoreError.switchFailed);
      }
      await _switchStep(RestoreSwitchStep.verified);
    } on RestoreInterruption {
      // A stopped switch keeps the journal and every file as it is.
      rethrow;
    } on RestoreException {
      await _rollBack(previous);
      rethrow;
    } on Object {
      await _rollBack(previous);
      throw const RestoreException(RestoreError.switchFailed);
    }

    // The restored state opened and passed its check: the previous file is
    // retired after the recovery boundary (`CLOSED-G11`).
    // DECISION-PENDING: X83-RESTORE-PROJECTIONS. The restored disposable
    // projections are the snapshot's; a separate rebuild job is not in this
    // slice.
    await _deleteQuietly(previous);
    await _deleteQuietly(journal);
    await _deleteQuietly(File('$dbPath-wal'));
    await _deleteQuietly(File('$dbPath-shm'));
    await _clearStaging();
  }

  /// Writes the fresh epoch and the forced-off policy into the staged copy.
  void _prepareStaged(String path) {
    sqlite.Database? handle;
    try {
      handle = sqlite.sqlite3.open(path);
      handle.execute('PRAGMA foreign_keys = ON');
      handle.execute('BEGIN IMMEDIATE');
      handle.execute(
        'UPDATE db_state SET db_epoch = ?, network_enabled = 0, '
        'network_policy_epoch = network_policy_epoch + 1 '
        'WHERE singleton = 1',
        <Object?>[newEpoch()],
      );
      handle.execute(
        "UPDATE local_jobs SET state = 'cancelled', lease_owner = NULL, "
        "lease_until = NULL WHERE state IN ('queued', 'running', 'paused')",
      );
      handle.execute(
        "UPDATE operation_intents SET state = 'cancelled', "
        'state_version = state_version + 1 '
        "WHERE state IN ('submitted', 'running') AND operation_id NOT IN "
        '(SELECT operation_id FROM operation_receipts)',
      );
      handle.execute(
        "UPDATE import_batches SET status = 'sourceNeeded' "
        "WHERE status = 'parsing'",
      );
      handle.execute('COMMIT');
    } on Object {
      try {
        handle?.execute('ROLLBACK');
      } on Object {
        // The transaction may not have started; the file is discarded.
      }
      throw const RestoreException(RestoreError.stagingFailed);
    } finally {
      handle?.close();
    }
  }

  /// Opens a database read-only and checks its state, integrity and keys.
  _StagedRead _inspect(String path) {
    sqlite.Database? handle;
    try {
      handle = sqlite.sqlite3.open(path, mode: sqlite.OpenMode.readOnly);
      final state = handle.select(
        'SELECT schema_version FROM db_state WHERE singleton = 1',
      );
      if (state.isEmpty) {
        throw const RestoreException(RestoreError.invalidDatabase);
      }
      final version = state.first.values.first! as int;
      if (version > kCurrentSchemaVersion) {
        throw const RestoreException(RestoreError.unsupportedSchema);
      }
      if (version < kCurrentSchemaVersion) {
        throw const RestoreException(RestoreError.unsupportedSchema);
      }
      final integrity = handle.select('PRAGMA integrity_check;');
      final result = integrity.isEmpty
          ? ''
          : (integrity.first.values.first as String? ?? '');
      if (result != 'ok') {
        throw const RestoreException(RestoreError.invalidDatabase);
      }
      if (handle.select('PRAGMA foreign_key_check;').isNotEmpty) {
        throw const RestoreException(RestoreError.invalidDatabase);
      }
      final accounts = handle.select(
        'SELECT COUNT(*) AS n FROM accounts WHERE deleted_at IS NULL',
      );
      final payments = handle.select('SELECT COUNT(*) AS n FROM transactions');
      return _StagedRead(
        integrity: result,
        accountCount: accounts.first.values.first! as int,
        paymentCount: payments.first.values.first! as int,
      );
    } on RestoreException {
      rethrow;
    } on Object {
      throw const RestoreException(RestoreError.invalidDatabase);
    } finally {
      handle?.close();
    }
  }

  Future<void> _rollBack(File previous) async {
    await _deleteQuietly(File(dbPath));
    _deleteSidecars(dbPath);
    if (previous.existsSync()) {
      try {
        await previous.rename(dbPath);
      } on Object {
        // The previous file stays under its recovery name; startup can find
        // it. No active partial file is left in place.
      }
    }
    await _deleteQuietly(File('$dbPath$restoreJournalSuffix'));
    await _clearStaging();
  }

  /// Runs the fault injector, if a test set one. Nothing happens in release.
  Future<void> _switchStep(RestoreSwitchStep step) async {
    await onSwitchStep?.call(step);
  }

  File _stagedFile(String label) =>
      File('${_stagingDirectory.path}/$label.sqlite');

  Future<void> _clearStaging() async {
    if (!_stagingDirectory.existsSync()) {
      return;
    }
    await for (final entity in _stagingDirectory.list()) {
      if (entity is File) {
        await _deleteQuietly(entity);
      }
    }
  }

  void _deleteSidecars(String path) {
    final wal = File('$path-wal');
    final shm = File('$path-shm');
    if (wal.existsSync()) {
      wal.deleteSync();
    }
    if (shm.existsSync()) {
      shm.deleteSync();
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } on Object {
      // A leftover staging file is never read and the next prepare removes
      // it. No content is logged.
    }
  }

  static bool _isSqlite(List<int> bytes) {
    const header = <int>[
      0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66, // "SQLite f"
      0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00, // "ormat 3\0"
    ];
    if (bytes.length < header.length) {
      return false;
    }
    for (var index = 0; index < header.length; index += 1) {
      if (bytes[index] != header[index]) {
        return false;
      }
    }
    return true;
  }
}

final class _StagedRead {
  const _StagedRead({
    required this.integrity,
    required this.accountCount,
    required this.paymentCount,
  });

  final String integrity;
  final int accountCount;
  final int paymentCount;
}
