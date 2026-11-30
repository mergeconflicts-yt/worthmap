// DEV-REAL-SIMULATOR-APP (PF-01: simulator-only data; never a release path).
//
// Opens the real app over an empty persistent vault in the app container:
// a Keychain-held key, the full gateway wiring and no demo seed. The vault
// uses `UnverifiedOpenCipher` until DB-A and PF-01 close, so the file is not
// encrypted. Debug builds only; `main_real.dart` falls back to the release
// app otherwise.
//
// DECISION-PENDING: PF-01, T07-CIPHER-BUILD.
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/ids.dart';
import '../../data/backup/backup_exclusions_native.dart';
import '../../data/db/db.dart';
import '../../data/keys/keys.dart';
import '../../data/keys/secure_key_store.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import '../app.dart';
import '../composition/app_composition.dart';
import '../router.dart';

/// Opens the persistent vault and starts the real app.
class RealAppBootstrap extends StatefulWidget {
  const RealAppBootstrap({this.vaultPath, super.key});

  /// Test seam: an isolated vault path. Null uses the app-support path.
  final String? vaultPath;

  @override
  State<RealAppBootstrap> createState() => _RealAppBootstrapState();
}

class _RealAppBootstrapState extends State<RealAppBootstrap> {
  late final Future<ContourRouter> _router = _open();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ContourRouter>(
      future: _router,
      builder: (BuildContext context, AsyncSnapshot<ContourRouter> snapshot) {
        if (snapshot.hasData) {
          return ContourApp(router: snapshot.data);
        }
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (BuildContext context) => ColoredBox(
              color: context.tokens.surfacePage,
              child: Center(
                child: Text(
                  snapshot.hasError
                      ? AppLocalizations.of(context).devAppFailed
                      : AppLocalizations.of(context).devAppStarting,
                  style: AppText.body,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<ContourRouter> _open() async {
    assert(kDebugMode, 'The real simulator app is a debug-only path');
    try {
      final store = await SecureKeyStore.load(SecureStorageApiImpl());
      final key = await _readOrCreateKey(store);
      final path = widget.vaultPath ?? await _vaultPath();
      await _excludeFromBackup(path);
      return await AppComposition.build(
        dbPath: path,
        cipher: const UnverifiedOpenCipher(),
        keySource: () => _hex(key.bytes),
        newId: _newId,
        seed: false,
        syntheticSamples: false,
        devEntries: true,
        gallery: null,
      );
    } on Object catch (error) {
      // Debug diagnostics only: the type and a safe code. Never a key, an
      // amount or a file content (AGENTS 2.6).
      debugPrint('real app start failed: ${error.runtimeType}');
      if (error is VaultOpenError) {
        debugPrint('vault error: ${error.code.name}');
      }
      if (error is KeyStoreError) {
        debugPrint('key error: ${error.code.name}');
      }
      rethrow;
    }
  }

  /// Reads the Keychain key, or creates one on a fresh install. A write
  /// failure fails closed: no key, no vault (SYSTEM_DESIGN 12.1).
  Future<VaultKey> _readOrCreateKey(SecureKeyStore store) async {
    try {
      return store.readKey();
    } on KeyStoreError catch (error) {
      if (error.code != KeyStoreErrorCode.absent) {
        rethrow;
      }
    }
    final key = generateVaultKey(Random.secure());
    store.writeKey(key);
    await store.flush();
    return key;
  }

  /// The vault path in the app-support directory. The directory is created
  /// before the vault opens. v2 keeps the same call on Mac and Windows
  /// (AGENTS 11).
  Future<String> _vaultPath() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/contour');
    await directory.create(recursive: true);
    return '${directory.path}/vault.sqlite';
  }

  /// Applies the backup exclusion before the vault opens. A native failure
  /// does not block the simulator build; PF-01 stays open and the release
  /// path must not trust an unverified exclusion (SYSTEM_DESIGN 12.2).
  Future<void> _excludeFromBackup(String dbPath) async {
    try {
      final exclusions = await NativeBackupExclusions.open(
        rootDirectory: File(dbPath).parent.path,
      );
      await exclusions.flush();
    } on Object {
      // Simulator-only. No path or content is logged (AGENTS 2.6).
    }
  }
}

/// The key text for the vault port. The cipher applies it once DB-A lands;
/// until then the adapter ignores it (PF-01).
String _hex(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

/// A UUID v7 for every authored row (DATABASE_DESIGN 3).
String _newId() {
  final random = Random.secure();
  return UuidV7.generate(
    unixMillis: DateTime.now().millisecondsSinceEpoch,
    randomBytes: List<int>.generate(10, (_) => random.nextInt(256)),
  ).toString();
}
