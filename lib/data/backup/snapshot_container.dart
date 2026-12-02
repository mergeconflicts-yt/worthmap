// P4-22 (SPEC 14; SYSTEM_DESIGN 13.1, 12.1; DECISIONS `CLOSED-G11`): the
// encrypted snapshot container.
//
// One snapshot is one file: a fixed header, then an AES-GCM secret box. The
// header is authenticated as additional data, so a changed magic, version,
// label or key reference fails before any byte is trusted.
//
// The plaintext and the key never enter a log or an error message
// (AGENTS 2.6). A failure is a typed local state: a wrong key, damage and an
// unknown container are different outcomes with no detail.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// The four header bytes. A file that does not start with them is not a
/// container.
const List<int> snapshotMagic = <int>[0x43, 0x54, 0x52, 0x53]; // "CTRS"

/// The container version this build writes and accepts.
const int snapshotVersion = 1;

/// Why a container could not be opened. No detail, so nothing leaks.
enum SnapshotOpenError {
  /// The first bytes are not a Contour snapshot.
  notAContainer,

  /// A version this build does not read.
  unsupportedVersion,

  /// The header or the ciphertext failed authentication: a wrong key or a
  /// damaged file. They are one outcome on purpose (SYSTEM_DESIGN 13.1).
  wrongKeyOrDamaged,
}

class SnapshotOpenException implements Exception {
  const SnapshotOpenException(this.error);

  final SnapshotOpenError error;

  @override
  String toString() => 'SnapshotOpenException(${error.name})';
}

/// The plaintext size caps. A snapshot over the cap is refused, never
/// truncated (SYSTEM_DESIGN 13.3: measure before writing).
const int maxSnapshotBytes = 512 * 1024 * 1024;

/// The header before the secret box: magic, version and the owning label.
///
/// [label] names the snapshot generation (UUID v7 in the app) so a container
/// cannot be swapped with another file. It is not user text.
final class SnapshotHeader {
  const SnapshotHeader({required this.label});

  final String label;

  /// The authenticated header bytes: magic, version, label length, label.
  Uint8List encode() {
    final labelBytes = utf8.encode(label);
    if (labelBytes.length > 255) {
      throw ArgumentError.value(label, 'label', 'Must be 1 to 255 bytes');
    }
    final bytes = BytesBuilder(copy: false)
      ..add(snapshotMagic)
      ..addByte(snapshotVersion)
      ..addByte(labelBytes.length)
      ..add(labelBytes);
    return bytes.toBytes();
  }
}

/// AES-GCM with a 256-bit key (SYSTEM_DESIGN 13.1: authenticated encryption).
final AesGcm _cipher = AesGcm.with256bits();

/// Seals [plaintext] into one container for [key].
///
/// The nonce is random on every call; the header is authenticated with the
/// ciphertext. The output is `header | nonce | ciphertext | mac`.
Future<Uint8List> sealSnapshot({
  required List<int> plaintext,
  required SecretKey key,
  required String label,
}) async {
  if (plaintext.length > maxSnapshotBytes) {
    throw ArgumentError(
      'The snapshot is above the size cap',
    );
  }
  final header = SnapshotHeader(label: label).encode();
  final box = await _cipher.encrypt(
    plaintext,
    secretKey: key,
    aad: header,
  );
  final bytes = BytesBuilder(copy: false)
    ..add(header)
    ..add(box.concatenation());
  return bytes.toBytes();
}

/// Opens one container with [key].
///
/// Throws [SnapshotOpenException] with a typed reason. A truncated or
/// reordered file never returns a plaintext.
Future<Uint8List> openSnapshot({
  required List<int> container,
  required SecretKey key,
}) async {
  if (container.length < snapshotMagic.length + 2) {
    throw const SnapshotOpenException(SnapshotOpenError.notAContainer);
  }
  for (var index = 0; index < snapshotMagic.length; index += 1) {
    if (container[index] != snapshotMagic[index]) {
      throw const SnapshotOpenException(SnapshotOpenError.notAContainer);
    }
  }
  final version = container[snapshotMagic.length];
  if (version != snapshotVersion) {
    throw const SnapshotOpenException(SnapshotOpenError.unsupportedVersion);
  }
  final labelLength = container[snapshotMagic.length + 1];
  final headerLength = snapshotMagic.length + 2 + labelLength;
  if (container.length <= headerLength) {
    throw const SnapshotOpenException(SnapshotOpenError.wrongKeyOrDamaged);
  }
  final header = Uint8List.sublistView(
    Uint8List.fromList(container),
    0,
    headerLength,
  );
  final body = Uint8List.sublistView(
    Uint8List.fromList(container),
    headerLength,
  );
  try {
    final box = SecretBox.fromConcatenation(
      body,
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    final plain = await _cipher.decrypt(
      box,
      secretKey: key,
      aad: header,
    );
    return Uint8List.fromList(plain);
  } on SecretBoxAuthenticationError {
    throw const SnapshotOpenException(SnapshotOpenError.wrongKeyOrDamaged);
  } on FormatException {
    throw const SnapshotOpenException(SnapshotOpenError.wrongKeyOrDamaged);
  }
}

/// The label inside a container, or null when the header is unreadable.
///
/// This reads no secret: the label is structural, not user text.
String? snapshotLabel(List<int> container) {
  if (container.length < snapshotMagic.length + 2) {
    return null;
  }
  for (var index = 0; index < snapshotMagic.length; index += 1) {
    if (container[index] != snapshotMagic[index]) {
      return null;
    }
  }
  final labelLength = container[snapshotMagic.length + 1];
  final start = snapshotMagic.length + 2;
  final end = start + labelLength;
  if (container.length < end) {
    return null;
  }
  try {
    return utf8.decode(container.sublist(start, end));
  } on FormatException {
    return null;
  }
}

/// A fresh 256-bit recovery key. The caller stores it in protected storage
/// (SYSTEM_DESIGN 12.1: independent of the database key).
Future<SecretKey> newRecoveryKey() => _cipher.newSecretKey();
