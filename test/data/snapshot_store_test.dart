// P4-22 (SPEC 14; SYSTEM_DESIGN 13.1; DECISIONS `CLOSED-G11`): the snapshot
// list and retention.
//
// The list comes from the directory and each label from the header. Retention
// keeps eight complete generations and never touches anything else.

import 'dart:io';

import 'package:contour/data/backup/snapshot_container.dart';
import 'package:contour/data/backup/snapshot_store.dart';
import 'package:contour/data/backup/snapshot_writer.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late SnapshotStore store;
  late SecretKey key;
  var minute = 0;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('contour-store-');
    store = SnapshotStore(directory: directory);
    key = await newRecoveryKey();
  });

  tearDown(() async {
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  /// Writes one container with a distinct label and mtime, without a database.
  Future<void> publish(String label) async {
    final container = await sealSnapshot(
      plaintext: <int>[1, 2, 3, 4],
      key: key,
      label: label,
    );
    final file = File('${directory.path}/$label$snapshotSuffix');
    await file.writeAsBytes(container, flush: true);
    minute += 1;
    await file.setLastModified(DateTime(2026, 12, 1, 9, minute));
  }

  test('an empty directory lists nothing', () async {
    expect(await store.list(), isEmpty);
    expect(await store.latest(), isNull);
  });

  test('the list holds the published labels, newest first', () async {
    await publish('snap-a');
    await publish('snap-b');

    final list = await store.list();
    expect(list.map((SnapshotFile s) => s.label), <String>['snap-b', 'snap-a']);
    expect((await store.latest())!.label, 'snap-b');
  });

  test('a file without a header is not a snapshot', () async {
    await publish('snap-a');
    await File('${directory.path}/junk$snapshotSuffix').writeAsBytes(
      <int>[1, 2, 3, 4, 5, 6, 7, 8],
    );
    await File('${directory.path}/note.txt').writeAsString('not a snapshot');

    final list = await store.list();
    expect(list.map((SnapshotFile s) => s.label), <String>['snap-a']);
  });

  test('a staging copy is never listed', () async {
    await publish('snap-a');
    await File('${directory.path}/snap-b.part.sqlite').writeAsBytes(
      <int>[0, 1, 2],
    );
    expect((await store.list()).length, 1);
  });

  test('retention keeps the eight newest and deletes the rest', () async {
    for (var index = 1; index <= 10; index += 1) {
      await publish('snap-$index');
    }
    expect((await store.list()).length, 10);

    final removed = await store.enforceRetention();

    expect(removed, 2);
    final kept = await store.list();
    expect(kept.length, 8);
    expect(kept.first.label, 'snap-10');
    expect(kept.last.label, 'snap-3');
    expect(
      File('${directory.path}/snap-1$snapshotSuffix').existsSync(),
      isFalse,
    );
  });

  test('retention with nothing to remove changes nothing', () async {
    await publish('snap-a');
    expect(await store.enforceRetention(), 0);
    expect((await store.list()).length, 1);
  });

  test('a delete by label removes exactly one snapshot', () async {
    await publish('snap-a');
    await publish('snap-b');

    expect(await store.delete('snap-a'), isTrue);
    expect(await store.delete('snap-a'), isFalse);
    expect((await store.list()).map((SnapshotFile s) => s.label), <String>[
      'snap-b',
    ]);
  });
}
