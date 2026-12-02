// P4-22 (SPEC 14; SYSTEM_DESIGN 13.1; DECISIONS `CLOSED-G11`): the encrypted
// snapshot container.
//
// A round trip returns the plaintext. A wrong key, a flipped byte, a cut file
// and an unknown version each fail with a typed reason and no plaintext.

import 'dart:typed_data';

import 'package:contour/data/backup/snapshot_container.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late SecretKey key;
  final plaintext = Uint8List.fromList(
    List<int>.generate(4096, (int index) => index % 251),
  );

  setUp(() async {
    key = await newRecoveryKey();
  });

  test('a sealed container opens with its key', () async {
    final container = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );

    expect(container.sublist(0, 4), snapshotMagic);
    expect(snapshotLabel(container), 'gen-1');

    final opened = await openSnapshot(container: container, key: key);
    expect(opened, plaintext);
  });

  test('two seals of one plaintext differ', () async {
    final first = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    final second = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    expect(first, isNot(second));
  });

  test('a wrong key fails and gives no plaintext', () async {
    final container = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    final other = await newRecoveryKey();

    await expectLater(
      openSnapshot(container: container, key: other),
      throwsA(
        isA<SnapshotOpenException>().having(
          (SnapshotOpenException e) => e.error,
          'error',
          SnapshotOpenError.wrongKeyOrDamaged,
        ),
      ),
    );
  });

  test('one flipped ciphertext byte fails', () async {
    final container = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    container[container.length - 20] ^= 0x01;

    await expectLater(
      openSnapshot(container: container, key: key),
      throwsA(isA<SnapshotOpenException>()),
    );
  });

  test('a changed header fails, because the header is authenticated', () async {
    final container = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    // Same length, different label byte.
    container[snapshotMagic.length + 2] ^= 0x01;

    await expectLater(
      openSnapshot(container: container, key: key),
      throwsA(
        isA<SnapshotOpenException>().having(
          (SnapshotOpenException e) => e.error,
          'error',
          SnapshotOpenError.wrongKeyOrDamaged,
        ),
      ),
    );
  });

  test('a cut file fails', () async {
    final container = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    final cut = container.sublist(0, 64);

    await expectLater(
      openSnapshot(container: cut, key: key),
      throwsA(isA<SnapshotOpenException>()),
    );
  });

  test('a file without the magic is not a container', () async {
    await expectLater(
      openSnapshot(container: <int>[1, 2, 3, 4, 5, 6], key: key),
      throwsA(
        isA<SnapshotOpenException>().having(
          (SnapshotOpenException e) => e.error,
          'error',
          SnapshotOpenError.notAContainer,
        ),
      ),
    );
  });

  test('an unknown version is refused', () async {
    final container = await sealSnapshot(
      plaintext: plaintext,
      key: key,
      label: 'gen-1',
    );
    container[snapshotMagic.length] = 9;

    await expectLater(
      openSnapshot(container: container, key: key),
      throwsA(
        isA<SnapshotOpenException>().having(
          (SnapshotOpenException e) => e.error,
          'error',
          SnapshotOpenError.unsupportedVersion,
        ),
      ),
    );
  });

  test('a snapshot above the size cap is refused before encryption', () {
    expect(
      () => sealSnapshot(
        plaintext: Uint8List(maxSnapshotBytes + 1),
        key: key,
        label: 'gen-1',
      ),
      throwsArgumentError,
    );
  });
}
