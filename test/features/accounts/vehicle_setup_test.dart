// X42b (SPEC 6.6, 9.2; SCREENS X41e): the vehicle form and its save.
//
// The tests use a real in-memory vault. A save writes the account, the
// valuation anchor and the depreciation rule in one commit; a zero or empty
// rate writes no rule.

import 'dart:convert';

import 'package:contour/app/accounts_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/data/db/db.dart';
import 'package:contour/data/repositories/accounts.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/vehicle_setup_controller.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';

String _id(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

void main() {
  group('the draft', () {
    test('a name and a value today are required', () {
      final controller = VehicleSetupController(
        gateway: const UnavailableVehicleGateway(),
      );
      expect(controller.canSave, isFalse);

      controller.setName('Car');
      expect(controller.canSave, isFalse);

      for (final key in '12000'.split('')) {
        controller.pressKey(key);
      }
      expect(controller.canSave, isTrue);
      expect(controller.value!.minor, 1200000);
      expect(controller.annualDepreciationRate, isNull);
    });

    test('a rate in percent points becomes a fraction', () {
      final controller = VehicleSetupController(
        gateway: const UnavailableVehicleGateway(),
      )..setRate('10');
      expect(controller.depreciationPoints, Decimal.fromInt(10));
      expect(controller.annualDepreciationRate, Decimal.parse('0.1'));
      expect(controller.rateInvalid, isFalse);
    });

    test('a rate that is not a number blocks Save', () {
      final controller = VehicleSetupController(
        gateway: const UnavailableVehicleGateway(),
      )
        ..setName('Car')
        ..setRate('ten');
      controller.pressKey('1');
      expect(controller.rateInvalid, isTrue);
      expect(controller.canSave, isFalse);
    });
  });

  group('the save', () {
    late Vault vault;
    late CommandRepository commands;
    late AccountRepository repository;
    late SqlAccountsGateway gateway;
    var nextId = 100;
    var nowMs = 1700000000000;
    var operation = 0;

    setUp(() async {
      vault = await Vault.openInMemory(
        cipher: const UnverifiedOpenCipher(),
        keySource: () => 'ff' * 32,
        dbEpochFactory: () => '00000000-0000-7000-8000-000000000001',
      );
      commands = CommandRepository(
        db: vault.database,
        clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        newOperationId: () => _id(80 + operation++),
      );
      repository = AccountRepository(
        db: vault.database,
        clockUtc: () => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
      );
      gateway = SqlAccountsGateway(
        accounts: repository,
        commands: commands,
        today: () => LocalDate(2026, 10, 13),
        newId: () => _id(nextId++),
      );
      await vault.database.customStatement(
        "INSERT INTO currencies (code, minor_digits) VALUES ('USD', 2)",
      );
    });

    tearDown(() async {
      await commands.dispose();
      await vault.close();
    });

    test('writes the account, the valuation anchor and the rule', () async {
      final saved = await gateway.createVehicle(
        VehicleSetup(
          name: 'Car',
          currencyCode: 'USD',
          valueMinor: 1250000,
          annualDepreciationRate: Decimal.parse('0.10'),
        ),
      );
      expect(saved.kind, AccountKind.vehicle);
      expect(saved.balanceMinor, 1250000);

      final listed = (await gateway.listAccounts()).single;
      expect(listed.kind, AccountKind.vehicle);
      expect(listed.balanceMinor, 1250000);

      final rule = await repository.ruleFor(saved.id);
      expect(rule, isNotNull);
      expect(rule!.method, 'depreciation');
      final parameters =
          jsonDecode(rule.parametersJson) as Map<String, Object?>;
      expect(
        Decimal.parse(parameters['annualRate']! as String),
        Decimal.parse('0.10'),
      );

      final balance = await repository.balanceAt(
        accountId: saved.id,
        asOf: '2026-10-13',
      ) as KnownBalance;
      expect(balance.anchorDate, '2026-10-13');
      expect(balance.amount.minor, 1250000);

      final row = await vault.database.customSelect(
        'SELECT is_liquid FROM accounts WHERE id = ?',
        variables: <Variable<Object>>[Variable<String>(saved.id)],
      ).getSingle();
      expect(row.data['is_liquid'], 0);
    });

    test('a zero rate writes no rule', () async {
      final saved = await gateway.createVehicle(
        VehicleSetup(
          name: 'Old car',
          currencyCode: 'USD',
          valueMinor: 500000,
          annualDepreciationRate: Decimal.zero,
        ),
      );
      expect(await repository.ruleFor(saved.id), isNull);
      expect((await gateway.listAccounts()).single.balanceMinor, 500000);
    });

    test('a negative value is a programmer error', () async {
      await expectLater(
        gateway.createVehicle(
          const VehicleSetup(
            name: 'Broken car',
            currencyCode: 'USD',
            valueMinor: -1,
          ),
        ),
        throwsArgumentError,
      );
      expect(await gateway.listAccounts(), isEmpty);
    });
  });
}
