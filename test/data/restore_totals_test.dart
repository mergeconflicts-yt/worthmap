// P4-23 (SPEC 17.1): a restored snapshot keeps the Appendix A totals.
//
// The test writes the eight Appendix A position accounts, reads You own, You
// owe and net worth, snapshots, changes the active data, restores, and reads
// the same three totals. A changed total fails the test.

import 'dart:io';
import 'dart:typed_data';

import 'package:contour/app/accounts_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/backup/restore.dart';
import 'package:contour/data/backup/snapshot_writer.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/keys/keys.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

VaultKey _key(int seed) {
  final bytes =
      List<int>.generate(VaultKey.byteLength, (i) => (seed + i) & 0xff);
  return VaultKey.fromBytes(Uint8List.fromList(bytes));
}

/// You own, You owe and net worth from the selected anchors (SPEC 4.4).
Future<({int own, int owe, int net, int count})> _totals(
  AccountRepository accounts,
  LocalDate asOf,
) async {
  var own = 0;
  var owe = 0;
  var count = 0;
  for (final row in await accounts.list()) {
    final detail = await accounts.findById(
      id: row.id,
      asOf: asOf.toString(),
    );
    final balance = detail?.balance;
    if (balance is! KnownBalance) {
      continue;
    }
    count += 1;
    if (row.isLiability) {
      owe += -balance.amount.minor;
    } else {
      own += balance.amount.minor;
    }
  }
  return (own: own, owe: owe, net: own - owe, count: count);
}

void main() {
  late Directory root;
  late String dbPath;
  late Vault vault;
  late CommandRepository commands;
  late AccountRepository accounts;
  late InMemoryKeyStore keys;
  var nextId = 100;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('contour-restore-totals-');
    dbPath = '${root.path}/vault.sqlite';
    keys = InMemoryKeyStore()..writeRecoveryKey(_key(7));
    nextId = 100;
    vault = await Vault.open(
      path: dbPath,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => '00000000-0000-7000-8000-0000000000e1',
    );
    await vault.database.customStatement(
      "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
    );
    commands = CommandRepository(
      db: vault.database,
      clockUtc: () => DateTime.utc(2026, 10, 13),
      newOperationId: () => _id(80 + nextId++),
    );
    accounts = AccountRepository(
      db: vault.database,
      clockUtc: () => DateTime.utc(2026, 10, 13),
    );
  });

  tearDown(() async {
    try {
      await commands.dispose();
    } on Object {
      // A restore already closed the old connection.
    }
    try {
      await vault.close();
    } on Object {
      // The test reopens the vault after the restore.
    }
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('Appendix A own, owe and net worth survive a restore', () async {
    final gateway = SqlAccountsGateway(
      accounts: accounts,
      commands: commands,
      today: () => LocalDate(2026, 10, 13),
      newId: () => _id(nextId++),
    );
    final appendix = <({String name, AccountKind kind, int minor, bool cash})>[
      (name: 'Checking', kind: AccountKind.bank, minor: 645000, cash: true),
      (name: 'Savings', kind: AccountKind.bank, minor: 1500000, cash: true),
      (
        name: 'Brokerage',
        kind: AccountKind.brokerage,
        minor: 12980026,
        cash: false
      ),
      (name: 'Pension', kind: AccountKind.pension, minor: 2393400, cash: false),
      (name: 'Car', kind: AccountKind.vehicle, minor: 1200000, cash: false),
      (name: 'Deposit', kind: AccountKind.deposit, minor: 1027800, cash: false),
      (name: 'Visa card', kind: AccountKind.card, minor: 124000, cash: false),
      (name: 'Car loan', kind: AccountKind.loan, minor: 840000, cash: false),
    ];
    for (final item in appendix) {
      await gateway.createAccount(
        AccountSetup(
          name: item.name,
          kind: item.kind,
          currencyCode: 'USD',
          openingBalanceMinor: item.minor,
          openingDate: LocalDate(2026, 10, 13),
          countsAsCash: item.cash,
          includeInNetWorth: true,
        ),
      );
    }

    final before = await _totals(accounts, LocalDate(2026, 10, 13));
    expect(before.own, 19746226);
    expect(before.owe, 964000);
    expect(before.net, 18782226);
    expect(before.count, 8);

    final writer = SnapshotWriter(
      db: vault.database,
      directory: Directory('${root.path}/recovery'),
      keyStore: keys,
      clockUtc: () => DateTime.utc(2026, 12, 9, 9),
      newLabel: () => 'snap-appendix',
    );
    final file = await writer.write();

    // Change the active data: a new account changes every total.
    await gateway.createAccount(
      AccountSetup(
        name: 'After snapshot',
        kind: AccountKind.other,
        currencyCode: 'USD',
        openingBalanceMinor: 5000000,
        openingDate: LocalDate(2026, 10, 13),
        countsAsCash: false,
        includeInNetWorth: true,
      ),
    );
    final changed = await _totals(accounts, LocalDate(2026, 10, 13));
    expect(changed.net, isNot(before.net));

    final restorer = SnapshotRestorer(
      dbPath: dbPath,
      directory: Directory('${root.path}/recovery'),
      keyStore: keys,
      newEpoch: () => '00000000-0000-7000-8000-0000000000e2',
    );
    final preview = await restorer.prepare(file.label);
    await restorer.apply(preview, closeActive: () => vault.close());

    final reopened = await Vault.open(
      path: dbPath,
      cipher: const UnverifiedOpenCipher(),
      keySource: () => 'ff' * 32,
      dbEpochFactory: () => 'unused',
    );
    vault = reopened;
    final restoredAccounts = AccountRepository(
      db: reopened.database,
      clockUtc: () => DateTime.utc(2026, 10, 13),
    );
    final after = await _totals(restoredAccounts, LocalDate(2026, 10, 13));
    expect(after.own, before.own);
    expect(after.owe, before.owe);
    expect(after.net, before.net);
    expect(after.count, before.count);
    expect(after.own, 19746226);
    expect(after.owe, 964000);
    expect(after.net, 18782226);
  });
}
