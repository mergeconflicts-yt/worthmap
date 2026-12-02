// P4-22 (SPEC 14; SYSTEM_DESIGN 13.1, 13.3; DECISIONS `CLOSED-G11`): the
// snapshot writer.
//
// Order: capture a consistent database copy, validate it, seal it with the
// recovery key, publish it under its label, then verify that the published
// container opens. A failure before the publish leaves the previous snapshot
// as the newest (`CLOSED-G11`: published, not written).
//
// The staging copy is an unencrypted private file for the length of one
// validation and is deleted in every path. The active database is also
// unencrypted until DB-A lands (PF-01), so this adds no new exposure; the
// container itself is always sealed.
library;

import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../db/db.dart';
import '../keys/keys.dart';
import 'snapshot_container.dart';

/// Why a snapshot was not published. No detail, so nothing leaks.
enum SnapshotWriteError {
  /// No recovery key is stored.
  keyAbsent,

  /// The free space is below what the copy and the container need.
  spaceShort,

  /// The consistent copy could not be made.
  captureFailed,

  /// The copy failed its integrity check.
  validateFailed,

  /// The sealed container did not open after the write.
  publishFailed,
}

class SnapshotWriteException implements Exception {
  const SnapshotWriteException(this.error);

  final SnapshotWriteError error;

  @override
  String toString() => 'SnapshotWriteException(${error.name})';
}

/// One verified snapshot in the recovery directory.
final class SnapshotFile {
  const SnapshotFile({
    required this.label,
    required this.bytes,
    required this.createdAtMs,
  });

  /// The generation label, for example `snap-<uuid>`.
  final String label;

  /// The container size on disk.
  final int bytes;
  final int createdAtMs;
}

/// The suffix of a published container.
const String snapshotSuffix = '.ctrs';

/// Writes one private recovery snapshot.
final class SnapshotWriter {
  SnapshotWriter({
    required this.db,
    required this.directory,
    required this.keyStore,
    required this.clockUtc,
    required this.newLabel,
    this.freeBytes,
  });

  final AppDatabase db;

  /// The private recovery directory. Created when absent.
  final Directory directory;
  final KeyStore keyStore;
  final DateTime Function() clockUtc;
  final String Function() newLabel;

  /// The free bytes of the volume, or null when it cannot be measured. The
  /// platform measurement lands with X83; unknown space never blocks a write.
  final Future<int?> Function()? freeBytes;

  /// Writes one snapshot and returns its file.
  ///
  /// Throws [SnapshotWriteException] with a typed reason. Nothing is
  /// published on any failure.
  Future<SnapshotFile> write() async {
    final SecretKey key;
    try {
      key = SecretKey(keyStore.readRecoveryKey().bytes);
    } on KeyStoreError {
      throw const SnapshotWriteException(SnapshotWriteError.keyAbsent);
    }

    final label = newLabel();
    if (!directory.existsSync()) {
      await directory.create(recursive: true);
    }
    final staging = File('${directory.path}/$label.part.sqlite');
    final published = File('${directory.path}/$label$snapshotSuffix');

    try {
      await _capture(staging);
      final copyBytes = await staging.length();
      final needed = copyBytes * 2;
      final free = await freeBytes?.call();
      if (free != null && free < needed) {
        throw const SnapshotWriteException(SnapshotWriteError.spaceShort);
      }
      _validate(staging);

      final plaintext = await staging.readAsBytes();
      final container = await sealSnapshot(
        plaintext: plaintext,
        key: key,
        label: label,
      );
      await published.writeAsBytes(container, flush: true);

      // Verify the published file, then remove the staging copy.
      final reopened = await openSnapshot(
        container: await published.readAsBytes(),
        key: key,
      );
      if (!_isSqlite(reopened)) {
        await published.delete();
        throw const SnapshotWriteException(SnapshotWriteError.publishFailed);
      }
      return SnapshotFile(
        label: label,
        bytes: container.length,
        createdAtMs: clockUtc().millisecondsSinceEpoch,
      );
    } finally {
      if (staging.existsSync()) {
        await staging.delete();
      }
    }
  }

  /// A consistent copy: `VACUUM INTO` reads one transaction, so a concurrent
  /// writer cannot leave a torn file (SYSTEM_DESIGN 13.1: never copy the
  /// `.db` without the WAL).
  Future<void> _capture(File staging) async {
    if (staging.existsSync()) {
      await staging.delete();
    }
    try {
      // `customStatement` binds plain values only, so the path is quoted with
      // the SQL rule (a doubled quote) rather than a bound variable.
      final quoted = staging.path.replaceAll("'", "''");
      await db.customStatement("VACUUM INTO '$quoted'");
    } on Object {
      throw const SnapshotWriteException(SnapshotWriteError.captureFailed);
    }
    if (!staging.existsSync()) {
      throw const SnapshotWriteException(SnapshotWriteError.captureFailed);
    }
  }

  /// `PRAGMA integrity_check` on the copy, then the SQLite header.
  void _validate(File staging) {
    sqlite.Database? handle;
    try {
      handle =
          sqlite.sqlite3.open(staging.path, mode: sqlite.OpenMode.readOnly);
      final check = handle.select('PRAGMA integrity_check;');
      final value = check.isEmpty ? null : check.first.values.first;
      if (value != 'ok' || !_isSqlite(staging.readAsBytesSync())) {
        throw const SnapshotWriteException(SnapshotWriteError.validateFailed);
      }
    } on SnapshotWriteException {
      rethrow;
    } on Object {
      throw const SnapshotWriteException(SnapshotWriteError.validateFailed);
    } finally {
      handle?.close();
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

/// Opens the vault's database for the writer. The composition owns the vault;
/// this helper keeps the writer testable with a real vault.
Future<Vault> openWriterVault(String path) => Vault.open(
      path: path,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => '00' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
    );
