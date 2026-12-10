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
import '../../data/backup/restore.dart';
import '../../data/db/db.dart';
import '../../data/keys/keys.dart';
import '../../data/keys/secure_key_store.dart';
import '../../design/design.dart';
import '../../features/home/home_main_number.dart';
import '../../l10n/generated/app_localizations.dart';
import '../app.dart';
import '../composition/app_composition.dart';
import '../main_currency.dart';
import '../recovery_gateway.dart';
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
  late Future<ContourRouter> _router = _open();

  /// The open vault, reused when the main currency changes.
  Vault? _vault;
  String _path = '';
  String _keyHex = '';
  String _currency = 'USD';
  late MainCurrencyStore _currencyStore;
  late SecureKeyStore _store;

  /// SCREENS X13: the Home main number. A notifier so the sheet changes the
  /// hero without a restart; the store keeps it across restarts.
  final ValueNotifier<HomeMainNumber> _mainNumber =
      ValueNotifier<HomeMainNumber>(defaultHomeMainNumber);
  HomeMainNumberStore? _mainNumberStore;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ContourRouter>(
      future: _router,
      builder: (BuildContext context, AsyncSnapshot<ContourRouter> snapshot) {
        if (snapshot.hasData) {
          return ContourApp(
            key: ObjectKey(snapshot.data),
            router: snapshot.data,
          );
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
      _store = store;
      final key = await _readOrCreateKey(store);
      _keyHex = _hex(key.bytes);
      final path = widget.vaultPath ?? await _vaultPath();
      _path = path;
      _currencyStore = MainCurrencyStore.at(File(path).parent.path);
      _currency =
          _currencyStore.read() ?? defaultMainCurrency(Platform.localeName);
      _mainNumberStore = HomeMainNumberStore.at(File(path).parent.path);
      _mainNumber.value = _mainNumberStore!.read() ?? defaultHomeMainNumber;
      await _excludeFromBackup(path);
      await reconcileInterruptedRestore(
        path,
        stagingDirectory: restoreStagingDirectory(
          Directory('${File(path).parent.path}/recovery'),
        ),
      );
      final router = await _build();
      await _deletePreviousFile(path);
      return router;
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

  /// Builds the router over the open vault (or opens it once).
  Future<ContourRouter> _build({String? initialLocation}) {
    return AppComposition.build(
      vault: _vault,
      dbPath: _vault == null ? _path : null,
      mainCurrency: _currency,
      onStartFromWelcome: _start,
      cipher: const UnverifiedOpenCipher(),
      keySource: _keySourceFor(_keyHex),
      newId: _newId,
      seed: false,
      syntheticSamples: false,
      gallery: null,
      initialLocation: initialLocation,
      homeMainNumber: _mainNumber,
      onHomeMainNumberChanged: _saveMainNumber,
      recovery: (Vault vault) => SqlRecoveryGateway(
        db: vault.database,
        dbPath: _path,
        directory: Directory('${File(_path).parent.path}/recovery'),
        keyStore: _store,
        clockUtc: () => DateTime.now().toUtc(),
        newId: _newId,
        closeActive: vault.close,
        flushKeyStore: _store.flush,
      ),
      onRestored: _reopenAfterRestore,
      onVault: (Vault vault) => _vault = vault,
    );
  }

  /// Reopens the app over the restored database. The gateway already closed
  /// the old vault, so this build opens the new file.
  Future<void> _reopenAfterRestore() async {
    _vault = null;
    if (!mounted) {
      return;
    }
    setState(() {
      _router = _build(initialLocation: AppRoute.settings.path);
    });
  }

  /// Removes the previous file after the active one opened. A failed delete
  /// keeps the file; the next start tries again.
  Future<void> _deletePreviousFile(String path) async {
    try {
      final previous = File('$path.previous');
      if (previous.existsSync()) {
        await previous.delete();
      }
    } on Object {
      // A leftover file is not read; no content is logged (AGENTS 2.6).
    }
  }

  /// Saves the X13 choice. The notifier already moved the Home hero.
  Future<void> _saveMainNumber(HomeMainNumber value) async {
    await _mainNumberStore?.write(value);
  }

  @override
  void dispose() {
    _mainNumber.dispose();
    super.dispose();
  }

  /// Saves the X01 choice and rebuilds the routes with the new currency. The
  /// vault stays open, so no data is re-read from disk.
  Future<void> _start(String code) async {
    await _currencyStore.write(code);
    if (!mounted) return;
    setState(() {
      _currency = code;
      _router = _build(initialLocation: AppRoute.home.path);
    });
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

/// The vault key closure. Built in a top-level function, so it captures only
/// the key text and no widget state (the vault setup runs in an isolate).
String Function() _keySourceFor(String hex) => () => hex;
