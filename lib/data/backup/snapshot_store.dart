// P4-22 (SPEC 14; SYSTEM_DESIGN 13.1; DECISIONS `CLOSED-G11`): the snapshot
// list and its retention.
//
// The directory is the source of truth: a file with a valid container header
// is a snapshot, and its label comes from the authenticated header, not from
// the file name. A torn staging copy, a foreign file and a damaged container
// never enter the list.
//
// Retention keeps at most eight complete generations, newest first. Nothing
// is deleted before a newer one is published (`CLOSED-G11`).
library;

import 'dart:io';

import 'snapshot_container.dart';
import 'snapshot_writer.dart';

/// The recovery directory: one sealed container a snapshot.
final class SnapshotStore {
  const SnapshotStore({required this.directory});

  final Directory directory;

  /// The published snapshots, newest first.
  ///
  /// A file with no valid header is skipped, so a damaged file cannot hide
  /// the others.
  Future<List<SnapshotFile>> list() async {
    if (!directory.existsSync()) {
      return const <SnapshotFile>[];
    }
    final snapshots = <SnapshotFile>[];
    for (final entity in directory.listSync()) {
      if (entity is! File || !entity.path.endsWith(snapshotSuffix)) {
        continue;
      }
      final label = await _labelOf(entity);
      if (label == null) {
        continue;
      }
      final stat = entity.statSync();
      snapshots.add(
        SnapshotFile(
          label: label,
          bytes: stat.size,
          createdAtMs: stat.modified.millisecondsSinceEpoch,
        ),
      );
    }
    snapshots.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return snapshots;
  }

  /// The newest snapshot, or null when none is published.
  Future<SnapshotFile?> latest() async {
    final all = await list();
    return all.isEmpty ? null : all.first;
  }

  /// Deletes the containers beyond [keep] newest and returns how many went.
  ///
  /// A caller runs this after a new snapshot is published, never before.
  Future<int> enforceRetention({int keep = 8}) async {
    if (keep < 1) {
      throw ArgumentError.value(keep, 'keep', 'Must be 1 or more');
    }
    final all = await list();
    var removed = 0;
    for (final snapshot in all.skip(keep)) {
      final file = File('${directory.path}/${snapshot.label}$snapshotSuffix');
      if (file.existsSync()) {
        await file.delete();
        removed += 1;
      }
    }
    return removed;
  }

  /// Deletes one snapshot by its label. A missing file is not an error.
  Future<bool> delete(String label) async {
    final file = File('${directory.path}/$label$snapshotSuffix');
    if (!file.existsSync()) {
      return false;
    }
    await file.delete();
    return true;
  }

  /// Reads the header only, so listing never loads a whole snapshot.
  static Future<String?> _labelOf(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final head = await handle.read(300);
      return snapshotLabel(head);
    } on Object {
      return null;
    } finally {
      await handle?.close();
    }
  }
}
